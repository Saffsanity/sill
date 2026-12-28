import SwiftUI
import UIKit
import StreamProtocol

// The iPhone Duo's cover, closed: Sill's style around the camera (CameraCorner.swift, the rules; Noah, 2026-12-20). The
// stream screen puts it over its layouts and under its panels, in the two closed poses only, and since 2026-12-26 round the
// Dynamic Island of an iPhone that has one, upright and sideways (CameraIsland.swift, the rules).
//
// Efficiency first (Noah: "I want them to run as efficiently as possible"): a moving style is Core Animation layers with
// repeating animations, which the render server runs: at the screen's full rate while that runs at it for something else,
// else at a slower one (CameraCorner.Pace); the app builds them once and touches them again only when the style, the place,
// whether they move or their pace changes. No Canvas, TimelineView, display link or repeating timer. The Mac Battery is drawn once and again only when the Mac's word changes. Animations exist only
// while the stream screen is in front, never with Reduce Motion or in Low Power Mode (then the style is still).

/// The column's style, placed from what iOS reports (DuoPosture.occlusions) over the whole window: nothing at all off
/// the closed poses, or when nothing can be read. On an iPhone with a Dynamic Island, round it, as iOS reports it.
struct CameraCornerLayer: View {
    /// The Mac's battery as its window list says it (`WindowList.macBattery`); nil from a Mac that says nothing.
    let battery: MacBattery?
    /// The stream screen is in front: no Settings, tour or pairing overlay over it.
    let front: Bool
    /// The first-time setup's page (SetupScreen): this style, whatever is stored, over that page's own colour, taking no swipe.
    var preview: CameraCorner.Style? = nil
    /// Measured down from the screen's top (StreamScreen's `cornerEnds`): on its side where the area ends (the bar's
    /// bottom edge; in Full Screen the picture's top beside the camera), upright the bottom of what is beside the column
    /// (the picture's bottom edge; Full Screen's room's), where the style ends. Nil: the box iOS reports; upright the
    /// halo's own area.
    var bottom: CGFloat? = nil
    var freeTo: CGFloat? = nil
    /// Full Screen: nothing is drawn round the camera and a swipe there changes nothing (CameraCorner.placement).
    var fullScreen = false
    /// Round a Dynamic Island: the safe area at the island's edge, the home bar's, and upright how far down the picture starts
    /// (all from the screen's edges).
    var safe: CGFloat = 0
    var foot: CGFloat = 0
    var pictureTop: CGFloat? = nil

    @Environment(\.duoEnvironment) private var duoEnvironment
    @Environment(\.scenePhase) private var scenePhase
    /// The setup is over the stream screen (Set Up Sill Again): its own layer moves, not the one under it.
    @Environment(\.underSetup) private var covered
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(CameraCorner.key) private var storedRaw = CameraCorner.defaultStyle.rawValue
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// A style's name, for a moment after a swipe (CameraCorner.nameSeconds).
    @State private var flashed: String?
    @State private var flashTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geo in
            let posture = DuoPosture.read(geo, duoEnvironment)
            let top = DuoPosture.screen(geo, duoEnvironment).minY
            if let place = CameraCorner.placement(closed: posture.hinge == .closed,
                                                  occlusions: DuoPosture.occlusions(geo, duoEnvironment), screen: geo.size,
                                                  bottom: bottom.map { $0 + top }, freeTo: freeTo.map { $0 + top },
                                                  fullScreen: fullScreen)
                ?? CameraCorner.placement(island: posture.hinge == .unknown ? DuoPosture.island(geo, duoEnvironment) : nil,
                                          screen: geo.size, safe: safe, foot: foot, pictureTop: pictureTop, fullScreen: fullScreen) {
                // Stats for Nerds keeps off the camera itself, its lens and the pill iOS draws over it upright, whatever
                // style shows (docs/stats-plan.md, "Wiring for the drafts"); not the style's whole area, which on its
                // side reaches into the picture's top and pushed the overlay off its corner (photo cover-side-battery).
                ForEach(Array([place.lens, place.pill].compactMap { $0 }.enumerated()), id: \.offset) { _, kept in
                    Color.clear
                        .frame(width: kept.width, height: kept.height)
                        .statsKeepOff()
                        .position(x: kept.midX, y: kept.midY)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                let style = preview ?? CameraCorner.shown(CameraCorner.stored(storedRaw), battery: battery)
                if style != .none {
                    corner(style, place)
                        .frame(width: place.area.width, height: place.area.height)
                        .clipped()
                        .contentShape(SwipeShape(rects: place.swipes))
                        .allowsHitTesting(place.swipes?.isEmpty != true)
                        .gesture(DragGesture(minimumDistance: 10).onEnded { drag in
                            if let by = CameraCorner.swipeStep(dx: drag.translation.width, dy: drag.translation.height) { step(by) }
                        })
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(CameraCorner.Copy.label)
                        .accessibilityValue(CameraCorner.Copy.value(style, battery: battery))
                        .accessibilityAdjustableAction { direction in
                            switch direction {
                            case .increment: step(1)
                            case .decrement: step(-1)
                            @unknown default: break
                            }
                        }
                        .position(x: place.area.midX, y: place.area.midY)
                    // Upright, the words under the pill, over the style (the percent, a swipe's name), where there is room.
                    if let words = place.words {
                        wordsUnder(style)
                            .frame(width: words.width, height: words.height)
                            .statsKeepOff()
                            .position(x: words.midX, y: words.midY)
                            .allowsHitTesting(false)
                    }
                }
            } else if fullScreen, posture.hinge == .closed,
                      let camera = CameraCorner.camera(DuoPosture.occlusions(geo, duoEnvironment),
                                                       screen: CGRect(origin: .zero, size: geo.size)) {
                // Full Screen on the cover draws nothing round the camera, but Stats for Nerds still keeps off the lens
                // itself (iOS shows no pill there): the cover's Full Screen work and the stats merge met here
                // (2026-12-21; the orchestrator's join).
                Color.clear
                    .frame(width: camera.lens.width + 2 * CameraCorner.lensMargin, height: camera.lens.height + 2 * CameraCorner.lensMargin)
                    .statsKeepOff()
                    .position(x: camera.lens.midX, y: camera.lens.midY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea()
        #if DEBUG
        // The harness's `-SillCornerName 1`: the shown style's name as a swipe shows it, held for the photo.
        .onAppear {
            if UserDefaults.standard.bool(forKey: "SillCornerName") {
                flashed = CameraCorner.shown(CameraCorner.stored(storedRaw), battery: battery).name
            }
        }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            let now = ProcessInfo.processInfo.isLowPowerModeEnabled
            Task { @MainActor in lowPower = now }
        }
    }

    @ViewBuilder private func corner(_ style: CameraCorner.Style, _ place: CameraCorner.Placement) -> some View {
        let animates = CameraCorner.animates(style, front: front && (preview != nil || !covered) && scenePhase == .active, reduceMotion: reduceMotion,
                                             lowPower: lowPower)
        ZStack(alignment: .topLeading) {
            if preview == nil { Color.black }
            // Upright nothing under iOS's pill: every shape lies outside its outline (CameraCorner's halo rules, checked),
            // so no mask is needed (a mask costs a pass of its own every frame).
            if style == .macBattery, let battery, let percent = battery.percent {
                if let pill = place.pillInArea {
                    BatteryOutline(percent: percent, tint: CameraCorner.tint(battery), pill: pill)
                } else {
                    BatteryRing(percent: percent, tint: CameraCorner.tint(battery), place: place)
                }
            } else if style.moves {
                CornerAnimation(config: .init(style: style, size: place.area.size, centre: place.centre,
                                              lensRadius: place.lensRadius, pill: place.pillInArea, halo: place.halo,
                                              beyond: place.beyond, animates: animates))
            }
            if place.pill == nil { words(style, place) }
        }
    }

    /// Upright, under the pill in the room below it: a swipe's name for a moment, over the style on a backing of its own,
    /// else the Mac Battery's percent (and its bolt while charging), large, centred in the column.
    @ViewBuilder private func wordsUnder(_ style: CameraCorner.Style) -> some View {
        Group {
            if let flashed {
                Text(flashed)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.78)))
                    .transition(.opacity)
            } else if style == .macBattery, let percent = battery?.percent {
                PercentUnder(percent: percent, charging: battery?.charging == true)
            }
        }
        .foregroundStyle(.white)
        .accessibilityHidden(true)
    }

    /// The percent (the Mac Battery) or, for a moment after a swipe, the style's name, in the area's corner for words.
    @ViewBuilder private func words(_ style: CameraCorner.Style, _ place: CameraCorner.Placement) -> some View {
        let alignment: Alignment = switch place.corner {
        case .topLeading: .topLeading
        case .topTrailing: .topTrailing
        case .bottomLeading: .bottomLeading
        case .bottomTrailing: .bottomTrailing
        }
        Group {
            if let flashed {
                Text(flashed)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 1)
                    .transition(.opacity)
            } else if style == .macBattery, let percent = battery?.percent {
                PercentBeside(percent: percent, charging: battery?.charging == true)
                    .foregroundStyle(.white)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        .accessibilityHidden(true)
    }

    private func step(_ by: Int) {
        let now = CameraCorner.step(CameraCorner.stored(storedRaw), by: by, battery: battery)
        storedRaw = now.rawValue
        flashTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { flashed = now.name }
        flashTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(CameraCorner.nameSeconds))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.3)) { flashed = nil }
        }
        #if DEBUG
        print("camera corner: swiped to \(now.rawValue)")
        #endif
    }
}

/// The start on an iPhone Duo that showed Dots before the start became the Mac Battery: what it showed stays (CameraCorner.sawDots).
@MainActor enum CameraCornerStart {
    /// Read as the app starts, before anything of Sill's is stored (SillApp's own property), from Sill's own stored settings alone.
    static let sawDots: Bool = {
        let own = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain(forName:)) ?? [:]
        return CameraCorner.sawDots(raw: own[CameraCorner.key] as? String, settled: own[CameraCorner.settledKey] != nil,
                                    savedMac: !SavedMacs.decode(own[SavedMacs.defaultsKey] as? String).isEmpty,
                                    setUp: own["Sill.setup"] != nil)
    }()

    /// The hinge is known, so this is a Duo: once, and never over a choice.
    static func settle() {
        let defaults = UserDefaults.standard
        #if DEBUG   // no harness photo and no gate stores anything
        if defaults.volatileDomain(forName: UserDefaults.argumentDomain).keys.contains(where: { $0.hasPrefix("Sill") }) { return }
        #endif
        guard defaults.object(forKey: CameraCorner.settledKey) == nil else { return }
        if sawDots, defaults.object(forKey: CameraCorner.key) == nil { defaults.set(CameraCorner.Style.dots.rawValue, forKey: CameraCorner.key) }
        defaults.set(true, forKey: CameraCorner.settledKey)
    }
}

/// Where the area takes a swipe (`Placement.swipes`; nil: all of it).
private struct SwipeShape: Shape {
    let rects: [CGRect]?
    func path(in rect: CGRect) -> Path { Path { $0.addRects(rects ?? [rect]) } }
}

/// The Mac Battery: still, drawn again only when the percent or its colour changes. The ring is the level, from the top clockwise, in
/// its tint (CameraCorner.tint), over a faint full ring.
private struct BatteryRing: View, Equatable {
    let percent: Int
    let tint: CameraCorner.Tint
    let place: CameraCorner.Placement

    var body: some View {
        let r = CameraCorner.ringRadius(lensRadius: place.lensRadius)
        ZStack {
            Circle().stroke(Color.white.opacity(0.13), lineWidth: CameraCorner.ringWidth)
            Circle()
                .trim(from: 0, to: CameraCorner.fill(percent))
                .stroke(Self.colour(tint), style: StrokeStyle(lineWidth: CameraCorner.ringWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 2 * r, height: 2 * r)
        .position(place.centre)
        .frame(width: place.area.width, height: place.area.height)
    }

    /// iOS's own green, yellow and red (UIKit's system colours), in their dark appearance: the column is always black.
    static func colour(_ tint: CameraCorner.Tint) -> Color {
        let system: UIColor = switch tint {
        case .green: .systemGreen
        case .yellow: .systemYellow
        case .red: .systemRed
        }
        return Color(uiColor: system.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)))
    }
}

/// The Mac Battery upright: the level along the pill's outline (grown by CameraCorner.batteryOut, so the stroke stays
/// outside the pill), from the top's middle clockwise, in its tint, over a faint whole outline; still.
private struct BatteryOutline: View, Equatable {
    let percent: Int
    let tint: CameraCorner.Tint
    let pill: CGRect

    var body: some View {
        let path = Path(CameraCorner.outline(CameraCorner.grown(pill, by: CameraCorner.batteryOut)))
        ZStack {
            path.stroke(Color.white.opacity(0.13), lineWidth: CameraCorner.ringWidth)
            path.trim(from: 0, to: CameraCorner.fill(percent))
                .stroke(BatteryRing.colour(tint), style: StrokeStyle(lineWidth: CameraCorner.ringWidth, lineCap: .round))
        }
    }
}

/// A moving style as Core Animation layers (CornerLayers). SwiftUI hands it a config; the layers are made again only
/// when the config changes, and nothing else ever runs in the app for them.
private struct CornerAnimation: UIViewRepresentable {
    struct Config: Equatable {
        var style: CameraCorner.Style
        var size: CGSize
        var centre: CGPoint
        var lensRadius: CGFloat
        /// Upright, the pill (in the area's space): the style is a halo round it.
        var pill: CGRect? = nil
        /// Which way the halo runs on from it, and how far (CameraCorner.Placement).
        var halo: CameraCorner.Halo = .down
        var beyond: CGFloat = 0
        var animates: Bool
    }
    let config: Config

    func makeUIView(context: Context) -> CornerLayersView {
        let view = CornerLayersView()
        view.isUserInteractionEnabled = false
        view.clipsToBounds = true
        view.backgroundColor = .clear
        view.apply(config)
        return view
    }

    func updateUIView(_ view: CornerLayersView, context: Context) { view.apply(config) }

    static func dismantleUIView(_ view: CornerLayersView, coordinator: ()) { view.apply(nil) }
}

private final class CornerLayersView: UIView {
    private var shown: CornerAnimation.Config?
    private let root = CALayer()
    /// The animations that run, each with its layer, to ask for another rate in their place (`paced`).
    private var running: [(layer: CALayer, key: String, animation: CAAnimation)] = []
    private var pace = CameraCorner.Pace.rest
    /// The rate its animations ask for now.
    private var paces: Float?
    /// When the layers were built: every animation counts from it, so one put in another's place stands where that stood.
    private var epoch = 0.0
    private var slowing: DispatchWorkItem?
    private var changes: NSObjectProtocol?

    override init(frame: CGRect) {
        super.init(frame: frame)
        // The animations go with the layers whenever the config changes: the app put away (scenePhase), a panel over
        // the stream screen, Reduce Motion or Low Power Mode make them still (removed, never paused).
        layer.addSublayer(root)
        changes = NotificationCenter.default.addObserver(forName: ScreenPace.changed, object: nil, queue: nil) { [weak self] _ in
            self?.screenPaced()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { changes.map(NotificationCenter.default.removeObserver) }

    // MARK: The pace

    /// The screen began to run at its full rate, or came to rest.
    private func screenPaced() {
        slowing?.cancel()
        slowing = nil
        guard shown?.animates == true else { return }
        paced(CameraCorner.pace(fast: ScreenPace.fast, since: 0))
        guard !ScreenPace.fast else { return }
        let later = DispatchWorkItem { [weak self] in self?.paced(CameraCorner.pace(fast: ScreenPace.fast, since: CameraCorner.paceHolds)) }
        slowing = later
        DispatchQueue.main.asyncAfter(deadline: .now() + CameraCorner.paceHolds, execute: later)
    }

    /// The same animations at another rate, each where it was.
    private func paced(_ now: CameraCorner.Pace) {
        let hz = Self.range(now).preferred
        // At the full rate still, but the screen at another: 80 for the picture after a finger's 120. Left at 120 it would hold it there.
        guard now != pace || hz != paces else { return }
        pace = now
        paces = hz
        for i in running.indices {
            guard let next = running[i].animation.copy() as? CAAnimation else { continue }
            next.preferredFrameRateRange = Self.range(now)
            running[i].layer.add(next, forKey: running[i].key)
            running[i].animation = next
        }
        #if DEBUG
        said()
        #endif
    }

    private static func range(_ pace: CameraCorner.Pace) -> CAFrameRateRange {
        let r = CameraCorner.rest
        return pace == .full ? ScreenPace.full : CAFrameRateRange(minimum: r.minimum, maximum: r.maximum, preferred: r.preferred)
    }

    #if DEBUG
    private func said() {
        guard let shown else { return }
        print("camera corner: \(running.count) animations of \(shown.style.rawValue) at \(Int(Self.range(pace).preferred ?? 0)) a second")
    }
    #endif

    /// Builds the layers for `config` (nil: none), only when it differs from what shows.
    func apply(_ config: CornerAnimation.Config?) {
        guard config != shown else { return }
        shown = config
        running = []
        epoch = root.convertTime(CACurrentMediaTime(), from: nil)
        pace = CameraCorner.pace(fast: ScreenPace.fast, since: CameraCorner.paceHolds)
        paces = Self.range(pace).preferred
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        root.setAffineTransform(.identity)
        if var config {
            root.frame = CGRect(origin: .zero, size: config.size)
            // A pill that lies on its side: drawn standing, the whole drawing turned a quarter turn.
            if config.halo == .lying, let pill = config.pill {
                let standing = CameraCorner.standing(size: config.size, pill: pill)
                (config.size, config.pill) = (standing.size, standing.pill)
                root.bounds = CGRect(origin: .zero, size: standing.size)
                root.setAffineTransform(CGAffineTransform(rotationAngle: -.pi / 2))
            }
            root.contentsScale = traitCollection.displayScale > 0 ? traitCollection.displayScale : 3
            switch (config.style, config.pill) {
            case (.ripples, nil): ripples(config)
            case (.dots, nil): dots(config)
            case (.sunRays, nil): rays(config)
            case (.ripples, let pill?): haloRipples(config, pill)
            case (.dots, let pill?): haloDots(config, pill)
            case (.sunRays, let pill?): haloRays(config, pill)
            case (.none, _), (.macBattery, _): break
            }
        }
        CATransaction.commit()
        #if DEBUG
        print("camera corner: layers \(config.map { "\($0.style.rawValue)\($0.animates ? ", moving" : ", still")" } ?? "none")")
        if !running.isEmpty { said() }
        #endif
    }

    private static let blue = UIColor(red: 140 / 255, green: 165 / 255, blue: 1, alpha: 1)
    private static let amber = UIColor(red: 1, green: 184 / 255, blue: 90 / 255, alpha: 1)

    private static func circle(_ centre: CGPoint, _ r: CGFloat) -> CGPath {
        UIBezierPath(arcCenter: centre, radius: r, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath
    }

    /// `animation` run without end on `layer`, `offset` seconds into its `duration` now, at the pace of the moment.
    private func run(_ animation: CAAnimation, duration: Double, offset: Double, on layer: CALayer, _ key: String) {
        animation.beginTime = epoch
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.timeOffset = offset
        animation.isRemovedOnCompletion = false
        animation.preferredFrameRateRange = Self.range(pace)
        layer.add(animation, forKey: key)
        running.append((layer, key, animation))
    }

    /// Ripples: one ring layer each, its path growing and its opacity falling, a period / count apart.
    private func ripples(_ c: CornerAnimation.Config) {
        let n = CameraCorner.rippleCount, period = CameraCorner.ripplePeriod
        let start = CameraCorner.rippleStart(lensRadius: c.lensRadius)
        for i in 0..<n {
            let ring = CAShapeLayer()
            ring.frame = root.bounds
            ring.fillColor = nil
            ring.strokeColor = Self.blue.cgColor
            ring.lineWidth = 1.2
            let still = CameraCorner.ripple(i, lensRadius: c.lensRadius)
            ring.path = Self.circle(c.centre, still.radius)
            ring.opacity = Float(still.alpha)
            if c.animates {
                let grow = CABasicAnimation(keyPath: "path")
                grow.fromValue = Self.circle(c.centre, start)
                grow.toValue = Self.circle(c.centre, start + CameraCorner.rippleTravel)
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = CameraCorner.rippleAlpha
                fade.toValue = 0
                let group = CAAnimationGroup()
                group.animations = [grow, fade]
                group.timingFunction = CAMediaTimingFunction(name: .linear)
                run(group, duration: period, offset: period * Double(i) / Double(n), on: ring, "ripple")
            }
            root.addSublayer(ring)
        }
    }

    /// Dots: one layer per ring of dots, drawn once into a bitmap (nothing drawn again per frame), its opacity running
    /// through the wave a little after the ring inside it.
    private func dots(_ c: CornerAnimation.Config) {
        let all = CameraCorner.dots(size: c.size, centre: c.centre, lensRadius: c.lensRadius)
        let bands = Dictionary(grouping: all, by: \.band)
        let format = UIGraphicsImageRendererFormat()
        format.scale = root.contentsScale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: c.size, format: format)
        for (band, dots) in bands.sorted(by: { $0.key < $1.key }) {
            let layer = CALayer()
            layer.frame = root.bounds
            layer.contentsScale = root.contentsScale
            layer.contents = renderer.image { context in
                Self.blue.withAlphaComponent(CameraCorner.dotAlpha(band)).setFill()
                for dot in dots {
                    context.cgContext.fillEllipse(in: CGRect(x: dot.centre.x - dot.radius, y: dot.centre.y - dot.radius,
                                                             width: 2 * dot.radius, height: 2 * dot.radius))
                }
            }.cgImage
            let opacities = CameraCorner.dotOpacities(band)
            let phase = CameraCorner.dotPhase(band, lensRadius: c.lensRadius)
            let period = CameraCorner.dotPeriod
            // Still: where the wave is at the start.
            let at = Int((phase / period * Double(opacities.count - 1)).rounded()) % (opacities.count - 1)
            layer.opacity = Float(opacities[at])
            if c.animates {
                let wave = CAKeyframeAnimation(keyPath: "opacity")
                wave.values = opacities.map { Float($0) }
                wave.calculationMode = .cubic
                run(wave, duration: period, offset: phase, on: layer, "wave")
            }
            root.addSublayer(layer)
        }
    }

    /// Sun Rays: each ray a plain rounded bar in a holder turned to its angle, its length swinging by its horizontal scale
    /// (a transform: nothing drawn again), all of them in one layer turning round the lens.
    private func rays(_ c: CornerAnimation.Config) {
        let n = CameraCorner.rayCount
        let inner = c.lensRadius + CameraCorner.rayGap
        let reach = inner + CameraCorner.rayMaximum(0) + 2
        let wheel = CALayer()
        wheel.frame = CGRect(x: c.centre.x - reach, y: c.centre.y - reach, width: 2 * reach, height: 2 * reach)
        let width: CGFloat = 1.6
        for i in 0..<n {
            let a = CGFloat(i) * 2 * .pi / CGFloat(n)
            let holder = CALayer()
            holder.bounds = CGRect(x: 0, y: 0, width: 1, height: 1)
            holder.position = CGPoint(x: reach, y: reach)
            holder.setAffineTransform(CGAffineTransform(rotationAngle: a))
            let ray = CALayer()
            ray.anchorPoint = CGPoint(x: 0, y: 0.5)
            ray.bounds = CGRect(x: 0, y: 0, width: CameraCorner.rayMaximum(i), height: width)
            ray.position = CGPoint(x: inner + 0.5, y: 0.5)
            ray.cornerRadius = width / 2
            ray.backgroundColor = Self.amber.withAlphaComponent(CameraCorner.rayAlpha(i)).cgColor
            let lengths = CameraCorner.rayLengths(i)
            let phase = CameraCorner.rayPhase(i)
            let at = Int((phase / CameraCorner.rayPeriod * Double(lengths.count - 1)).rounded()) % (lengths.count - 1)
            ray.setAffineTransform(CGAffineTransform(scaleX: lengths[at], y: 1))
            if c.animates {
                let swing = CAKeyframeAnimation(keyPath: "transform.scale.x")
                swing.values = lengths.map { Double($0) }
                swing.calculationMode = .cubic
                run(swing, duration: CameraCorner.rayPeriod, offset: phase, on: ray, "swing")
            }
            holder.addSublayer(ray)
            wheel.addSublayer(holder)
        }
        if c.animates {
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0
            turn.toValue = 2 * Double.pi
            turn.timingFunction = CAMediaTimingFunction(name: .linear)
            run(turn, duration: CameraCorner.rayTurn, offset: 0, on: wheel, "turn")
        }
        root.addSublayer(wheel)
    }

    // MARK: Halos round the pill, upright

    /// A ray's picture: `colour` along its length, solid to `from` (a part of it), then fading to nothing at its tip.
    private static func fading(_ colour: UIColor, from: CGFloat) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 64, height: 1), format: format).image { context in
            let colours = [colour.cgColor, colour.cgColor, colour.withAlphaComponent(0).cgColor] as CFArray
            let locations: [CGFloat] = [0, from, 1]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours, locations: locations) {
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 64, y: 0), options: [])
            }
        }.cgImage
    }

    /// The pill grown by `by`, as a path whose ends stay half circles.
    private static func capsule(_ pill: CGRect, _ by: CGFloat) -> CGPath {
        let r = CameraCorner.grown(pill, by: by)
        return CGPath(roundedRect: r, cornerWidth: r.width / 2, cornerHeight: r.width / 2, transform: nil)
    }

    /// Ripples: rings in the pill's shape, growing outward from just outside it down through the room below as they fade,
    /// spreading apart on the way (CameraCorner.haloRipples).
    private func haloRipples(_ c: CornerAnimation.Config, _ pill: CGRect) {
        let plan = CameraCorner.haloRipples(below: c.beyond)
        let n = plan.count, period = plan.period
        let t = CameraCorner.haloRippleTiming(plan)
        for i in 0..<n {
            let ring = CAShapeLayer()
            ring.frame = root.bounds
            ring.fillColor = nil
            ring.strokeColor = Self.blue.cgColor
            ring.lineWidth = 1.2
            let still = CameraCorner.haloRipple(i, plan)
            ring.path = Self.capsule(pill, still.out)
            ring.opacity = Float(still.alpha)
            if c.animates {
                let grow = CABasicAnimation(keyPath: "path")
                grow.fromValue = Self.capsule(pill, CameraCorner.clearance)
                grow.toValue = Self.capsule(pill, CameraCorner.clearance + plan.travel)
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = CameraCorner.rippleAlpha
                fade.toValue = 0
                let group = CAAnimationGroup()
                group.animations = [grow, fade]
                // The distance (and with it the fade) as haloRippleAlong: steady near the pill, faster on the way down.
                group.timingFunction = CAMediaTimingFunction(controlPoints: t.0, t.1, t.2, t.3)
                run(group, duration: period, offset: period * Double(i) / Double(n), on: ring, "ripple")
            }
            root.addSublayer(ring)
        }
    }

    /// Dots: the grid round the pill through the whole area, a layer a band counted from its outline (each only as large
    /// as its dots), the wave running outward from it; the bands too far out for the wave to change in one still layer
    /// (CameraCorner.dotLayers).
    private func haloDots(_ c: CornerAnimation.Config, _ pill: CGRect) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = root.contentsScale
        format.opaque = false
        for part in CameraCorner.dotLayers(CameraCorner.haloDots(size: c.size, pill: pill, centred: c.halo != .down)) {
            let band = part.band
            let renderer = UIGraphicsImageRenderer(size: part.frame.size, format: format)
            let layer = CALayer()
            layer.frame = part.frame
            layer.contentsScale = root.contentsScale
            layer.contents = renderer.image { context in
                Self.blue.withAlphaComponent(CameraCorner.dotAlpha(band)).setFill()
                for dot in part.dots {
                    context.cgContext.fillEllipse(in: CGRect(x: dot.centre.x - dot.radius - part.frame.minX,
                                                             y: dot.centre.y - dot.radius - part.frame.minY,
                                                             width: 2 * dot.radius, height: 2 * dot.radius))
                }
            }.cgImage
            let opacities = CameraCorner.dotOpacities(band)
            let phase = CameraCorner.dotPhase(band, lensRadius: 0)
            let period = CameraCorner.dotPeriod
            let at = Int((phase / period * Double(opacities.count - 1)).rounded()) % (opacities.count - 1)
            layer.opacity = Float(opacities[at])
            if c.animates && part.moves {
                let wave = CAKeyframeAnimation(keyPath: "opacity")
                wave.values = opacities.map { Float($0) }
                wave.calculationMode = .cubic
                run(wave, duration: period, offset: phase, on: layer, "wave")
            }
            root.addSublayer(layer)
        }
    }

    /// Sun Rays: short rays along the outline, pointing outward, each swinging in length; they do not turn. Those under
    /// the pill run on down into the room below, fading to their tips (CameraCorner.haloRayReach).
    private func haloRays(_ c: CornerAnimation.Config, _ pill: CGRect) {
        let n = CameraCorner.haloRayCount
        let start = CameraCorner.grown(pill, by: CameraCorner.rayGap)
        let width: CGFloat = 1.6
        for i in 0..<n {
            let at = CameraCorner.around(start, CGFloat(i) / CGFloat(n))
            let holder = CALayer()
            holder.bounds = CGRect(x: 0, y: 0, width: 1, height: 1)
            holder.position = at.point
            holder.setAffineTransform(CGAffineTransform(rotationAngle: at.angle))
            let ray = CALayer()
            let reach = CameraCorner.haloRayReach(i, angle: at.angle, below: c.beyond, both: c.halo == .both)
            ray.anchorPoint = CGPoint(x: 0, y: 0.5)
            ray.bounds = CGRect(x: 0, y: 0, width: reach, height: width)
            ray.position = CGPoint(x: 0.5, y: 0.5)
            let colour = Self.amber.withAlphaComponent(CameraCorner.rayAlpha(i))
            let fade = CameraCorner.haloRayFade(i, reach: reach)
            if fade < 1 {
                // A long ray: solid for a short ray's length, then fading to its tip (a still picture, stretched).
                ray.contents = Self.fading(colour, from: fade)
                ray.contentsGravity = .resize
            } else {
                ray.cornerRadius = width / 2
                ray.backgroundColor = colour.cgColor
            }
            let lengths = CameraCorner.haloRayLengths(i)
            let phase = CameraCorner.rayPhase(i)
            let still = Int((phase / CameraCorner.rayPeriod * Double(lengths.count - 1)).rounded()) % (lengths.count - 1)
            ray.setAffineTransform(CGAffineTransform(scaleX: lengths[still], y: 1))
            if c.animates {
                let swing = CAKeyframeAnimation(keyPath: "transform.scale.x")
                swing.values = lengths.map { Double($0) }
                swing.calculationMode = .cubic
                run(swing, duration: CameraCorner.rayPeriod, offset: phase, on: ray, "swing")
            }
            holder.addSublayer(ray)
            root.addSublayer(holder)
        }
    }
}

/// The Mac Battery's percent under the pill, upright, its bolt before it while charging.
private struct PercentUnder: View {
    let percent: Int
    let charging: Bool
    var body: some View {
        HStack(spacing: 2) {
            if charging { Image(systemName: "bolt.fill").font(.system(size: 14, weight: .bold)) }
            Text(CameraCorner.Copy.percent(percent))
                .font(.system(size: 20, weight: .semibold))
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 3)
    }
}

/// The same in the area's corner beside a lens.
private struct PercentBeside: View {
    let percent: Int
    let charging: Bool
    var body: some View {
        HStack(spacing: 1) {
            Text(CameraCorner.Copy.percent(percent))
                .font(.system(size: 9, weight: .medium))
                .monospacedDigit()
            if charging { Image(systemName: "bolt.fill").font(.system(size: 7, weight: .bold)) }
        }
    }
}

/// A style as this device's screen has it, at `place` of a screen that is only drawn: the first-time setup's pictures of the
/// device (SetupCameraPicture; Noah, 2026-12-26: "We want the tutorial to look like what's exactly in the app"). The same
/// views and layers as CameraCornerLayer's, in their own size; whoever shows it scales it as a whole. No swipe, no name.
struct CameraCornerPicture: View {
    let style: CameraCorner.Style
    let place: CameraCorner.Placement
    let battery: MacBattery
    let moves: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            if style == .macBattery, let percent = battery.percent {
                if let pill = place.pillInArea {
                    BatteryOutline(percent: percent, tint: CameraCorner.tint(battery), pill: pill)
                } else {
                    BatteryRing(percent: percent, tint: CameraCorner.tint(battery), place: place)
                }
                percentText(percent)
            } else if style.moves {
                CornerAnimation(config: .init(style: style, size: place.area.size, centre: place.centre,
                                              lensRadius: place.lensRadius, pill: place.pillInArea, halo: place.halo,
                                              beyond: place.beyond, animates: moves))
            }
        }
        .frame(width: place.area.width, height: place.area.height)
        .clipped()
        .foregroundStyle(.white)
    }

    @ViewBuilder private func percentText(_ percent: Int) -> some View {
        if place.pill == nil {
            let corner: Alignment = switch place.corner {
            case .topLeading: .topLeading
            case .topTrailing: .topTrailing
            case .bottomLeading: .bottomLeading
            case .bottomTrailing: .bottomTrailing
            }
            PercentBeside(percent: percent, charging: battery.charging == true)
                .lineLimit(1)
                .fixedSize()
                .padding(3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner)
        } else if let words = place.words {
            PercentUnder(percent: percent, charging: battery.charging == true)
                .frame(width: words.width, height: words.height)
                .offset(x: words.minX - place.area.minX, y: words.minY - place.area.minY)
        }
    }
}

/// Settings' Around the Camera group (HostSettingsPanel's `cameraCorner`, under App Icon; Noah, 2026-12-20): each style a
/// tile as App Icon's are, its picture over its name, the one the cover shows ringed and checked; a tap chooses it, the
/// same choice a swipe on the cover makes. Each picture is the style itself, still, drawn by the cover's own code round a
/// lens, scaled down. None and the Mac Battery included, the Mac Battery only while the Mac says its battery
/// (CameraCorner.offered). One row that scrolls sideways when the tiles do not fit (larger text, a narrow screen), and
/// starts with the one in use in sight.
struct CameraCornerPicker: View {
    let battery: MacBattery?
    @Binding var stored: String

    /// As App Icon's: a 60 pt picture growing with the text to 96, its column room for the name.
    @ScaledMetric(relativeTo: .body) private var scaledSide: CGFloat = 60
    private var side: CGFloat { min(scaledSide, 96) }
    @ScaledMetric(relativeTo: .footnote) private var scaledColumn: CGFloat = 92
    private var column: CGFloat { max(scaledColumn, side + 20) }

    var body: some View {
        let shown = CameraCorner.shown(CameraCorner.stored(stored), battery: battery)
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(CameraCorner.offered(battery: battery), id: \.self) { style in
                        tile(style, selected: style == shown)
                            .frame(width: column)
                    }
                }
                .padding(.horizontal, max(0, 14 - (column - side - 10) / 2))
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            // The one in use may lie past the row's end (the Mac Battery is the last, and an iPhone held upright shows four).
            .onAppear { DispatchQueue.main.async { reader.scrollTo(shown, anchor: .center) } }
        }
        // Never wider than the group: asked its ideal width (the Settings pane measures its column so), the row says
        // none, so five tiles on the narrow cover scroll inside the group instead of widening the pane.
        .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .padding(.vertical, 12)
    }

    private func tile(_ style: CameraCorner.Style, selected: Bool) -> some View {
        Button {
            stored = style.rawValue
            #if DEBUG
            print("camera corner: chose \(style.rawValue) in Settings")
            #endif
        } label: {
            VStack(spacing: 7) {
                CameraCornerPreview(style: style, battery: battery)
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: side * 0.22, style: .continuous))
                    .padding(5)
                    .overlay {
                        RoundedRectangle(cornerRadius: side * 0.22 + 5, style: .continuous)
                            .strokeBorder(Palette.accent, lineWidth: 2.5)
                            .opacity(selected ? 1 : 0)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(Palette.control, Palette.accent)
                                .font(.system(size: side * 0.3, weight: .semibold))
                                .background(Circle().fill(Palette.control).padding(-2.5))
                                .offset(x: 3, y: 3)
                        }
                    }
                Text(style.name)
                    .font(.footnote.weight(selected ? .semibold : .regular))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A style's still picture for its tile: the cover's own drawing round a lens, in a square of `CameraCornerPreview.side`
/// points scaled to the tile; the lens a dark circle in its middle. The Mac Battery at the Mac's level (64% where it says
/// none, as a picture of the style).
struct CameraCornerPreview: View {
    let style: CameraCorner.Style
    let battery: MacBattery?

    static let side: CGFloat = 86
    static let lensRadius: CGFloat = 18.5

    var body: some View {
        GeometryReader { geo in
            let s = Self.side, r = Self.lensRadius
            let place = CameraCorner.Placement(area: CGRect(x: 0, y: 0, width: s, height: s),
                                               lens: CGRect(x: s / 2 - r, y: s / 2 - r, width: 2 * r, height: 2 * r), corner: .topTrailing)
            ZStack(alignment: .topLeading) {
                Color.black
                if style == .macBattery {
                    BatteryRing(percent: battery?.percent ?? 64, tint: battery.map(CameraCorner.tint) ?? .green, place: place)
                } else if style.moves {
                    CornerAnimation(config: .init(style: style, size: place.area.size, centre: place.centre, lensRadius: r,
                                                  animates: false))
                }
                Circle()
                    .fill(Color(white: 0.16))
                    .frame(width: 2 * r, height: 2 * r)
                    .position(place.centre)
            }
            .frame(width: s, height: s)
            .scaleEffect(geo.size.width / s, anchor: .topLeading)
        }
        .accessibilityHidden(true)
    }
}
