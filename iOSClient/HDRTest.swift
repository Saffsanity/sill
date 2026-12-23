#if DEBUG
import AVFoundation
import CoreMedia
import StreamProtocol
import SwiftUI
import UIKit
import VideoToolbox

/// `-SillHDRTest 1` (Noah, 2026-12-23: "I can't see the HDR in the right square"): whether this device's screen goes over white
/// for Sill, with no Mac and no network in it, and what stands in the way if not. The letters HDR at 4 times white in a white
/// square, one picture after another (HDRTestPlan.Step) for under a minute, by Sill's own frames and view, iOS's bare video layer
/// and iOS's own HDR picture; for each the most room iOS gave the screen; then what that means. All of it stays on the screen,
/// for one screenshot, and prints as "hdrtest: …". DEBUG builds only.
enum HDRTest {
    static var asked: Bool { UserDefaults.standard.bool(forKey: "SillHDRTest") }
    /// `-SillHDRLog 1`: a stream's own line, once a second while an HDR picture shows (`look`).
    static let logs = UserDefaults.standard.bool(forKey: "SillHDRLog")

    /// Every screen iOS knows of here, in a line: the room now and at most, the brightness, whether it is captured.
    @MainActor static func screens(_ window: UIWindow?) -> String {
        var all = [UIScreen.main]
        for s in UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.screen }) where !all.contains(where: { $0 === s }) { all.append(s) }
        return all.enumerated().map { i, s in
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

    /// The frame as a sample to be shown at once.
    static func sample(_ frame: Data, _ format: CMVideoFormatDescription) -> CMSampleBuffer? {
        var block: CMBlockBuffer?, sample: CMSampleBuffer?, size = frame.count
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: size, blockAllocator: nil, customBlockSource: nil, offsetToData: 0,
                                                 dataLength: size, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr, let block else { return nil }
        _ = frame.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: size) }
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil,
                                        sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample) == noErr, let sample else { return nil }
        if let first = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as NSArray?)?.firstObject as? NSMutableDictionary {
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
            // The stream's own view of its own client, as StreamScreen's panel has it: the zoom, the panel's ground, its round
            // corners and its rim (StreamScreen.liveContentArea).
            if run.step == .stream || run.step == .streamHLG {
                ZStack { ZoomedStreamView(client: client, zoom: run.zoom, videoSize: client.videoSize) }
                    .background(Palette.panel)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
                    .padding(8)
            }
            HDRTestStage(run: run, client: client).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(run.lines.enumerated()), id: \.offset) { Text($0.element) }
                if let step = run.step { Text("Now: \(step.name). Do the letters HDR shine brighter than the white?").bold() }
            }
            .font(.footnote.monospacedDigit())
            .foregroundStyle(Color(white: 0.75))
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: run.step == nil ? .center : .bottomLeading)
        }
    }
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

/// iOS's video layer with nothing set on it but how it fits.
private final class BareVideoView: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var video: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
}

@MainActor
final class HDRTestRun: ObservableObject {
    @Published private(set) var lines: [String] = []
    @Published private(set) var step: HDRTestPlan.Step?
    let zoom = StreamZoomModel()

    private func say(_ text: String) { print("hdrtest: " + text); lines.append(text) }

    func begin(on stage: HDRTestStage.Stage, client: StreamClient) {
        UIApplication.shared.isIdleTimerDisabled = true
        Task {
            try? await Task.sleep(for: .seconds(1))
            say("\(ClientStatsReporter.hardwareIdentifier), iOS \(UIDevice.current.systemVersion). \(HDRTest.device(stage)).")
            say(HDRTest.screens(stage.window))
            var readings: [HDRTestPlan.Step: HDRTestPlan.Reading] = [:]
            for next in HDRTestPlan.Step.allCases {
                let before = await rest(stage)
                step = next
                let most = await show(next, on: stage, client: client)
                step = nil
                let reading = HDRTestPlan.Reading(before: before, most: most)
                readings[next] = reading
                say(HDRTestPlan.line(next, reading))
            }
            say(HDRTestPlan.verdict(readings, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled))
            say("Done. Take a screenshot of this.")
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func room(_ stage: UIView) -> Double { Double(stage.window?.windowScene?.screen.currentEDRHeadroom ?? 1) }

    /// The screen black until it has no room left, `HDRTestPlan.rests` at most; what it has then.
    private func rest(_ stage: UIView) async -> Double {
        let began = CACurrentMediaTime()
        repeat { try? await Task.sleep(for: .milliseconds(100)) }
        while CACurrentMediaTime() - began < HDRTestPlan.leastRest || (room(stage) >= HDRTestPlan.given && CACurrentMediaTime() - began < HDRTestPlan.rests)
        return room(stage)
    }

    /// Shows a step's picture for its time, twenty frames a second as a stream would send them; the most room the screen had.
    private func show(_ step: HDRTestPlan.Step, on stage: HDRTestStage.Stage, client: StreamClient) async -> Double {
        let raw = step == .streamHLG ? HDRTestFrames.hlg : HDRTestFrames.pq
        guard let setData = Data(base64Encoded: raw.sets), let sets = ParameterSets(encoded: setData), let frame = Data(base64Encoded: raw.frame) else { return 1 }
        var feed: () -> Void = {}, end: () -> Void = {}, shown: UIView = stage
        switch step {
        case .own:
            let view = UIImageView(image: Self.still())
            view.contentMode = .scaleAspectFit
            if #available(iOS 17.0, *) { view.preferredImageDynamicRange = .high }
            shown = view
            print("hdrtest:   iOS takes it for \(view.image?.isHighDynamicRange == true ? "HDR" : "an ORDINARY picture")")
        case .bare:
            let view = BareVideoView()
            view.video.videoGravity = .resizeAspect
            guard let format = HEVCDisplayView.format(sets) else { say("The frame's format was refused."); return 1 }
            print("hdrtest:   \(HDRPicture.told(format))")
            feed = { if let sample = HDRTest.sample(frame, format) { view.video.enqueue(sample) } }
            shown = view
        case .before, .sill, .stream, .streamHLG:
            // The view and the queue the stream uses: `apply` and `enqueue` off the main thread.
            let inScreen = step == .stream || step == .streamHLG
            let view = inScreen ? client.displayView : HEVCDisplayView(frame: stage.bounds)
            let queue = view.renderQueue ?? DispatchQueue(label: "sill.hdrtest")
            view.renderQueue = queue
            view.asksOnlyTheNewerWay = step == .before
            queue.async { view.apply(sets) }
            feed = { queue.async { view.enqueue(frame, isKeyframe: true) } }
            end = { queue.async { view.clear() } }
            shown = view
        }
        let placed = shown !== stage && shown !== client.displayView
        if placed { shown.frame = stage.bounds; stage.addSubview(shown) }
        try? await Task.sleep(for: .milliseconds(200))
        let began = CACurrentMediaTime()
        var most = 1.0, printed = 0
        while CACurrentMediaTime() - began < HDRTestPlan.shows {
            feed()
            try? await Task.sleep(for: .milliseconds(50))
            most = max(most, room(stage))
            let second = Int(CACurrentMediaTime() - began)
            if second > printed { printed = second; print("hdrtest:   \(step.name): \(HDRTest.screens(stage.window))") }
        }
        print("hdrtest:   \(HDRTest.layers(shown.layer)); \(HDRTest.parents(shown))")
        end()
        if placed { shown.removeFromSuperview() }
        return most
    }

    /// The same picture as an image in PQ, which iOS shows in HDR by itself.
    private static func still() -> UIImage? {
        let w = 640, h = 384
        func code(_ times: Double) -> UInt16 {
            let y = pow(times * 100 / 10_000, 2610.0 / 16384)
            return UInt16((pow((3424.0 / 4096 + 2413.0 / 128 * y) / (1 + 2392.0 / 128 * y), 2523.0 / 32) * 65535).rounded())
        }
        let codes = HDRTestPlan.picture(width: w, height: h).flatMap { t in let c = code(t); return [c, c, c, UInt16.max] }
        let data = codes.withUnsafeBytes { Data($0) }
        guard let space = CGColorSpace(name: CGColorSpace.itur_2100_PQ), let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(width: w, height: h, bitsPerComponent: 16, bitsPerPixel: 64, bytesPerRow: w * 8, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: image)
    }
}
#endif
