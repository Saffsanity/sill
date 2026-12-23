#if DEBUG
import AVFoundation
import CoreVideo
import StreamProtocol
import UIKit
import UIKit.UIGestureRecognizerSubclass
import VideoToolbox

/// `-SillLatency 1` (docs/latency-plan.md): how long after the Mac draws something this screen shows it, and how long a tap
/// takes there and back, in a session as any other, with the Mac's code window (Scripts/latency) on the desktop it shows.
///
/// The code in each picture says when the Mac drew it (LatencyCode); when the screen took the picture is iOS's word: with iOS's
/// layer, what it says is on the screen, looked at at every refresh; with Sill's renderer, each drawable's own `presentedTime`.
/// The two clocks are compared by the stamps Sill's messages carry and its pings (LatencyMath.Clock). A run is a stretch of
/// each way to draw, nothing of the test on the screen meanwhile, then ten taps by the person; the result stays on the
/// screen, goes to the console ("latency: …") and, with every picture's times, to Library/Caches/latency.
///
/// `-SillLatency picture|taps` one of the two alone; `-SillLatencySeconds N` a stretch (8); `-SillLatencyTaps N`: the test clicks
/// by itself, N times (the simulator). DEBUG builds only; without the argument `shared` is nil and each hook a nil check.
///
/// Threads: the hooks on whatever queue they happen, their state under `lock`; the run and the looks on main.
final class LatencyTest: NSObject {
    static let shared: LatencyTest? = {
        guard let what = UserDefaults.standard.string(forKey: "SillLatency"), !what.isEmpty, what != "0" else { return nil }
        return LatencyTest(what)
    }()

    private let picture: Bool, taps: Bool, seconds: Int, clicks: Int

    private init(_ what: String) {
        picture = what != "taps"; taps = what != "picture"
        let n = UserDefaults.standard.integer(forKey: "SillLatencySeconds")
        seconds = n > 0 ? min(n, 60) : 8
        clicks = UserDefaults.standard.integer(forKey: "SillLatencyTaps")
    }

    // MARK: Under `lock`

    private let lock = NSLock()
    private var clock = LatencyMath.Clock()
    private var place: LatencyCode.Place?
    private var stretch: LatencyMath.Stretch?
    /// Sill's renderer's frames not on the screen yet, by when they arrived.
    private var underway: [Double: (stamp: Double, decoded: Double?, code: LatencyCode.Reading?)] = [:]
    /// How long after a frame's arriving the layer was told to show it: at once, or at Even Motion's time.
    private var held: [Double] = []
    private var lastTime: Int?
    private var lastTaps: Int?
    private var answers: [LatencyMath.Answer] = []
    private var misses = 0
    private var soughtAt = 0.0
    private let copier = Copier()

    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }

    // MARK: The hooks

    /// A message came (StreamClient.handle): the small ones the Mac stamps as they leave say how far its clock is from this one.
    func heard(_ header: StreamHeader, bytes: Int) {
        let at = CACurrentMediaTime()
        switch header.kind {
        case .frame, .tick, .macPointer: break
        default: return
        }
        guard bytes < 16_384 else { return }
        locked { clock.heard(stamp: header.timestamp, at: at) }
    }

    /// A ping came back after `took`.
    func wentRound(_ took: Double) { let at = CACurrentMediaTime(); locked { clock.wentRound(took, at: at) } }

    /// A frame handed on to be shown (HEVCDisplayView.enqueue): the Mac's stamp, when it arrived, and the time it carries, if any.
    func came(stamp: Double, arrived: Double, at: Double?) {
        locked {
            guard stretch != nil || taps else { return }
            stretch?.frames.append((stamp, arrived))
            if let at { held.append(at - arrived) }
            underway[arrived] = (stamp, nil, nil)
            if underway.count > 64 { underway = underway.filter { arrived - $0.key < 0.5 } }
        }
    }

    /// Sill's renderer decoded the frame that arrived at `arrived`. VideoToolbox's thread.
    func decoded(_ image: CVPixelBuffer, arrived: Double) {
        let at = CACurrentMediaTime()
        let code = read(image)
        locked { underway[arrived]?.decoded = at; underway[arrived]?.code = code }
    }

    /// The screen had that frame at `at`; 0: never.
    func presented(arrived: Double, at: Double) {
        guard let f = locked({ underway.removeValue(forKey: arrived) }), at > 0, let decoded = f.decoded else { return }
        saw(f.code, shown: at, stamp: f.stamp, arrived: arrived, decoded: decoded)
    }

    /// The code in a picture: where the last one was, else looked for, four times a second at most.
    private func read(_ image: CVPixelBuffer) -> LatencyCode.Reading? {
        let now = CACurrentMediaTime()
        let (at, seek) = locked { () -> (LatencyCode.Place?, Bool) in
            let seek = (place == nil || misses > 30) && now - soughtAt > 0.25
            if seek { soughtAt = now }
            return (place, seek)
        }
        return copier.plane(of: image) { plane in
            if let at, let r = LatencyCode.read(plane, at: at) { self.locked { self.misses = 0 }; return r }
            self.locked { self.misses += 1 }
            guard seek, let found = LatencyCode.find(plane) else { return nil }
            self.locked { self.place = found.place; self.misses = 0 }
            return found.reading
        }
    }

    /// A picture on the screen from `shown` on, with its code (nil: none could be read). The first with each code counts.
    private func saw(_ code: LatencyCode.Reading?, shown: Double, stamp: Double? = nil, arrived: Double? = nil, decoded: Double? = nil) {
        locked {
            guard let code else { stretch?.unread += 1; return }
            guard code.time != lastTime, let c = clock.estimate(at: shown) else { return }
            lastTime = code.time
            let drawn = LatencyCode.whole(code.time, near: c.there(shown))
            stretch?.pictures.append(.init(drawn: drawn, toRefresh: code.toRefresh == LatencyCode.refreshNone ? nil : Double(code.toRefresh) / 10_000,
                                           stamp: stamp, arrived: arrived, decoded: decoded, shown: shown))
            if let before = lastTaps, (before + 1) % LatencyCode.tapWrap == code.taps, code.tapAge != LatencyCode.tapAgeNone {
                answers.append(.init(clicked: drawn - Double(code.tapAge) / 10_000, drawn: drawn, shown: shown))
            }
            lastTaps = code.taps
        }
    }

    // MARK: The run (main thread)

    @MainActor private weak var client: StreamClient?
    @MainActor private lazy var panel = Panel()

    /// The app's own client; the first alone. From ContentView.
    @MainActor func attach(_ client: StreamClient) {
        guard self.client == nil else { return }
        self.client = client
        print("latency: waits for a session and the Mac's code window")
        Task { @MainActor [weak self] in
            while let self, self.client != nil { await self.run() }
        }
    }

    @MainActor private var live: HEVCDisplayView? {
        guard let client, client.connected, (client.linkStats?.fps ?? 0) > 0 || client.videoSize != .zero else { return nil }
        let view = client.displayView
        return view.window == nil ? nil : view
    }

    @MainActor private func run() async {
        guard let client, let view = live, let window = view.window else { try? await Task.sleep(for: .milliseconds(500)); return }
        let smoothing = client.smoothing, offered = client.pictureInPictureOffered
        // Even Motion on or off for the test alone; nil: as its switch in Settings says.
        func settings(_ s: PictureSmoothing, even: Bool?) {
            client.setSmoothing(s)
            view.renderQueue?.async { view.clock.evens = even }
        }
        defer { settings(smoothing, even: nil); client.pictureInPictureOffered = offered }
        locked { place = nil; misses = 0; lastTime = nil; lastTaps = nil; answers = []; clock = .init() }

        panel.show("Latency test: put the Mac’s code window on the desktop shown here.", in: window)
        settings(.automatic, even: false)
        let looker = Looker(view) { [weak self] image, shown in self.map { $0.saw($0.read(image), shown: shown) } }
        defer { looker.stop() }
        looker.start()
        // iOS's layer may say nothing of what it shows; then Sill's renderer alone finds the code.
        var tries = 0
        while locked({ place == nil }) {
            guard live === view else { panel.hide(); return }
            tries += 1
            if tries == 12, looker.silent { client.pictureInPictureOffered = false; settings(PictureSmoothing.none, even: false) }
            try? await Task.sleep(for: .milliseconds(250))
        }
        let started = CACurrentMediaTime()
        var stretches: [LatencyMath.Stretch] = [], notes: [String] = []
        if picture {
            panel.show("Found. Measuring for \(seconds * 3 + 8) seconds: leave this screen alone.", in: window)
            try? await Task.sleep(for: .seconds(2.5))
            panel.hide()
            let ways: [(String, PictureSmoothing, Bool)] = [("Sill’s renderer", .none, false), ("iOS’s layer", .automatic, false), ("iOS’s layer, Even Motion", .automatic, true)]
            for (title, way, even) in ways {
                client.pictureInPictureOffered = way == .automatic && offered
                settings(way, even: even)
                try? await Task.sleep(for: .seconds(1.5))
                guard live === view else { panel.hide(); return }
                var done = await measure(title, own: way == .none, client: client, view: view)
                if even, let lead = client.linkStats?.pace?.lead { done.title += " (\(lead) ms ahead)" }
                stretches.append(done)
            }
            if looker.silent { notes.append("iOS did not say what its layer showed: only Sill’s renderer could be measured.") }
        }
        var touches: [LatencyMath.Touch] = []
        if taps {
            client.pictureInPictureOffered = offered
            settings(smoothing, even: nil)
            try? await Task.sleep(for: .seconds(1))
            touches = await tapping(client: client, window: window)
        }
        guard live === view else { panel.hide(); return }
        let ended = CACurrentMediaTime()
        let (clock, answers) = locked { (self.clock, self.answers) }

        // The figures.
        let size = client.videoSize
        let route = client.remoteRoute.map { "Remote, \($0.phrase)" }
            ?? client.route.map { StatsForNerds.routeText($0.word, link: client.macStats?.figures.link, mbps: client.macStats?.figures.linkMbps) } ?? "?"
        var lines = ["Latency · \(route) · \(Int(size.width))×\(Int(size.height)) at \(view.streamRate.map(String.init) ?? "?")"]
        let macPart = stretches.first { $0.own }.flatMap(LatencyMath.macPart)
        let results = stretches.map { LatencyMath.result($0, clock: clock, macPart: macPart) }
        for (s, r) in zip(stretches, results) {
            if let r { lines += LatencyMath.lines(r) } else { lines.append("\(s.title): no picture was measured (\(s.frames.count) frames came, \(s.unread) not read)") }
        }
        if taps {
            let pairs = LatencyMath.pair(touches, answers, clock: clock)
            if let t = LatencyMath.taps(pairs, clock: clock) { lines += LatencyMath.lines(t) } else { lines.append("No tap was measured (\(touches.count) taps, \(answers.count) answers)") }
        }
        if let e = clock.estimate(at: (started + ended) / 2) { lines.append(LatencyMath.clockLine(e.error, moved: clock.moved(from: started + 1, to: ended - 1))) }
        lines += notes
        lines.forEach { print("latency: \($0)") }
        for r in results.compactMap({ $0 }) { print("latency: seconds, \(r.title): \(r.seconds)") }
        save(lines, stretches, results.compactMap { $0 })
        print("latency: Done")
        await panel.ask(lines, button: "Measure Again", in: window)
        panel.hide()
    }

    /// One way to draw, for `seconds`, nothing of the test on the screen.
    @MainActor private func measure(_ title: String, own: Bool, client: StreamClient, view: HEVCDisplayView) async -> LatencyMath.Stretch {
        let before = own ? nil : await FrameTestRun.LayerCount.read(view)
        locked { stretch = .init(title: title, own: own); held = []; lastTime = nil }
        var ages: [Double] = []
        for _ in 0..<seconds {
            try? await Task.sleep(for: .seconds(1))
            if let age = client.macStats?.figures.ageMs { ages.append(age) }
        }
        var (done, waits) = locked { () -> (LatencyMath.Stretch, [Double]) in defer { stretch = nil }; return (stretch ?? .init(title: title, own: own), held) }
        done.macAge = ages
        // iOS counts how long after its time each frame was shown, for frames that carry one.
        if !own, !waits.isEmpty, waits.count > done.frames.count / 2, let before, let after = await FrameTestRun.LayerCount.read(view) {
            let shown = (after.frames - before.frames) - (after.dropped - before.dropped)
            if shown > 0 { done.iosSays = LatencyMath.Spread.tenth(waits.reduce(0, +) / Double(waits.count) + (after.delay - before.delay) / Double(shown)) }
        }
        return done
    }

    /// Ten taps by the person (`clicks` by the test itself), half a minute at most.
    @MainActor private func tapping(client: StreamClient, window: UIWindow) async -> [LatencyMath.Touch] {
        let fingers = Fingers()
        window.addGestureRecognizer(fingers)
        defer { window.removeGestureRecognizer(fingers) }
        locked { answers = []; lastTaps = nil }
        let began = CACurrentMediaTime(), wanted = clicks > 0 ? clicks : 10
        var said = -1, own: [LatencyMath.Touch] = [], lastAnswer = 0.0
        while CACurrentMediaTime() - began < 30 {
            let count = locked { answers.count }
            if count != said {
                said = count; lastAnswer = CACurrentMediaTime()
                if count >= wanted { break }
                panel.show("Now tap the squares, about once a second: \(count) of \(wanted)", in: window)
            }
            if clicks > 0, own.count < clicks {
                let now = CACurrentMediaTime()
                own.append(.init(down: now, up: now))
                for action in [PointerAction.move, .leftDown, .leftUp] { client.sendInput(.pointer(action, x: 0.5, y: 0.5)) }
                try? await Task.sleep(for: .milliseconds(620))
            } else {
                if clicks > 0, CACurrentMediaTime() - lastAnswer > 3 { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        panel.hide()
        return clicks > 0 ? own : fingers.touches
    }

    @MainActor private func save(_ lines: [String], _ stretches: [LatencyMath.Stretch], _ results: [LatencyMath.Result]) {
        var text = lines.joined(separator: "\n") + "\n"
        for r in results { text += "\nseconds, \(r.title): \(r.seconds)\n" }
        func f(_ v: Double?) -> String { v.map { String(format: "%.6f", $0) } ?? "" }
        for s in stretches {
            text += "\n\(s.title)\ndrawn (Mac),to its refresh,left the encoder (Mac),arrived,decoded,shown\n"
            for p in s.pictures { text += [p.drawn, p.toRefresh, p.stamp, p.arrived, p.decoded, p.shown].map(f).joined(separator: ",") + "\n" }
        }
        guard let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("latency") else { return }
        let name = "latency-\(Int(Date().timeIntervalSince1970)).txt"
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try text.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
            print("latency: saved Library/Caches/latency/\(name)")
        } catch { print("latency: could not save: \(error)") }
    }

    // MARK: What iOS's layer shows

    /// Asks at each refresh which picture iOS's layer has on the screen. A look that came late (a refresh or more since the last)
    /// says nothing of when the picture came, so it only sets the next one straight. Main thread.
    @MainActor private final class Looker: NSObject {
        private weak var view: HEVCDisplayView?
        private let saw: (CVPixelBuffer, Double) -> Void
        private var link: CADisplayLink?
        private var last: (id: UInt32, seed: UInt32)?
        private var before = 0.0
        private var looks = 0, answers = 0
        /// Looked, and iOS never answered.
        var silent: Bool { looks > 0 && answers == 0 || link == nil }

        init(_ view: HEVCDisplayView, saw: @escaping (CVPixelBuffer, Double) -> Void) { self.view = view; self.saw = saw }

        func start() {
            guard #available(iOS 17.4, *), let screen = view?.window?.windowScene?.screen else { return }
            let l = screen.displayLink(withTarget: self, selector: #selector(look(_:)))
            let hz = Float(screen.maximumFramesPerSecond)
            l?.preferredFrameRateRange = CAFrameRateRange(minimum: min(80, hz), maximum: hz, preferred: hz)
            l?.add(to: .main, forMode: .common)
            link = l
        }

        func stop() { link?.invalidate(); link = nil }

        @available(iOS 17.4, *)
        @objc private func look(_ link: CADisplayLink) {
            guard let view else { return }
            looks += 1
            let image = view.sampleBufferLayer.sampleBufferRenderer.displayedPixelBuffer()
            let interval = link.targetTimestamp - link.timestamp, now = CACurrentMediaTime()
            guard interval > 0 else { return }
            let refresh = link.timestamp + max(0, ((now - link.timestamp) / interval).rounded(.down)) * interval
            defer { before = refresh }
            guard let image else { return }
            answers += 1
            if let surface = CVPixelBufferGetIOSurface(image)?.takeUnretainedValue() {
                let this = (id: IOSurfaceGetID(surface), seed: IOSurfaceGetSeed(surface))
                if let last, last == this { return }
                last = this
            }
            guard refresh - before < interval * 1.5 else { return }
            saw(image, refresh)
        }
    }

    // MARK: A picture's brightness

    /// Reads a picture where it lies, or a copy of one in a format of the hardware's own.
    private final class Copier {
        private let lock = NSLock()
        private var session: VTPixelTransferSession?
        private var copy: CVPixelBuffer?
        private var said = false

        func plane<T>(of image: CVPixelBuffer, _ body: (LatencyCode.Plane) -> T?) -> T? {
            if let r = direct(image, body) { return r }
            lock.lock(); defer { lock.unlock() }
            let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
            if !said { said = true; print("latency: the pictures come as \(Self.name(CVPixelBufferGetPixelFormatType(image))), read from a copy") }
            if session == nil { VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session) }
            if copy == nil || CVPixelBufferGetWidth(copy!) != width || CVPixelBufferGetHeight(copy!) != height {
                copy = nil
                CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &copy)
            }
            guard let session, let copy, VTPixelTransferSessionTransferImage(session, from: image, to: copy) == noErr else { return nil }
            return direct(copy, body) ?? nil
        }

        /// Nil for a format it cannot read; else what `body` says.
        private func direct<T>(_ image: CVPixelBuffer, _ body: (LatencyCode.Plane) -> T?) -> T?? {
            let step: Int, first: Int, planar: Bool
            switch CVPixelBufferGetPixelFormatType(image) {
            case kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange: (step, first, planar) = (1, 0, true)
            case kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr10BiPlanarFullRange: (step, first, planar) = (2, 1, true)
            case kCVPixelFormatType_32BGRA: (step, first, planar) = (4, 1, false)
            default: return nil
            }
            guard CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { return nil }
            defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
            guard let base = planar ? CVPixelBufferGetBaseAddressOfPlane(image, 0) : CVPixelBufferGetBaseAddress(image) else { return nil }
            let row = planar ? CVPixelBufferGetBytesPerRowOfPlane(image, 0) : CVPixelBufferGetBytesPerRow(image)
            return .some(body(.init(base: base.assumingMemoryBound(to: UInt8.self) + first, width: CVPixelBufferGetWidth(image),
                                    height: CVPixelBufferGetHeight(image), row: row, step: step)))
        }

        private static func name(_ type: OSType) -> String {
            String(decoding: (0..<4).reversed().map { UInt8(truncatingIfNeeded: type >> ($0 * 8)) }, as: UTF8.self)
        }
    }

    // MARK: Fingers

    /// Hears every single finger's tap on the window and takes none: when it went down and up, as iOS sampled it.
    private final class Fingers: UIGestureRecognizer {
        private(set) var touches: [LatencyMath.Touch] = []
        private var down: [ObjectIdentifier: Double] = [:]

        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false; delaysTouchesBegan = false; delaysTouchesEnded = false
        }
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for t in touches { down[ObjectIdentifier(t)] = t.timestamp }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            for t in touches { if let d = down.removeValue(forKey: ObjectIdentifier(t)), down.isEmpty { self.touches.append(.init(down: d, up: t.timestamp)) } }
            if down.isEmpty { state = .failed }
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            touches.forEach { down[ObjectIdentifier($0)] = nil }
            if down.isEmpty { state = .failed }
        }
    }

    // MARK: Its panel

    /// The test's words over the stream, at the bottom, in the window itself; gone while it measures, since anything over the
    /// picture can cost it iOS's quickest way to the screen.
    @MainActor private final class Panel: UIView {
        private let label = UILabel(), button = UIButton(configuration: .borderedProminent())
        private var asked: CheckedContinuation<Void, Never>?

        init() {
            super.init(frame: .zero)
            backgroundColor = UIColor(white: 0, alpha: 0.82)
            layer.cornerRadius = 12
            label.numberOfLines = 0
            label.textColor = .white
            label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            button.addAction(UIAction { [weak self] _ in self?.answer() }, for: .touchUpInside)
            let stack = UIStackView(arrangedSubviews: [label, button])
            stack.axis = .vertical; stack.alignment = .leading; stack.spacing = 10
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(stack)
            NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: topAnchor, constant: 12), stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
                                         stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14), stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14)])
        }
        required init?(coder: NSCoder) { fatalError() }

        func show(_ text: String, in window: UIWindow, button title: String? = nil) {
            label.text = text
            button.isHidden = title == nil
            button.setTitle(title, for: .normal)
            isUserInteractionEnabled = title != nil       // a tap through its words is the stream's
            guard superview !== window else { window.bringSubviewToFront(self); return }
            removeFromSuperview()
            translatesAutoresizingMaskIntoConstraints = false
            window.addSubview(self)
            let safe = window.safeAreaLayoutGuide
            NSLayoutConstraint.activate([leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12), bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),
                                         trailingAnchor.constraint(lessThanOrEqualTo: safe.trailingAnchor, constant: -12)])
        }

        func hide() { removeFromSuperview(); answer() }

        func ask(_ lines: [String], button title: String, in window: UIWindow) async {
            show(lines.joined(separator: "\n"), in: window, button: title)
            await withCheckedContinuation { asked = $0 }
        }

        private func answer() { asked?.resume(); asked = nil }
    }
}
#endif
