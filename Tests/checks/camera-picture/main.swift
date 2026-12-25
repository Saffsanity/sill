import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

// What an app that uses Sill Camera gets, picture by picture (docs/camera-plan.md §24), compiled as one module with
// Sources/CameraFeed: the code between a device's decoded picture and the app's sample, on both sides of Sill Camera's
// sink stream, with a stand-in for CoreMediaIO. Until 2026-12-22 nothing ran it before a person did, and no app ever
// showed a device's picture: Sill Camera described each one as it had described its own words, CoreMedia refused it, and
// nothing said so.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias P = CameraFeedPolicy
let nv12 = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange

// MARK: - Pictures

/// A picture of `w` × `h` in NV12 whose rows say where they are: row `y` has a luma of 40 + 180 y / h, and a chroma away
/// from grey. `tagged`: with the colour tags a decoded picture carries.
func picture(_ w: Int, _ h: Int, tagged: Bool = true) -> CVPixelBuffer {
    var made: CVPixelBuffer?
    CVPixelBufferCreate(nil, w, h, nv12, [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &made)
    let image = made!
    CVPixelBufferLockBaseAddress(image, [])
    let luma = CVPixelBufferGetBaseAddressOfPlane(image, 0)!, row = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
    for y in 0..<h { memset(luma + y * row, Int32(40 + 180 * y / h), w) }
    let chroma = CVPixelBufferGetBaseAddressOfPlane(image, 1)!.assumingMemoryBound(to: UInt8.self), crow = CVPixelBufferGetBytesPerRowOfPlane(image, 1)
    for y in 0..<(h / 2) { for x in 0..<(w / 2) { chroma[y * crow + 2 * x] = 90; chroma[y * crow + 2 * x + 1] = 170 } }
    CVPixelBufferUnlockBaseAddress(image, [])
    if tagged {
        for (key, value) in [(kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2), (kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2),
                             (kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2)] {
            CVBufferSetAttachment(image, key, value, .shouldPropagate)
        }
    }
    return image
}
func luma(_ image: CVPixelBuffer, _ x: Int, _ y: Int) -> Int {
    CVPixelBufferLockBaseAddress(image, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
    return Int((CVPixelBufferGetBaseAddressOfPlane(image, 0)!.assumingMemoryBound(to: UInt8.self) + y * CVPixelBufferGetBytesPerRowOfPlane(image, 0))[x])
}
/// Sill Camera's own words are drawn in grey; every picture here, and the recorded ones, has a colour.
func coloured(_ image: CVPixelBuffer) -> Bool {
    CVPixelBufferLockBaseAddress(image, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
    let base = CVPixelBufferGetBaseAddressOfPlane(image, 1)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRowOfPlane(image, 1)
    let w = CVPixelBufferGetWidthOfPlane(image, 1), h = CVPixelBufferGetHeightOfPlane(image, 1)
    for y in stride(from: 0, to: h, by: 8) { for x in stride(from: 0, to: w, by: 8) where abs(Int(base[y * row + 2 * x]) - 128) > 12 || abs(Int(base[y * row + 2 * x + 1]) - 128) > 12 { return true } }
    return false
}

/// Sill Camera's own still with this line.
func still(_ line: String, _ w: Int, _ h: Int) -> CVPixelBuffer {
    Placeholder.draw(.init(title: P.Copy.title, line: line, format: .init(width: w, height: h)))!
}

// MARK: - The app, and Sill

/// An app that opened Sill Camera, with Sill feeding it as CameraSink does, one second of this Mac's clock at a time.
final class App {
    let engine = CameraFeedEngine()
    let sill = UUID()
    let fitter = CameraFit()
    var samples = CameraSamples()
    var t = 1000.0
    var got: [(image: CVPixelBuffer, time: Double, duration: Double)] = []
    var demands: [String] = []
    var logged: [String] = []
    var fills = true
    let width: Int, height: Int, fps: Int

    init(width: Int = 1920, height: Int = 1080, fps: Int = 30, opened: Bool = true) {
        self.width = width; self.height = height; self.fps = fps
        engine.send = { [unowned self] sample, _ in
            // What an app may ask of any sample: a picture, and a description that is the picture's own.
            guard let image = CMSampleBufferGetImageBuffer(sample), let description = CMSampleBufferGetFormatDescription(sample) else { check(false, "a sample without a picture"); return }
            check(CMVideoFormatDescriptionMatchesImageBuffer(description, imageBuffer: image), "a sample whose description is not its picture's")
            self.got.append((image, CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)), CMTimeGetSeconds(CMSampleBufferGetDuration(sample))))
        }
        engine.demandChanged = { [unowned self] text in self.demands.append(text) }
        engine.log = { [unowned self] line in self.logged.append(line) }
        let verdict = engine.sinkStart(client: sill, seen: .init(signingID: nil, pid: 7, team: "TEAM000000", token: .connection, process: 0))
        check(verdict == .accept, "Sill's feed taken")
        if opened { open() }
    }
    func open() {
        check(engine.formatChosen(P.formats.firstIndex(of: .init(width: width, height: height))!), "a size Sill Camera offers")
        engine.frameDurationChosen(seconds: 1 / Double(fps))
        engine.sourceStarted(apps: [.init(id: "com.apple.PhotoBooth", pid: 8)])
    }
    var demand: P.Demand { engine.policy.demand }
    func ticks(_ seconds: Double) { let end = t + seconds; while t < end { t += P.tickInterval; engine.tick(at: t) } }
    /// Sill says what to show, through its feed.
    func say(_ show: P.Show) {
        guard case .success(let sample) = samples.make(CameraWords.image(P.encode(show))!, fps: 30, at: CameraSamples.time(t)) else { check(false, "Sill's words make no sample"); return }
        engine.take(CMSampleBufferGetImageBuffer(sample)!, from: sill, more: false, at: t)
    }
    /// A device's picture as Sill hands it over: fitted, a sample, through the sink.
    func hand(_ image: CVPixelBuffer, from client: UUID? = nil) {
        guard case .success(let fitted) = fitter.fit(image, width: width, height: height, fillsUpright: fills) else { check(false, "a picture that does not fit"); return }
        switch samples.make(fitted, fps: fps, at: CameraSamples.time(t)) {
        case .success(let sample): engine.take(CMSampleBufferGetImageBuffer(sample)!, from: client ?? sill, more: false, at: t)
        case .failure(let why): check(false, "Sill's sample refused: \(why)")
        }
    }
    /// Pictures of the last ticks, and words.
    func count() -> (pictures: Int, words: Int) {
        let n = got.reduce(into: (0, 0)) { if coloured($1.image) { $0.0 += 1 } else { $0.1 += 1 } }
        got = []
        return n
    }
}

let duo = P.Show.device(name: "iPhone Duo", paused: false)

// MARK: - The first real try (2026-12-22): words first, then the device's pictures

for (w, h) in [(1920, 1080), (1280, 720)] {
    let app = App(width: w, height: h)
    app.say(duo)
    app.ticks(0.5)
    let before = app.count()
    check(before.pictures == 0 && before.words >= 1 && app.demand.shows == "words", "\(w)×\(h): the words first (\(before))")
    for _ in 0..<30 { app.hand(picture(1080, 1920)); app.ticks(1.0 / 30) }
    let live = app.count()
    check(live.pictures >= 30 && live.words == 0, "\(w)×\(h): a second of the device's pictures reaches the app: \(live)")
    check(app.demand.shows == "picture" && app.demand.why == nil && app.logged.isEmpty, "\(w)×\(h): and Sill hears so: \(P.encode(app.demand)), \(app.logged)")
    // Paused, back, another device: words and pictures by turns, each described as itself.
    for turn in 0..<4 {
        app.say(.device(name: "iPhone Duo", paused: true, why: "background"))
        app.ticks(0.3)
        let paused = app.count()
        check(paused.pictures == 0 && paused.words >= 1 && !app.engine.holdsPicture, "\(w)×\(h), turn \(turn): paused, words alone and no picture kept (\(paused))")
        app.say(duo)
        for _ in 0..<10 { app.hand(picture(1080, 1920, tagged: turn % 2 == 0)); app.ticks(1.0 / 30) }
        let back = app.count()
        check(back.pictures >= 10, "\(w)×\(h), turn \(turn): back, the pictures too (\(back))")
    }
}

// The words change while an app watches: the new ones at once, with no tick between, and never the old ones again.
do {
    func same(_ a: CVPixelBuffer, _ b: CVPixelBuffer) -> Bool {
        guard CVPixelBufferGetWidth(a) == CVPixelBufferGetWidth(b), CVPixelBufferGetHeight(a) == CVPixelBufferGetHeight(b) else { return false }
        for y in stride(from: 0, to: CVPixelBufferGetHeight(a), by: 3) { for x in stride(from: 0, to: CVPixelBufferGetWidth(a), by: 3) where luma(a, x, y) != luma(b, x, y) { return false } }
        return true
    }
    let app = App(width: 1280, height: 720)
    app.say(duo)
    app.ticks(0.2)
    let waits = still(P.Copy.starting("iPhone Duo"), 1280, 720), paused = still(P.Copy.paused("iPhone Duo", "background"), 1280, 720)
    check(!same(waits, paused) && app.got.last.map { same($0.image, waits) } == true, "waiting for the camera: those words")
    app.got = []
    app.say(.device(name: "iPhone Duo", paused: true, why: "background"))
    check(app.got.count == 1 && same(app.got[0].image, paused), "paused: the new words at once (\(app.got.count))")
    app.ticks(0.3)
    check(app.got.allSatisfy { same($0.image, paused) }, "and only those from then on")
}

// MARK: - A device's recorded pictures, decoded as the Mac's receiver decodes them (software), each in its order

do {
    let file = try! Data(contentsOf: URL(fileURLWithPath: "Scripts/camera/fixture-640x360.bin"))
    func u16(_ at: Int) -> Int { Int(file[at]) << 8 | Int(file[at + 1]) }
    func u32(_ at: Int) -> Int { u16(at) << 16 | u16(at + 2) }
    check(file.prefix(8) == Data("SILLCAM1".utf8), "the recorded stream")
    let count = u16(14)
    var at = 16
    let ps = file.subdata(in: at + 4..<at + 4 + u32(at)); at += 4 + ps.count
    var frames: [Data] = []
    for _ in 0..<count { let n = u32(at + 1); frames.append(file.subdata(in: at + 5..<at + 5 + n)); at += 5 + n }
    var sets: [Data] = [], p = 2
    for _ in 0..<Int(ps[1]) { let n = Int(ps[p]) << 8 | Int(ps[p + 1]); sets.append(ps.subdata(in: p + 2..<p + 2 + n)); p += 2 + n }
    let pointers = sets.map { s -> UnsafeMutablePointer<UInt8> in let m = UnsafeMutablePointer<UInt8>.allocate(capacity: s.count); s.copyBytes(to: m, count: s.count); return m }
    var desc: CMVideoFormatDescription?
    CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: nil, parameterSetCount: sets.count, parameterSetPointers: pointers.map { UnsafePointer($0) },
                                                        parameterSetSizes: sets.map(\.count), nalUnitHeaderLength: Int32(ps[0]), extensions: nil, formatDescriptionOut: &desc)
    let attributes: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: nv12, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
    let spec: [CFString: Any] = [kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder: false]
    var made: VTDecompressionSession?
    let status = VTDecompressionSessionCreate(allocator: nil, formatDescription: desc!, decoderSpecification: spec as CFDictionary, imageBufferAttributes: attributes as CFDictionary,
                                              outputCallback: nil, decompressionSessionOut: &made)
    check(status == noErr && made != nil, "a software decoder: \(status)")
    if let vt = made {
        let app = App(width: 1280, height: 720)
        app.say(duo)
        app.ticks(0.2)
        _ = app.count()
        var numbers: [Int] = []
        for (i, f) in frames.prefix(60).enumerated() {
            var block: CMBlockBuffer?, sample: CMSampleBuffer?, size = f.count, timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMTime(value: Int64(i), timescale: 30), decodeTimeStamp: .invalid)
            CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: f.count, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: f.count, flags: 0, blockBufferOut: &block)
            CMBlockBufferAssureBlockMemory(block!)
            f.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: f.count) }
            CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: desc, sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
            var decoded: CVPixelBuffer?
            VTDecompressionSessionDecodeFrame(vt, sampleBuffer: sample!, flags: [], infoFlagsOut: nil) { _, _, image, _, _ in decoded = image }
            VTDecompressionSessionWaitForAsynchronousFrames(vt)
            guard let decoded else { check(false, "picture \(i) does not decode"); continue }
            app.hand(decoded)
            // Its number, in sixteen blocks along the top (make-fixture.swift), as the app reads it at twice the size.
            if let last = app.got.last { numbers.append((0..<16).reduce(0) { $0 << 1 | (luma(last.image, $1 * 80 + 40, 24) > 128 ? 1 : 0) }) }
            app.ticks(1.0 / 30)
        }
        check(numbers == Array(0..<min(60, frames.count)), "the app sees each recorded picture, in order: \(numbers.count) of \(min(60, frames.count)): \(numbers.prefix(8))…")
        let n = app.count()
        check(n.words == 0 && app.demand.shows == "picture", "and no words between them: \(n)")
    }
}

// MARK: - How a picture lies in the app's frame

do {
    func fitted(_ w: Int, _ h: Int, into: (Int, Int) = (1920, 1080), fills: Bool = true, _ fit: CameraFit = CameraFit()) -> CVPixelBuffer {
        switch fit.fit(picture(w, h), width: into.0, height: into.1, fillsUpright: fills) {
        case .success(let image): return image
        case .failure(let why): check(false, "\(w)×\(h) does not fit: \(why)"); return picture(into.0, into.1)
        }
    }
    // Upright: the middle rows (of 1080×1920, 656 to 1263: a luma of 101 to 158), from side to side.
    let filled = fitted(1080, 1920)
    check((99...104).contains(luma(filled, 960, 2)) && (155...161).contains(luma(filled, 960, 1077)), "upright: the middle fills the frame: \(luma(filled, 960, 2)) to \(luma(filled, 960, 1077))")
    check(luma(filled, 2, 540) > 90 && luma(filled, 1917, 540) > 90, "no black at its sides: \(luma(filled, 2, 540)), \(luma(filled, 1917, 540))")
    // With the switch off: the whole of it, black at its sides (608 of 1,920 across).
    let whole = fitted(1080, 1920, fills: false)
    check((38...45).contains(luma(whole, 960, 2)) && (215...222).contains(luma(whole, 960, 1077)), "whole: its first and last rows: \(luma(whole, 960, 2)), \(luma(whole, 960, 1077))")
    check(luma(whole, 600, 540) < 20 && luma(whole, 1320, 540) < 20 && luma(whole, 960, 540) > 90, "black at its sides, the picture between")
    // Sideways: whole either way.
    for fills in [true, false] {
        let wide = fitted(1280, 720, fills: fills)
        check((38...45).contains(luma(wide, 3, 2)) && (215...222).contains(luma(wide, 1916, 1077)), "sideways: the whole of it fills the frame")
    }
    // Left stays left, however it is fitted (2026-12-23): a picture dark on its left and light on its right.
    for (w, h, fills) in [(1080, 1920, true), (1080, 1920, false), (1280, 720, true), (1280, 720, false)] {
        let sided = picture(w, h)
        CVPixelBufferLockBaseAddress(sided, [])
        let base = CVPixelBufferGetBaseAddressOfPlane(sided, 0)!, row = CVPixelBufferGetBytesPerRowOfPlane(sided, 0)
        for y in 0..<h { memset(base + y * row, 60, w / 2); memset(base + y * row + w / 2, 200, w - w / 2) }
        CVPixelBufferUnlockBaseAddress(sided, [])
        guard case .success(let image) = CameraFit().fit(sided, width: 1920, height: 1080, fillsUpright: fills) else { check(false, "a sided picture that does not fit"); continue }
        check((55...65).contains(luma(image, 800, 540)) && (195...205).contains(luma(image, 1120, 540)), "\(w)×\(h), \(fills ? "filled" : "whole"): not mirrored: \(luma(image, 800, 540)), \(luma(image, 1120, 540))")
    }
    // One fitter for a session's changes: turned, the switch, another size, and back.
    let one = CameraFit()
    for (w, h, into, fills, black) in [(1080, 1920, (1920, 1080), true, false), (1080, 1920, (1920, 1080), false, true), (1080, 1920, (1280, 720), false, true),
                                       (1080, 1920, (1280, 720), true, false), (1920, 1080, (1280, 720), true, false), (1080, 1920, (1920, 1080), true, false)] {
        let image = fitted(w, h, into: into, fills: fills, one)
        check(CVPixelBufferGetWidth(image) == into.0 && CVPixelBufferGetHeight(image) == into.1, "\(w)×\(h) into \(into): \(CVPixelBufferGetWidth(image))×\(CVPixelBufferGetHeight(image))")
        check((luma(image, 2, into.1 / 2) < 20) == black, "\(w)×\(h) into \(into), \(fills ? "filled" : "whole"): black at the side is \(!black)")
        check(CVPixelBufferGetIOSurface(image) != nil, "in memory Sill Camera can read in its own process")
    }
}

// MARK: - Samples: each described as its own picture, whatever came before

do {
    var samples = CameraSamples(), made = 0
    let kinds: [CVPixelBuffer] = [picture(1920, 1080), picture(1920, 1080, tagged: false), picture(1280, 720), picture(1280, 720, tagged: false),
                                  still("x", 1920, 1080), CameraWords.image("{}")!]
    for i in 0..<600 {
        let image = kinds[(i * i + i / 7) % kinds.count]
        guard case .success(let sample) = samples.make(image, fps: i % 2 == 0 ? 30 : 24, at: CameraSamples.time(Double(i) / 30)) else { check(false, "sample \(i) refused"); continue }
        made += 1
        if !CMVideoFormatDescriptionMatchesImageBuffer(CMSampleBufferGetFormatDescription(sample)!, imageBuffer: image) { check(false, "sample \(i) described as another picture") }
        if abs(CMTimeGetSeconds(CMSampleBufferGetDuration(sample)) - (i % 2 == 0 ? 1.0 / 30 : 1.0 / 24)) > 1e-6 { check(false, "sample \(i) of the wrong length") }
    }
    check(made == 600, "six kinds of picture in any order: \(made) of 600 samples")
    // The same description for the same kind: made once, not at every picture.
    guard case .success(let a) = samples.make(kinds[0], fps: 30, at: .zero), case .success(let b) = samples.make(kinds[0], fps: 30, at: .zero) else { fatalError() }
    check(CMSampleBufferGetFormatDescription(a) === CMSampleBufferGetFormatDescription(b), "one description for a run of the same")
}

// MARK: - The stream an app gets

do {
    // Steady at its rate, whatever the device sends: 15 pictures a second, 30 samples a second, their times rising.
    let app = App()
    app.say(duo)
    app.hand(picture(1920, 1080))
    _ = app.count()
    let from = app.t
    // Each comes a little before the tick that would send the last one again.
    for _ in 0..<30 { app.hand(picture(1920, 1080)); app.ticks(2.5 * P.tickInterval); app.t += 0.9 * P.tickInterval }
    let seconds = app.t - from, times = app.got.map(\.time)
    check((Double(app.got.count) / seconds - 30).magnitude < 3, "30 a second from 15: \(app.got.count) in \(seconds) s")
    check(zip(times, times.dropFirst()).allSatisfy { $0 < $1 }, "each later than the last")
    check(app.got.allSatisfy { abs($0.duration - 1.0 / 30) < 1e-6 }, "each a thirtieth of a second long")
    // Nothing more comes: the last picture for a second, then the words; after five, what to do.
    _ = app.count()
    app.ticks(0.9)
    check(app.count().words == 0, "the last picture stands for a second")
    app.ticks(0.5)
    check(app.count().words > 0 && app.demand.shows == "words", "then the words")
    // A stranger's pictures and words: nothing.
    app.hand(picture(1920, 1080), from: UUID())
    app.engine.take(CameraWords.image(P.encode(.device(name: "Eve", paused: false)))!, from: UUID(), more: false, at: app.t)
    check(app.count().pictures == 0 && app.engine.policy.show == duo && app.logged.count == 1, "another program's are not taken (\(app.logged))")
    // The app leaves: no picture kept, nothing said of what it saw; the next one starts with words again.
    app.hand(picture(1920, 1080))
    check(app.engine.holdsPicture && app.demand.shows == "picture", "a picture again")
    app.engine.sourceStopped()
    app.say(.waiting)
    check(!app.engine.holdsPicture && app.demand.shows == nil && !app.demand.running, "no app: nothing kept, nothing said")
    // The demand is said when it changes, and only then.
    check(zip(app.demands, app.demands.dropFirst()).allSatisfy { $0 != $1 } && app.demands.count >= 6 && app.demands.last == P.encode(app.demand), "each demand said once: \(app.demands.count)")
    // Sill leaves in the middle of a picture: the words for no feeder, and nothing of the device's kept.
    let left = App()
    left.say(duo); left.hand(picture(1920, 1080))
    left.engine.clientLeft(left.sill, pid: 7)
    _ = left.count()
    left.ticks(0.2)
    check(!left.engine.holdsPicture && left.count().pictures == 0, "Sill gone: words, no picture kept")
}
do {
    // An app that opens Sill Camera while a device's pictures come (a second app, a call that starts again): no words first.
    let app = App(opened: false)
    app.say(duo); app.open(); app.hand(picture(1080, 1920)); app.ticks(0.3)
    let n = app.count()
    check(n.pictures > 5 && n.words == 0, "a device that already runs: no words before its picture (\(n))")
    // The other size while it streams (a call that turns HD on): the pictures of the old size on their way are left, the new shown.
    let size = App(width: 1280, height: 720)
    size.say(duo); size.hand(picture(1080, 1920))
    check(size.engine.formatChosen(P.formats.firstIndex(of: .init(width: 1920, height: 1080))!), "the other size")
    size.hand(picture(1080, 1920))      // still fitted into 1280×720
    _ = size.count()
    size.ticks(0.1)
    check(size.count().pictures == 0, "a picture of the old size is not shown")
    if case .success(let image) = size.fitter.fit(picture(1080, 1920), width: 1920, height: 1080, fillsUpright: true) { size.engine.take(image, from: size.sill, more: false, at: size.t) }
    check(size.count().pictures == 1 && size.demand.why == nil, "one of the new size is")
}

// MARK: - The words: as they travel, and as they are drawn

do {
    for show in [P.Show.unavailable, .waiting, duo, .device(name: "Noah’s iPhone Duo — küche", paused: true, why: "multitasking")] {
        let text = P.encode(show)
        let image = CameraWords.image(text)
        check(image.flatMap(CameraWords.text) == text && image.map(CameraWords.isWords) == true, "through the feed and back: \(text)")
    }
    check(CameraWords.image(String(repeating: "x", count: 100_000)) == nil && CameraWords.text(picture(1280, 720)) == nil && !CameraWords.isWords(picture(1920, 1080)), "too long: none; a picture is no words")

    /// The columns and rows of the frame that are lit (the words are light on dark), in a band of rows.
    func lit(_ image: CVPixelBuffer, rows: ClosedRange<Double>) -> (left: Int, right: Int, rows: [Int]) {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        let base = CVPixelBufferGetBaseAddressOfPlane(image, 0)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        let w = CVPixelBufferGetWidth(image), h = CVPixelBufferGetHeight(image)
        var left = w, right = -1, found: [Int] = []
        for y in Int(rows.lowerBound * Double(h))..<Int(rows.upperBound * Double(h)) {
            var any = false
            for x in 0..<w where base[y * row + x] > 130 { any = true; left = min(left, x); right = max(right, x) }
            if any { found.append(y) }
        }
        return (left, right, found)
    }
    for (w, h) in [(1920, 1080), (1280, 720)] {
        // An L has its foot to the right of its stem: a line of them ends in one, unless the words were drawn mirrored.
        let image = still("LLLLLLLL", w, h)
        let line = lit(image, rows: 0.52...0.7)
        let top = Double(line.rows.first!) / Double(h), bottom = Double(line.rows.last!) / Double(h)
        let upper = lit(image, rows: top...(top + (bottom - top) * 0.6)), foot = lit(image, rows: (bottom - (bottom - top) * 0.12)...bottom)
        check(foot.right > upper.right + h / 200 && abs(foot.left - upper.left) <= h / 200, "\(w)×\(h): the words read from left to right: stems to \(upper.right), feet to \(foot.right)")
        check(!coloured(image) && CVPixelBufferGetIOSurface(image) != nil, "\(w)×\(h): in grey")
        // Two sentences stand on two lines, both inside the frame, however long.
        let two = still(P.Copy.cannotShow(String(repeating: "W", count: 64)), w, h)
        let lines = lit(two, rows: 0.5...0.9)
        let gaps = zip(lines.rows, lines.rows.dropFirst()).filter { $1 - $0 > h / 100 }.count
        check(gaps == 1 && lines.left > w / 100 && lines.right < w - w / 100, "\(w)×\(h): two lines, inside the frame: \(gaps + 1) lines from \(lines.left) to \(lines.right)")
    }
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
