import CameraFeed
import CoreMedia
import CoreVideo
import Foundation

/// TEST ONLY (SILL_TEST_CAMERA=app, CameraTestHook): an app that uses Sill Camera, in a test host and without CoreMediaIO.
/// Both ends' own code runs: Sill's words and fitted pictures as CameraSink hands them over (CameraWords, CameraFit,
/// CameraSamples), then Sill Camera itself as its extension runs it (CameraFeedEngine, its timer at CameraFeedPolicy's
/// tick), and the samples it gives are counted as an app would show them. A picture is told from Sill Camera's words by
/// its colour, not by what either end says of it: the words are drawn in grey. Once a second:
///
///     Test camera: an app got 30 pictures and 0 of Sill Camera's words, 1280×720
///
/// With `app:DIR` the first picture and the first words of each use are written into DIR as PNGs. What is left out is
/// CoreMediaIO between the two processes, which only an installed Sill Camera has.
final class CameraTestApp: CameraOutput, @unchecked Sendable {
    let queue: DispatchQueue? = DispatchQueue(label: "sill.camera", qos: .userInitiated)
    private var q: DispatchQueue { queue! }
    private let hook: CameraTestHook.Hook
    private let folder: String?
    var pixelFormat: OSType { CameraFeedPolicy.pixelFormat }
    var onApp: ((CameraAppUse?) -> Void)?
    var onReady: ((Bool) -> Void)?
    private(set) var ready = true

    private let engine = CameraFeedEngine()
    private let sill = UUID()
    private let fitter = CameraFit()
    private var samples = CameraSamples()
    private var use: (width: Int, height: Int, fps: Int, name: String)?
    private var tick: DispatchSourceTimer?
    private var second: DispatchSourceTimer?
    private var pictures = 0, words = 0, size = "", dumped = Set<String>(), uses = 0
    private var handed = 0
    private var fitted: String?

    init(hook: CameraTestHook.Hook, folder: String?) {
        self.hook = hook
        self.folder = folder
        engine.send = { [unowned self] sample, _ in self.got(sample) }
        engine.log = { print("Test camera: \($0)") }
        // Whom Sill Camera feeds is another check's (camera-look): here Sill is known.
        _ = engine.sinkStart(client: sill, seen: .init(signingID: nil, pid: getpid(), team: "TESTONLY00", token: .connection, process: 0))
    }

    func start() {
        CameraTestOutput.play(hook.script) { [weak self] step in
            guard let self else { return }
            switch step {
            case .on(let w, let h, let fps, let name):
                print("Test camera: \(name) opens Sill Camera at \(w)×\(h), \(fps) fps.")
                self.q.async { self.open(width: w, height: h, fps: fps, name: name) }
                self.onApp?(CameraAppUse(name: name, width: w, height: h, fps: fps))
            case .off:
                print("Test camera: no app uses Sill Camera.")
                self.q.async { self.close() }
                self.onApp?(nil)
            case .notReady:
                print("Test camera: Sill Camera not ready.")
                self.onReady?(false)
            case .ready:
                print("Test camera: Sill Camera ready.")
                self.onReady?(true)
            }
        }
    }

    private func open(width: Int, height: Int, fps: Int, name: String) {
        guard let format = CameraFeedPolicy.formats.firstIndex(of: .init(width: width, height: height)) else {
            print("Test camera: Sill Camera offers no \(width)×\(height).")
            return
        }
        close()
        uses += 1
        use = (width, height, fps, name)
        _ = engine.formatChosen(format)
        engine.frameDurationChosen(seconds: 1 / Double(max(1, fps)))
        engine.sourceStarted(apps: [.init(id: name, pid: getpid())])
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: q)
        t.schedule(deadline: .now(), repeating: CameraFeedPolicy.tickInterval, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in self?.engine.tick(at: CameraSamples.hostSeconds()) }
        t.resume()
        tick = t
        let s = DispatchSource.makeTimerSource(queue: q)
        s.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(20))
        s.setEventHandler { [weak self] in self?.say() }
        s.resume()
        second = s
    }

    private func close() {
        guard use != nil else { return }
        use = nil
        tick?.cancel(); tick = nil
        second?.cancel(); second = nil
        engine.sourceStopped()
        pictures = 0; words = 0
    }

    private func say() {
        print("Test camera: an app got \(pictures) pictures and \(words) of Sill Camera's words, \(size)")
        pictures = 0; words = 0
    }

    // MARK: Sill's end, as CameraSink has it

    func feedChanged(_ show: CameraShow) {
        let feed: CameraSinkPolicy.Feed
        switch show {
        case .unavailable: feed = .unavailable
        case .waiting: feed = .waiting
        case .device(let name, let pause): feed = .device(name: name, pause: pause)
        }
        guard let image = CameraWords.image(CameraSinkPolicy.state(feed)) else { return }
        hand(image, fps: CameraFeedPolicy.defaultFps)
    }

    func frame(_ image: CVPixelBuffer, captured: Double) {
        guard let use else { return }
        switch fitter.fit(image, width: use.width, height: use.height, fillsUpright: true) {
        case .success(let picture):
            handed += 1
            fitted = CameraFitPolicy.words(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image), into: (use.width, use.height), fillsUpright: true)
            hand(picture, fps: use.fps)
        case .failure(let why):
            print("Test camera: a picture could not be fitted (\(why)).")
        }
    }

    private func hand(_ image: CVPixelBuffer, fps: Int) {
        switch samples.make(image, fps: fps, at: CMClockGetTime(CMClockGetHostTimeClock())) {
        case .success(let sample):
            guard let there = CMSampleBufferGetImageBuffer(sample) else { return }
            engine.take(there, from: sill, more: false, at: CameraSamples.hostSeconds())
        case .failure(let why):
            print("Test camera: no sample for Sill Camera (\(why)).")
        }
    }

    func sight() -> CameraSight {
        defer { handed = 0 }
        let said = CameraFeedPolicy.decodeDemand(CameraFeedPolicy.encode(engine.policy.demand))
        return CameraSight(shows: said?.shows.map { $0 == CameraFeedPolicy.Shows.picture.rawValue ? .picture : .words },
                           why: CameraSinkPolicy.whyWords(said?.why), handed: handed, fitted: fitted)
    }

    // MARK: The app

    private func got(_ sample: CMSampleBuffer) {
        guard let image = CMSampleBufferGetImageBuffer(sample) else { return }
        size = "\(CVPixelBufferGetWidth(image))×\(CVPixelBufferGetHeight(image))"
        let isPicture = Self.coloured(image)
        if isPicture { pictures += 1 } else { words += 1 }
        guard let folder else { return }
        let name = "app-\(uses)-\(isPicture ? "picture" : "words")"
        guard dumped.insert(name).inserted else { return }
        let url = URL(fileURLWithPath: folder).appendingPathComponent(name + ".png")
        if !CameraTestOutput.writePNG(image, to: url) { print("Test camera: could not write \(url.path).") }
    }

    /// Whether anything in the picture has a colour: its chroma away from grey at any of 32 × 18 places.
    static func coloured(_ image: CVPixelBuffer) -> Bool {
        guard CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { return false }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 1) else { return false }
        let w = CVPixelBufferGetWidthOfPlane(image, 1), h = CVPixelBufferGetHeightOfPlane(image, 1), row = CVPixelBufferGetBytesPerRowOfPlane(image, 1)
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        for y in 0..<18 {
            for x in 0..<32 {
                let p = bytes + (y * h / 18) * row + (x * w / 32) * 2
                if abs(Int(p[0]) - 128) > 12 || abs(Int(p[1]) - 128) > 12 { return true }
            }
        }
        return false
    }
}
