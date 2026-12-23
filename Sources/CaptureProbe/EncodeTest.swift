import Foundation
import ScreenCaptureKit
import CoreMedia
import CoreVideo
import VideoToolbox
import QuartzCore
import AppKit

// CaptureProbe <window> [seconds] --enc [--v=a,b,…]: one real window captured as Sill captures it (420f, 2×, 120 asked)
// and each frame encoded as Sill encodes it (hardware HEVC, real time, one frame inside the encoder at a time, a
// newer frame dropped while it is busy), timed from the hand-over to the output (2026-12-22: in real use Sill's
// encoder gets through about 180 million pixels a second, a third of what the same chip does on generated frames).
// Variants, with commas: strip (the captured frame's attachments removed before the encoder sees it), tag709 (its
// colour attachments set to Rec. 709), copy (its planes copied into a buffer of this tool's own), cs709 / nocs (the
// capture's colour space Rec. 709 / not set, in place of sRGB), matrix709 (the capture's YCbCr matrix said),
// enc709 (the session told Rec. 709 primaries, transfer and matrix), ready (expected and maximum rate 240),
// bgra (captured as BGRA), x1 (captured at 1×), q3 (queue depth 3 in place of 5).
final class EncTester: NSObject, SCStreamOutput, SCStreamDelegate {
    let session: VTCompressionSession
    let v: Set<String>
    let width: Int, height: Int
    private let lock = NSLock()
    /// Frames inside the encoder; "two" and "three" let that many be inside at once (Sill: one).
    private var inside = 0
    private(set) var times: [Double] = []
    private(set) var captured = 0, dropped = 0, encoded = 0, errors = 0
    private var described = false
    private var submittedCount = 0
    private var startedAt = 0.0, sparseCount = 0, warming = false
    private var pool: CVPixelBufferPool?

    init(width: Int, height: Int, fps: Int, mbps: Int, variants: Set<String>) throws {
        self.width = width; self.height = height; v = variants
        var s: VTCompressionSession?
        let st = VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height), codecType: kCMVideoCodecType_HEVC,
                                            encoderSpecification: nil, imageBufferAttributes: nil, compressedDataAllocator: nil,
                                            outputCallback: nil, refcon: nil, compressionSessionOut: &s)
        guard st == noErr, let s else { throw NSError(domain: "enc", code: Int(st)) }
        session = s
        func set(_ k: CFString, _ val: CFTypeRef) { VTSessionSetProperty(s, key: k, value: val) }
        set(kVTCompressionPropertyKey_RealTime, kCFBooleanTrue)
        set(kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_HEVC_Main_AutoLevel)
        set(kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse)
        set(kVTCompressionPropertyKey_MaxKeyFrameInterval, (fps * 4) as CFNumber)
        set(kVTCompressionPropertyKey_ExpectedFrameRate, (variants.contains("ready") ? 240 : fps) as CFNumber)
        if variants.contains("ready"), #available(macOS 15.0, *) { set(kVTCompressionPropertyKey_MaximumRealTimeFrameRate, 240 as CFNumber) }
        let bitrate = mbps * 1_000_000
        set(kVTCompressionPropertyKey_AverageBitRate, bitrate as CFNumber)
        set(kVTCompressionPropertyKey_DataRateLimits, [bitrate / 8, 1] as CFArray)
        if variants.contains("enc709") {
            set(kVTCompressionPropertyKey_ColorPrimaries, kCVImageBufferColorPrimaries_ITU_R_709_2)
            set(kVTCompressionPropertyKey_TransferFunction, kCVImageBufferTransferFunction_ITU_R_709_2)
            set(kVTCompressionPropertyKey_YCbCrMatrix, kCVImageBufferYCbCrMatrix_ITU_R_709_2)
        }
        VTCompressionSessionPrepareToEncodeFrames(s)
        var hw: CFTypeRef?
        VTSessionCopyProperty(s, key: kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder, allocator: nil, valueOut: &hw)
        print("   session \(width)×\(height), hardware: \(hw.map { "\($0)" } ?? "?")")
    }

    private func fourCC(_ t: OSType) -> String {
        let b = [UInt8((t >> 24) & 255), UInt8((t >> 16) & 255), UInt8((t >> 8) & 255), UInt8(t & 255)]
        return String(bytes: b, encoding: .ascii) ?? "\(t)"
    }

    private func describe(_ pb: CVPixelBuffer) {
        let att = (CVBufferCopyAttachments(pb, .shouldPropagate) as? [String: Any]) ?? [:]
        let colour = att.filter { $0.key.contains("Color") || $0.key.contains("Transfer") || $0.key.contains("Matrix") || $0.key.contains("Gamma") }
            .map { "\($0.key.replacingOccurrences(of: "CVImageBuffer", with: "")): \($0.value)" }.sorted().joined(separator: "; ")
        var surface = "no IOSurface"
        if let s = CVPixelBufferGetIOSurface(pb)?.takeUnretainedValue() {
            surface = "IOSurface \(IOSurfaceGetWidth(s))×\(IOSurfaceGetHeight(s)), \(IOSurfaceGetPlaneCount(s)) planes, format \(fourCC(IOSurfaceGetPixelFormat(s))), in use \(IOSurfaceIsInUse(s))"
        }
        print("   first frame: \(fourCC(CVPixelBufferGetPixelFormatType(pb))) \(CVPixelBufferGetWidth(pb))×\(CVPixelBufferGetHeight(pb)), rows \(CVPixelBufferGetBytesPerRowOfPlane(pb, 0)) and \(CVPixelBufferGetBytesPerRowOfPlane(pb, 1)) bytes; \(surface)")
        print("   its colour attachments: \(colour.isEmpty ? "none" : colour); \(att.count) attachments in all")
    }

    private func copied(_ src: CVPixelBuffer) -> CVPixelBuffer? {
        if pool == nil {
            let attrs: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: CVPixelBufferGetPixelFormatType(src),
                                          kCVPixelBufferWidthKey: CVPixelBufferGetWidth(src), kCVPixelBufferHeightKey: CVPixelBufferGetHeight(src),
                                          kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
            CVPixelBufferPoolCreate(nil, nil, attrs as CFDictionary, &pool)
        }
        guard let pool else { return nil }
        var out: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out)
        guard let out else { return nil }
        CVPixelBufferLockBaseAddress(src, .readOnly); CVPixelBufferLockBaseAddress(out, [])
        for p in 0 ..< max(1, CVPixelBufferGetPlaneCount(src)) {
            guard let a = CVPixelBufferGetBaseAddressOfPlane(src, p), let b = CVPixelBufferGetBaseAddressOfPlane(out, p) else { continue }
            let rows = CVPixelBufferGetHeightOfPlane(src, p), sa = CVPixelBufferGetBytesPerRowOfPlane(src, p), sb = CVPixelBufferGetBytesPerRowOfPlane(out, p)
            if sa == sb { memcpy(b, a, sa * rows) } else { for r in 0 ..< rows { memcpy(b + r * sb, a + r * sa, min(sa, sb)) } }
        }
        CVPixelBufferUnlockBaseAddress(out, []); CVPixelBufferUnlockBaseAddress(src, .readOnly)
        return out
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let a = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = a.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        lock.lock()
        // sparse: for the first 5 s only every 30th frame is handed over (a desktop where little repaints); the
        // figures count from then on.
        if v.contains("sparse") {
            if startedAt == 0 { startedAt = CACurrentMediaTime() }
            if CACurrentMediaTime() - startedAt < 5 {
                sparseCount += 1
                if sparseCount % 30 != 1 || inside > 0 { lock.unlock(); return }
                warming = true
            } else if warming { warming = false; times.removeAll(); captured = 0; dropped = 0; encoded = 0 }
        }
        captured += 1
        let first = !described; described = true
        if inside >= (v.contains("three") ? 3 : v.contains("two") ? 2 : 1) { dropped += 1; lock.unlock(); return }
        inside += 1
        lock.unlock()
        if first { describe(pb) }
        var frame = pb
        if v.contains("strip") { CVBufferRemoveAllAttachments(pb) }
        if v.contains("tag709") {
            CVBufferSetAttachment(pb, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
            CVBufferSetAttachment(pb, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
            CVBufferSetAttachment(pb, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        }
        if v.contains("copy"), let c = copied(pb) { frame = c }
        let t0 = CACurrentMediaTime()
        // pts240 / ptseven: the stamps the encoder sees run evenly at 240 or 120 a second, whenever the frames really came.
        submittedCount += 1
        var pts = CMSampleBufferGetPresentationTimeStamp(sb)
        if v.contains("pts240") { pts = CMTime(value: CMTimeValue(submittedCount), timescale: 240) }
        if v.contains("ptseven") { pts = CMTime(value: CMTimeValue(submittedCount), timescale: 120) }
        if v.contains("pts480") { pts = CMTime(value: CMTimeValue(submittedCount), timescale: 480) }
        let duration: CMTime = v.contains("dur") ? CMTime(value: 1, timescale: 240) : .invalid
        let status = VTCompressionSessionEncodeFrame(session, imageBuffer: frame, presentationTimeStamp: pts,
                                                     duration: duration, frameProperties: nil, infoFlagsOut: nil) { [weak self] status, _, out in
            guard let self else { return }
            let ms = (CACurrentMediaTime() - t0) * 1000
            self.lock.lock()
            if status == noErr, out != nil { self.encoded += 1; self.times.append(ms) } else { self.errors += 1 }
            self.inside -= 1
            self.lock.unlock()
        }
        if status != noErr { lock.lock(); errors += 1; inside -= 1; lock.unlock() }
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) { print("   stream stopped: \(error.localizedDescription)") }

    func report(name: String, seconds: Double) {
        lock.lock(); let t = times.sorted(); let c = captured, e = encoded, d = dropped, x = errors; lock.unlock()
        // The first half second is the session warming up.
        func pick(_ q: Double) -> Double { t.isEmpty ? 0 : t[min(t.count - 1, Int(Double(t.count) * q))] }
        let mp = Double(width * height) / 1e6
        print(String(format: "RESULT %-22@ captured %5.1f fps  encoded %5.1f fps  dropped %4d  errors %d  encode ms p50 %5.1f p95 %5.1f  => %4.0f Mpx/s out, %4.0f Mpx/s possible",
                     name as NSString, Double(c) / seconds, Double(e) / seconds, d, x, pick(0.5), pick(0.95), Double(e) / seconds * mp, pick(0.5) > 0 ? 1000 / pick(0.5) * mp : 0))
    }
}

@MainActor
func runEncodeTest(window w: SCWindow, seconds: Double) async {
    let arg = CommandLine.arguments.first { $0.hasPrefix("--v=") }.map { String($0.dropFirst(4)) } ?? "sill"
    let mbps = CommandLine.arguments.first { $0.hasPrefix("--mbps=") }.flatMap { Int($0.dropFirst(7)) } ?? 300
    for name in arg.split(separator: "/").map(String.init) {
        let v = Set(name.split(separator: ",").map(String.init))
        do {
            let cfg = SCStreamConfiguration()
            let scale = v.contains("x1") ? 1 : 2
            cfg.width = (Int(w.frame.width) * scale) & ~1; cfg.height = (Int(w.frame.height) * scale) & ~1
            cfg.pixelFormat = v.contains("bgra") ? kCVPixelFormatType_32BGRA : kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            cfg.minimumFrameInterval = CMTime(value: 1, timescale: 120)
            cfg.queueDepth = v.contains("q3") ? 3 : 5
            cfg.showsCursor = false
            if v.contains("cs709") { cfg.colorSpaceName = CGColorSpace.itur_709 } else if !v.contains("nocs") { cfg.colorSpaceName = CGColorSpace.sRGB }
            if v.contains("matrix709") { cfg.colorMatrix = CGDisplayStream.yCbCrMatrix_ITU_R_709_2 }
            // display / displaycrop: captured as Sill captures a Desktop: the whole display the window is on, at the
            // display's own pixels; or that display cropped to the window's frame (sourceRect) at 2×, as Sill does for
            // a picture on its Virtual Desktop.
            var filter = SCContentFilter(desktopIndependentWindow: w)
            if v.contains("display") || v.contains("displaycrop") {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                let mid = CGPoint(x: w.frame.midX, y: w.frame.midY)
                guard let d = content.displays.first(where: { $0.frame.contains(mid) }) ?? content.displays.first else { print("no display"); continue }
                filter = SCContentFilter(display: d, excludingWindows: [])
                if v.contains("displaycrop") {
                    cfg.sourceRect = CGRect(x: w.frame.minX - d.frame.minX, y: w.frame.minY - d.frame.minY, width: w.frame.width, height: w.frame.height)
                    cfg.ignoreShadowsDisplay = true
                } else {
                    let mode = CGDisplayCopyDisplayMode(d.displayID)
                    cfg.width = (mode?.pixelWidth ?? d.width) & ~1; cfg.height = (mode?.pixelHeight ?? d.height) & ~1
                }
                print("   display \(d.displayID): \(d.width)×\(d.height) points, mode \(CGDisplayCopyDisplayMode(d.displayID).map { "\($0.pixelWidth)×\($0.pixelHeight) at \($0.refreshRate) Hz" } ?? "?")")
            }
            // vd: a virtual display like Sill's Virtual Desktop for an iPhone Duo (1402×850 points at 2×, 120 Hz), made
            // by Sill's own VirtualDisplay code, with a window of this tool's own on it that moves every frame, captured
            // as Sill captures a Desktop. Never the main display; removed at the end of the run. (Noah, 2026-12-22:
            // "Run your tests on a virtual desktop so you can achieve the 120fps and have a like for like scenario".)
            var stage: VirtualStage?
            if v.contains("vd") {
                let mainBefore = CGMainDisplayID()
                // AppKit and the display are made on the main thread, with the app's connection to the window server up
                // first (as VirtualDisplayProbe does); main.swift runs NSApplication for this variant.
                let made = try await MainActor.run { () throws -> VirtualStage in
                    _ = NSApplication.shared
                    return VirtualStage(display: try VirtualDisplay(name: "Sill Encoder Test", widthPt: 1402, heightPt: 850, scale: 2, refreshHz: 120, serialNum: 0xE2C0))
                }
                stage = made
                let online = await made.display.waitUntilOnline(timeout: 4)
                guard online, CGMainDisplayID() == mainBefore else {
                    print("   the virtual display did not come up as asked (online \(online), main display changed \(CGMainDisplayID() != mainBefore); modes: \(made.display.availableModes().prefix(4).joined(separator: " | "))): removed, nothing run")
                    made.finish(); stage = nil; continue
                }
                await MainActor.run { made.show(still: v.contains("still")) }
                try? await Task.sleep(nanoseconds: 500_000_000)
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let d = content.displays.first(where: { $0.displayID == made.display.displayID }) else {
                    print("   ScreenCaptureKit does not list the virtual display: removed"); made.finish(); stage = nil; continue
                }
                filter = SCContentFilter(display: d, excludingWindows: [])
                cfg.width = 2804; cfg.height = 1700
                let b = made.display.bounds
                print("   virtual display \(made.display.displayID): \(Int(b.width))×\(Int(b.height)) points at x \(Int(b.minX)), mode \(CGDisplayCopyDisplayMode(made.display.displayID).map { "\($0.pixelWidth)×\($0.pixelHeight) at \($0.refreshRate) Hz" } ?? "?"); main display unchanged")
            }
            defer { if let stage { stage.finish() } }
            print("variant \(name): capture \(cfg.width)×\(cfg.height) at 120 asked, \(mbps) Mbit/s")
            let tester = try EncTester(width: cfg.width, height: cfg.height, fps: 120, mbps: mbps, variants: v)
            // idle2: a second full-size hardware session kept open and unused, as Sill keeps a spare. busy2: a second
            // full-size session that encodes a burst of 7 frames every 2 s, as Sill's speed probe does.
            var second: EncTester?
            var burst: DispatchSourceTimer?
            if v.contains("idle2") || v.contains("busy2") {
                second = try EncTester(width: cfg.width, height: cfg.height, fps: 120, mbps: mbps, variants: [])
            }
            if v.contains("busy2"), let second {
                var pb: CVPixelBuffer?
                let attrs: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
                CVPixelBufferCreate(nil, cfg.width, cfg.height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, attrs as CFDictionary, &pb)
                let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "probe.second"))
                var n: Int64 = 0
                t.schedule(deadline: .now() + 0.5, repeating: 2.0)
                t.setEventHandler {
                    guard let pb else { return }
                    for _ in 0 ..< 7 {
                        n += 1
                        VTCompressionSessionEncodeFrame(second.session, imageBuffer: pb, presentationTimeStamp: CMTime(value: n, timescale: 60),
                                                        duration: .invalid, frameProperties: nil, infoFlagsOut: nil) { _, _, _ in }
                    }
                    VTCompressionSessionCompleteFrames(second.session, untilPresentationTimeStamp: .invalid)
                }
                t.resume(); burst = t
            }
            defer { burst?.cancel(); if let second { VTCompressionSessionInvalidate(second.session) } }
            let stream = SCStream(filter: filter, configuration: cfg, delegate: tester)
            try stream.addStreamOutput(tester, type: .screen, sampleHandlerQueue: DispatchQueue(label: "probe.enc"))
            try await stream.startCapture()
            try await Task.sleep(for: .seconds(seconds))
            try await stream.stopCapture()
            VTCompressionSessionCompleteFrames(tester.session, untilPresentationTimeStamp: .invalid)
            tester.report(name: name, seconds: v.contains("sparse") ? max(0.1, seconds - 5) : seconds)
            VTCompressionSessionInvalidate(tester.session)
            try await Task.sleep(for: .milliseconds(400))
        } catch { print("variant \(name): error \(error)") }
    }
}


/// A virtual display like Sill's Virtual Desktop for an iPhone Duo, with a window of this tool's own that moves on every
/// frame, for the "vd" variant. Everything here runs on the main thread.
final class VirtualStage: @unchecked Sendable {
    let display: VirtualDisplay
    private var window: NSWindow?
    private var timer: DispatchSourceTimer?
    private var frames = 0
    init(display: VirtualDisplay) { self.display = display }
    static let skip = CommandLine.arguments.first { $0.hasPrefix("--skip=") }.flatMap { Int($0.dropFirst(7)) } ?? 0

    /// `--link`'s CADisplayLink (macOS 14).
    private var link: AnyObject?

    func show(still: Bool) {
        let id = display.displayID
        let b = display.bounds
        let screen = NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == id }
        guard let rect = screen?.frame else { print("   no NSScreen for the virtual display (bounds \(b)); no window shown"); return }
        let win = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.level = .normal
        let view = NSView(frame: NSRect(origin: .zero, size: rect.size)); view.wantsLayer = true
        let back = CAGradientLayer(); back.frame = view.bounds
        back.colors = [NSColor.systemIndigo.cgColor, NSColor.systemTeal.cgColor, NSColor.systemOrange.cgColor, NSColor.black.cgColor]
        view.layer?.addSublayer(back)
        var bars: [CALayer] = []
        for i in 0 ..< 24 {
            let bar = CALayer(); bar.backgroundColor = NSColor(hue: CGFloat(i) / 24, saturation: 0.8, brightness: 0.9, alpha: 1).cgColor
            bar.frame = CGRect(x: 0, y: CGFloat(i) * rect.height / 24, width: 90, height: rect.height / 24 - 4)
            view.layer?.addSublayer(bar); bars.append(bar)
        }
        win.contentView = view; win.setFrame(rect, display: true); win.orderFrontRegardless()
        window = win
        guard !still else { return }
        // --link: moved by the window's own display link, as an app draws (a browser's requestAnimationFrame): once a refresh, in
        // step with it, at the rate macOS tells the app; its draws are printed every second.
        if CommandLine.arguments.contains("--link"), #available(macOS 14.0, *) {
            let mover = LinkMover { [weak self] in
                guard let self else { return }
                self.frames += 1
                CATransaction.begin(); CATransaction.setDisableActions(true)
                for (i, bar) in bars.enumerated() {
                    bar.position.x = (CGFloat(self.frames) * CGFloat(4 + (i % 5) * 3)).truncatingRemainder(dividingBy: rect.width)
                }
                CATransaction.commit()
            }
            let link = view.displayLink(target: mover, selector: #selector(LinkMover.tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 120, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)       // it keeps its target
            self.link = link
            return
        }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now(), repeating: .microseconds(8_333), leeway: .microseconds(200))
        t.setEventHandler { [weak self] in
            guard let self else { return }
            // --skip=N: N in a hundred ticks move nothing, so the display repaints irregularly, as under a dragged window.
            if VirtualStage.skip > 0, Int.random(in: 0 ..< 100) < VirtualStage.skip { return }
            self.frames += 1
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for (i, bar) in bars.enumerated() {
                let speed = CGFloat(4 + (i % 5) * 3)
                bar.position.x = (CGFloat(self.frames) * speed).truncatingRemainder(dividingBy: rect.width)
            }
            CATransaction.commit()
        }
        t.resume(); timer = t
    }

    /// From any thread: the display is removed at once (its window goes with it), the window and timer on the main thread
    /// when it next turns. Not waited for: waiting on the main thread from here hung the tool on 2026-12-22.
    func finish() {
        display.destroy()
        DispatchQueue.main.async { (self.link as? CADisplayLink)?.invalidate(); self.link = nil; self.timer?.cancel(); self.timer = nil; self.window?.close(); self.window = nil }
        print("   virtual display removed; online displays now \(Self.onlineCount())")
    }

    static func onlineCount() -> Int { var n: UInt32 = 0; CGGetOnlineDisplayList(0, nil, &n); return Int(n) }
}

/// `--link`: what a display link calls at each refresh, and how many a second it was called.
final class LinkMover: NSObject {
    private let move: () -> Void
    private var draws = 0, since = CACurrentMediaTime()
    init(move: @escaping () -> Void) { self.move = move }
    @objc func tick(_ link: CADisplayLink) {
        move()
        draws += 1
        let now = CACurrentMediaTime()
        if now - since >= 1 { print("   app: \(draws) draws a second"); draws = 0; since = now }
    }
}
