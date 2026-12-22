import CoreGraphics
import Foundation

/// Keyboard for Text Fields (issues #310 and #470; docs/steps/2026-12-21-text-focus.md): the software keyboard comes up by
/// itself when the person taps a text field on the Mac, and goes away when the cursor leaves the field.
///
/// - **Up, by the person's own doing alone.** The Mac says that this device's click was in the field that has the cursor
///   (kind 64's `tap`): at every such click, so a tap in a field that has the cursor already brings the keyboard back too.
///   A field an app moves the cursor to by itself (a page that opens on its search box, a message that arrives) brings up
///   none. Opening Spotlight from this device counts as well: there is nothing else to do in it but type.
/// - **Never** with a hardware keyboard, with anything open over the stream (Settings, the Apps list, Menus, the tour, a
///   pairing), in Full Screen, whose controls hide the keyboard and bring it back themselves (StreamScreen.hideChrome),
///   or while a keyboard of Sill's own stands in its place (`ownKeyboard`: none yet, issue #403).
/// - **Away, only the one it brought up,** `wait` after the Mac said that the cursor left. A keyboard the person brought up
///   with the Keyboard button is theirs and stays.
/// - **It never fights the person.** Put away by hand, the keyboard stays away until their next click in a field; the Mac's
///   answer to a click from before that changes nothing.
///
/// Pure: times the caller's, checked in Tests/checks/text-field-keyboard. TextFieldKeyboardLink is the glue.
struct TextFieldKeyboard: Equatable {
    /// UserDefaults' key of the switch, this device's own (`-Sill.textFieldKeyboard 0` turns it off for one run). Off, the
    /// Mac is told to stop looking (`ask`).
    static let key = "Sill.textFieldKeyboard"
    static let defaultOn = true

    /// The switch as UserDefaults holds it: the pane's Bool, or a launch argument's string.
    static func on(stored: Any?) -> Bool {
        switch stored {
        case let flag as Bool: return flag
        case let text as String: return NSString(string: text).boolValue
        default: return defaultOn
        }
    }

    /// What is so on this device now.
    struct Situation: Equatable {
        var switchOn = true
        var hardwareKeyboard = false
        /// Something open over the stream takes the keyboard or must keep keys from the Mac (HardwareKeyboardPolicy.Taker).
        var open = false
        var fullScreen = false
        var ownKeyboard = false

        /// Whether the keyboard may come up by itself.
        var allows: Bool { switchOn && !hardwareKeyboard && !open && !fullScreen && !ownKeyboard }
    }

    enum Step: Equatable { case raise, lower }

    /// Who moves the keyboard.
    enum Cause: Equatable {
        /// This rule.
        case rule
        /// The person: the Keyboard button, the keyboard's own key, another field that takes it.
        case person
        /// Settings, the tour, a pairing or Full Screen, which put it aside and bring it back.
        case aside
    }

    /// How long the cursor has to be gone before the keyboard goes: a page draws its field anew, one field hands over to
    /// the next. On top of the 0.12 s the Mac waits before it says so.
    static let wait = 0.4

    /// The cursor stands in a text field, as the Mac last said.
    private(set) var inField = false
    /// The person's keyboard is up (HardwareKeyboardPolicy.isOwn).
    private(set) var up = false
    /// The keyboard that is up came up by this rule, so the rule may put it away.
    private(set) var ours = false
    /// When the keyboard goes, unless the cursor is back in a field by then.
    private(set) var leavesAt: Double?
    /// The person clicked on the Mac since they last did something to the keyboard by hand.
    private var clicked = false
    /// What was put aside was this rule's.
    private var asideOurs = false
    /// It came up for Spotlight and nothing was typed into a tapped field since: the same button takes it away.
    private var forSpotlight = false

    // MARK: Events

    /// The Mac's word (kind 64): whether the cursor stands in a text field, and whether this device's click was in it.
    mutating func heard(inField now: Bool, tap: Bool, at time: Double, _ s: Situation) -> Step? {
        let left = inField && !now
        inField = now
        if now { leavesAt = nil } else if left, up, ours { leavesAt = time + Self.wait }
        guard now, tap else { return nil }
        forSpotlight = false
        return clicked && !up && s.allows ? .raise : nil
    }

    /// The person clicked on the Mac: with a finger, the trackpad, a Pencil or a mouse.
    mutating func click() { clicked = true }

    /// The person opened Spotlight on the Mac from this device, or closed it the same way.
    mutating func spotlight(_ s: Situation) -> Step? {
        if up { return ours && forSpotlight ? .lower : nil }
        guard s.allows else { return nil }
        forSpotlight = true
        return .raise
    }

    /// The person's keyboard came up or went, and who moved it.
    mutating func keyboard(up now: Bool, by cause: Cause) {
        guard now != up else { return }
        up = now
        leavesAt = nil
        if now {
            ours = cause == .rule || (cause == .aside && asideOurs)
            asideOurs = false
        } else {
            asideOurs = cause == .aside && ours
            ours = false
            if cause != .aside { forSpotlight = false }
            if cause == .person { clicked = false }
        }
    }

    /// Whether the keyboard that was put aside is still wanted: not one of this rule's whose field the cursor left meanwhile.
    var comesBack: Bool { !asideOurs || inField || forSpotlight }

    /// The clock (`leavesAt` came).
    mutating func due(at time: Double, _ s: Situation) -> Step? {
        guard let at = leavesAt, time >= at - 0.001 else { return nil }
        leavesAt = nil
        return up && ours && !inField && s.switchOn ? .lower : nil
    }

    // MARK: The Mac's looking (TextFocusAsk)

    enum Ask: Equatable { case on, stop }

    /// What to tell the Mac: to stop looking at its text fields while the switch is off, and to go on once it is on again.
    /// A connection starts on, so nothing goes for a switch that is on. `stopped`: what this connection's Mac was last
    /// told; nothing goes to a Mac whose window list does not say it reads it.
    static func ask(hostSays: Bool, switchOn: Bool, stopped: Bool) -> (send: Ask?, stopped: Bool) {
        guard hostSays else { return (nil, false) }
        guard switchOn == stopped else { return (nil, stopped) }
        return (switchOn ? .on : .stop, !switchOn)
    }

    /// The words, in Settings › Keyboard and Dictation.
    enum Copy {
        static let title = "Keyboard for Text Fields"
        static func footnote(mac: String) -> String {
            "Tap a text field on \(mac) and the keyboard comes up by itself. It goes away when you leave the field. Not in Full Screen or with a keyboard connected."
        }
        static func olderMac(mac: String) -> String { "Update Sill on \(mac) to use this." }
    }
}

/// The picture moved up on a screen on its side, so that the text field just tapped shows over the keyboard, as an app of the
/// device's own scrolls its field into view: there the keyboard lies over the lower half of the picture, a chat's text box
/// among it. Only for a tap in a field while the person's keyboard is up, only as far as it takes, and back as the
/// keyboard goes. Upright the picture is above the keyboard anyway. The Mac hears nothing of it: neither the picture's
/// size nor where a tap lands changes, as the input view moves with it.
///
/// Pure, checked in Tests/checks/text-field-keyboard; `TextFieldInView` draws it.
enum TextFieldLift {
    /// What stays free between the tapped place and the keyboard, in points: the rest of the field, and a line under it.
    static let clearance: Double = 36

    /// How far up, in whole points. `tapped`, the tap's place down the pane, with the picture where it is without this;
    /// the `pane` and the `keyboard` (nil for none) on the screen. Never further than the keyboard covers of the pane: more
    /// would show nothing but what is under the picture. A small keyboard afloat on an iPad moves nothing: it can be moved.
    static func lift(tapped: Double?, pane: CGRect, keyboard: CGRect?) -> Double {
        guard let tapped, let keyboard, keyboard.width * 2 > pane.width, keyboard.maxY >= pane.maxY,
              keyboard.minY > pane.minY, keyboard.minY < pane.maxY else { return 0 }
        return max(0, min(pane.minY + tapped + clearance - keyboard.minY, pane.maxY - keyboard.minY)).rounded(.up)
    }
}

/// Keyboard When Apps Opens (Noah, 2026-12-21: "can we make the keyboard envoke on app button press a toggle?"): on, the Apps
/// button opens its list ready to search, with the keyboard up (issue #447, PR #454); off, the list opens without it and
/// the search box brings it up when tapped. With a hardware keyboard no keyboard comes up either way, so its keys search at
/// once as before. This device's own, read as the list opens, never sent.
///
/// Pure, checked in Tests/checks/text-field-keyboard.
enum AppsKeyboard {
    static let key = "Sill.appsKeyboard"
    static let defaultOn = true

    /// What a list that opens now does with the keyboard.
    enum Opening: Equatable {
        /// The search box takes it.
        case search
        /// Nothing: the person's own stays up as it is, typing to the Mac; else none comes.
        case leave
        /// The one that came up by itself for a text field goes, as the list opens without one.
        case putAway
    }

    /// `up`: a keyboard is up now, and `byItself` it came up for a text field (TextFieldKeyboard.ours), which is no one's
    /// to keep: the list has it, or it goes. `attached`: a hardware keyboard is. `searches`: the list has a search box (a
    /// locked Mac's has none).
    static func opening(switchOn: Bool, up: Bool, byItself: Bool, attached: Bool, searches: Bool) -> Opening {
        if up, !byItself { return .leave }
        if switchOn || attached, searches { return .search }
        return up ? .putAway : .leave
    }

    enum Copy {
        static let title = "Keyboard When Apps Opens"
        static let footnote = "Apps opens its list ready to search, with the keyboard up. Off, the keyboard waits until you tap the search box."
    }
}
