import Foundation

// Which of this Mac's input sources a device's keyboard switch chooses, and how it is chosen (issue #482;
// StreamProtocol's InputSource says what a device sends).
//
// Which (`target`): the one with which what the device sends next is typed as it means it.
//   - A language typed with the Latin alphabet (the keyboard the device just switched to): the device sends its keys,
//     so the Mac wants a source that types that alphabet plainly. It stays if it has one selected, whichever layout it
//     is (a German keyboard on the Mac stays German for an iPad's English one: the two layouts are not swapped behind
//     anyone's back), else the Latin one used last, as the Mac's own Caps Lock goes "to ABC".
//   - Any other language: the device's own keyboard makes the text, composed where it composes, and the Mac gets it
//     finished. An input method on the Mac takes the letters it is given, so it could compose the Latin ones among it
//     (all of Vietnamese's) a second time. So the Mac wants a source that composes nothing: its layout for that language (Russian), the one macOS
//     says was used last for it or else the first there is; with none (Chinese, Japanese and Korean are input methods
//     on a Mac), whatever layout is selected already; else the Latin one.
//   - No language: the device's Caps Lock pressed as the Mac's own ("Use the Caps Lock key to switch to and from
//     ABC"), to and from the Latin source. From there on the Mac composes, of the device's keys, as it does at its own
//     keyboard. A device sends it where its person chose that, or with this Mac's own Caps Lock switching already
//     (the window list's `capsLockSwitches`).
//
// How (`method`): the Mac's own shortcut, Select the previous input source (symbolic hotkey 60, ⌃Space unless
// changed), pressed as a keyboard presses it, whenever the source before this one is the one wanted: the app in front
// then changes as it does under a person's hands. Asking Text Input Sources to select it instead (TISSelectInputSource)
// changes the menu bar and, for an input method, often not what the app in front types with, until that app is left and
// come back to: reported for years by the projects that switch input sources from outside (macism's readme and its pull
// request 35, Karabiner-Elements' issue 1602; a remote-control project's pull request counted 0 of 12 with it and 12 of
// 12 with the shortcut). So that is only the way left where the shortcut is off, or the source before this one is
// another or not known.
//
// The shortcut's key and its modifier must not come up at the same instant: macOS 26 and 27 then take it twice, and the
// source goes back (reported with 22 of 22 presses let go together, and none of 66 with 3 ms or more between;
// FB24297598). `gap` is the time held between them.
//
// Pure: Foundation, GestureChords' HotKey and KeyStrokes only, checked with swiftc (Tests/checks/input-source-switch;
// its `package` access needs -package-name sill). MacInputSources reads the Mac's sources and selects one, and
// InputInjector posts the shortcut.

/// One of the Mac's input sources a person can switch to: a keyboard layout or an input method's mode.
package struct MacInputSource: Equatable, Sendable {
    /// kTISPropertyInputSourceID ("com.apple.inputmethod.SCIM.ITABC").
    package var id: String
    /// Its name as the Mac shows it ("Pinyin – Simplified").
    package var name: String
    /// kTISPropertyInputSourceLanguages: the language it is intended for first.
    package var languages: [String]
    /// kTISPropertyInputSourceIsASCIICapable: it can type the Latin alphabet (ABC, French, Vietnamese; not Pinyin,
    /// Hiragana, 2-Set Korean or Russian).
    package var latin: Bool
    /// kTISPropertyInputSourceType is not a keyboard layout's: an input method, or one of its modes.
    package var method: Bool

    package init(id: String, name: String, languages: [String], latin: Bool, method: Bool = false) {
        self.id = id; self.name = name; self.languages = languages; self.latin = latin; self.method = method
    }

    /// It types the Latin alphabet as it is typed, as ABC and every European layout do, and Japanese's own Romaji.
    /// Vietnamese's Telex can type it too, but composes, as may any input method for another script that says it can.
    package var plainLatin: Bool {
        let language = languages.first ?? ""
        return latin && !InputSourceSwitch.composesLatin(language) && (!method || InputSourceSwitch.typesLatin(language))
    }

    /// It makes text of what is typed: an input method (Pinyin, Hiragana, Telex), which a layout never does.
    package var composes: Bool { method && !plainLatin }
}

/// The Mac's input sources at one moment, as MacInputSources reads them.
package struct MacInputSourceTable: Equatable, Sendable {
    /// The keyboard input sources turned on that can be selected, in the Mac's order.
    package var sources: [MacInputSource]
    /// The selected one's id.
    package var current: String?
    /// The one selected before it, as far as this host has seen: nil until a change since it started, but with two
    /// sources it can only be the other one (`before`).
    package var previous: String?
    /// The Latin one used last (TISCopyCurrentASCIICapableKeyboardInputSource).
    package var lastLatin: String?
    /// The one macOS says was used last for the language asked for (TISCopyInputSourceForLanguage).
    package var lastForLanguage: String?
    /// The last one this host saw selected that is not plain Latin.
    package var lastOther: String?
    /// This Mac's own Caps Lock switches to and from its Latin source: what its window list says of it, and no part of
    /// the rule.
    package var capsLockSwitches: Bool
    /// Select the previous input source, as the window server has it (nil: this macOS does not say).
    package var shortcut: HotKey?

    package init(sources: [MacInputSource], current: String?, previous: String? = nil, lastLatin: String? = nil,
                 lastForLanguage: String? = nil, lastOther: String? = nil, capsLockSwitches: Bool = false, shortcut: HotKey? = nil) {
        self.sources = sources; self.current = current; self.previous = previous; self.lastLatin = lastLatin
        self.lastForLanguage = lastForLanguage; self.lastOther = lastOther; self.capsLockSwitches = capsLockSwitches
        self.shortcut = shortcut
    }

    package func source(_ id: String?) -> MacInputSource? { id.flatMap { id in sources.first { $0.id == id } } }

    /// The source the shortcut goes back to: with two sources the other one, else the one seen selected before.
    package var before: String? {
        if sources.count == 2, let current, source(current) != nil { return sources.first { $0.id != current }?.id }
        return previous
    }
}

package enum InputSourceSwitch {
    /// Select the previous input source, among the Mac's Keyboard Shortcuts (Input Sources).
    package static let hotKeyID = 60
    /// Seconds between the shortcut's key going down and coming up, and between that and its modifiers coming up.
    package static let gap = 0.02
    /// At most this many a second from all the devices together, as a gesture's: each holds the main actor for its two
    /// gaps, and no hand switches faster.
    package static let perSecond = 4

    /// How the source is changed.
    package enum Method: Equatable, Sendable {
        /// The Mac's own shortcut, with exactly these flags.
        case shortcut(keyCode: UInt16, flags: UInt64)
        /// Text Input Sources asked to select it.
        case select
    }

    package enum Outcome: Equatable, Sendable {
        /// This source is selected already.
        case already(MacInputSource)
        /// This one is to be, this way.
        case change(MacInputSource, by: Method)
        /// Nothing changes, and why (for the log line).
        case nothing(String)
    }

    /// What a device's switch does on this Mac: to the source `target` names, unless it is selected already.
    package static func resolve(_ language: String?, _ table: MacInputSourceTable) -> Outcome {
        switch target(language, table) {
        case .failure(let why): return .nothing(why.words)
        case .success(let wanted):
            if wanted.id == table.current { return .already(wanted) }
            return .change(wanted, by: method(to: wanted.id, table))
        }
    }

    package struct Why: Error, Equatable { package var words: String }

    /// The source for what the device sends next, its keyboard now `language`'s, or with none the one this Mac's own
    /// Caps Lock goes to (the rule at the top).
    package static func target(_ language: String?, _ table: MacInputSourceTable) -> Result<MacInputSource, Why> {
        let current = table.source(table.current)
        let latin = table.source(table.lastLatin).flatMap { $0.plainLatin ? $0 : nil } ?? table.sources.first { $0.plainLatin }
        guard let language else {
            if current?.plainLatin == true {
                let other = table.source(table.lastOther).flatMap { $0.plainLatin ? nil : $0 } ?? table.sources.first { !$0.plainLatin }
                return other.map { .success($0) } ?? .failure(Why(words: "this Mac has no other input source"))
            }
            return latin.map { .success($0) } ?? .failure(Why(words: "this Mac has no Latin input source"))
        }
        if typesLatin(language) {
            if let current, current.plainLatin { return .success(current) }
        } else {
            func types(_ source: MacInputSource) -> Bool { !source.composes && isFor(language, source) }
            if let current, types(current) { return .success(current) }
            if let last = table.source(table.lastForLanguage), types(last) { return .success(last) }
            if let first = table.sources.first(where: types) { return .success(first) }
            if let current, !current.composes { return .success(current) }
        }
        return latin.map { .success($0) } ?? .failure(Why(words: "this Mac has no Latin input source"))
    }

    /// Whether a source is made for `language` (its first; a layout lists others it can also type).
    package static func isFor(_ language: String, _ source: MacInputSource) -> Bool {
        source.languages.first.map { same($0, language) } ?? false
    }

    /// The shortcut when it is on, has a key and goes to the source wanted; else a selection.
    package static func method(to wanted: String, _ table: MacInputSourceTable) -> Method {
        guard let key = table.shortcut, key.enabled, key.keyCode != HotKey.unbound, table.before == wanted else { return .select }
        return .shortcut(keyCode: key.keyCode, flags: key.modifiers & GestureChords.deviceIndependentBits)
    }

    /// Whether a device's keyboard for `language` types the Latin alphabet directly, as the device judges it
    /// (KeyTyping.typesOnMac), so that its keys are sent: Vietnamese and Hawaiian compose, so their text is.
    package static func typesLatin(_ language: String) -> Bool {
        Locale.Language(identifier: language).script?.identifier == "Latn" && !composesLatin(language)
    }

    /// The languages written in the Latin alphabet whose input methods compose it (KeyTyping.composingLatin).
    package static func composesLatin(_ language: String) -> Bool {
        ["vi", "haw"].contains(Locale.Language(identifier: language).languageCode?.identifier ?? "")
    }

    /// Whether two tags name one language to a keyboard: its language and its script, a script not named being the
    /// likely one ("zh" is zh-Hans). Cantonese counts as Chinese in the same script, as either types the other's text.
    package static func same(_ a: String, _ b: String) -> Bool {
        let x = Locale.Language(identifier: a), y = Locale.Language(identifier: b)
        guard let p = family(x), let q = family(y), p == q else { return false }
        return x.script?.identifier == y.script?.identifier
    }

    private static func family(_ l: Locale.Language) -> String? {
        l.languageCode.map { $0.identifier == "yue" ? "zh" : $0.identifier }
    }

    /// One keyboard event of the shortcut, and how long to wait after it.
    package struct Step: Equatable, Sendable {
        package var stroke: KeyStroke
        package var wait: Double
        package init(_ stroke: KeyStroke, wait: Double = 0) { self.stroke = stroke; self.wait = wait }
    }

    /// The shortcut as a keyboard presses it: its modifiers' own keys down, its key down and, `gap` later, up, and
    /// another `gap` later the modifiers up in reverse. A modifier a device holds down already (`held`: ⌃ still down
    /// from the iPad's own ⌃Space) is left to that device's own key, whose up may be next, so the last `gap` is kept
    /// for it too. The key carries exactly the shortcut's flags, as a gesture's does: with another modifier held it
    /// would be another shortcut. Every event after it leaves only what is held.
    package static func strokes(keyCode: UInt16, flags: UInt64, held: UInt64) -> [Step] {
        let keys = modifierKeys.filter { flags & $0.flag != 0 && held & $0.flag == 0 }
        var steps: [Step] = [], now = held
        for key in keys {
            now |= key.flag
            steps.append(Step(KeyStroke(virtualKey: key.keyCode, down: true, flags: now)))
        }
        steps.append(Step(KeyStroke(virtualKey: keyCode, down: true, flags: flags), wait: gap))
        steps.append(Step(KeyStroke(virtualKey: keyCode, down: false, flags: now), wait: gap))
        for key in keys.reversed() {
            now &= ~key.flag
            steps.append(Step(KeyStroke(virtualKey: key.keyCode, down: false, flags: now)))
        }
        return steps
    }

    /// The modifiers' left-hand keys (Carbon's kVK_*), in the order a keyboard's are pressed.
    private static let modifierKeys: [(keyCode: UInt16, flag: UInt64)] = [
        (59, KeyStrokes.control), (56, KeyStrokes.shift), (58, KeyStrokes.option), (55, KeyStrokes.command),
    ]

    // MARK: The log line

    /// "Input source: a device's keyboard is now en: ABC (key 49, control)", or "… : already ABC", or "… : nothing
    /// changes, this Mac has no Latin input source"; and for a language the source is not for, why it is that one: "a
    /// device's keyboard is now zh-Hans: already ABC, as the device sends the text itself". `language` is a tag already
    /// (InputSource.tag); a source's name is the Mac's own.
    package static func line(_ language: String?, _ outcome: Outcome) -> String {
        let asked = "Input source: " + (language.map { "a device's keyboard is now \($0)" } ?? "a device pressed Caps Lock") + ": "
        func why(_ source: MacInputSource) -> String {
            guard let language, !typesLatin(language), !isFor(language, source) else { return "" }
            return ", as the device sends the text itself"
        }
        switch outcome {
        case .already(let source): return asked + "already " + source.name + why(source)
        case .nothing(let why): return asked + "nothing changes, " + why
        case .change(let source, .select): return asked + source.name + " (selected)" + why(source)
        case .change(let source, .shortcut(let keyCode, let flags)):
            return asked + source.name + " (" + GestureChords.describe(keyCode: keyCode, flags: flags) + ")" + why(source)
        }
    }

    // MARK: TEST ONLY

    /// TEST ONLY (SILL_TEST_INPUT_SOURCES, honoured only by a synthetic host, which posts and changes nothing): the
    /// input sources to use instead of this Mac's, as JSON:
    /// `{"sources":[{"id":"abc","name":"ABC","languages":["en"],"latin":true},{"id":"py","name":"Pinyin",
    /// "languages":["zh-Hans"],"latin":false,"method":true}],"current":"abc","capsLock":true,"shortcut":"49:0x40000"}`
    /// ("method" for an input method; "shortcut" "off" for one that is off, left out for a Mac that does not say). Nil
    /// for anything else.
    package static func testTable(_ spec: String) -> MacInputSourceTable? {
        struct Spec: Decodable {
            struct Source: Decodable { var id: String; var name: String?; var languages: [String]; var latin: Bool; var method: Bool? }
            var sources: [Source]; var current: String; var capsLock: Bool?; var shortcut: String?
        }
        guard let data = spec.data(using: .utf8), let s = try? JSONDecoder().decode(Spec.self, from: data),
              s.sources.contains(where: { $0.id == s.current }) else { return nil }
        var shortcut: HotKey?
        if let said = s.shortcut {
            guard let key = GestureChords.testTable("\(hotKeyID)=\(said)")?[hotKeyID] else { return nil }
            shortcut = key
        }
        return MacInputSourceTable(sources: s.sources.map { MacInputSource(id: $0.id, name: $0.name ?? $0.id, languages: $0.languages, latin: $0.latin, method: $0.method ?? false) },
                                   current: s.current, capsLockSwitches: s.capsLock ?? false, shortcut: shortcut)
    }
}
