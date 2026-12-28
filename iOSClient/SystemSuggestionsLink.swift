import StreamProtocol
import UIKit

/// Autocorrect and Suggestions on the stream screen (SystemSuggestions has the rules): the InputOverlayProxy's, one per
/// stream screen, outliving a rotation. It keeps the Mac's last word on the place that has its keyboard and says what the
/// input view's keyboard is asked for. A keyboard that comes up is asked for right from the start (`wanted`); one on screen
/// changes through KeyboardFrameMonitor, which knows when it may and reads its new height. Main thread.
final class SystemSuggestionsLink {
    private unowned let proxy: InputOverlayProxy
    private var focus: TextFocus?
    /// The Mac's window list says it tells the kind of place.
    private var saysPlaces = false
    /// Something was typed since the Mac last said the field is empty.
    private var typedSince = false
    private var later: DispatchWorkItem?

    init(_ proxy: InputOverlayProxy) { self.proxy = proxy }

    private var place: SystemSuggestions.Place { .of(focus, says: saysPlaces) }

    var wanted: SystemSuggestions.Traits {
        SystemSuggestions.traits(on: StreamClient.systemSuggestionsOn, hardwareKeyboard: proxy.policy.attached, place: place)
    }

    /// Nothing is written in the field, as far as the Mac said and this device typed.
    var empty: Bool { focus?.empty == true && !typedSince }

    /// The Mac's window list, or none, and its last word on the place.
    func mac(says: Bool, focus said: TextFocus?) {
        saysPlaces = says
        focus = said
        follow()
    }

    /// The Mac's kind 64.
    func took(_ said: TextFocus) {
        focus = said
        typedSince = false
        follow()
    }

    func typed() { typedSince = true }

    /// The switch, the place or a hardware keyboard changed: the keyboard follows, at once or in a moment
    /// (SystemSuggestions.wait).
    func follow() {
        later?.cancel()
        later = nil
        guard let view = proxy.view else { return }
        let want = wanted
        let wait = SystemSuggestions.wait(from: view.keyTraits, to: want, place: place)
        guard wait > 0 else {
            KeyboardFrameMonitor.shared.follow(view)
            view.leadChanged()
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self, let view = self.proxy.view else { return }
            self.later = nil
            KeyboardFrameMonitor.shared.follow(view)
        }
        later = work
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }
}
