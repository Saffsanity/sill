#if DEBUG
import AVFoundation
import CoreMedia
import SwiftUI
import StreamProtocol
import UIKit

/// `-SillFrameTest <cases>` (docs/frame-pace-plan.md, "The frame test"): what this device's own screen shows of a stream
/// at 120 frames a second, with no Mac and no network in it. The device encodes a second of moving picture for each size,
/// plays it in a loop through the picture's own path (HEVCDisplayView: `apply`, `enqueue`, iOS's layer or Picture
/// Smoothing's renderer) at the rate asked, a few seconds a case, and counts what became of the frames (FrameClock).
/// Each case's result goes to the console ("frametest: A …") and stays on the screen, to be read out.
///
/// A case is SIZE@FPS and words after slashes: `ios` (iOS's layer, the default) or `own` (Picture Smoothing's renderer,
/// None); `even` (the cushion on, FramePace.Cushion) and `wifi` (each frame comes a little late, as over Wi-Fi: an eighth of
/// a frame's time on average, seven eighths now and then, always in order); `ask` (the screen asked for its full rate, the default) or `none` (as before 2026-12-22); `3` (three drawables
/// for the renderer instead of two); `stamped` (each frame carries when it arrived, for iOS's own count of its delay).
/// `touch` and `touch/none` wait for a finger dragged over the screen, and count how often UIKit hands its moves over.
/// Cases are separated by commas; `duo` and `pad` are the sets for the two (`sets`), `touches` the finger's alone.
/// `-SillFrameTestSeconds N` a case (4). DEBUG builds only.
enum FrameTest {
    struct Case: Equatable {
        var width: Int, height: Int, fps: Int
        var own = false, asks = true, stamped = false, even = false, wifi = false
        var drawables = 2
        var touch: Bool { width == 0 }

        var name: String {
            if touch { return "A finger's moves" + (asks ? ", screen asked" : ", not asked") }
            return "\(width)×\(height) at \(fps), " + (own ? "Sill's renderer" + (drawables == 2 ? "" : ", \(drawables) drawables") : "iOS's layer")
                + (stamped ? ", stamped" : "") + (wifi ? ", as over Wi-Fi" : "") + (even ? ", even" : "") + (asks ? ", screen asked" : ", not asked")
        }
    }

    static let sets: [String: String] = [
        // The Duo: the inner screen's picture with the bar, both ways of drawing it, each with the screen asked and not;
        // the same at 60; its cover's; then a finger's moves.
        "duo": "2804x1700@120/none,2804x1700@120,2804x1700@120/own/none,2804x1700@120/own,2804x1700@120/own/3,"
            + "2804x1700@60/own/none,2804x1700@60/own,1734x1080@120,1734x1080@120/own,touch/none,touch",
        "pad": "2732x2048@120/none,2732x2048@120,2732x2048@120/own/none,2732x2048@120/own,2732x2048@120/own/3,2732x2048@60/own,touch/none,touch",
        // The cushion (docs/frame-pacing-plan.md): each way without it and with it.
        "even": "2804x1700@120/wifi,2804x1700@120/wifi/even,2804x1700@120/own/wifi,2804x1700@120/own/wifi/even,2804x1700@120,2804x1700@120/even",
        "touches": "touch/none,touch",
    ]

    /// The cases asked for on the command line; nil without the argument.
    static var asked: [Case]? {
        guard let raw = UserDefaults.standard.string(forKey: "SillFrameTest"), !raw.isEmpty else { return nil }
        return cases(sets[raw] ?? raw)
    }

    static func cases(_ raw: String) -> [Case] {
        raw.split(separator: ",").compactMap { part -> Case? in
            let words = part.split(separator: "/").map(String.init)
            let numbers = words[0] == "touch" ? [0, 0, 1] : words[0].split(whereSeparator: { $0 == "x" || $0 == "@" }).compactMap { Int($0) }
            guard numbers.count == 3, words[0] == "touch" || numbers.allSatisfy({ $0 > 0 }) else { print("frametest: no case \(part)"); return nil }
            var c = Case(width: numbers[0] & ~1, height: numbers[1] & ~1, fps: numbers[2])
            for w in words.dropFirst() {
                switch w {
                case "own": c.own = true
                case "ios": c.own = false
                case "none": c.asks = false
                case "ask": c.asks = true
                case "3": c.drawables = 3
                case "stamped": c.stamped = true
                case "even": c.even = true; c.drawables = 3
                case "wifi": c.wifi = true
                default: print("frametest: no word \(w)")
                }
            }
            return c
        }
    }

    static var seconds: Int { max(2, UserDefaults.standard.object(forKey: "SillFrameTestSeconds") == nil ? 4 : UserDefaults.standard.integer(forKey: "SillFrameTestSeconds")) }
}

/// The test on screen: the picture under its results.
struct FrameTestView: View {
    let cases: [FrameTest.Case]
    @StateObject private var run = FrameTestRun()

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            FrameTestStage(run: run, cases: cases).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(run.lines.enumerated()), id: \.offset) { Text($0.element).font(.callout.monospacedDigit()) }
            }
            .foregroundStyle(.white)
            .padding(10)
            .background(Color.black.opacity(0.7))
            .padding(12)
            .allowsHitTesting(false)        // a finger's moves are the stage's wherever it lands
        }
    }
}

struct FrameTestStage: UIViewRepresentable {
    let run: FrameTestRun
    let cases: [FrameTest.Case]
    func makeUIView(context: Context) -> Stage {
        let stage = Stage(frame: .zero)
        stage.start = { [run, cases] stage in run.begin(on: stage, cases: cases) }
        return stage
    }
    func updateUIView(_ uiView: Stage, context: Context) {}

    final class Stage: UIView {
        var start: (@MainActor (Stage) -> Void)?
        /// A finger moved: the samples iOS took of it since the last time, and when.
        var moved: ((Int, Double) -> Void)?
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = touches.first else { return }
            moved?(event?.coalescedTouches(for: touch)?.count ?? 1, CACurrentMediaTime())
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, let start else { return }
            self.start = nil
            start(self)
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            subviews.forEach { $0.frame = bounds }
        }
    }
}

/// Runs the cases one after another. Main thread but where it says.
@MainActor
final class FrameTestRun: ObservableObject {
    @Published private(set) var lines: [String] = []

    private func say(_ text: String, onScreen: Bool = true) {
        print("frametest: " + text)
        if onScreen { lines.append(text) }
    }

    func begin(on stage: FrameTestStage.Stage, cases: [FrameTest.Case]) {
        UIApplication.shared.isIdleTimerDisabled = true
        Task {
            // The scene active and the screen at rest before the first case.
            try? await Task.sleep(for: .seconds(1.5))
            let screen = stage.window?.windowScene?.screen
            say("\(ClientStatsReporter.hardwareIdentifier), iOS \(UIDevice.current.systemVersion), screen \(screen?.maximumFramesPerSecond ?? 0) Hz at most, "
                + "\(Self.thermal), Low Power Mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "ON" : "off")")
            var made: [String: Loop] = [:]
            for (i, c) in cases.enumerated() {
                let letter = String(UnicodeScalar(UInt8(65 + i % 26)))
                if c.touch {
                    let result = await feel(asks: c.asks, on: stage)
                    say("\(letter)  \(c.name): \(result)")
                    continue
                }
                let size = "\(c.width)x\(c.height)"
                if made[size] == nil {
                    lines.append("Making \(c.width)×\(c.height)…")
                    let loop = await Task.detached(priority: .userInitiated) { Loop.make(width: c.width, height: c.height) }.value
                    lines.removeLast()
                    guard let loop else { say("\(letter): no picture of \(size) could be made"); continue }
                    print("frametest: \(size): \(loop.summary)")
                    made = [size: loop]     // one size at a time: a second of an iPad's picture is 20 MB
                }
                guard let loop = made[size] else { continue }
                let result = await play(c, loop, on: stage)
                say("\(letter)  \(c.name): \(result)")
                try? await Task.sleep(for: .seconds(1))
            }
            say("Done. \(Self.thermal).")
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    /// A finger dragged over the screen for the case's time (it waits 15 s for one): how often UIKit hands its moves
    /// over, which is how often a scroll or a drag can reach the Mac.
    private func feel(asks: Bool, on stage: FrameTestStage.Stage) async -> String {
        let clock = FrameClock()
        clock.follow(stage.window?.windowScene, stream: 120, counting: false, asks: asks)
        var moves = 0, samples = 0, first: Double?, last = 0.0
        stage.moved = { n, at in
            clock.used()
            if first == nil { first = at } else { moves += 1; samples += n }
            last = at
        }
        lines.append("Drag a finger around the screen, without stopping…")
        let began = CACurrentMediaTime()
        while CACurrentMediaTime() - began < 15, first == nil || last - (first ?? 0) < Double(FrameTest.seconds) {
            try? await Task.sleep(for: .milliseconds(100))
        }
        lines.removeLast()
        stage.moved = nil
        clock.follow(nil, stream: nil, counting: false)
        guard let first, last - first > 1 else { return "no finger came" }
        let time = last - first
        return "\(Int((Double(moves) / time).rounded())) a second HANDED OVER (\(Int((Double(samples) / time).rounded())) samples a second taken)"
    }

    static var thermal: String {
        "thermal " + (StatsSampler.thermal(ProcessInfo.processInfo.thermalState)?.rawValue ?? "unknown")
    }

    /// One case: a display view of its own, fed at the case's rate on a queue of its own as the network queue feeds the
    /// stream's, each second closed as the client closes it. The first second (the screen waking up) is not counted.
    private func play(_ c: FrameTest.Case, _ loop: Loop, on stage: UIView) async -> String {
        let queue = DispatchQueue(label: "sill.frametest", qos: .userInteractive)
        let view = HEVCDisplayView(frame: stage.bounds)
        view.renderQueue = queue
        stage.addSubview(view)
        defer { view.clear(); view.removeFromSuperview() }
        // Asked: as for a stream at 120, whatever the case's own rate (a 60 fps stream on a 120 Hz screen).
        view.clock.follow(view.window?.windowScene, stream: 120, counting: true, asks: c.asks)
        view.stampsFrames = c.stamped
        view.clock.evens = c.even
        var renderer: MetalStreamRenderer?
        if c.own {
            renderer = MetalStreamRenderer(filter: .nearest)
            guard let renderer else { return "no Metal" }
            renderer.layer.maximumDrawableCount = c.drawables
            view.showRenderer(renderer)
        }
        let own = renderer
        queue.sync {
            view.apply(loop.sets)
            if own != nil { view.useRoute(system: false, own: own) }
        }
        try? await Task.sleep(for: .milliseconds(200))        // the picture's size reached the view (`apply`'s hop)
        view.layoutIfNeeded()

        let feeder = Feeder(view: view, loop: loop, fps: c.fps, wifi: c.wifi, queue: queue)
        feeder.start()
        var seconds: [FramePace.Second] = [], before: LayerCount?, first: LayerCount?
        for n in 0...FrameTest.seconds {
            let opened = CACurrentMediaTime()
            try? await Task.sleep(for: .seconds(1))
            let second = queue.sync { view.clock.close(elapsed: CACurrentMediaTime() - opened) }
            var layer: LayerCount?
            if !c.own { layer = await LayerCount.read(view) }
            if n == 0 { first = layer } else { seconds.append(second) }
            before = layer
            print("frametest:   \(n == 0 ? "(warming up) " : "")\(second.line)")
        }
        let late = feeder.stop()
        var text = Self.summary(seconds, fps: c.fps)
        if let first, let last = before, last.at > first.at { text += last.since(first) }
        if late.worst > 2 { text += ", fed up to \(FramePace.Spread.tenth(late.worst)) ms late" }
        return text
    }

    /// The case's seconds as one: means of the counts, the median of the typical times, the worst of the worst.
    static func summary(_ s: [FramePace.Second], fps: Int) -> String {
        func mean(_ v: [Int]) -> Int { v.isEmpty ? 0 : Int((Double(v.reduce(0, +)) / Double(v.count)).rounded()) }
        func spread(_ v: [FramePace.Spread?]) -> String? {
            let v = v.compactMap { $0 }
            guard !v.isEmpty else { return nil }
            return "\(v.map(\.typical).sorted()[v.count / 2]) ms (worst \(v.map(\.worst).max() ?? 0))"
        }
        var parts = ["\(mean(s.map(\.handed))) fed"]
        if let d = spread(s.map(\.decode)) { parts.append("decoded in \(d)") }
        let shown = s.compactMap(\.shown)
        if s.contains(where: \.own), !shown.isEmpty { parts.append("\(mean(shown)) SHOWN") }
        if let t = spread(s.map(\.toShown)) { parts.append("arriving to shown \(t)") }
        let hz = s.compactMap(\.screen)
        if !hz.isEmpty { parts.append("screen \(hz.sorted()[hz.count / 2]) Hz, \(mean(s.compactMap(\.overtaken))) overtaken a second") }
        let even = s.compactMap(\.even)
        if !even.isEmpty {
            parts.append("\(mean(even.map(\.repeats))) REPEATED a second (\(even.map(\.repeats).reduce(0, +)) in all), the longest \(even.compactMap(\.longest).max() ?? 0) ms, \(mean(even.map(\.held))) held")
        }
        return parts.joined(separator: ", ")
    }

    /// iOS's own running figures for its video layer.
    struct LayerCount {
        var frames: Int, dropped: Int, optimized: Int, delay: Double, at: Double

        @MainActor static func read(_ view: HEVCDisplayView) async -> LayerCount? {
            guard #available(iOS 17.4, *) else { return nil }
            let renderer = view.sampleBufferLayer.sampleBufferRenderer
            return await withCheckedContinuation { done in
                renderer.loadVideoPerformanceMetrics { m in
                    done.resume(returning: m.map { LayerCount(frames: $0.totalNumberOfFrames, dropped: $0.numberOfDroppedFrames,
                                                              optimized: $0.numberOfFramesDisplayedUsingOptimizedCompositing,
                                                              delay: $0.totalAccumulatedFrameDelay, at: CACurrentMediaTime()) })
                }
            }
        }

        /// ", 118 SHOWN and 2 dropped a second by iOS's count (0 straight to the screen; 4.1 ms late each)".
        func since(_ first: LayerCount) -> String {
            let t = at - first.at, f = frames - first.frames, d = dropped - first.dropped
            let shown = Double(f - d) / t
            let wait = f > d ? FramePace.Spread.tenth((delay - first.delay) / Double(f - d) * 1000) : 0
            return ", \(Int(shown.rounded())) SHOWN and \(Int((Double(d) / t).rounded())) dropped a second by iOS's count "
                + "(\(optimized - first.optimized) straight to the screen; \(wait) ms late each)"
        }
    }

    /// Feeds the loop at its rate, on the queue, as the network queue hands on what arrives.
    private final class Feeder {
        private let view: HEVCDisplayView, loop: Loop, queue: DispatchQueue, every: Double
        private var timer: DispatchSourceTimer?
        private var n = 0, started = 0.0, worst = 0.0
        private let wifi: Bool
        private var due = 0.0
        private var random = SystemRandomNumberGenerator()

        init(view: HEVCDisplayView, loop: Loop, fps: Int, wifi: Bool, queue: DispatchQueue) {
            self.wifi = wifi
            self.view = view; self.loop = loop; self.queue = queue; every = 1 / Double(fps)
        }

        func start() {
            let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
            t.schedule(deadline: .now(), repeating: .nanoseconds(Int(every * 1e9)), leeway: .nanoseconds(0))
            t.setEventHandler { [self] in
                let now = CACurrentMediaTime()
                if n == 0 { started = now }
                worst = max(worst, (now - started - Double(n) * every) * 1000)
                let f = loop.frames[n % loop.frames.count]
                let stamp = started + Double(n) * every
                n += 1
                guard wifi else { view.enqueue(f.data, isKeyframe: f.key, stamp: stamp); return }
                // Late by a random time, never before the frame ahead of it (one queue, one deadline after another).
                let late = min(0.875, -log(Double.random(in: 1e-9...1, using: &random)) / 8) * every
                due = max(due + 1e-5, now + late)
                queue.asyncAfter(deadline: .now() + (due - now), qos: .userInteractive, flags: .enforceQoS) { [view] in
                    view.enqueue(f.data, isKeyframe: f.key, stamp: stamp)
                }
            }
            t.resume()
            timer = t
        }

        func stop() -> (frames: Int, worst: Double) {
            timer?.cancel()
            return queue.sync { (n, worst) }
        }
    }

    /// One second of a moving picture, encoded once: a keyframe, then frames that follow it, so it plays in a loop.
    final class Loop: @unchecked Sendable {
        let sets: ParameterSets
        let frames: [(data: Data, key: Bool)]
        let summary: String

        init(sets: ParameterSets, frames: [(data: Data, key: Bool)], summary: String) {
            self.sets = sets; self.frames = frames; self.summary = summary
        }

        /// Encoded by this device's own encoder (in the simulator VideoToolbox's software one, never the Mac's hardware
        /// encoder: CameraEncoder) at the bits a 120 fps stream has at 160 Mbps: a page that scrolls, and a band of it
        /// new in every frame, as a video in a window is.
        nonisolated static func make(width: Int, height: Int) -> Loop? {
            #if targetEnvironment(simulator)
            let software = true, count = 60
            #else
            let software = false, count = 120
            #endif
            guard case .success(let encoder) = CameraEncoder.make(width: width, height: height, fps: 120, bitrate: 160_000_000, software: software) else { return nil }
            var pool: CVPixelBufferPool?
            let attributes: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                                               kCVPixelBufferWidthKey: width, kCVPixelBufferHeightKey: height,
                                               kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
            guard let pool else { return nil }
            // Rows of noise to copy from: the page's are taken from one place, moving; the band's from anywhere.
            let noise = [UInt8]((0..<(width * 4 + 4096)).map { _ in UInt8.random(in: 40...210) })
            let page = [UInt8]((0..<(width * 2 + 4096)).map { UInt8(truncatingIfNeeded: ($0 / 6 % 3 == 0 ? 60 : 200) + $0 / 90 % 24) })
            var out: [(data: Data, key: Bool)] = [], sets: ParameterSets?
            let started = CACurrentMediaTime()
            for i in 0..<count {
                var made: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
                guard let image = made else { return nil }
                draw(frame: i, into: image, page: page, noise: noise)
                let encoded = DispatchSemaphore(value: 0)
                var result: CameraEncoder.Output?
                let status = encoder.encode(image, pts: CMTime(value: CMTimeValue(i), timescale: 120), keyframe: i == 0) { _, o in
                    result = o
                    encoded.signal()
                }
                guard status == noErr else { return nil }
                encoded.wait()
                guard let result else { continue }          // dropped by the encoder: the frames after it do not need it
                if let s = result.parameterSets, sets == nil { sets = s }
                out.append((result.data, result.keyframe))
            }
            guard let sets, out.first?.key == true, out.count > count / 2 else { return nil }
            let took = CACurrentMediaTime() - started
            let bytes = out.dropFirst().map(\.data.count).reduce(0, +) / max(1, out.count - 1)
            return Loop(sets: sets, frames: out, summary: "\(out.count) frames, \(bytes / 1000) KB each, the keyframe \(out[0].data.count / 1000) KB, "
                        + "encoded in \(FramePace.Spread.tenth(took * 1000 / Double(count))) ms each (\(encoder.hardware ? "hardware" : "software"))")
        }

        /// By rows copied whole, since a Debug build is slow at anything finer.
        private nonisolated static func draw(frame i: Int, into image: CVPixelBuffer, page: [UInt8], noise: [UInt8]) {
            CVPixelBufferLockBaseAddress(image, [])
            defer { CVPixelBufferUnlockBaseAddress(image, []) }
            let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
            guard let y = CVPixelBufferGetBaseAddressOfPlane(image, 0), let uv = CVPixelBufferGetBaseAddressOfPlane(image, 1) else { return }
            let stride = CVPixelBufferGetBytesPerRowOfPlane(image, 0), uvStride = CVPixelBufferGetBytesPerRowOfPlane(image, 1)
            let band = (height / 3)..<(height / 3 + height / 8)
            page.withUnsafeBytes { page in
                noise.withUnsafeBytes { noise in
                    for row in 0..<height {
                        let from = band.contains(row) ? noise.baseAddress! + Int.random(in: 0..<(width * 3))
                            : page.baseAddress! + (i * 12 + (row / 24) * 37) % 4000
                        memcpy(y + row * stride, from, width)
                    }
                }
            }
            for row in 0..<(height / 2) { memset(uv + row * uvStride, Int32(110 + (row / 40 + i) % 36), width) }
        }
    }
}
#endif
