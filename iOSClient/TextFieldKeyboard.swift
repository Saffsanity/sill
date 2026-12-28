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
///   or while a keyboard of Sill's own stands in its place (`ownKeyboard`: Laptop Keyboard, issue #403).
/// - **Away, only the one it brought up,** `wait` after the Mac said that the cursor left. A keyboard the person brought up
///   with the Keyboard button is theirs and stays.
/// - **It never fights the person.** Put away by hand, the keyboard stays away until their next click in a field; the Mac's
///   answer to a click from before that changes nothing.
///
/// Pure: times the caller's, checked in Tests/checks/text-field-keyboard. TextFieldKeyboardLink is the glue.
struct TextFieldKeyboard: Equatable {
    /// UserDefaults' key of the switch, this device's own (`-Sill.textFieldKeyboard 1` turns it on for one run), off unless
    /// turned on (Noah, 2026-12-22: "Both off by default"). Off, the Mac is told to stop looking (`ask`).
    static let key = "Sill.textFieldKeyboard"
    static let defaultOn = false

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
        /// Laptop Keyboard is the keyboard here (LaptopKeyboard.Situation.takesPlace): what is typed on it goes to the field.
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
    /// The keyboard went aside last, and it was this rule's.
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
    /// A connection starts on (a device of #500's says nothing), so nothing goes for a switch that is on, and `stop` as soon as
    /// the Mac says it reads it for one that is off. `stopped`: what this connection's Mac was last
    /// told; nothing goes to a Mac whose window list does not say it reads it.
    static func ask(hostSays: Bool, switchOn: Bool, stopped: Bool) -> (send: Ask?, stopped: Bool) {
        guard hostSays else { return (nil, false) }
        guard switchOn == stopped else { return (nil, stopped) }
        return (switchOn ? .on : .stop, !switchOn)
    }

    /// The words, in Settings › Keyboard and Dictation.
    enum Copy {
        static let title = String(localized: "Keyboard for Text Fields")
        static func footnote(mac: String) -> String {
            String(localized: "Tap a text field on \(mac) and the keyboard comes up by itself. It goes away when you leave the field. Not in Full Screen or with a keyboard connected.")
        }
        static func olderMac(mac: String) -> String { String(localized: "Update Sill on \(mac) to use this.") }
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

    /// Whether a touch `y` points down a view that moved up with the picture is that view's own: only where the view still
    /// shows. Its first `lifted` points lie past the pane's top, over the margin and the bar, unseen, and a clip does not
    /// clip hit testing: a touch there is the bar's. Without this the bar's buttons, Keyboard among them, answered nothing
    /// while the picture was up, and the touch went to the Mac at a place nobody saw (Noah, 2026-12-25).
    static func takesTouch(at y: Double, lifted: Double) -> Bool { y >= lifted }

    /// How far one pane is moved up now. `TextFieldInView` has one for its own pane and says it here; the views in that pane
    /// that take touches (the picture's input view, Trackpad mode's pad over it, the touch controller's sink) are handed it
    /// and ask it where UIKit asks them. One a pane, never one for the app: an iPad can show two of Sill's windows, and one's
    /// picture moved up must not take the first rows of the other's, nor the other's layout put them back over this one's bar.
    /// Main thread.
    final class Moved {
        /// How far up, in points: 0 while the pane is where it belongs.
        private(set) var points: Double = 0

        func up(by points: Double) { self.points = max(0, points) }

        /// Whether a touch `y` points down a view of this pane is that view's own.
        func takesTouch(at y: Double) -> Bool { TextFieldLift.takesTouch(at: y, lifted: points) }
    }
}
