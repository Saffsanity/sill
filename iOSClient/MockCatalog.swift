#if DEBUG
import UIKit
import StreamProtocol

/// DEBUG-only stand-in for a live session, used by the layout harness in `ContentView`.
///
/// It builds a `StreamClient` that *looks* connected — window list, thumbnails, icons, installed
/// apps — without touching the network: `StreamClient` only starts Bonjour when `startBrowsing()`
/// is called, so nothing here needs a hook into it. The connect screen's cases (`connectClient`)
/// are a client that is not connected and never browses. The display view stays black, since no frames
/// ever arrive; the harness is about layout, not picture.
///
/// None of this exists in a Release build.
enum MockCatalog {
    /// The made-up Mac's answer to a key it does itself (kind 67).
    private static func answer(_ ask: MacKeyAsk, shortcuts: String?) -> MacKeyAnswer {
        let names = shortcuts == "none" ? [] : ["Add to Reading List", "Clean Up Downloads", "Dim the Lights", "Focus Timer", "Lights Off", "Morning Coffee", "New Meeting Note",
                                               "Resize Photos", "Start Podcast Setup", "Text Mom I’m on My Way", "Turn Off Everything"]
        if ask.look == true, ask.key == "shortcut" {
            return shortcuts == "fail" ? MacKeyAnswer(key: ask.key, n: ask.n, why: .failed, say: "Your Mac couldn’t list your shortcuts.")
                : MacKeyAnswer(key: ask.key, n: ask.n, items: names.enumerated().map { .init(id: "\($0.offset)", name: $0.element) })
        }
        let say = ["soundOutput": "Studio Display", "pickColor": "#3366FF", "ejectDisks": "You can unplug “Photos” now."][ask.key]
        let toggles = MacKey(rawValue: ask.key)?.isToggle == true
        return MacKeyAnswer(key: ask.key, n: ask.n, done: ask.look == true ? nil : true, on: toggles ? ask.on ?? true : nil, say: say)
    }


    // MARK: - The catalog

    /// Bundle ID → the colour the design boards give that app's icon.
    private static let boardColours: [String: UInt32] = [
        "com.apple.finder": 0x2F62C4,
        "com.microsoft.VSCode": 0x1F6F8B,
        "com.apple.Notes": 0x8A6A10,
        "com.apple.Safari": 0x4A55C9,
        "com.apple.MobileSMS": 0x1F7A45,
        "com.apple.Terminal": 0x3A3D44,
        "com.apple.calculator": 0x3A3D44,
        "com.apple.iCal": 0xA3475F,
        "com.apple.mail": 0x2F62C4,
        "com.apple.Music": 0xA3475F,
    ]

    private static let mockWindows: [WindowInfo] = [
        WindowInfo(id: 101, title: "Desktop", appName: "Finder",
                   bundleID: "com.apple.finder", width: 1400, height: 900),
        WindowInfo(id: 102, title: "stream.py", appName: "Code",
                   bundleID: "com.microsoft.VSCode", width: 1440, height: 900),
        WindowInfo(id: 103, title: "Packing list", appName: "Notes",
                   bundleID: "com.apple.Notes", width: 1360, height: 880),
        WindowInfo(id: 104, title: "Release notes", appName: "Safari",
                   bundleID: "com.apple.Safari", width: 1400, height: 920),
        WindowInfo(id: 105, title: "Team chat", appName: "Messages",
                   bundleID: "com.apple.MobileSMS", width: 1280, height: 880),
        WindowInfo(id: 106, title: "zsh", appName: "Terminal",
                   bundleID: "com.apple.Terminal", width: 1400, height: 900),
    ]

    private static let mockApps: [AppInfo] = [
        AppInfo(name: "Calculator", bundleID: "com.apple.calculator"),
        AppInfo(name: "Calendar", bundleID: "com.apple.iCal"),
        AppInfo(name: "Mail", bundleID: "com.apple.mail"),
        AppInfo(name: "Music", bundleID: "com.apple.Music"),
    ]

    /// `-SillAppsMore 1`: hours since each was used and updated, nil for no date.
    private typealias MoreApp = (name: String, used: Double?, updated: Double?)
    private static let moreApps: [MoreApp] = [
        ("App Store", nil, 120), ("Books", 336, 120), ("Chess", 1200, 120), ("Clock", nil, 120), ("Keynote", 60, 50), ("Maps", 26, 120),
        ("Numbers", nil, 1), ("Pages", 3, 1), ("Photos", 0.2, 120), ("Preview", 30, 120), ("Reminders", 100, 120), ("Weather", 9000, 120),
    ]

    /// A client populated as if a Mac had just sent its whole catalog. Main thread.
    ///
    /// `active` is what the Mac would be streaming: the default is Code's window, as the boards
    /// draw it. `.none` is the state a fresh connection starts in — nothing picked yet, so the app
    /// drawer opens by itself — which the harness asks for with `-SillActive none`.
    static func client(active: StreamSource = .window(102), settings: SettingsCase = .default,
                       menus: MenuCase? = .code, pointer: String? = nil, pencilPointer: Bool = false) -> StreamClient {
        let client = StreamClient()
        // Never browses, not even after the panel's Disconnect, when a remembered Mac would look
        // missing from a network the mock never looked at.
        client.mockDiscovery = true
        client.connected = true
        // `-SillMockMacName <name>`: another name for the mock Mac (a long one for the clipboard's chip, #215).
        let macName = UserDefaults.standard.string(forKey: "SillMockMacName") ?? "Mac mini"
        client.status = "Connected to \(macName)"
        client.macName = macName
        client.windows = mockWindows
        // `-SillWindowFullScreen N`: the Nth of them is in the Mac's own full screen (`WindowInfo.fullScreen`), 1 the first.
        let inFullScreen = UserDefaults.standard.integer(forKey: "SillWindowFullScreen")
        if inFullScreen > 0, inFullScreen <= client.windows.count { client.windows[inFullScreen - 1].fullScreen = true }
        // `-SillWindowMinimized N`: the Nth is minimized to the Mac's Dock (`WindowInfo.minimized`), with the last picture of
        // it; and `-SillWindowNoPicture 1`: the Mac has none, so its app's icon shows.
        let inDock = UserDefaults.standard.integer(forKey: "SillWindowMinimized")
        if inDock > 0, inDock <= client.windows.count { client.windows[inDock - 1].minimized = true }
        client.active = active
        // `-SillAppsFewOpen 1`: two apps open alone (Code and Notes), so the Apps list's other sections are in view.
        if UserDefaults.standard.bool(forKey: "SillAppsFewOpen") { client.windows = Array(client.windows[1...2]) }
        client.apps = mockApps
        // `-SillAppsMore 1`: a Mac's worth of apps in the Apps list, with a day each for its sorts by date (kind 63), as a Mac
        // answers; `-SillAppDatesOld 1`: a Mac from before the dates.
        if UserDefaults.standard.bool(forKey: "SillAppsMore") {
            client.apps += moreApps.map { AppInfo(name: $0.name, bundleID: "com.apple." + $0.name.replacingOccurrences(of: " ", with: "")) }
            let now = Date().timeIntervalSince1970
            func dates(_ of: String, _ hours: (MoreApp) -> Double?) -> AppDates {
                AppDates(of: of, dates: Dictionary(uniqueKeysWithValues: zip(client.apps.suffix(moreApps.count), moreApps).compactMap { app, m in
                    hours(m).map { (app.bundleID, now - $0 * 3600) }
                }), system: of == AppDates.updated ? client.apps.suffix(moreApps.count).filter { !["Pages", "Numbers", "Keynote"].contains($0.name) }.map(\.bundleID) : nil)
            }
            client.appDates = [AppDates.used: dates(AppDates.used, \.used), AppDates.updated: dates(AppDates.updated, \.updated)]
        }
        client.hostAppDates = UserDefaults.standard.bool(forKey: "SillAppDatesOld") ? nil : AppDates.generation
        // The keys a Mac does itself (kind 67), all of them; `-SillMacKeysOld 1`: a Mac from before them; `-SillMacShortcuts off`: its
        // shortcuts' switch off, `none`: a Mac with no shortcut, `fail`: one that could not list them. A made-up Mac answers each.
        let shortcuts = UserDefaults.standard.string(forKey: "SillMacShortcuts")
        client.macKeys.listed(UserDefaults.standard.bool(forKey: "SillMacKeysOld") ? nil : MacKey.allCases.map(\.rawValue).filter { shortcuts != "off" || $0 != "shortcut" })
        client.macKeys.send = { [weak client] ask in
            DispatchQueue.main.async { client?.macKeys.received(Self.answer(ask, shortcuts: shortcuts)) }
        }
        // `-SillKeyNotice <key>|<reason's words>`: what a key the Mac did, or could not, says over the picture, until the app ends.
        if let words = UserDefaults.standard.string(forKey: "SillKeyNotice") {
            client.keyNotice = MacKey(rawValue: words).flatMap { KeyRowMac.notice($0, Self.answer(MacKeyAsk(key: $0.rawValue, n: 0), shortcuts: nil)) }
                ?? KeyRowMac.Notice(symbol: "exclamationmark.circle", text: words, bad: true)
        }
        client.videoSize = CGSize(width: 2800, height: 1800)
        // `-SillVideoSize 848x844`: the mock's frame at another shape, so the harness draws a phone's
        // Larger Picture pane as a window the Mac fitted to its room would make it (or a taller one).
        if let raw = UserDefaults.standard.string(forKey: "SillVideoSize") {
            let parts = raw.lowercased().split(separator: "x").compactMap { Double($0) }
            if parts.count == 2, parts[0] > 0, parts[1] > 0 {
                client.videoSize = CGSize(width: parts[0], height: parts[1])
            } else {
                print("-SillVideoSize \(raw): not WxH")
            }
        }
        // `-SillMockVirtualDesktop 1`: its Desktop is the Virtual Desktop, which follows this device's picture.
        MockVirtualDesktop.seed(client)

        var icons: [String: UIImage] = [:]
        for app in mockWindows.map({ ($0.bundleID, $0.appName) }) + client.apps.map({ ($0.bundleID, $0.name) }) {
            icons[app.0] = icon(colour: boardColours[app.0] ?? 0x3A3D44, initials: String(app.1.prefix(2)))
        }
        client.icons = icons

        var thumbnails: [UInt32: UIImage] = [:]
        for (index, window) in mockWindows.enumerated() where !(index == inDock - 1 && UserDefaults.standard.bool(forKey: "SillWindowNoPicture")) {
            thumbnails[window.id] = thumbnail(seed: index)
        }
        client.thumbnails = thumbnails

        seed(client, settings: settings)
        // `-SillMicCase <state>` (docs/microphone-plan.md §10.3): Share Microphone's row in one of its states, the
        // mock Mac a Sill.app that takes the microphone (its list's `microphone` and kind 16's `microphone` as the
        // case has them). Without it the mock Mac lists no microphone and has no version: no row, as before.
        if let c = UserDefaults.standard.string(forKey: "SillMicCase") { seedMicrophone(client, c) }
        // `-SillMacLocked 1|2|unlocking|view` (docs/locked-mac-plan.md, docs/off-console-plan.md): the mock Mac's screen is locked (1), it is
        // switched to another user (2), as its LockPolicy sends it (no windows, thumbnails, apps or clipboard,
        // its placeholder streaming as the Desktop, the cover over it), or it was just unlocked and its
        // picture is not back yet ("Unlocking…").
        switch UserDefaults.standard.string(forKey: "SillMacLocked") {
        case let value? where value == "1" || value == "2":
            let why: LockedMac.Why = value == "2" ? .otherUser : .screenLocked
            client.lockWhy = why
            client.lockShade = .locked(why)
            client.windows = []
            client.thumbnails = [:]
            client.apps = []
            client.hostClipboard = nil
            client.active = .desktop
        case "unlocking"?:
            client.lockShade = .unlocking
        case "view"?:
            // The off-console view (docs/off-console-plan.md): switched to another user, the Mac showing this session
            // anyway (its user's switch): the windows, thumbnails and picture as they are, no cover, no clipboard, no
            // menus, the line over the stream, the drawer's and the Settings panel's line.
            client.lockWhy = .otherUser
            client.lockView = true
            client.lockShade = nil
            client.hostClipboard = nil
        default:
            break
        }
        // `-SillOverlayLine asking|shown|openonmac|locked|noanswer`: Pair This iPad…'s line over a
        // session at home that speaks TLS, as the Mac's answer to its ask sets it (the mock never
        // asks: over it the overlay reads "…is showing a code now." as over a plain door).
        if let line = UserDefaults.standard.string(forKey: "SillOverlayLine") {
            let device = StreamClient.deviceWord
            switch line {
            case "asking":
                client.overlayAskLine = DiscoveryPolicy.HomeCopy.overlayAsking(mac: "Mac mini")
                client.overlayAskIsPending = true
            case "shown": client.overlayAskLine = DiscoveryPolicy.overlayLine(.shown, mac: "Mac mini", device: device)
            case "openonmac": client.overlayAskLine = DiscoveryPolicy.overlayLine(.openOnMac, mac: "Mac mini", device: device)
            case "locked": client.overlayAskLine = DiscoveryPolicy.overlayLine(.locked, mac: "Mac mini", device: device)
            case "noanswer": client.overlayAskLine = DiscoveryPolicy.overlayLine(nil, mac: "Mac mini", device: device)
            default: break
            }
        }
        // The clipboard (docs/clipboard-plan.md): `-SillClipboardChip 1` offers the chip over the
        // stream (as after a copy on this device), and `-SillClipboardNote sent|long|notsent|pasted|sending|unreadable` shows a
        // Paste's note in its place and under the Settings group's Paste (`pasted`: with ⌘V, paste right
        // away); neither goes away by itself here.
        if ClipboardPolicy.hostTakes(client.hostClipboard) {
            if UserDefaults.standard.bool(forKey: "SillClipboardChip") { client.clipboardChip = true }
            // `-SillClipboardScript '<t> <step>; …'`: a clipboard of the app's own played through the chip's rule.
            if let script = UserDefaults.standard.string(forKey: "SillClipboardScript") { client.runClipboardScript(script) }
            switch UserDefaults.standard.string(forKey: "SillClipboardNote") {
            case "sent":
                client.clipboardNote = ClipboardNote(text: ClipboardPolicy.Copy.sent(mac: "Mac mini"), spoken: ClipboardPolicy.Copy.sentSpoken(mac: "Mac mini"),
                                                     warning: false, at: 0)
            case "long":
                client.clipboardNote = ClipboardNote(text: ClipboardPolicy.Copy.tooLong(mac: "Mac mini"), spoken: ClipboardPolicy.Copy.tooLong(mac: "Mac mini"),
                                                     warning: true, at: 0)
            case "notsent":
                client.clipboardNote = ClipboardNote(text: ClipboardPolicy.Copy.notSent(mac: "Mac mini"), spoken: ClipboardPolicy.Copy.notSent(mac: "Mac mini"),
                                                     warning: true, at: 0)
            case "pasted":
                let note = ClipboardPolicy.receiptNote(pasted: true, mac: "Mac mini")
                client.clipboardNote = ClipboardNote(text: note.text, spoken: note.spoken, warning: false, at: 0)
            case "sending":
                client.clipboardNote = ClipboardNote(text: ClipboardPolicy.Copy.sending(mac: "Mac mini"),
                                                     spoken: ClipboardPolicy.Copy.sendingSpoken(mac: "Mac mini"), warning: false, at: 0)
            case "unreadable":
                client.clipboardNote = ClipboardNote(text: ClipboardPolicy.Copy.imageUnreadable, spoken: ClipboardPolicy.Copy.imageUnreadable,
                                                     warning: true, at: 0)
            default:
                break
            }
        }
        // Share Camera (docs/camera-plan.md §13.3, G1 and G2): what the mock Mac says of this device's camera and what
        // the camera does, for the Settings rows and the key row's Camera (`-SillCameraCase`, with `-Sill.shareCamera 1` for
        // the switch on). Nothing captures: the mock's camera is never decided.
        seedCamera(client)
        // Recording the stream (#284): `-SillRecording count|starting|on|low` the mock's recording (its count, Starting…,
        // the light, the light low on space; no recorder runs), `-SillRecordingNote saved|parts|left|ended|space|failed|
        // gaveup|nospace` the note after one, kept.
        client.mockRecording(UserDefaults.standard.string(forKey: "SillRecording"), note: UserDefaults.standard.string(forKey: "SillRecordingNote"))
        seedFiles(client)
        // nil under `-SillLive 1`: the mock is never shown then, and must say nothing on the console. A
        // locked mock Mac has no app's menus (`-SillMacLocked 1`: an empty top level, no Menus button).
        if let menus { client.showMockMenus(macMenus(client.macLocked ? MenuCase.none : menus)) }   // the view too: no app's menus
        if let pointer { seedPointer(client, pointer, pencilPointer: pencilPointer) }
        return client
    }

    /// Share Microphone's states for the harness's photos: `ready` (off, the Mac ready), `waiting` (on, no app on
    /// the Mac uses Sill Microphone), `inuse`, `another` (on, another device took it), `anotheroff` (off, another
    /// device's in use), `off` (the Mac's switch off), `setup` (Sill Microphone not set up), `unpaired`, `refused`,
    /// `older` (a Sill.app without the field), `denied` (the permission refused), `interrupted` (a call), `noinput`
    /// and `window` (another window sends it).
    private static func seedMicrophone(_ client: StreamClient, _ c: String) {
        client.hostVersion = "0.7.0"
        let codecs = MicrophoneCodec.hostTakes
        var list: Int? = MicrophoneCodec.generation
        var state: MicrophoneState? = MicrophoneState(state: MicrophoneState.idle, codecs: codecs)
        var on = false
        var permission = MicrophonePolicy.Permission.granted
        switch c {
        case "ready": break
        case "waiting": on = true
        case "inuse": on = true; state = MicrophoneState(state: MicrophoneState.inUse, codecs: codecs); StreamClient.debugMicrophoneHeard = true
        case "another": on = true; state = MicrophoneState(state: MicrophoneState.another, codecs: codecs, device: "Noah’s iPhone")
        case "anotheroff": state = MicrophoneState(state: MicrophoneState.another, codecs: codecs, device: "Noah’s iPhone")
        case "off": list = 0; state = MicrophoneState(state: MicrophoneState.off)
        case "setup": list = 0; state = MicrophoneState(state: MicrophoneState.notReady)
        case "unpaired": state = MicrophoneState(state: MicrophoneState.unpaired)
        case "refused": on = true; state = MicrophoneState(state: MicrophoneState.refused)
        case "older": list = nil; state = nil
        case "denied": permission = .denied
        case "interrupted": on = true; client.micHold.began()
        case "noinput": on = true; MicrophoneHub.debugNoInput = true
        case "window": on = true; MicrophoneHub.debugOtherWindow = true
        default: print("-SillMicCase \(c): not a case")
        }
        MicrophoneSwitch.shared.debugSet(on: on, permission: permission)
        client.hostMicrophone = list
        client.micState = state
        #if DEBUG
        print("mic: mock case \(c): list \(list.map(String.init) ?? "none"), state \(state?.state ?? "none"), switch \(on ? "on" : "off"), permission \(permission)")
        #endif
    }

    /// `-SillCameraCase <case>` (the Settings rows and the key row's Camera). The cases: `off` (the Mac's Use iPhone and iPad cameras off: its list
    /// says 0), `update` (a Sill.app from before the camera: "Update Sill"), `notready` (Sill Camera not ready there),
    /// `unpaired`, `idle` (nothing on the Mac uses it), `inuse` (FaceTime does), `another` (iPhone is the Mac's
    /// camera), and the device's pauses while FaceTime wants it: `denied` (with Open Settings), `multitasking`,
    /// `busy`, `thermal`, `nocamera`. A case of the switch's (all but `off`, `update`, `notready` and `unpaired`)
    /// shows what it shows with `-Sill.shareCamera 1`. A locked mock Mac (`-SillMacLocked`) shows none.
    private static func seedCamera(_ client: StreamClient) {
        let defaults = UserDefaults.standard
        guard let raw = defaults.string(forKey: "SillCameraCase") else { return }
        client.cameraSession.mocked = true
        guard !client.macLocked else { return }
        let on = StreamClient.shareCameraOn
        func state(_ s: String, holder: String? = nil, app: String? = nil) -> CameraState { CameraState(state: s, holder: holder, app: app) }
        var look = CameraLook()
        switch raw {
        case "off": client.hostCamera = 0; client.cameraState = state(CameraState.off)
        case "update": client.hostCamera = nil; client.hostVersion = "0.6.3"
        case "notready": client.hostCamera = 0; client.cameraState = state(CameraState.notReady)
        case "unpaired": client.hostCamera = 1; client.cameraState = state(CameraState.unpaired)
        case "idle": client.hostCamera = 1; client.cameraState = state(CameraState.idle); look = CameraLook(offering: on, pause: on ? CameraFormat.waiting : nil)
        case "inuse": client.hostCamera = 1; client.cameraState = state(CameraState.inUse, app: "FaceTime"); look = CameraLook(offering: on, capturing: on)
        case "another": client.hostCamera = 1; client.cameraState = state(CameraState.another, holder: "Noah’s iPhone")
            look = CameraLook(offering: on, pause: on ? CameraFormat.waiting : nil)
        case "denied", "multitasking", "busy", "thermal", "nocamera":
            client.hostCamera = 1
            client.cameraState = state(CameraState.inUse, app: "FaceTime")
            let pause = ["denied": CameraFormat.denied, "multitasking": CameraFormat.multitasking, "busy": CameraFormat.busy,
                         "thermal": CameraFormat.thermal, "nocamera": CameraFormat.unavailable][raw]
            look = CameraLook(offering: on, pause: on ? pause : nil)
        default:
            print("-SillCameraCase \(raw): not a case (off, update, notready, unpaired, idle, inuse, another, denied, multitasking, busy, thermal, nocamera)")
            return
        }
        client.cameraLook = look
        print("harness: camera case \(raw), the switch \(on ? "on" : "off"), \(look.capturing ? "capturing" : "not capturing")")
    }

    /// Files and photos (docs/files-plan.md §12.3): `-SillFilesHost off|old|none|gives` the Mac's `files` (its
    /// switch off; an older Sill on the Mac, which says nothing of files but its version; nothing; it also gives
    /// files); `-SillFiles preparing|offering|sending|finishing|saved|saved3|cancelled|refused|lost|folder|ask`
    /// the chip over the stream (and the Settings panel's line under the Files rows) in that state, or a
    /// file shared into Sill asking to be sent; `incoming|picking|receiving|received|received3|photosSaved|
    /// receiveStopped` a transfer from the Mac (the Mac then gives files: Get Files and the receiving switches
    /// show; `pickingpicture`: the Mac's Open panel in the picture; `pickcancelled`, `picktime`: closed with nothing chosen,
    /// or after its 3 minutes; `receivedmoved`: its file gone to Photos by the switch; `receivedopen`: Open's folder over the
    /// stream, with three files made in this simulator's From ‹Mac›). Neither goes away by itself here. The Sill Folder's below.
    private static func seedFiles(_ client: StreamClient) {
        let defaults = UserDefaults.standard
        seedSync(client)
        switch defaults.string(forKey: "SillFilesHost") {
        case "off"?: client.hostFiles = 0
        case "old"?: client.hostFiles = nil; client.hostVersion = "0.6.3"
        case "none"?: client.hostFiles = nil
        case "gives"?: client.hostFiles = FilePolicy.gives
        default: break
        }
        guard let state = defaults.string(forKey: "SillFiles") else { return }
        let one = ["IMG_1204.heic"], three = ["IMG_1204.heic", "IMG_1205.mov", "Quarterly report.pdf"]
        func shot(_ phase: OutgoingFiles.Phase, _ names: [String], acked: UInt64 = 0) -> OutgoingFiles {
            OutgoingFiles(serial: 1, phase: phase, names: names, total: 48_000_000, acked: acked, since: 0)
        }
        let saved = FileTransfer.done(transfer: 1, kept: three, place: FilesCopy.defaultPlace)
        switch state {
        case "preparing": client.fileOut = shot(.preparing, three)
        case "offering": client.fileOut = shot(.offering, one)
        case "sending": client.fileOut = shot(.sending, one, acked: 20_160_000)
        case "finishing": client.fileOut = shot(.finishing, three, acked: 47_900_000)
        case "saved": client.fileOut = shot(.done(.done(transfer: 1, kept: one, place: FilesCopy.defaultPlace)), one, acked: 48_000_000)
        case "saved3": client.fileOut = shot(.done(saved), three, acked: 48_000_000)
        case "cancelled": client.fileOut = shot(.stopped(reason: FileReason.cancelled.rawValue, message: nil, byPeer: false, name: nil), one)
        case "refused": client.fileOut = shot(.stopped(reason: FileReason.noRoom.rawValue, message: nil, byPeer: true, name: nil), three)
        case "lost": client.fileOut = shot(.stopped(reason: FileReason.lost.rawValue, message: nil, byPeer: false, name: nil), one)
        case "folder": client.fileOut = shot(.stopped(reason: DeviceFilesCopy.folderReason, message: nil, byPeer: false, name: "Holiday"), ["Holiday"])
        case "ask":
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Quarterly report.pdf")
            client.filesShared = FilesShared(sources: [DeviceFiles.Source(url: url, name: "Quarterly report.pdf", scoped: true)], at: 0)
        // From the Mac (docs/files-plan.md §8.4): its question, Get Files waiting, receiving, received, saved to
        // Photos, stopped. Nothing is written but for `receivedopen`: the folder is named only.
        case "incoming", "picking", "pickingpicture", "pickcancelled", "picktime", "receiving", "received", "received3", "photosSaved",
             "receivedmoved", "receivedopen", "receiveStopped":
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(DeviceFilesCopy.folderName(mac: client.macName))
            func inc(_ phase: IncomingFiles.Phase, _ names: [String], written: UInt64 = 0) -> IncomingFiles {
                IncomingFiles(serial: 1, phase: phase, names: names, total: 48_000_000, written: written, since: 0, asked: false, folder: folder)
            }
            if client.hostFiles == nil || client.hostFiles == FilePolicy.takes { client.hostFiles = FilePolicy.gives }
            switch state {
            case "incoming": client.fileIn = inc(.asking, one)
            case "picking": client.fileIn = inc(.picking, [])
            case "pickingpicture":
                client.fileIn = inc(.picking, [])
                client.fileIn?.inPicture = true
            case "pickcancelled": client.fileIn = inc(.stopped(reason: FileReason.nothingChosen.rawValue, message: nil, byPeer: true, name: nil), [])
            case "picktime": client.fileIn = inc(.stopped(reason: FileReason.tookTooLong.rawValue, message: nil, byPeer: true, name: nil), [])
            case "receiving": client.fileIn = inc(.receiving, one, written: 20_160_000)
            case "received": client.fileIn = inc(.done(one), one, written: 48_000_000)
            case "received3": client.fileIn = inc(.done(three), three, written: 48_000_000)
            case "photosSaved": client.fileIn = inc(.done(three), three, written: 48_000_000); client.photosResult = .saved(2)
            // Its only file has gone to Photos by the switch: neither Preview nor Open.
            case "receivedmoved":
                client.fileIn = inc(.done(one), one, written: 48_000_000)
                client.fileIn?.gone = Set(one)
                client.photosResult = .saved(1)
            // Open's folder open over the stream, with files really in it (this simulator's own Documents).
            case "receivedopen":
                let real = SillDocuments.fromMac(client.macName), text = ["Notes.txt", "Plan.txt", "Shopping list.txt"]
                try? FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
                for name in text { try? Data("\(name)\n".utf8).write(to: real.appendingPathComponent(name)) }
                client.fileIn = inc(.done(text), text, written: 48_000_000)
                client.fileIn?.folder = real
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { client.openReceived() }
            default: client.fileIn = inc(.stopped(reason: FileReason.noRoom.rawValue, message: nil, byPeer: false, name: one[0]), one)
            }
        default:
            print("-SillFiles \(state): not a state (preparing, offering, sending, finishing, saved, saved3, cancelled, refused, lost, folder, ask, "
                  + "incoming, picking, pickingpicture, pickcancelled, picktime, receiving, received, received3, photosSaved, receivedmoved, receivedopen, receiveStopped)")
        }
    }

    /// The Sill Folder (docs/files-sync-plan.md): `-SillSyncHost on|off|old` the Mac's word (its switch on, off, an older
    /// Sill), with `-Sill.syncFolder 1` this device's switch on and in sync, for Settings' rows. And `-SillSyncNotice <what>`
    /// what its sync did, on the chip over the stream (§12), in the words SyncNotices gives for the events named here; it
    /// does not go away by itself.
    private static func seedSync(_ client: StreamClient) {
        let defaults = UserDefaults.standard
        switch defaults.string(forKey: "SillSyncHost") {
        case "on"?:
            client.hostSync = SyncPolicy.current
            client.syncStatus = DeviceFiles.SyncStatus(skipped: 0)
        case "off"?: client.hostSync = 0
        case "old"?: client.hostSync = nil; client.hostVersion = "0.6.3"
        default: break
        }
        #if DEBUG
        guard let what = defaults.string(forKey: "SillSyncNotice") else { return }
        typealias E = SyncNotices.Event
        let mac = client.macName.isEmpty ? "the Mac" : client.macName, device = StreamClient.deviceWord
        let events: [E]
        switch what {
        case "added": events = [E(.added, "Test/a.txt")]
        case "folder": events = [E(.added, "Test", folder: true)] + (1...12).map { E(.added, "Test/Photo \($0).heic") }
        case "updated": events = [E(.updated, "Quarterly report.pdf")]
        case "renamed": events = [E(.renamed(to: "Trial"), "Test", folder: true)]
        case "moved": events = [E(.renamed(to: "Test/a.txt"), "a.txt")]
        case "deleted": events = [E(.deleted, "Test", folder: true)]
        case "deletedfile": events = [E(.deleted, "Test/a.txt")]
        case "many": events = (1...400).map { E(.added, "File \($0).txt") }
        case "mixed": events = (1...3).map { E(.added, "File \($0).txt") } + [E(.updated, "a.txt"), E(.deleted, "b.txt"), E(.deleted, "Old", folder: true)]
        case "both": events = [E(.keptBoth(copy: "notes (Noah’s iPhone Duo).txt"), "notes.txt")]
        case "noroom": events = [E(.failed(FileReason.noRoom.rawValue, byMac: false), "Holiday.mov")]
        case "toomany": events = [E(.stopped(FileReason.tooMany.rawValue), "")]
        case "own": events = [E(.deleted, "Test", folder: true, onMac: true)]
        case "moving": events = []
        default:
            print("-SillSyncNotice \(what): not one (added, folder, updated, renamed, moved, deleted, deletedfile, many, mixed, both, noroom, toomany, "
                  + "own, moving)")
            return
        }
        client.syncNoticeHeld = true
        client.syncNotice = what == "moving"
            ? SyncNotices.moving(SyncNotices.Moving(transfer: 1, paths: ["Holiday.mov"], updates: 0, total: 1_000_000_000, written: 420_000_000))
            : SyncNotices.notices(events, mac: mac, device: device).first
        #endif
    }

    /// `-SillPointer <state>`: the mock's pointer in one of the plan's states (see the harness's
    /// contract in ContentView and `StreamClient.debugSeedPointer`), over the mock's frame, which the
    /// display view is told of since no parameter sets ever arrive; `pencilPointer` is Q2's flip.
    private static func seedPointer(_ client: StreamClient, _ state: String, pencilPointer: Bool) {
        guard client.debugSeedPointer(state, pencilShows: pencilPointer) else {
            print("-SillPointer \(state): not a state (mac@X,Y, device@X,Y, hidden, pencil@X,Y or pen@X,Y)")
            return
        }
        client.displayView.debugFrameSize(client.videoSize)
    }

    // MARK: - The Mac's menus

    /// `-SillMacMenu`: the Mac's menus in the harness (docs/menu-bar-plan.md §7.8). The mock Mac
    /// answers a menu 0.2 s after it opens and a choice 0.2 s after it is made, unless a case says
    /// otherwise.
    enum MenuCase: String {
        case code       // VS Code's ten menus: File with shortcuts, sections, a ✓, a disabled item and Open Recent ▸; Code › Settings ▸ Themes ▸ three deep; View › Appearance with ✓s and a mixed mark; Run with disabled items
        case blender    // only Blender and Window, as Blender's menu bar reads over Accessibility
        case long       // a Window menu of 300 windows, and a History of 600 (500 sent, and "100 more on the Mac")
        case stale      // Code not answering on the Mac: every menu disabled under the note
        case noaccess   // no Accessibility for Sill on the Mac: the note, no menus
        case none       // no menus (nothing streams, Sill itself frontmost): no Menus button
        case slow       // code's menus, each answered after 1.5 s (UIKit's placeholder meanwhile)
        case timeout    // code's menus, never answered: "Mac mini didn’t answer. Open the menu again." after 4 s
        case refuse     // code's menus, every choice refused: "The menus changed. Open the menu again."
    }

    /// What the mock Mac sends: its top level, every menu's items by id, and how it answers.
    struct MacMenus {
        let topLevel: MacMenu
        let tree: [String: [MacMenuItem]]
        /// How long a fetch waits for its answer; nil: for ever (`timeout`).
        let fetchDelay: Double?
        let refusesChoices: Bool

        /// The answer to a kind 27, as a host sends it: at most 500 items, `more` for the rest.
        func answer(_ r: FetchMenu) -> MacMenu {
            let items = tree[r.id ?? ""] ?? []
            let sent = Array(items.prefix(500))
            return MacMenu(version: topLevel.version, answering: r.token, menu: r.id, items: sent,
                           more: items.count > sent.count ? items.count - sent.count : nil)
        }

        /// The answer to a kind 25.
        func answer(_ r: PressMenuItem) -> MacMenu {
            refusesChoices
                ? MacMenu(version: topLevel.version, answering: r.token, pressed: false, note: MacMenuState.changedNote)
                : MacMenu(version: topLevel.version, answering: r.token, pressed: true)
        }
    }

    static func macMenus(_ c: MenuCase) -> MacMenus {
        func top(_ titles: [String], app: String?, bundleID: String? = nil, stale: Bool? = nil, note: String? = nil) -> MacMenu {
            MacMenu(version: 3, app: app, bundleID: bundleID,
                    menus: titles.enumerated().map { MacMenuItem(id: "\($0.offset + 1)", title: $0.element, submenu: true) },
                    stale: stale, note: note)
        }
        let codeTitles = ["Code", "File", "Edit", "Selection", "View", "Go", "Run", "Terminal", "Window", "Help"]
        let vscode = "com.microsoft.VSCode"
        switch c {
        case .code, .slow, .timeout, .refuse, .stale:
            let stale = c == .stale
            return MacMenus(topLevel: top(codeTitles, app: "Code", bundleID: vscode, stale: stale ? true : nil,
                                          note: stale ? "Code isn’t responding." : nil),
                            tree: codeTree,
                            fetchDelay: c == .slow ? 1.5 : c == .timeout ? nil : 0.2,
                            refusesChoices: c == .refuse)
        case .blender:
            return MacMenus(topLevel: top(["Blender", "Window"], app: "Blender", bundleID: "org.blenderfoundation.blender"),
                            tree: ["1": items("1", ["About Blender", "—", "Preferences… | ⌘,", "—", "Services ▸", "—",
                                                    "Hide Blender | ⌘H", "Hide Others | ⌥⌘H", "Show All", "—", "Quit Blender | ⌘Q"]),
                                   "1.4": items("1.4", ["!No Services Apply"]),
                                   "2": items("2", ["Minimize | ⌘M", "Zoom", "—", "Toggle Window Fullscreen | ⌃⌘F", "Toggle System Console",
                                                    "—", "Bring All to Front", "—", "✓untitled.blend"])],
                            fetchDelay: 0.2, refusesChoices: false)
        case .long:
            let windows = (1...300).map { "Window \($0) — notes-\($0).md" }
            let history = (1...600).map { "Visited page \($0)" }
            return MacMenus(topLevel: top(["Code", "File", "Window", "History"], app: "Code", bundleID: vscode),
                            tree: ["1": codeTree["1"] ?? [], "2": codeTree["2"] ?? [],
                                   "3": items("3", ["Minimize | ⌘M", "Zoom", "—"] + windows),
                                   "4": items("4", history)],
                            fetchDelay: 0.2, refusesChoices: false)
        case .noaccess:
            return MacMenus(topLevel: MacMenu(version: 3, app: "Code", bundleID: vscode, menus: [],
                                              note: "Allow Accessibility for Sill on the Mac (System Settings › Privacy & Security › Accessibility)."),
                            tree: [:], fetchDelay: 0.2, refusesChoices: false)
        case .none:
            return MacMenus(topLevel: MacMenu(version: 3, menus: []), tree: [:], fetchDelay: 0.2, refusesChoices: false)
        }
    }

    /// VS Code's menus as a Mac with this build reads them (a selection of each).
    private static let codeTree: [String: [MacMenuItem]] = [
        "1": items("1", ["About Visual Studio Code", "—", "Settings ▸", "—", "Services ▸", "—", "Hide Visual Studio Code | ⌘H",
                         "Hide Others | ⌥⌘H", "Show All", "—", "Quit Visual Studio Code | ⌘Q"]),
        "1.2": items("1.2", ["Settings | ⌘,", "Extensions | ⇧⌘X", "Keyboard Shortcuts [⌘K ⌘S]", "Snippets", "Tasks", "—",
                             "Themes ▸", "—", "Backup and Sync Settings…", "Online Services Settings"]),
        "1.2.6": items("1.2.6", ["Color Theme [⌘K ⌘T]", "File Icon Theme", "Product Icon Theme"]),
        "1.4": items("1.4", ["!No Services Apply", "—", "Services Settings"]),
        "2": items("2", ["New Text File | ⌘N", "New File… | ⌃⌥⌘N", "—", "Open Recent ▸", "Open… | ⌘O", "Open Folder…",
                         "New Window | ⇧⌘N", "—", "Save Workspace As…", "Save | ⌘S", "Save As… | ⇧⌘S", "—",
                         "✓Auto Save", "—", "!Revert File", "Close Editor | ⌘W", "Close Window | ⇧⌘W"]),
        "2.3": items("2.3", ["Reopen Closed Editor | ⇧⌘T", "—", "~/Downloads/winstream", "~/Code/site", "~/Notes/trip.md", "—",
                             "More… | ⌃R", "—", "Clear Recently Opened"]),
        "3": items("3", ["Undo | ⌘Z", "Redo | ⇧⌘Z", "—", "Cut | ⌘X", "Copy | ⌘C", "Paste | ⌘V", "—", "Find | ⌘F",
                         "Replace | ⌥⌘F", "—", "Find in Files | ⇧⌘F", "Replace in Files | ⇧⌘H", "—",
                         "Toggle Line Comment | ⌘/", "Toggle Block Comment | ⌥⇧A", "—", "Start Dictation… | fn D",
                         "Emoji & Symbols | fn E"]),
        "4": items("4", ["Select All | ⌘A", "Expand Selection | ⌃⇧⌘→", "Shrink Selection | ⌃⇧⌘←", "—", "Copy Line Up | ⌥⇧↑",
                         "Copy Line Down | ⌥⇧↓", "Move Line Up | ⌥↑", "Move Line Down | ⌥↓", "—",
                         "Add Cursor Above | ⌥⌘↑", "Add Cursor Below | ⌥⌘↓", "—", "Column Selection Mode"]),
        "5": items("5", ["Command Palette… | ⇧⌘P", "Open View…", "—", "Appearance ▸", "Editor Layout ▸", "—",
                         "Explorer | ⇧⌘E", "Search | ⇧⌘F", "Source Control | ⌃⇧G", "Run | ⇧⌘D", "Extensions | ⇧⌘X", "—",
                         "Problems | ⇧⌘M", "Output | ⇧⌘U", "Terminal | ⌃`", "—", "✓Word Wrap | ⌥Z"]),
        "5.3": items("5.3", ["Full Screen | ⌃⌘F", "Zen Mode [⌘K Z]", "Centered Layout", "—", "✓Primary Side Bar | ⌘B",
                             "Secondary Side Bar | ⌥⌘B", "✓Status Bar", "~Minimap", "✓Panel | ⌘J"]),
        "5.4": items("5.4", ["Split Up", "Split Down", "Split Left", "Split Right", "—", "Single", "Two Columns", "Three Columns"]),
        "6": items("6", ["Back | ⌃-", "Forward | ⌃⇧-", "Last Edit Location [⌘K ⌘Q]", "—", "Go to File… | ⌘P",
                         "Go to Symbol in Workspace… | ⌘T", "—", "Go to Symbol in Editor… | ⇧⌘O", "Go to Definition | F12",
                         "Go to Line/Column… | ⌃G"]),
        "7": items("7", ["Start Debugging | F5", "Run Without Debugging | ⌃F5", "!Stop Debugging | ⇧F5",
                         "!Restart Debugging | ⇧⌘F5", "—", "Open Configurations", "Add Configuration…", "—",
                         "!Step Over | F10", "!Step Into | F11", "!Step Out | ⇧F11", "—", "Toggle Breakpoint | F9"]),
        "8": items("8", ["New Terminal | ⌃⇧`", "Split Terminal | ⌘\\", "—", "Run Task…", "Run Build Task… | ⇧⌘B",
                         "Run Active File", "Run Selected Text"]),
        "9": items("9", ["Minimize | ⌘M", "Zoom", "Fill | fn ⌃F", "Center | fn ⌃C", "—", "Bring All to Front", "—",
                         "✓stream.py — winstream", "index.html — site"]),
        "10": items("10", ["Welcome", "Show All Commands | ⇧⌘P", "Documentation", "Editor Playground", "Show Release Notes", "—",
                           "Keyboard Shortcuts Reference [⌘K ⌘R]", "Video Tutorials", "Tips and Tricks", "—", "Report Issue",
                           "—", "View License", "Privacy Statement", "—", "Toggle Developer Tools | ⌥⌘I"]),
    ]

    /// A menu's items from one line each: "—" a separator, "Title ▸" a submenu, "Title | ⌘S" a
    /// shortcut, and a first "!" (disabled), "✓" (on) or "~" (mixed). Ids from `parent`, 0-based,
    /// separators counted, as the Mac numbers them.
    private static func items(_ parent: String, _ lines: [String]) -> [MacMenuItem] {
        lines.enumerated().map { index, line in
            let id = "\(parent).\(index)"
            if line == "—" { return MacMenuItem(separator: true) }
            var text = Substring(line)
            var enabled: Bool?
            var mark: String?
            if text.hasPrefix("!") { enabled = false; text = text.dropFirst() }
            if text.hasPrefix("✓") { mark = "✓"; text = text.dropFirst() } else if text.hasPrefix("~") && !text.hasPrefix("~/") { mark = "-"; text = text.dropFirst() }
            let parts = text.components(separatedBy: " | ")
            if parts[0].hasSuffix(" ▸") {
                return MacMenuItem(id: id, title: String(parts[0].dropLast(2)), enabled: enabled, submenu: true)
            }
            return MacMenuItem(id: id, title: parts[0], enabled: enabled, mark: mark, key: parts.count > 1 ? parts[1] : nil)
        }
    }

    // MARK: - The Mac's settings

    /// `-SillSettingsCase`: the states the Settings panel has to look right in. The mock streams
    /// 2880×1800 · 60 fps · 15 Mbps over Wi-Fi unless a case says otherwise.
    enum SettingsCase: String {
        case `default`   // Sill.app: saved, the virtual display available and off, Send Audio off (Mute under it shows)
        case cli         // SillHost without --virtual-display: kept until it quits, the switch off and disabled; its
                         // plain door is no paired session, so Direct Wireless is disabled too (2026-10-29)
        case software    // the hardware encoder is down: the callout, a 1440×900 stream under Retina / 120 fps targets
        case custom      // a bitrate set by hand on the Mac: "Custom — 12 Mbps"
        case vdproblem   // the virtual display on, but off for this session after repeated losses
        case vdstream    // a window streaming from the virtual display, 120 fps at Extreme, 300 Mbps: the longest readout
        case legacy      // an older Sill on the Mac: no state ever arrives (connected 10 s ago)
        case pending     // a Quality pick sent 1 s ago that is never answered and never expires: its spinner
        case timeout     // the Mac did not answer a pick: the inline problem
        case direct      // Direct Wireless Connection on (every other case has it off, so its row shows)
        case directlink  // on, and this device connected over it: "Direct" in the readout and the footer's warning
        case nodirect    // a host without the setting (the ipad-host-settings build): no row, and no sound
        case wired       // the session runs over the USB cable (or Ethernet): "Wired" in the readout
        case noroute     // a path that names no link (loopback, a VPN): the readout ends in the bitrate
        case remote          // connected through Tailscale, 48 ms, a saved Mac: the route line, Paired
        case remoteinternet  // connected over the internet, 120 ms
        case remoteslow      // through Tailscale on a slow link (320 ms): the slow-link callout
        case remotepair      // at home over a plain door, Remote Access on, not saved: Pair This iPad…
        case remoteoff       // at home over a plain door, Remote Access off: the footnote only
        case noremote        // at home, an older Mac without kind 18: no Away from home group
        // Pairing at home (docs/home-pairing-plan.md §7.6, §7.9): a session at home over TLS.
        case paired          // a saved Mac, Remote Access on: Paired, and how Sill reaches it from afar
        case pairedoff       // a saved Mac, Remote Access off: Paired, and how to turn it on
        case openpair        // not saved, on a Mac that lets any device in (Require pairing off), Remote Access off: Pair This iPad…,
                             // and Direct Wireless disabled, the session not paired (2026-10-29)
        // Away from home and the link (docs/remote-bundle-plan.md §5.8, §6.7), through Tailscale:
        case away            // the away quality runs (Low · Standard; home Pro · Retina): "Away: Low · Standard"
        case awaymixed       // away, while a device at home is connected: "Home quality: Pro · Retina (…)"
        case awayhome        // at home over Wi‑Fi, Remote Access on: the footnote says what runs away from home
        case linkbehind      // away at Pro · Retina on a link that cannot carry it: the callout and "Use Low · Standard"
        case linkmixed       // behind while a device at home keeps Pro: the callout without a button
        case linklow         // behind at Low · Standard: "Use Very Low"
        case linkleast       // behind at Very Low: "even at Very Low", no button
        case verylow         // away at Very Low: the Quality row, its sentence, and 30 fps at 0.75 Mbps in the header
        case linkstalled     // stalled: the Mac's alone, so no callout
        // The Mac's sound (docs/audio-plan.md §7.8; Send Audio and Mute, the panel's two switches):
        case sound           // the Mac sends its sound: the Send Audio row on, and Mute under it
        case soundoff        // a Mac with sound, Send Audio off: the row off (as `default`), and Mute
        case soundnote       // on, and the Mac could not capture it: the note under the row
        // The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md): a Mac with it, after Virtual Display's row.
        case vdesk           // off, available, a paired session: the switch and what it is
        case vdeskon         // on and shown, 1218 × 800 at 60 Hz: how to reach it, and its size
        case vdeskunpaired   // on a session the Mac does not say is paired: the switch disabled, and why
        case vdeskunavailable // off, and the Mac cannot make it now: disabled, with the Mac's note
        // Open Apps on the Virtual Desktop (2026-11-29): its row under the Virtual Desktop's, on in each case above (the
        // Mac's default), disabled while the Virtual Desktop is off; and turned off with the Virtual Desktop on.
        case vdeskappsoff    // the Virtual Desktop on and shown, Open Apps on the Virtual Desktop off
        case bringold        // a Mac on Sill 0.7.x: the Virtual Desktop on and shown, Open Apps on it on, no kind 54 (its
                             // Bring Windows to the Desktop dimmed, with its line, and the old row shown)
        // Color, HDR's row (with `-SillHDRScreen 1`, the simulator's screen showing none):
        case hdroff          // the Virtual Desktop on and shown, Color SDR (its default)
        case hdron           // HDR chosen and streaming
        case hdrother        // HDR chosen, an iPad mini connected that can't show it: the line, today's picture
        case hdrnovd         // the Virtual Desktop off: the row there and not dimmed, HDR chosen, a window of an HDR screen streaming
        case hdrbehind       // HDR at 120 fps and the encoder holds about 90: the notice over the stream, the callout in Settings
        case filloff         // Virtual Display on and Fill the Picture off (issue #518; on in every other case)
        case nosound         // a Mac without sound (Sill for Mac 0.5.1): the row off and disabled, "Update Sill…", no Mute
    }

    /// The away and link cases: the Mac's two qualities (home Pro · Retina, away Low · Standard unless
    /// the case raises it), the settings this connection controls, what runs, and the link's report.
    private static func seedAway(_ client: StreamClient, _ state: inout HostSettingsState, _ c: SettingsCase) {
        let home = (bitrate: 40_000_000, scale: 2.0)
        var awayPair = (bitrate: 4_000_000, scale: 1.0)
        if c == .linkbehind || c == .linkstalled { awayPair = (40_000_000, 2) }
        if c == .linkleast || c == .verylow { awayPair = (QualityPreset.veryLow.rawValue, 2) }
        let atHome = c == .awayhome
        let running = !(c == .awaymixed || c == .linkmixed || atHome)
        state.away = AwayQuality(homeBitrate: home.bitrate, homeCaptureScale: home.scale, awayBitrate: awayPair.bitrate,
                                 awayCaptureScale: awayPair.scale, thisConnectionAway: !atHome, awayRunning: running)
        // The pair this connection's controls set: the away one away from home.
        let controls = atHome ? home : awayPair
        state.settings.bitrate = controls.bitrate
        state.settings.captureScale = controls.scale
        // What runs: the away pair while every device is away, else the home one; at the rate this device then asks
        // for away: 60, or 120 with `-SillScreenFPS 120 -Sill.highFrameRateAway 1` (High Frame Rate Away).
        let runs = running ? awayPair : home
        let fps = QualityPreset.maxFPS(running ? StreamClient.wantedFPS(route: .vpn("Tailscale"), highFrameRateAway: StreamClient.highFrameRateAwayOn) : 60, bitrate: runs.bitrate)
        let bits = StreamRate.bitrate(per60: runs.bitrate, fps: fps), mbps = max(1, bits / 1_000_000)
        state.stream = QualityPreset.captureScale(runs.scale, bitrate: runs.bitrate) >= 1.5 ? RunningStream(width: 2880, height: 1800, fps: fps, mbps: mbps, onVirtualDisplay: false)
                                         : RunningStream(width: 1440, height: 900, fps: fps, mbps: mbps, onVirtualDisplay: false)
        if bits < 1_000_000 { state.stream?.kbps = bits / 1000 }
        client.macInfo = macInfo()
        client.macInfoSaved = true
        // At home a saved Mac's session speaks TLS since pairing at home, as `paired`'s does.
        if atHome { client.mockHomeTLS = true }
        if !atHome {
            client.remoteRoute = .vpn("Tailscale")
            client.showMockLinkStats(linkStats(rtt: c == .linkbehind || c == .linkmixed || c == .linklow || c == .linkleast || c == .linkstalled ? 180 : 48))
        }
        switch c {
        case .linkbehind:
            state.link = LinkReport(state: LinkReport.behind, withheldPerSecond: 52, bitrate: 40_000_000, carriedKbps: 6_400,
                                    suggestedBitrate: 4_000_000, suggestedCaptureScale: 1)
        case .linkmixed:
            state.link = LinkReport(state: LinkReport.behind, withheldPerSecond: 44, bitrate: 40_000_000, carriedKbps: 9_100,
                                    suggestedBitrate: 4_000_000, suggestedCaptureScale: 1)
        case .linklow:
            state.link = LinkReport(state: LinkReport.behind, withheldPerSecond: 20, bitrate: 4_000_000, carriedKbps: 2_100)
            state.link?.belowLow = QualityPreset.veryLow.rawValue
        case .linkleast:
            state.link = LinkReport(state: LinkReport.behind, withheldPerSecond: 9, bitrate: QualityPreset.veryLow.rawValue, carriedKbps: 500)
        case .linkstalled:
            state.link = LinkReport(state: LinkReport.stalled, withheldPerSecond: 60, bitrate: 40_000_000)
        default:
            break
        }
    }

    /// `-SillMockKeyExchange hybrid|olddevice|oldmac|classical`: the mock connection's key exchange (KeyExchange), for the panel
    /// header's line and Stats for Nerds' row; none without it, as for a connection whose hellos were not read.
    static func keyExchange() -> KeyExchange? {
        switch UserDefaults.standard.string(forKey: "SillMockKeyExchange") {
        case "hybrid": return .sample(offered: true, chosen: true)
        case "olddevice", "classical": return .sample(offered: false, chosen: false)
        case "oldmac": return .sample(offered: true, chosen: false)
        default: return nil
        }
    }

    /// When the mock Mac was paired, for the card about its connection.
    static var pairedAt: Date { Date(timeIntervalSinceNow: -22 * 86_400) }

    /// The Mac's kind 18 in the remote cases: Tailscale's name and addresses, and Wi‑Fi.
    static func macInfo(remoteAccess: Bool = true, internet: Bool = false) -> MacInfo {
        var addresses = [MacAddress(host: "mac-mini.tail1234.ts.net", kind: MacAddress.vpn, via: "Tailscale"),
                         MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale"),
                         MacAddress(host: "192.168.1.20", kind: MacAddress.lan, via: "Wi\u{2011}Fi")]
        if internet { addresses.append(MacAddress(host: "203.0.113.9", kind: MacAddress.internet, via: "Router")) }
        return MacInfo(macID: "A3C5HR4RBV67YR21", name: "Mac mini", issuedAt: 1_790_265_600, remoteAccess: remoteAccess,
                       remotePort: 7455, internet: internet, addresses: remoteAccess ? addresses : [], kind: MacKind.macMini)
    }

    /// One second of link numbers with this round trip (ms), for the route line.
    static func linkStats(rtt: Double) -> StreamClient.LinkStats {
        StreamClient.LinkStats(fps: 60, frameAge: StreamClient.MedianMax([rtt / 2 + 4]),
                               rtt: StreamClient.MedianMax([rtt - 2, rtt, rtt + 3]))
    }

    /// Lays a case's state into the client as if the Mac had sent it on this connection.
    private static func seed(_ client: StreamClient, settings c: SettingsCase) {
        client.sessionClock.began(at: Date().addingTimeInterval(c == .legacy ? -10 : -60))
        client.keyExchange = keyExchange()
        // `-SillMockQuantumIdentity proved|waiting|missing`: whether the mock Mac proved its post-quantum identity.
        switch UserDefaults.standard.string(forKey: "SillMockQuantumIdentity") {
        case "proved": client.quantumStanding = .proved
        case "waiting": client.quantumStanding = .waiting
        case "missing": client.quantumStanding = .missing
        default: break
        }
        // How this session reaches the Mac: read from the connection, whatever the Mac runs.
        // Away from home the route line under the readout says how instead (`remote`,
        // `remoteinternet`, `remoteslow`), and the readout ends in the bitrate.
        switch c {
        case .directlink: client.route = .direct
        case .wired: client.route = .wired
        case .noroute, .remote, .remoteinternet, .remoteslow, .away, .awaymixed, .linkbehind, .linkmixed, .linklow, .linkleast, .verylow, .linkstalled:
            client.route = nil
        default: client.route = .wifi
        }
        // A Mac from this build takes the trackpad gestures and the Pencil as a pen (its window list
        // says so); an older one does not, and its Settings panel says to update it.
        client.hostGestures = c == .legacy ? nil : TrackpadGesture.generation
        client.hostPencil = c == .legacy ? nil : PenInput.generation
        // …and shares its clipboard (`WindowList.clipboard` 2, text and images): the Settings panel's Share
        // Clipboard and Include Images. `-SillMockClipboard 1`: a Mac that shares text alone (a Mac before
        // images, or one whose Include images is off), with no Include Images row.
        let defaults = UserDefaults.standard
        let generation = defaults.object(forKey: "SillMockClipboard") != nil ? defaults.integer(forKey: "SillMockClipboard") : ClipboardPolicy.generation
        client.hostClipboard = c == .legacy ? nil : generation
        // …and a two-finger pinch and turn (`WindowList.pinch` 1): the Settings panel's Pinch row, which `legacy` dims.
        client.hostPinch = c == .legacy ? nil : Pinch.generation
        // …and the function row as its icons say (`WindowList.specialKeys` 1, #297); `-SillSpecialKeys 0`: a Mac before it.
        client.hostSpecialKeys = c == .legacy || defaults.string(forKey: "SillSpecialKeys") == "0" ? nil : SpecialKey.generation
        // `-SillKeyLegends french`: a Mac with a French layout, for the caps of Sill's own keyboard (`WindowList.keyLegends`, #403).
        if defaults.string(forKey: "SillKeyLegends") == "french" {
            client.hostKeyLegends = KeyLegends(bare: "qbcdefghijkl,noparstuvzxyw&é\"'(§è!çà)-^$`mù<;:=".map(String.init),
                                               shifted: "QBCDEFGHIJKL?NOPARSTUVZXYW1234567890°_¨*£M%>./+".map(String.init))
        }
        // …and has native touch (`WindowList.nativeTouch`) only with `-SillMockNativeTouch N` (0 not now, 1 it can, 2 ready):
        // without it, a Mac before native touch, with an older macOS or with its switch off.
        client.hostNativeTouch = c == .legacy || defaults.object(forKey: "SillMockNativeTouch") == nil ? nil : defaults.integer(forKey: "SillMockNativeTouch")
        // …and shows in its menu that a device records the stream (`WindowList.recordings` 1, #284).
        client.hostRecordings = c == .legacy ? nil : 1
        // …and brings a window to the Desktop a device shows (`WindowList.desktopPick` 1, kind 54): the panel's Bring Windows
        // to the Desktop, which `legacy` and `bringold` dim. `-bringWindowsToDesktop 0` and `-bringWindowsFill 0` (launch
        // arguments, never saved) show the switches off.
        client.hostDesktopPick = c == .legacy || c == .bringold ? nil : DesktopPick.generation
        // …and says where taps land in text fields (`WindowList.textFocus` 1, kind 64): Keyboard for Text Fields, which
        // `legacy` dims.
        client.hostTextFocus = c == .legacy ? nil : TextFocus.placesGeneration
        // …and starts a device on the Virtual Desktop (`WindowList.desktopStart` 1): Start on the Virtual Desktop, dimmed by
        // `bringold` and while the case's Virtual Desktop is off. `-startOnVirtualDesktop 1` (a launch argument, never saved)
        // shows it on, and the Desktop button counting from the Virtual Desktop.
        client.hostDesktopStart = c == .legacy || c == .bringold ? nil : DesktopDisplays.startGeneration
        // …and says its battery (`WindowList.macBattery`): 64%, or `-SillMockBattery 57,charging|none|unknown` (SILL_TEST_
        // BATTERY's words: a Mac without one, or one that says nothing, as an older Mac). The Duo's Mac Battery style.
        let battery = defaults.string(forKey: "SillMockBattery").flatMap(MacBattery.test) ?? .some(MacBattery(percent: 64))
        client.macBattery = c == .legacy ? nil : battery
        // …and takes files (`WindowList.files` 1, docs/files-plan.md): the panel's Files rows. The CLI's plain
        // door says nothing of files, and an older Mac neither.
        client.hostFiles = c == .legacy || c == .cli ? nil : FilePolicy.takes
        guard c != .legacy else { return }
        var state = HostSettingsState(
            // A Mac with sound, Send Audio off, as Sill for Mac has it since the sound came: the panel's
            // Send Audio switch and Mute under it show. `nosound` and `nodirect` are older Macs. A
            // paired session (`sessionPaired`, 2026-10-29), whose Direct Wireless switch works.
            settings: StreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false,
                                     directWireless: false, sendAudio: false, virtualDesktop: nil, virtualDesktopApps: nil),
            persistent: true, virtualDisplayAvailable: true, softwareEncoder: false,
            stream: RunningStream(width: 2880, height: 1800, fps: 60, mbps: 15, onVirtualDisplay: false),
            sessionPaired: true)
        // `-SillFrameRate <fps>`: the Mac's Frame Rate is that one, for photos of the row.
        if let fps = UserDefaults.standard.string(forKey: "SillFrameRate").flatMap(Int.init) { state.settings.maxFPS = fps }
        // A Mac from 0.7.1 on takes 30 fps (#489), and 80 (2026-12-27); `nodirect` and `nosound` are older Macs, which say nothing.
        state.qualities = c == .nodirect || c == .nosound ? nil : SettingsChoices.bitrate   // an older Mac: no Very Low
        state.frameRates = c == .nodirect || c == .nosound ? nil : SettingsChoices.maxFPS
        // Fill the Picture (issue #518), on as a Mac has it; none from an older Mac (`nodirect`, `nosound`).
        state.settings.fillPicture = true
        switch c {
        case .cli:
            state.persistent = false
            state.virtualDisplayAvailable = false
            state.virtualDisplayNote = "Start SillHost with --virtual-display to use it."
            state.sessionPaired = false   // the plain door sees no key
        case .software:
            state.softwareEncoder = true
            state.stream = RunningStream(width: 1440, height: 900, fps: 60, mbps: 15, onVirtualDisplay: false)
        case .custom:
            state.settings.bitrate = 12_000_000
            state.stream?.mbps = 12
        case .vdproblem:
            state.settings.virtualDisplay = true
            state.virtualDisplayNote = "Off for this session: the system removed the virtual display 3 times. Turn it off and on to try again."
        case .vdstream:
            state.settings.virtualDisplay = true
            state.settings.bitrate = 150_000_000
            state.stream = RunningStream(width: 3024, height: 1898, fps: 120, mbps: 300, onVirtualDisplay: true)
        case .direct:
            state.settings.directWireless = true
        case .directlink:
            state.settings.directWireless = true
            client.connectedDirectly = true
        case .nodirect:
            state.settings.directWireless = nil
            state.settings.sendAudio = nil
            state.settings.fillPicture = nil
            state.sessionPaired = nil
        case .remote, .remoteslow:
            client.remoteRoute = .vpn("Tailscale")
            client.macInfo = macInfo()
            client.macInfoSaved = true
            client.showMockLinkStats(linkStats(rtt: c == .remoteslow ? 320 : 48), slow: c == .remoteslow)
            state.stream = RunningStream(width: 2880, height: 1800, fps: 60, mbps: 15, onVirtualDisplay: false)
        case .remoteinternet:
            client.remoteRoute = .internet
            client.macInfo = macInfo(internet: true)
            client.macInfoSaved = true
            client.showMockLinkStats(linkStats(rtt: 120))
        case .remotepair:
            client.macInfo = macInfo()
            state.sessionPaired = nil   // a Mac with a plain door, from before 2026-10-29
        case .remoteoff:
            client.macInfo = macInfo(remoteAccess: false)
            state.sessionPaired = nil
        case .paired, .pairedoff:
            client.macInfo = macInfo(remoteAccess: c == .paired)
            client.macInfoSaved = true
            client.mockHomeTLS = true
        case .openpair:
            client.macInfo = macInfo(remoteAccess: false)
            client.mockHomeTLS = true
            state.sessionPaired = false
        case .away, .awaymixed, .awayhome, .linkbehind, .linkmixed, .linklow, .linkleast, .verylow, .linkstalled:
            seedAway(client, &state, c)
        case .sound:
            state.settings.sendAudio = true
        case .soundoff:
            state.settings.sendAudio = false
        case .soundnote:
            state.settings.sendAudio = true
            // The host's words (HostStatusSnapshot.Audio.note) for a start that ran out of time.
            state.audioNote = "Couldn’t capture the sound of Safari: the stream did not start within 2 s."
        case .nosound:
            state.settings.sendAudio = nil
            state.settings.fillPicture = nil
        case .filloff:
            state.settings.virtualDisplay = true
            state.settings.fillPicture = false
        case .vdesk:
            state.settings.virtualDesktop = false
            state.settings.virtualDesktopApps = true
            state.virtualDesktopState = VirtualDesktopState(available: true, shown: false, size: "1218x800@2", hz: 60)
        case .vdeskon:
            state.settings.virtualDesktop = true
            state.settings.virtualDesktopApps = true
            state.virtualDesktopState = VirtualDesktopState(available: true, shown: true, size: "1218x800@2", hz: 60)
        case .hdroff, .hdron, .hdrother, .hdrnovd, .hdrbehind:
            state.settings.virtualDesktop = c != .hdrnovd
            state.settings.virtualDesktopApps = true
            state.virtualDesktopState = VirtualDesktopState(available: true, shown: c != .hdrnovd, size: "1402x850@2", hz: 120)
            state.settings.hdr = (c == .hdroff ? HDRChoice.off : .pq).rawValue
            state.stream = RunningStream(width: 2804, height: 1700, fps: 120, mbps: 30, onVirtualDisplay: false)
            state.hdr = HDRState(running: c == .hdron || c == .hdrbehind || c == .hdrnovd ? "pq" : nil,
                                 without: c == .hdrother ? "iPad mini" : nil, keepsUpAt: c == .hdrbehind ? 90 : nil,
                                 choices: HDRChoice.offered.map(\.rawValue))
        case .vdeskunpaired:
            state.settings.virtualDesktop = false
            state.settings.virtualDesktopApps = true
            state.sessionPaired = false
            state.virtualDesktopState = VirtualDesktopState(available: true, shown: false)
        case .vdeskunavailable:
            state.settings.virtualDesktop = false
            state.settings.virtualDesktopApps = true
            state.virtualDesktopState = VirtualDesktopState(available: false, note: VirtualDesktopWords.needsScreenRecording, shown: false)
        case .vdeskappsoff:
            state.settings.virtualDesktop = true
            state.settings.virtualDesktopApps = false
            state.virtualDesktopState = VirtualDesktopState(available: true, shown: true, size: "1218x800@2", hz: 60)
        case .bringold:
            state.settings.virtualDesktop = true
            state.settings.virtualDesktopApps = true
            state.virtualDesktopState = VirtualDesktopState(available: true, shown: true, size: "1218x800@2", hz: 60)
        case .noremote:
            state.sessionPaired = nil   // an older Mac
        case .default, .legacy, .pending, .timeout, .wired, .noroute:
            break
        }
        // `-SillSound on|muted|off|failed`: the Mac sends its sound (Send Audio on), and this device plays it or has it
        // muted (Mute off or on; the mock plays nothing); Send Audio off; on, and macOS never answered. Never saved.
        switch UserDefaults.standard.string(forKey: "SillSound") {
        case "on"?: state.settings.sendAudio = true; client.soundMuted = false
        case "muted"?: state.settings.sendAudio = true; client.soundMuted = true
        case "off"?: state.settings.sendAudio = false; client.soundMuted = false
        case "failed"?:
            state.settings.sendAudio = true; client.soundMuted = false
            state.audioNote = "Couldn’t get the sound: macOS didn’t answer. It’s off until a device connects again."
        default: break
        }
        // `-SillLinkLine behind`: the Mac reports the link behind on this connection, whatever the
        // case, so the stream screen shows its line (with the panel closed). Its suggestion is the
        // host's for a slow link (LinkJudge.suggestion): Low, with Standard from Retina; at Low, the
        // same bitrate at Standard from Retina, and Very Low from Low · Standard.
        if UserDefaults.standard.string(forKey: "SillLinkLine") == "behind", state.link == nil {
            let bitrate = state.settings.bitrate, retina = state.settings.captureScale >= 1.5, low = QualityPreset.low.rawValue
            let suggestion: (bitrate: Int, captureScale: Double?)? = bitrate > low ? (low, retina ? 1 : nil) : (retina ? (bitrate, 1) : nil)
            state.link = LinkReport(state: LinkReport.behind, withheldPerSecond: 52, bitrate: bitrate, carriedKbps: 2_100,
                                    suggestedBitrate: suggestion?.bitrate, suggestedCaptureScale: suggestion?.captureScale)
            if suggestion == nil, bitrate == low { state.link?.belowLow = QualityPreset.veryLow.rawValue }
        }
        if client.macInfo != nil { client.macInfoAt = Date().addingTimeInterval(-59) }
        var ledger = SettingsLedger()
        _ = ledger.receive(state)
        if c == .pending {
            _ = ledger.pick(HostSettingsChange(bitrate: 25_000_000), token: 0, now: ProcessInfo.processInfo.systemUptime - 1)
            client.mockFrozen = true
        }
        client.settings = ledger
        client.hdrNotice.heard(ledger.host?.hdr)
        client.setupKept = defaults.bool(forKey: "SillSetupKept")
        if c == .timeout { client.settingsProblem = "Mac mini didn’t answer. Try again." }
    }

    // MARK: - The connect screen

    /// `-SillConnectCase`: the connect screen's discovery states. The mock is not connected and never
    /// browses (`mockDiscovery`): Search Nearby and a row's tap only change what it shows.
    enum ConnectCase: String {
        case looking   // the first seconds: nothing listed yet
        case hint      // nothing listed after the network's 3 s: the hint and Search Nearby
        case nearby    // searching nearby: a Wi-Fi row, then Direct rows (one with a long name)
        case methods   // every word a row can end in: Wired, Wi-Fi, none, long names with Wired and Wi-Fi, Direct
        case denied    // Local Network access denied: the status says what to do, and no hint
        case update    // a Mac refused this version: its words, a Wi‑Fi row, the App Store link (with -SillAppStoreURL)
        case notice    // a goodbye reason this build does not know: the Mac's two-line message, no link
        case remote        // a network row, a Direct row and two Remote rows (a long name, a "(2)")
        case addmac        // Add a Mac unfolded, scanning (a drawn viewfinder: the simulator has no camera)
        case addcode       // the typed path, empty
        case addcodeerror  // the typed path after a wrong code: "That code didn’t work…"
        case pairing       // "Pairing with Mac mini…"
        case remotedial    // "Connecting to Mac mini remotely…"
        case remotefail    // a remote dial's failure, -SillRemoteFailure vpnoff|timeout|timeoutip|nocellular|refused|dns|wrongmac|revoked|notsill|noaddress|gaveup|quit|removed|remoteoff
        case camera        // Add a Mac with the camera refused
        case externalpair  // an outside sill://pair link waiting for its confirmation
        case addaddress    // a saved Mac's Add an Address card, empty, over its Remote rows
        // Pairing at home (docs/home-pairing-plan.md §7.3–7.9). Each row's word is DiscoveryPolicy.rowWord's.
        case homerows        // a saved Wi-Fi row, Not paired, an unpaired Wired (the cable), a Wired row through a USB Ethernet adapter (Not paired), an open door's (Not paired), Update Sill, long names
        case homeasking      // a tap on a Not paired row: "Pairing with Mac mini…", the row lit
        case homecard        // the Mac shows its code: the home card, scanning (a drawn viewfinder)
        case homecode        // the home card's typed path, empty
        case homecodeerror   // the typed path after a wrong code: "That code didn’t work… 4 tries left."
        case homelocked      // the Mac is locked (a Wired row over the cable): "Unlock Mac mini, then tap it again."
        case homeopenonmac   // the Mac showed no code by itself: "…choose Pair iPhone or iPad… in the Sill menu…"
        case homerevoked     // the Mac removed this device: its row reads Not paired
        case homecabledone   // paired over the cable, the session on its way: "Paired with Mac mini over the cable."
        case cableallow      // plugged into a Mac that asks its person: "Click Allow on Mac mini to pair this iPad.", the row lit
        case cableunlock     // the same while that Mac is locked: "Unlock Mac mini to pair this iPad."
        case cabledeclined   // Don't Allow: "Mac mini didn’t allow this iPad. …"
        case cablepaired     // allowed with no tap here: "…Tap it to connect."
        case cablecode       // the typed path of a Mac that asks over the cable: its line for a Mac nobody can see
        case homeolder       // a tap on an Update Sill row: "Mac mini runs an older Sill…"
        case pairingrequired // Require pairing turned on while this device was connected without pairing
        case asleep          // the automatic reconnect's dials of a listed row not answered: "Mac mini isn’t answering. It may be asleep…" (issue #69)
        case tiles           // tiles with stored preview pictures and Home / Work / Other groups
        case versions        // each Mac's version of Sill beside its word (#496): 0.7.1, a nightly's build, an older Mac's none, Not paired's none, a long name, a Remote row
        case names           // this device's names for saved Macs (Rename…): on proven rows only (docs/names-plan.md)
    }

    /// How the connect screen starts in a case: the card unfolded, on the typed path, the
    /// viewfinder's stand-in, and the saved Mac whose Add an Address card is up. The home card
    /// unfolds from the client's `homeAsk` (ConnectScreen).
    static func connectScreenOptions(_ c: ConnectCase) -> (adding: Bool, typed: Bool, scanner: CodeScanner.Mode, addressCard: String?) {
        switch c {
        case .addmac, .pairing: return (true, false, .placeholder, nil)
        case .addcode, .addcodeerror: return (true, true, .placeholder, nil)
        case .camera: return (true, false, .denied, nil)
        case .homecode, .homecodeerror, .cablecode: return (false, true, .placeholder, nil)
        case .addaddress: return (false, false, .placeholder, "A3C5HR4RBV67YR21")
        default: return (false, false, .placeholder, nil)
        }
    }

    /// A stand-in pairing link: a made-up key and secret, so nothing pairs with it.
    static var mockLink: PairLink {
        let addresses = ["192.168.1.20", "mac-mini.tail1234.ts.net"].compactMap { text -> ParsedAddress? in
            if case .success(let a) = AddressParser.parse(text) { return a }
            return nil
        }
        return PairLink(fingerprint: Data((0..<32).map { UInt8($0 &* 7 &+ 3) }), secret: Data(repeating: 0x16, count: 16),
                        name: "Mac mini", port: 7455, addresses: addresses)
    }

    static func connectClient(_ c: ConnectCase) -> StreamClient {
        let client = StreamClient()
        client.mockDiscovery = true
        client.setStatus(StreamClient.lookingOnNetwork, kind: .searchingNetwork)
        /// A row as `recomputeMacs` makes it: Direct only for a Direct row. No wired interface: the
        /// mock never dials.
        func mac(_ name: String, _ method: DiscoveryPolicy.Method?) -> FoundMac {
            FoundMac(name: name, endpoint: .service(name: name, type: "_sill._tcp", domain: "local.", interface: nil),
                     route: method == .direct ? .direct : .network, method: method)
        }
        func remote(_ name: String, _ id: String) -> FoundMac { FoundMac(name: name, endpoint: nil, route: .remote, macID: id) }
        let remoteRows = [mac("Studio", .wifi), mac("Mac mini", .direct),
                          remote("Noah Saffer’s MacBook Pro in the Studio", "A3C5HR4RBV67YR21"), remote("Mac mini (2)", "0123456789ABCDEF")]
        /// A row at home as `recomputeMacs` makes it: its door (`p`), what this device knows of its
        /// Mac, and the word DiscoveryPolicy.rowWord gives them. `cable`: a Wired row whose interface
        /// carries only link-local addresses (the USB cable to the Mac); false for a USB Ethernet
        /// adapter on the LAN.
        func home(_ name: String, _ method: DiscoveryPolicy.Method?, door: DiscoveryPolicy.HomeDoor = .pairingRequired,
                  saved: Bool = false, revoked: Bool = false, homeTLS: Bool = false, cable: Bool = false) -> FoundMac {
            let word = DiscoveryPolicy.rowWord(door: door, saved: saved, revoked: revoked, homeTLS: homeTLS,
                                               debug: StreamClient.debugBuild, method: method, cable: cable)
            return FoundMac(name: name, endpoint: .service(name: name, type: "_sill._tcp", domain: "local.", interface: nil),
                            route: method == .direct ? .direct : .network, macID: saved ? "HOMEPAIRING\(name.count)" : nil,
                            method: method, door: door, homeWord: word)
        }
        /// A tap's ask on `row` (`homeAsk`), waiting for its answer or answered `shown`.
        func ask(_ row: FoundMac, shown: Bool) -> HomeAsk {
            var a = HomeAsk(target: HomeDialer.Target(endpoint: row.endpoint!, peerToPeer: row.direct, row: row.id, label: row.name),
                            name: row.name, cableRow: row.homeWord == .pairsOverCable, savedID: nil, tagNamed: false)
            if shown { a.phase = .shown }
            return a
        }
        let studio = home("Studio", .wifi, saved: true, homeTLS: true)
        /// `row` with its Mac's version from a TXT record's `v` (VersionTXT.shown), as `recomputeMacs` reads it.
        func versioned(_ row: FoundMac, _ v: String) -> FoundMac {
            FoundMac(name: row.name, endpoint: row.endpoint, route: row.route, macID: row.macID, savedByName: row.savedByName,
                     carriesTag: row.carriesTag, method: row.method, door: row.door, homeWord: row.homeWord, version: VersionTXT.shown(v))
        }
        let device = StreamClient.deviceWord
        typealias Copy = DiscoveryPolicy.HomeCopy
        switch c {
        case .looking:
            break
        case .hint:
            client.showsNearbyHint = true
        case .nearby:
            client.searchingNearby = true
            client.setStatus(StreamClient.lookingNearby, kind: .searchingNearby)
            // The long name checks that "Direct" never truncates: the title does.
            client.macs = [mac("Studio", .wifi), mac("Mac mini", .direct),
                           mac("Noah Saffer’s MacBook Pro in the Studio (2)", .direct)]
        case .methods:
            // Network rows first, then the Direct one, as DiscoveryPolicy.rows orders them. "Office
            // iMac" was seen only on interfaces the device cannot name (DiscoveryPolicy.method: no
            // word). The long names check that the word never truncates or wraps, the title does:
            // "Wi-Fi" is spelled with a non-breaking hyphen.
            client.searchingNearby = true
            client.setStatus(StreamClient.lookingNearby, kind: .searchingNearby)
            client.macs = [mac("Mac Studio", .wired), mac("Mac mini", .wifi), mac("Office iMac", nil),
                           mac("Noah Saffer’s MacBook Pro in the Studio (2)", .wired),
                           mac("Noah Saffer’s iMac on the Desk by the Window", .wifi),
                           mac("MacBook Air", .direct)]
        case .denied:
            client.setStatus(StreamClient.allowLocalNetwork, kind: .localNetworkPermission)
        case .update, .notice:
            // As a session ends with it (StreamClient.endWithNotice): the words as the status line,
            // the notice beside them. The message is the host's (DeviceGate's), for this device.
            client.macs = [mac("Mac mini", .wifi)]
            let goodbye = c == .update
                ? Goodbye(reason: Goodbye.update, message: "Update Sill on your \(StreamClient.deviceWord) to keep using Mac mini. It needs version 1.2 or later.",
                          minimumVersion: "1.2", reconnect: false)
                // A reason this build does not know ("pairingRequired" is pairing at home's own now).
                : Goodbye(reason: "pairAgain",
                          message: "Mac mini now lets in only the devices it has paired with. On the Mac, choose Pair iPhone or iPad…, then scan its code with this \(StreamClient.deviceWord).",
                          reconnect: false)
            let outcome = GoodbyePolicy.outcome(goodbye, mac: "Mac mini", device: StreamClient.deviceWord, saved: false)
            client.status = outcome.text
            client.notice = StreamClient.Notice(storeLink: outcome.storeLink)
        case .remote:
            // The long name checks that "Remote" never truncates: the title does.
            client.macs = remoteRows
        case .addmac, .addcode, .camera:
            break
        case .addcodeerror:
            client.pairing = .failed(.wrongCode(triesLeft: 4))
        case .pairing:
            client.pairing = .working("Pairing with Mac mini…")
        case .remotedial:
            client.macs = remoteRows
            client.status = "Connecting to Mac mini remotely…"
        case .remotefail:
            client.macs = remoteRows
            let kind = UserDefaults.standard.string(forKey: "SillRemoteFailure") ?? "timeout"
            client.status = failureCopy(kind)
            client.dialNote = dialNote(kind, status: client.status)
        case .externalpair:
            client.pendingLink = mockLink
        case .addaddress:
            // The Remote rows of `.remote`, and the saved record the card is for (its menu offers
            // Add an Address… only for one). It has two typed addresses, so the card's list of
            // them shows; the card's Add and Remove change only the mock's memory (it never dials).
            client.macs = remoteRows
            client.savedMacs = [SavedMac(macID: "A3C5HR4RBV67YR21",
                                          fingerprint: Base64URL.encode(Data((0..<32).map { UInt8($0 &+ 41) })),
                                          name: "Noah Saffer’s MacBook Pro in the Studio",
                                          recognitionKey: Base64URL.encode(Data(repeating: 9, count: 32)),
                                          remotePort: 7455,
                                          addresses: [MacAddress(host: "mac-studio.tail1234.ts.net", kind: MacAddress.vpn, via: "Tailscale")],
                                          typedAddresses: [MacAddress(host: "203.0.113.9", port: 7456, kind: MacAddress.internet, via: ""),
                                                           MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale")],
                                          infoIssuedAt: 0, bonjourName: nil, lastWorked: nil,
                                          pairedAt: Date(timeIntervalSince1970: 1_794_000_000), method: "qr",
                                          lastConnectedAt: nil, lastRoute: "Tailscale", kind: MacKind.macBookPro)]
        case .homerows:
            // The long names check that "Not paired" and "Update Sill" never truncate or wrap: the
            // title does.
            client.macs = [home("Mac mini", .wifi, saved: true, homeTLS: true),
                           home("Studio", .wifi),
                           home("MacBook Pro", .wired, cable: true),
                           home("Office iMac", .wired, cable: false),
                           home("Living Room iMac", .wifi, door: .open),
                           home("Mac Studio", .wifi, door: .plain, saved: true, homeTLS: true),
                           home("Noah Saffer’s MacBook Pro in the Studio (2)", .wifi),
                           home("Noah Saffer’s iMac on the Desk by the Window", .wired, door: .plain, saved: true, homeTLS: true)]
        case .homeasking:
            let mini = home("Mac mini", .wifi)
            client.macs = [mini, studio]
            client.homeAsk = ask(mini, shown: false)
            client.setStatus(Copy.pairing(mac: mini.name, cable: false), kind: .homeAsk)
        case .homecard, .homecode, .homecodeerror:
            let mini = home("Mac mini", .wifi)
            client.macs = [mini, studio]
            client.homeAsk = ask(mini, shown: true)
            client.setStatus(Copy.showing(mac: mini.name, device: device), kind: .homeAsk)
            if c == .homecodeerror { client.pairing = .failed(.wrongCode(triesLeft: 4)) }
        case .homelocked:
            client.macs = [home("Mac mini", .wired, cable: true), studio]
            client.status = Copy.locked(mac: "Mac mini")
        case .homeopenonmac:
            client.macs = [home("Mac mini", .wifi), studio]
            client.status = Copy.openOnMac(mac: "Mac mini")
        case .homerevoked:
            client.macs = [home("Mac mini", .wifi, saved: true, revoked: true, homeTLS: true), studio]
            client.status = Copy.removed(mac: "Mac mini", device: device)
        case .homecabledone:
            client.macs = [home("Mac mini", .wired, saved: true, homeTLS: true), studio]
            client.status = Copy.pairedOverCable(mac: "Mac mini")
        case .cableallow, .cableunlock:
            let mini = home("Mac mini", .wired, cable: true), locked = c == .cableunlock
            client.macs = [mini, studio]
            var a = ask(mini, shown: false)
            a.phase = .waiting(locked: locked)
            client.homeAsk = a
            client.setStatus(CableAskPolicy.Copy.waiting(mac: mini.name, device: device, locked: locked), kind: .homeAsk)
        case .cabledeclined:
            client.macs = [home("Mac mini", .wired, cable: true), studio]
            client.status = CableAskPolicy.Copy.declined(mac: "Mac mini", device: device, later: false)
        case .cablepaired:
            client.macs = [home("Mac mini", .wired, saved: true, homeTLS: true), studio]
            client.status = CableAskPolicy.Copy.paired(mac: "Mac mini")
        case .cablecode:
            let mini = home("Mac mini", .wifi)
            client.macs = [FoundMac(name: mini.name, endpoint: mini.endpoint, route: .network, method: .wifi, door: mini.door,
                                    homeWord: mini.homeWord, cableAsks: true), studio]
            client.homeAsk = ask(mini, shown: true)
            client.setStatus(Copy.showing(mac: mini.name, device: device), kind: .homeAsk)
        case .homeolder:
            client.macs = [home("Mac mini", .wifi, door: .plain, saved: true, homeTLS: true), studio]
            client.status = DiscoveryPolicy.updateSillStatus(mac: "Mac mini")
        case .pairingrequired:
            client.macs = [home("Mac mini", .wifi), studio]
            client.status = Copy.pairingRequired(mac: "Mac mini", device: device)
        case .asleep:
            // A saved Mac whose row stays listed (a Bonjour Sleep Proxy answers for it) and whose
            // dials have not connected: the line after DiscoveryPolicy.reconnectQuietAfter of them.
            client.macs = [home("Mac mini", .wifi, saved: true, homeTLS: true), studio]
            client.status = DiscoveryPolicy.reconnectLine(mac: "Mac mini", failed: DiscoveryPolicy.reconnectQuietAfter, direct: false)
        case .versions:
            // A 0.7.1 Mac on Wi-Fi, a nightly over the cable (its build too), one reached Direct, an older Mac (no `v`:
            // nothing extra), a Mac this device has not paired (no version beside "Not paired"), a long name whose title
            // truncates before the word does, and a Remote row (no Bonjour record: none).
            client.macs = [versioned(studio, "0.7.1"),
                           versioned(home("Mac mini", .wired, saved: true, homeTLS: true, cable: true), "0.7.1 (1712)"),
                           versioned(home("MacBook Air", .direct, saved: true, homeTLS: true), "0.7.1"),
                           home("Office iMac", .wifi, saved: true, homeTLS: true),
                           versioned(home("Living Room iMac", .wifi), "0.7.1"),
                           versioned(home("Noah Saffer’s MacBook Pro in the Studio", .wifi, saved: true, homeTLS: true), "0.7.1 (1712)"),
                           remote("Mac mini (2)", "0123456789ABCDEF")]
        case .names:
            break   // after the switch: its rows, saved Macs and nicknames
        case .tiles:
            // The Mac mini twice, as on Noah's iPad (2026-10-27): its Wired row, taken for it by its Bonjour
            // name (no tag of a saved Mac's, so its Remote row stays listed), and that Remote row. Both show
            // its one picture (ConnectionList.tileMac); the Office iMac (not saved) and the Mac mini (2) (no
            // picture kept) show the placeholder.
            let wiredWord = DiscoveryPolicy.rowWord(door: .pairingRequired, saved: true, revoked: false, homeTLS: true,
                                                    debug: StreamClient.debugBuild, method: .wired, cable: true)
            let mini = FoundMac(name: "Mac mini", endpoint: .service(name: "Mac mini", type: "_sill._tcp", domain: "local.", interface: nil),
                                route: .network, savedByName: "HOMEPAIRING8", method: .wired, door: .pairingRequired, homeWord: wiredWord)
            let miniRemote = remote("Mac mini", "HOMEPAIRING8")
            let pro = remote("Noah Saffer’s MacBook Pro in the Studio", "A3C5HR4RBV67YR21")
            let second = remote("Mac mini (2)", "0123456789ABCDEF")
            client.macs = [mini, studio, home("Office iMac", .wired, saved: false), miniRemote, pro, second]
            if client.macGroups.isEmpty {
                client.macGroups = ["HOMEPAIRING8": "Home", "HOMEPAIRING6": "Home", "A3C5HR4RBV67YR21": "Work"]
            }
            // `-SillVideoSize WxH`: the pictures at that shape (a 16:9 Desktop, a 2.39:1 ultrawide one), each
            // 320 pt wide as a session's end keeps it, so a photo shows a tile keeping to its cell.
            var size = CGSize(width: 208, height: 132)
            if let raw = UserDefaults.standard.string(forKey: "SillVideoSize") {
                let parts = raw.lowercased().split(separator: "x").compactMap { Double($0) }
                if parts.count == 2, parts[0] > 0, parts[1] > 0 {
                    size = CGSize(width: 320, height: (320 * parts[1] / parts[0]).rounded())
                } else {
                    print("-SillVideoSize \(raw): not WxH")
                }
            }
            client.macPreviews = ["HOMEPAIRING8": thumbnail(seed: 0, size: size), "HOMEPAIRING6": thumbnail(seed: 1, size: size),
                                  "A3C5HR4RBV67YR21": thumbnail(seed: 2, size: size)]
        }
        if c == .names {
            // Names (docs/names-plan.md): the Mac mini's row (its tag resolved) and two Remote rows carry this device's
            // names for them; the row taken for Studio by its Bonjour name alone, and the Office iMac (not saved),
            // keep the names the network lists. Two accounts of one Mac ("Mac mini", "Mac mini") told apart by their
            // nicknames (the mail's case). `-Sill.macNicknames '<JSON>'` gives others; '{}' shows none.
            let byName = FoundMac(name: "Studio", endpoint: .service(name: "Studio", type: "_sill._tcp", domain: "local.", interface: nil),
                                  route: .network, savedByName: "HOMEPAIRING6", method: .wifi, door: .pairingRequired,
                                  homeWord: DiscoveryPolicy.rowWord(door: .pairingRequired, saved: true, revoked: false, homeTLS: true,
                                                                    debug: StreamClient.debugBuild, method: .wifi, cable: false))
            client.macs = [home("Mac mini", .wifi, saved: true, homeTLS: true), byName, home("Office iMac", .wired, saved: false),
                           remote("Noah Saffer’s MacBook Pro in the Studio", "A3C5HR4RBV67YR21"), remote("Mac mini", "0123456789ABCDEF")]
            func saved(_ id: String, _ name: String, _ at: Double, _ kind: String?) -> SavedMac {
                SavedMac(macID: id, fingerprint: "", name: name, recognitionKey: "", remotePort: 7455, addresses: [], infoIssuedAt: 0,
                         pairedAt: Date(timeIntervalSince1970: at), method: "qr", kind: kind)
            }
            // Each its own shape (MacIcon): a Mac mini, a Mac Studio, a MacBook Pro, and one with an older Sill, which has not said.
            client.savedMacs = [saved("HOMEPAIRING8", "Mac mini", 1, MacKind.macMini), saved("HOMEPAIRING6", "Studio", 2, MacKind.macStudio),
                                saved("A3C5HR4RBV67YR21", "Noah Saffer’s MacBook Pro in the Studio", 3, MacKind.macBookPro),
                                saved("0123456789ABCDEF", "Mac mini", 4, nil)]
            if UserDefaults.standard.object(forKey: MacTitles.nicknamesKey) == nil {
                client.macNicknames = ["HOMEPAIRING8": "Living Room", "HOMEPAIRING6": "Den", "A3C5HR4RBV67YR21": "Studio Pro",
                                       "0123456789ABCDEF": "Guest\u{2019}s Account"]
            }
        }
        // `-SillRecordingNote ended|left|…`: the note after a session ended while it recorded (#284), kept.
        client.mockRecording(nil, note: UserDefaults.standard.string(forKey: "SillRecordingNote"))
        return client
    }

    /// The status line of each remote failure, in the words the device uses (RemoteCopy).
    static func failureCopy(_ kind: String) -> String {
        let device = StreamClient.deviceWord
        let vpn = RemoteDialPolicy.Candidate(host: "100.101.102.103", port: 7455, kind: MacAddress.vpn, via: "Tailscale")
        let name = RemoteDialPolicy.Candidate(host: "mac-mini.tail1234.ts.net", port: 7455, kind: MacAddress.vpn, via: "Tailscale")
        let router = RemoteDialPolicy.Candidate(host: "203.0.113.9", port: 7455, kind: MacAddress.internet, via: "Router")
        func copy(_ f: RemoteDialPolicy.Failure, _ c: RemoteDialPolicy.Candidate?) -> String {
            RemoteCopy.dialFailure(f, mac: "Mac mini", candidate: c, vpnName: "Tailscale", device: device)
        }
        switch kind {
        case "vpnoff": return copy(.vpnOff, vpn)
        case "refused": return copy(.refused, vpn)
        case "dns": return copy(.nameNotFound, name)
        case "wrongmac": return copy(.wrongMac, vpn)
        case "revoked": return copy(.revoked, vpn)
        case "notsill": return copy(.notSill, router)
        case "gaveup": return "Stopped trying to reach Mac mini. Tap it to try again."
        // A session's goodbyes, in the words GoodbyePolicy gives them.
        case "quit": return GoodbyePolicy.outcome(Goodbye(reason: Goodbye.quit), mac: "Mac mini", device: device, saved: true).text
        case "removed": return GoodbyePolicy.outcome(Goodbye(reason: Goodbye.removed), mac: "Mac mini", device: device, saved: true).text
        case "remoteoff": return GoodbyePolicy.outcome(Goodbye(reason: Goodbye.remoteOff), mac: "Mac mini", device: device, saved: true).text
        case "timeoutip": return copy(.noAnswer, router)
        case "noaddress": return copy(.noAddress, nil)
        default: return copy(.noAnswer, vpn)
        }
    }

    /// The line under a failure's words: which way its dial went (DialReport), in the words the device uses. A Mac whose VPN
    /// address went over cellular and not through the VPN, one that went through it and got no answer, a home's address over
    /// cellular, `nocellular` with cellular data off for Sill; none where the words need none.
    static func dialNote(_ kind: String, status: String) -> DialNote? {
        let vpn = RemoteDialPolicy.Candidate(host: "100.101.102.103", port: 7455, kind: MacAddress.vpn, via: "Tailscale")
        let router = RemoteDialPolicy.Candidate(host: "203.0.113.9", port: 7455, kind: MacAddress.internet, via: "Router")
        let cellular = DialReport.Way(cellular: true, names: ["pdp_ip0"]), tunnel = DialReport.Way(tunnel: true, names: ["utun4"])
        let told: (failure: RemoteDialPolicy.Failure, candidate: RemoteDialPolicy.Candidate, way: DialReport.Way)
        switch kind {
        case "vpnoff": told = (.vpnOff, vpn, cellular)
        case "nocellular": told = (.noAnswer, vpn, DialReport.Way(closed: .cellularOff))
        case "refused": told = (.refused, vpn, tunnel)
        case "notsill": told = (.notSill, router, cellular)
        case "timeoutip": told = (.noAnswer, router, cellular)
        case "timeout": told = (.noAnswer, vpn, tunnel)
        default: return nil
        }
        let report = DialReport(attempts: [DialReport.Attempt(candidate: told.candidate, way: told.way, seconds: 10, end: .timeout)])
        return report.line(failure: told.failure, candidate: told.candidate, device: StreamClient.deviceWord).map {
            DialNote(status: status, line: $0, copied: report.copied(result: DialReport.result(told.failure), about: StreamClient.aboutThisApp, at: Date()))
        }
    }

    // MARK: - Drawn images

    private static func colour(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: alpha)
    }

    /// 64×64 rounded square in the board colour with the app's two-letter initials.
    private static func icon(colour hex: UInt32, initials: String) -> UIImage {
        let side: CGFloat = 64
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size).image { _ in
            colour(hex).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 15).fill()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 26, weight: .semibold),
                .foregroundColor: UIColor.white,
            ]
            let text = initials as NSString
            let bounds = text.size(withAttributes: attributes)
            text.draw(at: CGPoint(x: (side - bounds.width) / 2, y: (side - bounds.height) / 2),
                      withAttributes: attributes)
        }
    }

    /// 208×132 window portrait (or `size`): a dark body under a 9 pt title strip, with a few grey bars
    /// so it reads as a tiny window rather than a blank rectangle.
    private static func thumbnail(seed: Int, size: CGSize = CGSize(width: 208, height: 132)) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { _ in
            colour(0x26282D).setFill()
            UIBezierPath(rect: CGRect(origin: .zero, size: size)).fill()

            colour(0x34373D).setFill()
            UIBezierPath(rect: CGRect(x: 0, y: 0, width: size.width, height: 9)).fill()
            colour(0x4A4E56).setFill()
            for dot in 0..<3 {
                UIBezierPath(ovalIn: CGRect(x: 6 + CGFloat(dot) * 8, y: 3, width: 3, height: 3)).fill()
            }

            // Widths shuffle with the seed so six thumbnails are not one image repeated.
            let widths: [CGFloat] = [150, 96, 128, 72, 164, 110]
            colour(0xFFFFFF, alpha: 0.16).setFill()
            for row in 0..<5 {
                let width = widths[(seed + row) % widths.count]
                let bar = CGRect(x: 14, y: 26 + CGFloat(row) * 18, width: width, height: 7)
                UIBezierPath(roundedRect: bar, cornerRadius: 3.5).fill()
            }
        }
    }
}
#endif
