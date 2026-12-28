import SwiftUI
import UIKit

// TEST ONLY (Tests/touchrig): stand-ins for what TrackpadView.swift and InputOverlay.swift use from the
// app's other files. HIDKey is the app's own, cut from PortraitStreamScreen.swift by run.sh (with
// KeyModifiers, where the sources keep it there); StreamProtocol's Input.swift and ScrollDirection.swift,
// PointerPresence.swift, TrackpadGestures.swift and KeyChords.swift are compiled in whole where the
// sources have them.

enum Palette {
    static let trackpad = Color(red: 0.06, green: 0.07, blue: 0.08)
    static let muted = Color.gray
}

enum HEVCDisplayView {
    /// Aspect-fit, as the real one draws the video but for the hairline PictureFit gives up (`screenScale`, not asked by
    /// surfaces from before it).
    static func videoRect(in bounds: CGRect, videoSize: CGSize, screenScale: CGFloat? = nil) -> CGRect {
        guard videoSize.width > 0, videoSize.height > 0, bounds.width > 0, bounds.height > 0 else { return .zero }
        let scale = min(bounds.width / videoSize.width, bounds.height / videoSize.height)
        let w = videoSize.width * scale, h = videoSize.height * scale
        return CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }
}

/// The app's EscapeKey (AddMacCard.swift) as InputOverlay.swift asks it since the hardware keyboard's
/// change (docs/hardware-keyboard-plan.md): the rig shows no tour, pairing overlay or Settings panel in
/// any window.
enum EscapeKey {
    static func onScreen(in window: UIWindow?) -> Bool { false }
}

/// The app's FrameClock and FramePace as a flick's coast asks them (docs/frame-pace-plan.md): 60 steps a second, as over a
/// stream of 60 or less and as before them. Surfaces from before never ask.
enum FrameClock { static func steps(in window: UIWindow?) -> Int { 60 } }
enum FramePace { static let least = 80 }

/// The app's StreamClient as the surfaces ask it since Reverse Scrolling (issue #143): the device's switch,
/// read as each scroll begins. Off, as on a fresh install: the rig's verdicts compare the surfaces with
/// those before the switch (`--rev`), whose scrolls go the natural way; with it on, every finger's and
/// pad's scroll would come out the other way, which compare.py does not judge.
enum StreamClient {
    static let reverseScrollOn = false
    /// Hold, Then Drag (#178, PR #292, TouchHold), read as each hold on the picture begins: on, as on a fresh
    /// install since Noah's 2026-11-20, so a hold that moves drags and one lifted in place right-clicks at the
    /// lift; RIG_HOLD=off turns it off, the picture's hold then a right click at once as before it, which H7
    /// holds to the surfaces before (`--rev`). The rig prints which ("RIG hold:", compare.py reads it).
    /// Surfaces from before the switch never ask.
    static var holdThenDragOn: Bool { ProcessInfo.processInfo.environment["RIG_HOLD"] != "off" }
}

#if FIELDS
/// The app's TextFieldKeyboardLink (Keyboard for Text Fields, issue #310), as InputOverlayProxy tells it of the keyboard: the
/// rig has no Mac to say where a tap landed, so nothing comes up or goes by itself.
final class TextFieldKeyboardLink {
    let rule = TextFieldKeyboard()
    let ownKeyboard = false
    init(_ proxy: InputOverlayProxy) {}
    func keyboard(up: Bool, by cause: TextFieldKeyboard.Cause) {}
}
#endif

#if SUGGESTIONS
/// The app's SystemSuggestionsLink (Autocorrect and Suggestions), as InputOverlay.swift asks it: off, as on a fresh install.
final class SystemSuggestionsLink {
    let wanted = SystemSuggestions.Traits.bare
    let empty = false
    init(_ proxy: InputOverlayProxy) {}
    func typed() {}
    func follow() {}
}
#endif
