import Foundation

/// Every way a device's input can go nowhere on this Mac, each with its counter in the log's one line a second (Stats)
/// and, where the person at the device would only see that nothing happens, one line in words (docs/BUILD-AND-RUN.md,
/// "Where input goes nowhere", says what each means). On 2026-12-26 a fault in Native Touch took hours to find because
/// the log counted the touches that came and said nothing of what became of them.
///
/// A new way out of the input path that drops something gets a case here: `Tests/checks/lost-input` reads the source
/// and fails on one that says nothing. Counting changes nothing else, and nothing runs while no input comes.
///
/// What was counted before this and has its own words stays where it is (`in.revoked`, `in.locked`, `lock.refused`,
/// `disp.heldPress`, `pad.refused.…`, `menu.refused`, `unlock.refused`).
enum LostInput: String, CaseIterable, Sendable {
    // Any input
    case undecodable = "in.undecodable"
    case unknownKind = "in.unknownKind"
    case noPlace = "in.noPlace"
    case away = "in.away"
    case heldRelease = "disp.heldRelease"
    case switched = "in.switched"
    case noAccessibility = "in.noAccessibility"
    case noEvent = "in.noEvent"
    // A key, a scroll, a pinch, a gesture, an Apple Pencil
    case unknownKey = "in.unknownKey"
    case notFinite = "in.notFinite"
    case pinchClosed = "in.pinchClosed"
    case gestureTooMany = "in.gestureTooMany"
    case gestureNothing = "in.gestureNothing"
    case inputSourceNothing = "in.inputSourceNothing"
    case penOther = "in.penOther"
    case penNothing = "in.penNothing"
    // The streamed window did not come forward: the input goes, and may do nothing but that
    case forwardUnlisted = "win.forwardUnlisted"
    case forwardUnlooked = "win.forwardUnlooked"
    case forwardSoon = "win.forwardSoon"
    case forwardCovered = "win.forwardCovered"
    case forwardLate = "win.forwardLate"
    case finderLate = "win.finderLate"
    // Native Touch
    case touchSkipped = "touch.skipped"
    case touchRefused = "touch.refused"
    case touchNotReady = "touch.notReady"
    case touchBarred = "touch.barred"
    case touchOtherDevice = "touch.otherDevice"
    case touchOutside = "touch.outside"
    case touchSame = "touch.same"
    case touchNeverLanded = "touch.neverLanded"
    case touchTakenBack = "touch.takenBack"
    case touchCovered = "touch.covered"
    case touchHeld = "touch.held"
    case touchNoScreen = "touch.noScreen"
    case touchReportFailed = "touch.reportFailed"
    // Controllers
    case padTooMany = "pad.tooMany"
    case padNoDevice = "pad.noDevice"
    case padReportFailed = "pad.reportFailed"

    /// Said once for each session; nil where a line of its own says it already, or where nobody would miss what was lost.
    var line: String? {
        switch self {
        case .undecodable: return "Input: a device sent something this Mac could not read, so nothing was done with it."
        case .noPlace: return "Input: nothing streams right now, so a device’s clicks and keys go nowhere."
        case .away: return "Input: the window that streams is on no screen of this Mac right now, so what a device sends goes nowhere until it is back."
        case .noEvent: return "Input: macOS made no event of what a device sent, so it went nowhere."
        case .unknownKey: return "Keys: a device sent a key that this version of Sill has no key on the Mac for, so nothing was pressed."
        case .pinchClosed: return "Pinch: the rest of a pinch goes nowhere: it had ended here, after a second without a move. It works again once the fingers lift."
        case .penOther: return "Apple Pencil: another device is drawing, so this one’s Pencil does nothing until it lifts."
        case .forwardSoon: return "Clicks: the window that streams is not in front, and Sill tried to bring it forward less than 2 s ago, so a click or a key may go to what is in front."
        case .forwardCovered: return "Clicks: the window that streams could not be brought in front of the one that covers it, so a click there lands on that one."
        case .forwardLate: return "Clicks: the app that streams did not come to the front in time, so a click or a key sent meanwhile may only bring it forward."
        case .finderLate: return "Keys: Finder did not come to the front in time, so a key of the key row that is Finder’s was not pressed."
        case .touchSkipped: return "Native Touch: a device’s touches could not be read, so they do nothing."
        case .touchRefused: return "Native Touch: a device’s touches are refused: Native Touch is off on this Mac, or the device is not paired with it."
        case .touchNotReady: return "Native Touch: touches are held back: the touchscreen for this display is not ready yet."
        case .touchBarred: return "Native Touch: a touch counts for nothing until all its fingers have lifted: what was under it changed, or it began before it could count."
        case .touchOtherDevice: return "Native Touch: another device has its fingers down, so this one’s touches do nothing until they lift."
        case .touchOutside: return "Native Touch: a finger landed outside the display that is shown, so it does nothing."
        case .touchNeverLanded: return "Native Touch: a finger lifted that this Mac never heard land, so its touch did nothing."
        case .touchCovered: return "Native Touch: another app’s window was over the one that streams, so the touch only brought that one forward."
        case .touchHeld: return "Native Touch: the app that streams was still coming to the front, so the touch did nothing."
        case .touchNoScreen: return "Native Touch: the touchscreen was gone while a finger was on it, so the touch went nowhere."
        case .touchReportFailed: return "Native Touch: macOS did not take a touch."
        case .padTooMany: return "Controllers: this Mac has as many players as it takes, so one more controller does nothing until one leaves."
        case .padNoDevice: return "Controllers: a player’s controller was gone while it was used, so a press went nowhere."
        case .padReportFailed: return "Controllers: macOS did not take a controller’s press."
        case .unknownKind, .heldRelease, .switched, .noAccessibility, .notFinite, .gestureTooMany, .gestureNothing, .inputSourceNothing,
             .penNothing, .forwardUnlisted, .forwardUnlooked, .touchSame, .touchTakenBack:
            return nil
        }
    }
}

/// Which lines were said: each once for each session, and once a run for what belongs to no session. A value.
struct LostInputBook {
    typealias Session = ObjectIdentifier
    private var said: [Session?: Set<LostInput>] = [:]

    /// The line to print for this one now, or nil: it has none, or this session has had it.
    mutating func line(_ why: LostInput, _ session: Session?) -> String? {
        guard let line = why.line, said[session, default: []].insert(why).inserted else { return nil }
        return line
    }

    /// The session is over, or another begins under its number.
    mutating func forget(_ session: Session) { said[session] = nil }
}
