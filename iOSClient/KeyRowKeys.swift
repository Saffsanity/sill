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
        case yours, windows, editing, mac, web, slides, symbols, keys, functions

        /// Its name over More Keys.
        var title: String {
            switch self {
            case .yours: return String(localized: "Yours", comment: "A group of keys: those a person sets up")
            case .windows: return String(localized: "Windows", comment: "A group of keys: the Mac's windows")
            case .editing: return String(localized: "Editing")
            case .mac: return String(localized: "Mac")
            case .web: return String(localized: "Web")
            case .slides: return String(localized: "Slides")
            case .symbols: return String(localized: "Symbols")
            case .keys: return String(localized: "Keys")
            case .functions: return String(localized: "F1 to F12")
            }
        }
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
        key("scut", .yours, String(localized: "Shortcut"), .symbol("square.stack.3d.up", word: String(localized: "Shortcut (on a key)", defaultValue: "Shortcut", comment: "The word on a key, under its picture: it has room for about eight letters")), .mac, String(localized: "Runs one of your own shortcuts from the Shortcuts app on your Mac."), need: .mac("shortcut")),
        key("combo", .yours, String(localized: "Key Combo"), .symbol("command", word: String(localized: "Combo")), .combo, String(localized: "Presses any keys you pick, together.")),
        key("open", .yours, String(localized: "Open"), .symbol("arrow.up.forward.app", word: String(localized: "Open")), .mac, String(localized: "Opens an app, a folder or a website."), need: .mac("open")),
        key("snip", .yours, String(localized: "Snippet"), .symbol("text.quote", word: String(localized: "Snippet")), .snippet, String(localized: "Types something you type a lot.")),
        key("date", .yours, String(localized: "Today’s Date"), .symbol("calendar", word: String(localized: "Date")), .date, String(localized: "Types today’s date.")),
    ]
    private static let windows = [
        key("swap", .windows, String(localized: "Switch App"), .symbol("rectangle.on.rectangle.angled", word: String(localized: "Switch")), .switchApp, String(localized: "Tap for the last app you used. Hold it to pick one.")),
        key("win", .windows, String(localized: "Next Window"), .symbol("macwindow.on.rectangle", word: String(localized: "Window")), chord("`", .command), String(localized: "The next window of the same app.")),
        key("expo", .windows, String(localized: "App Exposé"), .symbol("square.on.square", word: String(localized: "Exposé")), .chord(HIDKey.downArrow, .control), String(localized: "All windows of this app.")),
        key("desk", .windows, String(localized: "Show Desktop"), .symbol("menubar.dock.rectangle", word: String(localized: "Desktop (on a key)", defaultValue: "Desktop", comment: "The word on a key, under its picture: it has room for about eight letters")), .chord(FunctionKey.f11.usage, []), String(localized: "Moves everything out of the way.")),
        key("left", .windows, String(localized: "Left Half"), .symbol("rectangle.lefthalf.filled", word: String(localized: "Left")), .mac, String(localized: "Puts the window on the left half."), need: .mac("leftHalf")),
        key("right", .windows, String(localized: "Right Half"), .symbol("rectangle.righthalf.filled", word: String(localized: "Right")), .mac, String(localized: "Puts the window on the right half."), need: .mac("rightHalf")),
        key("fill", .windows, String(localized: "Fill Screen"), .symbol("rectangle.fill", word: String(localized: "Fill")), .mac, String(localized: "Makes the window as big as the screen."), need: .mac("fill")),
        key("disp", .windows, String(localized: "Next Display"), .symbol("display.2", word: String(localized: "Move")), .mac, String(localized: "Sends the window to your next display. Macs don’t have keys for this."), need: .mac("nextDisplay")),
        key("stage", .windows, String(localized: "Stage Manager"), .symbol("squares.leading.rectangle", word: String(localized: "Stage")), .mac, String(localized: "Stage Manager, on or off."), need: .mac("stageManager")),
        key("hide", .windows, String(localized: "Hide Others"), .symbol("eye.slash", word: String(localized: "Hide")), chord("h", [.option, .command]), String(localized: "Hides every app but this one.")),
        key("full", .windows, String(localized: "Full Screen"), .symbol("arrow.up.left.and.arrow.down.right", word: String(localized: "Full")), chord("f", [.control, .command]), String(localized: "Full screen, in and out.")),
        key("close", .windows, String(localized: "Close"), .symbol("xmark.square", word: String(localized: "Close (on a key)", defaultValue: "Close", comment: "The word on a key, under its picture: it has room for about eight letters")), chord("w", .command), String(localized: "Closes the window or the tab.")),
    ]
    private static let editing = [
        key("undo", .editing, String(localized: "Undo"), .symbol("arrow.uturn.backward", word: String(localized: "Undo (on a key)", defaultValue: "Undo", comment: "The word on a key, under its picture: it has room for about eight letters")), chord("z", .command), String(localized: "Takes back the last thing you did.")),
        key("redo", .editing, String(localized: "Redo"), .symbol("arrow.uturn.forward", word: String(localized: "Redo (on a key)", defaultValue: "Redo", comment: "The word on a key, under its picture: it has room for about eight letters")), chord("z", [.shift, .command]), String(localized: "Does it again.")),
        key("copy", .editing, String(localized: "Copy"), .symbol("doc.on.doc", word: String(localized: "Copy")), chord("c", .command), String(localized: "Copies what’s selected.")),
        key("paste", .editing, String(localized: "Paste"), .symbol("doc.on.clipboard", word: String(localized: "Paste (on a key)", defaultValue: "Paste", comment: "The word on a key, under its picture: it has room for about eight letters")), chord("v", .command), String(localized: "Pastes.")),
        key("plain", .editing, String(localized: "Paste Plain"), .symbol("textformat", word: String(localized: "Plain")), chord("v", [.option, .shift, .command]), String(localized: "Pastes without the fonts and colors.")),
        key("hist", .editing, String(localized: "Clipboard History"), .symbol("list.clipboard", word: String(localized: "History")), .chords(usage(" "), .command, then: usage("4"), .command), String(localized: "Everything you copied lately.")),
        key("fdel", .editing, String(localized: "Forward Delete"), .symbol("delete.right", size: 18), .key(forwardDelete), String(localized: "Deletes to the right.")),
        key("home", .editing, homeKey, .symbol("arrow.up.to.line", word: homeKey), .key(home), String(localized: "Goes to the top.")),
        key("end", .editing, String(localized: "End"), .symbol("arrow.down.to.line", word: String(localized: "End")), .key(end), String(localized: "Goes to the bottom.")),
        key("pgup", .editing, String(localized: "Page Up"), .symbol("chevron.up", size: 13, word: String(localized: "Pg Up")), .key(pageUp), String(localized: "One screen up.")),
        key("pgdn", .editing, String(localized: "Page Down"), .symbol("chevron.down", size: 13, word: String(localized: "Pg Dn")), .key(pageDown), String(localized: "One screen down.")),
        key("zin", .editing, String(localized: "Zoom In"), .symbol("plus.magnifyingglass", word: String(localized: "In")), chord("=", [.shift, .command]), String(localized: "Makes the page bigger.")),
        key("zout", .editing, String(localized: "Zoom Out"), .symbol("minus.magnifyingglass", word: String(localized: "Out")), chord("-", .command), String(localized: "Makes the page smaller.")),
        key("emoji", .editing, String(localized: "Emoji"), .symbol("face.smiling", size: 19), chord(" ", [.control, .command]), String(localized: "Opens the emoji picker.")),
        key("look", .editing, String(localized: "Look Up"), .symbol("character.book.closed", word: String(localized: "Look Up (on a key)", defaultValue: "Look Up", comment: "The word on a key, under its picture: it has room for about eight letters")), chord("d", [.control, .command]), String(localized: "Looks up the selected word.")),
    ]
    private static let mac = [
        key("outp", .mac, String(localized: "Sound Output"), .symbol("hifispeaker", word: String(localized: "Output")), .mac, String(localized: "Switches between your speakers, headphones and displays. Macs don’t have a key for this."), need: .mac("soundOutput")),
        key("mmic", .mac, String(localized: "Mute Mac Mic"), .symbol("mic.badge.xmark", word: String(localized: "Mac Mic")), .mac, String(localized: "Mutes your Mac’s microphone in every app at once."), need: .mac("muteMic")),
        key("ocr", .mac, String(localized: "Copy Text"), .symbol("text.viewfinder", word: String(localized: "Text")), .copyText, String(localized: "Draw a box, and the words in it are copied. Even from a photo or a video.")),
        key("snap", .mac, String(localized: "Save to Photos"), .symbol("photo.badge.arrow.down", word: String(localized: "Save (on a key)", defaultValue: "Save", comment: "The word on a key, under its picture: it has room for about eight letters")), .savePicture, String(localized: "Saves the picture you’re looking at to Photos on this device.")),
        key("shot", .mac, String(localized: "Screenshot"), .symbol("camera.viewfinder", word: String(localized: "Shot")), chord("4", [.shift, .command]), String(localized: "A picture of the part you pick, saved on your Mac.")),
        key("recs", .mac, String(localized: "Screenshot Tools"), .symbol("record.circle", word: String(localized: "Tools")), chord("5", [.shift, .command]), String(localized: "Screenshots and screen recording.")),
        key("awake", .mac, String(localized: "Stay Awake"), .symbol("cup.and.saucer", word: String(localized: "Awake")), .mac, String(localized: "Keeps your Mac awake until you turn it off, even after you leave Sill."), need: .mac("stayAwake")),
        key("lock", .mac, String(localized: "Lock Screen"), .symbol("lock", word: String(localized: "Lock")), chord("q", [.control, .command]), String(localized: "Locks your Mac.")),
        key("sleep", .mac, String(localized: "Sleep"), .symbol("powersleep", word: String(localized: "Sleep (on a key)", defaultValue: "Sleep", comment: "The word on a key, under its picture: it has room for about eight letters")), .mac, String(localized: "Hold it for a second. Your Mac sleeps and Sill disconnects."), need: .mac("sleep")),
        key("dark", .mac, String(localized: "Dark Mode"), .symbol("circle.lefthalf.filled", word: String(localized: "Dark")), .mac, String(localized: "Light or dark, for the whole Mac."), need: .mac("darkMode")),
        key("note", .mac, String(localized: "Quick Note"), .symbol("note.text", word: String(localized: "Note")), .mac, String(localized: "Starts a Quick Note."), need: .mac("quickNote")),
        key("noti", .mac, String(localized: "Notification Center"), .symbol("bell.badge", word: String(localized: "Alerts")), .mac, String(localized: "Shows your Mac’s notifications and widgets. Press it again to close them."), need: .mac("notificationCenter")),
        key("cc", .mac, String(localized: "Control Center"), .symbol("switch.2", word: String(localized: "Controls (Control Center)", defaultValue: "Controls", comment: "The word on the key that opens Control Center; \"Controls\" alone is the end of Hold to Show Window Controls")), .mac, String(localized: "Shows your Mac’s Wi-Fi, sound and other controls. Press it again to close them."), need: .mac("controlCenter")),
        key("force", .mac, String(localized: "Force Quit"), .symbol("exclamationmark.octagon", word: String(localized: "Force")), .mac, String(localized: "Opens the Force Quit window."), need: .mac("forceQuit")),
        key("pick", .mac, String(localized: "Pick Color"), .symbol("eyedropper", word: String(localized: "Color")), .mac, String(localized: "Click anywhere and the color’s code is copied."), need: .mac("pickColor")),
        key("hidden", .mac, String(localized: "Hidden Files"), .symbol("eye", word: String(localized: "Hidden")), .finder(usage("."), [.shift, .command]), String(localized: "Shows hidden files in Finder.")),
        key("drop", .mac, String(localized: "AirDrop"), .symbol("dot.radiowaves.left.and.right", word: String(localized: "AirDrop")), .finder(usage("r"), [.shift, .command]), String(localized: "Opens AirDrop in Finder.")),
        key("eject", .mac, String(localized: "Eject Disks"), .symbol("eject", word: String(localized: "Eject")), .mac, String(localized: "Ejects every external drive, so you can unplug."), need: .mac("ejectDisks")),
        key("siri", .mac, String(localized: "Ask Siri"), .symbol("sparkles", word: String(localized: "Siri")), .mac, String(localized: "Asks Siri about the part of the screen you pick. Your Mac needs Siri AI turned on."), need: .mac("askSiri")),
        key("game", .mac, String(localized: "Game Overlay"), .symbol("gamecontroller", word: String(localized: "Game")), .mac, String(localized: "Opens the Mac’s Game Overlay. It only works while you’re playing a game on your Mac."), need: .mac("gameOverlay")),
    ]
    private static let web = [
        key("back", .web, backWord, .symbol("arrow.left", word: backWord), chord("[", .command), String(localized: "Back one page.")),
        key("fwd", .web, String(localized: "Forward"), .symbol("arrow.right", word: String(localized: "Fwd")), chord("]", .command), String(localized: "Forward one page.")),
        key("rel", .web, String(localized: "Reload"), .symbol("arrow.clockwise", word: String(localized: "Reload (on a key)", defaultValue: "Reload", comment: "The word on a key, under its picture: it has room for about eight letters")), chord("r", .command), String(localized: "Reloads the page.")),
        key("addr", .web, String(localized: "Address"), .symbol("link", word: String(localized: "Address")), chord("l", .command), String(localized: "Puts you in the address bar.")),
        key("newt", .web, String(localized: "New Tab"), .symbol("plus.square", word: String(localized: "New")), chord("t", .command), String(localized: "Opens a tab.")),
        key("reop", .web, String(localized: "Reopen Tab"), .symbol("arrow.counterclockwise", word: String(localized: "Reopen")), chord("t", [.shift, .command]), String(localized: "Brings back the tab you just closed.")),
        key("tabl", .web, String(localized: "Tab to the Left"), .symbol("chevron.left.2", word: browserTab), .chord(HIDKey.tab, [.control, .shift]), String(localized: "One tab to the left.")),
        key("tabr", .web, String(localized: "Tab to the Right"), .symbol("chevron.right.2", word: browserTab), .chord(HIDKey.tab, .control), String(localized: "One tab to the right.")),
        key("find", .web, String(localized: "Find"), .symbol("magnifyingglass", word: String(localized: "Find")), chord("f", .command), String(localized: "Finds a word on the page.")),
    ]
    private static let slides = [
        key("prev", .slides, String(localized: "Last Slide"), .symbol("chevron.left", size: 13, word: backWord), .key(HIDKey.leftArrow), String(localized: "One slide back.")),
        key("next", .slides, String(localized: "Next Slide"), .symbol("chevron.right", size: 13, word: String(localized: "Next")), .key(HIDKey.rightArrow), String(localized: "One slide on.")),
        key("black", .slides, String(localized: "Black Screen"), .symbol("rectangle.inset.filled", word: String(localized: "Black")), .text("b"), String(localized: "Blanks the slides until you press it again.")),
    ]
    private static let typed: [(String, String)] = [
        ("J", String(localized: "Plays backward in most editors.")), ("K", String(localized: "Stops.")), ("L", String(localized: "Plays forward in most editors.")),
        ("I", String(localized: "Marks where a clip starts.")), ("O", String(localized: "Marks where a clip ends.")), ("S", String(localized: "Types s.")),
    ]
    private static let symbols = typed.map { key("c" + $0.0, .symbols, $0.0, .text($0.0, size: 18), .text($0.0.lowercased()), $0.1) }
        + ["|", "~", "`", "{", "}", "[", "]", "\\", "/", "-", "="].map { key("c" + $0, .symbols, $0, .text($0, size: 18), .text($0), String(localized: "Types \($0)")) }
    private static let keys = [
        key("esc", .keys, "esc", .text("esc"), .today(.named(0)), String(localized: "The esc key.")),
        key("tab", .keys, "tab", .text("tab"), .today(.named(1)), String(localized: "The tab key.")),
        key("ctrl", .keys, "ctrl", .text("ctrl"), .today(.named(2)), String(localized: "Held for the next key.")),
        key("opt", .keys, "opt", .text("opt"), .today(.named(3)), String(localized: "Held for the next key.")),
        key("cmd", .keys, "cmd", .text("cmd"), .today(.named(4)), String(localized: "Held for the next key.")),
        key("shift", .keys, "shift", .text("shift"), .today(.named(5)), String(localized: "Held for the next key.")),
        key(KeyRowLayout.Entry.arrows, .keys, String(localized: "Arrows"), .symbol("arrow.left.and.right"), .arrows, String(localized: "All four arrows. They stay together.")),
        key("snd", .keys, String(localized: "Sound"), .symbol("speaker.wave.2.fill", word: String(localized: "Sound")), .today(.toggle(.sound)), String(localized: "Your Mac’s sound on this device, on or off."), need: .toggle(.sound)),
        key("mic", .keys, String(localized: "Mic"), .symbol("mic.fill", word: String(localized: "Mic")), .today(.toggle(.microphone)), String(localized: "Your Mac uses this device’s microphone."), need: .toggle(.microphone)),
        key("cam", .keys, String(localized: "Camera"), .symbol("video.fill", word: String(localized: "Camera")), .today(.toggle(.camera)), String(localized: "Your Mac uses this device’s camera."), need: .toggle(.camera)),
        key("flip", .keys, String(localized: "Flip"), .symbol("arrow.triangle.2.circlepath.camera", word: String(localized: "Flip")), .today(.toggle(.flip)), String(localized: "Front or back camera."), need: .toggle(.flip)),
        key("spot", .keys, String(localized: "Spotlight"), .symbol("sparkle.magnifyingglass", size: 19), .today(.spotlight), String(localized: "Opens Spotlight.")),
        key(KeyRowLayout.Entry.keyboard, .keys, String(localized: "Keyboard"), .symbol("keyboard", size: 20), .today(.keyboard), String(localized: "Brings up the keyboard."), need: .halves),
        key("space", .keys, "space", .text("space"), .key(0x2C), String(localized: "The space bar.")),
        key("ret", .keys, "return", .symbol("return", size: 17), .key(0x28), String(localized: "The return key.")),
        key("del", .keys, "delete", .symbol("delete.left", size: 18), .key(HIDKey.deleteBackward), String(localized: "Deletes to the left.")),
    ]
    private static let functionWords = [String(localized: "Dimmer"), String(localized: "Brighter"), String(localized: "Mission Control"), String(localized: "Spotlight"), String(localized: "Dictation"), String(localized: "Do Not Disturb"),
                                        String(localized: "Back one song"), String(localized: "Play and pause"), String(localized: "Next song"), String(localized: "Mute"), String(localized: "Volume down"), String(localized: "Volume up")]
    private static let functions = FunctionKey.allCases.map { f in
        key("f\(f.rawValue)", .functions, functionWords[f.rawValue - 1], .symbol(f.symbol, word: f.name), .today(.function(f.rawValue - 1)),
            functionWords[f.rawValue - 1] + ".")
    }

    /// What VoiceOver says for a key whose name does not say it: Sill's own words for the keys it has had, and the marks.
    static let spoken: [String: String] = [
        "esc": String(localized: "Escape"), "tab": String(localized: "Tab"), "ctrl": String(localized: "Control"), "opt": String(localized: "Option"), "cmd": String(localized: "Command"), "shift": String(localized: "Shift"), "space": String(localized: "Space"), "ret": String(localized: "Return"), "del": String(localized: "Delete (a key)", defaultValue: "Delete", comment: "VoiceOver's name of the key that erases the letter before the cursor"),
        "c|": String(localized: "Vertical bar"), "c~": String(localized: "Tilde"), "c`": String(localized: "Back quote"), "c{": String(localized: "Left brace"), "c}": String(localized: "Right brace"), "c[": String(localized: "Left bracket"), "c]": String(localized: "Right bracket"),
        "c\\": String(localized: "Backslash"), "c/": String(localized: "Slash"), "c-": String(localized: "Hyphen"), "c=": String(localized: "Equals"),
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
    // Words whose plain key another place has with another meaning (the group of Macs at home, the back camera, the key tab).
    private static var homeKey: String { String(localized: "Home (a key)", defaultValue: "Home", comment: "VoiceOver's name of the key that goes to the start of a page") }
    private static var backWord: String { String(localized: "Back (to the page before)", defaultValue: "Back", comment: "The first-time setup's button to the page before; \"Back\" alone is the back camera") }
    private static var browserTab: String { String(localized: "Tab (in a browser)", defaultValue: "Tab", comment: "The word on the keys that go one tab to the left or right; \"Tab\" alone is the key tab") }

    /// The longest name on a key, and the longest snippet.
    static let mostName = 9, mostText = 500

    // MARK: A combination a person sets up

    /// The keys that have no character to type them by, in the menu beside the field.
    static let named: [(name: String, usage: UInt16)] = [
        ("esc", HIDKey.escape), ("tab", HIDKey.tab), ("space", 0x2C), ("return", 0x28), ("delete", HIDKey.deleteBackward), (String(localized: "forward delete"), forwardDelete),
        ("←", HIDKey.leftArrow), ("↓", HIDKey.downArrow), ("↑", HIDKey.upArrow), ("→", HIDKey.rightArrow),
        (homeKey, home), (String(localized: "End"), end), (String(localized: "Page Up"), pageUp), (String(localized: "Page Down"), pageDown),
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
        .init(id: own, name: String(localized: "Sill’s Own"), why: String(localized: "The row Sill comes with."), list: six + ["mic", "snd", "cam", "flip", "A", "spot"]),
        .init(id: "arrows", name: String(localized: "Arrows First"), why: String(localized: "esc and the arrows up front, for moving around in text."), list: ["esc", "ctrl", "A", "tab", "cmd", "opt", "shift", "snd", "spot"]),
        .init(id: "calls", name: String(localized: "Calls"), why: String(localized: "Mic, Sound, Camera and Flip first, so you’re never hunting for mute."),
              list: ["mic", "snd", "cam", "flip", "esc", "cmd", "tab", "ctrl", "opt", "shift", "mmic", "outp", "A", "spot"]),
        .init(id: "av", name: String(localized: "Video and Audio"), why: String(localized: "J K L to play, I and O to mark where a clip starts and ends. Undo stays pinned."), pins: ["undo"],
              list: ["cJ", "cK", "cL", "cI", "cO", "space", "cmd", "shift", "opt", "cS", "zout", "zin", "redo", "ctrl", "A", "del", "outp", "esc", "tab"]),
        .init(id: "write", name: String(localized: "Writing"), why: String(localized: "Dictation, emoji and jumping around in your text. Undo stays pinned."), pins: ["undo"],
              list: ["f5", "cmd", "opt", "shift", "emoji", "fdel", "A", "home", "end", "copy", "paste", "plain", "look", "snip", "date", "redo", "esc", "tab", "ctrl"]),
        .init(id: "code", name: String(localized: "Code (writing software)", defaultValue: "Code", comment: "A row of keys for people who write code; \"Code\" alone is a pairing code"), why: String(localized: "esc stays pinned, and the symbols that take three taps on a keyboard are right here."), pins: ["esc"],
              list: ["ctrl", "tab", "c|", "c~", "c/", "c-", "A", "cmd", "opt", "shift", "c`", "c{", "c}", "c[", "c]", "c\\", "c=", "pgup", "pgdn", "swap"]),
        .init(id: "sheet", name: String(localized: "Spreadsheets"), why: String(localized: "tab, return and the arrows together, so you can fill in cells."), pins: ["undo"],
              list: ["tab", "ret", "A", "cmd", "shift", "opt", "fdel", "copy", "paste", "plain", "home", "end", "pgup", "pgdn", "find", "esc", "ctrl"]),
        .init(id: "web", name: String(localized: "Browsing"), why: String(localized: "Back, reload, tabs and the address bar."),
              list: ["back", "fwd", "rel", "addr", "newt", "tabl", "tabr", "reop", "close", "find", "zout", "zin", "pgup", "pgdn", "space", "cmd", "shift", "esc", "A"]),
        .init(id: "slides", name: String(localized: "Presenting"), why: String(localized: "One big Next that you can hit without looking."), pins: ["next"], pinWidth: .extraWide,
              list: ["prev", "black", "esc", "snd", "f11", "f12", "f6", "awake", "full", "disp", "mmic", "A", "cmd", "shift"]),
        .init(id: "watch", name: String(localized: "Watching"), why: String(localized: "Play, skip and volume, and which speakers it comes out of."), pins: ["f8"],
              list: ["f7", "f9", "f10", "f11", "f12", "outp", "space", "full", "snd", "f1", "f2", "A", "esc", "f6"]),
        .init(id: "power", name: String(localized: "Power User"), why: String(localized: "Your own shortcuts and key combos first, then your windows."), pins: ["scut"],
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
