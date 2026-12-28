import CoreGraphics
import Foundation

/// The stream's input view (InputOverlayView) and a hardware keyboard on this device: whether the view
/// holds the keyboard, whose holding it is, and what to do when something changes
/// (docs/hardware-keyboard-plan.md §2). Keys and typed text reach the Mac only while the view is first
/// responder. With a hardware keyboard attached the view takes the keyboard by itself (`automatic`),
/// so typing reaches the Mac without the Keyboard button, after a rotation, a reconnect and whatever
/// took the keyboard meanwhile; the button keeps its meaning for the software keyboard (`own`, the
/// person's).
///
/// Only the person's own holding is the person's: it lights the Keyboard button, and it is what the
/// first-run tour's rule counts as the keyboard being up and its changes as something happening, so a
/// person with a keyboard attached still gets the tour (StreamScreen's `tourBusy`, `noteAction`).
///
/// The stream screen's `InputOverlayProxy` owns one (it outlives a rotation; a new session's screen
/// makes a new one), tells it what happens and does what it answers. Pure: Foundation only, checked
/// in Tests/checks/hardware-keyboard.
struct HardwareKeyboardPolicy: Equatable {
    /// What can be open over the stream that takes the keyboard for itself, or must keep keys from the
    /// Mac: the Settings panel, the pairing overlay (Pair This iPad…, an outside link), the first-run
    /// tour, the Apps drawer (its search field), the Menus pull-down. The Add a Mac card is the connect
    /// screen's, where no input view is on screen.
    enum Taker: String, CaseIterable, Hashable {
        case settings, pairing, tour, drawer, menus
    }

    /// Who holds the keyboard now: nobody, this rule for the hardware keyboard, or the person.
    enum Hold: String, Equatable {
        case none, automatic, own
    }

    /// What the input view does (the proxy does it).
    enum Action: Equatable, CustomStringConvertible {
        /// Become first responder: for the hardware keyboard (an empty input view, nothing drawn, not
        /// the person's) or as the person's own (the system keyboard).
        case take(automatic: Bool)
        /// Already first responder for the hardware keyboard, now the person's: the system keyboard's
        /// views come back, the Keyboard button lights.
        case makeOwn
        /// Already first responder as the person's, now the hardware keyboard's: the software keyboard
        /// goes, keys still reach the Mac.
        case makeAutomatic
        /// Resign first responder.
        case letGo
        /// The view has just become first responder with nothing drawn, and the person's keyboard is
        /// wanted: swap its input views to the system keyboard once the held (empty) keyboard is placed
        /// (the proxy waits `HardwareKeyboardPolicy.placementWait`), if the hold is still the person's.
        /// With the standing hold the person's keyboard is never asked for with a new first responder.
        case makeOwnWhenPlaced
        /// The view's window is made the key window (the proxy asks UIKit, whatever UIKit says it is), before anything
        /// is taken in it: as the picture comes back from Picture in Picture (`picture(out:)`).
        case claimWindow

        var description: String {
            switch self {
            case .take(let automatic): return automatic ? "take (hardware keyboard)" : "take (the person's)"
            case .makeOwn: return "make it the person's"
            case .makeAutomatic: return "make it the hardware keyboard's"
            case .letGo: return "let go"
            case .makeOwnWhenPlaced: return "the person's, once the held keyboard is placed"
            case .claimWindow: return "its window the key window"
            }
        }
    }

    /// Who holds it now, as UIKit has confirmed (`became`, `resigned`), or as `makeOwn` and
    /// `makeAutomatic` set it.
    private(set) var hold: Hold = .none
    /// A hardware keyboard is attached (GameController's coalesced keyboard).
    private(set) var attached: Bool
    /// The view holds the keyboard for the whole session, with or without a hardware keyboard, so the
    /// Keyboard button only ever swaps the held view's input views (`makeOwn`, `makeAutomatic`) and
    /// never asks UIKit for a new first responder while the picture shows (keys-flash, 2026-12-22: on
    /// an iPhone Duo the keyboard's letters showed over the picture for a few frames on 8 of 20 shows
    /// the first-responder way, on 0 of 41 the swap way, minutes apart, by hand). The app sets it;
    /// `-SillKeyboardStanding 0` turns it off for a run.
    private(set) var standing: Bool
    /// With the standing hold: the view was asked to take the keyboard with nothing drawn because the
    /// person's keyboard is wanted (the button or `shown(true)` while nobody held it); `became` answers
    /// with `makeOwnWhenPlaced`.
    private(set) var ownWanted = false
    /// How long the proxy waits after the view became first responder with nothing drawn before it
    /// swaps the system keyboard in (`makeOwnWhenPlaced`): iOS places a new first responder's keyboard
    /// (here an empty one, at the screen's bottom) within its report, 60 to 120 ms after the ask on an
    /// iPhone Duo (keys-flash); the swap then starts from there and not from the screen's top.
    static let placementWait: Double = 0.2
    /// What is open that takes the keyboard.
    private(set) var takers: Set<Taker> = []
    /// The current input view is in a window: a session's stream screen shows.
    private(set) var onScreen = false
    /// The picture is out of Sill's window, in Picture in Picture's (`picture(out:)`): the view holds no keyboard.
    private(set) var pictureOut = false
    /// The person's own keyboard was up as the picture went out, or was asked for while it was: it comes back with it.
    /// Set afresh each time the picture goes out.
    private(set) var ownReturns = false
    /// What this view held before it last let go, for a first responder UIKit gives back by itself
    /// (after a presentation): the same again.
    private(set) var lastHeld: Hold = .none

    init(attached: Bool = false, standing: Bool = false) {
        self.attached = attached
        self.standing = standing
    }

    /// Whether a hardware keyboard counts as attached (`HardwareKeyboardMonitor`): GameController's
    /// coalesced keyboard, or true when the iPad app runs on a Mac (`isiOSAppOnMac`, issue #129),
    /// where `GCKeyboard.coalesced` can be nil before the first key event, unless overridden for a
    /// test run (`-SillHardwareKeyboard 1|0`).
    static func isAttached(coalesced: Bool, isiOSAppOnMac: Bool, override: Bool?) -> Bool {
        override ?? (coalesced || isiOSAppOnMac)
    }

    /// The hardware keyboard's hold is wanted: a session's input view in a window, a keyboard attached
    /// or the hold standing, nothing open that takes the keyboard, the picture in Sill's window.
    var wantsAutomatic: Bool { onScreen && (attached || standing) && takers.isEmpty && !pictureOut }

    /// The person's own keyboard is up: the Keyboard button lights, the tour counts it.
    var isOwn: Bool { hold == .own }

    /// Take it for the hardware keyboard when wanted and nobody holds it.
    private var takeIfWanted: [Action] { hold == .none && wantsAutomatic ? [.take(automatic: true)] : [] }

    /// Nobody holds it and the person's keyboard is wanted, while a view is in a window. Standing: the
    /// view takes the keyboard with nothing drawn and the system keyboard is swapped in once that is
    /// placed (`became`, `makeOwnWhenPlaced`), so iOS never starts the person's keyboard from a new
    /// first responder (it starts such a keyboard at the screen's top: keys-flash). Otherwise as before.
    private var takeOwn: [Action] {
        mutating get {
            guard onScreen else { return [] }
            if pictureOut { ownReturns = true; return [] }
            guard standing else { return [.take(automatic: false)] }
            ownWanted = true
            return [.take(automatic: true)]
        }
    }

    // MARK: Events

    /// A new input view joined a window and is now the current one: a session's start, a rotation's
    /// other layout, a reconnect's new screen. It holds nothing yet. The old view's resignation, when it
    /// comes, is the old view's (the proxy does not pass it on).
    mutating func joined() -> [Action] {
        onScreen = true
        hold = .none
        lastHeld = .none
        ownWanted = false
        return takeIfWanted
    }

    /// The current input view left its window (UIKit takes its first responder with it).
    mutating func left() {
        onScreen = false
        hold = .none
        ownWanted = false
    }

    /// A hardware keyboard attached or the last one went. Only a change acts: an attach takes the
    /// keyboard if wanted; a detach lets the hardware keyboard's hold go (the person's own stays: they
    /// asked for the keyboard, and iPadOS now shows its software one), unless the hold is standing.
    mutating func keyboard(attached now: Bool) -> [Action] {
        guard now != attached else { return [] }
        attached = now
        if now { return takeIfWanted }
        return hold == .automatic && !wantsAutomatic ? [.letGo] : []
    }

    /// What is open changed. Something open: the hardware keyboard's hold lets go (the person's own
    /// stays, as before: the Settings panel, the tour and the pairing overlay take it down themselves,
    /// the drawer and the Menus pull-down never did). The last one closed: taken for the hardware
    /// keyboard if wanted, unless the person's own came back first.
    mutating func takers(_ now: Set<Taker>) -> [Action] {
        let was = takers
        takers = now
        if !now.isEmpty { return hold == .automatic ? [.letGo] : [] }
        return was.isEmpty ? [] : takeIfWanted
    }

    /// The Keyboard button (and the portrait key row's keyboard cap). Nobody holds it: the person's
    /// own (the software keyboard; with a hardware keyboard attached, iPadOS's own small bar), while a
    /// view is in a window (between a rotation's two views, nothing). The hardware keyboard holds it:
    /// now the person's. The person holds it: down, and back to the hardware keyboard at once when it
    /// is wanted, so the software keyboard goes and keys still reach the Mac.
    mutating func toggled() -> [Action] {
        switch hold {
        case .none: return takeOwn
        case .automatic:
            hold = .own
            return [.makeOwn]
        case .own:
            guard wantsAutomatic else { return [.letGo] }
            hold = .automatic
            return [.makeAutomatic]
        }
    }

    /// `setKeyboard(shown:)`. True: the person's keyboard put back (the Settings panel or the tour
    /// closing over the keyboard they had up, the Menus pull-down after Settings; DEBUG
    /// `-SillKeyboard 1`), while a view is in a window. False: whoever holds it lets go (the Settings
    /// panel, the tour and the pairing overlay opening).
    mutating func shown(_ show: Bool) -> [Action] {
        guard show else { ownWanted = false; ownReturns = false; return hold == .none ? [] : [.letGo] }
        switch hold {
        case .none: return takeOwn
        case .automatic:
            hold = .own
            return [.makeOwn]
        case .own: return []
        }
    }

    /// Picture in Picture starts (`out`), before its window shows, or has ended. The view holds no keyboard while the
    /// picture is out, and takes none: iOS lays Sill out in the background then (for its snapshot of an iPhone Duo's
    /// other screen, which makes the input view anew), and a view that took the keyboard there got one in Picture in
    /// Picture's own small window. iOS went on placing Sill's keyboard in that window's space after the picture was
    /// back (keyboard-flash, 2026-12-25: reports of `0,171 274×0` with that window at 274×171, then `0,408 653×0`), and
    /// one placed there is one Sill cannot find (#663). THIS RULE DOES NOT STOP THAT, and is no cure of the keyboard's flash
    /// (below). The person's own comes back as it was, unless it was taken down meanwhile.
    ///
    /// As the picture comes back the view's window is claimed first (`claimWindow`), whatever is then taken in it. The
    /// record of 2026-12-25 (keyboard-flash-2) shows that taking the keyboard again is not enough by itself: with Picture
    /// in Picture over, Sill let go and took the keyboard three times in front (18:23:57, 18:24:44, 18:26:22), and the
    /// keyboard asked for next was still placed for Picture in Picture's hidden window (`254,0 327×653`: the foot of a
    /// window the picture's size, 653×424, on the cover's screen). UIKit gives a keyboard's views to the scene it counts
    /// as the key one (`pictureIsBack` names the evidence), so the thought was that Sill's scene has to be that one first.
    ///
    /// Tried on that iPhone Duo the same evening (its record's launch of 20:24:54, a build with this rule whole): Picture in
    /// Picture came and went five times. Sill had let go each time, and its window was the key window ALREADY each time as it
    /// was claimed. The next eleven keyboards (20:30:21 to 20:30:31) were placed at `254,0 327×653` all the same. So neither
    /// half changes where iOS puts the keyboard. And the flash was seen that night in a launch without Picture in Picture.
    mutating func picture(out now: Bool) -> [Action] {
        guard now != pictureOut else { return [] }
        pictureOut = now
        if now {
            ownReturns = hold == .own || ownWanted
            ownWanted = false
            return hold == .none ? [] : [.letGo]
        }
        let taken = ownReturns ? shown(true) : takeIfWanted
        return onScreen ? [.claimWindow] + taken : taken
    }

    /// Whether the rule is told now that the picture is back (`picture(out: false)`), once Picture in Picture has ended:
    /// only with the view in a window whose scene is in front. Ended behind (its close button, the device's lock, ten
    /// minutes paused), or between two views, the picture counts as out until then, so nothing takes the keyboard in the
    /// background: UIKit gives a keyboard's views to whichever scene it counts as the key one at that moment (its own names
    /// for it: `_setKeyWindowSceneInputViews`, `_reloadInputViewsForKeyWindowSceneResponder`), not to the scene of the view
    /// that asks, and behind, that is not Sill's. It is how Picture in Picture's window, a scene of its own
    /// (`PGHostedWindow`, `_UIHostedWindowScene`), came to have Sill's keyboard (keyboard-flash-2). The proxy asks again
    /// as a scene comes to the front and as a view joins a window.
    static func pictureIsBack(inWindow: Bool, sceneInFront: Bool) -> Bool { inWindow && sceneInFront }

    /// The kind a first responder UIKit gives back by itself would be (the view needs it before it
    /// becomes first responder, for its input view): what this view last held, else the hardware
    /// keyboard's when that is wanted, else the person's.
    var unpromptedKind: Hold {
        if standing { return .automatic }
        if lastHeld != .none { return lastHeld }
        return wantsAutomatic ? .automatic : .own
    }

    /// The current view became first responder. `automatic`: what was asked (`take`); nil when UIKit
    /// did it by itself, which counts as `unpromptedKind`. A hardware keyboard's hold that is not
    /// wanted any more lets go at once.
    mutating func became(automatic: Bool?) -> [Action] {
        if pictureOut {     // given back by UIKit while the picture is out: not kept (`picture(out:)`)
            hold = .automatic
            return [.letGo]
        }
        if standing, automatic != false {
            // Always with nothing drawn (`unpromptedKind`, `takeOwn`). The person's keyboard, when it is
            // wanted (asked for, or what this view held before UIKit took and gave the keyboard back),
            // comes by a swap once this is placed.
            let own = ownWanted || (automatic == nil && lastHeld == .own)
            ownWanted = false
            if own {
                hold = .own
                return [.makeOwnWhenPlaced]
            }
            hold = .automatic
            return wantsAutomatic ? [] : [.letGo]
        }
        if let automatic {
            hold = automatic ? .automatic : .own
        } else {
            hold = unpromptedKind
        }
        return hold == .automatic && !wantsAutomatic ? [.letGo] : []
    }

    /// The current view resigned: let go of here, or another responder took the keyboard (a text field
    /// this rule does not know). Not fought: the next moment above takes it back.
    mutating func resigned() {
        if hold != .none { lastHeld = hold }
        hold = .none
        ownWanted = false
    }
}

/// Whose place a keyboard report's frame is, for the Debug build's record of the keyboard (KeyboardRecorder; keyboard-flash-2,
/// 2026-12-25). UIKit reports a keyboard in the coordinates of the screen it counts the keyboard on. On an iPhone Duo, once
/// Picture in Picture has shown Sill's picture, it can go on counting Sill's keyboard on AVKit's own window, which is on the
/// cover's screen ("UIWindow 274x171 on 466x678" in the console of 2026-12-24): the frames are then that window's
/// (`0,408 653×0`, the foot of a window the picture's size; `254,0 327×653`, the foot 327 points of one 653×424, turned a
/// quarter by the cover's 678), and every opening on record with such a frame came after Picture in Picture. The record marks
/// them, each end by itself: an opening can begin in the screen's place and end in the other (2026-12-25), or the other way
/// round (2026-12-23).
///
/// It marks a keyboard `FROM THE TOP` only when it begins there. Until 2026-12-25 a begin frame with no height counted as
/// the top, and the standing hold's is a line at the screen's foot (`0,951 669×0`): that day the record marked every
/// opening, 72 lines, and none began at the top.
///
/// Pure: Foundation and CoreGraphics, checked in Tests/checks/hardware-keyboard.
enum KeyboardReportSpace {
    /// UIKit's frame for a keyboard it has placed nowhere: no size, at the origin (`0,0 0×0`).
    static func nowhere(_ frame: CGRect) -> Bool {
        frame.width < 1 && frame.height < 1 && abs(frame.minX) < 1 && abs(frame.minY) < 1
    }

    /// `frame` is a keyboard's place on a screen of `screen` points: from its leading edge, as wide as it, and reaching its
    /// foot (a point's slack each way): standing on the foot, or hidden under it. The laptop pose's page and a line with no
    /// height at the foot are; a line as wide as the picture, a frame turned a quarter, one of the cover's and one the
    /// screen had before a turn are not.
    static func onScreen(_ frame: CGRect, screen: CGSize) -> Bool {
        abs(frame.minX) <= 1 && abs(frame.width - screen.width) <= 1 && frame.maxY >= screen.height - 1
    }

    /// The record marks `frame`: it is somewhere, and not a keyboard's place on the screen Sill's window is on. Nothing
    /// is marked while that screen is not known.
    static func elsewhere(_ frame: CGRect?, screen: CGSize?) -> Bool {
        guard let frame, let screen, screen.width > 0, screen.height > 0, !nowhere(frame) else { return false }
        return !onScreen(frame, screen: screen)
    }

    /// A coming keyboard (`end`, with a height) begins at the top: with no begin frame, from nowhere, or from above where
    /// it ends by more than its own height. One that begins as a line at the screen's foot does not.
    static func fromTheTop(begin: CGRect?, end: CGRect) -> Bool {
        guard let begin else { return true }
        return nowhere(begin) || begin.minY < end.minY - end.height
    }
}

/// iPadOS's own focus and the picture (issue #471, whose reporter found the cause and tried the cure on an iPad Air). One item
/// of a window can have that focus (UIFocusSystem), and then a hardware keyboard's keys go to it before the first responder.
/// With Full Keyboard Access on, the bar's buttons can have it (without it none of Sill's can), and the stream's input view
/// could not, so a button did as soon as the stream showed: Space pressed it, which opened the Apps drawer, and the Mac got no key.
///
/// So the input view can have the focus while it holds the keyboard (`takes`), and asks for it whenever it could have it and has
/// not (`asks`: as it takes the keyboard, as one is attached, and as the picture is touched or clicked), with no ring drawn round
/// it. It does not hold on to it: Tab still goes on to the bar for whoever goes through Sill by keyboard, and Space presses the
/// button it is on then. Letting go of the keyboard (Settings, the Apps drawer's search, the tour) lets the focus go too.
///
/// An iPhone has no such focus (UIFocusSystem.focusSystem(for:) is nil). Pure: checked in Tests/checks/hardware-keyboard.
enum PictureFocus {
    /// Whether the input view can have the focus: only while it is first responder, so no key ever goes to the Mac through it
    /// while something else has the keyboard.
    static func takes(holdsKeyboard: Bool) -> Bool { holdsKeyboard }

    /// Whether it asks for the focus now.
    static func asks(holdsKeyboard: Bool, hasIt: Bool) -> Bool { takes(holdsKeyboard: holdsKeyboard) && !hasIt }
}

/// Send ⌘ Shortcuts to ‹Mac› (issue #129, PR #263 by addhumal, #404): on a Mac running the iPad app, whether the
/// stream's input view claims ⌘W, ⌘C, ⌘V and the other ⌘ shortcuts with key commands while it holds the keyboard
/// (InputOverlayView's `shortcutCommands`, `ForwardedKeys.shortcutCommandKeys`), so they go to the streamed Mac and
/// not to Sill's own menus on this Mac. A switch of this device's own, Settings › This iPad › Keys, offered on a
/// Mac alone (`offered`), on unless turned off (`defaultOn`: the pull request's behaviour, which claimed them on
/// every Mac), never sent. Off, the commands are gone, as on an iPad and an iPhone, which never claim them: a key
/// then goes as the key pressed if it reaches `pressesBegan`, and Sill's menu takes what it has first. The commands
/// send the key a US keyboard types each character with, so another layout can get another shortcut (#404's known
/// defect: with French on both Macs ⌘A arrives as ⌘Q), which the footnote says. DEBUG `-SillMacKeyCommands 0|1`
/// overrides both for a run, on an iPad too (`claims`'s `override`).
///
/// Pure: Foundation only, checked in Tests/checks/hardware-keyboard.
enum MacKeyCommands {
    /// UserDefaults' key (`-Sill.macKeyCommands 0` turns it off for one run, in the normal app too).
    static let key = "Sill.macKeyCommands"
    static let defaultOn = true

    /// The switch as UserDefaults holds it (`object(forKey: key)`): the pane's Bool, or a launch argument's string
    /// ("0", "NO", "false"), read as UserDefaults reads a string as a Bool; nothing yet, or anything else,
    /// `defaultOn`.
    static func on(stored: Any?) -> Bool {
        switch stored {
        case let flag as Bool: return flag
        case let text as String: return NSString(string: text).boolValue
        default: return defaultOn
        }
    }

    /// Whether Settings shows the switch: on a Mac running the iPad app alone, the only place the commands act.
    static func offered(isiOSAppOnMac: Bool) -> Bool { isiOSAppOnMac }

    /// Whether the input view claims the ⌘ shortcuts with key commands: on a Mac with the switch on, unless DEBUG
    /// `-SillMacKeyCommands` says otherwise for a run (on an iPad too, so the channels can be compared anywhere).
    static func claims(isiOSAppOnMac: Bool, switchOn: Bool, override: Bool?) -> Bool {
        override ?? (isiOSAppOnMac && switchOn)
    }

    /// The words, in Settings › This iPad › Keys, for ‹Mac› (its name, or "the Mac").
    enum Copy {
        static func title(mac: String) -> String { "Send ⌘ Shortcuts to \(mac)" }
        /// Under the switch: what goes where, ⌘Q's exception, and the layout it is made for.
        static func footnote(mac: String) -> String {
            "⌘W, ⌘C, ⌘V and the other ⌘ shortcuts you type go to \(mac) while its picture has the keyboard, not to Sill on this Mac. ⌘Q still quits Sill. Made for a US keyboard layout: with another, a shortcut can arrive as a different one, so turn this off."
        }
    }
}

/// A scroll from the iPad's own trackpad (two fingers), a Magic Mouse or a mouse's wheel over the picture
/// (docs/hardware-keyboard-plan.md §3, issue #130, PR #217): how far it has gone, and where on the picture
/// all of it goes. Its pan (InputOverlayView's `trackpadScroll` and `wheelScroll`) has no touch and the
/// pointer stays where it is, but UIKit moves the pan's location on by its translation, as if a finger had
/// been dragged from the pointer (measured in the iOS 27 simulator, three notches of a wheel over a pointer
/// at y 308.8: the pan's translation 3, 6 and 9 pt, its location at y 311.8, 314.8 and 317.8). Posted at
/// the pan's location, a scroll's events walked off the pointer by as much as it scrolled (a synthetic
/// host's log: ten notches from y 447 to 497 of the picture's 949, phased events of 194 points from 459 to 636),
/// and the Mac takes each to what is under it (InputInjector's `postScroll`): at first the window under the
/// pointer, then whatever the point had reached, or the picture's edge it is held to.
/// Every event of the scroll, its end and its coast now go where the pointer was as it began: the pan's
/// first location less its first reading.
///
/// Each reading is taken and the pan's translation zeroed (InputOverlayView), so a reading is what moved
/// since the last one whether UIKit adds a scroll's events up, as it does in the simulator (and as it does
/// a finger's), or hands each event only its own movement, as PR #217 reasoned a Magic Keyboard does: `total`
/// adds the readings up into the translation a finger's pan would have, which the scroll path diffs as it
/// does a finger's.
///
/// Pure: Foundation and CoreGraphics, checked in Tests/checks/hardware-keyboard.
struct PointerScroll {
    /// Where the pointer was as the scroll began, in the view's points: where every event of it goes.
    private(set) var at: CGPoint = .zero
    /// The scroll so far: every reading since it began added up.
    private(set) var total: CGPoint = .zero

    /// The pan began: its location, and its first reading (what moved before it began, which that
    /// location already has in it).
    mutating func began(at location: CGPoint, reading: CGPoint) {
        at = CGPoint(x: location.x - reading.x, y: location.y - reading.y)
        total = reading
    }

    /// A later event (a change, the end, a cancel): what moved since the last reading.
    mutating func moved(_ reading: CGPoint) {
        total = CGPoint(x: total.x + reading.x, y: total.y + reading.y)
    }
}

/// Keyboard When Apps Opens (Noah, 2026-12-21: "can we make the keyboard envoke on app button press a toggle?", and
/// 2026-12-22: off by default): on, the Apps button opens its list ready to search, with the keyboard up (issue #447,
/// PR #454); off, the list opens without it, whole, and the search box brings it up when tapped. With a hardware
/// keyboard attached none is drawn, so nothing is covered: its keys search at once either way (#454's wish). This
/// device's own, read as the list opens, never sent.
///
/// Pure, checked in Tests/checks/hardware-keyboard.
enum AppsKeyboard {
    static let key = "Sill.appsKeyboard"
    static let defaultOn = false

    /// The switch as UserDefaults holds it: the panel's Bool, or a launch argument's string.
    static func on(stored: Any?) -> Bool {
        stored as? Bool ?? (stored as? String).map { NSString(string: $0).boolValue } ?? defaultOn
    }

    /// Whether the search box of a list that opens now takes the keyboard. `up`: the person's own is, which they raised to
    /// type to the Mac and the list leaves as it is; `attached`: a hardware keyboard is; `searches`: the list has a search
    /// box (a locked Mac's has none).
    static func opensReady(switchOn: Bool, up: Bool, attached: Bool, searches: Bool) -> Bool {
        searches && !up && (switchOn || attached)
    }

    enum Copy {
        static let title = "Keyboard When Apps Opens"
        static let footnote = "Apps opens its list ready to search, with the keyboard up. Off, the keyboard waits until you tap the search box."
    }
}
