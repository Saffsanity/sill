import QuartzCore
import UIKit

/// The whole touch controller in the system's Liquid Glass (docs/game-controller-plan.md §10, "The whole controller in glass"): a
/// trial beside today's drawing, for Noah to see and to be measured before he decides. Off unless a Debug build is launched
/// with `-SillTouchPadGlass 1` (TouchPadDebug.glass); iOS 26 and later alone.
///
/// Every control is a piece of glass at its own frame (TouchPadLayout's, nothing moved or resized), a circle or a tab: shapes
/// UIKit's glass has (`cornerConfiguration`). All but the sticks' caps are in one container (UIGlassContainerEffect), which the system
/// draws together. TouchPadView draws the rest over them as ever: the names and marks, the white of a pressed control, the
/// D-pad's cross. The cross and the caps lie on a dish, and one piece of glass does not see another (Apple: "glass can not sample
/// other glass"): the cross stays drawn on its dish; a cap, which floats over its dish and moves, is glass of its own.
/// Not `isInteractive`: that scales and bounces what is touched, and the touches are TouchPadView's.
protocol TouchPadGlassDrawing: UIView {
    /// The pieces for `controls`. Over the picture the clear variant, with the dark under it that Apple asks for so names read over
    /// a bright picture; clear of it, on Sill's dark ground, the regular one.
    func lay(_ controls: [TouchPadLayout.Control], overPicture: Bool)
    /// The sticks' caps, by their control, their centres in the controller's space.
    func move(_ caps: [Int: CGPoint])
    /// The caps' own view: it goes over the white of a touched dish.
    var caps: UIView { get }
}

enum TouchPadGlassMaker {
    /// Nil: today's drawing.
    static func make() -> TouchPadGlassDrawing? {
        guard TouchPadDebug.glass, #available(iOS 26.0, *) else { return nil }
        return TouchPadGlass(frame: .zero)
    }
}

@available(iOS 26.0, *)
private final class TouchPadGlass: UIView, TouchPadGlassDrawing {
    /// The dark under clear glass. Apple's own number, 0.3, left the white names on a pale grey over a white window (202 of 255,
    /// where today's drawing has 158): clear glass lifts what is under it by some 32. With this it is today's grey again.
    private static let dim: CGFloat = 0.48
    private let dims = CAShapeLayer()
    private let pieces: UIVisualEffectView
    let caps = UIView()
    private var laid: [TouchPadLayout.Control] = []
    private var over: Bool?
    private var capViews: [Int: UIVisualEffectView] = [:]

    override init(frame: CGRect) {
        let together = UIGlassContainerEffect()
        // Never one shape of two controls, 8 points apart at the nearest.
        together.spacing = 0
        pieces = UIVisualEffectView(effect: together)
        super.init(frame: frame)
        for view in [self, caps, pieces] {
            view.isUserInteractionEnabled = false
            view.overrideUserInterfaceStyle = .dark
        }
        dims.fillColor = UIColor.black.withAlphaComponent(Self.dim).cgColor
        layer.addSublayer(dims)
        addSubview(pieces)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func lay(_ controls: [TouchPadLayout.Control], overPicture: Bool) {
        guard controls != laid || overPicture != over else { return }
        (laid, over) = (controls, overPicture)
        pieces.contentView.subviews.forEach { $0.removeFromSuperview() }
        caps.subviews.forEach { $0.removeFromSuperview() }
        capViews = [:]
        pieces.frame = bounds
        let dark = CGMutablePath()
        for (i, c) in controls.enumerated() {
            pieces.contentView.addSubview(piece(c.frame, tint: nil))
            let end = min(c.frame.width, c.frame.height) / 2
            dark.addRoundedRect(in: c.frame, cornerWidth: end, cornerHeight: end)
            guard case .stick = c.kind else { continue }
            let r = c.radius * TouchPadLayout.capShare
            let cap = piece(CGRect(x: c.center.x - r, y: c.center.y - r, width: 2 * r, height: 2 * r), tint: UIColor.white.withAlphaComponent(0.3))
            caps.addSubview(cap)
            capViews[i] = cap
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dims.path = overPicture ? dark : nil
        CATransaction.commit()
    }

    func move(_ at: [Int: CGPoint]) {
        for (i, cap) in capViews {
            let place = at[i] ?? laid[i].center
            if cap.center != place { cap.center = place }
        }
    }

    /// Glass at `frame`, its ends round: a circle where that is square.
    private func piece(_ frame: CGRect, tint: UIColor?) -> UIVisualEffectView {
        let glass = UIGlassEffect(style: over == true ? .clear : .regular)
        glass.tintColor = tint
        let view = UIVisualEffectView(effect: glass)
        view.frame = frame
        view.cornerConfiguration = .capsule()
        view.isUserInteractionEnabled = false
        return view
    }
}

#if DEBUG
/// What the trial is measured by (docs/game-controller-plan.md §10, "Measuring it"): while the touch controller shows and Stats for
/// Nerds is on, a line once a minute and whenever the battery's percent or the warmth changes, on the console and in the app's
/// Library/Caches/touch-pad-trial.txt, to be read after a game played off the cable.
enum TouchPadTrial {
    private static var began: TimeInterval?
    private static var said: (at: TimeInterval, battery: Int?, thermal: StatsForNerds.Thermal?)?
    private static var seconds: [(arriving: Int, shown: Int?)] = []

    /// One second's figures (StatsSampler). Main thread.
    static func second(_ f: StatsForNerds.Figures, padShown: Bool) {
        guard padShown, f.arriving > 0 || began != nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let start = began ?? now
        began = start
        seconds.append((f.arriving, f.shown))
        if let said, now - said.at < 60, said.battery == f.battery, said.thermal == f.thermal { return }
        said = (now, f.battery, f.thermal)
        func text(_ n: Int?) -> String { n.map { String($0) } ?? "–" }
        func mean(_ of: [Int]) -> String { of.isEmpty ? "–" : String(of.reduce(0, +) / of.count) }
        let shown = seconds.compactMap(\.shown)
        var line = [TouchPadDebug.glass ? "glass" : "today's", "\(Int(now - start)) s"]
        line.append("arriving \(mean(seconds.map(\.arriving)))")
        line.append("shown \(mean(shown)), the worst second \(text(shown.min()))")
        line.append("dropped in the last minute \(text(f.droppedMinute))")
        if let t = f.toShown { line.append("arriving to shown \(StatsForNerds.number(t.typical)) ms, worst \(StatsForNerds.number(t.worst))") }
        line.append("battery \(text(f.battery))")
        line.append("thermal \(f.thermal?.rawValue ?? "unknown")")
        if f.lowPower == true { line.append("Low Power Mode") }
        say(line.joined(separator: ", "))
        seconds = []
    }

    private static func say(_ line: String) {
        print("touch pad trial: \(line)")
        guard let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let file = folder.appendingPathComponent("touch-pad-trial.txt"), data = Data("\(Date().formatted(.iso8601)) \(line)\n".utf8)
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: file)
        }
    }
}
#endif
