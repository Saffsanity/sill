import AVFoundation
import CoreVideo
import StreamProtocol
import UIKit
import VideoToolbox

/// What is on this screen and when, by iOS's own word: the picture iOS's video layer shows, looked at at every refresh
/// (`PictureLooker`), and its brightness, which the code in it is read from (`PictureLuma`, LatencyCode). The latency test
/// (`-SillLatency`, docs/latency-plan.md) and the Connection Test (docs/connection-test-plan.md) use both, and only while they run.

// MARK: What iOS's layer shows

/// Asks at each refresh which picture iOS's layer has on the screen. A look that came late (a refresh or more since the last)
/// says nothing of when the picture came, so it only sets the next one straight. Main thread.
@MainActor final class PictureLooker: NSObject {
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
final class PictureLuma: @unchecked Sendable {      // its copy is under `lock`
    private let lock = NSLock()
    private var session: VTPixelTransferSession?
    private var copy: CVPixelBuffer?
    private var said = false

    func plane<T>(of image: CVPixelBuffer, _ body: (LatencyCode.Plane) -> T?) -> T? {
        if let r = direct(image, body) { return r }
        lock.lock(); defer { lock.unlock() }
        let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
        #if DEBUG
        if !said { said = true; print("latency: the pictures come as \(Self.name(CVPixelBufferGetPixelFormatType(image))), read from a copy") }
        #endif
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
