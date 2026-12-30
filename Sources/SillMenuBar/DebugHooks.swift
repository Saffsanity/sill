import AppKit
import SwiftUI
import SillHostCore
import StreamProtocol

/// Test hooks, read from the launch arguments like the iOS app's -SillLayout harness. Each does
/// nothing unless it is passed, so they stay in release builds, where the tests run.
///
///     --synthetic                              the Desktop is a test pattern and nothing is
///                                              advertised, as with the CLI (test clients connect
///                                              to the port in the "Status: Test Pattern Mode" line)
///     -SillLogFile <path>                      log file instead of ~/Library/Logs/Sill/Sill.log
///     -SillSetAfter '<s> key=value[,key=value][; <s> …]'
///                                              change settings s seconds after launch, exactly as
///                                              a control would (maxFPS, captureScale, bitrate,
///                                              awayBitrate, awayCaptureScale,
///                                              prioritizeSpeed, virtualDisplay, directWireless,
///                                              sendAudio, remoteAccess, remotePort, internetAccess,
///                                              shareClipboard, shareClipboardImages, offConsoleView, lockAfterSession,
///                                              lockSleepsDisplay, lockOnlyAfterAway, lockWait=5|30, unlockByDevices,
///                                              shortcutsByDevices,
///                                              darkenScreen=off|away|any, darkenKeysLock,
///                                              darkenHidesPointer, darkenWait=5|30,
///                                              darkenCoversDrops, darkenVoiceOverLocks,
///                                              lockNotAfterUnlockHere, darkenSilencesSpeakers (the bare
///                                              binary only ever says what it would darken),
///                                              headlessDisplay, virtualDesktop,
///                                              virtualDesktopSize=device|main|WxH@S, virtualDesktopHz=0|30|60|80|120,
///                                              virtualDesktopApps, virtualDesktopWait=5|30, virtualDesktopOnlyWhileShown,
///                                              fillPicture, followsFullScreenApps, hdr=sdr|hdr, deviceCamera, cameraFillsUpright,
///                                              remoteAddressName=host[:port],
///                                              updateCheck, showPairingWindowToScreenSharing=0|1,
///                                              terminalPairing=0|1,
///                                              requirePairing=0|1, pairOverCable=0|1). Saved like any change
///                                              (requirePairing and pairOverCable in the identity store: memory, or
///                                              SILL_TEST_REMOTE_DIR)
///     -requirePairing YES|NO                   Require pairing at launch, saved in the identity
///                                              store as the Devices pane saves it
///     -pairOverCable YES|NO                    Pair over the USB cable without asking, the same way
///     -SillPairAfter <s>                       open a pairing window (Pair iPhone or iPad…) s
///                                              seconds after launch. With --synthetic and
///                                              SILL_TEST_REMOTE_DIR the link and the code are
///                                              also left there as pairing.url and pairing.code
///                                              (0600), never printed (the log copies stdout)
///     -SillCancelPairingAfter '<s>[; <s> …]'   close the pairing window as its Cancel does (a
///                                              window a device opened quiets its asker), s
///                                              seconds after launch
///     -SillUnpairAfter <s>                     remove every paired device s seconds after launch
///     -SillCableNoticeAfter <s>                show the notice for a device paired over the USB
///                                              cable (a sample one) s seconds after launch
///     -SillMenuAfter '<s>[; <s> …]'            print the status menu as menu.txt shows it, one
///                                              "SillMenuAfter <s> s: " line per line, s seconds
///                                              after launch (the "‹device› Wants to Pair",
///                                              older-device and "Devices Can’t Connect" items);
///                                              the macOS firewall is asked again first, as the
///                                              menu does when it opens, its answer shown by the
///                                              next print
///     -SillQuitAfter <s>                       Quit (NSApp.terminate) s seconds after launch
///     -SillCameraDryRun '<s> <answer>[; …]'    TEST ONLY: what macOS would answer the dry run's request for Sill
///                                              Camera, s seconds after it (approval, complete, reboot,
///                                              replace:A>B, keep:A, fail:N, disabled, enabled, removed, removefail:N;
///                                              CameraExtensionPolicy.dryRunScript). The bare binary never asks
///                                              macOS anything: its requests and its feed are dry runs, and without
///                                              this it answers as macOS answers a build with no Sill Camera inside
///     -SillUpdateFeed <url>                    the update check asks this feed instead of GitHub:
///                                              a feed on this Mac only (http or https to
///                                              127.0.0.1, ::1 or localhost; anything else is
///                                              ignored with one line). With it any http or https
///                                              release page counts, and test pattern mode checks
///     -SillUpdateNow 1                         one check right after the host starts, as Check Now
///     -SillUpdateVersion <v>                   the version the check compares (the bare binary has
///                                              none, so it never checks without this)
///     -SillUpdateInterval <s>                  the check's 24 hours become s seconds (the hour's
///                                              retry s/24, at least 1 s; the launch delay at most
///                                              s; no jitter)
///     -SillPrintMenuAfter <s>                  print the status menu as it would open (as menu.txt
///                                              draws it, "menu: " before each line) and Settings ›
///                                              General's update and firewall lines, s seconds after
///                                              launch
///     -SillSettingsAfter '<s> <tab>[; <s> <tab> …]'
///                                              open Settings on that tab s seconds after launch,
///                                              as the menu does, and 0.6 s later print the window's
///                                              frame, its pane's whole height and how much shows,
///                                              the visible frame it fits and the cap (issue #59).
///                                              A tab by its name or the start of one (remote,
///                                              general, virtual); close closes the window; report
///                                              prints it as it stands; end scrolls the pane to its
///                                              last row; height=<points> sets
///                                              -SillTestScreenHeight (0: the screen's own) and
///                                              posts the screens' change, as the Dock or a
///                                              display would
///     -SillTestScreenHeight <points>           the Settings window fits the top <points> of its
///                                              screen's visible frame, as if the screen were that
///                                              short with the Dock at its bottom
///     -SillSettingsShot <dir>                  each -SillSettingsAfter step also writes the window
///                                              (title bar, toolbar, pane) to <dir>/settings-<s>s-<tab>.png
///     -SillRenderPreviews <dir>                write the Settings panes (the Devices and Remote
///                                              Access panes in each of their states, General's
///                                              update section in each of its, Streaming's camera
///                                              section in each of its, General with the
///                                              macOS firewall's line and that line alone in each
///                                              of its verdicts), the pairing
///                                              window's states and the cable notice, the thank-you sheet,
///                                              status cards, glyphs and menu.txt to <dir>, then
///                                              exit (no Screen Recording needed: views render
///                                              offscreen; no identity is loaded, no listener)
///
/// These are the bare SillMenuBar binary's (defaults domain "SillMenuBar"; delete it after). Sill.app
/// itself (`AppModel.bundled`: Sill's own code wherever it runs from, AppIdentity) ignores every
/// `-Sill…After` hook, `-requirePairing` and `-pairOverCable`, each with one line (docs/home-pairing-plan.md §6.6):
/// they open, answer or remove pairings, or change what the doors admit, and any process of this
/// user can start Sill.app, or a copy of it, with arguments, which then runs with Sill's Screen
/// Recording and Accessibility grants. `-SillTestScreenHeight` and
/// `-SillSettingsShot` go with `-SillSettingsAfter` and are ignored the same way: Sill.app has no
/// use for them. `--synthetic`, `-SillLogFile`,
/// `-SillRenderPreviews` and the update check's `-SillUpdateFeed`, `-SillUpdateNow`,
/// `-SillUpdateVersion` and `-SillUpdateInterval` stay: they bear on no door and no pairing (a feed
/// on this Mac only).
///
/// The bare binary (and any --synthetic run) never touches the login keychain: its identity lives
/// in SILL_TEST_REMOTE_DIR or in memory (AppModel.makeRemoteAccess).
///
/// The timers are run-loop Timers, never Tasks: NSApp.terminate may run a modal loop, which from
/// a Task would stall the main queue (see AppDelegate).
@MainActor
enum DebugHooks {
    /// Where the log file goes. Read before the app starts (main.swift).
    nonisolated static var logFileURL: URL {
        if let path = UserDefaults.standard.string(forKey: "SillLogFile"), !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        }
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        return library.appendingPathComponent("Logs/Sill/Sill.log")
    }

    /// The timed hooks, which Sill.app itself ignores.
    static let timedHooks = ["SillSetAfter", "SillPairAfter", "SillCancelPairingAfter", "SillUnpairAfter",
                             "SillCableNoticeAfter", "SillMenuAfter", "SillPrintMenuAfter", "SillSettingsAfter", "SillQuitAfter"]
    /// The Settings window's test arguments (issue #59), which Sill.app itself ignores too.
    static let windowHooks = ["SillTestScreenHeight", "SillSettingsShot"]
    /// Sill Camera's TEST ONLY dry run (the bare binary's alone: Sill.app asks macOS for real, or not at all).
    static let cameraHooks = ["SillCameraDryRun"]

    /// TEST ONLY (-SillCameraDryRun, the bare binary's): the dry run's answers (CameraExtensionPolicy.dryRunScript);
    /// nil without it (the default answers), when it does not read (one line), and in Sill.app, which has no dry run.
    static func cameraDryRunScript() -> [(at: Double, event: CameraExtensionPolicy.Event)]? {
        guard !AppModel.bundled, let raw = UserDefaults.standard.string(forKey: "SillCameraDryRun"), !raw.isEmpty else { return nil }
        guard let script = CameraExtensionPolicy.dryRunScript(raw) else {
            print("SillCameraDryRun ignored: it takes '<s> approval|complete|reboot|replace:A>B|keep:A|fail:N|disabled|enabled|removed|removefail:N[; …]'.")
            return nil
        }
        return script
    }

    /// TEST ONLY (-SillTestScreenHeight <points>, and -SillSettingsAfter's height=): the Settings
    /// window fits the top <points> of its screen's visible frame (SettingsWindowFit.visible). Nil in
    /// Sill.app itself, and without it.
    static var testScreenHeight: CGFloat? = {
        guard !AppModel.bundled else { return nil }
        let h = UserDefaults.standard.double(forKey: "SillTestScreenHeight")
        return h > 0 ? CGFloat(h) : nil
    }()

    /// The update check's configuration: GitHub and the plan's schedule, with the running version
    /// from the bundle, unless the test arguments above say otherwise. Read once, when the model is
    /// made; nothing here makes a request.
    static func updateConfiguration(testPattern: Bool) -> UpdateChecker.Configuration {
        let defaults = UserDefaults.standard
        var c = UpdateChecker.Configuration()
        c.testPattern = testPattern
        c.running = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        if let v = defaults.string(forKey: "SillUpdateVersion"), !v.isEmpty { c.running = v }
        if let raw = defaults.string(forKey: "SillUpdateFeed"), !raw.isEmpty {
            if let url = URL(string: raw), UpdatePolicy.isLocalFeed(url) {
                c.feed = url
                c.testFeed = true
            } else {
                print("SillUpdateFeed ignored: only a feed on this Mac (127.0.0.1, ::1 or localhost) is allowed.")
            }
        }
        c.checkAtStart = defaults.bool(forKey: "SillUpdateNow")
        let interval = defaults.double(forKey: "SillUpdateInterval")
        if interval > 0 {
            c.period = interval
            c.retry = max(1, interval / 24)
            c.launchDelay = min(UpdatePolicy.launchDelay, interval)
            c.jitter = 0
        }
        return c
    }

    /// The timed hooks, counted from now (launch). In Sill.app, one line for each that was given.
    static func schedule(model: AppModel) {
        let defaults = UserDefaults.standard
        if AppModel.bundled {
            for name in timedHooks + windowHooks + cameraHooks where defaults.object(forKey: name) != nil {
                print("-\(name) ignored: Sill.app itself takes no test hook (use the bare SillMenuBar binary).")
            }
            return
        }
        if let spec = defaults.string(forKey: "SillSetAfter") {
            for step in spec.split(separator: ";") {
                let parts = step.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
                guard parts.count == 2, let delay = Double(parts[0]) else {
                    print("SillSetAfter: can’t read “\(step)”; expected '<seconds> key=value[,key=value]'")
                    continue
                }
                let changes = parts[1].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                after(delay) {
                    var config = model.settings.config
                    var addressName: String?
                    var requirePairing: Bool?
                    var pairOverCable: Bool?
                    var updateCheck: Bool?
                    var pairingSharing: Bool?
                    var terminalPairing: Bool?
                    var macName: String?
                    for change in changes {
                        // The Mac's name for Sill (docs/names-plan.md, H2): `macName=Kitchen`, `macName=` for none.
                        if change.hasPrefix("macName=") { macName = String(change.dropFirst("macName=".count)); continue }
                        if change.hasPrefix("pairOverCable=") { pairOverCable = change.hasSuffix("=1"); continue }
                        apply(change, to: &config, addressName: &addressName, requirePairing: &requirePairing, updateCheck: &updateCheck,
                              pairingSharing: &pairingSharing, terminalPairing: &terminalPairing)
                    }
                    print("SillSetAfter \(parts[0]) s: \(changes.joined(separator: ", "))")
                    model.settings.config = config    // one assignment: several keys, one apply
                    if let addressName { model.settings.remoteAddressName = addressName }
                    if let macName { model.settings.macName = macName }
                    if let updateCheck { model.settings.updateCheck = updateCheck }
                    if let pairingSharing { model.settings.showPairingWindowToScreenSharing = pairingSharing }
                    if let terminalPairing { model.settings.terminalPairing = terminalPairing }
                    // Through the identity store first, as the Devices pane's switch goes.
                    if let requirePairing { model.setRequirePairing(requirePairing) }
                    if let pairOverCable { model.setCablePairing(pairOverCable) }
                }
            }
        }
        let pairAfter = defaults.double(forKey: "SillPairAfter")
        if pairAfter > 0 {
            after(pairAfter) {
                print("SillPairAfter \(pairAfter) s: opening a pairing window")
                model.pairDevice()
            }
        }
        for delay in times(defaults.string(forKey: "SillCancelPairingAfter")) {
            after(delay) {
                let wasShown = model.closePairingWindow?() ?? false
                if !wasShown { model.cancelPairing() }
                print("SillCancelPairingAfter \(delay) s: \(wasShown ? "closed the pairing window" : "no pairing window on screen; cancelled")")
            }
        }
        let unpairAfter = defaults.double(forKey: "SillUnpairAfter")
        if unpairAfter > 0 {
            after(unpairAfter) {
                let ids = model.coordinator?.status.snapshot.remote?.paired.map(\.id) ?? []
                print("SillUnpairAfter \(unpairAfter) s: removing \(ids.count) paired device\(ids.count == 1 ? "" : "s")")
                for id in ids { model.removeDevice(id) }
            }
        }
        let noticeAfter = defaults.double(forKey: "SillCableNoticeAfter")
        if noticeAfter > 0 {
            after(noticeAfter) {
                print("SillCableNoticeAfter \(noticeAfter) s: showing the cable notice for a sample device")
                model.showCableNotice?(CableNotice(name: "iPad (iPad14,1)", fingerprint: "sample"))
            }
        }
        for delay in times(defaults.string(forKey: "SillMenuAfter")) {
            after(delay) {
                model.permissions.refresh()
                model.coordinator?.checkFirewall()   // as the menu does when it opens; the answer shows at the next
                for line in MenuBuilder.dump(MenuBuilder.entries(for: model), card: model.presentation).split(separator: "\n") {
                    print("SillMenuAfter \(delay) s: \(line)")
                }
            }
        }
        let printAfter = defaults.double(forKey: "SillPrintMenuAfter")
        if printAfter > 0 {
            after(printAfter) {
                model.permissions.refresh()
                model.loginItem.refresh()
                model.coordinator?.checkFirewall()   // as the menu does when it opens
                print("SillPrintMenuAfter \(printAfter) s:")
                let text = MenuBuilder.dump(MenuBuilder.entries(for: model), card: model.presentation)
                for line in text.split(separator: "\n", omittingEmptySubsequences: false) where !line.isEmpty { print("menu: \(line)") }
                print("Settings › General's update line: \(model.updates.pane.line)")
                // The macOS firewall's line as the pane shows it (FirewallRule), with its command.
                let firewall = model.coordinator?.status.snapshot.firewall
                if let firewall, let line = FirewallRule.Copy.paneLine(firewall) {
                    print("Settings › General's firewall line: \(line)\(FirewallRule.Copy.command(firewall).map { " \($0)" } ?? "")")
                } else {
                    print("Settings › General's firewall line: none (\(firewall.map { String(describing: $0) } ?? "not asked yet"))")
                }
            }
        }
        let shots = defaults.string(forKey: "SillSettingsShot").flatMap { $0.isEmpty ? nil : $0 }
            .map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true) }
        if let shots { try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true) }
        for (label, delay, step) in settingsSteps(defaults.string(forKey: "SillSettingsAfter")) {
            after(delay) {
                // Once the layout pass has sized the window.
                @MainActor func report(_ name: String) {
                    after(0.6) {
                        let controller = model.settingsWindowForTests?()
                        print("SillSettingsAfter \(label) s: \(controller?.fitReport() ?? "no Settings window")")
                        if let shots, let controller {
                            let url = shots.appendingPathComponent("settings-\(label)s-\(name).png")
                            print("SillSettingsAfter \(label) s: \(controller.writeShot(to: url) ? "wrote" : "couldn’t write") \(url.path)")
                        }
                    }
                }
                switch step {
                case .close:
                    model.settingsWindowForTests?()?.close()
                    print("SillSettingsAfter \(label) s: closed Settings")
                case .tab(let tab):
                    model.showSettings?(tab)
                    report(tab.rawValue)
                case .report:
                    report("report")
                case .end:
                    let scrolled = model.settingsWindowForTests?()?.scrollPaneToEnd() ?? false
                    print("SillSettingsAfter \(label) s: \(scrolled ? "scrolled the pane to its end" : "no pane to scroll")")
                    report("end")
                case .height(let h):
                    testScreenHeight = h > 0 ? h : nil
                    print("SillSettingsAfter \(label) s: the test screen height is \(h > 0 ? "\(Int(h)) pt" : "the screen's own") now; posting the screens' change")
                    NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
                    report("height\(Int(h))")
                }
            }
        }
        let quitAfter = defaults.double(forKey: "SillQuitAfter")
        if quitAfter > 0 {
            after(quitAfter) {
                print("SillQuitAfter \(quitAfter) s: quitting")
                NSApp.terminate(nil)
            }
        }
    }

    /// A run-loop Timer `delay` seconds from now (the modal-loop rule: never a Task).
    private static func after(_ delay: Double, _ body: @escaping @MainActor () -> Void) {
        let timer = Timer(timeInterval: delay, repeats: false) { _ in
            MainActor.assumeIsolated { body() }
        }
        RunLoop.main.add(timer, forMode: .common)
    }

    private enum SettingsStep { case tab(SettingsTab), close, report, end, height(CGFloat) }

    /// "2 remote; 4 report; 6 height=700; 8 close" (-SillSettingsAfter): each step's seconds as
    /// written, as a number, and what it does. A tab by its raw value or title, or the start of one,
    /// without spaces and in any case; a bad step is skipped with a line.
    private static func settingsSteps(_ spec: String?) -> [(String, Double, SettingsStep)] {
        guard let spec else { return [] }
        return spec.split(separator: ";").compactMap { raw in
            let parts = raw.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1).map(String.init)
            guard parts.count == 2, let delay = Double(parts[0]), delay > 0 else {
                print("SillSettingsAfter: can’t read “\(raw)”; expected '<seconds> <tab or step>'")
                return nil
            }
            let word = parts[1].lowercased().replacingOccurrences(of: " ", with: "")
            if word == "close" { return (parts[0], delay, .close) }
            if word == "report" { return (parts[0], delay, .report) }
            if word == "end" { return (parts[0], delay, .end) }
            if word.hasPrefix("height=") {
                guard let h = Double(word.dropFirst("height=".count)), h >= 0 else {
                    print("SillSettingsAfter: can’t read “\(parts[1])”; expected height=<points>")
                    return nil
                }
                return (parts[0], delay, .height(CGFloat(h)))
            }
            let matches = SettingsTab.allCases.filter {
                $0.rawValue.lowercased().hasPrefix(word) || $0.title.lowercased().replacingOccurrences(of: " ", with: "").hasPrefix(word)
            }
            guard matches.count == 1, let tab = matches.first else {
                print("SillSettingsAfter: “\(parts[1])” is no step: a tab (general, devices, streaming, displays or virtual display, permissions, remote access, or the start of one), close, report, end or height=<points>")
                return nil
            }
            return (parts[0], delay, .tab(tab))
        }
    }

    /// "3; 9.5; 15" (or "3, 9.5"): the times a hook fires; a bad entry is skipped with a line.
    private static func times(_ spec: String?) -> [Double] {
        guard let spec else { return [] }
        return spec.split(whereSeparator: { $0 == ";" || $0 == "," }).compactMap { part in
            let text = part.trimmingCharacters(in: .whitespaces)
            guard let t = Double(text), t > 0 else { print("Debug hook: can’t read “\(text)” as seconds"); return nil }
            return t
        }
    }

    private static func apply(_ change: String, to config: inout HostConfig, addressName: inout String?, requirePairing: inout Bool?,
                              updateCheck: inout Bool?, pairingSharing: inout Bool?, terminalPairing: inout Bool?) {
        let kv = change.split(separator: "=", maxSplits: 1).map(String.init)
        guard kv.count == 2 else { print("SillSetAfter: can’t read “\(change)”"); return }
        let (key, value) = (kv[0], kv[1])
        let flag = ["1", "true", "yes", "on"].contains(value.lowercased())
        switch key {
        case "maxFPS": if let v = Int(value) { config.maxFPS = v }
        case "captureScale": if let v = Double(value) { config.captureScale = CGFloat(v) }
        case "bitrate": if let v = Int(value) { config.bitrate = v }
        case "awayBitrate": if let v = Int(value) { config.awayBitrate = v }
        case "awayCaptureScale": if let v = Double(value) { config.awayCaptureScale = CGFloat(v) }
        case "prioritizeSpeed": config.prioritizeSpeed = flag
        case "virtualDisplay": config.virtualDisplay = flag
        case "directWireless": config.directWireless = flag
        case "sendAudio": config.sendAudio = flag
        case "remoteAccess": config.remoteAccess = flag
        case "remotePort": if let v = Int(value) { config.remotePort = v }
        case "internetAccess": config.internetAccess = flag
        case "shareClipboard": config.shareClipboard = flag
        case "shareClipboardImages": config.shareClipboardImages = flag
        case "offConsoleView": config.offConsoleView = flag
        case "lockAfterSession": config.lockAfterSession = flag
        case "unlockByDevices": config.unlockByDevices = flag
        case "shortcutsByDevices": config.shortcutsByDevices = flag
        case "lockSleepsDisplay": config.lockSleepsDisplay = flag
        case "lockOnlyAfterAway": config.lockOnlyAfterAway = flag
        case "lockWait":
            if let wait = Int(value).flatMap(HostConfig.LockWait.init(rawValue:)) { config.lockWait = wait } else { print("SillSetAfter: lockWait=5 or 30") }
        case "darkenScreen":
            if let scope = HostConfig.Darken(rawValue: value) { config.darkenScreen = scope } else { print("SillSetAfter: darkenScreen=off, away or any") }
        case "darkenKeysLock": config.darkenKeysLock = flag
        case "headlessDisplay": config.headlessDisplay = flag
        case "virtualDesktop": config.virtualDesktop = flag
        case "virtualDesktopSize": config.virtualDesktopSize = value
        case "virtualDesktopHz": if let v = Int(value) { config.virtualDesktopHz = v }
        case "darkenHidesPointer": config.darkenHidesPointer = flag
        case "darkenCoversDrops": config.darkenCoversDrops = flag
        case "darkenVoiceOverLocks": config.darkenVoiceOverLocks = flag
        case "darkenSilencesSpeakers": config.darkenSilencesSpeakers = flag
        case "lockNotAfterUnlockHere": config.lockNotAfterUnlockHere = flag
        case "darkenWait":
            if let wait = Int(value).flatMap(HostConfig.DarkenWait.init(rawValue:)) { config.darkenWait = wait } else { print("SillSetAfter: darkenWait=5 or 30") }
        case "virtualDesktopApps": config.virtualDesktopApps = flag
        case "virtualDesktopOnlyWhileShown": config.virtualDesktopOnlyWhileShown = flag
        case "fillPicture": config.fillPicture = flag
        case "followsFullScreenApps": config.followsFullScreenApps = flag
        case "hdr": if let c = HDRChoice.typed(value) { config.hdr = c } else { print("SillSetAfter: hdr=sdr or hdr") }
        case "shareFiles": config.shareFiles = flag
        case "syncFolder": config.syncFolder = flag
        case "deviceControllers": config.deviceControllers = flag
        case "nativeTouch": config.nativeTouch = flag
        case "deviceMicrophone": config.deviceMicrophone = flag
        case "virtualDesktopWait":
            if let wait = Int(value).flatMap(HostConfig.VirtualDesktopWait.init(rawValue:)) { config.virtualDesktopWait = wait } else { print("SillSetAfter: virtualDesktopWait=5 or 30") }
        case "deviceCamera": config.deviceCamera = flag
        case "cameraFillsUpright": config.cameraFillsUpright = flag
        case "remoteAddressName": addressName = value
        case "requirePairing": requirePairing = flag
        case "updateCheck": updateCheck = flag
        case "showPairingWindowToScreenSharing": pairingSharing = flag
        case "terminalPairing": terminalPairing = flag
        default: print("SillSetAfter: no setting called \(key)")
        }
    }

    // MARK: Previews

    /// -SillRenderPreviews <dir>: renders and exits. Called before anything else starts.
    static func renderPreviewsIfAsked(model: AppModel) {
        guard let dir = UserDefaults.standard.string(forKey: "SillRenderPreviews"), !dir.isEmpty else { return }
        let out = URL(fileURLWithPath: (dir as NSString).expandingTildeInPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let appearances: [(String, NSAppearance.Name)] = [("light", .aqua), ("dark", .darkAqua)]

        // The Devices and Remote Access panes are drawn in each of their states below instead of
        // live (the model has no host here, so they would only ever show "off" and nothing paired).
        // General's update section is fixed at "Not checked yet.", whatever an earlier run stored;
        // its states are drawn alone below.
        let neverChecked = updatePaneSamples()[0].pane
        for tab in SettingsTab.allCases where tab != .remoteAccess && tab != .devices {
            for (name, appearance) in appearances {
                render(SettingsPane(tab: tab, model: model, previewUpdates: neverChecked, previewClipboardAccess: .allowed,
                                    previewLanguage: AppLanguage.name("en"))
                        .background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-\(tab.rawValue)-\(name).png"))
            }
        }
        for sample in devicesPaneSamples() {
            let pane = DevicesPane(status: sample.status, requirePairing: .constant(sample.requirePairing),
                                   cablePairsByItself: .constant(sample.cablePairsByItself),
                                   showPairingWindowToScreenSharing: .constant(sample.showPairingWindowToScreenSharing),
                                   terminalPairing: .constant(sample.terminalPairing),
                                   offConsoleView: .constant(sample.offConsoleView),
                                   lockAfterSession: .constant(sample.lockAfterSession),
                                   lockSleepsDisplay: .constant(sample.lockSleepsDisplay),
                                   lockOnlyAfterAway: .constant(sample.lockOnlyAfterAway),
                                   lockWait: .constant(sample.lockWait),
                                   unlockByDevices: .constant(sample.unlockByDevices),
                                   shortcutsByDevices: .constant(sample.shortcutsByDevices),
                                   darkenScreen: .constant(sample.darkenScreen),
                                   darkenOnlyAway: .constant(sample.darkenOnlyAway),
                                   darkenKeysLock: .constant(sample.darkenKeysLock),
                                   darkenHidesPointer: .constant(sample.darkenHidesPointer),
                                   darkenWait: .constant(sample.darkenWait),
                                   darkenCoversDrops: .constant(sample.darkenCoversDrops),
                                   darkenVoiceOverLocks: .constant(sample.darkenVoiceOverLocks),
                                   lockNotAfterUnlockHere: .constant(sample.lockNotAfterUnlockHere),
                                   darkenSilencesSpeakers: .constant(sample.darkenSilencesSpeakers),
                                   systemAudio: sample.systemAudio,
                                   requirePairingProblem: nil, privacyLock: sample.privacyLock,
                                   accessibility: sample.accessibility,
                                   connections: sample.connections, system: sample.system,
                                   actions: DevicesPane.Actions(), now: previewNow)
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(pane, appearance: appearance, to: out.appendingPathComponent("pane-devices-\(sample.name)-\(name).png"))
            }
        }
        // The card a click on a connected device's line opens (ConnectionCard), its popover's content: connection-card-{safe,
        // olddevice,oldmac,identity,waiting,missing}. Always dark.
        for (name, facts, kind, system) in connectionCardSamples() {
            let side = KeyExchange.Side.mac(device: kind == "iPad" ? "Kitchen iPad" : "iPhone 17 Pro", kind: kind)
            guard let details = ConnectionDetails(facts, side: side, ownSystem: system, now: previewNow) else { continue }
            render(ConnectionCard(details: details, corner: 0)
                    .frame(width: ConnectionCard.width),
                   appearance: appearances[0].1, to: out.appendingPathComponent("connection-card-\(name).png"))
        }
        // Connection Test (docs/connection-test-plan.md): its section with a last test, and the result's sheet, whole and in
        // figures, good and with a weak spot; every figure made up.
        for weak in [false, true] {
            let note = ConnectionTestNote.sample(weak: weak, at: previewNow), kind = weak ? "weak" : "good"
            let section = Form { ConnectionTestSection(last: note, testThisMac: { nil }, now: previewNow) }
                .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(section, appearance: appearance, to: out.appendingPathComponent("connection-test-section-\(kind)-\(name).png"))
                for figures in [false, true] {
                    render(ConnectionTestResult(note: note, now: previewNow, done: {}, figures: figures).background(Color(nsColor: .windowBackgroundColor)),
                           appearance: appearance, to: out.appendingPathComponent("connection-test-\(figures ? "figures" : "result")-\(kind)-\(name).png"))
                }
            }
        }
        // Accessibility's row allowed, and not allowed at each macOS's place (pane-permissions-accessibility-<state>).
        for (state, allowed, place) in [("allowed", true, AccessibilityPlace.protectionOverride), ("macos26", false, .accessibility),
                                        ("macos270", false, .deviceControl), ("macos273", false, .protectionOverride)] {
            for (name, appearance) in appearances {
                render(Form { AccessibilityRow(allowed: allowed, asked: true, place: place) {} }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-permissions-accessibility-\(state)-\(name).png"))
            }
        }
        // Run 9 of PR #400 (AGENT-RULES rule 16): System Audio Recording's row in each state it shows
        // (pane-permissions-audio-<state>); the live pane shows this Mac's own.
        for (state, access) in [("allowed", DarkenPolicy.Speakers.Access.allowed), ("notasked", .notAsked), ("denied", .denied),
                                ("unknown", .unknown)] {
            for (name, appearance) in appearances {
                render(Form {
                    PermissionRow(title: DarkenPolicy.Speakers.rowTitle, allowed: DarkenPolicy.Speakers.rowAllowed(access),
                                  explanation: DarkenPolicy.Speakers.rowExplanation, button: DarkenPolicy.Speakers.rowButton(access)) {}
                }
                .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-permissions-audio-\(state)-\(name).png"))
            }
        }
        // Sponsors and Contributors' sheet (issue #154, ThanksView): the page as it opens, its Done bar included
        // (thanks-<appearance>), at the sheet's width and the whole list's height.
        for (name, appearance) in appearances {
            render(ThanksView(done: {}).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                   appearance: appearance, to: out.appendingPathComponent("thanks-\(name).png"))
        }
        // Virtual Display while Sill's own display shows on a Mac with no working screen (PR #200), and while the
        // guard for #380 holds (pane-virtualDisplay-<state>).
        for (state, status) in noScreenPaneSamples() {
            for (name, appearance) in appearances {
                render(SettingsPane(tab: .virtualDisplay, model: model, previewStatus: status)
                        .background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-virtualDisplay-\(state)-\(name).png"))
            }
        }
        // Displays' Virtual Desktop section in each of its states (phase 2b; pane-virtualDesktop-<state>).
        for sample in virtualDesktopSamples() {
            let section = Form {
                VirtualDesktopSection(on: .constant(sample.on), onlyShown: .constant(sample.onlyShown), wait: .constant(sample.wait),
                                      size: .constant(sample.size), hz: .constant(sample.hz), snapshot: sample.status, accessibility: sample.accessibility,
                                      tryAgain: nil, known: sample.known, hdr: .constant(sample.status.hdr.runs), draft: sample.draft)
            }
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(section, appearance: appearance, to: out.appendingPathComponent("pane-virtualDesktop-\(sample.name)-\(name).png"))
            }
        }
        // General's Language row in the languages Sill has (pane-language-<code>).
        for code in ["en", "ja"] {
            for (name, appearance) in appearances {
                render(Form { LanguageSection(language: AppLanguage.name(code)) }
                        .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-language-\(code)-\(name).png"))
            }
        }
        // General while the macOS firewall blocks Sill's executable (the report's Mac), and the line alone
        // in each verdict that shows one (FirewallRule).
        for (name, appearance) in appearances {
            render(SettingsPane(tab: .general, model: model, previewUpdates: neverChecked, previewClipboardAccess: .allowed,
                                previewFirewall: firewallSamples[0].verdict)
                    .background(Color(nsColor: .windowBackgroundColor)),
                   appearance: appearance, to: out.appendingPathComponent("pane-general-firewall-\(name).png"))
        }
        // What a person at a dark Mac sees on each display (DarkenPolicy's hint, PrivacyCurtain.swift's view at a
        // 1512×982 pt screen's size), drawn offscreen like every preview here: never a window.
        for (hintName, hint) in [("lock", DarkenPolicy.Hint.lock), ("pass", DarkenPolicy.Hint.pass), ("left", DarkenPolicy.Hint.left(5))] {
            let view = CurtainView.preview(size: NSSize(width: 1512, height: 982), hint: hint)
            if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("privacy-hint-\(hintName).png"))
            }
        }
        // Direct Wireless Connection's section: off, on, and with the hint that it isn't used (DirectUse;
        // pane-direct-<state>).
        for (sampleName, on, hint) in [("off", false, false), ("on", true, false), ("unused", true, true)] {
            let section = Form { DirectWirelessSection(on: .constant(on), hint: hint, answer: { _ in }) }
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(section, appearance: appearance, to: out.appendingPathComponent("pane-direct-\(sampleName)-\(name).png"))
            }
        }
        for (sampleName, verdict) in firewallSamples {
            let section = Form { FirewallSection(verdict: verdict) }
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(section, appearance: appearance, to: out.appendingPathComponent("pane-firewall-\(sampleName)-\(name).png"))
            }
        }
        // General's clipboard section in each of macOS's answers (ClipboardPolicy.MacAccess), and with
        // the switch off, when it says nothing of them; Include images on under it, and off
        // ("images-off"), and dimmed with the switch off.
        let clipboardSamples: [(String, Bool, Bool, ClipboardPolicy.MacAccess)] = [
            ("allowed", true, true, .allowed), ("notasked", true, true, .notAsked), ("asks", true, true, .asks),
            ("denied", true, true, .denied), ("off-denied", false, true, .denied), ("images-off", true, false, .allowed),
        ]
        for (sampleName, on, images, access) in clipboardSamples {
            let section = Form { ClipboardSection(shareClipboard: .constant(on), images: .constant(images), access: access) }
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(section, appearance: appearance, to: out.appendingPathComponent("pane-clipboard-\(sampleName)-\(name).png"))
            }
        }
        // Files from devices (docs/files-plan.md §9): the switch on and off, the default folder and another.
        let filesSamples: [(String, Bool, String?)] = [("on", true, nil), ("off", false, nil), ("folder", true, "/Volumes/Stick/From iPad")]
        for (sampleName, on, folder) in filesSamples {
            let section = Form { FilesSection(shareFiles: .constant(on), folderPath: .constant(folder)) }
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(section, appearance: appearance, to: out.appendingPathComponent("pane-files-\(sampleName)-\(name).png"))
            }
        }
        // The Sill Folder (docs/files-sync-plan.md): its switch off and on (pane-sync-<on|off>).
        for (sampleName, on) in [("on", true), ("off", false)] {
            for (name, appearance) in appearances {
                render(Form { SyncFolderSection(syncFolder: .constant(on)) }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-sync-\(sampleName)-\(name).png"))
            }
        }
        // Sill Microphone (docs/microphone-plan.md §10.3): Settings › Streaming's section off, and on in each state
        // (pane-microphone-<state>), one installing and one failed; its row in Settings › Permissions in each state it
        // shows (pane-permissions-microphone-<state>; AGENT-RULES rule 16).
        var micSamples: [(String, Bool, MicrophoneSetup.State, MicrophoneSetup.Action?, String?)] = [("off", false, .missing, nil, nil),
                                                                                                    ("off-installed", false, .setUp, nil, nil)]
        for state in MicrophoneSetup.State.allCases { micSamples.append((state.rawValue, true, state, nil, nil)) }
        micSamples.append(("installing", true, .missing, .install, nil))
        micSamples.append(("failed", true, .missing, nil, MicrophoneSetup.Copy.failed(.install, detail: "The copy’s signature didn’t check out.")))
        for (sampleName, on, state, busy, failure) in micSamples {
            for (name, appearance) in appearances {
                render(Form { MicrophoneSection(on: .constant(on), state: state, busy: busy, failure: failure) }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-microphone-\(sampleName)-\(name).png"))
            }
        }
        for state in MicrophoneSetup.State.allCases where state != .unavailable {
            for (name, appearance) in appearances {
                render(Form { MicrophoneRow(state: state) {} }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-permissions-microphone-\(state.rawValue)-\(name).png"))
            }
        }
        // AGENT-RULES rule 16: Removable Volumes' row in Settings › Permissions in each state
        // (pane-permissions-volumes-<state>; the live pane shows this Mac's own), and the files section with a folder
        // on another disk while it is refused (pane-files-folder-refused).
        for (state, access) in [("allowed", RemovableVolumesPermission.Access.allowed), ("notasked", .notAsked),
                                ("denied", .denied), ("unknown", .unknown)] {
            for (name, appearance) in appearances {
                render(Form { RemovableVolumesRow(access: access) {} }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-permissions-volumes-\(state)-\(name).png"))
            }
        }
        // AGENT-RULES rule 16: the Open key's folders' row (pane-permissions-folders-<state>): none opened yet, one of each,
        // all three opened, and while macOS asks.
        for (state, seen, busy) in [("new", [:], false), ("mixed", ["documents": "opened", "desktop": "failed"], false),
                                    ("opened", ["documents": "opened", "desktop": "opened", "downloads": "opened"], false),
                                    ("asking", ["documents": "opened"], true)] as [(String, [String: String], Bool)] {
            for (name, appearance) in appearances {
                render(Form { OpenFoldersRow(folders: MacFolders(kept: seen), busy: busy, allow: { _ in }) {} }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-permissions-folders-\(state)-\(name).png"))
            }
        }
        // AGENT-RULES rule 16: Game Controllers' row in each state (pane-permissions-controllers-<state>), and Settings ›
        // Streaming's section: off, on in a version without Apple's approval, on with two players.
        for (state, canMake) in [("allowed", true), ("notapproved", false)] {
            for (name, appearance) in appearances {
                render(Form { ControllersRow(canMake: canMake) {} }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-permissions-controllers-\(state)-\(name).png"))
            }
        }
        // AGENT-RULES rule 16: Native Touch's row in each state (pane-permissions-touch-<state>), and Settings › Streaming's
        // section (pane-touch-<state>): off, on, on without Accessibility or Apple's approval, and dimmed before macOS 27.3.
        for (state, on, newEnough, canMake, accessibility) in [("off", false, true, true, true), ("on", true, true, true, true),
                                                               ("noaccessibility", true, true, true, false), ("notapproved", true, true, false, true),
                                                               ("oldmacos", true, false, true, true)] {
            for (name, appearance) in appearances {
                render(Form { NativeTouchSection(on: .constant(on), macOSTakesIt: newEnough, canMake: canMake, accessibility: accessibility) }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-touch-\(state)-\(name).png"))
            }
        }
        for (state, canMake, accessibility) in [("allowed", true, true), ("notapproved", false, true), ("noaccessibility", true, false)] {
            for (name, appearance) in appearances {
                render(Form { NativeTouchRow(canMake: canMake, accessibility: accessibility) {} }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-permissions-touch-\(state)-\(name).png"))
            }
        }
        let controllerSamples: [(String, Bool, Bool, [String])] = [
            ("off", false, true, []), ("notapproved", true, false, []), ("none", true, true, []),
            ("players", true, true, ["1: iPad (Xbox Wireless Controller)", "2: iPhone (DualSense Wireless Controller)"]),
            ("combined", true, true, ["1: iPad (Touch Controller + Xbox Wireless Controller)"]),
        ]
        for (sampleName, on, canMake, players) in controllerSamples {
            for (name, appearance) in appearances {
                render(Form { ControllersSection(on: .constant(on), canMake: canMake, players: players) }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-controllers-\(sampleName)-\(name).png"))
            }
        }
        for (name, appearance) in appearances {
            render(Form { FilesSection(shareFiles: .constant(true), folderPath: .constant("/Volumes/Stick/From iPad"),
                                       removableVolumes: .denied) }
                .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                   appearance: appearance, to: out.appendingPathComponent("pane-files-folder-refused-\(name).png"))
        }
        // Settings › Streaming's camera section in each of its states (docs/camera-plan.md §13.3, G3), with macOS 14's
        // and 15's approval words: plain values, so nothing is asked of macOS and no Sill Camera is looked for.
        for sample in cameraSectionSamples() {
            let section = Form { CameraSection(on: .constant(sample.on), fills: .constant(true), state: sample.state, macOS: sample.macOS) }
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(section, appearance: appearance, to: out.appendingPathComponent("pane-camera-\(sample.name)-\(name).png"))
            }
        }
        // AGENT-RULES rule 16: Sill Camera's row and Camera's in Settings › Permissions in each state the section's samples
        // reach (pane-permissions-sillcamera-<sample>) and each camera access (pane-permissions-camera-<access>).
        for sample in cameraSectionSamples() {
            for (name, appearance) in appearances {
                render(Form { CameraPermissionRow(title: CameraExtensionPolicy.RowCopy.extensionTitle,
                                                  explanation: CameraExtensionPolicy.extensionExplanation(sample.state, macOS: sample.macOS),
                                                  row: CameraExtensionPolicy.extensionRow(sample.state, macOS: sample.macOS)) { _ in } }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-permissions-sillcamera-\(sample.name)-\(name).png"))
            }
        }
        for (state, access) in [("allowed", CameraExtensionPolicy.CameraAccess.allowed), ("denied", .denied), ("notasked", .notAsked)] {
            for (name, appearance) in appearances {
                render(Form { CameraPermissionRow(title: CameraExtensionPolicy.RowCopy.cameraTitle,
                                                  explanation: CameraExtensionPolicy.RowCopy.cameraExplanation,
                                                  row: CameraExtensionPolicy.cameraRow(access)) { _ in } }
                    .formStyle(.grouped).frame(width: 520).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-permissions-camera-\(state)-\(name).png"))
            }
        }
        for sample in updatePaneSamples() {
            let section = Form { UpdatesSection(pane: sample.pane, automatic: .constant(sample.automatic)) }
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(section, appearance: appearance, to: out.appendingPathComponent("pane-updates-\(sample.name)-\(name).png"))
            }
        }
        // Update Now's states, as a build with an update key draws them (this branch's builds have none).
        let offered = updatePaneSamples().first { $0.name == "available" }!.pane
        for sample in updateNowSamples() {
            // "auto-updated" runs the version it updated to, and "nightly-running-off" a nightly newer than any
            // release: the check's line is the up-to-date one.
            let checkPane = ["auto-updated", "nightly-running-off"].contains(sample.name)
                ? updatePaneSamples().first { $0.name == "uptodate" }!.pane : offered
            let section = Form { UpdatesSection(pane: checkPane, install: sample.install, installAvailable: true, automatic: .constant(sample.checkOn),
                                                autoSwitch: sample.autoSwitch, autoUpdate: .constant(sample.autoOn),
                                                nightlySwitch: sample.nightlySwitch, nightly: .constant(sample.nightlyOn)) }
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(section, appearance: appearance, to: out.appendingPathComponent("pane-update-now-\(sample.name)-\(name).png"))
            }
            // Larger text: SwiftUI on macOS has no Dynamic Type for a Settings form (dynamicTypeSize renders the
            // same, byte for byte), so the section's own text is set at 17 points instead of 13, to see every row
            // wrap rather than cut off at the pane's width.
            render(section.font(.system(size: 17)), appearance: .aqua,
                   to: out.appendingPathComponent("pane-update-now-\(sample.name)-light-larger.png"))
        }
        for sample in remotePaneSamples() {
            let pane = RemoteAccessPane(status: sample.status, remoteAccess: .constant(sample.status.remoteAccess),
                                        internetAccess: .constant(sample.status.internetAccess), port: 7455,
                                        addressName: sample.status.addressName, actions: RemoteAccessPane.Actions())
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(pane, appearance: appearance, to: out.appendingPathComponent("pane-remote-\(sample.name)-\(name).png"))
            }
        }
        for sample in pairingSamples() {
            // A view with no window reads a display scale of 1 while the bitmap is 2×: the QR code
            // would be made for 1× and smoothed on the way up. A Retina window gets 2 by itself.
            let view = PairDeviceView(offer: sample.offer, status: sample.status, remoteAccess: sample.remoteAccess,
                                      actions: PairDeviceView.Actions(), now: previewNow)
                .environment(\.displayScale, 2)
                .background(Color(nsColor: .windowBackgroundColor))
            for (name, appearance) in appearances {
                render(view, appearance: appearance, to: out.appendingPathComponent("pairing-\(sample.name)-\(name).png"))
            }
        }
        // The question about a device on the USB cable (CableAsk): a name of its own, none, and a pairing not saved.
        let asks: [(String, CableAskView)] = [
            ("ask", CableAskView(question: .init(id: 1, asker: "“Noah’s iPad”", kind: "iPad"))),
            ("ask-noname", CableAskView(question: .init(id: 1, asker: nil, kind: "iPhone"))),
            ("ask-notsaved", CableAskView(question: .init(id: 1, asker: "“Noah’s iPad”", kind: "iPad"), problem: keychainProblem)),
        ]
        for (kind, view) in asks {
            for (name, appearance) in appearances {
                render(view.background(Color(nsColor: .windowBackgroundColor)), appearance: appearance,
                       to: out.appendingPathComponent("cable-\(kind)-\(name).png"))
            }
        }
        let notice = CableNoticeView(name: "iPad (iPad14,1)", actions: CableNoticeView.Actions(), still: true)
            .background(Color(nsColor: .windowBackgroundColor))
        for (name, appearance) in appearances {
            render(notice, appearance: appearance, to: out.appendingPathComponent("pairing-cablenotice-\(name).png"))
            // What screen sharing shows in the pairing window's place, at the size it has behind that one.
            render(PairingNoticeView().frame(width: 440 - 2 * PairingWindowSharing.noticeInset, height: 560),
                   appearance: appearance, to: out.appendingPathComponent("pairing-sharingnotice-\(name).png"))
        }

        var menuText = ""
        let login = LoginState(available: true, on: false, needsApproval: false, error: nil)
        for sample in samples() {
            let p = StatusText.present(snapshot: sample.snapshot, permissions: sample.permissions,
                                       startupError: sample.startupError, hasCoordinator: true, now: previewNow,
                                       virtualDesktopOn: sample.snapshot.sillDisplay?.virtualDesktop == true, camera: sample.camera)
            for (name, appearance) in appearances {
                render(StatusCard(presentation: p).padding(.vertical, 4).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("card-\(sample.name)-\(name).png"))
            }
            var config = model.settings.config
            config.virtualDisplay = sample.snapshot.virtualDisplayOn     // the checkmarks match the sample
            config.sendAudio = sample.snapshot.audio != nil
            config.virtualDesktop = sample.snapshot.sillDisplay?.virtualDesktop == true
            let entries = MenuBuilder.entries(presentation: p, config: config, login: login, permissions: sample.permissions)
            menuText += "=== \(sample.name) (glyph: \(p.glyph), tooltip: \(p.tooltip))\n"
            menuText += MenuBuilder.dump(entries, card: p) + "\n"
        }
        // A device's link that does not keep up (docs/remote-bundle-plan.md §6.6): cards only.
        for sample in linkSamples() {
            let p = StatusText.present(snapshot: sample.snapshot, permissions: sample.permissions,
                                       startupError: sample.startupError, hasCoordinator: true)
            for (name, appearance) in appearances {
                render(StatusCard(presentation: p).padding(.vertical, 4).background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("card-\(sample.name)-\(name).png"))
            }
        }
        // Direct Wireless Connection on: its subtitle while it rests, and the hint that it isn't used; the glyph stays.
        if let idle = samples().first(where: { $0.name == "idle" }) {
            var config = model.settings.config
            config.directWireless = true
            for (label, resting, hint) in [("direct-resting", true, false), ("direct-unused", false, true)] {
                var snapshot = idle.snapshot
                snapshot.directResting = resting
                let p = StatusText.present(snapshot: snapshot, permissions: idle.permissions, startupError: nil, hasCoordinator: true)
                let entries = MenuBuilder.entries(presentation: p, config: config, login: login, permissions: idle.permissions, directHint: hint)
                menuText += "=== \(label) (glyph: \(p.glyph), tooltip: \(p.tooltip))\n"
                menuText += MenuBuilder.dump(entries, card: p) + "\n"
            }
        }
        // A newer release found (0.4 against 0.3): the idle menu with its item; the glyph stays.
        if let idle = samples().first(where: { $0.name == "idle" }) {
            let p = StatusText.present(snapshot: idle.snapshot, permissions: idle.permissions, startupError: nil, hasCoordinator: true)
            let entries = MenuBuilder.entries(presentation: p, config: model.settings.config, login: login, permissions: idle.permissions,
                                              update: (offer: previewOffer, running: SillVersion("0.3.0")!))
            menuText += "=== update-available (glyph: \(p.glyph), tooltip: \(p.tooltip))\n"
            menuText += MenuBuilder.dump(entries, card: p) + "\n"
            // With Update Now (a build with an update key): the item opens Settings, and says an update's step.
            let installStates: [(String, MenuBuilder.UpdateMenuState)] = [
                ("update-now-available", MenuBuilder.UpdateMenuState(phase: .idle, available: true)),
                ("update-now-refused", MenuBuilder.UpdateMenuState(phase: .idle, available: true, refusal: .notWritable("/Applications"))),
                ("update-now-downloading", MenuBuilder.UpdateMenuState(phase: .downloading(received: 2_400_000, total: 5_920_002), available: true)),
                ("update-now-waiting", MenuBuilder.UpdateMenuState(phase: .waiting, available: true)),
            ]
            for (label, install) in installStates {
                let entries = MenuBuilder.entries(presentation: p, config: model.settings.config, login: login, permissions: idle.permissions,
                                                  update: (offer: previewOffer, running: SillVersion("0.3.0")!), install: install)
                menuText += "=== \(label) (glyph: \(p.glyph), tooltip: \(p.tooltip))\n"
                menuText += MenuBuilder.dump(entries, card: p) + "\n"
            }
        }
        try? menuText.write(to: out.appendingPathComponent("menu.txt"), atomically: true, encoding: .utf8)
        renderGlyphSheet(to: out.appendingPathComponent("glyphs.png"))
        renderMenuBarIcons(to: out)
        print("Previews written to \(out.path)")
        exit(0)
    }

    static func render<V: View>(_ view: V, appearance: NSAppearance.Name, to url: URL) {
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: appearance)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        guard host.bounds.width > 0, host.bounds.height > 0,
              let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            print("Preview \(url.lastPathComponent): nothing to render")
            return
        }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    /// Every glyph state on a light and a dark menu bar at real size, then 6× for review, and the
    /// SF Symbol fallback for comparison.
    private static func renderGlyphSheet(to url: URL) {
        let states = StatusGlyph.State.allCases
        let zoom: CGFloat = 6
        let zoomed = CGFloat(states.count) * (StatusGlyph.size.width * zoom + 10) + 10
        let size = NSSize(width: max(60 * CGFloat(states.count + 1) + 20, zoomed), height: 100 + StatusGlyph.size.height * zoom + 20)
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        func tinted(_ image: NSImage, _ ink: NSColor) -> NSImage {
            NSImage(size: image.size, flipped: false) { r in
                image.draw(in: r)
                ink.set()
                r.fill(using: .sourceAtop)
                return true
            }
        }
        for (row, dark) in [false, true].enumerated() {
            let bar = NSRect(x: 0, y: size.height - 40 - CGFloat(row) * 40, width: size.width, height: 30)
            (dark ? NSColor(white: 0.14, alpha: 1) : NSColor(white: 0.92, alpha: 1)).setFill()
            bar.fill()
            let ink: NSColor = dark ? .white : .black
            let images = states.map { StatusGlyph.image($0) } + [StatusGlyph.symbolFallback].compactMap { $0 }
            for (i, image) in images.enumerated() {
                let s = image.size.height > 0 ? image.size : StatusGlyph.size
                tinted(image, ink).draw(in: NSRect(x: 20 + CGFloat(i) * 60, y: bar.minY + (30 - s.height) / 2, width: s.width, height: s.height))
            }
        }
        for (i, state) in states.enumerated() {
            let g = StatusGlyph.size
            StatusGlyph.image(state).draw(in: NSRect(x: 10 + CGFloat(i) * (g.width * zoom + 10), y: 10,
                                                     width: g.width * zoom, height: g.height * zoom))
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    // MARK: Canned states

    /// Stand-ins for connections: a device's id is its connection's ObjectIdentifier.
    private static let tokens = [NSObject(), NSObject()]

    private struct Sample {
        var name: String
        var snapshot: HostStatusSnapshot
        var permissions = PermissionState(screenRecording: true, accessibility: true)
        var startupError: String?
        var camera: CameraExtensionState = .off(installed: false)
    }

    private static func samples() -> [Sample] {
        var list = localSamples()
        // Sill.app always has remote access: every menu shows its two items (off here).
        for i in list.indices { list[i].snapshot.remote = RemoteStatus() }
        // One device from away: its card names the remote route, never a link word.
        var remote = list.first { $0.name == "streaming" }?.snapshot ?? HostStatusSnapshot()
        remote.devices = [HostStatusSnapshot.Device(id: ObjectIdentifier(tokens[0]), endpoint: "100.84.3.2:61022",
                                                    name: "iPad (iPad14,1)", fps: 60, frameAgeMs: 41, rttMs: 48,
                                                    remoteRoute: "through Tailscale")]
        remote.remote = RemoteStatus(remoteAccess: true, listener: .listening(7455), addresses: tailscaleAddresses,
                                     lanAddress: "192.168.1.20")
        var taken = list.first { $0.name == "idle" }?.snapshot ?? HostStatusSnapshot()
        taken.remote = RemoteStatus(remoteAccess: true, listener: .portInUse(7455), lanAddress: "192.168.1.20")
        list.append(Sample(name: "remote-device", snapshot: remote))
        list.append(Sample(name: "remote-port-in-use", snapshot: taken))
        // The same device while the away quality runs (docs/remote-bundle-plan.md §5.7): the menu's
        // Quality subtitle says so, and the stream runs at Low · Standard.
        list.append(Sample(name: "remote-away", snapshot: remoteAway()))
        // The same device with the Mac's sound: the widest source row there is with it, ending in
        // "through Tailscale · virtual display · sound".
        var remoteSound = remote
        remoteSound.audio = HostStatusSnapshot.Audio(source: "Safari", devices: 1)
        list.append(Sample(name: "remote-sound", snapshot: remoteSound))
        // Files to a device (docs/files-plan.md §7.5): the menu's Send Files to ‹device›… for one device, and its
        // Send Files To submenu for two.
        for (base, name) in [("streaming", "files-one"), ("two-devices", "files-two")] {
            guard var files = list.first(where: { $0.name == base })?.snapshot else { continue }
            files.fileTargets = files.devices.map { HostStatusSnapshot.FileTarget(id: $0.id, key: Data($0.endpoint.utf8), name: $0.name ?? $0.endpoint) }
            list.append(Sample(name: name, snapshot: files))
        }
        // Each transfer in the card (#417's defects): one sending at 42% with Stop Transfer; one received with Show in
        // Finder; two running (each Stop names its way); one declined; one waiting for the device's person.
        if let one = list.first(where: { $0.name == "files-one" })?.snapshot, let two = list.first(where: { $0.name == "files-two" })?.snapshot,
           let pad = one.devices.first {
            let a = { (s: HostStatusSnapshot, i: Int, t: FilesMenu.Transfer) in HostStatusSnapshot.FileActivity(id: s.devices[i].id, transfer: t) }
            let name = pad.name ?? pad.endpoint
            var sending = one
            sending.fileActivity = [a(one, 0, FilesMenu.Transfer(way: .toDevice, device: name, names: ["Quarterly Report.pdf"], done: 4_200_000,
                                                                 total: 10_000_000, state: .moving))]
            list.append(Sample(name: "files-sending", snapshot: sending))
            var waiting = one
            waiting.fileActivity = [a(one, 0, FilesMenu.Transfer(way: .toDevice, device: name, names: ["Keynote.key.zip", "notes.txt"],
                                                                 total: 3_000_000, state: .waiting))]
            list.append(Sample(name: "files-waiting", snapshot: waiting))
            var received = one
            received.fileActivity = [a(one, 0, FilesMenu.Transfer(way: .fromDevice, device: name, names: ["IMG_0412.HEIC", "IMG_0413.HEIC"],
                                                                  done: 8_000_000, total: 8_000_000, state: .done, place: FilesCopy.defaultPlace,
                                                                  folder: FileManager.default.temporaryDirectory))]
            list.append(Sample(name: "files-received", snapshot: received))
            var declined = one
            declined.fileActivity = [a(one, 0, FilesMenu.Transfer(way: .toDevice, device: name, names: ["Quarterly Report.pdf"],
                                                                  total: 10_000_000, state: .stopped(FileReason.declined.rawValue, byPeer: true)))]
            list.append(Sample(name: "files-declined", snapshot: declined))
            if two.devices.count > 1 {
                var both = two
                both.fileActivity = [
                    a(two, 0, FilesMenu.Transfer(way: .toDevice, device: two.devices[0].name ?? two.devices[0].endpoint, names: ["a.pdf"],
                                                 done: 300, total: 1_000, state: .moving)),
                    a(two, 1, FilesMenu.Transfer(way: .fromDevice, device: two.devices[1].name ?? two.devices[1].endpoint,
                                                 names: ["b.mov", "c.mov", "d.mov"], done: 900, total: 1_000, state: .moving)),
                ]
                list.append(Sample(name: "files-two-running", snapshot: both))
            }
        }
        // Sill Camera in use (docs/camera-plan.md §11): FaceTime with the iPad's camera, under its row; and with two
        // devices, the iPhone's camera for an app Sill Camera cannot name.
        if var camera = list.first(where: { $0.name == "streaming" })?.snapshot {
            camera.devices[0].camera = "FaceTime"
            list.append(Sample(name: "camera", snapshot: camera))
            camera.devices[0].camera = nil
            list.append(Sample(name: "camera-not-started", snapshot: camera, camera: .notFed(.notFound)))
        }
        if var cameraTwo = list.first(where: { $0.name == "two" })?.snapshot, cameraTwo.devices.count == 2 {
            cameraTwo.devices[1].camera = ""
            list.append(Sample(name: "camera-two", snapshot: cameraTwo))
        }
        // Stay Awake turned on from a device (kind 67): its line in the menu.
        if var awake = list.first(where: { $0.name == "idle" })?.snapshot {
            awake.stayAwake = "iPhone (iPhone17,1)"
            list.append(Sample(name: "stay-awake", snapshot: awake))
        }
        // Pairing at home (docs/home-pairing-plan.md §6.4): a device's ask while its window shows
        // the code, while the limits kept one from opening, and while this Mac was locked; an older
        // device refused at the home door; the keychain unusable, so no home door at all.
        let idle = list.first { $0.name == "idle" }?.snapshot ?? HostStatusSnapshot()
        func home(_ change: (inout RemoteStatus) -> Void) -> HostStatusSnapshot {
            var snapshot = idle
            var r = RemoteStatus(homeDoor: .pairingRequired)
            change(&r)
            snapshot.remote = r
            return snapshot
        }
        let asked = previewNow.addingTimeInterval(-20)
        list.append(Sample(name: "wants-to-pair", snapshot: home {
            $0.pairingRequest = RemoteStatus.PairingRequest(name: "iPad (iPad14,1)", at: asked, reason: "showing")
            $0.pairing = .open(requestedBy: "iPad (iPad14,1)", expiresAt: previewNow.addingTimeInterval(280), triesLeft: 5,
                               lastWrongFrom: nil, byDevice: true)
        }))
        list.append(Sample(name: "wants-to-pair-limit", snapshot: home {
            $0.pairingRequest = RemoteStatus.PairingRequest(name: "iPhone (iPhone17,1)", at: asked, reason: "limit")
        }))
        list.append(Sample(name: "wants-to-pair-locked", snapshot: home {
            $0.pairingRequest = RemoteStatus.PairingRequest(name: "iPad (iPad14,1)", at: asked, reason: "locked")
        }))
        list.append(Sample(name: "wants-to-pair-cable", snapshot: home {
            $0.cableQuestion = RemoteStatus.CableQuestion(id: 1, asker: "“Noah’s iPad”", kind: "iPad")
        }))
        list.append(Sample(name: "older-device", snapshot: home { $0.olderDeviceAt = previewNow.addingTimeInterval(-90) }))
        var closed = HostStatusSnapshot()
        closed.remote = RemoteStatus(identityProblem: keychainProblem,
                                     homeDoor: .unavailable("Sill couldn’t use its key in the keychain (\(keychainProblem))"))
        list.append(Sample(name: "devices-cant-connect", snapshot: closed))
        // The macOS firewall blocks Sill's executable (the report's Mac), and blocks every incoming
        // connection: "Devices Can’t Connect", which opens Settings › General.
        var blocked = idle
        blocked.remote = RemoteStatus(homeDoor: .pairingRequired)
        blocked.firewall = firewallSamples[0].verdict
        list.append(Sample(name: "firewall-blocked", snapshot: blocked))
        var blocksAll = blocked
        blocksAll.firewall = firewallSamples.first { $0.name == "all" }?.verdict
        list.append(Sample(name: "firewall-blocks-all", snapshot: blocksAll))
        // Devices reach this Mac and something holds their connections before Sill sees a byte (StallRun, issue #314):
        // "Devices Can’t Finish Connecting", with the macOS firewall on, and with it off.
        var stall = blocked
        stall.firewall = .allows
        stall.remote?.connectionsStall = true
        list.append(Sample(name: "connections-stall", snapshot: stall))
        stall.firewall = .off
        list.append(Sample(name: "connections-stall-no-firewall", snapshot: stall))
        return list
    }

    /// Streaming's camera section (pane-camera-<name>): each CameraExtensionState with the switch as it would be, at
    /// macOS 27's words, and macOS 14's approval.
    private static func cameraSectionSamples() -> [(name: String, on: Bool, state: CameraExtensionState, macOS: Int)] {
        typealias Sample = (name: String, on: Bool, state: CameraExtensionState, macOS: Int)
        func on(_ name: String, _ state: CameraExtensionState, macOS: Int = 27) -> Sample { (name, true, state, macOS) }
        func off(_ name: String, _ state: CameraExtensionState) -> Sample { (name, false, state, 27) }
        let failure = CameraExtensionPolicy.reason(.systemExtension(8))
        let removeFailure = CameraExtensionPolicy.reason(.systemExtension(13))
        var list: [Sample] = []
        list.append(off("off", .off(installed: false)))
        list.append(off("off-installed", .off(installed: true)))
        list.append(on("installing", .installing))
        list.append(on("starting", .starting))
        list.append(on("updating", .updating))
        list.append(on("approval", .awaitingApproval))
        list.append(on("approval-macos14", .awaitingApproval, macOS: 14))
        list.append(on("applications", .needsApplications))
        list.append(on("disabled", .disabledInSettings))
        list.append(on("forbidden", .forbidden))
        list.append(on("unsupported", .unsupportedBuild))
        list.append(on("restart", .needsRestart))
        list.append(on("camera-denied", .cameraDenied))
        list.append(on("not-fed", .notFed(.unknown)))
        // 2026-11-29: each reason Sill Camera may give, and the waits that end in a word.
        list.append(on("not-fed-not-sill", .notFed(.notSill)))
        list.append(on("not-fed-elsewhere", .notFed(.elsewhere)))
        list.append(on("not-fed-unchecked", .notFed(.unchecked)))
        list.append(on("not-fed-busy", .notFed(.busy)))
        list.append(on("not-fed-no-answer", .notFed(.noAnswer)))
        list.append(on("not-fed-not-found", .notFed(.notFound)))
        list.append(on("not-fed-not-found-macos14", .notFed(.notFound), macOS: 14))
        list.append(on("not-fed-old", .notFed(.old)))
        list.append(on("not-fed-stale", .notFed(.stale)))
        list.append(on("ready", .ready))
        list.append(on("in-use", .inUse(app: "FaceTime", device: "iPad")))
        list.append(on("in-use-unnamed", .inUse(app: nil, device: "iPhone")))
        list.append(on("no-picture", .noPicture(app: "Photo Booth", device: "iPhone Duo")))
        list.append(on("failed", .failed(failure)))
        list.append(off("removing", .removing))
        list.append(off("removed", .removed(afterRestart: false)))
        list.append(off("removed-restart", .removed(afterRestart: true)))
        list.append(off("remove-failed", .removeFailed(removeFailure)))
        return list
    }

    /// The macOS firewall's verdicts that Settings › General shows a line for (pane-firewall-<name>),
    /// each FirewallRule's own verdict on the answers SILL_TEST_FIREWALL's word gives (as macOS 27
    /// prints them) for Sill.app in Applications: the report's Mac first (its executable blocked), its
    /// bundle, both, every incoming connection, and a copy whose path a shell needs quoted.
    static let firewallSamples: [(name: String, verdict: FirewallRule.Verdict)] = {
        let installed = FirewallRule.paths(executable: "/Applications/Sill.app/Contents/MacOS/Sill")
        let spaced = FirewallRule.paths(executable: "/Applications/Sill Beta.app/Contents/MacOS/Sill")
        func judged(_ word: String, _ paths: FirewallRule.Paths) -> FirewallRule.Verdict {
            FirewallRule.verdict(FirewallRule.testAnswers(.word(word), fileText: nil, paths: paths), paths: paths)
        }
        return [("executable", judged("executable", installed)), ("bundle", judged("bundle", installed)),
                ("both", judged("both", installed)), ("all", judged("all", installed)), ("quoted", judged("executable", spaced))]
    }()

    /// Virtual Display's states for a Mac with no working screen (PR #200): Sill's display sized to an iPad mini with the
    /// Desktop streaming on it, the same kept after the iPad disconnected, and the guard for #380 holding.
    /// The Virtual Desktop's section in Settings › Displays (phase 2b): off; on and available; on with a size chosen (5K at
    /// Retina, wider than 4096 pixels); on and showing on an iPad mini; made and kept; without Accessibility; where it
    /// cannot be made (Screen Recording); while the guard for #380 holds.
    /// Custom… (part B, 2026-11-25): its fields empty with no device known; a size within the budget for the devices this
    /// Mac knows (an iPad Pro 13-inch as it is, an iPhone 15 Pro scaled); one over the ceiling (its sentence); one in use
    /// that this Mac's encoder takes only scaled (its note); and one an iPad mini gets scaled.
    /// (Open apps on the Virtual Desktop's row, 2026-11-29, is gone since Bring Windows to the Desktop, a device's own
    /// switch, took its place on 2026-12-15: its `apps-off` sample with it; the section's footnote says the new switch.)
    /// Remove it when no device shows it (2026-12-24, off by default) and the wait (2026-11-29) under them: 30 seconds in each
    /// (its default since 2026-12-26), disabled while it is off; and 5 seconds while it is made and kept, the footnote and the
    /// status saying 5 (`kept-5`), and what they say with the switch on (`kept-only-shown`).
    static func virtualDesktopSamples() -> [(name: String, on: Bool, onlyShown: Bool, wait: HostConfig.VirtualDesktopWait, size: String, hz: Int,
                                            status: HostStatusSnapshot, accessibility: Bool, known: [VirtualDesktopBudget.Device],
                                            draft: (width: String, height: String, retina: Bool, hz: String)?)] {
        var available = HostStatusSnapshot()
        available.virtualDesktop = HostStatusSnapshot.VirtualDesktop(available: true, note: nil, shown: false)
        var showing = available
        showing.virtualDesktop.shown = true
        showing.sillDisplay = HostStatusSnapshot.SillDisplay(widthPt: 1218, heightPt: 800, scale: 2, hz: 60, device: "iPad mini", virtualDesktop: true)
        showing.stream = HostStatusSnapshot.Stream(kind: .desktop, title: "Whole Desktop", width: 2436, height: 1600, fps: 60,
                                                   mbps: 15, onVirtualDisplay: false, softwareEncoder: false, onSillDisplay: true)
        var kept = showing
        kept.virtualDesktop.shown = false
        kept.stream = nil
        var noRecording = HostStatusSnapshot()
        noRecording.virtualDesktop = HostStatusSnapshot.VirtualDesktop(available: false, note: VirtualDesktopWords.needsScreenRecording, shown: false)
        var held = HostStatusSnapshot()
        held.displayMakeHeld = true
        held.virtualDesktop = HostStatusSnapshot.VirtualDesktop(available: false, note: VirtualDesktopWords.guardHolds, shown: false)
        // Named as a device of Sill's names itself (its kind and model identifier, ClientStatsReporter.deviceName): an iPad Pro
        // 13-inch, an iPhone 15 Pro, an iPad mini.
        let pro13 = VirtualDesktopBudget.Device(name: "iPad (iPad16,6)", pixelWidth: 2064, pixelHeight: 2752, phone: false, fps: 120)
        let iPhone = VirtualDesktopBudget.Device(name: "iPhone (iPhone16,1)", pixelWidth: 1179, pixelHeight: 2556, phone: true, fps: 120)
        let mini = VirtualDesktopBudget.Device(name: "iPad (iPad14,1)", pixelWidth: 1488, pixelHeight: 2266, phone: false, fps: 60)
        var encoderHeld = available
        encoderHeld.virtualDesktop.encoder = VirtualDesktopBudget.Encoder(widest: 4096, fps: 38)
        encoderHeld.virtualDesktop.encoderFor = "7680x4320@1:60"
        // Color, HDR's row, on a Mac that can stream it: SDR, and HDR on an iPhone Duo.
        var hdrOff = available
        hdrOff.hdrAvailable = true
        var hdrShowing = showing
        hdrShowing.hdrAvailable = true
        hdrShowing.hdr = HDRState(running: "pq")
        hdrShowing.sillDisplay = HostStatusSnapshot.SillDisplay(widthPt: 1402, heightPt: 850, scale: 2, hz: 120, device: "iPhone Duo", virtualDesktop: true)
        return [
            ("hdr-sdr", true, false, .long, "device", 0, hdrOff, true, [], nil),
            ("hdr-hdr", true, false, .long, "device", 0, hdrShowing, true, [], nil),
            ("off", false, false, .long, "device", 0, available, true, [], nil),
            ("on", true, false, .long, "device", 0, available, true, [], nil),
            ("on-5k", true, false, .long, "2560x1440@2", 60, available, true, [], nil),
            ("showing", true, false, .long, "device", 0, showing, true, [], nil),
            ("kept", true, false, .long, "device", 0, kept, true, [], nil),
            ("kept-5", true, false, .short, "device", 0, kept, true, [], nil),
            ("kept-only-shown", true, true, .long, "device", 0, kept, true, [], nil),
            ("noaccessibility", true, false, .long, "device", 0, available, false, [], nil),
            ("norecording", true, false, .long, "device", 0, noRecording, true, [], nil),
            ("guard", true, false, .long, "device", 0, held, true, [], nil),
            ("custom-empty", true, false, .long, "device", 0, available, true, [], ("", "", true, "")),
            ("custom-within", true, false, .long, "device", 0, available, true, [pro13, iPhone], ("5504", "4128", true, "120")),
            ("custom-over", true, false, .long, "device", 0, available, true, [pro13, iPhone], ("6016", "5000", false, "120")),
            ("custom-encoder", true, false, .long, "7680x4320@1", 60, encoderHeld, true, [pro13], nil),
            ("custom-scaled", true, false, .long, "device", 0, available, true, [pro13, mini, iPhone], ("7680", "2160", false, "120")),
        ]
    }

    static func noScreenPaneSamples() -> [(String, HostStatusSnapshot)] {
        var showing = HostStatusSnapshot()
        showing.virtualDisplayOn = true
        showing.sillDisplay = HostStatusSnapshot.SillDisplay(widthPt: 1218, heightPt: 800, scale: 2, hz: 60, device: "iPad mini")
        showing.stream = HostStatusSnapshot.Stream(kind: .desktop, title: "Whole Desktop", width: 2436, height: 1600, fps: 60,
                                                   mbps: 15, onVirtualDisplay: false, softwareEncoder: false, onSillDisplay: true)
        var kept = showing
        kept.stream = nil
        var held = HostStatusSnapshot()
        held.virtualDisplayOn = true
        held.displayMakeHeld = true
        held.lastStageFailure = "Sill stopped twice while making its display"
        return [("noscreen", showing), ("noscreen-kept", kept), ("guard", held)]
    }

    /// The remote device of `remote-device`, every connected device away: the away quality runs.
    private static func remoteAway() -> HostStatusSnapshot {
        var s = samples_remoteBase()
        s.away = true
        s.stream = HostStatusSnapshot.Stream(kind: .desktop, title: "Whole Desktop", width: 1512, height: 982, fps: 60, mbps: 4,
                                             onVirtualDisplay: false, softwareEncoder: false)
        s.encodedFPS = 58
        return s
    }

    /// `remote-device`'s snapshot: one device through Tailscale, streaming.
    private static func samples_remoteBase() -> HostStatusSnapshot {
        var s = localSamples().first { $0.name == "streaming" }?.snapshot ?? HostStatusSnapshot()
        s.devices = [HostStatusSnapshot.Device(id: ObjectIdentifier(tokens[0]), endpoint: "100.84.3.2:61022",
                                               name: "iPad (iPad14,1)", fps: 60, frameAgeMs: 41, rttMs: 48,
                                               remoteRoute: "through Tailscale")]
        s.remote = RemoteStatus(remoteAccess: true, listener: .listening(7455), addresses: tailscaleAddresses,
                                lanAddress: "192.168.1.20")
        return s
    }

    /// card-link-behind and card-link-stalled: the remote device at Pro on a link that cannot carry
    /// it (3 fps, a 531 ms round trip), and on a path gone dead both ways.
    private static func linkSamples() -> [Sample] {
        var behind = samples_remoteBase()
        behind.devices[0].fps = 3
        behind.devices[0].frameAgeMs = 1_840
        behind.devices[0].rttMs = 531
        behind.devices[0].link = HostStatusSnapshot.LinkStatus(state: .behind, withheld: 52, bitrate: 40_000_000, carriedKbps: 6_400,
                                                               suggestedBitrate: 4_000_000, suggestedCaptureScale: 1)
        behind.stream?.mbps = 40
        var stalled = behind
        stalled.devices[0].fps = 0
        stalled.devices[0].rttMs = -1
        stalled.devices[0].link = HostStatusSnapshot.LinkStatus(state: .stalled, withheld: 60, bitrate: 40_000_000)
        return [Sample(name: "link-behind", snapshot: behind), Sample(name: "link-stalled", snapshot: stalled)]
    }

    private static func localSamples() -> [Sample] {
        // Each word once or more: the iPad on Wi-Fi, on the USB cable ("connected" and the software
        // encoder sample), the iPhone over peer-to-peer Wi-Fi (with the iPad, and alone on a still
        // window); the test pattern's loopback client has none.
        let ipad = HostStatusSnapshot.Device(id: ObjectIdentifier(tokens[0]), endpoint: "192.168.1.23:52344",
                                             name: "iPad (iPad14,1)", fps: 118, frameAgeMs: 9, rttMs: 7, route: .wifi)
        var cabledIPad = ipad
        cabledIPad.endpoint = "fe80::1%anri0.61390"
        cabledIPad.route = .wired
        let iphone = HostStatusSnapshot.Device(id: ObjectIdentifier(tokens[1]), endpoint: "fe80::2%awdl0.63101",
                                               name: "iPhone (iPhone17,1)", fps: 60, frameAgeMs: 11, rttMs: 8, route: .direct)
        let window = HostStatusSnapshot.Stream(kind: .window, title: "Safari — Apple Developer Documentation: ScreenCaptureKit",
                                               width: 3024, height: 1898, fps: 120, mbps: 30,
                                               onVirtualDisplay: true, softwareEncoder: false)
        var idle = HostStatusSnapshot()
        idle.network = .advertising("Noah’s MacBook Pro")
        var registering = HostStatusSnapshot()
        registering.network = .registering
        var connected = idle
        connected.devices = [cabledIPad]
        var streaming = connected
        streaming.devices = [ipad]
        streaming.stream = window
        streaming.encodedFPS = 118
        streaming.virtualDisplayOn = true
        var two = streaming
        two.devices = [ipad, iphone]
        // The Mac's sound going to the one device (Send Audio on), on the virtual display over Wi-Fi,
        // ending in "sound" (`remote-sound` is the same from away).
        var sound = streaming
        sound.audio = HostStatusSnapshot.Audio(source: "Safari", devices: 1)
        // A still window on the Mac's own screen (virtual display off) to one device, at the most the
        // menu offers (Maximum at 120 fps: 80 Mbps) over the widest word: the source row stays on one
        // line, as it does while the picture changes, so the open menu keeps its height. The device
        // gets no frames, so its row reads "0 fps · frame age –".
        var stillIPhone = iphone
        stillIPhone.fps = 0
        stillIPhone.frameAgeMs = -1
        // The iPad on the network's Wi-Fi, come in at this Mac's Ethernet (EthernetOffer).
        var ethernet = streaming
        ethernet.devices[0].route = .ethernet
        var still = idle
        still.devices = [stillIPhone]
        still.stream = window
        still.stream?.onVirtualDisplay = false
        still.stream?.mbps = 80
        var software = connected
        software.softwareEncoder = true
        software.stream = HostStatusSnapshot.Stream(kind: .desktop, title: "Whole Desktop", width: 1512, height: 982, fps: 60,
                                                    mbps: 15, onVirtualDisplay: false, softwareEncoder: true)
        software.encodedFPS = 0
        var stuck = software
        stuck.hardwareEncoderStuck = true
        var fallback = streaming
        fallback.stream?.onVirtualDisplay = false
        fallback.lastStageFailure = "needs Accessibility"
        var test = HostStatusSnapshot()
        test.synthetic = true
        test.network = .notAdvertised(port: 56192)
        test.devices = [HostStatusSnapshot.Device(id: ObjectIdentifier(tokens[0]), endpoint: "127.0.0.1:49538")]
        test.stream = HostStatusSnapshot.Stream(kind: .testPattern, title: "Test Pattern", width: 3024, height: 1898, fps: 60,
                                                mbps: 15, onVirtualDisplay: false, softwareEncoder: false)
        test.encodedFPS = 60
        var waiting = HostStatusSnapshot()
        waiting.network = .waiting("POSIXErrorCode(rawValue: 50): Network is down")
        var failed = HostStatusSnapshot()
        failed.network = .failed("POSIXErrorCode(rawValue: 48): Address already in use")
        // The off-console view (docs/off-console-plan.md): another user on the screen, this account shown.
        var offConsoleView = streaming
        offConsoleView.offConsoleView = true
        // A Mac with no working screen (PR #200): the Desktop on Sill's own display, sized to the iPad mini.
        var sillsDisplay = connected
        sillsDisplay.devices = [ipad]
        sillsDisplay.stream = HostStatusSnapshot.Stream(kind: .desktop, title: "Whole Desktop", width: 2436, height: 1600, fps: 60,
                                                        mbps: 15, onVirtualDisplay: false, softwareEncoder: false, onSillDisplay: true)
        sillsDisplay.sillDisplay = HostStatusSnapshot.SillDisplay(widthPt: 1218, heightPt: 800, scale: 2, hz: 60, device: "iPad mini")
        sillsDisplay.encodedFPS = 60
        // The Virtual Desktop (phase 2b): the Desktop on it, sized to the iPad mini; its menu item's subtitle says so.
        var virtualDesktop = sillsDisplay
        virtualDesktop.sillDisplay?.virtualDesktop = true
        virtualDesktop.virtualDesktop = HostStatusSnapshot.VirtualDesktop(available: true, note: nil, shown: true)
        // A device recording the stream (#284): the headline's subtitle says so and its row starts
        // "Recording"; of two devices, only the one that records.
        var recordingIPad = ipad
        recordingIPad.recording = true
        var recording = streaming
        recording.devices = [recordingIPad]
        var recordingTwo = two
        recordingTwo.devices = [recordingIPad, iphone]
        // A device's microphone that Sill Microphone hears (docs/microphone-plan.md §8): the subtitle names it and
        // its row says "Microphone"; of two devices, the one whose it is.
        var micIPhone = iphone
        micIPhone.microphone = true
        var microphoneTwo = two
        microphoneTwo.devices = [ipad, micIPhone]
        microphoneTwo.microphoneSetup = .setUp
        return [
            Sample(name: "idle", snapshot: idle),
            Sample(name: "registering", snapshot: registering),
            Sample(name: "connected", snapshot: connected),
            Sample(name: "streaming", snapshot: streaming),
            Sample(name: "ethernet", snapshot: ethernet),
            Sample(name: "still-window", snapshot: still),
            Sample(name: "two-devices", snapshot: two),
            Sample(name: "sound", snapshot: sound),
            Sample(name: "software-encoder", snapshot: software),
            Sample(name: "software-encoder-stuck", snapshot: stuck),
            Sample(name: "virtual-display-fallback", snapshot: fallback),
            Sample(name: "permissions-missing", snapshot: idle,
                   permissions: PermissionState(screenRecording: false, accessibility: false)),
            Sample(name: "test-pattern", snapshot: test,
                   permissions: PermissionState(screenRecording: false, accessibility: true)),
            Sample(name: "waiting", snapshot: waiting),
            Sample(name: "failed", snapshot: failed),
            Sample(name: "startup-error", snapshot: HostStatusSnapshot(), startupError: "POSIXErrorCode(rawValue: 22): Invalid argument"),
            Sample(name: "off-console-view", snapshot: offConsoleView),
            Sample(name: "sills-display", snapshot: sillsDisplay),
            Sample(name: "virtual-desktop", snapshot: virtualDesktop),
            Sample(name: "recording", snapshot: recording),
            Sample(name: "recording-two", snapshot: recordingTwo),
            Sample(name: "microphone", snapshot: microphoneTwo),
        ]
    }
}

// MARK: Update check previews

extension DebugHooks {
    /// Sill 0.4, found by a check, against a running 0.3.
    static let previewOffer = UpdatePolicy.Offer(version: SillVersion("0.4.0")!, tag: "v0.4.0",
                                                 url: URL(string: "https://github.com/Saffsanity/sill/releases/tag/v0.4.0")!)

    struct UpdatePaneSample {
        var name: String
        var pane: UpdatePolicy.Pane
        var automatic = true
    }

    /// pane-updates-{never,last,checking,uptodate,available,norelease,limited,offline,noversion,
    /// testpattern}: the section in each state, at the previews' clock (`previewNow`).
    static func updatePaneSamples() -> [UpdatePaneSample] {
        func pane(checking: Bool = false, result: UpdatePolicy.Outcome? = nil, offer: UpdatePolicy.Offer? = nil,
                  lastCheck: Date? = nil, hasVersion: Bool = true, testPatternOnly: Bool = false) -> UpdatePolicy.Pane {
            UpdatePolicy.pane(checking: checking, result: result, resultID: result == nil ? 0 : 1, offer: offer, lastCheck: lastCheck,
                              hasVersion: hasVersion, testPatternOnly: testPatternOnly,
                              time: UpdateChecker.time, date: UpdateChecker.date)
        }
        let lastCheck = previewNow.addingTimeInterval(-3 * 3600)
        return [
            UpdatePaneSample(name: "never", pane: pane()),
            UpdatePaneSample(name: "last", pane: pane(lastCheck: lastCheck)),
            UpdatePaneSample(name: "checking", pane: pane(checking: true, lastCheck: lastCheck)),
            UpdatePaneSample(name: "uptodate", pane: pane(result: .upToDate(tag: "v0.3.0"), lastCheck: previewNow)),
            UpdatePaneSample(name: "available", pane: pane(offer: previewOffer, lastCheck: lastCheck)),
            UpdatePaneSample(name: "norelease", pane: pane(result: .noRelease, lastCheck: previewNow)),
            UpdatePaneSample(name: "limited", pane: pane(result: .limited(status: 403, reset: previewNow.addingTimeInterval(42 * 60)), lastCheck: previewNow)),
            UpdatePaneSample(name: "offline", pane: pane(result: .noConnection(code: -1009, description: "The Internet connection appears to be offline."),
                                                         lastCheck: lastCheck), automatic: false),
            UpdatePaneSample(name: "noversion", pane: pane(hasVersion: false)),
            UpdatePaneSample(name: "testpattern", pane: pane(testPatternOnly: true)),
        ]
    }

    struct UpdateNowSample {
        var name: String
        var install: UpdateInstallPolicy.Pane
        /// Automatically update Sill's switch, as the section draws it.
        var autoSwitch = UpdateAutoPolicy.Switch(shown: true, enabled: true)
        var autoOn = false
        /// The daily check's switch.
        var checkOn = true
        /// "Use nightly builds", as the section draws it (plan §16).
        var nightlySwitch = UpdateAutoPolicy.Switch()
        var nightlyOn = false
    }

    /// pane-update-now-*: the section with Update Now (a build with an update key), Sill 0.4 offered to
    /// a running 0.3, in each of Update Now's states and refusals (docs/one-click-update-plan.md §4.7).
    static func updateNowSamples() -> [UpdateNowSample] {
        typealias P = UpdateInstallPolicy
        typealias A = UpdateAutoPolicy
        let v04 = previewOffer.version, now = previewNow
        func pane(_ phase: P.Phase, mode: P.Mode = .manual, refusal: P.Refusal? = nil, keptAt: String? = nil, offered: SillVersion? = v04,
                  automatic: P.AutomaticPane = P.AutomaticPane(), offeredBuild: Int? = nil, ownLine: Bool = false, version: SillVersion? = nil) -> P.Pane {
            P.pane(P.State(phase: phase, mode: mode), offered: version ?? offered, running: SillVersion("0.3.0")!, available: true,
                   refusal: refusal, keptAt: keptAt, automatic: automatic, offeredBuild: offeredBuild, ownLine: ownLine)
        }
        let v062 = SillVersion("0.6.2")!
        func nightlySwitch(on: Bool) -> UpdateAutoPolicy.Switch {
            A.nightlySwitch(available: true, keyCompiled: true, canKeep: true, on: on, runningNightly: nil)
        }
        // What the automatic update remembers in each sample, and its part of the pane.
        let on = A.switched(A.Memory(), on: true)
        func auto(_ m: A.Memory, waitUntil: Date? = nil, running: String = "0.3.0", offered: SillVersion? = v04, build: Int? = nil,
                  release: (version: SillVersion, tag: String, waitUntil: Date?)? = nil) -> P.AutomaticPane {
            A.pane(m, offered: offered, offeredTag: build != nil ? "nightly" : offered.map { "v\($0)" }, running: SillVersion(running), waitUntil: waitUntil,
                   now: now, offeredBuild: build, release: release)
        }
        let nightlyOn = A.switchedNightly(on, on: true)
        let tried = A.began(on, v04, now: now.addingTimeInterval(-26 * 3600))
        let twice = A.failed(A.began(tried, v04, now: now.addingTimeInterval(-2 * 3600)), v04, why: "the download stopped")
        let updated = A.updated(on, to: v04, at: now.addingTimeInterval(-2 * 3600))
        let switchOn = UpdateAutoPolicy.Switch(shown: true, enabled: true)
        return [
            UpdateNowSample(name: "available", install: pane(.idle)),
            UpdateNowSample(name: "refused-folder", install: pane(.idle, refusal: .notWritable("/Applications"))),
            UpdateNowSample(name: "refused-account", install: pane(.idle, refusal: .otherAccount("Alex Example"))),
            UpdateNowSample(name: "refused-owner", install: pane(.idle, refusal: .otherOwner("Alex Example"))),
            UpdateNowSample(name: "refused-translocated", install: pane(.idle, refusal: .translocated)),
            UpdateNowSample(name: "confirming", install: pane(.confirming(devices: [P.Device(key: "1", name: "iPad (iPad14,1)")]))),
            UpdateNowSample(name: "fetching", install: pane(.fetching)),
            UpdateNowSample(name: "downloading", install: pane(.downloading(received: 2_400_000, total: 5_920_002))),
            UpdateNowSample(name: "downloading-start", install: pane(.downloading(received: 0, total: 0))),
            UpdateNowSample(name: "checking", install: pane(.checking)),
            UpdateNowSample(name: "ready", install: pane(.ready(devices: [P.Device(key: "1", name: "iPad (iPad14,1)"), P.Device(key: "2", name: "iPhone (iPhone16,1)")]))),
            UpdateNowSample(name: "installing", install: pane(.installing)),
            UpdateNowSample(name: "restarting", install: pane(.restarting)),
            UpdateNowSample(name: "failed-download", install: pane(.failed(.download("The network connection was lost.")))),
            // The two checks, named apart: Apple's (Developer ID, notarization) and Sill's update key's.
            UpdateNowSample(name: "failed-signature", install: pane(.failed(.bundle(.wrongSigner)))),
            UpdateNowSample(name: "failed-notarized", install: pane(.failed(.bundle(.notNotarized)))),
            UpdateNowSample(name: "failed-codesignature", install: pane(.failed(.bundle(.invalidSignature(-67061))))),
            UpdateNowSample(name: "failed-notsigned", install: pane(.failed(.notSigned))),
            UpdateNowSample(name: "failed-notquantumsigned", install: pane(.failed(.notQuantumSigned))),
            UpdateNowSample(name: "failed-quantum", install: pane(.failed(.quantum(.badSignature)))),
            UpdateNowSample(name: "failed-updatekey", install: pane(.failed(.manifest(.badSignature)))),
            UpdateNowSample(name: "failed-otherkey", install: pane(.failed(.manifest(.unknownKey("1a2b3c4d"))))),
            UpdateNowSample(name: "failed-mismatch", install: pane(.failed(.manifestMismatch("sha256")))),
            UpdateNowSample(name: "failed-notthecode", install: pane(.failed(.bundle(.notManifest("code"))))),
            UpdateNowSample(name: "failed-stopped", install: pane(.failed(.stopped(tag: "v0.4.0")))),
            UpdateNowSample(name: "failed-stopunreadable", install: pane(.failed(.stopUnreadable(.badSignature)))),
            UpdateNowSample(name: "failed-didnotstart", install: pane(.failed(.didNotStart("it quit as it started", putBack: true)))),
            UpdateNowSample(name: "failed-lost", install: pane(.failed(.didNotStart("it quit as it started", putBack: false)),
                                                               keptAt: "/private/var/folders/xy/T/TemporaryItems/Sill previous copy ab12Cd/Sill.app")),
            UpdateNowSample(name: "failed-gone", install: pane(.failed(.checkAfterSwap(.invalidSignature(-67054), putBack: false)))),
            // Automatically update Sill (§15): the switch and every state it adds.
            UpdateNowSample(name: "auto-off", install: pane(.idle)),
            UpdateNowSample(name: "auto-on", install: pane(.idle, automatic: auto(on)), autoOn: true),
            UpdateNowSample(name: "auto-coolingoff", install: pane(.idle, automatic: auto(on, waitUntil: now.addingTimeInterval(30 * 3600))), autoOn: true),
            UpdateNowSample(name: "auto-downloading", install: pane(.downloading(received: 2_400_000, total: 5_920_002), mode: .automatic, automatic: auto(tried)), autoOn: true),
            UpdateNowSample(name: "auto-waiting", install: pane(.waiting, mode: .automatic, automatic: auto(tried)), autoOn: true),
            UpdateNowSample(name: "auto-failed", install: pane(.failed(.download("The network connection was lost.")), mode: .automatic, automatic: auto(tried)), autoOn: true),
            UpdateNowSample(name: "auto-failed-twice", install: pane(.failed(.hashMismatch), mode: .automatic, automatic: auto(twice)), autoOn: true),
            UpdateNowSample(name: "auto-notautomatic", install: pane(.failed(.notAutomatic("it was signed more than 120 days ago")), mode: .automatic, automatic: auto(tried)), autoOn: true),
            UpdateNowSample(name: "auto-restored", install: pane(.failed(.didNotStart("it quit before it had run for long enough", putBack: true)), mode: .automatic, automatic: auto(tried)), autoOn: true),
            UpdateNowSample(name: "auto-rollback", install: pane(.idle, automatic: auto(A.signedRelease(on, SillVersion("0.5")!))), autoOn: true),
            UpdateNowSample(name: "auto-stopped", install: pane(.idle, automatic: auto(A.stopped(on, "v0.4.0"))), autoOn: true),
            UpdateNowSample(name: "auto-updated", install: pane(.idle, offered: nil, automatic: auto(updated, running: "0.4.0", offered: nil)), autoOn: true),
            UpdateNowSample(name: "auto-checkoff", install: pane(.idle),
                            autoSwitch: A.switchState(available: true, canKeep: true, checkOn: false, refusal: nil, on: false), checkOn: false),
            UpdateNowSample(name: "auto-nokeychain", install: pane(.idle),
                            autoSwitch: A.switchState(available: true, canKeep: false, checkOn: true, refusal: nil, on: false)),
            UpdateNowSample(name: "auto-refused", install: pane(.idle, refusal: .translocated, automatic: auto(on)),
                            autoSwitch: A.switchState(available: true, canKeep: true, checkOn: true, refusal: .translocated, on: true), autoOn: true),
            // The second security pass: Install Now's second look at GitHub (G1), and an item Sill couldn't read (A3).
            UpdateNowSample(name: "auto-lookingagain", install: pane(.lookingAgain(devices: []), automatic: auto(tried)), autoOn: true),
            UpdateNowSample(name: "auto-unreadable", install: pane(.idle),
                            autoSwitch: A.switchState(available: true, canKeep: true, checkOn: true, refusal: nil, on: false, unreadable: true)),
            // Use nightly builds (plan §16): the switch in a build with a nightly key, on and off, a nightly offered
            // (with Automatically update Sill on: releases only, and with a release it would install meanwhile),
            // Update Now downloading one, failed, and this Sill a nightly with the switch off. No sample has a nightly
            // installing by itself: none can (option 4).
            UpdateNowSample(name: "nightly-off", install: pane(.idle), nightlySwitch: nightlySwitch(on: false), nightlyOn: false),
            UpdateNowSample(name: "nightly-offered", install: pane(.idle, offeredBuild: 1471, ownLine: true, version: v062),
                            nightlySwitch: nightlySwitch(on: true), nightlyOn: true),
            UpdateNowSample(name: "nightly-auto", install: pane(.idle, automatic: auto(nightlyOn, offered: v062, build: 1471), offeredBuild: 1471, ownLine: true, version: v062),
                            autoOn: true, nightlySwitch: nightlySwitch(on: true), nightlyOn: true),
            UpdateNowSample(name: "nightly-auto-release", install: pane(.idle, automatic: auto(nightlyOn, offered: v062, build: 1471,
                                                                                                release: (version: v04, tag: "v0.4", waitUntil: nil)),
                                                                        offeredBuild: 1471, ownLine: true, version: v062),
                            autoOn: true, nightlySwitch: nightlySwitch(on: true), nightlyOn: true),
            UpdateNowSample(name: "nightly-downloading", install: pane(.downloading(received: 2_400_000, total: 6_210_000),
                                                                       automatic: auto(nightlyOn, offered: v062, build: 1471), offeredBuild: 1471, version: v062),
                            autoOn: true, nightlySwitch: nightlySwitch(on: true), nightlyOn: true),
            UpdateNowSample(name: "nightly-failed-key", install: pane(.failed(.manifest(.badSignature)), offeredBuild: 1471, version: v062),
                            nightlySwitch: nightlySwitch(on: true), nightlyOn: true),
            UpdateNowSample(name: "nightly-running-off", install: pane(.idle, offered: nil),
                            nightlySwitch: A.nightlySwitch(available: true, keyCompiled: true, canKeep: true, on: false, runningNightly: (SillVersion("0.6.3")!, 1520)),
                            nightlyOn: false),
        ].map { var s = $0; if s.autoSwitch == switchOn, s.autoOn { s.autoSwitch = A.switchState(available: true, canKeep: true, checkOn: s.checkOn, refusal: nil, on: true) }; return s }
    }
}

// MARK: Remote access previews

extension DebugHooks {
    /// The previews' clock: 2026-09-24 16:00 UTC, so "last connected 2 minutes ago" and the
    /// countdown come out the same every run.
    static let previewNow = Date(timeIntervalSince1970: 1_790_265_600)

    static let tailscaleAddresses = [
        MacAddress(host: "mac-mini.tail1234.ts.net", kind: MacAddress.vpn, via: "Tailscale"),
        MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale"),
        MacAddress(host: "fd7a:115c:a1e0::1234", kind: MacAddress.vpn, via: "Tailscale"),
        MacAddress(host: "192.168.1.20", kind: MacAddress.lan, via: "Wi\u{2011}Fi"),
    ]

    /// The keychain's refusal the unusable samples show.
    static let keychainProblem = "the key couldn’t be read: The user name or passphrase you entered is not correct."

    struct DevicesPaneSample {
        var name: String
        var status: RemoteStatus
        var requirePairing = true
        var cablePairsByItself = false
        var showPairingWindowToScreenSharing = false
        var terminalPairing = true
        var offConsoleView = false
        var lockAfterSession = false
        var lockSleepsDisplay = true
        var lockOnlyAfterAway = false
        var lockWait = HostConfig.LockWait.long
        var unlockByDevices = false
        var shortcutsByDevices = true
        var privacyLock = PrivacyLockStatus()
        var darkenScreen = false
        var darkenOnlyAway = true
        var darkenKeysLock = true
        var darkenHidesPointer = true
        var darkenWait = HostConfig.DarkenWait.short
        var accessibility = true
        var darkenCoversDrops = true
        var darkenVoiceOverLocks = true
        var lockNotAfterUnlockHere = true
        var darkenSilencesSpeakers = false
        var systemAudio = DarkenPolicy.Speakers.Access.notAsked
        var connections: [String: ConnectionFacts] = [:]
        var system = KeyExchange.firstSystem
    }

    /// pane-devices-{darken,darkenany,darkenpass,darkennoaccessibility,darkenlong,darkenlock,darkendrops}: Darken this
    /// Mac's screen on (docs/privacy-mode-plan.md, part 2) as it is (only while a device is away from home, a key or click
    /// locking the Mac, VoiceOver locking it too, the pointer hidden, dark 5 seconds after the last device leaves and 30
    /// after a dropped connection); whenever a device is connected; keys and clicks passing; without Accessibility (its
    /// warning); dark 30 seconds after, the pointer shown; with Lock this Mac when the last device leaves on below it
    /// (the footnote's lock, and Not if you unlocked it here meanwhile under it); and (run 9) the drop's switch, the
    /// VoiceOver switch and the lock's off.
    static func darkenSamples() -> [DevicesPaneSample] {
        let status = RemoteStatus(homeDoor: .pairingRequired)
        var lockOn = PrivacyLockStatus()
        lockOn.on = true
        return [
            DevicesPaneSample(name: "darken", status: status, darkenScreen: true),
            DevicesPaneSample(name: "darkenany", status: status, darkenScreen: true, darkenOnlyAway: false),
            DevicesPaneSample(name: "darkenpass", status: status, darkenScreen: true, darkenKeysLock: false),
            DevicesPaneSample(name: "darkennoaccessibility", status: status, darkenScreen: true, accessibility: false),
            DevicesPaneSample(name: "darkenlong", status: status, darkenScreen: true, darkenHidesPointer: false, darkenWait: .long),
            DevicesPaneSample(name: "darkenlock", status: status, lockAfterSession: true, privacyLock: lockOn, darkenScreen: true),
            DevicesPaneSample(name: "darkendrops", status: status, lockAfterSession: true, privacyLock: lockOn, darkenScreen: true,
                              darkenCoversDrops: false, darkenVoiceOverLocks: false, lockNotAfterUnlockHere: false),
            // Run 9 (known defect 2): Silence this Mac's speakers too on and allowed, on and not allowed yet (its warning).
            DevicesPaneSample(name: "darkenspeakers", status: status, darkenScreen: true, darkenSilencesSpeakers: true, systemAudio: .allowed),
            DevicesPaneSample(name: "darkenspeakersnoaccess", status: status, darkenScreen: true, darkenSilencesSpeakers: true,
                              systemAudio: .denied),
        ]
    }

    /// pane-devices-{lock,lockaway,locknodisplay,lockfailed,lockshort}: Lock this Mac when the last device leaves on
    /// (docs/privacy-mode-plan.md, part 1), as it is (its display off with the lock, every session counting, 30 seconds);
    /// with its display left on and only after a device away from home; with this Mac's displays none a lock screen could
    /// take a password at (#298); after a lock macOS did not let Sill make; Wait before locking at 5 seconds (2026-12-08:
    /// the footnote says a drop's 30). pane-devices-lockscreenless-{off,held,recording,accessibility,unpaired,gone}: a Mac
    /// with no screen, by what a device lacks to get in again (rule 10: PrivacyPolicy.NoDisplay).
    static func privacyLockSamples() -> [(name: String, status: PrivacyLockStatus, sleeps: Bool, onlyAway: Bool)] {
        var on = PrivacyLockStatus()
        on.on = true
        func screenless(_ why: PrivacyPolicy.NoDisplay) -> PrivacyLockStatus {
            var s = on
            s.noDisplay = why
            s.failure = PrivacyPolicy.Words.missed(why)
            return s
        }
        var failed = on
        failed.failure = PrivacyPolicy.Words.unavailableReason
        let missing: [(String, PrivacyPolicy.NoDisplay)] = [("off", .switchedOff), ("held", .held), ("recording", .noScreenRecording),
                                                            ("accessibility", .noAccessibility), ("unpaired", .unpaired), ("gone", .notThere)]
        return [("lock", on, true, false), ("lockaway", on, false, true), ("locknodisplay", screenless(.cannotMake), true, false),
                ("lockfailed", failed, true, false), ("lockshort", on, true, false)]
            + missing.map { ("lockscreenless-\($0.0)", screenless($0.1), true, false) }
    }

    /// A made-up connection, 41 minutes old.
    private static func connection(_ offered: Bool, _ chosen: Bool, _ standing: ConnectionFacts.Standing = .none,
                                   route: String = "Wi\u{2011}Fi") -> ConnectionFacts {
        ConnectionFacts(exchange: .sample(offered: offered, chosen: chosen), standing: standing, route: route, since: previewNow.addingTimeInterval(-41 * 60),
                        pairedAt: previewNow.addingTimeInterval(-22 * 86_400))
    }

    static func connectionCardSamples() -> [(String, ConnectionFacts, String, Int)] {
        [("safe", connection(true, true), "iPhone", 27), ("olddevice", connection(false, false), "iPad", 27),
         ("oldmac", connection(false, false), "iPad", 15), ("identity", connection(true, true, .proved), "iPhone", 27),
         ("waiting", connection(true, true, .waiting), "iPhone", 27), ("missing", connection(true, true, .missing), "iPhone", 27)]
    }

    /// pane-devices-quantumidentity: a device whose post-quantum identity was proved, and one that did not show it.
    /// pane-devices-{quantumsafe,quantumsafeoldmac}: the key exchange's line under devices connected now (KeyExchange).
    /// pane-devices-{required,off,empty,screensharing,unavailable}: three devices, one paired over
    /// the USB cable and seen over Wi-Fi at home, one by QR code and seen through Tailscale
    /// yesterday, one by code and never connected; Require pairing off (its warning); nothing paired
    /// yet; nothing paired yet with the pairing window shown to screen sharing (a Mac used through
    /// Screen Sharing, issue #108); the keychain unusable (no home door).
    static func devicesPaneSamples() -> [DevicesPaneSample] {
        let now = previewNow
        let ipad = PairedDeviceSummary(id: "ipad", keyPrefix: "5KD2Q7", name: "iPad (iPad14,1)", model: "iPad14,1",
                                       pairedAt: now.addingTimeInterval(-2 * 86_400), method: PairResult.cable,
                                       lastSeen: now.addingTimeInterval(-120), lastRoute: "over Wi\u{2011}Fi")
        let iphone = PairedDeviceSummary(id: "iphone", keyPrefix: "9XQ3M1", name: "iPhone (iPhone17,1)", model: "iPhone17,1",
                                         pairedAt: now.addingTimeInterval(-3 * 86_400), method: PairRequest.qr,
                                         lastSeen: now.addingTimeInterval(-86_400), lastRoute: "through Tailscale")
        let pro = PairedDeviceSummary(id: "ipadpro", keyPrefix: "H4MZ8T", name: "iPad (iPad17,4)", model: "iPad17,4",
                                      pairedAt: now.addingTimeInterval(-3_600), method: PairRequest.code)
        return [
            DevicesPaneSample(name: "required", status: RemoteStatus(paired: [ipad, iphone, pro], homeDoor: .pairingRequired)),
            DevicesPaneSample(name: "cable-by-itself", status: RemoteStatus(paired: [ipad, iphone], homeDoor: .pairingRequired), cablePairsByItself: true),
            DevicesPaneSample(name: "off", status: RemoteStatus(paired: [ipad, iphone], homeDoor: .open), requirePairing: false),
            // Two connected, one quantum-safe and one with an older iOS; then a Mac that is itself the older one.
            DevicesPaneSample(name: "quantumsafe", status: RemoteStatus(paired: [ipad, iphone, pro], homeDoor: .pairingRequired),
                              connections: ["ipad": connection(true, true), "iphone": connection(false, false, route: "through Tailscale")]),
            DevicesPaneSample(name: "quantumidentity", status: RemoteStatus(paired: [ipad, iphone], homeDoor: .pairingRequired),
                              connections: ["ipad": connection(true, true, .proved), "iphone": connection(true, true, .missing)]),
            DevicesPaneSample(name: "quantumsafeoldmac", status: RemoteStatus(paired: [ipad, iphone], homeDoor: .pairingRequired),
                              connections: ["ipad": connection(true, false), "iphone": connection(false, false, route: "through Tailscale")],
                              system: 15),
            DevicesPaneSample(name: "empty", status: RemoteStatus(homeDoor: .pairingRequired)),
            DevicesPaneSample(name: "screensharing", status: RemoteStatus(homeDoor: .pairingRequired),
                              showPairingWindowToScreenSharing: true),
            DevicesPaneSample(name: "terminaloff", status: RemoteStatus(homeDoor: .pairingRequired), terminalPairing: false),
            DevicesPaneSample(name: "offconsoleview", status: RemoteStatus(homeDoor: .pairingRequired), offConsoleView: true),
            DevicesPaneSample(name: "names", status: RemoteStatus(paired: namesSample(now: now), homeDoor: .pairingRequired)),
            DevicesPaneSample(name: "unlockon", status: RemoteStatus(homeDoor: .pairingRequired), unlockByDevices: true),
            DevicesPaneSample(name: "shortcutsoff", status: RemoteStatus(homeDoor: .pairingRequired), shortcutsByDevices: false),
        ] + privacyLockSamples().map {
            DevicesPaneSample(name: $0.name, status: RemoteStatus(homeDoor: .pairingRequired), lockAfterSession: true,
                              lockSleepsDisplay: $0.sleeps, lockOnlyAfterAway: $0.onlyAway,
                              lockWait: $0.name == "lockshort" ? .short : .long, privacyLock: $0.status)
        } + darkenSamples() + [
            DevicesPaneSample(name: "unavailable",
                              status: RemoteStatus(identityProblem: keychainProblem,
                                                   homeDoor: .unavailable("Sill couldn’t use its key in the keychain (\(keychainProblem))"))),
        ]
    }

    /// pane-devices-names (docs/names-plan.md): a device renamed here that calls itself something else ("Calls
    /// itself", Use “‹own›” in its menu), one that named itself, two iPads of one model that gave no name (told
    /// apart by their keys, #118), a long name and a right-to-left one; made by RemoteAccess.summaries from records.
    static func namesSample(now: Date) -> [PairedDeviceSummary] {
        func fp(_ b: UInt8) -> String { Base64URL.encode(Data(repeating: b, count: 32)) }
        let t = now.timeIntervalSince1970
        var den = PairedDevice(fingerprint: fp(1), name: "Den", model: "iPad14,1", pairedAt: t - 9 * 86_400, method: PairResult.cable,
                               renamed: true, ownName: "Noah\u{2019}s iPad")
        den.cableDevice = "CABLE"
        let kitchen = DeviceNames.repaired(old: nil, new: PairedDevice(fingerprint: fp(2), name: "Kitchen iPad", model: "iPad15,7",
                                                                      pairedAt: t - 5 * 86_400, method: PairRequest.qr))
        let a = PairedDevice(fingerprint: fp(3), name: "iPad", model: "iPad15,7", pairedAt: t - 4 * 86_400, method: PairRequest.qr, renamed: false)
        let b = PairedDevice(fingerprint: fp(4), name: "iPad", model: "iPad15,7", pairedAt: t - 3 * 86_400, method: PairRequest.code, renamed: false)
        let long = DeviceNames.repaired(old: nil, new: PairedDevice(fingerprint: fp(5), name: "Noah Saffer\u{2019}s iPhone for the Studio Recording Sessions at Home",
                                                                   model: "iPhone17,1", pairedAt: t - 2 * 86_400, method: PairRequest.qr))
        let rtl = DeviceNames.repaired(old: nil, new: PairedDevice(fingerprint: fp(6), name: "\u{05D4}\u{05D0}\u{05D9}\u{05D9}\u{05E4}\u{05D3} \u{05E9}\u{05DC} \u{05E0}\u{05D5}\u{05E2}\u{05D4}",
                                                                  model: "iPad16,3", pairedAt: t - 86_400, method: PairRequest.qr))
        return RemoteAccess.summaries([den, kitchen, a, b, long, rtl], lastSeen: [:])
    }

    struct RemotePaneSample {
        var name: String
        var status: RemoteStatus
    }

    /// pane-remote-{off,tailscale,notconnected,novpn,internet,twov6,cgnat,doublenat,noanswer,inuse,keychain}.
    static func remotePaneSamples() -> [RemotePaneSample] {
        let now = previewNow
        let ipad = PairedDeviceSummary(id: "ipad", keyPrefix: "5KD2Q7", name: "iPad (iPad14,1)", model: "iPad14,1",
                                       pairedAt: now.addingTimeInterval(-3 * 86_400), method: PairRequest.qr,
                                       lastSeen: now.addingTimeInterval(-120), lastRoute: "through Tailscale")
        let iphone = PairedDeviceSummary(id: "iphone", keyPrefix: "9XQ3M1", name: "iPhone (iPhone17,1)", model: "iPhone17,1",
                                         pairedAt: now.addingTimeInterval(-86_400), method: PairRequest.code)
        let wifi = [MacAddress(host: "192.168.1.20", kind: MacAddress.lan, via: "Wi\u{2011}Fi")]
        let internetAddresses = tailscaleAddresses + [
            MacAddress(host: "home.example.net", port: 17455, kind: MacAddress.internet, via: "Address name"),
            MacAddress(host: "203.0.113.9", kind: MacAddress.internet, via: "Router"),
            MacAddress(host: "2001:db8::20", kind: MacAddress.internet, via: "IPv6"),
        ]
        func on(_ addresses: [MacAddress], listener: RemoteStatus.Listener = .listening(7455), vpnDown: [String] = [],
                paired: [PairedDeviceSummary] = [ipad, iphone]) -> RemoteStatus {
            RemoteStatus(remoteAccess: true, listener: listener, addresses: addresses, vpnDown: vpnDown,
                         lanAddress: "192.168.1.20", paired: paired)
        }
        func internet(_ router: RemoteStatus.Router, _ addresses: [MacAddress], name: String = "home.example.net:17455") -> RemoteStatus {
            var s = on(addresses)
            s.internetAccess = true
            s.router = router
            s.addressName = name
            return s
        }
        return [
            RemotePaneSample(name: "off", status: RemoteStatus(lanAddress: "192.168.1.20", paired: [ipad])),
            RemotePaneSample(name: "tailscale", status: on(tailscaleAddresses)),
            RemotePaneSample(name: "notconnected", status: on(wifi, vpnDown: ["Tailscale"], paired: [ipad])),
            RemotePaneSample(name: "novpn", status: on(wifi, paired: [])),
            RemotePaneSample(name: "internet", status: internet(.address("203.0.113.9"), internetAddresses)),
            // Two steady IPv6 addresses (AddressList.steadyGlobalV6, issue #511): both are shown, as both are told.
            RemotePaneSample(name: "twov6", status: internet(.noAnswer, tailscaleAddresses + [
                MacAddress(host: "2001:db8:41:7:1c5b:9a2e:77d0:4f13", kind: MacAddress.internet, via: "IPv6"),
                MacAddress(host: "2001:db8:41:7::1a4", kind: MacAddress.internet, via: "IPv6"),
            ], name: "")),
            RemotePaneSample(name: "cgnat", status: internet(.carrierNAT("100.72.14.3"), tailscaleAddresses)),
            RemotePaneSample(name: "doublenat", status: internet(.doubleNAT, tailscaleAddresses)),
            // The row under the router's asks for its address (AddressNameEdit.needed, issue #511).
            RemotePaneSample(name: "noanswer", status: internet(.noAnswer, tailscaleAddresses + [internetAddresses.last!], name: "")),
            RemotePaneSample(name: "inuse", status: on(tailscaleAddresses, listener: .portInUse(7455))),
            RemotePaneSample(name: "keychain",
                             status: RemoteStatus(identityProblem: "the key couldn’t be read: The user name or passphrase you entered is not correct.")),
        ]
    }

    struct PairingSample {
        var name: String
        var offer: RemoteAccess.PairingOffer
        var status: RemoteStatus
        var remoteAccess = true
    }

    /// pairing-{waiting,requested,wrong,paired,stopped,expired,remoteoff,novpn,othervpn,longname,asked,
    /// askednearby} (pairing-cablenotice is drawn on its own). A stand-in Mac key (the plan's
    /// SHA-256("mac") vector) and the plan's example code: nothing here pairs anything. The address to
    /// type is Tailscale's name with its IPv4 under it; `novpn` has no VPN, so this network's address;
    /// `othervpn` has a VPN that is not Tailscale, so this network's address with that VPN's IPv4
    /// under it; `longname` has a long MagicDNS name, 40 characters, on a port other than 7455. Not the
    /// longest there can be: LocalHostName allows 63 characters, and from about 46 with a port (52
    /// without) a name wraps after a hyphen, never cut. `asked` and `askednearby` are windows a device
    /// opened by asking at the home door.
    static func pairingSamples() -> [PairingSample] {
        let fingerprint = Data((0..<32).map { UInt8(truncatingIfNeeded: $0 &* 37 &+ 11) })
        func makeLink(port: Int, _ addresses: [String]) -> PairLink {
            let parsed = addresses.compactMap { text -> ParsedAddress? in
                if case .success(let a) = AddressParser.parse(text) { return a }
                return nil
            }
            return PairLink(fingerprint: fingerprint, secret: Data(repeating: 0x16, count: 16), name: "Mac mini", port: port, addresses: parsed)
        }
        let standard = makeLink(port: 7455, ["192.168.1.20", "mac-mini.tail1234.ts.net", "100.101.102.103"])
        let expires = previewNow.addingTimeInterval(298)
        func offer(_ requestedBy: String? = nil, link: PairLink? = nil) -> RemoteAccess.PairingOffer {
            let link = link ?? standard
            return RemoteAccess.PairingOffer(url: link.url, code: "482913557208", expiresAt: expires, requestedBy: requestedBy,
                                             port: link.port, again: false)
        }
        func status(_ pairing: RemoteStatus.Pairing, addresses: [MacAddress]? = nil, port: Int = 7455) -> RemoteStatus {
            RemoteStatus(remoteAccess: true, listener: .listening(port), addresses: addresses ?? tailscaleAddresses,
                         lanAddress: "192.168.1.20", pairing: pairing)
        }
        let open = RemoteStatus.Pairing.open(requestedBy: nil, expiresAt: expires, triesLeft: 5, lastWrongFrom: nil, byDevice: false)
        let wifi = [MacAddress(host: "192.168.1.20", kind: MacAddress.lan, via: "Wi\u{2011}Fi")]
        let otherVPN = [MacAddress(host: "10.8.0.6", kind: MacAddress.vpn, via: "WireGuard")] + wifi
        let longName = "studio-macbook-pro-16-in.tail1234.ts.net"
        let long = [MacAddress(host: longName, kind: MacAddress.vpn, via: "Tailscale")] + tailscaleAddresses.dropFirst()
        let longLink = makeLink(port: 17455, [longName, "100.101.102.103", "fd7a:115c:a1e0::1234", "192.168.1.20"])
        // A window a device opened by asking at the home door: its link names no address.
        func askedOffer(_ who: String, from: String) -> RemoteAccess.PairingOffer {
            let link = makeLink(port: 7455, [])
            return RemoteAccess.PairingOffer(url: link.url, code: "482913557208", expiresAt: expires, requestedBy: who,
                                             port: link.port, again: false, byDevice: true, askedFrom: from)
        }
        func askedStatus(_ who: String) -> RemoteStatus {
            RemoteStatus(lanAddress: "192.168.1.20",
                         pairing: .open(requestedBy: who, expiresAt: expires, triesLeft: 5, lastWrongFrom: nil, byDevice: true),
                         homeDoor: .pairingRequired)
        }
        return [
            PairingSample(name: "waiting", offer: offer(), status: status(open)),
            PairingSample(name: "requested", offer: offer("iPad (iPad14,1)"),
                          status: status(.open(requestedBy: "iPad (iPad14,1)", expiresAt: expires, triesLeft: 5, lastWrongFrom: nil, byDevice: false))),
            PairingSample(name: "wrong", offer: offer(),
                          status: status(.open(requestedBy: nil, expiresAt: expires, triesLeft: 4, lastWrongFrom: "203.0.113.9", byDevice: false))),
            PairingSample(name: "paired", offer: offer(), status: status(.paired("iPad (iPad14,1)"))),
            PairingSample(name: "stopped", offer: offer(), status: status(.stopped)),
            PairingSample(name: "expired", offer: offer(), status: status(.expired)),
            PairingSample(name: "remoteoff", offer: offer(), status: status(open), remoteAccess: false),
            PairingSample(name: "novpn", offer: offer(link: makeLink(port: 7455, ["192.168.1.20"])), status: status(open, addresses: wifi)),
            PairingSample(name: "othervpn", offer: offer(link: makeLink(port: 7455, ["10.8.0.6", "192.168.1.20"])),
                          status: status(open, addresses: otherVPN)),
            PairingSample(name: "longname", offer: offer(link: longLink), status: status(open, addresses: long, port: 17455)),
            // Windows a device opened by asking at the home door: its link has no address, the
            // window no Address row and no Remote Access line (Remote Access off here, as it is at
            // most homes); over this network, and nearby (peer-to-peer Wi-Fi).
            PairingSample(name: "asked", offer: askedOffer("iPad (iPad14,1)", from: "on this network"),
                          status: askedStatus("iPad (iPad14,1)"), remoteAccess: false),
            PairingSample(name: "askednearby", offer: askedOffer("iPhone (iPhone17,1)", from: "nearby"),
                          status: askedStatus("iPhone (iPhone17,1)"), remoteAccess: false),
        ]

    }
}
