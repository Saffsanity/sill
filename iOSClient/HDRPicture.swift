import CoreImage
import CoreMedia
import CoreVideo
import StreamProtocol

/// What a picture says of its own light (the HDR trial; StreamProtocol's HDR.swift): the curve its parameter sets carry,
/// read by the display view, Stats for Nerds and the tile's picture, so nothing is taken on the Mac's word. No UIKit, so
/// Scripts/hdr-check compiles it on the Mac.
enum HDRPicture {
    /// The curve of a stream's format: `off` for today's 8-bit one, which says none.
    static func curve(_ format: CMFormatDescription) -> HDRChoice {
        guard let transfer = CMFormatDescriptionGetExtension(format, extensionKey: kCMFormatDescriptionExtension_TransferFunction) as? String else {
            return .off
        }
        if transfer == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String) { return .hlg }
        if transfer == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String) { return .pq }
        return .off
    }

    /// 10-bit 4:2:0, for a decoder asked for its own picture: asked for BGRA it would give the curve's codes as though they
    /// were today's, a grey and washed-out picture.
    static let decodedFormat = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange

    /// An ordinary picture of a decoded HDR frame, for a saved Mac's tile: ordinary white where it was, what is brighter cut
    /// off at it. Core Image takes 203 nits as white, and the Mac's white is at 100 in PQ, so PQ is lifted by that much.
    static func standard(_ buffer: CVPixelBuffer, curve: HDRChoice) -> CGImage? {
        guard curve.isOn, let space = CGColorSpace(name: curve == .hlg ? CGColorSpace.itur_2100_HLG : CGColorSpace.itur_2100_PQ),
              let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB), let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var image = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: space])
        if curve == .pq {
            let lift = CGFloat(203.0 / 100)
            image = image.applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: lift, y: 0, z: 0, w: 0),
                                                                       "inputGVector": CIVector(x: 0, y: lift, z: 0, w: 0),
                                                                       "inputBVector": CIVector(x: 0, y: 0, z: lift, w: 0)])
        }
        let context = CIContext(options: [.workingColorSpace: linear, .workingFormat: CIFormat.RGBAh, .cacheIntermediates: false])
        return context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: sRGB)
    }
}
