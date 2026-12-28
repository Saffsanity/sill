import StreamProtocol
import SwiftUI

/// What the session tells Keyboard for Text Fields (`StreamClient.onTextField`).
enum TextFieldEvent {
    /// The Mac's kind 64.
    case focus(TextFocus)
    /// The person clicked on the Mac, at a fraction of the picture (nil where it is not known).
    case click(CGPoint?)
    /// The person pressed Spotlight here, which opens or closes it on the Mac (KeyChord.spotlight).
    case spotlight
    /// The Mac's window list, or none: whether it says the kind of place (SystemSuggestions), and its last word on it.
    case mac(saysPlaces: Bool, focus: TextFocus?)
    /// Autocorrect and Suggestions was turned on or off.
    case suggestionsSwitched
    /// The Mac found something else before its cursor than this device typed, and replaced nothing (kind 56, `checkedDropped`).
    case refused
}

/// Keyboard for Text Fields on the stream screen (TextFieldKeyboard has the rule): the InputOverlayProxy's, so one per
/// stream screen, outliving a rotation. It hears the session through `took`, the keyboard's own changes from the proxy, and
/// brings the keyboard up and puts it away through it, the way the Keyboard button does. Main thread.
final class TextFieldKeyboardLink: ObservableObject {
    /// How far down the picture's pane the field last tapped is, in points, while the cursor is in it or the keyboard up
    /// (TextFieldLift).
    @Published private(set) var tapped: Double?
    /// Where the app's window begins on the screen, as of the last click (an iPad's window beside another): the keyboard's
    /// frame is the screen's.
    private(set) var window = CGPoint.zero
    private var clicked: Double?
    private unowned let proxy: InputOverlayProxy
    private(set) var rule = TextFieldKeyboard()
    /// Full Screen has the controls hidden, and the keyboard with them (StreamScreen).
    var fullScreen = false
    /// Laptop Keyboard is the keyboard here (LaptopKeyboardPlace).
    var ownKeyboard = false
    /// The cursor may be anywhere on the Mac now: a click, Spotlight, or it left the text fields (Swipe to Type's last word is over).
    var caretMoved: () -> Void = {}
    /// Something done on this device may have moved it, told before it goes to the Mac (StreamClient.onCaretMayMove; Word Suggestions).
    var personMoves: () -> Void = {}
    /// The Mac replaced nothing (Word Suggestions).
    var refused: () -> Void = {}
    private var due: DispatchWorkItem?

    init(_ proxy: InputOverlayProxy) { self.proxy = proxy }

    private var situation: TextFieldKeyboard.Situation {
        .init(switchOn: StreamClient.textFieldKeyboardOn, hardwareKeyboard: proxy.policy.attached,
              open: !proxy.policy.takers.isEmpty, fullScreen: fullScreen, ownKeyboard: ownKeyboard)
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    func took(_ event: TextFieldEvent) {
        switch event {
        case .mac(let says, let focus): proxy.suggestions.mac(says: says, focus: focus)
        case .suggestionsSwitched: proxy.suggestions.follow()
        case .refused: refused()
        case .focus(let said):
            // The keyboard's traits first, so one that comes up now comes up right.
            proxy.suggestions.took(said)
            // What Swipe to Type and Word Suggestions know of the word is over with the field.
            if !said.editable || said.secure { caretMoved() }
            // With this switch off the Mac may look all the same, for the suggestions: a tap brings nothing up and moves nothing.
            let focus = StreamClient.textFieldKeyboardOn ? said : said.state
            if focus.tap == true { tapped = clicked } else if !focus.editable, !rule.up { tapped = nil }
            act(rule.heard(inField: focus.editable, tap: focus.tap == true, at: Self.now, situation))
        case .click(let place):
            personMoves()       // a Pencil's and Native Touch's come this way alone
            caretMoved()
            clicked = place.flatMap(down)
            rule.click()
        case .spotlight:
            caretMoved()
            act(rule.spotlight(situation))
        }
        wait()
    }

    /// How far down the pane a fraction of the picture is drawn now (the input view fills the pane, and the picture may be
    /// zoomed in it).
    private func down(_ place: CGPoint) -> Double? {
        guard let view = proxy.view else { return nil }
        let picture = HEVCDisplayView.videoRect(in: view.bounds, videoSize: view.videoSize, screenScale: view.window?.screen.scale)
        guard !picture.isEmpty else { return nil }
        window = view.window.map { $0.convert(CGPoint.zero, to: $0.screen.coordinateSpace) } ?? .zero
        let at = CGPoint(x: picture.minX + place.x * picture.width, y: picture.minY + place.y * picture.height)
        return Double(view.zoom.zoomedPoint(at, in: view.bounds.size).y)
    }

    /// The person's keyboard as it is now (the proxy, after each change of it).
    func keyboard(up: Bool, by cause: TextFieldKeyboard.Cause) {
        rule.keyboard(up: up, by: cause)
        if !up, cause != .aside, tapped != nil {
            // A turn later: the keyboard can go as SwiftUI takes the layout down.
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.rule.up, !self.rule.inField else { return }
                self.tapped = nil
            }
        }
        wait()
    }

    private func act(_ step: TextFieldKeyboard.Step?) {
        guard let step else { return }
        #if DEBUG
        print("text field: the keyboard " + (step == .raise ? "comes up" : "goes away") + " by itself")
        #endif
        proxy.byItself(up: step == .raise)
    }

    #if DEBUG
    /// `-SillTextField '<event>@<s>[;…]'` (ContentView's contract): what a Mac and a hand would do, s seconds in, with
    /// neither: `tap` and `tap-low` (a tap in a text field in the middle or at the foot of the picture), `field` and
    /// `leave` (the cursor comes to one, or leaves it, by itself), `place-text`, `place-search`, `place-code`, `place-closed`
    /// and `place-password` (a tap in that kind of place), `spotlight` (its button) and `button` (the Keyboard button). In the
    /// harness's mock and in a session.
    func runLaunchArgument() {
        for part in (UserDefaults.standard.string(forKey: "SillTextField") ?? "").split(separator: ";") {
            let words = part.split(separator: "@")
            guard words.count == 2, let at = Double(words[1]), at >= 0 else { continue }
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
                guard let self else { return }
                print("text field: -SillTextField \(words[0]) at \(words[1]) s")
                switch words[0] {
                case "tap": self.took(.click(CGPoint(x: 0.5, y: 0.5))); self.took(.focus(TextFocus(editable: true, tap: true)))
                case "tap-low": self.took(.click(CGPoint(x: 0.5, y: 0.94))); self.took(.focus(TextFocus(editable: true, tap: true)))
                case "field": self.took(.focus(TextFocus(editable: true)))
                case "place-text": self.took(.focus(TextFocus(editable: true, tap: true, place: TextPlace.text)))
                case "place-search": self.took(.focus(TextFocus(editable: true, tap: true, place: TextPlace.search)))
                case "place-code": self.took(.focus(TextFocus(editable: true, tap: true, place: TextPlace.code)))
                case "place-closed": self.took(.focus(TextFocus(editable: true, tap: true, place: TextPlace.closed)))
                case "place-password": self.took(.focus(TextFocus(editable: true, secure: true, tap: true)))
                case "leave": self.took(.focus(TextFocus(editable: false)))
                case "spotlight": self.took(.spotlight)
                case "button": self.proxy.toggleKeyboard()
                default: break
                }
            }
        }
    }
    #endif

    /// Looks again when the rule's wait is over.
    private func wait() {
        due?.cancel()
        due = nil
        guard let at = rule.leavesAt else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.due = nil
            self.act(self.rule.due(at: Self.now, self.situation))
        }
        due = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, at - Self.now), execute: work)
    }
}

// MARK: - The field in view

/// On a screen on its side, the picture (and the input view over it) moved up so the field just tapped shows over the
/// keyboard (TextFieldLift), with the keyboard's own motion. It alone watches the keyboard's frame, so nothing else of the
/// stream screen is drawn again.
struct TextFieldInView: ViewModifier {
    @ObservedObject var link: TextFieldKeyboardLink
    @ObservedObject private var keyboard = KeyboardFrameMonitor.shared
    /// The pane on the screen: the moved picture's place without the move.
    @State private var pane = CGRect.zero
    /// How far this pane is moved, for the views in it that take touches: they moved up with it, and take none in the rows
    /// that left the pane (TextFieldLift.takesTouch).
    @State private var moved = TextFieldLift.Moved()

    init(_ link: TextFieldKeyboardLink) { self.link = link }

    private var lift: Double {
        TextFieldLift.lift(tapped: link.tapped, pane: pane.offsetBy(dx: link.window.x, dy: link.window.y), keyboard: keyboard.frame)
    }

    func body(content: Content) -> some View {
        content
            .environment(\.movedPane, moved)
            .transformEnvironment(\.trackpadFollow) { $0.pane = moved }
            .offset(y: -lift)
            .animation(.easeOut(duration: 0.25), value: link.tapped)
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { pane = $0 }
            // Where the moved views lie in the model, not where the motion has them: UIKit hit-tests by the first.
            .onChange(of: lift, initial: true) { _, now in moved.up(by: now) }
    }
}

// MARK: - The session's side (kind 64)

extension StreamClient {
    /// This device's switch (`TextFieldKeyboard`): on unless turned off, never sent as such.
    static var textFieldKeyboardOn: Bool { TextFieldKeyboard.on(stored: UserDefaults.standard.object(forKey: TextFieldKeyboard.key)) }
    /// Autocorrect and Suggestions (`SystemSuggestions`), read as it is needed: off unless turned on, never sent as such.
    static var systemSuggestionsOn: Bool { SystemSuggestions.on(stored: UserDefaults.standard.object(forKey: SystemSuggestions.key)) }

    /// The Mac's window list came: whether it says where taps land.
    func hostTextFocusChanged(_ said: Int?) {
        if hostTextFocus != said { hostTextFocus = said }
        updateTextFocusAsk()
    }

    /// Tells the Mac to stop looking at its text fields while the switch is off and neither Swipe to Type nor Word Suggestions
    /// needs word of them, and to go on once one does (TextFieldKeyboard.ask): at each window list, at the switch, after a
    /// move. It looks for Autocorrect and Suggestions too, which also asks for the kind of place, of a Mac that can say it.
    /// Main thread.
    func updateTextFocusAsk() {
        let places = SystemSuggestions.asksPlaces(on: Self.systemSuggestionsOn, listTextFocus: hostTextFocus)
        let step = TextFieldKeyboard.ask(hostSays: TextFocus.hostSays(hostTextFocus), switchOn: Self.textFieldKeyboardOn || swipeAsksTextFocus || places,
                                         stopped: textFocusStopped)
        textFocusStopped = step.stopped
        guard step.send != nil || places != textFocusPlaces else { return }
        textFocusPlaces = places
        textField = TextFocus(editable: false)      // until the Mac says it again
        let ask: TextFieldKeyboard.Ask = step.stopped ? .stop : .on
        send(.textFocus, payload: Wire.encode(TextFocusAsk(stop: ask == .stop, places: places)))
        #if DEBUG
        print("text field: told the Mac to " + (ask == .stop ? "stop looking" : places ? "look, and say the kind of place" : "look again"))
        #endif
    }

    /// A kind 64, on the network queue: for the stream screen's keyboard.
    func receiveTextFocus(_ data: Data) {
        guard let focus = Wire.decode(TextFocus.self, from: data) else { return }
        let from = connection
        DispatchQueue.main.async { [weak self] in
            // Nothing a replaced connection said describes this one's Mac.
            guard let self, self.connection === from else { return }
            self.textField = focus.state
            self.macTextFocus = focus.state
            self.onTextField?(.focus(focus))
        }
    }

    /// Input on its way to the Mac: a click of the person's, or Spotlight's ⌘Space, for a Mac that says kind 64.
    func textFieldInput(_ event: InputEvent) {
        guard TextFocus.hostSays(hostTextFocus) else { return }
        if case .pointer(.leftUp, let x, let y) = event {
            onTextField?(.click(CGPoint(x: x, y: y)))
        } else if event == KeyChord.spotlight[1] {
            // A turn later, once the chord's keys are up again: bringing the keyboard up takes iOS a moment, and a Space
            // still down on the Mac meanwhile would repeat there.
            DispatchQueue.main.async { [weak self] in self?.onTextField?(.spotlight) }
        }
    }
}
