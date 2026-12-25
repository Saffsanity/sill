import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// A page's way back by a swipe in from the leading edge, as in a navigation (Settings' menus, docs/settings-pane-plan.md,
/// "Menus"). A pan on the window, beside every other recognizer: it holds none back and cancels no touch, so a drag on
/// the rows still scrolls them. `SettingsBackDrag` says which stroke it is; the page then comes with the finger (`moved`,
/// SettingsPager), as full screen's controls do, and at the lift goes back or to its place (`settle`). Once it is a swipe
/// the stroke is nothing else: a row's press or the rows' scroll that began with it ends there. Right to left, the edges
/// swap. Listening only while a page shows (`active`); off the window as the pane goes. Full screen's own swipe in
/// (RevealEdgePan) listens only while the controls are hidden, which they never are under Settings.
struct SettingsBackSwipe: UIViewRepresentable {
    let active: Bool
    /// How far the page has come with the finger, 0…1 of the width.
    let moved: (Double) -> Void
    /// Let go too soon: the page goes back to its place.
    let settle: () -> Void
    let back: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.coordinator = context.coordinator
        return anchor
    }
    func updateUIView(_ anchor: Anchor, context: Context) {
        context.coordinator.active = active
        context.coordinator.moved = moved
        context.coordinator.settle = settle
        context.coordinator.back = back
    }
    static func dismantleUIView(_ anchor: Anchor, coordinator: Coordinator) { coordinator.detach() }

    /// A zero-size view that puts the pan on its window as it joins one.
    final class Anchor: UIView {
        weak var coordinator: Coordinator?
        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }
        required init?(coder: NSCoder) { fatalError("not used") }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.attach(to: window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var active = false
        var moved: (Double) -> Void = { _ in }
        var settle: () -> Void = {}
        var back: () -> Void = {}
        private var pan: SettingsBackPan?

        func attach(to window: UIWindow?) {
            detach()
            guard let window else { return }
            let pan = SettingsBackPan(target: self, action: #selector(panned(_:)))
            pan.maximumNumberOfTouches = 1
            pan.cancelsTouchesInView = false
            pan.delaysTouchesBegan = false
            pan.delaysTouchesEnded = false
            pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            pan.delegate = self
            window.addGestureRecognizer(pan)
            self.pan = pan
        }

        func detach() {
            if let pan { pan.view?.removeGestureRecognizer(pan) }
            pan = nil
        }

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard active, let pan = g as? SettingsBackPan, let view = pan.view else { return false }
            // A sheet over the pane (the thank-you page, the pickers) shares its window: a stroke there is the sheet's.
            let sheet = (view as? UIWindow)?.rootViewController?.presentedViewController != nil
            #if DEBUG
            print("settings: a swipe back \(sheet ? "refused, a sheet is up" : pan.drag.begins ? "begins" : "refused"): \(pan.drag.numbers)")
            #endif
            return !sheet && pan.drag.begins
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        @objc private func panned(_ pan: SettingsBackPan) {
            guard active, let view = pan.view else { return }
            let sign = pan.edge.sign
            let travel = Double(pan.translation(in: view).x * sign), width = Double(view.bounds.width)
            switch pan.state {
            case .began:
                takeStroke(from: pan, in: view)
                moved(SettingsBackDrag.drawn(travel: travel, width: width))
            case .changed:
                moved(SettingsBackDrag.drawn(travel: travel, width: width))
            case .ended:
                let velocity = Double(pan.velocity(in: view).x * sign)
                let goes = SettingsBackDrag.goesBack(travel: travel, velocity: velocity, width: width)
                #if DEBUG
                print("settings: the swipe back lifted at \(Int(travel)) pt of \(Int(width)), \(Int(velocity)) pt/s: \(goes ? "back" : "stays")")
                #endif
                if goes { back() } else { settle() }
            case .cancelled, .failed:
                settle()
            default:
                break
            }
        }

        /// The stroke is the swipe's from here: whatever under the finger had begun to follow it (a row's press, which would
        /// act at the lift, the rows' scroll) is cancelled, by UIKit's own way of cancelling one, turning it off and on.
        private func takeStroke(from pan: SettingsBackPan, in window: UIView) {
            var under = window.hitTest(pan.landing, with: nil)
            while let view = under, view !== window {
                for other in view.gestureRecognizers ?? [] where other.isEnabled && other.numberOfTouches > 0 {
                    other.isEnabled = false
                    other.isEnabled = true
                }
                under = view.superview
            }
        }
    }
}

/// The swipe back's pan: it tells `SettingsBackDrag` where the finger landed and every place it was at since, in the window's
/// space, before UIKit decides whether the pan begins, and gives up a stroke that is something else at once, so one that begins
/// further in is heard at its landing alone.
final class SettingsBackPan: UIPanGestureRecognizer {
    private(set) var drag = SettingsBackDrag()
    /// Where the finger landed, in the window.
    private(set) var landing = CGPoint.zero
    private weak var finger: UITouch?

    /// The leading edge, whichever way the language reads: x measured from it, a move toward the trailing one positive.
    var edge: (x: (CGFloat) -> Double, sign: CGFloat, inset: CGFloat) {
        guard let view else { return (x: { Double($0) }, sign: 1, inset: 0) }
        let rtl = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let width = view.bounds.width
        return (x: { Double(rtl ? width - $0 : $0) }, sign: rtl ? -1 : 1,
                inset: rtl ? view.safeAreaInsets.right : view.safeAreaInsets.left)
    }

    // Each calls super first but `touchesMoved`, where the pan may begin in super's own turn: the rule has the place by then.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard state == .possible, let view, let touch = touches.first else { return }
        if finger != nil {
            if !drag.another() { state = .failed }
            return
        }
        finger = touch
        landing = touch.location(in: view)
        let down = (event.allTouches ?? touches).filter { $0.phase != .ended && $0.phase != .cancelled }
        if !drag.landed(x: edge.x(landing.x), y: Double(landing.y), inset: Double(edge.inset), alone: down.count == 1) { state = .failed }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible, let finger, touches.contains(finger), let view {
            for sample in event.coalescedTouches(for: finger) ?? [finger] {
                let at = sample.location(in: view)
                if !drag.moved(x: edge.x(at.x), y: Double(at.y)) { state = .failed; break }
            }
        }
        super.touchesMoved(touches, with: event)
    }

    override func reset() {
        super.reset()
        drag = SettingsBackDrag()
        finger = nil
    }
}
