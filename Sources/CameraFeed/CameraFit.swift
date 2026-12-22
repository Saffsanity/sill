#if os(macOS)
import CoreVideo
import Foundation
import VideoToolbox

/// A device's decoded picture as an app takes it: fitted into the size the app chose (CameraFitPolicy.fit: cropped to fill
/// it, or whole with black around it), into a buffer of Sill's own pool, IOSurface-backed so Sill Camera reads it in its
/// own process without a copy. VideoToolbox's pixel transfer, never an encoder. One queue at a time.
package final class CameraFit {
    private var transfer: VTPixelTransferSession?
    private var mode: CameraFitPolicy.Fit?
    private var pool: (made: CVPixelBufferPool, width: Int, height: Int)?

    package init() {}

    package func fit(_ image: CVPixelBuffer, width: Int, height: Int, fillsUpright: Bool) -> Result<CVPixelBuffer, CameraSampleError> {
        if transfer == nil {
            let status = VTPixelTransferSessionCreate(allocator: kCFAllocatorDefault, pixelTransferSessionOut: &transfer)
            guard status == noErr else { return .failure(CameraSampleError(status: status)) }
        }
        guard let transfer else { return .failure(CameraSampleError(status: kVTAllocationFailedErr)) }
        let wanted = CameraFitPolicy.fit(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image),
                                         into: (width, height), fillsUpright: fillsUpright)
        if mode != wanted {
            let status = VTSessionSetProperty(transfer, key: kVTPixelTransferPropertyKey_ScalingMode,
                                              value: wanted == .fill ? kVTScalingMode_Trim : kVTScalingMode_Letterbox)
            guard status == noErr else { return .failure(CameraSampleError(status: status)) }
            mode = wanted
        }
        if pool.map({ $0.width != width || $0.height != height }) ?? true {
            let attributes: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: CameraFeedPolicy.pixelFormat, kCVPixelBufferWidthKey: width,
                                               kCVPixelBufferHeightKey: height, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
            var made: CVPixelBufferPool?
            let status = CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attributes as CFDictionary, &made)
            guard status == kCVReturnSuccess, let made else { return .failure(CameraSampleError(status: status)) }
            pool = (made, width, height)
        }
        guard let pool else { return .failure(CameraSampleError(status: kCVReturnAllocationFailed)) }
        var out: CVPixelBuffer?
        let got = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool.made, &out)
        guard got == kCVReturnSuccess, let out else { return .failure(CameraSampleError(status: got)) }
        let moved = VTPixelTransferSessionTransferImage(transfer, from: image, to: out)
        guard moved == noErr else { return .failure(CameraSampleError(status: moved)) }
        return .success(out)
    }
}
#endif
