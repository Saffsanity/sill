import Foundation
import StreamProtocol

/// One key a row of one's own can have (KeyRowLayout): what it shows, what it does in one sentence, what a tap sends, and what
/// it needs. The list, its words and its pictures are those of the mockup Noah tried (2026-12-27: "I would ship all the
/// presets, all the new keys, everything that you think is feasible").
///
/// Every key here goes to the Mac as what Sill has always sent (`InputEvent.key` and `.text`, `launchApp`), so a Mac with any
/// Sill takes it; a combination goes by its character, for a Mac that says it takes that (KeyChord.combination). A key only
/// Sill for Mac can do has `Need.mac` with the name of what it asks (MacKey's): while no Mac says it does that
/// (`Here.macDoes`), the key is not offered in More Keys, and in a row it keeps its place and is not drawn.
///
/// Pure: Foundation, StreamProtocol, KeyChords, RowTyping, FunctionKeys and PhoneKeyRow (Tests/checks/key-row-layout).
struct KeyRowKey: Equatable, Identifiable {
    enum Group: String, CaseIterable {
        case yours = "Yours", windows = "Windows", editing = "Editing", mac = "Mac", web = "Web", slides = "Slides", symbols = "Symbols"
        case keys = "Keys", functions = "F1 to F12"
    }

    /// Letters, or an SF Symbol at a size, with a word under it where it needs one.
    enum Face: Equatable {
        case text(String, size: Double = 13)
        case symbol(String, size: Double = 16, word: String? = nil)
    }

    enum Act: Equatable {
        /// A key the row has without a layout of one's own, and all it does there: esc, a modifier, Mic, F5, Spotlight, Keyboard.
        case today(PhoneKeyRow.Cap)
        case arrows
        /// A key down as long as the finger is, so the Mac repeats it.
        case key(UInt16)
        /// A combination, pressed once.
        case chord(UInt16, KeyModifiers)
        /// Two of them, the second once the first has opened what it opens.
        case chords(UInt16, KeyModifiers, then: UInt16, KeyModifiers)
        /// Finder brought forward, then the combination, which only Finder has.
        case finder(UInt16, KeyModifiers)
        /// ⌘tab; held, the app switcher stays up until the finger lifts (AppSwitchHold).
        case switchApp
        case text(String)
        case date
        /// The person's own (KeyRowLayout.Own): a combination, or a text.
        case combo, snippet
        /// This device's alone: the picture it shows, into Photos (StreamClient.savePicture).
        case savePicture
        /// The same picture held still, and the words in a box drawn on it copied here (KeyRowCopyText).
        case copyText
        /// Sill for Mac's to do (KeyRowMac, kind 67).
        case mac
    }

    enum Need: Equatable {
        case nothing
        /// This Mac takes it from this device, or has it, now (ShareKeys.shown).
        case toggle(PhoneKeyRow.Toggle)
        /// The halves' row alone: a phone's Keyboard button is in its first row of buttons.
        case halves
        /// Sill for Mac does it, by this name.
        case mac(String)
    }

    /// What this device and this Mac have now.
    struct Here: Equatable {
        var toggles: Set<PhoneKeyRow.Toggle> = []
        var halves = false
        /// What this Mac says it can do for a key, by `Need.mac`'s names. Empty until Sill for Mac says so.
        var macDoes: Set<String> = []

        func has(_ need: Need) -> Bool {
            switch need {
            case .nothing: return true
            case .toggle(let toggle): return toggles.contains(toggle)
            case .halves: return halves
            case .mac(let name): return macDoes.contains(name)
            }
        }
        /// Whether a layout's entry is not drawn now: a key this Mac cannot do, or one a later Sill knows and this one does not.
        func hides(_ entry: KeyRowLayout.Entry) -> Bool {
            guard !entry.isBreak else { return false }
            guard let key = KeyRowKeys.byID[entry.key] else { return true }
            return !has(key.need)
        }
    }

    let id: String
    let group: Group
    let name: String
    let face: Face
    let does: String
    let act: Act
    var need: Need = .nothing
    /// The person sets it up: a row can have several.
    var own: Bool { act == .combo || act == .snippet || Self.setUpOnMac.contains(id) }
    private static let setUpOnMac: Set<String> = ["scut", "open"]

    /// A key a person sets up and has not yet, as a preset brings it: grey on the row, where a tap would do nothing.
    func waitsForSetUp(_ own: KeyRowLayout.Own?) -> Bool {
        switch act {
        case .combo: return own?.usage == nil
        case .snippet: return own?.text?.isEmpty ?? true
        case .mac: return self.own && own?.with == nil && own?.app == nil
        default: return false
        }
    }
    /// The word on a key whose name a person left empty: the combination itself, or how the text begins.
    func nameLeftEmpty(modifiers: KeyModifiers, usage: UInt16?, text: String) -> String {
        if act == .combo, let usage { return KeyRowKeys.words(modifiers, usage) }
        return text.split(whereSeparator: \.isWhitespace).first.map { String($0.prefix(KeyRowKeys.mostName)) } ?? ""
    }
    /// The word on a key a person set up, else its own.
    func word(_ own: KeyRowLayout.Own?) -> String? {
        if let name = own?.name, !name.isEmpty { return name }
        if case .symbol(_, _, let word) = face { return word }
        return nil
    }
    /// What the editor and VoiceOver call it.
    func title(_ own: KeyRowLayout.Own?) -> String { own.map { $0.name.isEmpty ? name : $0.name } ?? name }
    /// What VoiceOver calls it on the row: a letter by itself, everything else by its name.
    var spoken: String { KeyRowKeys.spoken[id] ?? name }
}

enum KeyRowKeys {
    static let all: [KeyRowKey] = yours + windows + editing + mac + web + slides + symbols + keys + functions
    static let byID: [String: KeyRowKey] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    private static func key(_ id: String, _ group: KeyRowKey.Group, _ name: String, _ face: KeyRowKey.Face, _ act: KeyRowKey.Act,
                            _ does: String, need: KeyRowKey.Need = .nothing) -> KeyRowKey {
        KeyRowKey(id: id, group: group, name: name, face: face, does: does, act: act, need: need)
    }
    private static func usage(_ character: Character) -> UInt16 { HIDKey.usage(for: character) ?? 0 }
    /// A combination by its character: ("z", ⌘).
    private static func chord(_ character: Character, _ modifiers: KeyModifiers) -> KeyRowKey.Act { .chord(usage(character), modifiers) }

    static let home: UInt16 = 0x4A, pageUp: UInt16 = 0x4B, forwardDelete: UInt16 = 0x4C, end: UInt16 = 0x4D, pageDown: UInt16 = 0x4E

    private static let yours = [
        key("scut", .yours, "Shortcut", .symbol("square.stack.3d.up", word: "Shortcut"), .mac, "Runs one of your own shortcuts from the Shortcuts app on your Mac.", need: .mac("shortcut")),
        key("combo", .yours, "Key Combo", .symbol("command", word: "Combo"), .combo, "Presses any keys you pick, together."),
        key("open", .yours, "Open", .symbol("arrow.up.forward.app", word: "Open"), .mac, "Opens an app, a folder or a website.", need: .mac("open")),
        key("snip", .yours, "Snippet", .symbol("text.quote", word: "Snippet"), .snippet, "Types something you type a lot."),
        key("date", .yours, "Today’s Date", .symbol("calendar", word: "Date"), .date, "Types today’s date."),
    ]
    private static let windows = [
        key("swap", .windows, "Switch App", .symbol("rectangle.on.rectangle.angled", word: "Switch"), .switchApp, "Tap for the last app you used. Hold it to pick one."),
        key("win", .windows, "Next Window", .symbol("macwindow.on.rectangle", word: "Window"), chord("`", .command), "The next window of the same app."),
        key("expo", .windows, "App Exposé", .symbol("square.on.square", word: "Exposé"), .chord(HIDKey.downArrow, .control), "All windows of this app."),
        key("desk", .windows, "Show Desktop", .symbol("menubar.dock.rectangle", word: "Desktop"), .chord(FunctionKey.f11.usage, []), "Moves everything out of the way."),
        key("left", .windows, "Left Half", .symbol("rectangle.lefthalf.filled", word: "Left"), .mac, "Puts the window on the left half.", need: .mac("leftHalf")),
        key("right", .windows, "Right Half", .symbol("rectangle.righthalf.filled", word: "Right"), .mac, "Puts the window on the right half.", need: .mac("rightHalf")),
        key("fill", .windows, "Fill Screen", .symbol("rectangle.fill", word: "Fill"), .mac, "Makes the window as big as the screen.", need: .mac("fill")),
        key("disp", .windows, "Next Display", .symbol("display.2", word: "Move"), .mac, "Sends the window to your next display. Macs don’t have keys for this.", need: .mac("nextDisplay")),
        key("stage", .windows, "Stage Manager", .symbol("squares.leading.rectangle", word: "Stage"), .mac, "Stage Manager, on or off.", need: .mac("stageManager")),
        key("hide", .windows, "Hide Others", .symbol("eye.slash", word: "Hide"), chord("h", [.option, .command]), "Hides every app but this one."),
        key("full", .windows, "Full Screen", .symbol("arrow.up.left.and.arrow.down.right", word: "Full"), chord("f", [.control, .command]), "Full screen, in and out."),
        key("close", .windows, "Close", .symbol("xmark.square", word: "Close"), chord("w", .command), "Closes the window or the tab."),
    ]
    private static let editing = [
        key("undo", .editing, "Undo", .symbol("arrow.uturn.backward", word: "Undo"), chord("z", .command), "Takes back the last thing you did."),
        key("redo", .editing, "Redo", .symbol("arrow.uturn.forward", word: "Redo"), chord("z", [.shift, .command]), "Does it again."),
        key("copy", .editing, "Copy", .symbol("doc.on.doc", word: "Copy"), chord("c", .command), "Copies what’s selected."),
        key("paste", .editing, "Paste", .symbol("doc.on.clipboard", word: "Paste"), chord("v", .command), "Pastes."),
        key("plain", .editing, "Paste Plain", .symbol("textformat", word: "Plain"), chord("v", [.option, .shift, .command]), "Pastes without the fonts and colors."),
        key("hist", .editing, "Clipboard History", .symbol("list.clipboard", word: "History"), .chords(usage(" "), .command, then: usage("4"), .command), "Everything you copied lately."),
        key("fdel", .editing, "Forward Delete", .symbol("delete.right", size: 18), .key(forwardDelete), "Deletes to the right."),
        key("home", .editing, "Home", .symbol("arrow.up.to.line", word: "Home"), .key(home), "Goes to the top."),
        key("end", .editing, "End", .symbol("arrow.down.to.line", word: "End"), .key(end), "Goes to the bottom."),
        key("pgup", .editing, "Page Up", .symbol("chevron.up", size: 13, word: "Pg Up"), .key(pageUp), "One screen up."),
        key("pgdn", .editing, "Page Down", .symbol("chevron.down", size: 13, word: "Pg Dn"), .key(pageDown), "One screen down."),
        key("zin", .editing, "Zoom In", .symbol("plus.magnifyingglass", word: "In"), chord("=", [.shift, .command]), "Makes the page bigger."),
        key("zout", .editing, "Zoom Out", .symbol("minus.magnifyingglass", word: "Out"), chord("-", .command), "Makes the page smaller."),
        key("emoji", .editing, "Emoji", .symbol("face.smiling", size: 19), chord(" ", [.control, .command]), "Opens the emoji picker."),
        key("look", .editing, "Look Up", .symbol("character.book.closed", word: "Look Up"), chord("d", [.control, .command]), "Looks up the selected word."),
    ]
    private static let mac = [
        key("outp", .mac, "Sound Output", .symbol("hifispeaker", word: "Output"), .mac, "Switches between your speakers, headphones and displays. Macs don’t have a key for this.", need: .mac("soundOutput")),
        key("mmic", .mac, "Mute Mac Mic", .symbol("mic.badge.xmark", word: "Mac Mic"), .mac, "Mutes your Mac’s microphone in every app at once.", need: .mac("muteMic")),
        key("ocr", .mac, "Copy Text", .symbol("text.viewfinder", word: "Text"), .copyText, "Draw a box, and the words in it are copied. Even from a photo or a video."),
        key("snap", .mac, "Save to Photos", .symbol("photo.badge.arrow.down", word: "Save"), .savePicture, "Saves the picture you’re looking at to Photos on this device."),
        key("shot", .mac, "Screenshot", .symbol("camera.viewfinder", word: "Shot"), chord("4", [.shift, .command]), "A picture of the part you pick, saved on your Mac."),
        key("recs", .mac, "Screenshot Tools", .symbol("record.circle", word: "Tools"), chord("5", [.shift, .command]), "Screenshots and screen recording."),
        key("awake", .mac, "Stay Awake", .symbol("cup.and.saucer", word: "Awake"), .mac, "Keeps your Mac awake until you turn it off, even after you leave Sill.", need: .mac("stayAwake")),
        key("lock", .mac, "Lock Screen", .symbol("lock", word: "Lock"), chord("q", [.control, .command]), "Locks your Mac."),
        key("sleep", .mac, "Sleep", .symbol("powersleep", word: "Sleep"), .mac, "Hold it for a second. Your Mac sleeps and Sill disconnects.", need: .mac("sleep")),
        key("dark", .mac, "Dark Mode", .symbol("circle.lefthalf.filled", word: "Dark"), .mac, "Light or dark, for the whole Mac.", need: .mac("darkMode")),
        key("note", .mac, "Quick Note", .symbol("note.text", word: "Note"), .mac, "Starts a Quick Note.", need: .mac("quickNote")),
        key("noti", .mac, "Notification Center", .symbol("bell.badge", word: "Alerts"), .mac, "Shows your Mac’s notifications and widgets. Press it again to close them.", need: .mac("notificationCenter")),
        key("cc", .mac, "Control Center", .symbol("switch.2", word: "Controls"), .mac, "Shows your Mac’s Wi-Fi, sound and other controls. Press it again to close them.", need: .mac("controlCenter")),
        key("force", .mac, "Force Quit", .symbol("exclamationmark.octagon", word: "Force"), .mac, "Opens the Force Quit window.", need: .mac("forceQuit")),
        key("pick", .mac, "Pick Color", .symbol("eyedropper", word: "Color"), .mac, "Click anywhere and the color’s code is copied.", need: .mac("pickColor")),
        key("hidden", .mac, "Hidden Files", .symbol("eye", word: "Hidden"), .finder(usage("."), [.shift, .command]), "Shows hidden files in Finder."),
        key("drop", .mac, "AirDrop", .symbol("dot.radiowaves.left.and.right", word: "AirDrop"), .finder(usage("r"), [.shift, .command]), "Opens AirDrop in Finder."),
        key("eject", .mac, "Eject Disks", .symbol("eject", word: "Eject"), .mac, "Ejects every external drive, so you can unplug.", need: .mac("ejectDisks")),
        key("siri", .mac, "Ask Siri", .symbol("sparkles", word: "Siri"), .mac, "Asks Siri about the part of the screen you pick. Your Mac needs Siri AI turned on.", need: .mac("askSiri")),
        key("game", .mac, "Game Overlay", .symbol("gamecontroller", word: "Game"), .mac, "Opens the Mac’s Game Overlay. It only works while you’re playing a game on your Mac.", need: .mac("gameOverlay")),
    ]
    private static let web = [
        key("back", .web, "Back", .symbol("arrow.left", word: "Back"), chord("[", .command), "Back one page."),
        key("fwd", .web, "Forward", .symbol("arrow.right", word: "Fwd"), chord("]", .command), "Forward one page."),
        key("rel", .web, "Reload", .symbol("arrow.clockwise", word: "Reload"), chord("r", .command), "Reloads the page."),
        key("addr", .web, "Address", .symbol("link", word: "Address"), chord("l", .command), "Puts you in the address bar."),
        key("newt", .web, "New Tab", .symbol("plus.square", word: "New"), chord("t", .command), "Opens a tab."),
        key("reop", .web, "Reopen Tab", .symbol("arrow.counterclockwise", word: "Reopen"), chord("t", [.shift, .command]), "Brings back the tab you just closed."),
        key("tabl", .web, "Tab to the Left", .symbol("chevron.left.2", word: "Tab"), .chord(HIDKey.tab, [.control, .shift]), "One tab to the left."),
        key("tabr", .web, "Tab to the Right", .symbol("chevron.right.2", word: "Tab"), .chord(HIDKey.tab, .control), "One tab to the right."),
        key("find", .web, "Find", .symbol("magnifyingglass", word: "Find"), chord("f", .command), "Finds a word on the page."),
    ]
    private static let slides = [
        key("prev", .slides, "Last Slide", .symbol("chevron.left", size: 13, word: "Back"), .key(HIDKey.leftArrow), "One slide back."),
        key("next", .slides, "Next Slide", .symbol("chevron.right", size: 13, word: "Next"), .key(HIDKey.rightArrow), "One slide on."),
        key("black", .slides, "Black Screen", .symbol("rectangle.inset.filled", word: "Black"), .text("b"), "Blanks the slides until you press it again."),
    ]
    private static let typed: [(String, String)] = [
        ("J", "Plays backward in most editors."), ("K", "Stops."), ("L", "Plays forward in most editors."),
        ("I", "Marks where a clip starts."), ("O", "Marks where a clip ends."), ("S", "Types s."),
    ]
    private static let symbols = typed.map { key("c" + $0.0, .symbols, $0.0, .text($0.0, size: 18), .text($0.0.lowercased()), $0.1) }
        + ["|", "~", "`", "{", "}", "[", "]", "\\", "/", "-", "="].map { key("c" + $0, .symbols, $0, .text($0, size: 18), .text($0), "Types \($0)") }
    private static let keys = [
        key("esc", .keys, "esc", .text("esc"), .today(.named(0)), "The esc key."),
        key("tab", .keys, "tab", .text("tab"), .today(.named(1)), "The tab key."),
        key("ctrl", .keys, "ctrl", .text("ctrl"), .today(.named(2)), "Held for the next key."),
        key("opt", .keys, "opt", .text("opt"), .today(.named(3)), "Held for the next key."),
        key("cmd", .keys, "cmd", .text("cmd"), .today(.named(4)), "Held for the next key."),
        key("shift", .keys, "shift", .text("shift"), .today(.named(5)), "Held for the next key."),
        key(KeyRowLayout.Entry.arrows, .keys, "Arrows", .symbol("arrow.left.and.right"), .arrows, "All four arrows. They stay together."),
        key("snd", .keys, "Sound", .symbol("speaker.wave.2.fill", word: "Sound"), .today(.toggle(.sound)), "Your Mac’s sound on this device, on or off.", need: .toggle(.sound)),
        key("mic", .keys, "Mic", .symbol("mic.fill", word: "Mic"), .today(.toggle(.microphone)), "Your Mac uses this device’s microphone.", need: .toggle(.microphone)),
        key("cam", .keys, "Camera", .symbol("video.fill", word: "Camera"), .today(.toggle(.camera)), "Your Mac uses this device’s camera.", need: .toggle(.camera)),
        key("flip", .keys, "Flip", .symbol("arrow.triangle.2.circlepath.camera", word: "Flip"), .today(.toggle(.flip)), "Front or back camera.", need: .toggle(.flip)),
        key("spot", .keys, "Spotlight", .symbol("sparkle.magnifyingglass", size: 19), .today(.spotlight), "Opens Spotlight."),
        key(KeyRowLayout.Entry.keyboard, .keys, "Keyboard", .symbol("keyboard", size: 20), .today(.keyboard), "Brings up the keyboard.", need: .halves),
        key("space", .keys, "space", .text("space"), .key(0x2C), "The space bar."),
        key("ret", .keys, "return", .symbol("return", size: 17), .key(0x28), "The return key."),
        key("del", .keys, "delete", .symbol("delete.left", size: 18), .key(HIDKey.deleteBackward), "Deletes to the left."),
    ]
    private static let functionWords = ["Dimmer", "Brighter", "Mission Control", "Spotlight", "Dictation", "Do Not Disturb",
                                        "Back one song", "Play and pause", "Next song", "Mute", "Volume down", "Volume up"]
    private static let functions = FunctionKey.allCases.map { f in
        key("f\(f.rawValue)", .functions, functionWords[f.rawValue - 1], .symbol(f.symbol, word: f.name), .today(.function(f.rawValue - 1)),
            functionWords[f.rawValue - 1] + ".")
    }

    /// What VoiceOver says for a key whose name does not say it: Sill's own words for the keys it has had, and the marks.
    static let spoken: [String: String] = [
        "esc": "Escape", "tab": "Tab", "ctrl": "Control", "opt": "Option", "cmd": "Command", "shift": "Shift", "space": "Space", "ret": "Return", "del": "Delete",
        "c|": "Vertical bar", "c~": "Tilde", "c`": "Back quote", "c{": "Left brace", "c}": "Right brace", "c[": "Left bracket", "c]": "Right bracket",
        "c\\": "Backslash", "c/": "Slash", "c-": "Hyphen", "c=": "Equals",
    ]

    /// What each of Settings' switches adds.
    static let arrowKeys = [KeyRowLayout.Entry.arrows], functionKeys = (1...12).map { "f\($0)" }, soundKey = ["snd"]

    /// More Keys here: what this Mac and this device can do and the row does not have yet; a key a person sets up, always.
    static func offered(_ layout: KeyRowLayout, here: KeyRowKey.Here, group: KeyRowKey.Group? = nil) -> [KeyRowKey] {
        let used = Set(layout.all.map(\.key))
        return all.filter { (group == nil || $0.group == group) && here.has($0.need) && $0.need != .halves && ($0.own || !used.contains($0.id)) }
    }

    // MARK: What a tap sends

    /// The events of one press of `key` with `latched` held, for the keys that send something by themselves; nil for one the row
    /// presses in its own way (today's keys, the arrows, a held key, Switch App, two steps).
    static func press(_ key: KeyRowKey, own: KeyRowLayout.Own? = nil, latched: KeyModifiers, locked: KeyModifiers = [], today: String = "") -> [InputEvent]? {
        switch key.act {
        case .chord(let usage, let modifiers): return KeyChord.combination(usage, with: modifiers.union(latched))
        case .text(let text): return typing(text, latched: latched, locked: locked)
        case .date: return [.text(today)]
        case .combo:
            guard let usage = own?.usage else { return [] }
            return KeyChord.combination(usage, with: KeyModifiers(rawValue: own?.modifiers ?? 0).union(latched))
        case .snippet: return own?.text.map { $0.isEmpty ? [] : [.text($0)] } ?? []
        case .today, .arrows, .key, .chords, .finder, .switchApp, .savePicture, .copyText, .mac: return nil
        }
    }

    /// One character, as the same one typed on the device's keyboard goes with what is latched (RowTyping).
    static func typing(_ text: String, latched: KeyModifiers, locked: KeyModifiers) -> [InputEvent] {
        if let events = RowTyping.events(for: text, row: latched) { return events }
        var capitals = RowTyping.capitals(latched: latched, locked: locked)
        return [.text(capitals.taken(by: text, language: nil))]
    }

    /// How long Spotlight has to open before the clipboard's combination, and Finder to come forward before its own.
    static let secondStep = 0.4, finderStep = 0.8
    static let finder = "com.apple.finder"
    /// The longest name on a key, and the longest snippet.
    static let mostName = 9, mostText = 500

    // MARK: A combination a person sets up

    /// The keys that have no character to type them by, in the menu beside the field.
    static let named: [(name: String, usage: UInt16)] = [
        ("esc", HIDKey.escape), ("tab", HIDKey.tab), ("space", 0x2C), ("return", 0x28), ("delete", HIDKey.deleteBackward), ("forward delete", forwardDelete),
        ("←", HIDKey.leftArrow), ("↓", HIDKey.downArrow), ("↑", HIDKey.upArrow), ("→", HIDKey.rightArrow),
        ("Home", home), ("End", end), ("Page Up", pageUp), ("Page Down", pageDown),
    ] + FunctionKey.allCases.map { ($0.name, $0.usage) }

    /// The key a character names, with Shift where the character takes it: "K", "?" (a slash with Shift).
    static func key(typed text: String) -> (usage: UInt16, modifiers: KeyModifiers)? {
        guard let last = text.last else { return nil }
        if let usage = HIDKey.usage(for: last) { return (usage, []) }
        return RowTyping.shifted[last].flatMap(HIDKey.usage).map { ($0, .shift) }
    }

    /// A key's name for the setup: "K", "F5", "return".
    static func label(_ usage: UInt16) -> String {
        if let one = named.first(where: { $0.usage == usage }) { return one.name }
        let characters = "abcdefghijklmnopqrstuvwxyz1234567890-=[]\\;'`,./"
        return characters.first { HIDKey.usage(for: $0) == usage }.map { String($0).uppercased() } ?? ""
    }

    /// "⌃⌥⇧⌘K", in the Mac's own order.
    static func words(_ modifiers: KeyModifiers, _ usage: UInt16) -> String {
        [(KeyModifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")].filter { modifiers.contains($0.0) }.map(\.1).joined() + label(usage)
    }
}

/// Switch App held (Noah's mockup: "Hold it to pick one"): ⌘ goes down with one tab, so the Mac's app switcher comes up, and stays
/// down until the finger lifts, which picks the app that is lit then. A tap is ⌘tab at once.
struct AppSwitchHold {
    private(set) var held = false
    private var sentAt: Double?
    static let holdSeconds = 0.4

    /// The finger has stayed on the key.
    mutating func holdElapsed() -> [InputEvent] {
        guard !held else { return [] }
        held = true
        return KeyChord.modifiersDown(.command) + [.key(hidUsage: HIDKey.tab, down: true, modifiers: KeyModifiers.command.rawValue),
                                                   .key(hidUsage: HIDKey.tab, down: false, modifiers: KeyModifiers.command.rawValue)]
    }

    /// The finger left, or the row did: ⌘ up.
    mutating func ended(at time: Double) -> [InputEvent] {
        guard held else { return [] }
        held = false
        sentAt = time
        return KeyChord.modifiersUp(.command)
    }

    /// The key's own action: a tap, or the end of a hold, which has sent its own.
    mutating func activated(at time: Double) -> [InputEvent] {
        if held { return ended(at: time) }
        if let sent = sentAt, time - sent < HeldCap.actionWindow { sentAt = nil; return [] }
        return Self.tap
    }
    static let tap = KeyChord.press(HIDKey.tab, with: .command)
}

// MARK: - Presets

/// Where a row can start: Sill's Own, which is the row as it was, and ten more (Noah, 2026-12-27: "a couple of presets that you
/// can choose from that are tailored towards media creation or power users", then "I would ship all the presets").
struct KeyRowPreset: Equatable, Identifiable {
    let id: String
    let name: String
    let why: String
    var pins: [String] = []
    /// The first pinned key's width.
    var pinWidth: KeyRowLayout.Width = .regular
    let list: [String]

    static let own = "own"
    private static let six = ["esc", "tab", "ctrl", "opt", "cmd", "shift"]

    static let all: [KeyRowPreset] = [
        .init(id: own, name: "Sill’s Own", why: "The row Sill comes with.", list: six + ["mic", "snd", "cam", "flip", "A", "spot"]),
        .init(id: "arrows", name: "Arrows First", why: "esc and the arrows up front, for moving around in text.", list: ["esc", "ctrl", "A", "tab", "cmd", "opt", "shift", "snd", "spot"]),
        .init(id: "calls", name: "Calls", why: "Mic, Sound, Camera and Flip first, so you’re never hunting for mute.",
              list: ["mic", "snd", "cam", "flip", "esc", "cmd", "tab", "ctrl", "opt", "shift", "mmic", "outp", "A", "spot"]),
        .init(id: "av", name: "Video and Audio", why: "J K L to play, I and O to mark where a clip starts and ends. Undo stays pinned.", pins: ["undo"],
              list: ["cJ", "cK", "cL", "cI", "cO", "space", "cmd", "shift", "opt", "cS", "zout", "zin", "redo", "ctrl", "A", "del", "outp", "esc", "tab"]),
        .init(id: "write", name: "Writing", why: "Dictation, emoji and jumping around in your text. Undo stays pinned.", pins: ["undo"],
              list: ["f5", "cmd", "opt", "shift", "emoji", "fdel", "A", "home", "end", "copy", "paste", "plain", "look", "snip", "date", "redo", "esc", "tab", "ctrl"]),
        .init(id: "code", name: "Code", why: "esc stays pinned, and the symbols that take three taps on a keyboard are right here.", pins: ["esc"],
              list: ["ctrl", "tab", "c|", "c~", "c/", "c-", "A", "cmd", "opt", "shift", "c`", "c{", "c}", "c[", "c]", "c\\", "c=", "pgup", "pgdn", "swap"]),
        .init(id: "sheet", name: "Spreadsheets", why: "tab, return and the arrows together, so you can fill in cells.", pins: ["undo"],
              list: ["tab", "ret", "A", "cmd", "shift", "opt", "fdel", "copy", "paste", "plain", "home", "end", "pgup", "pgdn", "find", "esc", "ctrl"]),
        .init(id: "web", name: "Browsing", why: "Back, reload, tabs and the address bar.",
              list: ["back", "fwd", "rel", "addr", "newt", "tabl", "tabr", "reop", "close", "find", "zout", "zin", "pgup", "pgdn", "space", "cmd", "shift", "esc", "A"]),
        .init(id: "slides", name: "Presenting", why: "One big Next that you can hit without looking.", pins: ["next"], pinWidth: .extraWide,
              list: ["prev", "black", "esc", "snd", "f11", "f12", "f6", "awake", "full", "disp", "mmic", "A", "cmd", "shift"]),
        .init(id: "watch", name: "Watching", why: "Play, skip and volume, and which speakers it comes out of.", pins: ["f8"],
              list: ["f7", "f9", "f10", "f11", "f12", "outp", "space", "full", "snd", "f1", "f2", "A", "esc", "f6"]),
        .init(id: "power", name: "Power User", why: "Your own shortcuts and key combos first, then your windows.", pins: ["scut"],
              list: ["cmd", "opt", "ctrl", "shift", "combo", "swap", "f3", "left", "right", "fill", "disp", "desk", "ocr", "hist", "open", "snip", "esc", "tab", "A", "awake", "outp"]),
    ]
    static func named(_ id: String?) -> KeyRowPreset { all.first { $0.id == id } ?? all[0] }

    /// Settings' switches, which say what Sill's Own has today: Arrow Keys (a phone's), Function Keys, Sound Key.
    struct Switches: Equatable {
        var arrowKeys = false, functionKeys = false, soundKey = true
    }

    /// This preset on a row `across` keys wide. A key this Mac cannot do now, one only Sill for Mac does as much as Mic or
    /// Camera, keeps its place in it and is not drawn: a preset picked while the Mac is locked is whole once it is not.
    /// Spotlight is a halves' key, as today, and Keyboard is pinned there, in the corner.
    func layout(across n: Int, here: KeyRowKey.Here, switches: Switches = Switches()) -> KeyRowLayout {
        var keys = list.filter { here.halves || $0 != "spot" }
        if id == Self.own {
            if !here.halves && !switches.arrowKeys { keys.removeAll { $0 == KeyRowLayout.Entry.arrows } }
            if !switches.soundKey { keys.removeAll { $0 == "snd" } }
            if switches.functionKeys { keys += KeyRowKeys.functionKeys }
        }
        var pinned = pins.map { KeyRowLayout.Entry(id: 0, key: $0, width: pinWidth) }
        if here.halves { pinned.append(.init(id: 0, key: KeyRowLayout.Entry.keyboard)) }
        return KeyRowLayout.start(id, list: keys.map { .init(id: 0, key: $0) }, pins: pinned, across: n, hidden: here.hides)
    }
}
