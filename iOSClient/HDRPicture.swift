import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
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

    /// All that a stream's format says of its light, in a line for the console: what iOS has to go by to show it as HDR.
    static func told(_ format: CMFormatDescription) -> String {
        func said(_ key: CFString) -> String {
            guard let v = CMFormatDescriptionGetExtension(format, extensionKey: key) else { return "none" }
            return (v as? Data).map { $0.map { String(format: "%02x", $0) }.joined() } ?? "\(v)"
        }
        let d = CMVideoFormatDescriptionGetDimensions(format)
        return "\(d.width)×\(d.height), \(said(kCMFormatDescriptionExtension_BitsPerComponent)) bits, primaries \(said(kCMFormatDescriptionExtension_ColorPrimaries)), "
            + "curve \(said(kCMFormatDescriptionExtension_TransferFunction)), matrix \(said(kCMFormatDescriptionExtension_YCbCrMatrix)), "
            + "full range \(said(kCMFormatDescriptionExtension_FullRangeVideo)), light levels \(said(kCMFormatDescriptionExtension_ContentLightLevelInfo)), "
            + "mastering display \(said(kCMFormatDescriptionExtension_MasteringDisplayColorVolume))"
    }

    /// How many times ordinary white the brightest of a decoded HDR frame is (`decodedFormat`), by its strongest colour, one pixel in
    /// sixteen; -1 for a frame it can't read. For the HDR test (HDRTest) and Scripts/hdr-check.
    static func brightest(_ buffer: CVPixelBuffer, curve: HDRChoice) -> Double {
        guard curve.isOn, CVPixelBufferGetPixelFormatType(buffer) == decodedFormat,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return -1 }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0), let chroma = CVPixelBufferGetBaseAddressOfPlane(buffer, 1) else { return -1 }
        let lumaRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0), chromaRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
        var top: Float = 0
        for y in stride(from: 0, to: CVPixelBufferGetHeight(buffer), by: 4) {
            let ys = (luma + y * lumaRow).assumingMemoryBound(to: UInt16.self)
            let cs = (chroma + y / 2 * chromaRow).assumingMemoryBound(to: UInt16.self)
            for x in stride(from: 0, to: CVPixelBufferGetWidth(buffer), by: 4) {
                let l = (Float(ys[x] >> 6) - 64) / 876
                let cb = (Float(cs[x / 2 * 2] >> 6) - 512) / 896, cr = (Float(cs[x / 2 * 2 + 1] >> 6) - 512) / 896
                top = max(top, l + 1.4746 * cr, l - 0.16455 * cb - 0.57135 * cr, l + 1.8814 * cb)
            }
        }
        return timesWhite(Double(min(1, top)), in: curve)
    }

    /// 10-bit 4:2:0, for a decoder asked for its own picture: asked for BGRA it would give the curve's codes as though they
    /// were today's, a grey and washed-out picture.
    static let decodedFormat = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange

    /// An ordinary picture of a decoded HDR frame (`decodedFormat`), for a saved Mac's tile: ordinary white is white, what is
    /// brighter is cut off at it. Worked out here, a pixel at a time (a tile is small): Core Image tone-maps an HDR picture its
    /// own way, and gave the Mac's white as a light grey (Scripts/hdr-check).
    static func standard(_ buffer: CVPixelBuffer, curve: HDRChoice) -> CGImage? {
        guard curve.isOn, CVPixelBufferGetPixelFormatType(buffer) == decodedFormat,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0), let chroma = CVPixelBufferGetBaseAddressOfPlane(buffer, 1),
              let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: sRGB,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let out = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let lumaRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0), chromaRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
        // A code of the curve to times ordinary white, and times white to an ordinary picture's byte.
        let light = (0 ... 1023).map { Float(timesWhite(Double($0) / 1023, in: curve)) }
        let byte = (0 ... 1023).map { i -> UInt8 in
            let v = Double(i) / 1023
            return UInt8((255 * (v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055)).rounded())
        }
        func index(_ v: Float) -> Int { Int((min(1, max(0, v)) * 1023).rounded()) }
        for y in 0 ..< height {
            let ys = (luma + y * lumaRow).assumingMemoryBound(to: UInt16.self)
            let cs = (chroma + y / 2 * chromaRow).assumingMemoryBound(to: UInt16.self)
            for x in 0 ..< width {
                let l = (Float(ys[x] >> 6) - 64) / 876
                let cb = (Float(cs[x / 2 * 2] >> 6) - 512) / 896, cr = (Float(cs[x / 2 * 2 + 1] >> 6) - 512) / 896
                // BT.2020's matrix, then the curve, then its primaries to an ordinary picture's.
                let r = light[index(l + 1.4746 * cr)], g = light[index(l - 0.16455 * cb - 0.57135 * cr)], b = light[index(l + 1.8814 * cb)]
                let p = out + (y * width + x) * 4
                p[0] = byte[index(1.6605 * r - 0.5876 * g - 0.0728 * b)]
                p[1] = byte[index(-0.1246 * r + 1.1329 * g - 0.0083 * b)]
                p[2] = byte[index(-0.0182 * r - 0.1006 * g + 1.1187 * b)]
                p[3] = 255
            }
        }
        return context.makeImage()
    }

    /// How many times as bright as ordinary white a code (0 to 1) of a curve is: the way back from the Mac's HDRPolicy.code,
    /// white at PQ's 100 nits and HLG's 75 in 100.
    static func timesWhite(_ code: Double, in curve: HDRChoice) -> Double {
        switch curve {
        case .off: return code
        case .pq:
            let p = pow(code, 32.0 / 2523)
            return pow(max(0, p - 3424.0 / 4096) / (2413.0 / 128 - 2392.0 / 128 * p), 16384.0 / 2610) * 100
        case .hlg:
            func scene(_ e: Double) -> Double { e <= 0.5 ? e * e / 3 : (exp((e - 0.55991073) / 0.17883277) + 0.28466892) / 12 }
            return pow(scene(code) / scene(0.75), 1.2)
        }
    }
}
