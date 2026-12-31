import AppKit
import Observation
import Security
import SillHostCore
import StreamProtocol

/// Owns the host for the app: the settings, the coordinator, remote access and the small models
/// the menu and the windows bind to. Works out what the status item says (`presentation`)
/// whenever any of it changes, and holds the App Nap and sleep guard. Main actor.
@MainActor @Observable
final class AppModel {
    let settings: HostSettings
    let permissions: PermissionsModel
    /// Sill Microphone's install, update, sound restart and removal (Settings › Streaming and Permissions).
    let microphoneInstaller = MicrophoneInstaller()
    let loginItem = LoginItemModel()
    /// The update check (GitHub's releases feed): the menu's "Sill 0.4 Is Available…" and Settings ›
    /// General's section. Started once the host has started, or could not.
    let updates: UpdateChecker
    /// Update Now: the one-click update of the release the check offers (docs/one-click-update-plan.md).
    /// Not available without an update key compiled in (UpdateManifest.releaseKeys).
    let updater: AppUpdater
    /// Sill Camera (docs/camera-plan.md, step 8): its installation, and Sill's feed into it, which the host's camera
    /// receiver hands the frames of the device that shares its camera. Neither touches macOS until the host is up and
    /// Use iPhone and iPad cameras is on; in the bare binary both are TEST ONLY dry runs.
    let camera: CameraExtensionManager
    let cameraSink: CameraSink
    /// The feed's status, for Settings › Streaming (CameraSink.onStatus, brought to the main actor).
    private(set) var cameraSinkStatus: CameraExtensionPolicy.Sink = .stopped
    /// The switch as last handed to Sill Camera's installation and feed (nil before the host is up).
    @ObservationIgnored private var cameraSwitchApplied: Bool?
    /// `--synthetic`: the Desktop streams a test pattern and the host stays off Bonjour, exactly
    /// as with the CLI's flag. No onboarding in this mode.
    let synthetic = CommandLine.arguments.contains("--synthetic")
    private(set) var coordinator: StreamCoordinator?
    /// The coordinator could not be created (the listener refused its parameters). Shown in the
    /// menu; the app keeps running so the user can read it and quit.
    private(set) var startupError: String?
    /// What the status item, its card and the menu show.
    private(set) var presentation: StatusPresentation
    /// The Settings tab on screen, nil while Settings is closed: the panes that poll run only
    /// while theirs is visible.
    var visibleSettingsTab: SettingsTab?
    /// The last Require pairing change the identity store did not keep, for the Devices pane.
    private(set) var requirePairingProblem: RequirePairingProblem?

    /// A Require pairing change that was not saved: what was asked, and why not.
    struct RequirePairingProblem: Equatable {
        var wanted: Bool
        var reason: String
    }

    /// The same for Pair over the USB cable without asking.
    private(set) var cablePairingProblem: RequirePairingProblem?

    /// What this process is, read once at launch: its signing identifier as the kernel holds it, how
    /// it is signed, its bundle's identifier and folder (AppIdentity).
    nonisolated static let launchIdentity = AppIdentity.Facts.current()
    /// Sill.app itself, not the bare SillMenuBar binary: Sill's own code, which runs with Sill's
    /// Screen Recording and Accessibility grants wherever it runs from, decided by what the code is
    /// (signed as Sill or with any certificate, or a bundle that says it is Sill, or a `.app`), never
    /// by its folder's name alone (the security scan of 2026-10-18, finding 1, fixed 2026-10-29: a
    /// copy renamed Sill.bin, or a link to Sill.app's executable, read as the bare binary). It
    /// honours no TEST ONLY variable or `-Sill…After` hook that bears on who gets in or what pairing
    /// needs (docs/home-pairing-plan.md §4.3, §6.6): any process of this user can start it with an
    /// environment and arguments.
    nonisolated static let bundled = AppIdentity.isSillApp(launchIdentity)

    /// Wired by the app delegate: the status item's glyph and tooltip, and the windows.
    @ObservationIgnored var onPresentation: ((StatusPresentation) -> Void)?
    @ObservationIgnored var showSettings: ((SettingsTab?) -> Void)?
    @ObservationIgnored var showLog: (() -> Void)?
    /// Sill's Open panels for files to a device: the menu's Send Files to ‹device›… and a device's Get Files.
    @ObservationIgnored let filePanels = FilePanels()
    /// Shows the pairing window with this offer (or brings it forward with the same code).
    @ObservationIgnored var showPairing: ((RemoteAccess.PairingOffer) -> Void)?
    /// The offer `showPairing` shows now went to a terminal: in front, without the keyboard.
    @ObservationIgnored private(set) var pairingShowsQuietly = false
    /// The pairing window, if it shows a code, brought forward and key; false when it shows none.
    @ObservationIgnored var bringPairingForward: (() -> Bool)?
    /// Closes the pairing window as its Cancel does; false when it was not on screen.
    @ObservationIgnored var closePairingWindow: (() -> Bool)?
    /// The notice for a device that paired by itself over the USB cable (its paired name and key).
    @ObservationIgnored var showCableNotice: ((CableNotice) -> Void)?
    /// The question about a device on the USB cable (CableAsk) on screen, or away (nil); and forward, from the menu.
    @ObservationIgnored var showCableQuestion: ((RemoteStatus.CableQuestion?) -> Void)?
    @ObservationIgnored var bringCableQuestionForward: (() -> Void)?
    /// TEST ONLY (-SillSettingsAfter): the Settings window's controller, once it has been made.
    @ObservationIgnored var settingsWindowForTests: (() -> SettingsWindowController?)?

    @ObservationIgnored private var loggedStatus: String?
    @ObservationIgnored private var napActivity: NSObjectProtocol?
    @ObservationIgnored private var napHold = NapHold.none
    /// Pairing from the terminal's socket (TerminalPairing), once the host is up.
    @ObservationIgnored private var terminalPairing: TerminalPairingServer?
    /// AI agents' way in (AgentHost, issue #479). TEST ONLY so far: nil in Sill.app, which listens for none.
    @ObservationIgnored private var agents: AgentServer?
    /// Recomputes the presentation when a menu item that lasts a while runs out with nothing else
    /// changing then (the older-device item's 10 minutes).
    @ObservationIgnored private var presentationExpiry: Task<Void, Never>?
    @ObservationIgnored private var presentationExpiryAt: Date?

    init() {
        let settings = HostSettings()
        self.settings = settings
        permissions = PermissionsModel(settings: settings)
        // Made here, asking nothing: the previews render from this model and exit before `start`.
        let sink = CameraSink(dryRun: !Self.bundled)
        cameraSink = sink
        let cameraSystem: CameraExtensionSystem = Self.bundled
            ? SystemCameraExtension() : DryRunCameraExtension(script: DebugHooks.cameraDryRunScript())
        let manager = CameraExtensionManager(facts: CameraExtensionManager.facts(real: Self.bundled, defaults: .standard),
                                             system: cameraSystem, defaults: .standard)
        // An activation macOS completed: the feed's wait for Sill Camera's device counts from now.
        manager.onActivated = { [sink] in sink.activated() }
        // Its switch on again in System Settings: looked for at once. And one macOS does not start, said back.
        manager.onSwitchedOn = { [sink] in sink.switchedOn() }
        sink.onNotStarting = { [weak manager] in
            DispatchQueue.main.async { MainActor.assumeIsolated { manager?.notStarting() } }
        }
        camera = manager
        let updates = UpdateChecker(configuration: DebugHooks.updateConfiguration(testPattern: CommandLine.arguments.contains("--synthetic")),
                                    automatic: settings.updateCheck)
        self.updates = updates
        // The switch reaches the checker from launch on: Settings… is in the menu before the host
        // is up (up to a second or more), and -SillSetAfter counts from launch. Before `start()`
        // the checker only records it.
        settings.onUpdateCheckChange = { [settings, updates] in updates.setAutomatic(settings.updateCheck) }
        let updater = AppUpdater(bundled: Self.bundled, accessGroup: Self.entitledKeychainAccessGroup())
        self.updater = updater
        updater.offer = { [updates] in updates.offer }
        // Automatically update Sill (docs/one-click-update-plan.md §15): the daily check's switch, a check's
        // answer, the pairing window, and the host's hold on new sessions (none connected and none can be,
        // or nothing installs by itself).
        updater.checkOn = { [settings] in settings.updateCheck }
        updates.onAnswered = { [weak updater] in updater?.checkAnswered() }
        updater.latestRelease = { [updates] in updates.latest }

        // A test feed or a test version (the check's -SillUpdateFeed, -SillUpdateVersion) is in use: Update
        // Now is then unavailable rather than acting on what a test said.
        let bundleVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        updater.checkerUsesTestValues = { [updates] in
            updates.configuration.testFeed || updates.configuration.running != bundleVersion
        }
        presentation = StatusText.present(snapshot: HostStatusSnapshot(),
                                          permissions: PermissionState(screenRecording: true, accessibility: true),
                                          startupError: nil, hasCoordinator: false)
        // The devices an update would disconnect, each by its connection (two iPads of one name are two
        // devices), named as the menu's card names it. The key is the connection's endpoint (a new
        // connection has a new source port) with its object's identity, which alone can be reused once a
        // connection is gone: a device that connects later is never taken for one the person agreed to.
        // After an update the person started in Settings › General, the new Sill opens that window again.
        updater.showUpdated = { [weak self] in self?.showSettings?(.general) }
        updater.devices = { [weak self] in
            (self?.coordinator?.status.snapshot.devices ?? []).map {
                UpdateInstallPolicy.Device(key: "\($0.endpoint) \(String(describing: $0.id))", name: $0.name ?? "a device")
            }
        }
        updater.pairing = { [weak self] in
            if case .open? = self?.coordinator?.status.snapshot.remote?.pairing { return true }
            return false
        }
        updater.hold = { [weak self] on in self?.coordinator?.holdNewSessions(on) ?? 0 }
        permissions.captureRefused = { [weak self] in self?.coordinator?.status.snapshot.screenRecordingOff == true }
    }

    nonisolated static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unbundled" }

    /// Starts the host: the same coordinator as the CLI, under the AppKit loop that is already
    /// running, asking for no permission at launch. Never exits on an error.
    func start() {
        // Sill.app's code in a folder that is not a .app (a renamed copy, a link to its executable):
        // one line on why it takes no test hook. Nothing for Sill.app where it belongs, or the bare binary.
        if let note = AppIdentity.note(Self.launchIdentity) { print(note) }
        // How the last run ended, when it did not quit (LastRun, issue #380).
        if Self.bundled { LastRun.Store.begin() }
        observePresentation()
        // The lock notifications: the ask rule's second witness that this Mac is locked
        // (SessionLock), beside the session dictionary the CLI has alone.
        SessionLock.shared.watchNotifications()
        // Sill Camera is fed only while this account is on the Mac's screen (CameraSink's note; the hang of 2026-12-21).
        SessionLock.shared.onScreen = { [cameraSink] here in cameraSink.accountOnScreen(here) }
        // A stuck Sill that an update's watcher still watches is that watcher's (ReopenPolicy's update).
        Reopener.whileUpdating { UpdateInstaller.readNote(AppUpdater.pendingNote) != nil }
        Task { @MainActor in
            do {
                // The identity before the coordinator: its TXT record (the tag, and `p` for Require
                // pairing) goes into the first Bonjour registration, and the home door speaks TLS
                // with it. A keychain failure leaves the home door closed and remote access
                // unavailable, not the app (docs/home-pairing-plan.md §6.1).
                let remote = makeRemoteAccess()
                settings.config.requirePairing = launchRequirePairing(remote)
                settings.config.cablePairsByItself = launchCablePairing(remote)
                // The window lists carry this Sill's version, when it has one (the bare binary's
                // "dev" does not parse): later devices can tell which Mac to update.
                // Sill.app keeps the guard for #380 (DisplayMakeGuard: Application Support and its defaults); the bare
                // binary, a test host, only under SILL_TEST_MAKE_GUARD.
                let c = try StreamCoordinator(config: settings.config, synthetic: synthetic, appKitLoop: true, remote: remote,
                                              homePairing: true, testHooks: !Self.bundled,
                                              hostVersion: SillVersion(Self.version) != nil ? Self.version : nil,
                                              displayGuard: Self.bundled,
                                              // Sill Microphone's feed: Sill.app's own, whose bundle ID alone the plug-in
                                              // takes it from (docs/microphone-plan.md §3.2); never a synthetic host's.
                                              microphoneFeed: Self.bundled && !synthetic, cameraOutput: cameraSink)
                c.keepRunningOnListenerFailure()
                coordinator = c
                // Files to a device (docs/files-plan.md §7.5): a device's Get Files from ‹Mac›… shows Sill's Open
                // panel, which FileHub closes for its own reasons. Set before the start, so the first window
                // list says the Mac gives files (`files` 2).
                c.onFilesPick = { [filePanels, weak c] id, name, transfer, view in
                    filePanels.pick(device: id, name: StatusText.shortName(name), transfer: transfer, view: view, coordinator: c)
                }
                c.onFilesPickClosed = { [filePanels] id, transfer in filePanels.close(device: id, transfer: transfer) }
                c.onFilesPickMoved = { [filePanels] id, transfer, display in filePanels.follow(device: id, transfer: transfer, display: display) }
                wireSettings(to: c)
                // A device's change goes through HostSettings like a menu click: saved (only the keys
                // it changed) and shown live in Settings and the menu. Laid over settings.config, never
                // over the host's value: over the away quality for a device away from home, which
                // never changes the home one (docs/remote-bundle-plan.md §5). No validated(): the host
                // accepted only menu values, and validating here would rewrite unrelated hand-set
                // keys (which save(changedFrom:) would then write).
                // What a new person picked in the first-time setup on their device (SetupCarry) comes the same way, only for what
                // nobody chose here, and is a choice from then on, the default itself included.
                c.unchosenSettings = { [settings] in settings.unchosen }
                c.onDeviceSettingsChange = { [settings] change, away in
                    if change.firstSetup == true { settings.choose(firstSetup: change) }
                    settings.config = away ? settings.config.applyingAway(change) : settings.config.applying(change)
                    return settings.config
                }
                // Direct Wireless Connection is used (DirectUse): no hint that it isn't.
                c.onDirectSession = { [settings] in settings.directUsed() }
                // The app icon a paired device shows, for the menu bar's (issue #495).
                c.onDeviceIcon = { [settings, weak remote] key, icon in
                    settings.deviceIconHeard(icon, from: key, paired: Set(remote?.pairedPrefixes ?? []))
                }
                // Not in HostConfig (it moves no listener): handed over on its own.
                remote.setAddressName(settings.remoteAddressName)
                settings.onAddressNameChange = { [settings, weak remote] in remote?.setAddressName(settings.remoteAddressName) }
                // This Mac's name for Sill (Settings › General): before the first registration, then at once.
                c.setMacName(settings.macName)
                settings.onMacNameChange = { [settings, weak c] in c?.setMacName(settings.macName) }
                await c.start(preselect: nil, promptForPermissions: false)
                let terminal = TerminalPairingServer(model: self)
                terminal.start()
                terminalPairing = terminal
                agents = AgentHost.server(for: self)
                agents?.start()
                // Sill Camera, once the host is up: with the switch on, the launch's activation request (an
                // active Sill Camera answers at once) and Sill's feed; with it off, nothing.
                applyCameraSwitch()
                Stats.shared.startPrinting()
                print("Sill \(Self.version) (\(Self.build)) running from \(Bundle.main.bundlePath); log file \(HostLog.shared.fileURL?.path ?? "none")")
                // Off by default, and worth seeing in a log someone sends (issue #108).
                if settings.showPairingWindowToScreenSharing { print(PairingWindowSharing.line(on: true)) }
                onboardIfNeeded()
                // This Sill's host is up: the copy an update replaced (kept until now so it could be put
                // back) and anything else earlier updates left go. Not when the host could not start: the
                // copy before may be the way back.
                updater.afterHostUp()
            } catch {
                startupError = "\(error)"
                print("Sill couldn’t start: \(error)")
                updater.hostDidNotStart()
            }
            // Never before the host is up, and also when it could not start: a newer Sill may be the fix.
            startUpdates()
        }
    }

    /// One path from the controls to the host, synchronous: the host's target equals settings.config at every
    /// main-actor turn, so a device's change and a menu click never undo each other. Sill Camera's installation and
    /// feed follow the switch after it, and the feed's status comes to the main actor for Settings › Streaming.
    private func wireSettings(to c: StreamCoordinator) {
        settings.onChange = { [settings, weak c, weak self] in
            c?.setTarget(settings.config)
            self?.applyCameraSwitch()
            settings.noteDirectUse()
        }
        settings.noteDirectUse()
        cameraSink.onStatus = { [weak self] status in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.cameraSinkStatus = status } }
        }
    }

    // MARK: Sill Camera

    /// Use iPhone and iPad cameras to Sill Camera's installation and Sill's feed into it, once the host is up and at
    /// each change (the host's receiver follows the switch itself, through setTarget). Off asks macOS nothing.
    private func applyCameraSwitch() {
        guard coordinator != nil else { return }
        cameraSink.setFillsUpright(settings.config.cameraFillsUpright)
        let on = settings.config.deviceCamera
        guard on != cameraSwitchApplied else { return }
        cameraSwitchApplied = on
        cameraSink.setEnabled(on)
        camera.switchChanged(on)
    }

    /// Remove Sill Camera… (Settings › Streaming), the one way Sill removes it: the feed stops first, so nothing feeds
    /// Sill Camera while macOS removes it (and may ask for an administrator); then the request, whose one line says so;
    /// then the switch, which finds Sill Camera's side already off and writes no "stays installed" line.
    func removeSillCamera() {
        cameraSink.setEnabled(false)
        camera.remove()
        settings.config.deviceCamera = false
    }

    /// What Settings › Streaming's camera section says: the switch, Sill Camera's installation and feed, and the app
    /// using it with a device's camera (the status card's camera field).
    var cameraState: CameraExtensionState {
        let device = coordinator?.status.snapshot.devices.first { $0.camera != nil }
        let use = device.map { CameraExtensionPolicy.Use(app: $0.camera, device: StatusText.shortName($0.name ?? $0.endpoint)) }
        // Turned on before the host is up (or between two of its turns): starting, as it will be.
        if settings.config.deviceCamera, !camera.model.switchOn { return .starting }
        return CameraExtensionPolicy.shown(camera.model, sink: cameraSinkStatus, use: use)
    }

    // MARK: Updates

    /// The update check's schedule and the Mac waking (its switch is wired from `init`).
    private func startUpdates() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updates.systemDidWake() }
        }
        updates.start()
        // An offer the last check stored, with the switch on: the rule decides at once (it never repeats an
        // attempt within its own spacing, so a relaunch is no loop). With Use nightly builds on, the nightly is
        // read first, only while the daily check is on.
        updater.checkAnswered(atLaunch: true)
    }

    // MARK: Pairing and remote access

    /// The Mac's identity and trust list, and Require pairing beside them: a keychain in Sill.app,
    /// picked by IdentityStorePlan (docs/keychain-plan.md). An entitled Developer ID build (a
    /// provisioning profile embedded, so it holds a `keychain-access-groups` entitlement) uses the
    /// data-protection keychain, which no other process can pre-create or read; any other real
    /// Sill.app — a development build, or a release with no profile — uses the legacy login keychain.
    /// A test never touches a keychain: `--synthetic` keeps them in memory, and so does the bare
    /// SillMenuBar binary, whose ad hoc signature changes with every build. TEST ONLY: the bare
    /// binary with `--synthetic` (a test host) keeps them in SILL_TEST_REMOTE_DIR (a 0700 directory)
    /// instead; a real Sill.app ignores it with a line (a caller could hand it a trust list of its
    /// own).
    private func makeRemoteAccess() -> RemoteAccess {
        let store = makeIdentityStore()
        let remote = RemoteAccess(store: store)
        if let problem = remote.identityProblem { print("Remote access unavailable: \(problem)") }
        // The version the connect screen shows beside the Mac's row (#496): a nightly's build too; none for "dev".
        let nightly = Bundle.main.object(forInfoDictionaryKey: "SillChannel") as? String == UpdateManifest.nightlyTag
        remote.advertisedVersion = VersionTXT.value(version: Self.version, build: Self.build, nightly: nightly)
        remote.restoreSeen(settings.remoteDevicesSeen())
        remote.onSeen = { [weak self, weak remote] prefix, at, route in
            let keep = Set(remote?.pairedPrefixes ?? [])
            self?.settings.rememberRemoteDevice(prefix, at: at, route: route, keep: keep)
        }
        remote.onPairingOffer = { [weak self] offer in self?.pairingOffered(offer) }
        // A device paired by itself over the USB cable: the notice, once per pairing.
        remote.onCablePaired = { [weak self] name, fingerprint in self?.showCableNotice?(CableNotice(name: name, fingerprint: fingerprint)) }
        // Asked on this Mac before a device on the cable is paired (Pair over the USB cable without asking off).
        remote.onCableQuestion = { [weak self] question in self?.showCableQuestion?(question) }
        return remote
    }

    /// The identity store IdentityStorePlan names for this launch (docs/keychain-plan.md), and one
    /// log line saying which keychain the identity is in and why. SILL_TEST_REMOTE_DIR is honoured
    /// only for a test host and otherwise ignored with a line, as before.
    private func makeIdentityStore() -> IdentityStore {
        let dir = ProcessInfo.processInfo.environment["SILL_TEST_REMOTE_DIR"].flatMap { $0.isEmpty ? nil : $0 }
        let choice = IdentityStorePlan.choose(bundled: Self.bundled, synthetic: synthetic,
                                              entitledAccessGroup: Self.entitledKeychainAccessGroup(), testRemoteDir: dir)
        if dir != nil, case .testDirectory = choice {} else if dir != nil {
            print("SILL_TEST_REMOTE_DIR ignored: only a test host takes it (one that does not advertise and is not Sill.app itself).")
        }
        switch choice {
        case .dataProtection(let group):
            // The strong keychain: no other process can pre-create or read these items. Logged so a
            // release build can be confirmed hardened (and Noah's on-device pass can read it back).
            print("Remote access: the identity is in the data-protection keychain (access group \(group)).")
            return KeychainIdentityStore(accessGroup: group)
        case .legacy:
            // No keychain-access-groups entitlement (a development build, or a release with no
            // embedded provisioning profile): the login keychain, the profile-free fallback. Said in
            // the log so a build that should have hardened but did not is visible.
            print("Remote access: the identity is in the login keychain (no keychain-access-groups entitlement — a development build, or a release with no embedded provisioning profile; docs/keychain-plan.md).")
            return KeychainIdentityStore()
        case .memory:
            return MemoryIdentityStore()
        case .testDirectory(let path):
            do { return try FileIdentityStore(directory: URL(fileURLWithPath: path)) }
            catch { print("SILL_TEST_REMOTE_DIR=\(path) ignored: \(error)"); return MemoryIdentityStore() }
        }
    }

    /// The `keychain-access-groups` entitlement the running binary actually holds, from its own
    /// signature — the first group ending in the app's suffix, else the first. Nil for any build
    /// without an embedded provisioning profile (every development and ad hoc build reads its own
    /// entitlement as nil, measured 2026-09-27), which is exactly the signal to use the legacy store.
    /// This reads only this process's own entitlements; it authenticates nothing about other apps.
    static func entitledKeychainAccessGroup() -> String? {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "keychain-access-groups" as CFString, nil) else { return nil }
        if let groups = value as? [String], !groups.isEmpty {
            return groups.first { $0.hasSuffix(".me.saffer.sill.mac") } ?? groups.first
        }
        if let group = value as? String, !group.isEmpty { return group }
        return nil
    }

    /// Require pairing at launch, from the identity store beside the trust list: on when it was
    /// never saved (an existing install comes up on), and never from UserDefaults, where any process
    /// of this user could turn it off (docs/home-pairing-plan.md §6.5). The bare binary also takes
    /// `-requirePairing YES|NO` and saves it in its own store (memory, or the test directory);
    /// Sill.app ignores the argument with a line.
    private func launchRequirePairing(_ remote: RemoteAccess) -> Bool {
        let stored = remote.storedRequirePairing()
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: "requirePairing") != nil else { return stored }
        if Self.bundled {
            print("requirePairing ignored: Sill.app keeps Require pairing with its paired devices, never in its defaults or arguments; change it in Settings › Devices.")
            return stored
        }
        let wanted = defaults.bool(forKey: "requirePairing")
        // Off only once saved; on in any case (the safe side).
        if remote.saveRequirePairing(wanted) != nil, !wanted { return stored }
        return wanted
    }

    /// Settings › Devices' Require pairing (and the bare binary's -SillSetAfter): saved with the
    /// trust list first, then applied through `settings.config`, the one path to the host (the TXT
    /// record's `p`, and a goodbye to every unpaired device when it turns on). Turning it off takes
    /// effect only once saved: a save that fails leaves it on, with the keychain line in the pane.
    /// Turning it on always takes effect, for this run at least.
    func setRequirePairing(_ on: Bool) {
        guard on != settings.config.requirePairing else { requirePairingProblem = nil; return }
        guard let remote else { return }
        if let problem = remote.saveRequirePairing(on) {
            requirePairingProblem = RequirePairingProblem(wanted: on, reason: problem)
            guard on else { return }
        } else {
            requirePairingProblem = nil
        }
        settings.config.requirePairing = on
    }

    /// Pair over the USB cable without asking at launch, as Require pairing: from the identity store, off when it was never
    /// saved; the bare binary also takes `-pairOverCable YES|NO`, which Sill.app ignores with a line.
    private func launchCablePairing(_ remote: RemoteAccess) -> Bool {
        let stored = remote.storedCablePairing()
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: "pairOverCable") != nil else { return stored }
        if Self.bundled {
            print("pairOverCable ignored: Sill.app keeps Pair over the USB cable without asking with its paired devices, never in its defaults or arguments; change it in Settings › Devices.")
            return stored
        }
        let wanted = defaults.bool(forKey: "pairOverCable")
        // On only once saved; off in any case.
        if remote.saveCablePairing(wanted) != nil, wanted { return stored }
        return wanted
    }

    /// Settings › Devices' Pair over the USB cable without asking (and -SillSetAfter): saved with the trust list first. On
    /// takes effect only once saved; off always does, for this run at least.
    func setCablePairing(_ byItself: Bool) {
        guard byItself != settings.config.cablePairsByItself else { cablePairingProblem = nil; return }
        guard let remote else { return }
        if let problem = remote.saveCablePairing(byItself) {
            cablePairingProblem = RequirePairingProblem(wanted: byItself, reason: problem)
            guard !byItself else { return }
        } else {
            cablePairingProblem = nil
        }
        settings.config.cablePairsByItself = byItself
    }

    /// Allow or Don't Allow in the question's window. Nil when done; otherwise why the device was not saved.
    func answerCableQuestion(_ id: Int, allow: Bool) -> String? {
        remote?.answerCableQuestion(id, allow: allow)
    }

    /// The host's remote access, once the coordinator is up.
    var remote: RemoteAccess? { coordinator?.remote }

    /// Send Files to ‹device›… in the menu: the Open panel, its files to that device.
    func sendFiles(to target: HostStatusSnapshot.FileTarget) {
        filePanels.send(to: target, coordinator: coordinator)
    }

    /// Pair iPhone or iPad… (the menu, the panes, -SillPairAfter): opens a pairing window, or
    /// brings the open one forward with its code (one a device opened becomes the remote door's too).
    func pairDevice() {
        // A window up already comes forward at once; the offer made again (with addresses, when a
        // device opened it) follows once the remote door's port and addresses are known.
        _ = bringPairingForward?()
        remote?.openPairing(requestedBy: nil)
    }

    /// `Sill --pair-code` (TerminalPairing): the window the menu's item opens, or the open one's code again, without
    /// bringing Sill forward (the offer shows quietly, `pairingShowsQuietly`).
    func pairFromTerminal() {
        remote?.openPairing(requestedBy: nil)
    }

    /// The menu's "‹device› Wants to Pair": its window forward while it shows the code ("A code is
    /// showing."), else a window opened on the Mac, asked by that device ("Click to show a code.",
    /// or after the Mac was unlocked), which the request then follows (RemoteAccess: it ends when
    /// that window closes, or when the device pairs).
    func showPairingRequest(name: String, showing: Bool) {
        if showing, bringPairingForward?() == true { return }
        remote?.openPairing(requestedBy: name)
    }

    /// The pairing window was closed, or its Cancel clicked: the code dies with it.
    func cancelPairing() {
        remote?.cancelPairing()
    }

    /// Remove in the pane (and -SillUnpairAfter). Nil when done; otherwise why the device is still
    /// paired (the keychain could not be written), and its "last connected" stays too.
    @discardableResult
    func removeDevice(_ id: String) -> String? {
        let prefix = coordinator?.status.snapshot.remote?.paired.first { $0.id == id }?.keyPrefix
        if let problem = remote?.remove(fingerprint: id) { return problem }
        if let prefix {
            settings.forgetRemoteDevice(prefix)
            settings.forgetDeviceIcon(prefix)
        }
        return nil
    }

    /// The device the menu bar icon follows now, by the name this Mac shows it with ("iPhone"); nil while it follows none
    /// (the switch off, nothing said yet), or before the paired devices are read.
    var menuBarIconDevice: String? {
        guard settings.menuBarIconFollows, let key = settings.deviceIcons.latest?.key else { return nil }
        return coordinator?.status.snapshot.remote?.paired.first { $0.keyPrefix == key }.map { StatusText.shortName($0.name) }
    }

    func renameDevice(_ id: String, to name: String) {
        remote?.rename(fingerprint: id, to: name)
    }

    /// Settings › Devices' Use “‹own›”: the device's own name again (DeviceNames.usingOwn).
    func useDeviceOwnName(_ id: String) {
        remote?.useOwnName(fingerprint: id)
    }

    /// The pairing window's Turn On Remote Access: the Mac user's click. A pairing never turns it
    /// on by itself.
    func turnOnRemoteAccess() {
        settings.config.remoteAccess = true
    }

    /// An offer from the host: the window shows it. TEST ONLY: with the file store (--synthetic
    /// and SILL_TEST_REMOTE_DIR) the link and the code are also left in its directory, mode 0600,
    /// for a test client to read. Never printed: the print shadow copies stdout into Sill.log.
    private func pairingOffered(_ offer: RemoteAccess.PairingOffer) {
        if let dir = remote?.testDirectory {
            try? FileIdentityStore.writePrivate(Data(offer.url.utf8), to: dir.appendingPathComponent("pairing.url"))
            try? FileIdentityStore.writePrivate(Data(offer.code.utf8), to: dir.appendingPathComponent("pairing.code"))
        }
        // A terminal that asked for a code (`Sill --pair-code`) gets this one; the window shows it too, in front
        // but without taking the keyboard from whoever may be at the Mac.
        pairingShowsQuietly = terminalPairing?.offered(offer) ?? false
        showPairing?(offer)
        pairingShowsQuietly = false
    }

    // MARK: Status

    /// Recomputes the presentation now and again after anything it read changes: the host's
    /// snapshot, the coordinator appearing, the permissions, a startup error. Observation fires
    /// once, before the change lands, so each change hops to the next main-actor turn, re-reads
    /// the permissions (a revoked one shows with the status change it causes) and re-arms.
    private func observePresentation() {
        let next = withObservationTracking {
            currentPresentation()
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.permissions.refreshStatus()
                self?.observePresentation()
            }
        }
        publish(next)
    }

    private func currentPresentation() -> StatusPresentation {
        StatusText.present(snapshot: coordinator?.status.snapshot ?? HostStatusSnapshot(),
                           permissions: PermissionState(screenRecording: permissions.screenRecording,
                                                        accessibility: permissions.accessibility),
                           startupError: startupError, hasCoordinator: coordinator != nil, now: Date(),
                           virtualDesktopOn: settings.config.virtualDesktop, camera: cameraState,
                           pairingWindowShown: settings.showPairingWindowToScreenSharing)
    }

    /// The older-device item ends 10 minutes after the connection it tells of, when nothing else
    /// need change: work the presentation out again then. (The "Wants to Pair" item's 5 minutes end
    /// in the host, which publishes.)
    private func scheduleExpiry() {
        let end = coordinator?.status.snapshot.remote?.olderDeviceAt?.addingTimeInterval(StatusText.olderDeviceShownFor)
        guard end != presentationExpiryAt else { return }       // the once-a-second stats change nothing here
        presentationExpiryAt = end
        presentationExpiry?.cancel()
        presentationExpiry = nil
        guard let end else { return }
        let left = end.timeIntervalSinceNow
        guard left > 0 else { return }
        presentationExpiry = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(left + 0.5))
            guard !Task.isCancelled, let self else { return }
            self.publish(self.currentPresentation())
        }
    }

    private func publish(_ next: StatusPresentation) {
        if next != presentation || loggedStatus == nil {
            presentation = next
            onPresentation?(next)
        }
        // One line per change of header or explanation; tests grep for "Status:".
        let line = next.subtitle.map { "\(next.header) — \($0)" } ?? next.header
        if line != loggedStatus {
            loggedStatus = line
            print("Status: \(line)")
        }
        let snapshot = coordinator?.status.snapshot
        // The devices that said their screen, kept for the Virtual Desktop's custom sizes (Settings › Displays, part B).
        settings.rememberDevices(snapshot?.virtualDesktop.devices ?? [])
        holdAppNapOff(devices: snapshot?.devices.count ?? 0, remote: snapshot?.remoteDeviceCount ?? 0,
                      files: snapshot?.fileTransfers ?? 0, lockWait: (snapshot?.privacyLock.pending ?? false) || (snapshot?.privacyDark ?? false))
        // A device restarts the automatic update's quiet wait (it installs only once none has been connected for a while).
        updater.devicesChanged(snapshot?.devices.count ?? 0)
        scheduleExpiry()
    }

    private enum NapHold { case none, connected, remote, files, lockWait }

    /// App Nap would coalesce this windowless app's timers once it is in the background, among
    /// them the 30 ms link keepalive ticks that keep a device's Wi-Fi out of power save, and the
    /// 2026-09-22 stutter would be back. So while a device is connected Sill holds a
    /// latency-critical activity, which still lets the Mac sleep when idle: a device at home can
    /// wake it (Bonjour Sleep Proxy) or walk over. A device connected from away cannot, so while
    /// one is, the activity is `.userInitiated`, which also keeps the Mac from idle sleep (the
    /// display may still sleep; docs/remote-access-plan.md §6.5). So too while a device's files are on
    /// their way (`files`, docs/files-plan.md §7.1), at home too: an idle sleep would cut the transfer off.
    /// With no device left, while Lock this Mac when the last device leaves waits (or confirms its lock), and while this Mac's screen
    /// is still dark (Darken this Mac's screen's wait, or its hold for the lock:
    /// `lockWait`), an
    /// activity that only keeps App Nap off, so the waits' half-second ticks are not
    /// coalesced into a late lock or a late light, nor the dark's once-a-second beats into a watchdog's false alarm
    /// (PrivacyWatchdog); the Mac may still sleep when idle. Switching ends one activity and
    /// begins
    /// the other.
    private func holdAppNapOff(devices: Int, remote: Int, files: Int = 0, lockWait: Bool) {
        let want: NapHold = remote > 0 ? .remote : files > 0 ? .files
            : (devices > 0 ? .connected : (lockWait ? .lockWait : .none))
        guard want != napHold else { return }
        if let activity = napActivity {
            ProcessInfo.processInfo.endActivity(activity)
            napActivity = nil
        }
        napHold = want
        switch want {
        case .remote:
            napActivity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical],
                                                                reason: "Sill is serving a device connected from away")
        case .files:
            napActivity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical],
                                                                reason: "Sill is taking a device's files")
        case .connected:
            napActivity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
                                                                reason: "Sill is serving a connected device")
        case .lockWait:
            napActivity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep],
                                                                reason: "Sill locks this Mac, or lights its screen, shortly after the last device left")
        case .none:
            break
        }
    }

    /// First launch, or any launch until the user closes Settings on it: when a permission is
    /// missing, Settings opens on Permissions. The test pattern needs none.
    private func onboardIfNeeded() {
        permissions.refresh()
        guard !synthetic, !permissions.allGranted, !settings.permissionsOnboardingDismissed else { return }
        showSettings?(.permissions)
    }
}
