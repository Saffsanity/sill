import SwiftUI
import UIKit

// Stats for Nerds' microphone meter, in the strip and the panel (docs/stats-plan.md, "The microphone"). MicrophoneMeter hands
// it the levels, MicrophoneLevel.swift has the numbers.

/// The meter: SwiftUI places it, and nothing more; its layers move by themselves.
struct MicrophoneMeterView: UIViewRepresentable {
    /// Bars side by side, one bar with its loudest marked, or the last seconds as a wave. DEBUG `-SillStatsMicLook
    /// bars|bar|wave` for the mockups.
    enum Look: String { case bars, bar, wave }
    static let look: Look = {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillStatsMicLook"), let look = Look(rawValue: raw) { return look }
        #endif
        return .bars
    }()

    let meter: MicrophoneMeter?

    func makeUIView(context: Context) -> MicrophoneMeterLayers {
        let view = MicrophoneMeterLayers(look: Self.look)
        view.meter = meter
        return view
    }

    func updateUIView(_ view: MicrophoneMeterLayers, context: Context) {
        if view.meter !== meter { view.meter = meter }
    }

    static func dismantleUIView(_ view: MicrophoneMeterLayers, coordinator: ()) { view.meter = nil }
}

/// The meter's layers. Each buffer sets them once and Core Animation carries them there over the buffer's own length, in the
/// render server: ten small updates a second, no display link, no timer, no drawing in the app.
final class MicrophoneMeterLayers: UIView, MicrophoneMeterSink {
    private let look: MicrophoneMeterView.Look
    private var levels: [Float] = []
    private var peak = MicrophoneLevel.Peak()
    private var bars: [CALayer] = []
    private let track = CALayer(), fill = CALayer(), mark = CALayer()
    private let wave = CAShapeLayer()
    private let steps = Steps()

    var meter: MicrophoneMeter? {
        didSet {
            guard oldValue !== meter else { return }
            oldValue?.watch(self, false)
            if window != nil { meter?.watch(self, true) }
        }
    }

    init(look: MicrophoneMeterView.Look) {
        self.look = look
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        clipsToBounds = true
        let colour = UIColor(Palette.accent).cgColor
        switch look {
        case .bars: break
        case .bar:
            track.backgroundColor = UIColor(Palette.text).withAlphaComponent(0.15).cgColor
            fill.backgroundColor = colour
            mark.backgroundColor = UIColor(Palette.text).cgColor
            for l in [track, fill, mark] { l.anchorPoint = .zero; l.delegate = steps; layer.addSublayer(l) }
        case .wave:
            wave.fillColor = colour
            layer.addSublayer(wave)
        }
    }

    required init?(coder: NSCoder) { nil }

    /// While the screen runs at its full rate a level goes to its next place at that rate too (ScreenPace); else as Core
    /// Animation moves any layer, at whatever the screen runs.
    private final class Steps: NSObject, CALayerDelegate {
        func action(for layer: CALayer, forKey event: String) -> CAAction? {
            guard ScreenPace.fast, !CATransaction.disableActions(), event == "position" || event == "bounds" else { return nil }
            let step = CABasicAnimation(keyPath: event)     // its length and curve are the transaction's (`place`)
            step.fromValue = (layer.presentation() ?? layer).value(forKey: event)
            step.preferredFrameRateRange = ScreenPace.range()
            return step
        }
    }

    /// On screen and off it: the levels are measured only in between.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        meter?.watch(self, window != nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if look == .bars {
            let count = max(MicrophoneLevel.slices, Int((bounds.width + Self.barGap) / (Self.barWidth + Self.barGap)))
            if count != bars.count {
                bars.forEach { $0.removeFromSuperlayer() }
                bars = (0..<count).map { _ in
                    let bar = CALayer()
                    bar.backgroundColor = UIColor(Palette.accent).cgColor
                    bar.cornerRadius = Self.barWidth / 2
                    bar.delegate = steps
                    layer.addSublayer(bar)
                    return bar
                }
            }
        }
        place(over: 0)
    }

    /// A buffer's levels, `seconds` of sound. Main thread.
    func hear(_ new: [Float], after seconds: Double) {
        levels = MicrophoneLevel.history(levels, adding: new, count: kept)
        peak.hear(new.max() ?? 0, after: seconds)
        place(over: UIAccessibility.isReduceMotionEnabled ? 0 : seconds, slid: new.count)
    }

    static let barWidth: CGFloat = 2.5, barGap: CGFloat = 1.5
    private static let waveStep: CGFloat = 1.5

    /// The levels a look draws; the wave's five more stand past its leading edge while it slides.
    private var kept: Int {
        switch look {
        case .bars: return max(bars.count, MicrophoneLevel.slices)
        case .bar: return MicrophoneLevel.slices
        case .wave: return Int(bounds.width / Self.waveStep) + 1 + MicrophoneLevel.slices
        }
    }

    private func place(over seconds: Double, slid: Int = 0) {
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(seconds <= 0)
        CATransaction.setAnimationDuration(seconds)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
        switch look {
        case .bars:
            let shown = MicrophoneLevel.history(levels, adding: [], count: bars.count)
            for (i, bar) in bars.enumerated() {
                let height = max(Self.barWidth, size.height * CGFloat(shown[i]))
                bar.bounds = CGRect(x: 0, y: 0, width: Self.barWidth, height: height)
                bar.position = CGPoint(x: Self.barWidth / 2 + CGFloat(i) * (Self.barWidth + Self.barGap), y: size.height / 2)
            }
        case .bar:
            let height = min(size.height, 6), y = (size.height - height) / 2
            track.frame = CGRect(x: 0, y: y, width: size.width, height: height)
            fill.frame = CGRect(x: 0, y: y, width: size.width * CGFloat(levels.max() ?? 0), height: height)
            mark.frame = CGRect(x: max(0, size.width * CGFloat(peak.value) - 1.5), y: y - 1, width: 1.5, height: height + 2)
            for l in [track, fill] { l.cornerRadius = height / 2 }
        case .wave:
            // The path stands still in its layer and the layer slides by the buffer's part of it.
            let shown = MicrophoneLevel.history(levels, adding: [], count: kept)
            let path = CGMutablePath()
            func y(_ v: Float, _ side: CGFloat) -> CGFloat { size.height / 2 + side * max(0.5, size.height / 2 * CGFloat(v)) }
            let start = -Self.waveStep * CGFloat(MicrophoneLevel.slices)
            path.move(to: CGPoint(x: start, y: y(shown[0], -1)))
            for (i, v) in shown.enumerated() { path.addLine(to: CGPoint(x: start + CGFloat(i) * Self.waveStep, y: y(v, -1))) }
            for (i, v) in shown.enumerated().reversed() { path.addLine(to: CGPoint(x: start + CGFloat(i) * Self.waveStep, y: y(v, 1))) }
            path.closeSubpath()
            wave.removeAllAnimations()
            CATransaction.setDisableActions(true)
            wave.path = path
            if seconds > 0, slid > 0 {
                let slide = CABasicAnimation(keyPath: "transform.translation.x")
                slide.preferredFrameRateRange = ScreenPace.range()
                slide.fromValue = Self.waveStep * CGFloat(slid)
                slide.toValue = 0
                slide.duration = seconds
                wave.add(slide, forKey: "slide")
            }
        }
        CATransaction.commit()
    }
}
