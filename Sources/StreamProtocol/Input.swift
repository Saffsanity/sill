import Foundation

/// Client → host input. Positions are fractions of the streamed video frame (0…1 across its width
/// and height), whatever size the client draws it at; the host maps them onto the source's screen
/// rectangle. That keeps the client ignorant of Mac geometry and survives window moves.
public enum PointerAction: String, Codable {
    case move       // cursor only (Pencil hover, finger position)
    case leftDown
    case leftUp
    case rightDown
    case rightUp
}

public enum InputEvent: Codable, Hashable {
    case pointer(PointerAction, x: Double, y: Double)

    /// Scroll with the cursor at (x, y). dx/dy are fractions of the frame the content should move,
    /// natural-scrolling sign: positive dy means the content moves down (finger dragged down, or up
    /// while the device's Reverse Scrolling turns its fingers' scrolls around: `ScrollDirection`).
    case scroll(x: Double, y: Double, dx: Double, dy: Double)

    /// Text from the software keyboard. "\n", "\r", "\r\n", "\t" and "\u{8}" (backspace) are
    /// delivered as the matching keys; everything else is typed as Unicode.
    case text(String)

    /// Scroll gesture boundaries, so the Mac sees a trackpad-like gesture (rubber-banding, and
    /// momentum after the fingers lift) rather than a bare wheel. Sent around `.scroll` deltas:
    /// began → deltas… → ended, then optionally momentumBegan → deltas… → momentumEnded, with the
    /// client generating the decaying momentum deltas itself.
    ///
    /// `reversed`, on a gesture's and a coast's beginning: true while the device's Reverse Scrolling turns the deltas
    /// against the fingers (`ScrollDirection.reversedMark`), so the Mac can still tell a swipe's way (ScrollMark, issue
    /// #334). Left out otherwise, and by every device before 2026-12-21: the deltas follow the fingers. A host before it
    /// skips the field.
    case scrollGesture(ScrollPhase, x: Double, y: Double, reversed: Bool? = nil)

    /// A key by USB HID usage (UIKeyboardHIDUsage.rawValue on iOS) with UIKeyModifierFlags bits,
    /// which are the same bit positions as CGEventFlags for shift/control/option/command.
    case key(hidUsage: UInt16, down: Bool, modifiers: UInt64)

    /// A two-finger pinch, as the Mac's trackpad makes one (the magnify gesture that zooms Maps,
    /// Preview, Safari, Photos): `began` → `changed`… → `ended`, every event of one pinch at one place,
    /// where it began (the point between the fingers on the picture, or the pointer for a trackpad's).
    /// `amount` is the change since the last event as a fraction of the size (+0.05 spreads the content
    /// 5 % larger, -0.05 pinches it 5 % smaller), the unit of `NSEvent.magnification`. A device sends it
    /// only to a host whose window list says `pinch` 1 or more (`Pinch.generation`), and only while its
    /// own Pinch is Zoom on ‹Mac›: an older host cannot decode the case and would drop the message.
    /// Issue #260, PR #261 (mrandika).
    case magnify(PinchPhase, x: Double, y: Double, amount: Double)

    /// Two fingers turning, as the Mac's trackpad makes the rotate gesture (Preview, Photos, Maps):
    /// `began` → `changed`… → `ended`, at one place as a pinch is, and open beside it when one hand
    /// pinches and turns at once. `degrees` is the turn since the last event, counterclockwise positive
    /// as the Mac shows it (`NSEvent.rotation`'s unit and sign; a device's y runs down, so its own angle
    /// turns the other way). Under the same `pinch` as `magnify`, and only while the device's Rotate on
    /// ‹Mac› is on as well. The review of #261, 2026-11-18.
    case rotate(PinchPhase, x: Double, y: Double, degrees: Double)

    /// The device's hardware keyboard switched to `language` (a tag: "zh-Hans", "en-US"; Caps Lock or ⌃Space, which
    /// iPadOS keeps for itself), so the Mac selects the input source that types what comes next as the device means it;
    /// with no language, the device's Caps Lock was pressed as the Mac's own, to and from its Latin source. A device
    /// sends it only to a host whose window list says `inputSource` 1 or more (`InputSource.generation`): an older host
    /// cannot decode the case and would drop the message. Issue #482 (InputSource).
    case inputSource(language: String?)

    /// One press, down and up, of a key of an Apple keyboard's function row as its icon says: brightness, Mission Control,
    /// Spotlight, dictation, Do Not Disturb, the media keys, the volume (`SpecialKey`, by its name; issue #297), with the
    /// modifiers the device holds. A name the host does not know presses nothing there. A device sends it only to a host whose
    /// window list says `specialKeys` 1 or more (`SpecialKey.generation`): an older host cannot decode the case and would drop
    /// the message, so it gets the plain F1 to F12 (`key`).
    case specialKey(name: String, modifiers: UInt64)

    /// One press, down and up, of a combination by the character of its key: ⌘Z is "z" with ⌘, and the Mac presses the key
    /// that types it on its own keyboard layout, as its menus go by (CombinationKeys, Sources/SillHost). `key` names a key by
    /// its place on a US keyboard, so there ⌘Z closed the window on a Mac with a French keyboard, whose W is in that place.
    /// `modifiers` are the ones that are part of the combination; a Shift or an Option the character itself needs on that
    /// Mac is the Mac's to add. A device sends it only to a host whose window list says `combinations` 1 or more
    /// (`KeyCombination.generation`): an older host cannot decode the case and gets the key in the US place, as before.
    case combination(character: String, modifiers: UInt64)
}

/// A combination named by its key's character (`InputEvent.combination`), and where a US keyboard has each character: what
/// an older Mac is sent, and what a Mac whose layout has no such key presses.
public enum KeyCombination {
    /// `WindowList.combinations` from a host that takes `InputEvent.combination`: 1. Nil from every host before it.
    public static let generation = 1

    /// Whether a session's Mac takes them, by its window list.
    public static func macTakes(_ generation: Int?) -> Bool { (generation ?? 0) >= 1 }

    /// The characters a US keyboard types without Shift, Space aside, each with its key's HID usage.
    public static let usKeys: [Character: UInt16] = {
        let runs: [(String, UInt16)] = [("abcdefghijklmnopqrstuvwxyz", 0x04), ("1234567890", 0x1E), ("-=[]\\", 0x2D), (";'`,./", 0x33)]
        return Dictionary(uniqueKeysWithValues: runs.flatMap { run in run.0.enumerated().map { ($0.element, run.1 + UInt16($0.offset)) } })
    }()

    /// The ones it types with Shift held, by the key's own character.
    public static let usShifted: [Character: Character] = [
        "~": "`", "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
        "_": "-", "+": "=", "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/",
    ]

    /// The key that types `character` on a US keyboard, and whether with Shift; nil for one it has not.
    public static func usKey(_ character: Character) -> (usage: UInt16, shift: Bool)? {
        if let usage = usKeys[character] { return (usage, false) }
        return usShifted[character].flatMap { usKeys[$0] }.map { ($0, true) }
    }

    /// The character of an event as a host may act on it: one, a letter small. Nil for anything else.
    public static func read(_ text: String) -> Character? {
        let small = text.lowercased()
        guard text.utf8.count <= 16, small.utf16.count == 1, let character = small.first, let scalar = character.unicodeScalars.first,
              scalar.value > 0x20, scalar.value != 0x7F else { return nil }
        return character
    }
}

/// Where a two-finger pinch or turn is (`InputEvent.magnify`, `.rotate`): NSEvent's phases of a gesture.
public enum PinchPhase: String, Codable, Sendable {
    case began, changed, ended
}

public enum Pinch {
    /// `WindowList.pinch` from a host that takes `InputEvent.magnify` and `InputEvent.rotate`.
    public static let generation = 1
}

public enum ScrollPhase: String, Codable {
    case began, ended, momentumBegan, momentumEnded
}
