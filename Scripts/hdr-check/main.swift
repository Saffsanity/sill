// See run.sh. The software encoder alone (HEVCEncoder's `software`): never the Mac's hardware one.
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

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

/// The HDR test's picture (iOSClient/HDRTest.swift) in 10 bits: a square of ordinary white on dark grey, and in it the letters
/// HDR at 4 times white, which show only on a screen that goes over white.
func lettersFrame(_ hdr: HDRChoice) -> CVPixelBuffer {
    var pb: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, HDRPolicy.pixelFormat, [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pb)
    let b = pb!
    CVBufferSetAttachment(b, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_2020, .shouldPropagate)
    CVBufferSetAttachment(b, kCVImageBufferTransferFunctionKey, HDRPolicy.transfer(hdr), .shouldPropagate)
    CVBufferSetAttachment(b, kCVImageBufferYCbCrMatrixKey, HDRPolicy.matrix, .shouldPropagate)
    let times = HDRTestPlan.picture(width: width, height: height)
    CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
    let y = CVPixelBufferGetBaseAddressOfPlane(b, 0)!, uv = CVPixelBufferGetBaseAddressOfPlane(b, 1)!
    for row in 0 ..< height {
        let line = (y + row * CVPixelBufferGetBytesPerRowOfPlane(b, 0)).assumingMemoryBound(to: UInt16.self)
        for x in 0 ..< width { line[x] = UInt16((64 + 876 * HDRPolicy.code(timesWhite: times[row * width + x], in: hdr)).rounded()) << 6 }
    }
    for row in 0 ..< height / 2 {
        let line = (uv + row * CVPixelBufferGetBytesPerRowOfPlane(b, 1)).assumingMemoryBound(to: UInt16.self)
        for x in 0 ..< width { line[x] = 512 << 6 }
    }
    return b
}

func description(_ sets: ParameterSets) -> CMVideoFormatDescription? {
    let copies = sets.sets.map { [UInt8]($0) }
    let pointers = copies.map { c in let p = UnsafeMutablePointer<UInt8>.allocate(capacity: c.count); p.initialize(from: c, count: c.count); return UnsafePointer(p) }
    var desc: CMVideoFormatDescription?
    CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: nil, parameterSetCount: copies.count, parameterSetPointers: pointers, parameterSetSizes: copies.map(\.count),
                                                        nalUnitHeaderLength: Int32(sets.nalUnitHeaderLength), extensions: nil, formatDescriptionOut: &desc)
    return desc
}

/// The luma code (0 to 1) in the middle of the letter H's left bar, and of the white beside it, out of a keyframe decoded in
/// 10 bits by the software decoder.
func decodedCodes(_ data: Data, _ desc: CMVideoFormatDescription, look: ((CVPixelBuffer) -> Void)? = nil) -> (letter: Double, white: Double, light: HDRPicture.Light?)? {
    var session: VTDecompressionSession?
    VTDecompressionSessionCreate(allocator: nil, formatDescription: desc,
                                 decoderSpecification: [kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder: false] as CFDictionary,
                                 imageBufferAttributes: [kCVPixelBufferPixelFormatTypeKey: HDRPicture.decodedFormat] as CFDictionary, outputCallback: nil, decompressionSessionOut: &session)
    var block: CMBlockBuffer?, sample: CMSampleBuffer?, size = data.count
    CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: data.count, blockAllocator: nil, customBlockSource: nil, offsetToData: 0,
                                       dataLength: data.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
    guard let session, let block else { return nil }
    defer { VTDecompressionSessionInvalidate(session) }
    data.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: data.count) }
    CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: desc, sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil,
                              sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
    guard let sample else { return nil }
    var out: (Double, Double, HDRPicture.Light?)?
    VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil) { _, _, image, _, _ in
        guard let image else { return }
        CVPixelBufferLockBaseAddress(image, .readOnly); defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        let row = CVPixelBufferGetBaseAddressOfPlane(image, 0)! + height / 2 * CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        func code(_ x: Double) -> Double { (Double(row.assumingMemoryBound(to: UInt16.self)[Int(x * Double(width))] >> 6) - 64) / 876 }
        out = (code(HDRTestPlan.inLetter), code(HDRTestPlan.besideLetter), HDRPicture.light(image, curve: HDRPicture.curve(desc)))
        look?(image)
    }
    VTDecompressionSessionWaitForAsynchronousFrames(session)
    return out
}

func encoded(_ hdr: HDRChoice, letters: Bool = false, comparing: Bool = false) -> (data: Data, sets: ParameterSets)? {
    guard let enc = try? HEVCEncoder(width: comparing ? ComparePicture.width : width, height: comparing ? ComparePicture.height : height, fps: 30, bitrate: 20_000_000, prioritizeSpeed: true, software: true, hdr: hdr) else { return nil }
    let done = DispatchSemaphore(value: 0)
    var got: (Data, ParameterSets)?
    enc.onEncoded = { frame, isKey, sets, _ in
        if got == nil, isKey, let sets, let data = StreamMessage(framed: frame)?.payload { got = (Data(data), sets); done.signal() }
    }
    let frame = comparing ? ComparePicture.frame() : letters ? lettersFrame(hdr) : pattern()
    let fed = letters || comparing ? frame : hdr.isOn ? HDRTestFrame(width: width, height: height, hdr: hdr)?.convert(frame) : frame
    guard let fed else { return nil }
    enc.encode(fed, pts: CMClockGetTime(CMClockGetHostTimeClock()))
    guard done.wait(timeout: .now() + 10) == .success else { return nil }
    return got
}

/// A frame's NAL units without their lengths, and units with them again.
func bareUnits(_ d: Data) -> [Data] {
    let b = [UInt8](d); var i = 0, out: [Data] = []
    while i + 5 <= b.count { let n = Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3]); out.append(Data(b[i + 4 ..< i + 4 + n])); i += 4 + n }
    return out
}
func whole(_ units: [Data]) -> Data { units.reduce(Data()) { d, u in d + Data((0 ..< 4).reversed().map { UInt8(u.count >> ($0 * 8) & 255) }) + u } }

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
          "\(HDRPolicy.curve(c)): the device reads back the light the Mac wrote")
}
for hdr in HDRChoice.allCases {
    let name = hdr.isOn ? HDRPolicy.curve(hdr) : "8-bit"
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
    check((data.range(of: Data([0x90, 0x04]) + HDRPolicy.lightLevels(HDRPolicy.peakNits(room: HDRPolicy.sillsSaid))) != nil) == (hdr == .pq), "\(name): \(hdr == .pq ? "says how bright it gets, 500 nits" : "says no light levels")")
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
// Light over white, from the capture's codes to the device's decoder (Noah, 2026-12-23: "I can't see the HDR in the right
// square"): what goes in at 4 times white comes out at 4 times white, and the format says all that iOS goes by.
var pictures: [(HDRChoice, Data, ParameterSets)] = []
for hdr in [HDRChoice.pq, .hlg] {
    let name = HDRPolicy.curve(hdr)
    guard let (data, sets) = encoded(hdr, letters: true), let again = ParameterSets(encoded: sets.encoded()), let desc = description(again) else { check(false, "\(name): the letters' frame"); continue }
    pictures.append((hdr, data, sets))
    let told = HDRPicture.told(desc)
    print("     \(told)")
    check(told.contains("primaries ITU_R_2020") && told.contains("matrix ITU_R_2020") && told.contains("10 bits") && HDRPicture.curve(desc) == hdr,
          "\(name): the format names the primaries, the curve, the matrix and 10 bits")
    guard let got = decodedCodes(data, desc) else { check(false, "\(name): the letters' frame decoded"); continue }
    let letter = HDRPicture.timesWhite(got.letter, in: hdr), white = HDRPicture.timesWhite(got.white, in: hdr)
    check(abs(letter - 4) < 0.15 && abs(white - 1) < 0.03, "\(name): 4 times white comes out as \(String(format: "%.2f", letter)), white as \(String(format: "%.2f", white))")
    check(got.light.map { abs($0.brightest - 4) < 0.15 && abs(($0.white ?? 0) - 1) < 0.03 } == true,
          "\(name): the frame's light, as Stats for Nerds says it with -SillHDRLog: \(got.light.map(HDRPicture.words) ?? "none")")
}
// The picture two drawings of which are held side by side (-SillHDRCompare), as the device's half gets it: every level where it
// belongs after the encoder and the decoder, the same left and right. Its light fields say 500 nits as the Mac's stream does, and,
// for the device alone (-SillHDRCompare 2 and 3), 1,000 and 4,000: the same picture, two messages changed.
var compared: [(said: Int, sets: ParameterSets, head: Data)] = [], compare = Data()
if let (data, sets) = encoded(.pq, comparing: true) {
    func message(_ said: Int) -> [(old: Data, new: Data)] {
        // An SEI message's bytes in a NAL unit (39): no two zero bytes before one under four.
        func unit(_ kind: UInt8, _ body: Data) -> Data {
            var out = Data(), zeros = 0
            for b in [0x4E, 0x01, kind, UInt8(body.count)] + body + [0x80] {
                if zeros == 2, b < 4 { out.append(3); zeros = 0 }
                out.append(b); zeros = b == 0 ? zeros + 1 : 0
            }
            return out
        }
        return [(unit(0x89, HDRPolicy.masteringDisplay(500)), unit(0x89, HDRPolicy.masteringDisplay(said))), (unit(0x90, HDRPolicy.lightLevels(500)), unit(0x90, HDRPolicy.lightLevels(said)))]
    }
    let all = bareUnits(data), seis = all.filter { $0[$0.startIndex] >> 1 == 39 }
    compare = whole(all.filter { $0[$0.startIndex] >> 1 != 39 })
    for said in [500, 1000, 4000] {
        let swaps = message(said)
        func turned(_ d: Data) -> Data { swaps.first { $0.old == d }?.new ?? d }
        compared.append((said, ParameterSets(nalUnitHeaderLength: sets.nalUnitHeaderLength, sets: sets.sets.map(turned)), whole(seis.map(turned))))
    }
    check(seis.count == 2 && message(500).allSatisfy { m in seis.contains(m.old) && sets.sets.contains(m.old) }, "side by side: the stream's own two messages found in its keyframe and its sets")
    for (said, sets, head) in compared {
        guard let desc = description(sets) else { check(false, "side by side, \(said) nits said: the format"); continue }
        check(HDRPicture.told(desc).contains("light levels " + HDRPolicy.lightLevels(said).map { String(format: "%02x", $0) }.joined()), "side by side: the device reads \(said) nits said: \(HDRPicture.told(desc))")
        let codes = decodedCodes(head + compare, desc) { image in
            for half in [0, 1] {
                let r = ComparePicture.read(image, half: half), wants = ComparePicture.bars + [ComparePicture.white] + ComparePicture.letters, got = r.bars + [r.white] + r.letters
                // The letters by their brightest pixel, which an encoder leaves a few codes over at an edge.
                check(zip(got, wants).enumerated().allSatisfy { i, v in abs(ComparePicture.code(v.0) - ComparePicture.code(v.1)) < (i < 7 ? 1.6 : 4.6) / 876 }, "side by side, \(said) said, \(half == 0 ? "left" : "right"): \(got.map { Int($0.rounded()) })")
            }
        }
        check(codes?.light.map { abs($0.brightest - 40) < 1 && abs(($0.white ?? 0) - 2.03) < 0.05 } == true, "side by side: its light: \(codes?.light.map(HDRPicture.words) ?? "none")")
    }
} else { check(false, "side by side: the software encoder gave a keyframe") }
if let at = CommandLine.arguments.firstIndex(of: "--write"), CommandLine.arguments.count > at + 1, pictures.count == 2 {
    var text = "#if DEBUG\nimport Foundation\n\n/// The HDR test's picture (HDRTest) as Sill's encoder makes it, a keyframe with its parameter sets in each curve, and the\n"
        + "/// picture held side by side (HDRCompare). Written by\n"
        + "/// `Scripts/hdr-check/run.sh --write` (the software encoder); never by hand.\nenum HDRTestFrames {\n"
    for (hdr, data, sets) in pictures {
        text += "    static let \(hdr.rawValue) = (sets: \"\(sets.encoded().base64EncodedString())\",\n               frame: \"\(data.base64EncodedString())\")\n"
    }
    text += "    /// By how many nits its light fields say: its parameter sets, and the messages that go before `compared` in its frame.\n    static let compare: [Int: (sets: String, head: String)] = [\n"
        + compared.map { "        \($0.said): (sets: \"\($0.sets.encoded().base64EncodedString())\",\n              head: \"\($0.head.base64EncodedString())\"),\n" }.joined()
        + "    ]\n    static let compared = \"\(compare.base64EncodedString())\"\n"
    try! (text + "}\n#endif\n").write(toFile: CommandLine.arguments[at + 1], atomically: true, encoding: .utf8)
    print("wrote \(CommandLine.arguments[at + 1]): \(pictures.map { "\($0.1.count) bytes" })")
}
print(fails == 0 ? "hdr-check: all passed" : "hdr-check: \(fails) failed")
exit(fails == 0 ? 0 : 1)
