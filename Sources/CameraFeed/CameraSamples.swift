#if os(macOS)
import CoreMedia
import CoreVideo
import Foundation

/// CoreMedia's word when it makes no sample buffer, or VideoToolbox's when it fits no picture.
package struct CameraSampleError: Error, Equatable, CustomStringConvertible {
    package let status: OSStatus
    package init(status: OSStatus) { self.status = status }
    package var description: String { "\(status)" }
}

/// A picture as the sample buffer a camera's stream carries it in: Sill's pictures and words into Sill Camera's queue
/// (CameraSink), and Sill Camera's out to the apps (CameraFeedEngine).
///
/// CoreMedia takes a picture only with a format description that says what the picture itself says: its size and pixel
/// format, and each of its colour tags (primaries, transfer function, matrix, chroma siting), where a tag missing on one
/// side must be missing on the other (CMSampleBuffer.h; anything else is kCMSampleBufferError_InvalidMediaFormat, -12743).
/// A device's decoded picture carries those tags; Sill Camera's own words, drawn here, carry none. So a description is
/// used again only while it matches the picture at hand, and made afresh otherwise.
///
/// Until 2026-12-22 Sill Camera kept the first description of each size for every later picture of that size. An app
/// always gets the words first, so theirs was kept, CoreMedia refused each of the device's pictures, nothing said so,
/// and no app ever showed one (docs/camera-plan.md §24; Tests/checks/camera-picture).
package struct CameraSamples {
    private var description: CMVideoFormatDescription?

    package init() {}

    /// `image` as a sample `1 / fps` s long at `time`, on this Mac's host clock.
    package mutating func make(_ image: CVPixelBuffer, fps: Int, at time: CMTime) -> Result<CMSampleBuffer, CameraSampleError> {
        if let kept = description, !CMVideoFormatDescriptionMatchesImageBuffer(kept, imageBuffer: image) { description = nil }
        if description == nil {
            let status = CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: image,
                                                                      formatDescriptionOut: &description)
            guard status == noErr else { return .failure(CameraSampleError(status: status)) }
        }
        guard let description else { return .failure(CameraSampleError(status: kCMFormatDescriptionError_AllocationFailed)) }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: CMTimeScale(max(1, fps))),
                                        presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        let status = CMSampleBufferCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: image, dataReady: true,
                                                        makeDataReadyCallback: nil, refcon: nil, formatDescription: description,
                                                        sampleTiming: &timing, sampleBufferOut: &sample)
        guard status == noErr, let sample else { return .failure(CameraSampleError(status: status)) }
        return .success(sample)
    }

    /// This Mac's host clock, the one CoreMediaIO's streams run on, in seconds.
    package static func hostSeconds() -> Double { CMTimeGetSeconds(CMClockGetTime(CMClockGetHostTimeClock())) }

    /// A moment of it as a sample's time.
    package static func time(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 1_000_000_000) }
}

/// What Sill says to show (CameraFeedPolicy.encode), as the small picture it travels in through Sill Camera's sink
/// stream: NV12 like a frame, of a size no app's picture has, the text in its luma (CameraFeedPolicy.wordsLuma).
package enum CameraWords {
    package static func image(_ text: String) -> CVPixelBuffer? {
        guard let luma = CameraFeedPolicy.wordsLuma(text) else { return nil }
        let size = CameraFeedPolicy.wordsSize
        var made: CVPixelBuffer?
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
        guard CVPixelBufferCreate(kCFAllocatorDefault, size.width, size.height, CameraFeedPolicy.pixelFormat, attributes, &made) == kCVReturnSuccess,
              let image = made, CVPixelBufferLockBaseAddress(image, []) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(image, []) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0), let chroma = CVPixelBufferGetBaseAddressOfPlane(image, 1) else { return nil }
        let stride = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        for row in 0..<size.height {
            luma[(row * size.width)..<((row + 1) * size.width)].withUnsafeBytes { (base + row * stride).copyMemory(from: $0.baseAddress!, byteCount: size.width) }
        }
        memset(chroma, 0x80, CVPixelBufferGetBytesPerRowOfPlane(image, 1) * CVPixelBufferGetHeightOfPlane(image, 1))
        return image
    }

    /// The text in `image`; nil when it is not one `image(_:)` makes.
    package static func text(_ image: CVPixelBuffer) -> String? {
        guard isWords(image), CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { return nil }
        let stride = CVPixelBufferGetBytesPerRowOfPlane(image, 0), size = CameraFeedPolicy.wordsSize
        var luma: [UInt8] = []
        for row in 0..<size.height { luma += UnsafeRawBufferPointer(start: base + row * stride, count: size.width) }
        return CameraFeedPolicy.text(luma: luma)
    }

    package static func isWords(_ image: CVPixelBuffer) -> Bool {
        CameraFeedPolicy.isWords(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image),
                                 pixelFormat: CVPixelBufferGetPixelFormatType(image))
    }
}
#endif
