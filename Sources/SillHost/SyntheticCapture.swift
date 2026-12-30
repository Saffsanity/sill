import Foundation
import CoreVideo
import CoreMedia
import CoreGraphics
import ImageIO
import CoreText
import ScreenCaptureKit
import StreamProtocol

/// `SillHost --synthetic`: a moving test pattern stands in for ScreenCaptureKit, so the encoder,
/// its software fallback and the network path can be exercised without Screen Recording.
/// Diagnostics only; the coordinator uses it for the Desktop source in that mode.
/// `pool` and `frameIndex` live on `queue`; `timer` is touched only by the main actor.
///
/// TEST ONLY: `SILL_TEST_PATTERN=noise` adds a square of random pixels, new every frame, so what the
/// encoder puts out follows its bitrate: the sweeping bar alone compresses to about 56 kbit/s on the
/// software encoder whatever the quality, and a link's end-to-end tests need a stream that picking a
/// lower quality makes smaller (docs/remote-bundle-plan.md, H12 and S3). Read once; this type runs
/// only on a --synthetic host.
///
/// TEST ONLY: `SILL_TEST_PATTERN=picture:<path>` shows that picture (any image ImageIO reads), still,
/// filling the frame and cropped to its shape, in place of the grey ground and its bar: a Desktop
/// that looks like one, for photographs of the device (docs/iphone-duo-plan.md). A picture that does
/// not load gives the pattern, with one line.
///
/// TEST ONLY: `label` (the coordinator's, under SILL_TEST_DISPLAYS: "display 2 of 3 (DELL U2723QE)") is
/// drawn in the top-left corner of every frame, white on black, so a photo or a look at the device shows
/// which test stop the Desktop is on (DesktopDisplaysHook).
///
/// TEST ONLY: `SILL_TEST_STILL_AFTER=<s>` delivers no frame from s seconds after a capture starts, as
/// a window that stopped changing (ScreenCaptureKit sends a frame only when it repaints): what a
/// device got last is all it gets until a keyframe is asked for, which the encoder makes from the
/// last frame (HEVCEncoder.requestKeyframe). For the picture's recovery (issue #101, kind 44).
///
/// TEST ONLY: `SILL_TEST_PATTERN_HZ=<24 to 240>` draws the pattern at that rate, as a display refreshing at it with something
/// moving on every refresh, each frame stamped with its refresh's time, and holds it to the stream's rate as a real capture is
/// (CappedFrames, EvenCap): 60 or 30 of 120 a second, seen in the stats line's `cap.complete`, `cap.leftOut` and `cap.gap`.
/// The rate stands for a display of Sill's own. `SILL_TEST_PATTERN_HZ=display`: the refresh rate of the display shown
/// (SILL_TEST_DISPLAYS' stop, the said Virtual Desktop) and whose it is: a faster one of the Mac's own gives the stream's
/// rate and no more, as ScreenCaptureKit asked for it does.
final class SyntheticCapture: @unchecked Sendable {   // state is confined to `queue` (see above)
    /// `SILL_TEST_PATTERN_HZ`'s rate.
    static let patternHz: Double? = ProcessInfo.processInfo.environment["SILL_TEST_PATTERN_HZ"].flatMap(Double.init).flatMap { (24...240).contains($0) ? $0 : nil }
    /// `SILL_TEST_PATTERN_HZ=display`.
    static let patternAtDisplay = ProcessInfo.processInfo.environment["SILL_TEST_PATTERN_HZ"] == "display"
    static let noise: Bool = ProcessInfo.processInfo.environment["SILL_TEST_PATTERN"] == "noise"
    /// `SILL_TEST_STILL_AFTER`'s seconds.
    static let stillAfter: Double? = ProcessInfo.processInfo.environment["SILL_TEST_STILL_AFTER"].flatMap(Double.init).flatMap { $0 >= 0 ? $0 : nil }
    /// `SILL_TEST_PATTERN=picture:<path>`'s path.
    static let picturePath: String? = {
        guard let raw = ProcessInfo.processInfo.environment["SILL_TEST_PATTERN"], raw.hasPrefix("picture:") else { return nil }
        return String(raw.dropFirst("picture:".count))
    }()
    var onFrame: ((CVPixelBuffer, CMTime, _ handed: CFTimeInterval) -> Void)?
    /// What the next `start` draws on its frames (TEST ONLY, SILL_TEST_DISPLAYS); nil for nothing. Set by
    /// the main actor while stopped.
    var label: String?
    private let queue = DispatchQueue(label: "sill.synthetic", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var pool: CVPixelBufferPool?
    private var frameIndex = 0
    private var fps = 60
    private var startedAt: TimeInterval = 0
    private var tenBit: HDRTestFrame?
    /// The pattern's frames held to the stream's rate, the refresh rate they are stamped at and the first one's time, under
    /// SILL_TEST_PATTERN_HZ. On `queue`.
    private var capped: CappedFrames?
    private var refreshHz: Double?
    private var firstTick: Double?
    /// The picture's planes at the frame's size (`SILL_TEST_PATTERN=picture:`), nil for the pattern.
    private var picture: SyntheticPicture?
    /// `label`'s luma, drawn once at `start`, nil for none.
    private var drawnLabel: SyntheticLabel?

    /// TEST ONLY (SILL_TEST_SYNTHETIC_DISPLAY=<display ID>, a --synthetic host, 2026-12-22): the "pattern" is the capture
    /// of that display, taken as Sill takes a Desktop (420f, sRGB, the frames' own timestamps), so a loopback test host
    /// runs Sill's whole pipeline on real captured frames, such as a 120 Hz virtual display a test tool made.
    static let fromDisplay: CGDirectDisplayID? = ProcessInfo.processInfo.environment["SILL_TEST_SYNTHETIC_DISPLAY"].flatMap { UInt32($0) }
    private var feed: DisplayFeed?

    /// `displayHz` and `sills`: the display the pattern stands for, its refresh rate and whether it is Sill's own.
    /// `hdr` (TEST ONLY, SILL_TEST_HDR): each frame drawn as ever, then turned into a 10-bit one in that curve (HDRTestFrame).
    func start(width: Int, height: Int, fps: Int, displayHz: Double? = nil, sills: Bool = false, hdr: HDRChoice = .off) {
        if let id = Self.fromDisplay {
            let feed = DisplayFeed { [weak self] in self?.onFrame?($0, $1, $2) }
            self.feed = feed
            feed.start(display: id, width: width, height: height, fps: fps)
            return
        }
        timer?.cancel()
        let attrs: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                                      kCVPixelBufferWidthKey: width, kCVPixelBufferHeightKey: height,
                                      kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, attrs as CFDictionary, &pool)
        let picture = Self.picturePath.flatMap { SyntheticPicture(path: $0, width: width, height: height) }
        if let path = Self.picturePath, picture == nil { print("Synthetic capture: \(path) did not load; the pattern instead (SILL_TEST_PATTERN)") }
        let drawn = label.flatMap { SyntheticLabel(text: $0, frameHeight: height) }
        let tenBit = hdr.isOn ? HDRTestFrame(width: width, height: height, hdr: hdr) : nil
        let hz = Self.patternAtDisplay ? displayHz : Self.patternHz, sills = Self.patternAtDisplay ? sills : true
        let capped = hz.map { CappedFrames(rate: fps, displayHz: $0, sills: sills, queue: queue) { [weak self] in self?.onFrame?($0, $1, $2) } }
        // What the capture gives of a display that draws at every refresh: each where each is asked for, else the stream's rate.
        let given = hz.flatMap { StreamRate.every(rate: fps, displayHz: $0, sills: sills) == nil ? nil : $0 } ?? Double(fps)
        queue.async { [weak self] in
            self?.capped = capped; self?.refreshHz = hz; self?.firstTick = nil; self?.tenBit = tenBit
            self?.pool = pool; self?.frameIndex = 0; self?.fps = fps; self?.picture = picture; self?.drawnLabel = drawn
            self?.startedAt = ProcessInfo.processInfo.systemUptime
        }   // ordered before the timer's first tick
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 1.0 / given, leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        self.timer = timer
        print("Synthetic capture: \(width)×\(height) @\(fps) fps" + (Self.noise ? ", a square of noise (SILL_TEST_PATTERN)" : "")
              + (picture != nil ? ", a picture (SILL_TEST_PATTERN)" : "") + (tenBit != nil ? ", \(HDRPolicy.words(hdr))" : "")
              + (Self.stillAfter.map { ", still from \($0) s on (SILL_TEST_STILL_AFTER)" } ?? "")
              + (hz.map { ", drawn at \(Int($0.rounded())) Hz (SILL_TEST_PATTERN_HZ), " + StreamRate.captureWords(rate: fps, displayHz: $0, sills: sills) } ?? ""))
    }

    /// Returns once no tick is running any more, so no late frame reaches the next encoder.
    func stop() async {
        if let feed { self.feed = nil; await feed.stop() }
        timer?.cancel(); timer = nil
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            queue.async { [weak self] in self?.pool = nil; self?.capped?.end(); self?.capped = nil; c.resume() }
        }
    }

    /// A pattern's frame on its way: through the cap under SILL_TEST_PATTERN_HZ, stamped with the refresh it stands for (the
    /// tick's time on that rate's grid, as ScreenCaptureKit stamps a display's); else straight to the encoder. In 10 bits first,
    /// where the stream is HDR (`tenBit`): the cap holds an HDR frame as any.
    private func deliver(_ drawn: CVPixelBuffer) {
        guard let pb = tenBit.map({ $0.convert(drawn) }) ?? drawn else { Stats.shared.bump("syn.noBuffer"); return }
        let now = CMClockGetTime(CMClockGetHostTimeClock())
        guard let capped, let hz = refreshHz else {
            Stats.shared.bump("cap.complete")
            onFrame?(pb, now, now.seconds)
            return
        }
        let first = firstTick ?? now.seconds
        firstTick = first
        capped.came(pb, CMTime(seconds: first + ((now.seconds - first) * hz).rounded() / hz, preferredTimescale: 1_000_000_000))
    }

    private func tick() {
        guard let pool else { return }
        if let still = Self.stillAfter, ProcessInfo.processInfo.systemUptime - startedAt >= still { return }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let pb else { Stats.shared.bump("syn.noBuffer"); return }
        frameIndex += 1
        CVPixelBufferLockBaseAddress(pb, [])
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0)
        if let picture, picture.fill(pb) {
            drawnLabel?.draw(into: pb)
            CVPixelBufferUnlockBaseAddress(pb, [])
            deliver(pb)
            return
        }
        if let y = CVPixelBufferGetBaseAddressOfPlane(pb, 0) {
            let stride = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
            // Grey ground with a bright bar sweeping left to right about once a second: a frozen
            // frame is obvious on the device, and the encoder gets real motion to code.
            memset(y, 96, stride * h)
            let barWidth = max(8, w / 20)
            let x0 = (frameIndex * max(1, w / fps)) % max(1, w - barWidth)   // one sweep a second at any rate
            for row in 0..<h { memset(y.advanced(by: row * stride + x0), 235, barWidth) }
            if Self.noise {
                // TEST ONLY: a square of random pixels, new every frame, a third of the frame's height
                // on a side: more than any quality carries whole, so what the encoder puts out follows
                // its bitrate (at 1512×948 the software encoder keeps about 14 frames a second of it:
                // about 3.6 Mbit/s at Low, 10.6 at Balanced).
                let side = min(w, h) / 3
                let left = (w - side) / 2
                for row in (h - side) / 2 ..< (h + side) / 2 { arc4random_buf(y.advanced(by: row * stride + left), side) }
            }
        }
        if let uv = CVPixelBufferGetBaseAddressOfPlane(pb, 1) {
            memset(uv, 128, CVPixelBufferGetBytesPerRowOfPlane(pb, 1) * CVPixelBufferGetHeightOfPlane(pb, 1))
        }
        drawnLabel?.draw(into: pb)
        CVPixelBufferUnlockBaseAddress(pb, [])
        deliver(pb)
    }
}

/// TEST ONLY (SILL_TEST_HDR): the 8-bit test pattern as a 10-bit frame in an HDR curve, its greys where a Mac's capture puts
/// them (HDRPolicy: white 255 is ordinary white, at `HDRPolicy.white`); its colours only roughly, the chroma being carried
/// over as it is.
struct HDRTestFrame {
    private let pool: CVPixelBufferPool
    private let hdr: HDRChoice
    /// 8-bit full-range luma to a 10-bit video-range code in the high bits.
    private let luma: [UInt16]

    init?(width: Int, height: Int, hdr: HDRChoice) {
        let attrs: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: HDRPolicy.pixelFormat, kCVPixelBufferWidthKey: width,
                                      kCVPixelBufferHeightKey: height, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
        var made: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, attrs as CFDictionary, &made)
        guard let made else { return nil }
        pool = made
        self.hdr = hdr
        luma = (0 ... 255).map { v in
            let s = Double(v) / 255
            let linear = s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            return UInt16((64 + 876 * HDRPolicy.code(timesWhite: linear, in: hdr)).rounded()) << 6
        }
    }

    func convert(_ from: CVPixelBuffer) -> CVPixelBuffer? {
        var out: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out)
        guard let out else { return nil }
        CVPixelBufferLockBaseAddress(from, .readOnly); CVPixelBufferLockBaseAddress(out, [])
        defer { CVPixelBufferUnlockBaseAddress(out, []); CVPixelBufferUnlockBaseAddress(from, .readOnly) }
        for plane in 0 ..< 2 {
            guard let src = CVPixelBufferGetBaseAddressOfPlane(from, plane), let dst = CVPixelBufferGetBaseAddressOfPlane(out, plane) else { return nil }
            let n = CVPixelBufferGetWidthOfPlane(out, plane) * (plane + 1)
            let srcRow = CVPixelBufferGetBytesPerRowOfPlane(from, plane), dstRow = CVPixelBufferGetBytesPerRowOfPlane(out, plane)
            luma.withUnsafeBufferPointer { luma in
                for y in 0 ..< CVPixelBufferGetHeightOfPlane(out, plane) {
                    let s = (src + y * srcRow).assumingMemoryBound(to: UInt8.self), d = (dst + y * dstRow).assumingMemoryBound(to: UInt16.self)
                    if plane == 0 {
                        for x in 0 ..< n { d[x] = luma[Int(s[x])] }
                    } else {
                        for x in 0 ..< n { d[x] = UInt16(512 + (Int(s[x]) - 128) * 896 / 255) << 6 }
                    }
                }
            }
        }
        CVBufferSetAttachment(out, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_2020, .shouldPropagate)
        CVBufferSetAttachment(out, kCVImageBufferTransferFunctionKey, HDRPolicy.transfer(hdr), .shouldPropagate)
        CVBufferSetAttachment(out, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_2020, .shouldPropagate)
        return out
    }
}

/// TEST ONLY (SILL_TEST_DISPLAYS): a line of text as luma, white on a black box, drawn once with Core Text
/// a tenth of the frame's height tall, then copied into each frame's top-left corner (its chroma stays the
/// pattern's grey).
private struct SyntheticLabel {
    let width: Int, height: Int
    let luma: [UInt8]

    init?(text: String, frameHeight: Int) {
        let size = CGFloat(max(12, frameHeight / 10))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        let attributes: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorFromContextAttributeName: true]
        guard let attributed = CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary) else { return nil }
        let line = CTLineCreateWithAttributedString(attributed)
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let textWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let pad = Int(size / 3)
        let width = (Int(textWidth.rounded(.up)) + 2 * pad + 1) & ~1
        let height = (Int((ascent + descent).rounded(.up)) + 2 * pad + 1) & ~1
        guard width > 0, height > 0, width <= 16_384,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 0.06, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 1, alpha: 1)
        context.textPosition = CGPoint(x: CGFloat(pad), y: CGFloat(pad) + descent)
        CTLineDraw(line, context)
        guard let data = context.data else { return nil }
        // A bitmap context's memory runs top to bottom, as the frame's does (SyntheticPicture reads it so too).
        let bytes = data.bindMemory(to: UInt8.self, capacity: width * height)
        self.width = width; self.height = height
        self.luma = Array(UnsafeBufferPointer(start: bytes, count: width * height))
    }

    /// Into `pb`'s luma plane (its base address locked), at the top-left corner, clipped to the frame.
    func draw(into pb: CVPixelBuffer) {
        guard let y = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return }
        let stride = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
        let w = min(width, CVPixelBufferGetWidthOfPlane(pb, 0)), h = min(height, CVPixelBufferGetHeightOfPlane(pb, 0))
        guard w > 0, h > 0 else { return }
        luma.withUnsafeBytes { src in
            for row in 0 ..< h { memcpy(y.advanced(by: row * stride), src.baseAddress! + row * width, w) }
        }
    }
}

/// A locked Mac's placeholder (LockPolicy, docs/locked-mac-plan.md): one black frame, made here and given
/// to the encoder at the start and once more half a second later, then nothing. No ScreenCaptureKit and
/// nothing of the Mac: the frame is zeros. Its keyframe replaces every device's last picture, an older
/// device's too; a device that connects later gets it from the encoder's keyframe request, which encodes
/// the last frame again. `onFrame` is set by the main actor while stopped; the rest lives on `queue`.
final class StillCapture: @unchecked Sendable {
    var onFrame: ((CVPixelBuffer, CMTime, _ handed: CFTimeInterval) -> Void)?
    private let queue = DispatchQueue(label: "sill.still", qos: .userInitiated)
    /// Bumped by each start and stop, so a late second delivery of an older one does nothing.
    private var generation = 0

    func start(width: Int, height: Int) {
        queue.async { [self] in
            generation += 1
            let mine = generation
            guard let frame = Self.black(width: width, height: height) else {
                print("Placeholder: could not make a \(width)×\(height) frame")
                return
            }
            deliver(frame)
            queue.asyncAfter(deadline: .now() + 0.5) { [self] in if generation == mine { deliver(frame) } }
        }
    }

    /// Returns once nothing more is delivered, so no late frame reaches the next encoder.
    func stop() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            queue.async { [self] in
                generation += 1
                c.resume()
            }
        }
    }

    private func deliver(_ frame: CVPixelBuffer) {
        Stats.shared.bump("cap.placeholder")
        let now = CMClockGetTime(CMClockGetHostTimeClock())
        onFrame?(frame, now, now.seconds)
    }

    /// Full-range 4:2:0, the test pattern's format: luma 0, chroma 128 (black).
    private static func black(width: Int, height: Int) -> CVPixelBuffer? {
        let attrs: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
        var pb: CVPixelBuffer?
        guard CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, attrs as CFDictionary, &pb) == kCVReturnSuccess,
              let pb else { return nil }
        CVPixelBufferLockBaseAddress(pb, [])
        if let y = CVPixelBufferGetBaseAddressOfPlane(pb, 0) {
            memset(y, 0, CVPixelBufferGetBytesPerRowOfPlane(pb, 0) * CVPixelBufferGetHeightOfPlane(pb, 0))
        }
        if let uv = CVPixelBufferGetBaseAddressOfPlane(pb, 1) {
            memset(uv, 128, CVPixelBufferGetBytesPerRowOfPlane(pb, 1) * CVPixelBufferGetHeightOfPlane(pb, 1))
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        return pb
    }
}

/// TEST ONLY (`SILL_TEST_PATTERN=picture:<path>`): a picture as the synthetic Desktop's two planes,
/// made once at the frame's size: drawn to fill it (cropped to its shape, centred), then turned into
/// full-range Y and interleaved CbCr (BT.709).
private struct SyntheticPicture {
    let width: Int, height: Int
    let luma: [UInt8], chroma: [UInt8]

    init?(path: String, width: Int, height: Int) {
        guard width > 1, height > 1,
              let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              image.width > 0, image.height > 0 else { return nil }
        let scale = max(CGFloat(width) / CGFloat(image.width), CGFloat(height) / CGFloat(image.height))
        let drawn = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: (CGFloat(width) - drawn.width) / 2, y: (CGFloat(height) - drawn.height) / 2,
                                       width: drawn.width, height: drawn.height))
        guard let data = context.data else { return nil }
        let rgb = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        func clamp(_ v: Double) -> UInt8 { UInt8(max(0, min(255, v.rounded()))) }
        var luma = [UInt8](repeating: 0, count: width * height)
        for i in 0 ..< width * height {
            let r = Double(rgb[i * 4]), g = Double(rgb[i * 4 + 1]), b = Double(rgb[i * 4 + 2])
            luma[i] = clamp(0.2126 * r + 0.7152 * g + 0.0722 * b)
        }
        let cw = width / 2, ch = height / 2
        var chroma = [UInt8](repeating: 128, count: cw * ch * 2)
        for cy in 0 ..< ch {
            for cx in 0 ..< cw {
                var r = 0.0, g = 0.0, b = 0.0
                for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
                    let i = ((cy * 2 + dy) * width + cx * 2 + dx) * 4
                    r += Double(rgb[i]); g += Double(rgb[i + 1]); b += Double(rgb[i + 2])
                }
                r /= 4; g /= 4; b /= 4
                let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
                chroma[(cy * cw + cx) * 2] = clamp((b - y) / 1.8556 + 128)
                chroma[(cy * cw + cx) * 2 + 1] = clamp((r - y) / 1.5748 + 128)
            }
        }
        self.width = width; self.height = height; self.luma = luma; self.chroma = chroma
    }

    /// Copies the planes into `pb` (its base address locked); false when its size is not the picture's.
    func fill(_ pb: CVPixelBuffer) -> Bool {
        guard CVPixelBufferGetWidthOfPlane(pb, 0) == width, CVPixelBufferGetHeightOfPlane(pb, 0) == height,
              let y = CVPixelBufferGetBaseAddressOfPlane(pb, 0), let uv = CVPixelBufferGetBaseAddressOfPlane(pb, 1) else { return false }
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(pb, 0), uvStride = CVPixelBufferGetBytesPerRowOfPlane(pb, 1)
        let rows = min(CVPixelBufferGetHeightOfPlane(pb, 1), height / 2), uvBytes = min(uvStride, (width / 2) * 2)
        luma.withUnsafeBytes { src in
            for row in 0 ..< height { memcpy(y.advanced(by: row * yStride), src.baseAddress! + row * width, width) }
        }
        chroma.withUnsafeBytes { src in
            for row in 0 ..< rows { memcpy(uv.advanced(by: row * uvStride), src.baseAddress! + row * (width / 2) * 2, uvBytes) }
        }
        return true
    }
}


/// TEST ONLY: a display's capture for `SyntheticCapture.fromDisplay`, asked for and held to the stream's rate as the real one
/// is (WindowCapture: StreamRate.captureInterval, CappedFrames). The display stands for the Virtual Desktop: one of Sill's own.
final class DisplayFeed: NSObject, SCStreamOutput, @unchecked Sendable {
    private let onFrame: (CVPixelBuffer, CMTime, _ handed: CFTimeInterval) -> Void
    private let queue = DispatchQueue(label: "sill.synthetic.display", qos: .userInteractive)
    private var stream: SCStream?
    /// Set before the stream starts, then `queue`'s.
    private var frames: CappedFrames?
    init(onFrame: @escaping (CVPixelBuffer, CMTime, _ handed: CFTimeInterval) -> Void) { self.onFrame = onFrame }

    func start(display id: CGDirectDisplayID, width: Int, height: Int, fps: Int) {
        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let d = content.displays.first(where: { $0.displayID == id }) else {
                    print("Synthetic capture: display \(id) is not listed (SILL_TEST_SYNTHETIC_DISPLAY); nothing streams"); return
                }
                let cfg = SCStreamConfiguration()
                cfg.width = width; cfg.height = height
                let hz = CGDisplayCopyDisplayMode(id).flatMap { StreamRate.usable($0.refreshRate) }
                // SILL_TEST_FEED_RATE=N: the capture is asked for N a second, not as the real one (the capture gives 108 to 110 when asked 120).
                let asked = ProcessInfo.processInfo.environment["SILL_TEST_FEED_RATE"].flatMap { Double($0) }.flatMap { $0 > 0 ? $0 : nil }
                let interval = asked.map { 1 / $0 } ?? StreamRate.captureInterval(rate: fps, displayHz: hz, sills: true)
                cfg.minimumFrameInterval = CMTime(value: Int64((interval * 1_000_000).rounded()), timescale: 1_000_000)
                cfg.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                cfg.queueDepth = CappedFrames.buffers(rate: fps, displayHz: hz, sills: true)
                cfg.showsCursor = false
                cfg.colorSpaceName = CGColorSpace.sRGB
                let stream = SCStream(filter: SCContentFilter(display: d, excludingWindows: []), configuration: cfg, delegate: nil)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
                frames = CappedFrames(rate: fps, displayHz: hz, sills: true, queue: queue, give: onFrame)
                try await stream.startCapture()
                self.stream = stream
                print("Synthetic capture: display \(id) (\(d.width)×\(d.height) points) at \(width)×\(height) @\(fps) fps, "
                      + (asked.map { "asked \(Int($0)) a second (SILL_TEST_FEED_RATE), " } ?? "") + StreamRate.captureWords(rate: fps, displayHz: hz, sills: true)
                      + " (SILL_TEST_SYNTHETIC_DISPLAY)")
            } catch { print("Synthetic capture: display \(id) did not start: \(error.localizedDescription)") }
        }
    }

    func stop() async {
        try? await stream?.stopCapture()
        stream = nil
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in queue.async { self.frames?.end(); self.frames = nil; c.resume() } }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        if let a = (CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
           let raw = a[.status] as? Int, raw != SCFrameStatus.complete.rawValue { return }
        frames?.came(pb, CMSampleBufferGetPresentationTimeStamp(sb))
    }
}
