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

    /// What a decoded HDR frame holds, in times the Mac's ordinary white (PQ's 100 nits, HLG's 75 in 100).
    struct Light: Equatable {
        /// Its brightest light of any size: what a five-thousandth of the picture reaches.
        var brightest: Double
        /// Its largest white or grey area of at least half ordinary white: 1.0 for a white page, 2.0 for an HDR video's own white
        /// (203 nits). Nil when it has none, a dark picture or a colourful one.
        var white: Double?
    }

    /// A frame's light (`decodedFormat`), by one pixel in sixteen; nil for a frame it can't read. For `-SillHDRLog` (HDRTest) and
    /// Scripts/hdr-check. By luminance, and only where the picture is flat: until 2026-12-24 it went by the strongest of red, green and
    /// blue at any single pixel, and at the edge of something colourful the shared colour of four pixels makes a light nobody drew,
    /// so a page with nothing over white read as up to 4.9 times white.
    static func light(_ buffer: CVPixelBuffer, curve: HDRChoice) -> Light? {
        guard curve.isOn, CVPixelBufferGetPixelFormatType(buffer) == decodedFormat,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0), let chroma = CVPixelBufferGetBaseAddressOfPlane(buffer, 1) else { return nil }
        let lumaRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0), chromaRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
        let lights = (0 ... 1023).map { Float(timesWhite(Double($0) / 1023, in: curve)) }
        func light(_ v: Float) -> Float { lights[Int((min(1, max(0, v)) * 1023).rounded())] }
        // Counted by the level's place in PQ, whose steps are even to the eye, whatever the curve; `levels` is each place's light.
        let levels = (0 ... 1023).map { timesWhite(Double($0) / 1023, in: .pq) }
        func place(_ l: Float) -> Int {
            let y = pow(Double(max(l, 0)) / 100, 2610.0 / 16384)
            return min(1023, Int((1023 * pow((3424.0 / 4096 + 2413.0 / 128 * y) / (1 + 2392.0 / 128 * y), 2523.0 / 32)).rounded()))
        }
        var all = [Int](repeating: 0, count: 1024), greys = all, count = 0
        for y in stride(from: 0, to: CVPixelBufferGetHeight(buffer) - 3, by: 4) {
            let a = (luma + y * lumaRow).assumingMemoryBound(to: UInt16.self), b = (luma + (y + 1) * lumaRow).assumingMemoryBound(to: UInt16.self)
            let c = (chroma + y / 2 * chromaRow).assumingMemoryBound(to: UInt16.self), d = (chroma + (y / 2 + 1) * chromaRow).assumingMemoryBound(to: UInt16.self)
            for x in stride(from: 0, to: CVPixelBufferGetWidth(buffer) - 3, by: 4) {
                count += 1
                // Four pixels alike, and their colour as that of the four beside and the four below.
                let one = Int(a[x] >> 6), cb = Int(c[x] >> 6), cr = Int(c[x + 1] >> 6)
                guard abs(Int(a[x + 1] >> 6) - one) <= 8, abs(Int(b[x] >> 6) - one) <= 8, abs(Int(b[x + 1] >> 6) - one) <= 8,
                      abs(Int(c[x + 2] >> 6) - cb) <= 8, abs(Int(d[x] >> 6) - cb) <= 8,
                      abs(Int(c[x + 3] >> 6) - cr) <= 8, abs(Int(d[x + 1] >> 6) - cr) <= 8 else { continue }
                let l = (Float(one) - 64) / 876, u = (Float(cb) - 512) / 896, v = (Float(cr) - 512) / 896
                let i = place(0.2627 * light(l + 1.4746 * v) + 0.678 * light(l - 0.16455 * u - 0.57135 * v) + 0.0593 * light(l + 1.8814 * u))
                all[i] += 1
                if abs(cb - 512) <= 8, abs(cr - 512) <= 8 { greys[i] += 1 }
            }
        }
        guard count > 0 else { return nil }
        var seen = 0, top = 1023
        while top > 0 { seen += all[top]; if seen >= max(3, count / 5000) { break }; top -= 1 }
        // A level and its neighbours, since an encoder leaves a flat area a code or two apart.
        let areas = (0 ... 1023).map { i in levels[i] < 0.5 ? 0 : greys[max(0, i - 3) ... min(1023, i + 3)].reduce(0, +) }
        let most = areas.max()!
        guard most >= max(3, count / 500) else { return Light(brightest: levels[top], white: nil) }
        let level = max(0, areas.firstIndex(of: most)! - 3) ... min(1023, areas.lastIndex(of: most)! + 3)
        let sum = level.reduce(0) { $0 + greys[$1] }
        return Light(brightest: levels[top], white: levels[Int((Double(level.reduce(0) { $0 + $1 * greys[$1] }) / Double(max(1, sum))).rounded())])
    }

    /// The same for a person: "brightest 1,004 nits (10.0× white), largest white 204 nits (2.0×)".
    static func words(_ l: Light) -> String {
        func nits(_ v: Double) -> String { "\(Int((v * 100).rounded())) nits (" + String(format: "%.1f", v) + "×" }
        return "brightest \(nits(l.brightest)) the Mac's white), largest white area " + (l.white.map { nits($0) + ")" } ?? "none")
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
