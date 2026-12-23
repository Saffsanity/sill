import Foundation
import Metal
import QuartzCore
import CoreMedia
import CoreVideo
import VideoToolbox

/// Picture Smoothing's renderer, for every level but Automatic (PictureSmoothing; addhumal's #107): the stream
/// decoded here with VideoToolbox, to BGRA, and each frame drawn with Metal, scaled by the level's filter in two
/// passes (StreamShader: across into an intermediate texture, then down into the drawable), where
/// `PictureSmoothing.plan` says (the picture's rect, and with the picture zoomed only the part that shows, at its
/// zoomed size). Nil from `init` when this device has no Metal or the shader does not build: the system's layer
/// draws then, as before.
///
/// Threads (latency beats quality): `decode`, `setFormat`, `blank` and `clear` run on the stream's queue (the
/// client's network queue, HEVCDisplayView's `enqueue`) and never wait there: a frame is handed to VideoToolbox
/// to decode asynchronously and nothing is drawn on that queue. Decoded frames come on VideoToolbox's thread and
/// are drawn on this renderer's own serial `drawQueue`, the newest only: a frame decoded while another waits to
/// be drawn replaces it (frames are dropped before they are queued, never after). `layout` and `setFilter` come
/// from main and redraw the last frame on `drawQueue` the same way, so `nextDrawable()` never blocks main or the
/// network queue. State shared between them is under `lock`.
final class MetalStreamRenderer {
    let layer = CAMetalLayer()
    /// The decoder is gone (iOS invalidates a hardware decoder in the background) and a new one needs a keyframe to start
    /// at, which a still window on the Mac never sends by itself. Any thread.
    var onNeedsKeyframe: (() -> Void)?
    /// Its first frame drawn since `awaitFirstDraw` (the GPU done with it), on main: HEVCDisplayView shows its layer
    /// then, so the picture under it stays until there is one here (PictureSmoothing.handover).
    var onFirstDraw: (() -> Void)?
    /// Hears when each frame was decoded, replaced by a newer one or on the screen (FrameClock's second). Set on the
    /// stream's queue, before the first frame.
    weak var clock: FrameClock?

    private let commands: MTLCommandQueue
    private let toIntermediate: MTLRenderPipelineState
    private let toDrawable: MTLRenderPipelineState
    private let textures: CVMetalTextureCache
    private let device: MTLDevice
    private let drawQueue = DispatchQueue(label: "sill.smoothing.draw", qos: .userInteractive)

    private let lock = NSLock()
    // Under `lock`:
    private var session: VTDecompressionSession?
    private var format: CMVideoFormatDescription?
    /// Rises with every new decoder: a frame a replaced decoder still hands over is dropped.
    private var generation = 0
    /// A decoded frame said the decoder is gone (`PictureSmoothing.sessionBroken`): the next keyframe makes a new one
    /// (`PictureSmoothing.feed`).
    private var broken = false
    private var filter: PictureSmoothing.Filter
    private var plan: PictureSmoothing.Plan?
    /// The last frame decoded, drawn again when the layout or the filter changes; nil after `blank` and `clear`.
    private var last: CVPixelBuffer?
    /// The frame waiting to be drawn with when it arrived (nil: drawn before, and drawn again), and whether a draw is
    /// queued for it (`decoded`, `redraw`).
    private var pending: (image: CVPixelBuffer, arrived: Double?)?
    private var drawQueued = false
    /// Even Motion: decoded, and drawn when their time comes (`drawHeld`), in order. The frame waits here and not in a drawable:
    /// a layer has three at most, and one that waits for its refresh is one less to draw into (docs/frame-pacing-plan.md).
    private var held: [(image: CVPixelBuffer, arrived: Double, at: Double)] = []
    /// A frame of this stream did not decode, and that was said: once a stream, not every frame.
    private var decodeFailureSaid = false
    private var colorSpaceSet = false
    /// `onFirstDraw` is owed at the next frame drawn (not at black).
    private var firstDrawOwed = false
    // On `drawQueue` only:
    private var intermediate: MTLTexture?

    init?(filter: PictureSmoothing.Filter) {
        guard let device = MTLCreateSystemDefaultDevice(), let commands = device.makeCommandQueue() else {
            print("smoothing: no Metal device")
            return nil
        }
        do {
            let library = try device.makeLibrary(source: StreamShader.source, options: nil)
            func pipeline(_ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = library.makeFunction(name: StreamShader.vertex)
                d.fragmentFunction = library.makeFunction(name: StreamShader.fragment)
                d.colorAttachments[0].pixelFormat = format
                return try device.makeRenderPipelineState(descriptor: d)
            }
            toIntermediate = try pipeline(.rgba16Float)      // ringing kept between the passes
            toDrawable = try pipeline(.bgra8Unorm)
        } catch {
            print("smoothing: the shader did not build: \(error)")
            return nil
        }
        var cache: CVMetalTextureCache?
        guard CVMetalTextureCacheCreate(nil, nil, device, nil, &cache) == kCVReturnSuccess, let cache else {
            print("smoothing: no texture cache")
            return nil
        }
        self.device = device
        self.commands = commands
        self.textures = cache
        self.filter = filter
        layer.device = device
        layer.pixelFormat = .bgra8Unorm
        // Two drawables, not three: a frame waits for the screen at most one refresh (latency beats quality);
        // a frame decoded while both are taken waits as the newest, replaced by the next (`decoded`).
        // At more than 60 Hz three (`refreshes`).
        layer.maximumDrawableCount = 2
        layer.isOpaque = true
        layer.backgroundColor = CGColor(gray: 0, alpha: 1)
        // Nothing animates where the picture goes, as nothing does for the system's layer.
        layer.actions = ["bounds": NSNull(), "position": NSNull(), "frame": NSNull(), "contents": NSNull()]
    }

    deinit {
        if let session { VTDecompressionSessionInvalidate(session) }
    }

    // MARK: From main

    /// `onFirstDraw` at the next frame drawn. Main thread.
    func awaitFirstDraw() {
        lock.lock(); firstDrawOwed = true; lock.unlock()
    }

    /// The screen refreshes at more than 60 a second for this picture. A drawable is out from its drawing to the refresh after
    /// the one that showed it, about four refreshes of 120 Hz, so with two of them only half the frames can show: 240 of 480
    /// on Noah's iPhone Duo, 2026-12-22. Main thread.
    func refreshes(fast: Bool) {
        let count = fast ? 3 : 2
        if layer.maximumDrawableCount != count { layer.maximumDrawableCount = count }
    }

    /// The level changed between None, Low, Medium and High: the last frame drawn again with the new filter.
    func setFilter(_ filter: PictureSmoothing.Filter) {
        lock.lock()
        let changed = self.filter != filter
        self.filter = filter
        lock.unlock()
        if changed { redraw() }
    }

    /// Where the picture goes now (`PictureSmoothing.plan`, nil: nowhere): the layer moved and sized at once,
    /// with no animation, and the last frame drawn there. Main thread.
    func layout(_ plan: PictureSmoothing.Plan?, screenScale: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let plan { layer.frame = plan.layerFrame }
        layer.contentsScale = screenScale
        CATransaction.commit()
        lock.lock()
        let changed = self.plan != plan
        self.plan = plan
        lock.unlock()
        if changed { redraw() }
    }

    // MARK: From the stream's queue

    /// A new stream's format: a decoder for it (the old one goes), the old picture gone (black until the
    /// keyframe), and the colour space read again from the first frame.
    func setFormat(_ format: CMVideoFormatDescription) {
        let made = Self.makeSession(format)
        lock.lock()
        let old = session
        session = made
        self.format = format
        generation += 1
        broken = false
        decodeFailureSaid = false
        colorSpaceSet = false
        last = nil
        pending = nil
        held = []
        lock.unlock()
        if let old { VTDecompressionSessionInvalidate(old) }
        drawBlack()
    }

    /// A locked Mac (HEVCDisplayView.blank): the picture removed at once, the decoder and format kept.
    func blank() {
        lock.lock()
        generation += 1         // a frame still decoding is from before the lock: never shown
        last = nil
        pending = nil
        held = []
        lock.unlock()
        drawBlack()
    }

    /// The session ended, or this renderer no longer gets the frames: no decoder, no frame, black.
    func clear() {
        lock.lock()
        let old = session
        session = nil
        format = nil
        generation += 1
        broken = false
        decodeFailureSaid = false
        last = nil
        pending = nil
        held = []
        lock.unlock()
        if let old { VTDecompressionSessionInvalidate(old) }
        drawBlack()
    }

    /// One frame of the stream, which arrived at `arrived`, handed to the decoder; drawn when it is decoded (`decoded`). Never waits for
    /// the decode or the draw. A decoder iOS invalidated in the background (`markBroken`), or that could not be made, is
    /// made again here, at the next keyframe and no other frame: the one the Mac sends for the ask. What became of the
    /// frame, for the display view (PictureSmoothing.feed).
    /// `at`: when to draw it, half a refresh before the one it is for, on the media clock (nil, or past: as soon as it is decoded).
    func decode(_ sample: CMSampleBuffer, isKeyframe: Bool, arrived: Double, at: Double? = nil) -> PictureSmoothing.Feed {
        lock.lock()
        var current = session
        let fmt = format
        let gone = broken || current == nil
        lock.unlock()
        let feed = PictureSmoothing.feed(decoderGone: gone, isKeyframe: isKeyframe)
        guard feed != .wait else { return .wait }
        if feed == .restart, let fmt {
            if let current { VTDecompressionSessionInvalidate(current) }
            current = Self.makeSession(fmt)
            lock.lock(); session = current; generation += 1; broken = false; last = nil; lock.unlock()
        }
        lock.lock(); let gen = generation; lock.unlock()
        guard let current else { markBroken(nil, generation: gen); return .wait }
        let status = VTDecompressionSessionDecodeFrame(current, sampleBuffer: sample,
                                                       flags: [._EnableAsynchronousDecompression, ._1xRealTimePlayback],
                                                       infoFlagsOut: nil) { [weak self] status, _, image, _, _ in
            self?.decoded(status: status, image: image, generation: gen, arrived: arrived, at: at)
        }
        // A new decoder gone at once: the picture is not back.
        if PictureSmoothing.sessionBroken(status) { markBroken(status, generation: gen); return .wait }
        if status != noErr { sayDecodeFailure(status) }
        return feed
    }

    /// The decoder is gone (iOS invalidates a hardware decoder in the background; nil: none could be made): made again at
    /// the next keyframe, which is asked for once. Any thread.
    private func markBroken(_ status: OSStatus?, generation gen: Int) {
        lock.lock()
        let first = gen == generation && !broken
        if first { broken = true }
        lock.unlock()
        guard first else { return }
        print("smoothing: " + (status.map { "the decoder was invalidated (\($0))" } ?? "no decoder") + "; made again at the next keyframe, asking for one")
        onNeedsKeyframe?()
    }

    /// `pixels`: what it decodes into; this renderer draws BGRA.
    fileprivate static func makeSession(_ format: CMVideoFormatDescription, pixels: OSType = kCVPixelFormatType_32BGRA) -> VTDecompressionSession? {
        let attributes: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: pixels,
                                           kCVPixelBufferMetalCompatibilityKey: true]
        var made: VTDecompressionSession?
        let status = VTDecompressionSessionCreate(allocator: nil, formatDescription: format, decoderSpecification: nil,
                                                  imageBufferAttributes: attributes as CFDictionary, outputCallback: nil,
                                                  decompressionSessionOut: &made)
        if status != noErr { print("smoothing: no decoder for this stream (\(status))") }
        return made
    }

    private func sayDecodeFailure(_ status: OSStatus) {
        lock.lock(); let said = decodeFailureSaid; decodeFailureSaid = true; lock.unlock()
        if !said { print("smoothing: a frame of this stream did not decode (\(status)); said once a stream") }
    }

    // MARK: Decoded, and drawn

    /// VideoToolbox's thread: a frame decoded (or not).
    private func decoded(status: OSStatus, image: CVImageBuffer?, generation gen: Int, arrived: Double, at: Double?) {
        guard status == noErr, let image else {
            if PictureSmoothing.sessionBroken(status) { markBroken(status, generation: gen) }
            else if status != noErr { sayDecodeFailure(status) }
            return
        }
        #if DEBUG
        LatencyTest.shared?.decoded(image, arrived: arrived)        // -SillLatency
        #endif
        lock.lock()
        guard gen == generation else { lock.unlock(); return }
        let now = CACurrentMediaTime()
        if let at, at > now + Self.soon {
            held.append((image, arrived, at))
            lock.unlock()
            clock?.decoded(arrived: arrived, at: now)
            drawQueue.asyncAfter(deadline: .now() + (at - now), qos: .userInteractive, flags: .enforceQoS) { [weak self] in self?.drawHeld() }
            return
        }
        last = image
        let overtaken = held.count + (pending?.arrived != nil ? 1 : 0)      // the held ones came before it
        held = []
        pending = (image, arrived)
        let queueOne = !drawQueued
        drawQueued = true
        lock.unlock()
        clock?.decoded(arrived: arrived, at: now)
        for _ in 0..<overtaken { clock?.replaced() }
        if queueOne { drawQueue.async { [weak self] in self?.drawPending() } }
    }

    /// Closer to its time than this, a frame is drawn at once.
    private static let soon = 0.0005

    /// On `drawQueue`: a held frame's time has come: the newest whose time it is, drawn.
    private func drawHeld() {
        lock.lock()
        let now = CACurrentMediaTime()
        let due = held.prefix(while: { $0.at <= now + Self.soon })
        held.removeFirst(due.count)
        guard let next = due.last else { lock.unlock(); return }
        let overtaken = due.count - 1 + (pending?.arrived != nil ? 1 : 0)
        last = next.image
        pending = (next.image, next.arrived)
        lock.unlock()
        for _ in 0..<overtaken { clock?.replaced() }
        drawPending()
    }

    /// The last frame drawn again (a new layout or filter), unless a newer one already waits.
    private func redraw() {
        lock.lock()
        if pending == nil { pending = last.map { (image: $0, arrived: nil) } }
        let queueOne = pending != nil && !drawQueued
        if queueOne { drawQueued = true }
        lock.unlock()
        if queueOne { drawQueue.async { [weak self] in self?.drawPending() } }
    }

    /// On `drawQueue`: the newest frame waiting, drawn.
    private func drawPending() {
        lock.lock()
        let image = pending?.image, arrived = pending?.arrived
        pending = nil
        drawQueued = false
        let filter = self.filter, plan = self.plan
        let needColorSpace = !colorSpaceSet && image != nil
        if needColorSpace { colorSpaceSet = true }
        lock.unlock()
        guard let image else { return }
        if needColorSpace, let attachments = CVBufferCopyAttachments(image, .shouldPropagate),
           let space = CVImageBufferCreateColorSpaceFromAttachments(attachments)?.takeRetainedValue() {
            DispatchQueue.main.async { [layer] in layer.colorspace = space }
        }
        let drawn = plan.map { draw(image, filter: filter, plan: $0, arrived: arrived) } ?? false
        if !drawn, arrived != nil { clock?.replaced() }     // nowhere to draw it: it never shows
    }

    /// Black, at once: on `drawQueue`, after any frame already there.
    private func drawBlack() {
        drawQueue.async { [weak self] in
            guard let self else { return }
            self.lock.lock(); let plan = self.plan; self.lock.unlock()
            guard let plan else { return }
            if self.layer.drawableSize != plan.drawable { self.layer.drawableSize = plan.drawable }
            guard let drawable = self.layer.nextDrawable(), let buffer = self.commands.makeCommandBuffer() else { return }
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = drawable.texture
            d.colorAttachments[0].loadAction = .clear
            d.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            d.colorAttachments[0].storeAction = .store
            if let encoder = buffer.makeRenderCommandEncoder(descriptor: d) { encoder.endEncoding() }
            buffer.present(drawable)
            buffer.commit()
        }
    }

    /// One frame, on `drawQueue`: across into the intermediate texture, then down into the drawable, where
    /// `plan` says; black around it. False when there was nothing to draw it with or into.
    private func draw(_ image: CVPixelBuffer, filter: PictureSmoothing.Filter, plan: PictureSmoothing.Plan, arrived: Double?) -> Bool {
        if layer.drawableSize != plan.drawable { layer.drawableSize = plan.drawable }
        let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
        var cvTexture: CVMetalTexture?
        guard CVMetalTextureCacheCreateTextureFromImage(nil, textures, image, nil, .bgra8Unorm, width, height, 0, &cvTexture) == kCVReturnSuccess,
              let cvTexture, let source = CVMetalTextureGetTexture(cvTexture) else { return false }
        let across = plan.across(sourceRows: height), down = plan.down()
        let columns = Int(across.viewport.width)
        if intermediate?.width != columns || intermediate?.height != height {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: columns, height: height, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            intermediate = device.makeTexture(descriptor: d)
        }
        guard let intermediate, let drawable = layer.nextDrawable(), let buffer = commands.makeCommandBuffer() else { return false }

        func pass(into texture: MTLTexture, pipeline: MTLRenderPipelineState, from src: MTLTexture,
                  _ step: (viewport: CGRect, origin: CGPoint, size: CGSize), axis: Int32, last: Bool) {
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = texture
            d.colorAttachments[0].loadAction = last ? .clear : .dontCare
            d.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            d.colorAttachments[0].storeAction = .store
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: d) else { return }
            encoder.setRenderPipelineState(pipeline)
            let v = step.viewport
            encoder.setViewport(MTLViewport(originX: v.minX, originY: v.minY, width: v.width, height: v.height, znear: 0, zfar: 1))
            var p = StreamShader.Params(origin: SIMD2(Float(step.origin.x), Float(step.origin.y)),
                                        size: SIMD2(Float(step.size.width), Float(step.size.height)),
                                        filter: filter.shaderMode, axis: axis, clampOut: last ? 1 : 0)
            encoder.setFragmentBytes(&p, length: MemoryLayout<StreamShader.Params>.stride, index: 0)
            encoder.setFragmentTexture(src, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        pass(into: intermediate, pipeline: toIntermediate, from: source, across, axis: 0, last: false)
        pass(into: drawable.texture, pipeline: toDrawable, from: intermediate, down, axis: 1, last: true)
        // When the screen showed it, by its own word: arriving to the screen, whole (0: it never did). A simulator has no
        // such word: there it is when the picture was drawn, without the wait for the screen.
        if let arrived, let clock {
            #if targetEnvironment(simulator)
            buffer.addCompletedHandler { [weak clock] _ in clock?.presented(arrived: arrived, at: CACurrentMediaTime()) }
            #else
            drawable.addPresentedHandler { [weak clock] d in clock?.presented(arrived: arrived, at: d.presentedTime) }
            #endif
        }
        buffer.present(drawable)
        lock.lock(); let first = firstDrawOwed; firstDrawOwed = false; lock.unlock()
        buffer.addCompletedHandler { [weak self] _ in
            _ = cvTexture     // the frame's texture lives until the GPU is done with it
            if first { DispatchQueue.main.async { self?.onFirstDraw?() } }
        }
        buffer.commit()
        return true
    }
}

/// How long this device takes to decode a frame of the running stream, for FramePace.Lead where iOS's layer draws, which
/// decodes inside itself and does not say: a decoder of Sill's own, made as Picture Smoothing's is (whose time is the one
/// measured on Noah's iPhone Duo), decodes the first frames after a keyframe beside it, shows none of them, and goes. Fed on
/// the stream's queue; `said` hears the time on a queue of its own, once, unless too few frames decoded.
final class DecodeTimer {
    /// A fifth of a second at 120.
    static let frames = 24

    private let session: VTDecompressionSession
    private let said: (Double) -> Void
    private var fed = 0
    private let lock = NSLock()
    private var times: [Double] = []        // under `lock`

    init?(_ format: CMVideoFormatDescription, said: @escaping (Double) -> Void) {
        // An HDR picture into its own 10 bits, as iOS's layer has it: into BGRA the turn into it would be timed too.
        let pixels = HDRPicture.curve(format).isOn ? HDRPicture.decodedFormat : kCVPixelFormatType_32BGRA
        guard let session = MetalStreamRenderer.makeSession(format, pixels: pixels) else { return nil }
        self.session = session
        self.said = said
    }

    deinit { VTDecompressionSessionInvalidate(session) }

    /// One frame, from the keyframe on, which arrived at `arrived`. False once it needs no more: let go of it.
    func decode(_ sample: CMSampleBuffer, arrived: Double) -> Bool {
        let status = VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [._EnableAsynchronousDecompression, ._1xRealTimePlayback],
                                                       infoFlagsOut: nil) { [weak self] status, _, image, _, _ in
            if status == noErr, image != nil { self?.decoded(in: CACurrentMediaTime() - arrived) }
        }
        fed += 1
        guard status == noErr else { return false }
        guard fed == Self.frames else { return true }
        // The last ones are still decoding: waited for off the stream's queue, and the decoder goes there too.
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            VTDecompressionSessionWaitForAsynchronousFrames(session)
            lock.lock(); let all = times; lock.unlock()
            if all.count > Self.frames / 2, let time = FramePace.Lead.typical(all) { said(time) }
        }
        return false
    }

    private func decoded(in time: Double) {
        lock.lock(); times.append(time); lock.unlock()
    }
}
