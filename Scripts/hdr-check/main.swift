// See run.sh. The software encoder alone (HEVCEncoder's `software`): never the Mac's hardware one.
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation

var fails = 0
func check(_ ok: Bool, _ name: String) { if !ok { fails += 1 }; print(ok ? "ok  " : "FAIL", name) }

let width = 640, height = 384
/// Three bands across: ordinary white, a middle grey, black.
func pattern() -> CVPixelBuffer {
    var pb: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pb)
    let b = pb!
    CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
    let y = CVPixelBufferGetBaseAddressOfPlane(b, 0)!, uv = CVPixelBufferGetBaseAddressOfPlane(b, 1)!
    for row in 0 ..< height { memset(y + row * CVPixelBufferGetBytesPerRowOfPlane(b, 0), row < height / 3 ? 255 : row < 2 * height / 3 ? 128 : 0, width) }
    memset(uv, 128, CVPixelBufferGetBytesPerRowOfPlane(b, 1) * CVPixelBufferGetHeightOfPlane(b, 1))
    return b
}

func encoded(_ hdr: HDRChoice) -> (data: Data, sets: ParameterSets)? {
    guard let enc = try? HEVCEncoder(width: width, height: height, fps: 30, bitrate: 20_000_000, prioritizeSpeed: true, software: true, hdr: hdr) else { return nil }
    let done = DispatchSemaphore(value: 0)
    var got: (Data, ParameterSets)?
    enc.onEncoded = { data, isKey, sets in if got == nil, isKey, let sets { got = (data, sets); done.signal() } }
    let frame = pattern()
    let fed = hdr.isOn ? HDRTestFrame(width: width, height: height, hdr: hdr)?.convert(frame) : frame
    guard let fed else { return nil }
    enc.encode(fed, pts: CMClockGetTime(CMClockGetHostTimeClock()))
    guard done.wait(timeout: .now() + 10) == .success else { return nil }
    return got
}

/// The kinds of the NAL units in a frame: 62 is the data for each frame that Dolby Vision's HLG has.
func units(_ d: Data) -> [Int] {
    let b = [UInt8](d); var i = 0, out: [Int] = []
    while i + 5 <= b.count { out.append(Int(b[i + 4] >> 1) & 63); i += 4 + (Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3])) }
    return out
}
/// general_profile_idc in the SPS (NAL 33): after its 2-byte header and 1 byte, the low five bits. 1 is Main, 2 Main 10.
func profile(_ s: ParameterSets) -> Int { s.sets.first { Int($0[$0.startIndex] >> 1) & 63 == 33 }.map { Int($0[$0.startIndex + 3] & 31) } ?? -1 }

// The two sides' curves are each other's way back.
for c in [HDRChoice.hlg, .pq] {
    check(stride(from: 0.0, through: 4.5, by: 0.25).allSatisfy { abs(HDRPicture.timesWhite(HDRPolicy.code(timesWhite: $0, in: c), in: c) - $0) < 0.002 },
          "\(HDRWords.name(c)): the device reads back the light the Mac wrote")
}
for hdr in HDRChoice.allCases {
    let name = hdr.isOn ? HDRWords.name(hdr) : "8-bit"
    guard let (data, sets) = encoded(hdr) else { check(false, "\(name): the software encoder gave a keyframe"); continue }
    check(profile(sets) == (hdr.isOn ? 2 : 1), "\(name): \(hdr.isOn ? "Main 10" : "Main") (profile \(profile(sets)))")
    // The device's own reading of the same parameter sets, off the wire.
    guard let again = ParameterSets(encoded: sets.encoded()) else { check(false, "\(name): the parameter sets cross the wire"); continue }
    var desc: CMVideoFormatDescription?
    let copies = again.sets.map { [UInt8]($0) }
    let pointers = copies.map { c in let p = UnsafeMutablePointer<UInt8>.allocate(capacity: c.count); p.initialize(from: c, count: c.count); return UnsafePointer(p) }
    CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: nil, parameterSetCount: copies.count, parameterSetPointers: pointers, parameterSetSizes: copies.map(\.count),
                                                        nalUnitHeaderLength: Int32(again.nalUnitHeaderLength), extensions: nil, formatDescriptionOut: &desc)
    check(desc.map(HDRPicture.curve) == hdr, "\(name): the device reads its curve from them (\(desc.map(HDRPicture.curve)?.rawValue ?? "none"))")
    check(!units(data).contains(62), "\(name): no data of Dolby Vision's in the frame (units \(units(data)))")
    // HDR10's light level message (SEI 144, 4 bytes) as the device's decoder reads it from the keyframe itself.
    check((data.range(of: Data([0x90, 0x04]) + HDRPolicy.lightLevels) != nil) == (hdr == .pq), "\(name): \(hdr == .pq ? "says how bright it gets, 500 nits" : "says no light levels")")
    switch KeyframePicture.picture(frame: data, parameterSets: again) {
    case .failure(let e): check(false, "\(name): the tile's picture (\(e))")
    case .success(let image):
        let w = image.width, h = image.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let at = [1, 3, 5].map { band in (0 ..< 3).map { Int(px[(band * h / 6 * w + w / 2) * 4 + $0]) } }
        check(at[0].allSatisfy { $0 >= 248 }, "\(name): the tile's white is white (\(at[0]))")
        check(at[1].allSatisfy { abs($0 - 128) <= 12 }, "\(name): its middle grey is the middle grey (\(at[1]))")
        check(at[2].allSatisfy { $0 <= 6 }, "\(name): its black is black (\(at[2]))")
    }
}
print(fails == 0 ? "hdr-check: all passed" : "hdr-check: \(fails) failed")
exit(fails == 0 ? 0 : 1)
