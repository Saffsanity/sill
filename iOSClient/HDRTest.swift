#if DEBUG
import AVFoundation
import CoreMedia
import StreamProtocol
import SwiftUI
import UIKit
import VideoToolbox

/// `-SillHDRTest 1` (Noah, 2026-12-23: "I can't see the HDR in the right square"): whether this device's screen goes over white
/// for Sill, with no Mac and no network in it, and what stands in the way if not. The letters HDR at 4 times white in a white
/// square, by Sill's own frames and view and by four references with nothing of Sill's in them, each set up as Apple documents it
/// (HDRTestReferences.swift). First one after another with the most room iOS says it gave the screen, in half a minute; then all in
/// boxes beside a plain one, for a person to tap those that shine. What that means stays on the screen for one screenshot, and
/// prints as "hdrtest: …". `-SillHDRTestTap 1,4` taps for the harness. DEBUG builds only.
enum HDRTest {
    static var asked: Bool { UserDefaults.standard.bool(forKey: "SillHDRTest") }
    /// `-SillHDRLog 1`: a stream's own line, once a second while an HDR picture shows (`look`).
    static let logs = UserDefaults.standard.bool(forKey: "SillHDRLog")

    /// Every screen iOS knows of here: an iPhone Duo has two, and which of them its figures speak of is not documented.
    @MainActor static var all: [UIScreen] {
        var all = [UIScreen.main]
        for s in UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.screen }) where !all.contains(where: { $0 === s }) { all.append(s) }
        return all
    }
    /// The most room any of them has now.
    @MainActor static var room: Double { Double(all.map(\.currentEDRHeadroom).max() ?? 1) }

    /// The screens in a line: the room now and at most, the brightness, whether it is captured.
    @MainActor static func screens(_ window: UIWindow?) -> String {
        all.enumerated().map { i, s in
            "screen \(i + 1)\(s === window?.windowScene?.screen ? " (this)" : ""): \(HDRTestPlan.times(s.currentEDRHeadroom))× now, \(HDRTestPlan.times(s.potentialEDRHeadroom))× at most, "
                + "brightness \(Int((s.brightness * 100).rounded()))%\(s.isCaptured ? ", captured" : "")"
        }.joined(separator: "; ")
    }

    /// What of the device may take the room away.
    @MainActor static func device(_ view: UIView) -> String {
        var parts = ["Low Power Mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "ON" : "off")", FrameTestRun.thermal,
                     "HDR video \(AVPlayer.eligibleForHDRPlayback ? "allowed" : "NOT allowed")"]
        if #available(iOS 26.0, *) {
            switch view.traitCollection.hdrHeadroomUsageLimit {
            case .active: parts.append("iOS asks apps to use NO room")
            case .inactive: parts.append("iOS lets apps use it")
            default: parts.append("iOS says nothing of apps' use")
            }
        }
        if UIAccessibility.isInvertColorsEnabled { parts.append("colours inverted") }
        if UIAccessibility.isGrayscaleEnabled { parts.append("greyscale") }
        return parts.joined(separator: ", ")
    }

    /// A layer and all in it, each with what it asks for; for the console.
    @MainActor static func layers(_ layer: CALayer) -> String {
        var ask = layer.wantsExtendedDynamicRangeContent ? "wants extended" : "-"
        if #available(iOS 26.0, *) { ask = "\(layer.preferredDynamicRange.rawValue), \(ask), headroom \(layer.contentsHeadroom)" }
        let inner = (layer.sublayers ?? []).filter { !($0 is CAShapeLayer) && !$0.isHidden }.map(layers)
        return "\(type(of: layer)) [\(ask)]" + (inner.isEmpty ? "" : " > (\(inner.joined(separator: ", ")))")
    }

    /// The layers a view is in, outermost first, with what may flatten or cover a picture: for the console.
    @MainActor static func parents(_ view: UIView) -> String {
        var out: [String] = [], layer = view.layer.superlayer
        while let l = layer {
            var said: [String] = []
            if l.mask != nil { said.append("mask") }
            if l.masksToBounds { said.append(l.cornerRadius > 0 ? "clips, corners \(Int(l.cornerRadius))" : "clips") }
            if l.opacity < 1 { said.append("opacity \(l.opacity)") }
            if l.shouldRasterize { said.append("rasterized") }
            if l.filters?.isEmpty == false || l.compositingFilter != nil { said.append("filter") }
            if !said.isEmpty { out.append("\(type(of: l)): \(said.joined(separator: ", "))") }
            layer = l.superlayer
        }
        return out.isEmpty ? "nothing round it clips, masks or fades" : out.reversed().joined(separator: "; ")
    }

    /// The frame as a sample to be shown at once, or at a time on the host's clock.
    static func sample(_ frame: Data, _ format: CMVideoFormatDescription, at time: CMTime? = nil) -> CMSampleBuffer? {
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: time ?? .invalid, decodeTimeStamp: .invalid)
        var block: CMBlockBuffer?, sample: CMSampleBuffer?, size = frame.count
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: size, blockAllocator: nil, customBlockSource: nil, offsetToData: 0,
                                                 dataLength: size, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr, let block else { return nil }
        _ = frame.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: size) }
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
                                        sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample) == noErr, let sample else { return nil }
        if time == nil, let first = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as NSArray?)?.firstObject as? NSMutableDictionary {
            first[kCMSampleAttachmentKey_DisplayImmediately as String] = true
        }
        return sample
    }

    /// With `-SillHDRLog 1`: how many times white the brightest of a stream's keyframe is, by a decoder of the test's own, so a
    /// picture that came with nothing over white is told from a screen that shows none of it. On `measures`; -1 for none.
    static func brightest(_ frame: Data, _ format: CMVideoFormatDescription) -> Double {
        let curve = HDRPicture.curve(format)
        var session: VTDecompressionSession?
        let wants = [kCVPixelBufferPixelFormatTypeKey: HDRPicture.decodedFormat] as CFDictionary
        guard curve.isOn, let sample = sample(frame, format),
              VTDecompressionSessionCreate(allocator: nil, formatDescription: format, decoderSpecification: nil, imageBufferAttributes: wants,
                                           outputCallback: nil, decompressionSessionOut: &session) == noErr, let session else { return -1 }
        defer { VTDecompressionSessionInvalidate(session) }
        var top = -1.0
        VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil) { _, _, image, _, _ in
            if let image { top = HDRPicture.brightest(image, curve: curve) }
        }
        VTDecompressionSessionWaitForAsynchronousFrames(session)
        return top
    }
    static let measures = DispatchQueue(label: "sill.hdrlog", qos: .utility)

    /// A stream's line, once a second while its picture is HDR (HEVCDisplayView.followScreen).
    @MainActor static func look(_ view: HEVCDisplayView) {
        guard !asked, view.showsHDR else { return }
        print("hdr: brightest in the frames \(view.brightest.map(HDRTestPlan.times) ?? "not measured yet")× white; \(screens(view.window)); \(device(view)); \(layers(view.layer)); \(parents(view))")
    }
}

struct HDRTestView: View {
    let client: StreamClient
    @StateObject private var run = HDRTestRun()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if run.step == .stream { streamScreen.padding(8) }
            HDRTestStage(run: run, client: client).allowsHitTesting(false)
            if run.asks { boxes } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(run.lines.enumerated()), id: \.offset) { Text($0.element) }
                    if let step = run.step { Text("Now: \(step.name)").bold() }
                }
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Color(white: 0.75))
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: run.step == nil ? .center : .bottomLeading)
            }
        }
    }

    /// The stream's own view of its own client, as StreamScreen's panel has it: the zoom, the panel's ground, its round
    /// corners and its rim (StreamScreen.liveContentArea).
    private var streamScreen: some View {
        ZStack { ZoomedStreamView(client: client, zoom: run.zoom, videoSize: client.videoSize) }
            .background(Palette.panel)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }

    /// The second part: every picture at once, each in a frame of the white all apps draw with, to be tapped where it is outshone.
    private var boxes: some View {
        GeometryReader { room in
            let across = room.size.width > room.size.height ? 4 : 2
            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    Text("Tap every box whose letters HDR shine brighter than its white frame. None is an answer too. Then Done.").font(.callout.bold())
                    Spacer()
                    Button("Done") { run.answered() }.buttonStyle(.borderedProminent)
                }
                .foregroundStyle(Color(white: 0.85))
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(Array(stride(from: 0, to: HDRTestPlan.boxes.count, by: across)), id: \.self) { first in
                        GridRow { ForEach(first ..< min(first + across, HDRTestPlan.boxes.count), id: \.self) { box($0 + 1) } }
                    }
                }
            }
            .padding(10)
        }
    }

    private func box(_ number: Int) -> some View {
        let chosen = run.tapped.contains(number)
        return ZStack {
            Color.white
            Group {
                if HDRTestPlan.boxes[number - 1] == .stream { streamScreen } else if let view = run.views[number] { HDRTestBox(view: view) }
            }
            .padding(6)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .topLeading) {
            Label("\(number)", systemImage: chosen ? "checkmark.circle.fill" : "circle")
                .font(.footnote.bold()).padding(4).background(chosen ? Color.green : Color(white: 0.3)).foregroundStyle(.white)
        }
        .contentShape(Rectangle())
        .onTapGesture { run.tap(number) }
        .accessibilityAddTraits(.isButton)
    }
}

/// One of the second part's pictures.
private struct HDRTestBox: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> HDRTestStage.Stage {
        let stage = HDRTestStage.Stage(frame: .zero)
        stage.addSubview(view)
        return stage
    }
    func updateUIView(_ uiView: HDRTestStage.Stage, context: Context) {}
}

struct HDRTestStage: UIViewRepresentable {
    let run: HDRTestRun
    let client: StreamClient

    func makeUIView(context: Context) -> Stage {
        let stage = Stage(frame: .zero)
        stage.start = { [run, client] in run.begin(on: $0, client: client) }
        return stage
    }
    func updateUIView(_ uiView: Stage, context: Context) {}

    final class Stage: UIView {
        var start: (@MainActor (Stage) -> Void)?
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

/// A picture on the screen: what draws it, what keeps it coming (`HDRTestPlan.rate` a second), and its end.
@MainActor
struct HDRTestPicture {
    var view: UIView
    var feed: () -> Void = {}
    var end: () -> Void = {}
}

@MainActor
final class HDRTestRun: ObservableObject {
    @Published private(set) var lines: [String] = []
    @Published private(set) var step: HDRTestPlan.Step?
    /// The second part: the boxes show and wait for taps.
    @Published private(set) var asks = false
    @Published private(set) var tapped: Set<Int> = []
    /// Its pictures, by their boxes' numbers.
    private(set) var views: [Int: UIView] = [:]
    let zoom = StreamZoomModel()
    /// The references' video, written on this device before the first picture.
    private var file: HDRTestFile?

    private func say(_ text: String) { print("hdrtest: " + text); lines.append(text) }
    func tap(_ box: Int) { if tapped.remove(box) == nil { tapped.insert(box) } }
    func answered() { asks = false }

    func begin(on stage: HDRTestStage.Stage, client: StreamClient) {
        UIApplication.shared.isIdleTimerDisabled = true
        Task {
            file = await HDRTestFile.make()
            try? await Task.sleep(for: .seconds(1))
            say("\(ClientStatsReporter.hardwareIdentifier), iOS \(UIDevice.current.systemVersion). \(HDRTest.device(stage)).")
            say(HDRTest.screens(stage.window))
            if file == nil { say("The test's video could not be written: its two references show nothing.") }
            var readings: [HDRTestPlan.Step: HDRTestPlan.Reading] = [:]
            for next in HDRTestPlan.Step.allCases {
                let before = await rest()
                step = next
                let most = await show(next, on: stage, client: client)
                step = nil
                let reading = HDRTestPlan.Reading(before: before, most: most)
                readings[next] = reading
                say(HDRTestPlan.line(next, reading))
            }
            let most = await ask(stage, client: client)
            say("All at once: iOS says \(HDRTestPlan.times(most))× white. " + HDRTest.screens(stage.window))
            say(HDRTestPlan.seen(tapped))
            say(HDRTestPlan.verdict(readings, tapped: tapped, most: most, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled))
            say("Done. Take a screenshot of this.")
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    /// The screen black until it has no room left, `HDRTestPlan.rests` at most; what it has then.
    private func rest() async -> Double {
        let began = CACurrentMediaTime()
        repeat { try? await Task.sleep(for: .milliseconds(100)) }
        while CACurrentMediaTime() - began < HDRTestPlan.leastRest || (HDRTest.room >= HDRTestPlan.given && CACurrentMediaTime() - began < HDRTestPlan.rests)
        return HDRTest.room
    }

    /// Shows a step's picture alone for its time, or until a moment after the screen has room; the most it had.
    private func show(_ step: HDRTestPlan.Step, on stage: HDRTestStage.Stage, client: StreamClient) async -> Double {
        guard let picture = make(step, client: client) else { return 1 }
        let placed = picture.view !== client.displayView
        if placed { picture.view.frame = stage.bounds; stage.addSubview(picture.view) }
        let began = CACurrentMediaTime()
        var most = 1.0, printed = 0, until = began + HDRTestPlan.shows
        while CACurrentMediaTime() < until {
            picture.feed()
            try? await Task.sleep(for: .seconds(1 / HDRTestPlan.rate))
            let had = most >= HDRTestPlan.given
            most = max(most, HDRTest.room)
            if !had, most >= HDRTestPlan.given { until = min(until, CACurrentMediaTime() + HDRTestPlan.afterRoom) }
            let second = Int(CACurrentMediaTime() - began)
            if second > printed { printed = second; print("hdrtest:   \(step.name): \(HDRTest.screens(stage.window))") }
        }
        print("hdrtest:   \(HDRTest.layers(picture.view.layer)); \(HDRTest.parents(picture.view))")
        picture.end()
        if placed { picture.view.removeFromSuperview() }
        return most
    }

    /// The second part: every picture at once until Done; the most room iOS said the screen had.
    private func ask(_ stage: HDRTestStage.Stage, client: StreamClient) async -> Double {
        var pictures: [HDRTestPicture] = []
        for (i, step) in HDRTestPlan.boxes.enumerated() {
            let made = step == nil ? HDRTestPicture(view: HDRTestReferences.still(plain: true)) : make(step!, client: client)
            guard let picture = made else { continue }
            pictures.append(picture)
            if step != .stream { views[i + 1] = picture.view }
        }
        asks = true
        let harness = (UserDefaults.standard.string(forKey: "SillHDRTestTap") ?? "").split(separator: ",").compactMap { Int($0) }
        let began = CACurrentMediaTime()
        var most = 1.0, printed = 0
        while asks {
            pictures.forEach { $0.feed() }
            try? await Task.sleep(for: .seconds(1 / HDRTestPlan.rate))
            most = max(most, HDRTest.room)
            let second = Int(CACurrentMediaTime() - began)
            if second > printed { printed = second; print("hdrtest:   all at once: \(HDRTest.screens(stage.window))") }
            if !harness.isEmpty, second >= 3 { harness.filter { $0 > 0 }.forEach(tap); answered() }
        }
        pictures.forEach { $0.end() }
        views = [:]
        return most
    }

    private func make(_ step: HDRTestPlan.Step, client: StreamClient) -> HDRTestPicture? {
        switch step {
        case .own: return .init(view: HDRTestReferences.still(plain: false))
        case .metal: return HDRTestReferences.metal()
        case .file: return file.map(HDRTestReferences.frames)
        case .player: return file.map(HDRTestReferences.player)
        case .bare, .timed, .sill, .stream, .streamHLG: break
        }
        let raw = step == .streamHLG ? HDRTestFrames.hlg : HDRTestFrames.pq
        guard let setData = Data(base64Encoded: raw.sets), let sets = ParameterSets(encoded: setData), let frame = Data(base64Encoded: raw.frame) else { return nil }
        if step == .bare || step == .timed {
            guard let format = HEVCDisplayView.format(sets) else { say("The frame's format was refused."); return nil }
            print("hdrtest:   \(HDRPicture.told(format))")
            let view = HDRTestVideoView()
            return .init(view: view, feed: {
                // A tenth of a second ahead on the host's clock, which the layer goes by with no timebase of its own.
                let at = step == .timed ? CMTimeAdd(CMClockGetTime(CMClockGetHostTimeClock()), CMTime(value: 1, timescale: 10)) : nil
                if let sample = HDRTest.sample(frame, format, at: at) { view.video.enqueue(sample) }
            }, end: { view.video.flushAndRemoveImage() })
        }
        // The view and the queue the stream uses: `apply` and `enqueue` off the main thread.
        let view = step == .stream ? client.displayView : HEVCDisplayView(frame: .zero)
        let queue = view.renderQueue ?? DispatchQueue(label: "sill.hdrtest")
        view.renderQueue = queue
        queue.async { view.apply(sets) }
        return .init(view: view, feed: { queue.async { view.enqueue(frame, isKeyframe: true) } }, end: { queue.async { view.clear() } })
    }
}
#endif
