import Foundation
import StreamProtocol

/// What the session tells Keyboard for Text Fields (`StreamClient.onTextField`).
enum TextFieldEvent {
    /// The Mac's kind 64.
    case focus(TextFocus)
    /// The person clicked on the Mac.
    case click
    /// The person pressed Spotlight here, which opens or closes it on the Mac (KeyChord.spotlight).
    case spotlight
}

/// Keyboard for Text Fields on the stream screen (TextFieldKeyboard has the rule): the InputOverlayProxy's, so one per
/// stream screen, outliving a rotation. It hears the session through `took`, the keyboard's own changes from the proxy, and
/// brings the keyboard up and puts it away through it, the way the Keyboard button does. Main thread.
final class TextFieldKeyboardLink {
    private unowned let proxy: InputOverlayProxy
    private(set) var rule = TextFieldKeyboard()
    /// Full Screen has the controls hidden, and the keyboard with them (StreamScreen).
    var fullScreen = false
    private var due: DispatchWorkItem?

    init(_ proxy: InputOverlayProxy) { self.proxy = proxy }

    private var situation: TextFieldKeyboard.Situation {
        .init(switchOn: StreamClient.textFieldKeyboardOn, hardwareKeyboard: proxy.policy.attached,
              open: !proxy.policy.takers.isEmpty, fullScreen: fullScreen)
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    func took(_ event: TextFieldEvent) {
        switch event {
        case .focus(let focus): act(rule.heard(inField: focus.editable, tap: focus.tap == true, at: Self.now, situation))
        case .click: rule.click()
        case .spotlight: act(rule.spotlight(situation))
        }
        wait()
    }

    /// The person's keyboard as it is now (the proxy, after each change of it).
    func keyboard(up: Bool, by cause: TextFieldKeyboard.Cause) {
        rule.keyboard(up: up, by: cause)
        wait()
    }

    private func act(_ step: TextFieldKeyboard.Step?) {
        guard let step else { return }
        #if DEBUG
        print("text field: the keyboard " + (step == .raise ? "comes up" : "goes away") + " by itself")
        #endif
        proxy.byItself(up: step == .raise)
    }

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

// MARK: - The session's side (kind 64)

extension StreamClient {
    /// This device's switch (`TextFieldKeyboard`): on unless turned off, never sent as such.
    static var textFieldKeyboardOn: Bool { TextFieldKeyboard.on(stored: UserDefaults.standard.object(forKey: TextFieldKeyboard.key)) }

    /// The Mac's window list came: whether it says where taps land.
    func hostTextFocusChanged(_ said: Int?) {
        if hostTextFocus != said { hostTextFocus = said }
        updateTextFocusAsk()
    }

    /// Tells the Mac to stop looking at its text fields while the switch is off, and to go on once it is on again
    /// (TextFieldKeyboard.ask): at each window list, at the switch, after a move. Main thread.
    func updateTextFocusAsk() {
        let step = TextFieldKeyboard.ask(hostSays: TextFocus.hostSays(hostTextFocus), switchOn: Self.textFieldKeyboardOn,
                                         stopped: textFocusStopped)
        textFocusStopped = step.stopped
        guard let ask = step.send else { return }
        send(.textFocus, payload: Wire.encode(TextFocusAsk(stop: ask == .stop)))
        #if DEBUG
        print("text field: told the Mac to " + (ask == .stop ? "stop looking" : "look again"))
        #endif
    }

    /// A kind 64, on the network queue: for the stream screen's keyboard.
    func receiveTextFocus(_ data: Data) {
        guard let focus = Wire.decode(TextFocus.self, from: data) else { return }
        let from = connection
        DispatchQueue.main.async { [weak self] in
            // Nothing a replaced connection said describes this one's Mac.
            guard let self, self.connection === from else { return }
            self.onTextField?(.focus(focus))
        }
    }

    /// Input on its way to the Mac: a click of the person's, or Spotlight's ⌘Space, for a Mac that says kind 64.
    func textFieldInput(_ event: InputEvent) {
        guard TextFocus.hostSays(hostTextFocus) else { return }
        if case .pointer(.leftUp, _, _) = event {
            onTextField?(.click)
        } else if event == KeyChord.spotlight[1] {
            // A turn later, once the chord's keys are up again: bringing the keyboard up takes iOS a moment, and a Space
            // still down on the Mac meanwhile would repeat there.
            DispatchQueue.main.async { [weak self] in self?.onTextField?(.spotlight) }
        }
    }
}
