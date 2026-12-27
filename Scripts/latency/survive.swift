import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

// TEST ONLY: does the code in the picture (iOSClient/LatencyCode.swift) come through the encoder? Pictures with a new code each,
// over a page that scrolls and a band of noise as a video in a window is, through VideoToolbox's SOFTWARE HEVC encoder (the device's own
// CameraEncoder, which refuses a hardware session) at bitrates far under Sill's lowest, decoded by the software decoder, found
// and read. No display, no network, no hardware encoder. usage: survive [WIDTHxHEIGHT] [FRAMES]
// Passes when no picture is ever read as another's code, and all are read at every bitrate from `must` up.

setvbuf(stdout, nil, _IOLBF, 0)
let size = (CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "1402x850").split(separator: "x").compactMap { Int($0) }
let count = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) ?? 60 : 60
let width = size[0] & ~1, height = size[1] & ~1, side = Double(width) / 1402 * 24
let must = 4       // Mbit/s at 120 frames a second

func luma(_ image: CVPixelBuffer) -> (UnsafeMutablePointer<UInt8>, Int) {
    (CVPixelBufferGetBaseAddressOfPlane(image, 0)!.assumingMemoryBound(to: UInt8.self), CVPixelBufferGetBytesPerRowOfPlane(image, 0))
}
let noise = [UInt8]((0..<(width * 4)).map { _ in UInt8.random(in: 40...210) })
let page = [UInt8]((0..<(width * 2 + 4096)).map { UInt8(truncatingIfNeeded: ($0 / 6 % 3 == 0 ? 60 : 200) + $0 / 90 % 24) })
var pool: CVPixelBufferPool?
CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferWidthKey: width,
                                   kCVPixelBufferHeightKey: height, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pool)
var bad = false
for mbps in [40, 16, 8, 4, 2, 1] {
    guard case .success(let encoder) = CameraEncoder.make(width: width, height: height, fps: 120, bitrate: mbps * 1_000_000, software: true), !encoder.hardware else { print("no software HEVC encoder here"); exit(3) }
    var session: VTDecompressionSession?, format: CMVideoFormatDescription?
    var read = 0, wrong = 0, missed = 0, bytes = 0, found: LatencyCode.Place?
    for i in 0..<count {
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool!, &made)
        let image = made!, code = LatencyCode.reading(at: 1_766_000_000 + Double(i) / 120, taps: i / 20, tapAge: Double(i % 20) / 120, toRefresh: 0.004)
        CVPixelBufferLockBaseAddress(image, [])
        let (y, row) = luma(image), squares = LatencyCode.squares(code), x0 = Double(width) * 0.3, y0 = Double(height) * 0.55
        for l in 0..<height {
            let from = (height / 3..<height / 3 + height / 8).contains(l) ? noise.withUnsafeBytes { $0.baseAddress! } + Int.random(in: 0..<(width * 3)) : page.withUnsafeBytes { $0.baseAddress! } + (i * 12 + (l / 24) * 37) % 4000
            memcpy(y + l * row, from, width)
        }
        for l in Int(y0 - side)..<Int(y0 + 6 * side) { for x in Int(x0 - side)..<Int(x0 + 18 * side) {
            let c = Int(((Double(x) + 0.5 - x0) / side).rounded(.down)), r = Int(((Double(l) + 0.5 - y0) / side).rounded(.down))
            y[l * row + x] = c >= 0 && c < 17 && r >= 0 && r < 5 && squares[r][c] ? 16 : 235
        } }
        memset(CVPixelBufferGetBaseAddressOfPlane(image, 1)!, 128, CVPixelBufferGetBytesPerRowOfPlane(image, 1) * (height / 2))
        CVPixelBufferUnlockBaseAddress(image, [])
        let done = DispatchSemaphore(value: 0)
        var output: CameraEncoder.Output?
        guard encoder.encode(image, pts: CMTime(value: CMTimeValue(i), timescale: 120), keyframe: i == 0, done: { _, o in output = o; done.signal() }) == noErr else { missed += 1; continue }
        done.wait()
        guard let output else { missed += 1; continue }
        bytes += i > 0 ? output.data.count : 0
        if let sets = output.parameterSets, session == nil {
            let buffers = sets.sets.map { s in let p = UnsafeMutablePointer<UInt8>.allocate(capacity: s.count); s.copyBytes(to: p, count: s.count); return UnsafePointer(p) }
            CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: nil, parameterSetCount: buffers.count, parameterSetPointers: buffers, parameterSetSizes: sets.sets.map(\.count),
                                                                nalUnitHeaderLength: Int32(sets.nalUnitHeaderLength), extensions: nil, formatDescriptionOut: &format)
            VTDecompressionSessionCreate(allocator: nil, formatDescription: format!, decoderSpecification: [kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder: false] as CFDictionary,
                                         imageBufferAttributes: [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange] as CFDictionary, outputCallback: nil, decompressionSessionOut: &session)
        }
        guard let session, let format else { print("no decoder"); exit(3) }
        var block: CMBlockBuffer?, sample: CMSampleBuffer?, length = output.data.count
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: length, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: length, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        output.data.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: length) }
        CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1, sampleSizeArray: &length, sampleBufferOut: &sample)
        var got: LatencyCode.Reading?
        VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample!, flags: [], infoFlagsOut: nil) { status, _, image, _, _ in
            guard status == noErr, let image else { return }
            CVPixelBufferLockBaseAddress(image, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
            let (y, row) = luma(image), plane = LatencyCode.Plane(base: UnsafePointer(y), width: width, height: height, row: row, step: 1)
            if let place = found { got = LatencyCode.read(plane, at: place) } else if let f = LatencyCode.find(plane) { found = f.place; got = f.reading }
        }
        VTDecompressionSessionWaitForAsynchronousFrames(session)
        if got == code { read += 1 } else if got == nil { missed += 1 } else { wrong += 1 }
    }
    print("\(mbps) Mbit/s asked (\(bytes * 8 * 120 / max(1, count - 1) / 1_000_000) made): \(read) of \(count) read, \(missed) not read, \(wrong) read wrong")
    if wrong > 0 || (mbps >= must && read < count) { bad = true }
}
print(bad ? "survive: FAILED" : "survive: passed (\(width)×\(height), squares of \(Int(side)) pixels)")
exit(bad ? 1 : 0)
