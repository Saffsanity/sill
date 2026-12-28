import CoreGraphics
import StreamProtocol

/// One look at what has the Mac's keyboard (TextFocusReader): roles and flags alone, never a value, a title, a selection
/// or an app's name. `click`'s three answers are about the click being judged, none otherwise.
struct TextFocusLook: Equatable, Sendable {
    /// The element with the keyboard, as Accessibility describes it. `frame` in global points, top-left origin.
    struct Element: Equatable, Sendable {
        var role: String?
        var subrole: String?
        var valueSettable = false
        var frame: CGRect?
    }

    enum Focus: Equatable, Sendable {
        case element(Element)
        /// The app answers and names no element: nothing has the cursor, or the app says nothing of its contents (one
        /// that draws its own, a page whose accessibility has not woken yet).
        case unnamed
        /// No answer in time (an app that hangs): nothing is known, so nothing changes.
        case noAnswer
    }

    /// What the click landed on.
    enum Under: Equatable, Sendable {
        /// The element with the keyboard, or the text inside it.
        case field
        /// A button or another control, whatever field lies around or under it (a search field's own ×, a combo box's
        /// arrow, a toolbar over a text).
        case control
        case other
        /// The app did not say.
        case unknown
    }

    var focus: Focus = .unnamed
    /// The app in front is a terminal (TextFocusPolicy.terminals).
    var terminal = false
    /// Some app keeps what is typed from every other one, as a password field does.
    var secureInput = false
    var under: Under = .unknown
    /// The Mac shows its text cursor (the I-beam) where the pointer is.
    var textCursor = false
    /// For the log alone (TextFocusWhy), and nothing is decided by them: macOS's answer where nothing was named, whether the
    /// app in front had named something all the same, and why no app was asked.
    var answer: Int32?
    var appNamedOne = false
    var notAsked: TextFocusWhy.NotAsked?

    /// What the kind of place is told from (TextPlacePolicy): read only while a device asks for it, nil otherwise.
    struct Details: Equatable, Sendable {
        /// The bundle identifier of the app the element is in: the one in front, or Spotlight over it.
        var app: String?
        /// The app says where its cursor is, so what stands before it can be read.
        var caretReadable = false
        /// The field holds no character.
        var empty = false
        /// The element is part of a page.
        var inPage = false
    }
    var details: Details?
}

/// Accessibility's text-entry rules, without AppKit or AX, so the wire decision is checked alone.
enum TextFocusPolicy {
    /// Whether an element takes text. What Accessibility says of each kind of field was read on macOS 27.3 (AppKit's own
    /// fields and WebKit's; docs/steps/2026-12-21-text-focus.md): a field that takes text says its value can be set, a
    /// read-only or a disabled one of AppKit's and a read-only one of a page's that it cannot; the page of a message being
    /// written (an editable body, design mode) is a web area whose value can be set. `axEditable` is for an app that says
    /// more: none of those do.
    static func focused(role: String?, subrole: String?, valueSettable: Bool,
                        axEditable: Bool? = nil, belongsToSource: Bool = true) -> TextFocus {
        guard belongsToSource else { return TextFocus(editable: false) }
        let secure = subrole == "AXSecureTextField"
        let textRole = textRoles.contains(role ?? "")
        // A text role still has to take text: a read-only field (an aria-readonly input, a read-only
        // NSTextView) keeps its role but says AXEditable false or that its value cannot be set.
        let takesText = axEditable != false && (valueSettable || axEditable == true)
        let editable = takesText && (secure || textRole || subrole == "AXSearchField" || (role == "AXWebArea" && valueSettable)
                                     || (valueSettable && axEditable == true))
        return TextFocus(editable: editable, secure: secure)
    }

    private static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]

    /// Terminals: what is typed in their window goes to the shell, though Terminal's text says its value cannot be set
    /// (AXTextArea, as a read-only text's) and some of the others say nothing of it at all. Its text is a password's while the
    /// terminal keeps what is typed from every other app, as several do at a password's prompt.
    static let terminals: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty",
        "com.github.wez.wezterm", "dev.warp.Warp-Stable", "co.zeit.hyper",
    ]

    static func takesTextFocus(_ hello: Hello) -> Bool { (hello.textFocus ?? 0) >= TextFocus.generation }

    /// What a look says of the cursor, for every device; nil when it says nothing (no answer in time). `assumed`: the app
    /// says nothing of its contents and the last click in it was on text (TextFocusTracker).
    static func state(_ look: TextFocusLook, assumed: Bool) -> TextFocus? {
        switch look.focus {
        case .noAnswer:
            return nil
        case .unnamed:
            let takes = assumed || look.terminal
            return TextFocus(editable: takes, secure: takes && look.secureInput)
        case .element(let e):
            if look.terminal, e.role == "AXTextArea" { return TextFocus(editable: true, secure: look.secureInput) }
            return focused(role: e.role, subrole: e.subrole, valueSettable: e.valueSettable)
        }
    }

    // MARK: A click in a field

    /// When a click is looked at, in seconds after it: an app puts the cursor in a field at the click, a slow one or a
    /// page whose accessibility wakes at the first question a moment later. The last look decides.
    static let looks: [Double] = [0.08, 0.16, 0.3, 0.5, 0.8, 1.2, 1.7]
    /// How far outside a field's frame a click still counts, in points: a finger's, and the padding pages draw around one.
    static let slop: CGFloat = 12
    /// A frame smaller than this is no field one sees: the hidden text area through which code editors and documents drawn
    /// by a page take their typing.
    static let least = CGSize(width: 24, height: 10)

    enum Tap: Equatable {
        /// The click put the cursor in this field, or was made in the one that has it.
        case inField(TextFocus)
        /// Not so far: look again.
        case wait
        case no
    }

    /// Whether the click at `click` was in the field that has the cursor. `last`: no look comes after this one. A click
    /// anywhere else is `no`, whatever field an app moves the cursor to meanwhile: that is the app's doing.
    static func tap(_ look: TextFocusLook, at click: CGPoint, last: Bool) -> Tap {
        let notYet: Tap = last ? .no : .wait
        switch look.focus {
        case .noAnswer:
            return notYet
        case .unnamed:
            // Only its text cursor speaks for an app that says nothing of its contents, and only once it had its time to.
            guard look.textCursor, last || look.terminal else { return notYet }
            return .inField(TextFocus(editable: true, secure: look.secureInput))
        case .element(let e):
            guard let focus = state(look, assumed: false), focus.editable, lands(look, e, at: click) else { return notYet }
            return .inField(focus)
        }
    }

    /// For the log, a click on text that brought up no keyboard: what has the cursor says it takes none (a page being read,
    /// a read-only text; or a field that Sill does not know as one, whose app can then be told from its line). Its role
    /// alone; nil for any other click.
    static func missed(_ look: TextFocusLook) -> String? {
        guard look.textCursor, case .element(let e) = look.focus, state(look, assumed: false)?.editable != true else { return nil }
        return TextFocusWhy.said(e.role)
    }

    /// Whether `click` was in `e`, the field with the cursor: by what Accessibility says is under it, else by the field's
    /// frame, a large text's only with the text cursor there (a toolbar can lie over it), and by the text cursor alone
    /// where the field is a hidden one.
    private static func lands(_ look: TextFocusLook, _ e: TextFocusLook.Element, at click: CGPoint) -> Bool {
        switch look.under {
        case .field: return true
        case .control: return false
        case .other, .unknown: break
        }
        guard let frame = e.frame, frame.width >= least.width, frame.height >= least.height else { return look.textCursor }
        guard frame.insetBy(dx: -slop, dy: -slop).contains(click) else { return false }
        return look.textCursor || (e.role != "AXTextArea" && e.role != "AXWebArea")
    }

    /// Controls: a click on one is never a click in the field around or under it.
    private static let controls: Set<String> = [
        "AXButton", "AXMenuButton", "AXPopUpButton", "AXCheckBox", "AXRadioButton", "AXDisclosureTriangle", "AXSlider",
        "AXIncrementor", "AXIncrementorArrow", "AXScrollBar", "AXValueIndicator", "AXMenuItem", "AXMenuBarItem",
    ]

    /// What the element under a click is; `isField` when it is the one with the keyboard or inside it. A link is a
    /// control but in a text being written, where it is part of the text.
    static func under(role: String?, isField: Bool) -> TextFocusLook.Under {
        guard let role else { return isField ? .field : .unknown }
        if controls.contains(role) { return .control }
        if isField { return .field }
        return role == "AXLink" ? .control : .other
    }
}

/// The clicks a device makes, from its input as it goes to the Mac: the left button down and up again near where it went
/// down. A drag (a window moved, text marked) and the right button are none.
struct TextFocusClicks<Device: Hashable> {
    /// How far apart the two may be, in the Mac's points: a Pencil's or a mouse's hand is not still.
    static var slop: CGFloat { 16 }
    private var down: [Device: CGPoint] = [:]

    /// `at`: where the event lands on the Mac. The place of a click just made, else nil.
    mutating func took(_ event: InputEvent, at place: CGPoint, by device: Device) -> CGPoint? {
        guard case .pointer(let action, _, _) = event else { return nil }
        switch action {
        case .leftDown:
            down[device] = place
            return nil
        case .leftUp:
            guard let from = down.removeValue(forKey: device), hypot(place.x - from.x, place.y - from.y) <= Self.slop else { return nil }
            return from
        case .move:
            return nil
        case .rightDown, .rightUp:
            down[device] = nil
            return nil
        }
    }

    mutating func left(_ device: Device) { down[device] = nil }
}

/// What the devices are told, look by look (TextFocusWatcher makes the looks): the state once it settled, and to a device
/// whose click was in a field, that it was. Pure: times are the caller's monotonic seconds.
struct TextFocusTracker<Device: Hashable> {
    enum Send: Equatable {
        /// To every device that takes it.
        case state(TextFocus)
        /// To the device that clicked.
        case tap(TextFocus, Device)
    }

    private struct Click {
        let place: CGPoint
        let device: Device
        let at: Double
        var looked = 0
    }

    /// What the devices were last told.
    private(set) var current = TextFocus(editable: false)
    /// A person's own word on apps, for the kind of place (TextPlacePolicy).
    var lists = TextPlacePolicy.Lists()
    /// The last look ended a click on text that says it takes none (TextFocusPolicy.missed), for the log.
    private(set) var missed: String?
    /// Why the devices were told what they last were (`current`, or the last look's tap); nil before the first word.
    private(set) var why: TextFocusWhy?
    /// Looks since then that had no answer in time.
    private var unanswered = 0
    private var debounce = TextFocusDebouncer()
    /// The newest click, while it is being judged.
    private var click: Click?
    /// The app that says nothing of its contents and whose text was clicked last: the cursor is taken to be there until a
    /// click elsewhere in it, or another app in front.
    private var assumed: Int32?

    /// Where the click being judged was, for the next look.
    var judging: CGPoint? { click?.place }

    /// A click of a device's went to the Mac.
    mutating func clicked(at place: CGPoint, by device: Device, at now: Double) {
        click = Click(place: place, device: device, at: now)
    }

    mutating func left(_ device: Device) { if click?.device == device { click = nil } }

    /// A look at `app` (the one in front), begun at `now`, came back; what goes to whom, in order. `of`: the click it was
    /// made for, as `judging` was then: a newer click is judged by its own looks, and none before the first is due (the
    /// app has not had the click yet).
    mutating func took(_ look: TextFocusLook, app: Int32?, of place: CGPoint?, at now: Double) -> [Send] {
        missed = nil
        if look.focus == .noAnswer { unanswered += 1 }
        if app != assumed { assumed = nil }
        if case .element = look.focus { assumed = nil }
        if let c = click, c.place == place, now - c.at >= TextFocusPolicy.looks[0] - 0.001 {
            // An app known to say nothing will say no more at a later look.
            let last = assumed != nil || now - c.at >= TextFocusPolicy.looks[TextFocusPolicy.looks.count - 1] - 0.001
            switch TextFocusPolicy.tap(look, at: c.place, last: last) {
            case .inField(let found):
                click = nil
                let focus = TextPlacePolicy.placed(found, look, lists)
                if look.focus == .unnamed, !look.terminal { assumed = app }
                // The click settled it: every device is told at once, and this one that it was its own.
                let news = debounce.settle(focus)
                current = focus
                say(TextFocusWhy(look, assumed: assumed != nil, tapped: true, unanswered: unanswered))
                return [.tap(focus, c.device)] + (news ? [.state(focus)] : [])
            case .wait:
                click?.looked = TextFocusPolicy.looks.firstIndex { $0 > now - c.at + 0.001 } ?? TextFocusPolicy.looks.count - 1
            case .no:
                click = nil
                assumed = nil
                missed = TextFocusPolicy.missed(look)
            }
        }
        guard let state = TextFocusPolicy.state(look, assumed: assumed != nil),
              let settled = debounce.sample(TextPlacePolicy.placed(state, look, lists), at: now) else { return [] }
        current = settled
        say(TextFocusWhy(look, assumed: assumed != nil, settled: debounce.held(at: now), unanswered: unanswered))
        return [.state(settled)]
    }

    private mutating func say(_ why: TextFocusWhy?) {
        self.why = why
        unanswered = 0
    }

    /// Seconds to the next look the click or the settling needs; nil when neither does (the poll goes on by itself).
    func next(at now: Double) -> Double? {
        let forClick = click.map { max(0, $0.at + TextFocusPolicy.looks[$0.looked] - now) }
        return [forClick, debounce.remaining(at: now)].compactMap { $0 }.min()
    }

    /// Another source, or nothing to look at any more: what was found is forgotten, and a fresh state settles first.
    mutating func reset() {
        let kept = lists
        self = Self()
        lists = kept
    }
}

/// Monotonic seconds supplied by the caller. A new observation must remain stable for 120 ms.
/// A fresh lifetime sends its baseline once, including false, to clear a device's pre-lock state.
struct TextFocusDebouncer {
    static let delay = 0.120
    private var candidate: TextFocus?
    private var since = 0.0
    private(set) var lastSent: TextFocus?

    mutating func sample(_ value: TextFocus, at now: Double) -> TextFocus? {
        if candidate != value { candidate = value; since = now }
        guard value != lastSent, now - since >= Self.delay else { return nil }
        lastSent = value
        return value
    }

    /// A click settled it, with no wait: whether that is news to the devices.
    mutating func settle(_ value: TextFocus) -> Bool {
        candidate = value
        defer { lastSent = value }
        return value != lastSent
    }

    /// How long the last observation has been so.
    func held(at now: Double) -> Double { now - since }

    func remaining(at now: Double) -> Double? {
        guard candidate != nil, candidate != lastSent else { return nil }
        return max(0, Self.delay - (now - since))
    }
}
