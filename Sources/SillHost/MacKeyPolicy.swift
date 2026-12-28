import CoreGraphics
import Foundation
import StreamProtocol

/// The keys of a device's key row that this Mac does itself (kind 67, StreamProtocol's MacKeys.swift; Noah, 2026-12-27):
/// everything about them that is decided and not done. MacKeyHub takes the asks, MacKeyDoer does what this says.
///
/// - **Whose press counts** (`refusal`): a paired device's alone, on an unlocked Mac, at most `perSecond` a second. At a
///   locked screen a paired device types; it presses none of these, for each acts on what the lock hides.
/// - **What the window list names** (`offered`): the keys this host can do now, none on a host no device can pair with.
/// - **Where a window goes** (`Windows`), **which speaker is next** (`Sound`), **what mutes a microphone** (`Mics`), **which
///   disks go** (`Disks`), **which app was used last** (`RecentApps`), **what `shortcuts list` said** (`Shortcuts`).
/// - **What a person reads** (`words`): on the device, from the Mac, so every device says what this Mac knows. And the log's
///   line for each press (`line`), which names no shortcut, folder or address: those are the person's own.
///
/// Pure (Foundation, CoreGraphics). Tests/checks/mac-keys.
enum MacKeyPolicy {
    typealias Why = MacKeyAnswer.Why

    // MARK: Whose press counts

    /// At most so many asks a second from one device; more is a runaway or hostile client.
    static let perSecond = 10

    /// The keys this host does now, by name, for its window list. Nil where no device can pair (`identity`), as from a host
    /// before the keys. The color picker and the keys that are
    /// macOS's own need the AppKit loop (`appKit`: Sill.app); Shortcut its switch; Game Overlay and Ask Siri a `macOS`
    /// that has them (26 and 27: before it ⇧⌘6 was a picture of the Touch Bar); Dark Mode one with the call for it (MacAppearance).
    static func offered(identity: Bool, appKit: Bool, shortcuts: Bool, macOS: Int, darkMode: Bool) -> [String]? {
        guard identity else { return nil }
        return MacKey.allCases.filter { key in
            switch key {
            case .shortcut: return shortcuts
            case .pickColor, .stageManager, .quickNote, .notificationCenter, .controlCenter, .forceQuit: return appKit
            case .gameOverlay: return appKit && macOS >= 26
            case .askSiri: return appKit && macOS >= 27
            case .darkMode: return appKit && darkMode
            default: return true
            }
        }.map(\.rawValue)
    }

    /// Why an ask is not taken at all, or nil. `recent`: this device's asks in the last second, this one left out. `dark`:
    /// this Mac's screen is dark for its person's privacy; `silenced`: its speakers with it.
    static func refusal(_ ask: MacKeyAsk, offered: [String]?, paired: Bool, locked: Bool, shortcuts: Bool, recent: Int,
                        dark: Bool = false, silenced: Bool = false) -> Why? {
        guard paired else { return .notPaired }
        guard !locked else { return .locked }
        guard recent < perSecond else { return .busy }
        guard let key = MacKey(rawValue: ask.key) else { return .unknown }
        if key == .shortcut, !shortcuts { return .off }
        guard key.offered(by: offered) else { return .unknown }
        if ask.look != true {
            // The black over the screen is what the picker would read, and a speaker that is not silenced would play aloud.
            if key == .pickColor, dark { return .dark }
            if key == .soundOutput, dark, silenced { return .dark }
        }
        return nil
    }

    /// A toggle after a press: what the ask says, else the other way.
    static func turned(_ ask: MacKeyAsk, from now: Bool) -> Bool { ask.on ?? !now }

    // MARK: How long a press may take

    /// The seconds after which a device hears that the Mac has not done its press yet, whatever becomes of it. Each is before
    /// the device itself stops waiting (MacKeyLink.patience: 12 s, 180 s for the disks), so the Mac's words come first.
    ///
    /// Five for what the Mac does at once when nothing is in the way: Finder and a browser that runs take well under one, a
    /// browser that has to start two to four on a busy Mac, and a person who sees nothing happen presses again at about five.
    /// The keys that move a window or an app first wait up to two for a switch of the picture and then ask the app, a second a
    /// question at most. A disk takes as long as it still writes.
    static func within(_ key: MacKey) -> Double {
        switch key {
        case .leftHalf, .rightHalf, .fill, .nextDisplay: return 8
        case .switchApp: return 10
        case .ejectDisks: return 150
        // A switch of the picture waited for, two seconds in the app's menu, two and a half of looking (MacPanelWatch), and the
        // picture following it to another display.
        case .forceQuit, .notificationCenter, .controlCenter, .gameOverlay, .askSiri: return 9
        default: return 5
        }
    }

    // MARK: Windows

    enum Windows {
        /// How far, in points, a window may be from a half or the whole and still be on it.
        static let tolerance: CGFloat = 4

        /// The usable part of a display that `key` puts a window on; nil for a key that is none of the three.
        static func part(_ key: MacKey, of area: CGRect) -> CGRect? {
            let half = (area.width / 2).rounded(.down)
            switch key {
            case .leftHalf: return CGRect(x: area.minX, y: area.minY, width: half, height: area.height)
            case .rightHalf: return CGRect(x: area.minX + half, y: area.minY, width: area.width - half, height: area.height)
            case .fill: return area
            default: return nil
            }
        }

        /// Which of `areas` (each display's usable part, in the order the Desktop steps through them) holds most of
        /// `window`; nil when none holds any of it.
        static func home(of window: CGRect, in areas: [CGRect]) -> Int? {
            let shares = areas.map { area -> CGFloat in
                let i = area.intersection(window)
                return i.isNull ? 0 : i.width * i.height
            }
            guard let most = shares.max(), most > 0 else { return nil }
            return shares.firstIndex(of: most)
        }

        /// Where the window goes, or why it goes nowhere. On the next display a window on a half or over all of it is so
        /// there too; any other keeps its size, no larger than the display, and its share of the room beside it.
        static func target(_ key: MacKey, window: CGRect, areas: [CGRect]) -> Result<CGRect, No> {
            guard !areas.isEmpty else { return .failure(No(.nothing)) }
            let at = home(of: window, in: areas) ?? 0
            guard key == .nextDisplay else { return part(key, of: areas[at]).map { .success($0) } ?? .failure(No(.unknown)) }
            guard areas.count > 1 else { return .failure(No(.nothing)) }
            let from = areas[at], to = areas[(at + 1) % areas.count]
            for shape in [MacKey.fill, .leftHalf, .rightHalf] {
                if let now = part(shape, of: from), near(window, now), let there = part(shape, of: to) { return .success(there) }
            }
            let size = CGSize(width: min(window.width, to.width), height: min(window.height, to.height))
            func place(_ near: CGFloat, _ room: CGFloat, _ start: CGFloat, _ left: CGFloat) -> CGFloat {
                start + (room > 0 ? min(max(near / room, 0), 1) * left : 0)
            }
            return .success(CGRect(x: place(window.minX - from.minX, from.width - window.width, to.minX, to.width - size.width).rounded(),
                                   y: place(window.minY - from.minY, from.height - window.height, to.minY, to.height - size.height).rounded(),
                                   width: size.width, height: size.height))
        }

        /// The app took another size than asked (its own least size, a grid): where its corner goes so that the window is
        /// all on the display it was sent to; a right half that came out wider so stands against the right edge. Nil when it
        /// is well as it is.
        static func corner(after got: CGRect, area: CGRect) -> CGPoint? {
            let x = max(area.minX, min(got.minX, area.maxX - got.width))
            let y = max(area.minY, min(got.minY, area.maxY - got.height))
            return abs(x - got.minX) > 1 || abs(y - got.minY) > 1 ? CGPoint(x: x, y: y) : nil
        }

        /// Whether the window is where it was asked to go, as far as the app lets it: on that display now, and not left
        /// standing where it was although it was to move.
        static func went(from before: CGRect, to got: CGRect, asked: CGRect) -> Bool {
            near(got, asked) || !near(got, before) || near(before, asked)
        }

        static func near(_ a: CGRect, _ b: CGRect) -> Bool {
            abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
                && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
        }
    }

    // MARK: Sound Output

    enum Sound {
        /// One of the Mac's devices, as Core Audio tells it.
        struct Port: Equatable, Sendable {
            var uid: String
            var name: String
            /// It has somewhere to play, and macOS lets it be the Mac's output.
            var plays = true
            var hidden = false
        }

        /// What Sill makes itself (its microphone, the speakers' silencer) is never chosen, whatever it says of itself.
        static let ours = "me.saffer.sill"

        /// The outputs a press steps through, in the order they are listed; two of one name stay two.
        static func choices(_ ports: [Port]) -> [Port] {
            ports.filter { $0.plays && !$0.hidden && !$0.uid.hasPrefix(ours) && !$0.uid.isEmpty }
        }

        /// The output after the one that plays now; nil when there is no other.
        static func next(_ ports: [Port], now: String?) -> Port? {
            let all = choices(ports)
            guard let at = all.firstIndex(where: { $0.uid == now }) else { return all.first }
            return all.count > 1 ? all[(at + 1) % all.count] : nil
        }
    }

    // MARK: Mute Mac Mic

    /// Every microphone at once, not only the Mac's chosen one, because an app may record from another. One with a mute is
    /// muted; one without has its level put to 0, and the level it had is kept (`levels`, also across a restart of Sill), so
    /// that turning it back on gives it back. What was silent already stays silent when the rest is turned on again.
    enum Mics {
        struct Mic: Equatable, Sendable {
            var uid: String
            var name: String
            /// Nil for one with no mute that can be set.
            var muted: Bool?
            /// Its level, 0 to 1; nil for one with no level that can be set.
            var level: Double?

            var silent: Bool { muted == true || (level ?? 1) <= 0 }
            var canBeSilenced: Bool { muted != nil || level != nil }
        }

        enum Step: Equatable, Sendable {
            case mute(String, Bool)
            case level(String, Double)
        }

        /// What Sill silenced, by the device's UID: the level it had, or -1 for one it muted.
        typealias Kept = [String: Double]
        static let byMute = -1.0
        /// A level given back that Sill has no memory of.
        static let someLevel = 0.5

        /// Sill Microphone is a device's own voice, muted on that device.
        static func real(_ mics: [Mic]) -> [Mic] { mics.filter { !$0.uid.hasPrefix(Sound.ours) && !$0.uid.isEmpty } }

        /// How the key stands: every microphone that can be silenced is. Nil with none.
        static func muted(_ mics: [Mic]) -> Bool? {
            let all = real(mics).filter(\.canBeSilenced)
            return all.isEmpty ? nil : all.allSatisfy(\.silent)
        }

        static func plan(_ mics: [Mic], mute: Bool, kept: Kept) -> (steps: [Step], kept: Kept) {
            var steps: [Step] = [], kept = kept
            for mic in real(mics) where mic.canBeSilenced {
                if mute {
                    guard !mic.silent else { continue }
                    if mic.muted != nil { steps.append(.mute(mic.uid, true)); kept[mic.uid] = byMute }
                    else if let level = mic.level { steps.append(.level(mic.uid, 0)); kept[mic.uid] = level }
                } else if let was = kept.removeValue(forKey: mic.uid) {
                    guard mic.silent else { continue }      // turned up at the Mac meanwhile
                    if mic.muted == true { steps.append(.mute(mic.uid, false)) }
                    if was != byMute, mic.level != nil { steps.append(.level(mic.uid, min(max(was, 0.01), 1))) }
                }
            }
            // Turned on with nothing of Sill's to undo: everything was silenced at the Mac, and the person asks for it back.
            if !mute, steps.isEmpty, muted(mics) == true {
                for mic in real(mics) where mic.canBeSilenced {
                    if mic.muted == true { steps.append(.mute(mic.uid, false)) }
                    if let level = mic.level, level <= 0 { steps.append(.level(mic.uid, someLevel)) }
                }
            }
            return (steps, kept)
        }

        /// The microphones that no app is kept from hearing: neither a mute nor a level.
        static func unmutable(_ mics: [Mic]) -> [String] { real(mics).filter { !$0.canBeSilenced }.map(\.name) }
    }

    // MARK: Eject Disks

    enum Disks {
        struct Disk: Equatable, Sendable {
            var path: String
            var name: String
            var local = true
            var `internal`: Bool?
            var ejectable = false
            var removable = false
        }

        /// The disks a person could unplug, and disk images: never the Mac's own, never a server.
        static func toEject(_ disks: [Disk]) -> [Disk] {
            disks.filter { $0.path != "/" && $0.path.hasPrefix("/Volumes/") && $0.local && ($0.ejectable || $0.removable || $0.internal == false) }
        }
    }

    // MARK: Switch App

    /// The apps in the order they were last used, as ⌘Tab has them, by process.
    struct RecentApps: Equatable {
        private(set) var order: [Int32] = []
        static let limit = 50

        mutating func used(_ pid: Int32) {
            order.removeAll { $0 == pid }
            order.insert(pid, at: 0)
            if order.count > Self.limit { order.removeLast() }
        }

        mutating func quit(_ pid: Int32) { order.removeAll { $0 == pid } }

        /// The app before `now`: the latest used of those that run, else the first behind it on the screen (`front`: the
        /// owners of the windows on screen, front to back, for a Sill that just started and saw nobody yet).
        func before(_ now: Int32?, running: Set<Int32>, front: [Int32]) -> Int32? {
            (order + front).first { $0 != now && running.contains($0) }
        }
    }

    // MARK: Shortcuts

    /// The Shortcuts app's own command, `/usr/bin/shortcuts` (its man page; Apple's Shortcuts User Guide, "Run shortcuts from
    /// the command line"): `shortcuts list --show-identifiers` and `shortcuts run <identifier>`.
    enum Shortcuts {
        static let command = "/usr/bin/shortcuts"
        static let list = ["list", "--show-identifiers"]
        static func run(_ id: String) -> [String] { ["run", id] }

        /// How long the list may take, how long a shortcut may run until its command is ended, how many run at once, and
        /// after how long a device hears that its shortcut runs, whatever becomes of it.
        static let listWithin = 15.0
        static let runWithin = 600.0
        static let atOnce = 4
        static let answersAfter = 3.0

        /// An identifier and nothing else, so that nothing a device sends is read as an option of the command or as a name.
        static func identifier(_ text: String?) -> String? {
            guard let text, text.utf8.count == 36, let id = UUID(uuidString: text) else { return nil }
            return id.uuidString
        }

        /// The list as it is printed, a shortcut a line: its name, then its identifier in brackets. A line without one is
        /// left out: it could not be run by it.
        static func read(_ text: String) -> [MacKeyAnswer.Item] {
            text.split(whereSeparator: \.isNewline).compactMap { line in
                let line = line.trimmingCharacters(in: .whitespaces)
                guard line.hasSuffix(")"), let open = line.lastIndex(of: "("),
                      let id = identifier(String(line[line.index(after: open)...].dropLast())) else { return nil }
                let name = line[..<open].trimmingCharacters(in: .whitespaces)
                return name.isEmpty ? nil : MacKeyAnswer.Item(id: id, name: name)
            }
        }
    }

    // MARK: Pick Color

    /// The color as a web page writes it; parts out of range held to it.
    static func code(red: Double, green: Double, blue: Double) -> String {
        "#" + [red, green, blue].map { part in
            String(format: "%02X", Int((min(max(part.isFinite ? part : 0, 0), 1) * 255).rounded()))
        }.joined()
    }

    // MARK: The keys that are a shortcut of macOS's own

    /// Each by its numbers in macOS's table of keyboard shortcuts (KeyboardSettings.appex's DefaultShortcutsTable and the window
    /// server's own values, read on 27.3), the first that is on. Stage Manager has a place with no key until the person sets one,
    /// and so does Notification Center beside its own fn N; Quick Note is fn Q and Control Center fn C, unless changed. Game Overlay
    /// is ⌘esc and Ask Siri ⇧⌘6. Force Quit is not here: macOS drops ⌥⌘esc when an app posts it (MacPanelCalls.forceQuit).
    enum HotKeys {
        static func ids(_ key: MacKey) -> [Int] {
            switch key {
            case .stageManager: return [222]
            case .quickNote: return [190]
            case .notificationCenter: return [163, 212]
            case .controlCenter: return [211]
            case .gameOverlay: return [260]
            case .askSiri: return [261]
            default: return []
            }
        }

        /// What macOS comes with, for a Mac that does not let its table be read (SymbolicHotKeys).
        static let defaults: [Int: HotKey] = [
            190: HotKey(enabled: true, keyCode: 12, modifiers: 0x80_0000),
            211: HotKey(enabled: true, keyCode: 8, modifiers: 0x80_0000),
            212: HotKey(enabled: true, keyCode: 45, modifiers: 0x80_0000),
            260: HotKey(enabled: true, keyCode: 53, modifiers: 0x10_0000),
            261: HotKey(enabled: true, keyCode: 22, modifiers: 0x12_0000),
        ]

        /// The shortcut to press; nil when none is on.
        static func pick(_ key: MacKey, from table: [Int: HotKey]?) -> HotKey? {
            ids(key).compactMap { (table ?? defaults)[$0] }.first { $0.enabled && $0.keyCode != HotKey.unbound }
        }

        static let noAccess = "Sill needs Accessibility on your Mac to press keys. It’s in Sill’s settings, under Permissions."
        static let noAccessForMenus = "Sill needs Accessibility on your Mac to open that. It’s in Sill’s settings, under Permissions."
    }

    // MARK: Words

    /// Not done, and why; `say` where the plain words for it are not enough.
    struct No: Error, Equatable {
        var why: Why
        var say: String?
        init(_ why: Why, _ say: String? = nil) { self.why = why; self.say = say }
    }

    /// What the device shows for a press that was not done. Nil where there is nothing to say (the person said no).
    static func words(_ why: Why, _ key: MacKey?) -> String? {
        switch (why, key) {
        case (.cancelled, _): return nil
        case (.notPaired, _): return "Pair this device with your Mac first."
        case (.locked, _): return "Your Mac is locked."
        case (.off, _): return "Your shortcuts are off for devices. You can turn them on in Sill’s settings on your Mac, under Devices."
        case (.busy, .shortcut): return "That shortcut is still running."
        case (.busy, .pickColor): return "You’re already picking a color."
        case (.busy, .open): return "Your Mac still hasn’t opened the last one. It might be asking you something, so take a look at its screen."
        case (.busy, .ejectDisks): return "Your Mac is still ejecting your disks. Don’t unplug them yet."
        case (.waiting, .open): return "Your Mac hasn’t opened that yet. It might be asking you something, so take a look at its screen."
        case (.waiting, .ejectDisks): return "Your Mac is still ejecting your disks. Don’t unplug them yet."
        case (.waiting, .leftHalf), (.waiting, .rightHalf), (.waiting, .fill), (.waiting, .nextDisplay), (.waiting, .switchApp):
            return "That app isn’t answering your Mac right now. Try again in a moment."
        case (.waiting, _): return "Your Mac hasn’t done that yet. Try again in a moment."
        case (.busy, _): return "One moment, your Mac is still busy with the last one."
        case (.noAccess, _): return "Sill needs Accessibility on your Mac to move windows. It’s in Sill’s settings, under Permissions."
        case (.notThat, .open): return "That’s not a folder or a web address."
        case (.notThat, _): return "Pick a shortcut for this key first."
        case (.gone, .open): return "That folder isn’t on your Mac anymore."
        case (.gone, _): return "That shortcut isn’t on your Mac anymore."
        case (.nothing, .soundOutput): return "There’s nothing else to play the sound on."
        case (.nothing, .muteMic): return "Your Mac doesn’t have a microphone that Sill can mute."
        case (.nothing, .switchApp): return "There’s no other app open."
        case (.nothing, .nextDisplay): return "Your Mac only has one display right now."
        case (.nothing, .ejectDisks): return "There’s nothing to eject."
        case (.nothing, .gameOverlay): return "Game Overlay only opens while you’re playing a game on your Mac."
        case (.nothing, _): return "There’s no window to move."
        case (.stays, _): return "That window already fills the whole screen, so it stays where it is."
        case (.dark, .soundOutput): return "Your Mac’s speakers stay quiet while its screen is dark."
        case (.dark, _): return "You can’t pick a color while your Mac’s screen is dark."
        case (.noKeys, .quickNote): return "The shortcut for Quick Note is off. You can turn it on, on your Mac, in System Settings › Keyboard › Keyboard Shortcuts › Mission Control."
        case (.noKeys, .notificationCenter): return "Notification Center needs a keyboard shortcut first. You can set one on your Mac in System Settings › Keyboard › Keyboard Shortcuts › Mission Control."
        case (.noKeys, .controlCenter): return "Sill can’t open Control Center on this Mac."
        case (.noKeys, .gameOverlay): return "The shortcut for Game Overlay is off. You can turn it on, on your Mac, in System Settings › Keyboard › Keyboard Shortcuts."
        case (.noKeys, .askSiri): return "Siri’s shortcut for your screen is off. You can turn it on, on your Mac, in System Settings › Keyboard › Keyboard Shortcuts."
        case (.noKeys, _): return "Stage Manager needs a keyboard shortcut first. You can set one on your Mac in System Settings › Keyboard › Keyboard Shortcuts › Mission Control."
        case (.failed, .shortcut): return "Your shortcut stopped before it was done."
        case (.failed, .soundOutput), (.failed, .muteMic): return "Your Mac’s sound isn’t answering. Try again in a moment."
        case (.failed, .leftHalf), (.failed, .rightHalf), (.failed, .fill), (.failed, .nextDisplay): return "That app doesn’t let Sill move its window."
        case (.failed, .forceQuit): return "Your Mac didn’t open the Force Quit window. Try again in a moment."
        case (.failed, .notificationCenter): return "Your Mac didn’t open Notification Center. Try again in a moment."
        case (.failed, .controlCenter): return "Your Mac didn’t open Control Center. Try again in a moment."
        case (.failed, .gameOverlay): return "Your Mac didn’t open Game Overlay. Try again in a moment."
        case (.failed, .askSiri): return "Siri didn’t open on your Mac. Make sure Siri AI is on in your Mac’s System Settings."
        case (.failed, .darkMode): return "This version of macOS doesn’t let Sill switch between light and dark anymore."
        case (.unknown, _), (.failed, _): return "Your Mac couldn’t do that."
        }
    }

    /// Finder was not let have it: most often the person said no when macOS asked about Sill.
    static let folderNotOpened = "Your Mac couldn’t open that folder. If you didn’t allow Sill to use it, you can in System Settings › Privacy & Security › Files & Folders."

    /// The disks that went and the ones in use, in a sentence each.
    static func ejected(_ gone: [String], busy: [String]) -> String {
        func names(_ all: [String]) -> String { all.map { "“\($0)”" }.formatted(.list(type: .and).locale(Locale(identifier: "en_US"))) }
        var parts: [String] = []
        if !gone.isEmpty { parts.append("You can unplug \(names(gone)) now.") }
        if !busy.isEmpty { parts.append("\(names(busy)) \(busy.count == 1 ? "is" : "are") still in use.") }
        return parts.joined(separator: " ")
    }

    /// Mute Mac Mic turned on beside a microphone that has neither a mute nor a level.
    static func stillHears(_ names: [String]) -> String? {
        names.isEmpty ? nil : "“\(names[0])” can’t be muted by Sill, so apps can still hear it."
    }

    // MARK: The log

    /// The key's name in Sill.log.
    static func name(_ key: MacKey) -> String {
        switch key {
        case .shortcut: return "Shortcut"
        case .soundOutput: return "Sound Output"
        case .muteMic: return "Mute Mac Mic"
        case .switchApp: return "Switch App"
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .fill: return "Fill Screen"
        case .nextDisplay: return "Next Display"
        case .open: return "Open"
        case .stayAwake: return "Stay Awake"
        case .ejectDisks: return "Eject Disks"
        case .pickColor: return "Pick Color"
        case .sleep: return "Sleep"
        case .stageManager: return "Stage Manager"
        case .quickNote: return "Quick Note"
        case .notificationCenter: return "Notification Center"
        case .controlCenter: return "Control Center"
        case .forceQuit: return "Force Quit"
        case .gameOverlay: return "Game Overlay"
        case .askSiri: return "Ask Siri"
        case .darkMode: return "Dark Mode"
        }
    }

    /// The line of a press as it begins: with the main thread stuck, this is the last one of a key.
    static func taken(_ key: MacKey, device: String) -> String { "Key from \(device): \(name(key)), taken." }

    /// The line of a press that its device was already told is not done yet.
    static func late(_ key: MacKey, _ why: Why?, after seconds: Double, device: String) -> String {
        "Key from \(device): \(name(key)), \(why.map { "not done (\($0)) in the end" } ?? "done in the end"), \(Int(max(0, seconds).rounded())) s after it was taken."
    }

    /// One line for every ask of a paired device, as it ends. The key is named only where Sill knows it: a device's own word is not
    /// printed. Nothing of a shortcut, a folder, an address, a disk or a color is.
    static func line(_ ask: MacKeyAsk, _ answer: MacKeyAnswer, device: String) -> String {
        let name = MacKey(rawValue: ask.key).map(Self.name) ?? "a key this Sill doesn't know"
        if ask.look == true, answer.why == nil {
            return "Key from \(device): \(name) looked at" + (answer.items.map { ", \($0.count) listed" } ?? "") + "."
        }
        let how: String
        if let why = answer.why { how = "not done (\(why))" }
        else if let on = answer.on { how = on ? "on" : "off" }
        else { how = "done" }
        return "Key from \(device): \(name), \(how)."
    }

    static func dropped(_ count: Int) -> String { "Keys refused: \(count) more than \(perSecond) a second." }
}

/// What Sill for Mac itself says about these keys: the switch in Settings › Devices, and Stay Awake's line in the menu.
package enum MacKeyWords {
    package static let shortcutsToggle = String(localized: "Devices Can Run Your Shortcuts")
    package static let shortcutsOn = String(localized: "Your iPhone or iPad can run the shortcuts you made on this Mac, as long as it’s paired and your Mac is unlocked.")
    package static let shortcutsOff = String(localized: "Your devices can’t see your shortcuts or run them.")
    package static let stayAwake = String(localized: "Stay Awake")
    package static func stayAwakeNote(_ device: String) -> String { String(localized: "Turned on from \(device). Click to let your Mac sleep again.") }
}
