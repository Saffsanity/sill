import Foundation

/// What a person does on this device that goes nowhere, said on a Debug build's console, each cause once in a session
/// ("unsent: a touch landed off the picture"). A Release build says nothing and keeps nothing. The Mac's side of the same:
/// LostInput (Sources/SillHost); `Tests/checks/lost-input` reads both and fails on a way out that says nothing.
enum UnsentInput: String, CaseIterable {
    case offPicture = "a touch landed off the picture"
    case noPicture = "a scroll before there is a picture"
    case tooManyFingers = "Native Touch has ten fingers already, or knows this one"
    case notNative = "Touch Mode is Native Touch, but the Mac’s touchscreen is not there: this touch goes as Direct Touch"
    case notAFinger = "no tap, hold or scroll: a palm beside the Pencil, or a stroke of three fingers"
    case scrollOpen = "a scroll or a pinch that began while another scroll was under way"
    case noPinch = "a pinch or a turn: this Mac does not take one, or its beginning never went"
    case noSuchInput = "a pinch, a keyboard’s language or a key of the function row, which this Mac does not take"
    case noTouches = "fingers: this Mac has no Native Touch now"
    case noGesture = "a three-finger gesture: its switch is off, or this Mac takes none"
    case noSession = "input with no session to send it on"
    /// With the name of the view that had the touch.
    case covered = "a touch over the picture went to what lies over it"

    #if DEBUG
    private static let lock = NSLock()
    private static var said: Set<String> = []       // under `lock`
    #endif

    /// Any thread. `by`: the view that had the touch (`covered`), each said once.
    static func note(_ why: UnsentInput, by: @autoclosure () -> String? = nil) {
        #if DEBUG
        let words = "unsent: " + why.rawValue + (by().map { ": " + $0 } ?? "")
        lock.lock()
        let new = said.insert(words).inserted
        lock.unlock()
        if new { print(words) }
        #endif
    }

    /// A session begins: each cause may be said again.
    static func sessionBegan() {
        #if DEBUG
        lock.lock(); defer { lock.unlock() }
        said = []
        #endif
    }
}
