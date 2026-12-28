import SwiftUI
import UIKit

/// The pane of the touch controller's trackpad (docs/game-controller-plan.md §10, "Hidden until touched"): glass that is there
/// while a finger is on the pad, light spreading through it from where that landed and a patch of light following it. Over the
/// picture there is nothing of it at rest; clear of the picture it stands there still. When, is TouchPadTrackpad.Pane's; this
/// draws it, takes no touch and has no clock: one look again at the time the rule names, and none at rest.
///
/// On iOS 26 and later the pane is the system's Liquid Glass in the pad's own shape (`PaneGlass`): UIKit's (UIGlassEffect) takes
/// rounded rectangles alone, SwiftUI's any Shape. The system's own answer to a touch (`Glass.interactive()`) is not used: it
/// answers touches that begin on the glass itself, where at rest there is none and the touches are the trackpad's, and it scales
/// and bounces what is touched. So the light is Sill's, on every iOS, and the glass the system's. Before iOS 26 the pane is drawn
/// too: faint, with a thin pale edge, brightest by the finger.
///
/// Reduce Motion: it comes and goes without the light spreading. Reduce Transparency and Increase Contrast: the system's glass
/// frosts and gets a border by itself; the drawn one is dark and its edge full white.
final class TouchPadPane: UIView {
    private var rule = TouchPadTrackpad.Pane()
    private var shape: TouchPadTrackpad.Shape?
    /// The finger, in this view's space.
    private var finger = CGPoint.zero
    private var again: DispatchWorkItem?
    /// The pane itself: the system's glass, or `drawn`.
    private var glass: PaneModel?
    private var glassView: UIView?
    private let drawn = CALayer()
    private let fill = CAShapeLayer(), edge = CAShapeLayer()
    private let line = CAShapeLayer()
    /// The light in it, cut to its shape: the patch under the finger, the ring that spreads, and by the finger the drawn
    /// pane's edge again, brighter.
    private let light = CALayer()
    private let lightMask = CAShapeLayer()
    private let patch = CAGradientLayer(), ring = CAGradientLayer()
    private let near = CAShapeLayer(), nearMask = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        backgroundColor = .clear
        if #available(iOS 26.0, *), !TouchPadDebug.drawnPane {
            let model = PaneModel()
            let view = UIHostingConfiguration { PaneGlass(model: model) }.margins(.all, 0).makeContentView()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
            addSubview(view)
            (glass, glassView) = (model, view)
        }
        // Cool and pale, never a colour of its own (Noah, 2026-12-25: "the edges are pretty pink, and I was kind of thinking more
        // of like a liquid glass looking type of object").
        let white = UIColor.white, cool = UIColor(red: 0.75, green: 0.88, blue: 1, alpha: 1)
        for (gradient, stops) in [
            (patch, [(white, 0.36, 0), (white, 0.13, 0.45), (white, 0, 1)]),
            (ring, [(white, 0, 0), (white, 0, 0.68), (cool, 0.3, 0.82), (white, 0.62, 0.9), (cool, 0.25, 0.96), (white, 0, 1)]),
            (nearMask, [(white, 1, 0), (white, 0.35, 0.5), (white, 0, 1)])] as [(CAGradientLayer, [(UIColor, CGFloat, Double)])] {
            gradient.type = .radial
            gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
            gradient.endPoint = CGPoint(x: 1, y: 1)
            gradient.colors = stops.map { $0.0.withAlphaComponent($0.1).cgColor }
            gradient.locations = stops.map { NSNumber(value: $0.2) }
        }
        patch.bounds = CGRect(x: 0, y: 0, width: 190, height: 190)
        nearMask.bounds = CGRect(x: 0, y: 0, width: 300, height: 300)
        ring.opacity = 0
        light.mask = lightMask
        light.addSublayer(patch)
        light.addSublayer(ring)
        for stroked in [edge, near, line] {
            stroked.fillColor = nil
            stroked.lineWidth = 1.6
        }
        near.strokeColor = white.cgColor
        if glass == nil {
            // Half of a stroke lies outside its path: not in `light`, whose mask would cut it.
            near.mask = nearMask
            drawn.addSublayer(fill)
            drawn.addSublayer(edge)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// The pad is `shape` now, in the controller's space (nil: there is none); `overPicture`: TouchPadRoom.overPicture.
    func place(_ shape: TouchPadTrackpad.Shape?, overPicture: Bool) {
        guard let shape else {
            again?.cancel()
            pane(false)
            lights(false)
            atRest()
            (again, self.shape, rule) = (nil, nil, TouchPadTrackpad.Pane())
            removeFromSuperview()
            return
        }
        let moved = shape != self.shape, contrast = UIAccessibility.isDarkerSystemColorsEnabled
        self.shape = shape
        if moved {
            frame = shape.bounds
            var toHere = CGAffineTransform(translationX: -frame.minX, y: -frame.minY)
            let path = shape.path.copy(using: &toHere)
            still {
                for part in [fill, edge, near, line, lightMask] { part.path = path }
                for part in [drawn, light, fill, edge, near, line, lightMask] { part.frame = bounds }
                // The light reaches the pad's far end wherever the finger lands.
                let across = 2 * hypot(bounds.width, bounds.height) / 0.9
                ring.bounds = CGRect(x: 0, y: 0, width: across, height: across)
            }
            glassView?.frame = bounds
            glass?.path = path.map { Path($0) }
            glassView?.layoutIfNeeded()
        }
        if glass?.overPicture != overPicture { glass?.overPicture = overPicture }
        let solid = UIAccessibility.isReduceTransparencyEnabled
        still {
            fill.fillColor = (solid ? UIColor(white: 0.12, alpha: 0.85) : UIColor.white.withAlphaComponent(0.08)).cgColor
            edge.strokeColor = UIColor(red: 0.9, green: 0.95, blue: 1, alpha: contrast ? 1 : 0.55).cgColor
            line.strokeColor = UIColor.white.withAlphaComponent(0.7).cgColor
        }
        rule.stands(TouchPadTrackpad.Pane.rest(overPicture: overPicture, contrast: contrast), moved: moved, at: CACurrentMediaTime())
        look(from: nil)
    }

    /// The finger to follow is at `point`, in this view's space.
    func follows(_ point: CGPoint) {
        finger = point
        if light.superlayer != nil { shine(at: point) }
    }

    /// `n` fingers are on the pad now.
    func touched(_ n: Int) {
        let lands = rule.touched(n, at: CACurrentMediaTime())
        look(from: lands ? finger : nil)
    }

    /// Gone with the controller.
    func gone() {
        again?.cancel()
        again = nil
    }

    // MARK: Drawing

    private var showsPane = false, showsLight = false

    /// What the rule says is drawn now, and when to look again. `landed`: light spreads from there.
    private func look(from landed: CGPoint?) {
        guard shape != nil else { return }
        let now = CACurrentMediaTime(), look = rule.look(at: now), lit = look == .lit
        let glints = lit && !showsLight && rule.fingers == 0
        if glints { finger = CGPoint(x: bounds.midX, y: bounds.midY) }
        pane(lit || rule.rest == .pane)
        lights(lit)
        if look == .rest { atRest() }
        if let from = landed ?? (glints ? finger : nil), !UIAccessibility.isReduceMotionEnabled { spread(from: from) }
        again?.cancel()
        again = nil
        guard let next = rule.next(after: now) else { return }
        let work = DispatchWorkItem { [weak self] in self?.look(from: nil) }
        again = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.001, next - now), execute: work)
    }

    private func pane(_ shows: Bool) {
        guard shows != showsPane else { return }
        showsPane = shows
        let seconds = shows ? TouchPadTrackpad.Pane.appear : TouchPadTrackpad.Pane.fade
        if let glass {
            glass.moves += 1
            withAnimation(.easeOut(duration: seconds)) { glass.shows = shows } completion: { glass.moves = max(0, glass.moves - 1) }
        } else {
            fade(drawn, to: shows, seconds)
        }
        if shows { line.removeFromSuperlayer() }
    }

    private func lights(_ shows: Bool) {
        guard shows != showsLight else { return }
        showsLight = shows
        if shows { shine(at: finger) }
        let seconds = shows ? TouchPadTrackpad.Pane.appear : TouchPadTrackpad.Pane.fade
        fade(light, to: shows, seconds)
        if glass == nil { fade(near, to: shows, seconds) }
    }

    /// Nothing moves any more: what does not show is taken away, and over the picture there may be the line alone.
    private func atRest() {
        light.removeFromSuperlayer()
        near.removeFromSuperlayer()
        if !showsPane { drawn.removeFromSuperlayer() }
        // Even where SwiftUI never said that a move of it was over.
        if let glass, glass.moves > 0 { glass.moves = 0 }
        if rule.rest == .line { layer.addSublayer(line) } else { line.removeFromSuperlayer() }
    }

    private func shine(at point: CGPoint) {
        still {
            patch.position = point
            nearMask.position = point
        }
    }

    private func spread(from point: CGPoint) {
        still { ring.position = point }
        run("transform.scale", on: ring, from: 0.04, to: 1, TouchPadTrackpad.Pane.glint, CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.3, 1))
        run("opacity", on: ring, from: 1, to: 0, TouchPadTrackpad.Pane.glint, CAMediaTimingFunction(name: .easeIn))
    }

    private func fade(_ part: CALayer, to shows: Bool, _ seconds: Double) {
        let was = part.superlayer == nil ? 0 : (part.presentation() ?? part).opacity
        if part.superlayer == nil { layer.addSublayer(part) }
        still { part.opacity = shows ? 1 : 0 }
        run("opacity", on: part, from: was, to: shows ? 1 : 0, seconds, CAMediaTimingFunction(name: .easeOut))
    }

    /// Every move of a layer here, at the screen's full rate (docs/full-rate-plan.md): each is over in well under a second.
    private func run(_ key: String, on part: CALayer, from: Float, to: Float, _ seconds: Double, _ curve: CAMediaTimingFunction) {
        let move = CABasicAnimation(keyPath: key)
        (move.fromValue, move.toValue, move.duration, move.timingFunction) = (from, to, seconds, curve)
        move.preferredFrameRateRange = ScreenPace.full
        part.add(move, forKey: key)
    }

    /// Places and colours changed at once, nothing animated of itself.
    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    #if DEBUG
    /// For a photo (`-SillTouchPadDemo 3`, `4`): a finger held in its middle; `spreading`, with the light halfway out from a finger
    /// that landed left of it.
    func pose(spreading: Bool) {
        finger = CGPoint(x: bounds.width * (spreading ? 0.3 : 0.5), y: bounds.midY)
        _ = rule.touched(1, at: CACurrentMediaTime())
        look(from: nil)
        shine(at: finger)
        guard spreading else { return }
        still {
            ring.position = finger
            ring.transform = CATransform3DMakeScale(0.45, 0.45, 1)
            ring.opacity = 0.6
        }
    }
    #endif
}

/// What the pane of glass is, and whether it shows (iOS 26 and later).
private final class PaneModel: ObservableObject {
    /// The pad's shape, in the pane's space.
    @Published var path: Path?
    @Published var overPicture = true
    @Published var shows = false
    /// Its comings and goings under way.
    @Published var moves = 0
}

/// The system's Liquid Glass in the pad's shape. Over the picture the clear variant, Apple's for what lies over photos and video;
/// it stays clear, where the regular one would frost the game and turn light or dark with it. Clear of the picture, on Sill's plain
/// dark ground, the regular one: there is nothing there for a clear one to show. Both never at once.
@available(iOS 26.0, *)
private struct PaneGlass: View {
    @ObservedObject var model: PaneModel

    var body: some View {
        ZStack {
            Color.clear
            if model.shows, let path = model.path {
                Color.clear
                    .glassEffect(model.overPicture ? .clear : .regular, in: PadPath(path: path))
                    .glassEffectTransition(.materialize)
            }
        }
        // It has the screen's full rate while it moves (docs/full-rate-plan.md): a SwiftUI graph of its own has a clock of its own.
        // Not `.runsAtFullRate()`, whose display link would run beside the window's whenever a thumb is on the controller.
        .background(alignment: .top) {
            Color.clear.frame(width: 0, height: 0).background(alignment: .top) { FastClock(runs: model.moves > 0) }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PadPath: Shape {
    let path: Path
    func path(in rect: CGRect) -> Path { path }
}
