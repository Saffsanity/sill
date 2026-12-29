import Foundation
import Observation
import SillHostCore
import StreamProtocol

/// The app's settings: the host's knobs (`config`) and a few facts the UI remembers, all in
/// UserDefaults (the bundle's domain, me.saffer.sill.mac; the bare SillMenuBar binary's is
/// "SillMenuBar"). Main actor, like everything that shows or changes them.
///
/// One path to the host: the menu, the Settings panes, the debug hooks and connected devices (through
/// the coordinator's `onDeviceSettingsChange`, which the model points here) all assign `config`.
/// Its didSet saves what changed and calls `onChange`, which the model points at
/// `StreamCoordinator.setTarget`, synchronously, so the host's target and `config` never disagree
/// between two main-actor turns. No sliders anywhere: one change is one apply and at most one
/// restart.
///
/// Defaults are registered from `HostConfig.app`: the CLI's (`HostConfig.standard`) with the virtual
/// display and Send Audio on (Noah, 2026-10-27) and Native Touch (2026-12-26), so a fresh install streams like the CLI with
/// `--virtual-display --audio`. A Mac with no screen's display (`headlessDisplay`) is on in both.
/// Registered, never written: a key a change saved always wins over them (`virtualDisplay` 0 stays
/// off whatever the default), and launch arguments override for one run without being saved
/// (`-maxFPS 60`, `-virtualDisplay 0`), because a save writes only the keys a change touched. Launch
/// at login is not stored here: SMAppService is its source of truth (LoginItem.swift).
///
/// Remote Access, its port and the internet switch are the Mac's alone: they come from here (the
/// menu, the Remote Access pane, -SillSetAfter), never from a device. The trust list, the keys and
/// Require pairing never live here: any process of the same user can write these defaults
/// (KeychainIdentityStore; docs/home-pairing-plan.md §6.5). `config.requirePairing` only carries
/// the stored value to the host (AppModel.setRequirePairing), and `save(changedFrom:)` never writes it.
///
/// Away from home (docs/remote-bundle-plan.md §5): the away quality is saved under its own keys,
/// `awayBitrate` and `awayCaptureScale`, never over `bitrate` and `captureScale`; a device away sets
/// it, and so does Settings › Streaming's "Away from home" section. Until the first change the keys do
/// not exist (`defaults read … awayBitrate` says so), which is how Low · Standard reads.
///
/// `updateCheck` (automatic update checks) is here too, outside HostConfig: it moves no listener and
/// no pipeline. What the checks found is UpdateChecker's own (updateLastCheck, updateETag,
/// updateLatestTag, updateLatestURL, in the same defaults). So is `showPairingWindowToScreenSharing`
/// (Settings › Devices, issue #108): only the pairing window reads it, never the host, and it lives
/// here rather than beside Require pairing because it lets no device in (PairingWindowSharing).
@MainActor @Observable
final class HostSettings {
    enum Key {
        static let maxFPS = "maxFPS", captureScale = "captureScale", bitrate = "bitrate"
        static let awayBitrate = "awayBitrate", awayCaptureScale = "awayCaptureScale"
        static let prioritizeSpeed = "prioritizeSpeed", virtualDisplay = "virtualDisplay", directWireless = "directWireless"
        /// Whether Direct Wireless is used (DirectUse): since when not, and that its hint was answered.
        static let directUnusedSince = "directUnusedSince", directHintAnswered = "directHintAnswered"
        static let remoteAccess = "remoteAccess", remotePort = "remotePort", internetAccess = "internetAccess"
        static let remoteAddressName = "remoteAddressName", remoteDevicesSeen = "remoteDevicesSeen"
        static let settingsTab = "settingsTab", permissionsOnboardingDismissed = "permissionsOnboardingDismissed"
        static let askedScreenRecording = "askedScreenRecording", askedAccessibility = "askedAccessibility"
        static let logShowsStats = "logShowsStats"
        static let updateCheck = "updateCheck"
        static let macName = "macName"
        static let shareClipboard = "shareClipboard"
        static let shareClipboardImages = "shareClipboardImages"
        static let sendAudio = "sendAudio"
        /// Set at the first launch of a build that asks `HostConfig.sendAudioToSave` (issue #419).
        static let sendAudioSettled = "sendAudioSettled"
        static let offConsoleView = "offConsoleView"
        static let lockAfterSession = "lockAfterSession"
        static let lockSleepsDisplay = "lockSleepsDisplay"
        static let lockOnlyAfterAway = "lockOnlyAfterAway"
        static let lockWait = "lockWait"
        static let darkenScreen = "darkenScreen", darkenOnlyAway = "darkenOnlyAway", darkenKeysLock = "darkenKeysLock"
        static let headlessDisplay = "headlessDisplay"
        static let virtualDesktop = "virtualDesktop"
        static let virtualDesktopSize = "virtualDesktopSize", virtualDesktopHz = "virtualDesktopHz"
        static let darkenWait = "darkenWait", darkenHidesPointer = "darkenHidesPointer"
        static let virtualDesktopApps = "virtualDesktopApps"
        static let fillPicture = "fillPicture"
        static let followsFullScreenApps = "followsFullScreenApps"
        /// HDR (HostConfig.hdr): "off" or "pq"; "hlg", which a test build of 2026-12-23 could save, is SDR.
        static let hdr = "hdr"
        static let virtualDesktopWait = "virtualDesktopWait"
        static let virtualDesktopOnlyWhileShown = "virtualDesktopOnlyWhileShown"
        static let virtualDesktopMirrored = "virtualDesktopMirrored"
        static let darkenCoversDrops = "darkenCoversDrops", darkenVoiceOverLocks = "darkenVoiceOverLocks"
        static let lockNotAfterUnlockHere = "lockNotAfterUnlockHere"
        static let darkenSilencesSpeakers = "darkenSilencesSpeakers"
        static let virtualDesktopDevices = "virtualDesktopDevices"
        static let deviceMicrophone = "deviceMicrophone"
        static let deviceCamera = "deviceCamera"
        static let cameraFillsUpright = "cameraFillsUpright"
        /// Share files with devices (docs/files-plan.md §9) and where they are kept (a folder's path; none for
        /// Downloads › Sill).
        static let shareFiles = "shareFiles"
        static let unlockByDevices = "unlockByDevices"
        static let shortcutsByDevices = "shortcutsByDevices"
        static let filesFolder = "filesFolder"
        static let syncFolder = "syncFolder"
        /// Use iPhone and iPad controllers (docs/game-controller-plan.md): off unless turned on.
        static let deviceControllers = "deviceControllers"
        /// Native Touch (NativeTouchPolicy): on unless turned off.
        static let nativeTouch = "nativeTouch"
        static let showPairingWindowToScreenSharing = "showPairingWindowToScreenSharing"
        static let terminalPairing = "terminalPairing"
        /// The menu bar icon (issue #495): whether it matches the last device's app icon, the one chosen here, and what
        /// each paired device said.
        static let menuBarIconFollows = "menuBarIconFollows", menuBarIcon = "menuBarIcon", deviceIcons = "deviceIcons"
    }

    var config: HostConfig {
        didSet {
            guard config != oldValue else { return }
            save(changedFrom: oldValue)
            readUnchosen()
            onChange?()
        }
    }
    /// Whether Direct Wireless Connection is used (DirectUse), for the hint that it isn't. Written only once the app runs
    /// (`noteDirectUse`), so a preview changes nothing.
    private(set) var directUse: DirectUse {
        didSet {
            guard directUse != oldValue else { return }
            if let since = directUse.unusedSince { defaults.set(since.timeIntervalSince1970, forKey: Key.directUnusedSince) } else { defaults.removeObject(forKey: Key.directUnusedSince) }
            defaults.set(directUse.answered, forKey: Key.directHintAnswered)
        }
    }
    var directHintDue: Bool { config.directWireless && directUse.hintDue(now: Date()) }

    /// The setting as it is now: at launch, and after every change of `config`.
    func noteDirectUse() { directUse.setting(on: config.directWireless, now: Date()) }
    /// A device is connected directly.
    func directUsed() { directUse.used(now: Date()) }
    /// The hint's buttons.
    func answerDirectHint(turnOff: Bool) {
        directUse.answered = true
        if turnOff { config.directWireless = false }
    }

    /// The settings nobody has chosen on this Mac, of those a new person may pick on their device first (SetupCarry, kind 16's
    /// `unchosen`): what the app itself never saved, so neither a registered default nor a launch argument counts as a choice.
    private(set) var unchosen: [String] = SetupCarry.carried
    /// Read again after each save.
    private func readUnchosen() {
        let domain = defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName) ?? [:]
        let now = SetupCarry.unchosen(saved: Set(domain.keys))
        if now != unchosen { unchosen = now }
    }
    /// A new person's answer from their device, taken: saved as the choice it is before `config` takes it, since `save` writes only
    /// what changed, and an answer that is the default would leave no mark and the next device could turn it round.
    func choose(firstSetup change: HostSettingsChange) {
        if let v = change.virtualDesktop { defaults.set(v, forKey: Key.virtualDesktop) }
        readUnchosen()
    }

    /// Called after `config` changed and was saved, on the main actor, before the assignment returns.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    /// The Settings tab shown last, reopened next time.
    var settingsTab: SettingsTab { didSet { defaults.set(settingsTab.rawValue, forKey: Key.settingsTab) } }
    /// The user closed the onboarding Settings window while a permission was still missing: later
    /// launches (a login item, say) only mark the status item. Cleared once both are allowed.
    var permissionsOnboardingDismissed: Bool { didSet { defaults.set(permissionsOnboardingDismissed, forKey: Key.permissionsOnboardingDismissed) } }
    /// The system's permission alerts appear once per app; after that, Allow… opens System Settings.
    var askedScreenRecording: Bool { didSet { defaults.set(askedScreenRecording, forKey: Key.askedScreenRecording) } }
    var askedAccessibility: Bool { didSet { defaults.set(askedAccessibility, forKey: Key.askedAccessibility) } }
    /// The Log window shows the once-a-second stats and client lines.
    var logShowsStats: Bool { didSet { defaults.set(logShowsStats, forKey: Key.logShowsStats) } }

    /// The devices this Mac knows, as the Virtual Desktop's budget counts them (part B: VirtualDesktopBudget.Device, each
    /// device that connected and said its screen, by its name, the newest kept), for Settings › Displays' Custom…: what may
    /// be typed (the largest budget among them, VirtualDesktopBudget.ceiling) and which get a size as it is and which
    /// scaled. Saved as JSON under `virtualDesktopDevices`; empty on a Mac that has seen none (the largest current iPad's
    /// budget is then the ceiling). Forgotten with Sill's settings.
    private(set) var knownDevices: [VirtualDesktopBudget.Device] = []

    /// Keeps `devices` (the host's connected ones that said their screen) among the known: by name, the newest screen and
    /// rate kept, at most 24 (the oldest dropped). Saved only when something changed.
    func rememberDevices(_ devices: [VirtualDesktopBudget.Device]) {
        guard !devices.isEmpty else { return }
        var next = knownDevices
        for d in devices {
            next.removeAll { $0.name == d.name }
            next.append(d)
        }
        if next.count > 24 { next.removeFirst(next.count - 24) }
        guard next != knownDevices else { return }
        knownDevices = next
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: Key.virtualDesktopDevices) }
    }

    /// The router's dynamic DNS name for the internet switch ("home.example.net", or with ":port"
    /// when the router forwards another outside port); "" for none. Not in HostConfig: it changes
    /// no listener, only the addresses devices learn (`RemoteAccess.setAddressName`).
    var remoteAddressName: String {
        didSet {
            guard remoteAddressName != oldValue else { return }
            defaults.set(remoteAddressName, forKey: Key.remoteAddressName)
            onAddressNameChange?()
        }
    }
    @ObservationIgnored var onAddressNameChange: (@MainActor () -> Void)?
    /// This Mac's name for Sill (Settings › General's Name; docs/names-plan.md): what every iPhone and iPad and the
    /// network list it as, "" for the computer name. Not in HostConfig: it moves no pipeline, only the name the
    /// host gives (StreamCoordinator.setMacName). `-macName X` sets it for one run without saving.
    var macName: String {
        didSet {
            guard macName != oldValue else { return }
            defaults.set(macName, forKey: Key.macName)
            onMacNameChange?()
        }
    }
    @ObservationIgnored var onMacNameChange: (@MainActor () -> Void)?
    /// "Check for updates automatically" (Settings › General): once a day, GitHub's releases feed
    /// (UpdateChecker). On by default; `-updateCheck 0` turns it off for one run without saving.
    var updateCheck: Bool {
        didSet {
            guard updateCheck != oldValue else { return }
            defaults.set(updateCheck, forKey: Key.updateCheck)
            print("Update check: automatic checks \(updateCheck ? "on" : "off").")
            onUpdateCheckChange?()
        }
    }
    @ObservationIgnored var onUpdateCheckChange: (@MainActor () -> Void)?

    /// "Show the pairing window to screen sharing" (Settings › Devices; issue #108): Screen Sharing,
    /// Apple Remote Desktop and VNC apps show the pairing window, its QR code and its code, so a Mac
    /// used through them can pair (PairingWindowSharing). Off by default; a window already open
    /// follows a change at once (the app delegate's hook). `-showPairingWindowToScreenSharing 1`
    /// turns it on for one run without saving.
    var showPairingWindowToScreenSharing: Bool {
        didSet {
            guard showPairingWindowToScreenSharing != oldValue else { return }
            defaults.set(showPairingWindowToScreenSharing, forKey: Key.showPairingWindowToScreenSharing)
            print(PairingWindowSharing.line(on: showPairingWindowToScreenSharing))
            onPairingWindowSharingChange?()
        }
    }
    @ObservationIgnored var onPairingWindowSharingChange: (@MainActor () -> Void)?

    /// "Pair from the terminal" (Settings › Devices; issue #180, TerminalPairing): `Sill --pair-code` in Terminal
    /// or over SSH shows a pairing code after this Mac's password. On unless set: a Mac nobody can see has no other
    /// way to turn it on. Read at each request, so a change takes effect for the next one. `-terminalPairing 0`
    /// turns it off for one run without saving.
    var terminalPairing: Bool {
        didSet {
            guard terminalPairing != oldValue else { return }
            defaults.set(terminalPairing, forKey: Key.terminalPairing)
            print(TerminalPairing.Log.switchLine(on: terminalPairing))
        }
    }
    /// "Match the menu bar icon to your iPhone or iPad" (Settings › General; issue #495): the menu bar shows the drawing of
    /// the app icon the paired device that connected last has on its Home Screen (MenuBarIcon.shown). On by default; a Mac
    /// no device has told its icon shows the original, as ever. Turned off with nothing chosen here yet, the drawing on
    /// show stays: it changes only when the person picks one.
    var menuBarIconFollows: Bool {
        didSet {
            guard menuBarIconFollows != oldValue else { return }
            defaults.set(menuBarIconFollows, forKey: Key.menuBarIconFollows)
            if !menuBarIconFollows, menuBarIconChosen == nil {
                menuBarIconChosen = MenuBarIcon.shown(follows: true, chosen: nil, devices: deviceIcons)   // tells the menu bar
            } else {
                onMenuBarIconChange?()
            }
        }
    }
    /// The icon chosen here, shown while it does not follow; nil until one is.
    var menuBarIconChosen: MenuBarIcon? {
        didSet {
            guard menuBarIconChosen != oldValue else { return }
            defaults.set(menuBarIconChosen?.rawValue, forKey: Key.menuBarIcon)
            onMenuBarIconChange?()
        }
    }
    /// What each paired device last said of its app icon, the last one at the end. For the drawing alone, never trust.
    private(set) var deviceIcons: DeviceIcons {
        didSet {
            guard deviceIcons != oldValue else { return }
            defaults.set(deviceIcons.saved, forKey: Key.deviceIcons)
            onMenuBarIconChange?()
        }
    }
    /// The drawing the menu bar shows now.
    var menuBarIcon: MenuBarIcon { MenuBarIcon.shown(follows: menuBarIconFollows, chosen: menuBarIconChosen, devices: deviceIcons) }
    /// The menu bar's drawing may have changed (StatusItemController, which draws it only when it has).
    @ObservationIgnored var onMenuBarIconChange: (@MainActor () -> Void)?

    /// A paired device said its app icon, at connect or as it changed (StreamCoordinator.onDeviceIcon).
    func deviceIconHeard(_ icon: String, from keyPrefix: String, paired: Set<String>) {
        deviceIcons.heard(icon, from: keyPrefix, paired: paired)
    }

    /// Drops the icon of a device that was removed.
    func forgetDeviceIcon(_ keyPrefix: String) {
        deviceIcons.forget(keyPrefix)
    }

    /// Under Darken this Mac's screen (Settings › Devices; docs/privacy-mode-plan.md, part 2): only while a device is
    /// away from home (on by default) or whenever one is connected. Kept while darkening is off, so turning it on again
    /// keeps the choice; while it is on, a change is the host's at once (`config.darkenScreen`, DarkenPolicy.scope).
    var darkenOnlyAway: Bool {
        didSet {
            guard darkenOnlyAway != oldValue else { return }
            defaults.set(darkenOnlyAway, forKey: Key.darkenOnlyAway)
            if config.darkenScreen != .off { config.darkenScreen = DarkenPolicy.scope(on: true, onlyAway: darkenOnlyAway) }
        }
    }

    /// Darken this Mac's screen, on or off (its switch), keeping the scope under it.
    var darkenScreenOn: Bool {
        get { config.darkenScreen != .off }
        set { config.darkenScreen = DarkenPolicy.scope(on: newValue, onlyAway: darkenOnlyAway) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let base = HostConfig.app
        // An update keeps what its user had (issue #419): a Mac coming from 0.5.x, which had no Send
        // Audio, keeps it off; one on 0.6.x and a fresh install get the default. Before `register`, so
        // the keys read here are only what was saved (and launch arguments).
        if let v = HostConfig.sendAudioToSave(saved: defaults.object(forKey: Key.sendAudio) as? Bool,
                                              settled: defaults.bool(forKey: Key.sendAudioSettled),
                                              lastReleaseSeen: defaults.string(forKey: UpdatePolicy.Stored.tagKey)) {
            defaults.set(v, forKey: Key.sendAudio)
            print("Send Audio: off, as before the update; turn it on in the menu to hear the Mac on your devices.")
        }
        defaults.set(true, forKey: Key.sendAudioSettled)
        // Native Touch's hidden switch, from before Settings had one: what it said becomes the switch's, once, then the key goes.
        if defaults.object(forKey: NativeTouchSettings.formerKey) != nil {
            if let v = NativeTouchSettings.toSave(former: defaults.bool(forKey: NativeTouchSettings.formerKey),
                                                  saved: defaults.object(forKey: Key.nativeTouch) as? Bool) {
                defaults.set(v, forKey: Key.nativeTouch)
            }
            defaults.removeObject(forKey: NativeTouchSettings.formerKey)
        }
        defaults.register(defaults: [
            Key.maxFPS: base.maxFPS,
            Key.captureScale: Double(base.captureScale),
            Key.bitrate: base.bitrate,
            Key.awayBitrate: base.awayBitrate,
            Key.awayCaptureScale: Double(base.awayCaptureScale),
            Key.prioritizeSpeed: base.prioritizeSpeed,
            // On, unlike the CLI (Noah, 2026-10-27): an install that never set the key streams a picked
            // window from the virtual display; one whose user or device turned it off keeps it off.
            Key.virtualDisplay: base.virtualDisplay,
            // Off, like the CLI: an existing install has no key, so it stops asking for AWDL.
            Key.directWireless: base.directWireless,
            // Off, and the internet switch too: only the Mac's own user widens exposure.
            Key.remoteAccess: base.remoteAccess,
            Key.remotePort: base.remotePort,
            Key.internetAccess: base.internetAccess,
            Key.remoteAddressName: "",
            Key.macName: "",
            Key.updateCheck: true,
            // On, like the CLI: each device has its own switch.
            Key.shareClipboard: base.shareClipboard,
            // On, like the CLI: the Mac owner's veto on images; each device's Include Images is off until
            // turned on, the one opt-in.
            Key.shareClipboardImages: base.shareClipboardImages,
            // On, unlike the CLI (Noah, 2026-10-27: "Send Audio should be on by default"); a saved key
            // wins. The Mac keeps playing its own sound too.
            Key.sendAudio: base.sendAudio,
            // Off, like the CLI: a Mac off console shows nothing of this session unless its user says so here.
            Key.offConsoleView: base.offConsoleView,
            // Off, like the CLI: a Mac locks by itself after a device leaves only once its user says so here.
            Key.lockAfterSession: base.lockAfterSession,
            // Under it (shown while it is on): its display off with the lock, and every session counting (the plan's
            // open decisions 6 and 5), as the CLI.
            Key.lockSleepsDisplay: base.lockSleepsDisplay,
            Key.lockOnlyAfterAway: base.lockOnlyAfterAway,
            // Wait before locking (Noah, 2026-12-08: "a choice of 5 or 30 like darkening has"): 30 s, the lock's only wait
            // before, like the CLI. Seconds, as saved: a value that is neither reads as 30. A key no Sill for Mac saved
            // before, so every Mac's lock waits as it did until its user picks 5.
            Key.lockWait: base.lockWait.rawValue,
            // Sync the Sill Folder with Devices (docs/files-sync-plan.md): off, a first try Noah turns on to try it.
            Key.syncFolder: false,
            // Off, like the CLI: a Mac's screen goes dark while a device uses it only once its user says so here. Under
            // it (shown while it is on): only while a device is away from home, and a key or click locking the Mac (the
            // plan's open decisions 2 and 3).
            Key.darkenScreen: base.darkenScreen != .off,
            Key.darkenOnlyAway: true,
            Key.darkenKeysLock: base.darkenKeysLock,
            // On, like the CLI (Noah on #61: a Mac with no screen gets a display of its own); a saved key wins, so a
            // Mac whose user turned it off in Settings › Virtual Display (#380's stops, a #333 monitor) keeps it off.
            Key.headlessDisplay: base.headlessDisplay,
            // Off, like the CLI (Noah, 2026-11-11: the Virtual Desktop off by default); a saved key wins.
            Key.virtualDesktop: base.virtualDesktop,
            // Its size and rate the device's (Noah, 2026-11-18), as the CLI's; a saved choice wins.
            Key.virtualDesktopSize: base.virtualDesktopSize,
            Key.virtualDesktopHz: base.virtualDesktopHz,
            // Under it too: dark 5 s after the last device leaves (or 30), the pointer hidden on the black (Noah,
            // 2026-11-24). Seconds, as saved: a value that is neither reads as 5.
            Key.darkenWait: base.darkenWait.rawValue,
            Key.darkenHidesPointer: base.darkenHidesPointer,
            // On, like the CLI (Noah, 2026-11-29: "a settings toggle (on by default)"): apps picked from a device's Apps list
            // open on the Virtual Desktop while it shows it; a saved key wins.
            Key.virtualDesktopApps: base.virtualDesktopApps,
            // On, like the CLI (issue #518): an app that can't go as small as the picture fills it; a saved key wins.
            Key.fillPicture: base.fillPicture,
            // On, like the CLI (Noah, 2026-12-25): the device follows from one app in full screen to the one it brings forward.
            Key.followsFullScreenApps: base.followsFullScreenApps,
            // Off, like the CLI (Noah, 2026-12-23: "HDR should default to off for time being also"); a word it does not know is off too.
            Key.hdr: base.hdr.rawValue,
            // On, like the CLI with an identity: a paired device's files, kept in Downloads › Sill.
            Key.shareFiles: base.shareFiles,
            Key.unlockByDevices: base.unlockByDevices,
            // On, like the CLI: a paired device can use the whole Mac, its Shortcuts app too; a saved key wins.
            Key.shortcutsByDevices: base.shortcutsByDevices,
            // Off, like the CLI: a device's controller becomes a game controller here only once turned on.
            Key.deviceControllers: base.deviceControllers,
            // On, unlike the CLI, which can make no touchscreen (Noah, 2026-12-26: "it should default to on for native touch"):
            // a device chooses it under Touch Mode, and nothing is made before one does. A saved key wins.
            Key.nativeTouch: base.nativeTouch,
            // Kept 30 s once its devices are gone (or 5), unlike the CLI (Noah, 2026-12-26; 5 s from 2026-11-29 until then).
            // Seconds, as saved: a value that is neither reads as 30. Saved only when its picker changes, so a Mac whose user
            // never touched it goes to 30, and one whose user picked a wait keeps it.
            Key.virtualDesktopWait: base.virtualDesktopWait.rawValue,
            // Off, like the CLI (Noah, 2026-12-24): it stays while a device that showed it is connected.
            Key.virtualDesktopOnlyWhileShown: base.virtualDesktopOnlyWhileShown,
            Key.virtualDesktopMirrored: base.virtualDesktopMirrored,
            // Run 9 of PR #400, on like the CLI: 30 s after a dropped connection, VoiceOver starting locks the dark Mac,
            // and the lock spares a visit unlocked here at the Mac (with darkening on).
            Key.darkenCoversDrops: base.darkenCoversDrops,
            Key.darkenVoiceOverLocks: base.darkenVoiceOverLocks,
            Key.lockNotAfterUnlockHere: base.lockNotAfterUnlockHere,
            // Off (Noah, 2026-11-29: "switch that is off until someone turns it on"): turning it on asks for System Audio
            // Recording.
            Key.darkenSilencesSpeakers: base.darkenSilencesSpeakers,
            // Off, like the CLI: nothing of a device's microphone until this Mac's user turns it on, which the
            // Settings pane of Sill Microphone (the microphone plan's next part) does.
            Key.deviceMicrophone: base.deviceMicrophone,
            // Off, like the CLI's (which has no camera at all): Use iPhone and iPad cameras installs Sill Camera into
            // macOS, so it starts off, and off asks macOS nothing (docs/camera-plan.md §10).
            Key.deviceCamera: base.deviceCamera,
            Key.cameraFillsUpright: base.cameraFillsUpright,
            // Off: whoever can see this Mac's screen remotely could read a code (PairingWindowSharing).
            Key.showPairingWindowToScreenSharing: false,
            // On: it asks for this Mac's password, and a Mac nobody can see could not turn it on (TerminalPairing).
            Key.terminalPairing: true,
            // On (issue #495): nothing changes in the menu bar until a paired device with another icon connects.
            Key.menuBarIconFollows: true,
        ])
        var saved = HostConfig(maxFPS: SettingsChoices.today(defaults.integer(forKey: Key.maxFPS)),
                            captureScale: CGFloat(defaults.double(forKey: Key.captureScale)),
                            bitrate: defaults.integer(forKey: Key.bitrate),
                            awayBitrate: defaults.integer(forKey: Key.awayBitrate),
                            awayCaptureScale: CGFloat(defaults.double(forKey: Key.awayCaptureScale)),
                            prioritizeSpeed: defaults.bool(forKey: Key.prioritizeSpeed),
                            virtualDisplay: defaults.bool(forKey: Key.virtualDisplay),
                            directWireless: defaults.bool(forKey: Key.directWireless),
                            remoteAccess: defaults.bool(forKey: Key.remoteAccess),
                            remotePort: defaults.integer(forKey: Key.remotePort),
                            internetAccess: defaults.bool(forKey: Key.internetAccess),
                            // Never a default or a launch argument: it lives with the trust list
                            // (the identity store), from which AppModel reads it at launch, before
                            // the host starts, and to which the Devices pane saves it.
                            requirePairing: base.requirePairing,
                            shareClipboard: defaults.bool(forKey: Key.shareClipboard),
                            sendAudio: defaults.bool(forKey: Key.sendAudio),
                            shareClipboardImages: defaults.bool(forKey: Key.shareClipboardImages),
                            offConsoleView: defaults.bool(forKey: Key.offConsoleView),
                            lockAfterSession: defaults.bool(forKey: Key.lockAfterSession),
                            lockSleepsDisplay: defaults.bool(forKey: Key.lockSleepsDisplay),
                            lockOnlyAfterAway: defaults.bool(forKey: Key.lockOnlyAfterAway),
                            darkenScreen: DarkenPolicy.scope(on: defaults.bool(forKey: Key.darkenScreen),
                                                             onlyAway: defaults.bool(forKey: Key.darkenOnlyAway)),
                            darkenKeysLock: defaults.bool(forKey: Key.darkenKeysLock),
                            headlessDisplay: defaults.bool(forKey: Key.headlessDisplay),
                            virtualDesktop: defaults.bool(forKey: Key.virtualDesktop),
                            virtualDesktopSize: defaults.string(forKey: Key.virtualDesktopSize) ?? base.virtualDesktopSize,
                            virtualDesktopHz: defaults.integer(forKey: Key.virtualDesktopHz),
                            darkenWait: HostConfig.DarkenWait(rawValue: defaults.integer(forKey: Key.darkenWait)) ?? base.darkenWait,
                            darkenHidesPointer: defaults.bool(forKey: Key.darkenHidesPointer),
                            virtualDesktopApps: defaults.bool(forKey: Key.virtualDesktopApps),
                            shareFiles: defaults.bool(forKey: Key.shareFiles),
                            filesFolder: defaults.string(forKey: Key.filesFolder).flatMap { $0.isEmpty ? nil : $0 },
                            darkenCoversDrops: defaults.bool(forKey: Key.darkenCoversDrops),
                            darkenVoiceOverLocks: defaults.bool(forKey: Key.darkenVoiceOverLocks),
                            lockNotAfterUnlockHere: defaults.bool(forKey: Key.lockNotAfterUnlockHere),
                            virtualDesktopWait: HostConfig.VirtualDesktopWait(rawValue: defaults.integer(forKey: Key.virtualDesktopWait))
                                ?? base.virtualDesktopWait,
                            darkenSilencesSpeakers: defaults.bool(forKey: Key.darkenSilencesSpeakers),
                            lockWait: HostConfig.LockWait(rawValue: defaults.integer(forKey: Key.lockWait)) ?? base.lockWait,
                            syncFolder: defaults.bool(forKey: Key.syncFolder),
                            unlockByDevices: defaults.bool(forKey: Key.unlockByDevices),
                            deviceControllers: defaults.bool(forKey: Key.deviceControllers),
                            deviceMicrophone: defaults.bool(forKey: Key.deviceMicrophone),
                            // Use iPhone and iPad cameras (Settings › Streaming; docs/camera-plan.md §10): the Mac's
                            // alone, never set by a device.
                            deviceCamera: defaults.bool(forKey: Key.deviceCamera),
                            // As Require pairing: from the identity store, never from here.
                            cablePairsByItself: base.cablePairsByItself,
                            cameraFillsUpright: defaults.bool(forKey: Key.cameraFillsUpright)).validated()
        saved.virtualDesktopOnlyWhileShown = defaults.bool(forKey: Key.virtualDesktopOnlyWhileShown)
        saved.virtualDesktopMirrored = defaults.bool(forKey: Key.virtualDesktopMirrored)
        saved.fillPicture = defaults.bool(forKey: Key.fillPicture)
        saved.followsFullScreenApps = defaults.bool(forKey: Key.followsFullScreenApps)
        saved.shortcutsByDevices = defaults.bool(forKey: Key.shortcutsByDevices)
        saved.hdr = HDRChoice.read(defaults.string(forKey: Key.hdr))
        saved.nativeTouch = defaults.bool(forKey: Key.nativeTouch)
        config = saved
        darkenOnlyAway = defaults.bool(forKey: Key.darkenOnlyAway)
        let unusedSince = defaults.double(forKey: Key.directUnusedSince)
        directUse = DirectUse(unusedSince: unusedSince > 0 ? Date(timeIntervalSince1970: unusedSince) : nil,
                              answered: defaults.bool(forKey: Key.directHintAnswered))
        remoteAddressName = defaults.string(forKey: Key.remoteAddressName) ?? ""
        macName = defaults.string(forKey: Key.macName) ?? ""
        updateCheck = defaults.bool(forKey: Key.updateCheck)
        showPairingWindowToScreenSharing = defaults.bool(forKey: Key.showPairingWindowToScreenSharing)
        terminalPairing = defaults.bool(forKey: Key.terminalPairing)
        menuBarIconFollows = defaults.bool(forKey: Key.menuBarIconFollows)
        // A name saved by a later Sill for Mac that this one has no drawing of: nothing chosen.
        menuBarIconChosen = defaults.string(forKey: Key.menuBarIcon).flatMap(MenuBarIcon.init(rawValue:))
        deviceIcons = DeviceIcons(saved: defaults.stringArray(forKey: Key.deviceIcons) ?? [])
        settingsTab = defaults.string(forKey: Key.settingsTab).flatMap(SettingsTab.init(rawValue:)) ?? .general
        permissionsOnboardingDismissed = defaults.bool(forKey: Key.permissionsOnboardingDismissed)
        askedScreenRecording = defaults.bool(forKey: Key.askedScreenRecording)
        askedAccessibility = defaults.bool(forKey: Key.askedAccessibility)
        logShowsStats = defaults.bool(forKey: Key.logShowsStats)
        // Saved by a later Sill for Mac in a form this one cannot read: none known, as on a Mac that has seen no device.
        knownDevices = defaults.data(forKey: Key.virtualDesktopDevices)
            .flatMap { try? JSONDecoder().decode([VirtualDesktopBudget.Device].self, from: $0) } ?? []
        readUnchosen()
    }

    /// Writes only the keys that changed, so a launch-argument override of another key is not
    /// made permanent by an unrelated change.
    private func save(changedFrom old: HostConfig) {
        if config.maxFPS != old.maxFPS { defaults.set(config.maxFPS, forKey: Key.maxFPS) }
        if config.captureScale != old.captureScale { defaults.set(Double(config.captureScale), forKey: Key.captureScale) }
        if config.bitrate != old.bitrate { defaults.set(config.bitrate, forKey: Key.bitrate) }
        if config.awayBitrate != old.awayBitrate { defaults.set(config.awayBitrate, forKey: Key.awayBitrate) }
        if config.awayCaptureScale != old.awayCaptureScale { defaults.set(Double(config.awayCaptureScale), forKey: Key.awayCaptureScale) }
        if config.prioritizeSpeed != old.prioritizeSpeed { defaults.set(config.prioritizeSpeed, forKey: Key.prioritizeSpeed) }
        if config.virtualDisplay != old.virtualDisplay { defaults.set(config.virtualDisplay, forKey: Key.virtualDisplay) }
        if config.directWireless != old.directWireless { defaults.set(config.directWireless, forKey: Key.directWireless) }
        if config.remoteAccess != old.remoteAccess { defaults.set(config.remoteAccess, forKey: Key.remoteAccess) }
        if config.remotePort != old.remotePort { defaults.set(config.remotePort, forKey: Key.remotePort) }
        if config.internetAccess != old.internetAccess { defaults.set(config.internetAccess, forKey: Key.internetAccess) }
        if config.shareClipboard != old.shareClipboard { defaults.set(config.shareClipboard, forKey: Key.shareClipboard) }
        if config.shareClipboardImages != old.shareClipboardImages { defaults.set(config.shareClipboardImages, forKey: Key.shareClipboardImages) }
        if config.sendAudio != old.sendAudio { defaults.set(config.sendAudio, forKey: Key.sendAudio) }
        if config.offConsoleView != old.offConsoleView { defaults.set(config.offConsoleView, forKey: Key.offConsoleView) }
        if config.lockAfterSession != old.lockAfterSession { defaults.set(config.lockAfterSession, forKey: Key.lockAfterSession) }
        if config.lockSleepsDisplay != old.lockSleepsDisplay { defaults.set(config.lockSleepsDisplay, forKey: Key.lockSleepsDisplay) }
        if config.lockOnlyAfterAway != old.lockOnlyAfterAway { defaults.set(config.lockOnlyAfterAway, forKey: Key.lockOnlyAfterAway) }
        if config.lockWait != old.lockWait { defaults.set(config.lockWait.rawValue, forKey: Key.lockWait) }
        if config.darkenScreen != old.darkenScreen {
            defaults.set(config.darkenScreen != .off, forKey: Key.darkenScreen)
            // A scope set whole (`-SillSetAfter '… darkenScreen=any'`) is the switch under it too.
            if config.darkenScreen != .off, darkenOnlyAway != (config.darkenScreen == .away) { darkenOnlyAway = config.darkenScreen == .away }
        }
        if config.darkenKeysLock != old.darkenKeysLock { defaults.set(config.darkenKeysLock, forKey: Key.darkenKeysLock) }
        if config.headlessDisplay != old.headlessDisplay { defaults.set(config.headlessDisplay, forKey: Key.headlessDisplay) }
        if config.virtualDesktop != old.virtualDesktop { defaults.set(config.virtualDesktop, forKey: Key.virtualDesktop) }
        if config.virtualDesktopSize != old.virtualDesktopSize { defaults.set(config.virtualDesktopSize, forKey: Key.virtualDesktopSize) }
        if config.virtualDesktopHz != old.virtualDesktopHz { defaults.set(config.virtualDesktopHz, forKey: Key.virtualDesktopHz) }
        if config.darkenWait != old.darkenWait { defaults.set(config.darkenWait.rawValue, forKey: Key.darkenWait) }
        if config.darkenHidesPointer != old.darkenHidesPointer { defaults.set(config.darkenHidesPointer, forKey: Key.darkenHidesPointer) }
        if config.virtualDesktopApps != old.virtualDesktopApps { defaults.set(config.virtualDesktopApps, forKey: Key.virtualDesktopApps) }
        if config.hdr != old.hdr { defaults.set(config.hdr.rawValue, forKey: Key.hdr) }
        if config.fillPicture != old.fillPicture { defaults.set(config.fillPicture, forKey: Key.fillPicture) }
        if config.followsFullScreenApps != old.followsFullScreenApps {
            defaults.set(config.followsFullScreenApps, forKey: Key.followsFullScreenApps)
        }
        if config.shareFiles != old.shareFiles { defaults.set(config.shareFiles, forKey: Key.shareFiles) }
        if config.syncFolder != old.syncFolder { defaults.set(config.syncFolder, forKey: Key.syncFolder) }
        if config.unlockByDevices != old.unlockByDevices { defaults.set(config.unlockByDevices, forKey: Key.unlockByDevices) }
        if config.shortcutsByDevices != old.shortcutsByDevices { defaults.set(config.shortcutsByDevices, forKey: Key.shortcutsByDevices) }
        if config.deviceControllers != old.deviceControllers { defaults.set(config.deviceControllers, forKey: Key.deviceControllers) }
        if config.nativeTouch != old.nativeTouch { defaults.set(config.nativeTouch, forKey: Key.nativeTouch) }
        if config.filesFolder != old.filesFolder {
            if let folder = config.filesFolder { defaults.set(folder, forKey: Key.filesFolder) } else { defaults.removeObject(forKey: Key.filesFolder) }
        }
        if config.virtualDesktopOnlyWhileShown != old.virtualDesktopOnlyWhileShown {
            defaults.set(config.virtualDesktopOnlyWhileShown, forKey: Key.virtualDesktopOnlyWhileShown)
        }
        if config.virtualDesktopMirrored != old.virtualDesktopMirrored { defaults.set(config.virtualDesktopMirrored, forKey: Key.virtualDesktopMirrored) }
        if config.virtualDesktopWait != old.virtualDesktopWait { defaults.set(config.virtualDesktopWait.rawValue, forKey: Key.virtualDesktopWait) }
        if config.darkenCoversDrops != old.darkenCoversDrops { defaults.set(config.darkenCoversDrops, forKey: Key.darkenCoversDrops) }
        if config.darkenVoiceOverLocks != old.darkenVoiceOverLocks { defaults.set(config.darkenVoiceOverLocks, forKey: Key.darkenVoiceOverLocks) }
        if config.lockNotAfterUnlockHere != old.lockNotAfterUnlockHere {
            defaults.set(config.lockNotAfterUnlockHere, forKey: Key.lockNotAfterUnlockHere)
        }
        if config.darkenSilencesSpeakers != old.darkenSilencesSpeakers {
            defaults.set(config.darkenSilencesSpeakers, forKey: Key.darkenSilencesSpeakers)
        }
        if config.deviceMicrophone != old.deviceMicrophone { defaults.set(config.deviceMicrophone, forKey: Key.deviceMicrophone) }
        if config.deviceCamera != old.deviceCamera { defaults.set(config.deviceCamera, forKey: Key.deviceCamera) }
        if config.cameraFillsUpright != old.cameraFillsUpright { defaults.set(config.cameraFillsUpright, forKey: Key.cameraFillsUpright) }
    }

    // MARK: Remote devices seen (display only)

    /// When each paired device last connected from away and how, by its key prefix: the Remote
    /// Access pane's "last connected", kept across launches. Display only, never trust.
    func remoteDevicesSeen() -> [String: (at: Date, route: String)] {
        guard let raw = defaults.dictionary(forKey: Key.remoteDevicesSeen) else { return [:] }
        var out: [String: (at: Date, route: String)] = [:]
        for (prefix, value) in raw {
            guard let entry = value as? [String: Any], let at = entry["at"] as? Double, let route = entry["route"] as? String else { continue }
            out[prefix] = (Date(timeIntervalSince1970: at), route)
        }
        return out
    }

    /// Saves one device's record, at most once a minute per device (a device that reconnects every
    /// few seconds must not write defaults every few seconds), and keeps only `keep` (the paired
    /// devices' prefixes).
    func rememberRemoteDevice(_ prefix: String, at: Date, route: String, keep: Set<String>) {
        var raw = defaults.dictionary(forKey: Key.remoteDevicesSeen) ?? [:]
        if let entry = raw[prefix] as? [String: Any], let last = entry["at"] as? Double,
           at.timeIntervalSince1970 - last < 60, entry["route"] as? String == route { return }
        raw[prefix] = ["at": at.timeIntervalSince1970, "route": route]
        raw = raw.filter { keep.contains($0.key) }
        defaults.set(raw, forKey: Key.remoteDevicesSeen)
    }

    /// Drops the record of a device that was removed.
    func forgetRemoteDevice(_ prefix: String) {
        guard var raw = defaults.dictionary(forKey: Key.remoteDevicesSeen), raw[prefix] != nil else { return }
        raw[prefix] = nil
        defaults.set(raw, forKey: Key.remoteDevicesSeen)
    }
}
