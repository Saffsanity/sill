import UIKit
import AVFoundation
import Combine
import CoreMedia
import SwiftUI
import StreamProtocol

/// A UIView whose layer is an AVSampleBufferDisplayLayer, which decodes HEVC in hardware itself.
/// No VTDecompressionSession needed for the spike.
final class HEVCDisplayView: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    private var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
    /// The video layer itself, for Picture in Picture's content source (PictureInPicture): the PiP window
    /// shows what it decodes, never the sublayers above (the pointer sprite, the DEBUG readout).
    var sampleBufferLayer: AVSampleBufferDisplayLayer { displayLayer }

    private var formatDescription: CMVideoFormatDescription?
    private var waitingForKeyframe = true
    private var lastParameterSets: Data?
    /// The curve the stream's format says (HDRPicture): `off` is today's 8-bit picture. On `renderQueue`.
    private var hdr = HDRChoice.off
    /// The same on main, at each change: the client draws an HDR picture with the system's layer alone, whatever Picture
    /// Smoothing says, and Stats for Nerds names it.
    var onHDR: ((HDRChoice) -> Void)?
    /// Picture in Picture paused (PictureInPicturePolicy.frozen): no frame goes onto the layer, which keeps
    /// the last one it showed, until it plays again (`setFrozen`). On `renderQueue`.
    private var frozen = false
    /// Picture Smoothing's renderer while a level other than Automatic is chosen and its route says so
    /// (PictureSmoothing.route): it is fed the frames. On `renderQueue` (`useRoute`).
    private var ownRenderer: MetalStreamRenderer?
    /// Whether the system's layer is fed the frames: always but with Picture Smoothing, and then while Picture in
    /// Picture is offered (PictureSmoothing.route). On `renderQueue` (`useRoute`).
    private var feedsSystem = true
    /// The renderer whose layer shows over the system layer's, under the pointer sprite, laid out here
    /// (`layoutRenderer`). Main thread.
    private var shownRenderer: MetalStreamRenderer?
    /// A renderer's layer kept up with its last picture after its route ended, until the picture that takes over has
    /// its first frame (PictureSmoothing.handover). Main thread.
    private var leavingRenderer: MetalStreamRenderer?
    /// On `renderQueue`: the system layer's picture kept (not flushed) until Sill's renderer has drawn
    /// (`ownDrew`); a renderer no longer fed, cleared once the system's layer shows a frame (`systemShowed`).
    private var flushAfterOwn = false
    private var clearAfterSystem: MetalStreamRenderer?

    /// The streamed frame's pixel size, reported on main whenever new parameter sets arrive.
    /// Input needs it: touches are normalized against the video, not against this view.
    var onVideoSize: ((CGSize) -> Void)?
    /// The same event, fired on main right after `onVideoSize`. `StreamClient` owns `onVideoSize`
    /// (it feeds `videoSize`); `StreamView` owns this one and tells the client's pointer on it
    /// (`StreamClient.pointerFrameChanged`). Two hooks instead of a chain, so re-hosting after a
    /// rotation cannot stack closures.
    var onVideoSizeForPointer: ((CGSize) -> Void)?
    /// The queue `apply` and `enqueue` run on (the client's network queue): the layer's own
    /// notifications, which come on whatever thread AVFoundation posts them, are looked at there.
    var renderQueue: DispatchQueue?
    /// The picture was interrupted: the layer was flushed and waits for a keyframe (`checkLayer`),
    /// which a still window on the Mac never sends by itself. The client asks for one
    /// (KeyframeRecovery). On `renderQueue`.
    var onNeedsKeyframe: (() -> Void)?
    /// A keyframe ended a wait: the picture is back (after an interruption, or a new source's first).
    /// When the layer still read interrupted at that keyframe, `checkLayer` throws it away with its
    /// flush and says so first, then `onNeedsKeyframe`: for the client the picture came back and was
    /// lost again at once, so it asks again, as for a repeat (KeyframeRecovery). On `renderQueue`.
    var onPictureBack: (() -> Void)?
    /// The layer's notifications (`observeLayer`).
    private var layerObservers: [NSObjectProtocol] = []
    /// The screen's clock beside the picture (FrameClock, docs/frame-pace-plan.md): what Sill asks the screen for while the
    /// picture moves, and what became of each second's frames.
    let clock = FrameClock()
    /// The rate the Mac says it streams at, else the one this device asked it for; nil between sessions. Main thread.
    var streamRate: Int? { didSet { if streamRate != oldValue { followScreen() } } }
    /// Stats for Nerds shows: the screen's refreshes are counted on a 60 Hz screen too. Main thread.
    var countsRefreshes = false { didSet { if countsRefreshes != oldValue { followScreen() } } }
    /// When a keyframe last ended a wait (`CACurrentMediaTime`): a decode failure posted before then
    /// is about a frame from before the picture came back. On `renderQueue`.
    private var resumedAt: CFTimeInterval = 0
    /// The last time a frame carried. On `renderQueue`.
    private var lastTime = 0.0
    /// Times how long this device decodes a frame of this stream, over the first after a keyframe (FramePace.Lead). On `renderQueue`.
    private var decodeTimer: DecodeTimer?

    // MARK: The pointer sprite
    //
    // The Mac's cursor is never in the video (the host captures without it), so every pointer the
    // device shows is this sprite, in the Mac's live shape (kind 14). It is one of two things
    // (docs/pointer-visibility-plan.md, "What the device draws"; `StreamClient.renderPointer` decides):
    // the Mac's own pointer, while the Mac or another device moved it last, placed where kind 26
    // says it is and moved at the rate those reports come; or this device's own, for the portrait
    // trackpad (and the Pencil, with Q2's flip), placed at touch rate rather than a network round
    // trip behind, which is where the Mac's cursor in the video would be. All of it main thread.

    private let cursorLayer = HEVCDisplayView.makeCursorLayer()
    /// Where the sprite's tip is, a fraction of the video frame, or nil when hidden: what
    /// `StreamClient.renderPointer` last handed over.
    private var pointer: CGPoint?
    /// Main-thread copy of the frame size the layer draws. `apply` runs on the network queue and
    /// hops here with it; `clear` zeroes it. Zero hides the sprite: there is no frame to point into.
    private var pointerVideoSize: CGSize = .zero
    /// The picture's zoom (StreamZoom; ZoomedStreamView scales the inline container by it): the sprite is
    /// drawn at the zoomed place by that, and at its own size by the inverse scale about its hotspot,
    /// as iPadOS's pointer and the Mac's own stay their size over a zoomed picture.
    private var zoom = StreamZoom()
    /// True while hosted inside `StreamPiPVideoCallController`: scales the pointer down proportionally
    /// when a small PiP pane (e.g. keyboard-shrunk top-bottom split) is narrower than a phone screen.
    var hostsInPictureInPicture = false {
        didSet {
            if oldValue != hostsInPictureInPicture { placeCursor() }
        }
    }
    /// Visible width of `StreamPiPVideoCallController.cropClipView` while hosted in PiP, so zoomed crops
    /// scale the pointer to the visible PiP window width rather than the unclipped video width.
    var pipVisibleWidth: CGFloat? {
        didSet {
            if oldValue != pipVisibleWidth { placeCursor() }
        }
    }
    /// Stacking inside this view's layer, which is the video layer: sibling sublayers draw in
    /// zPosition order, so the sprite sits above the picture whatever the display layer adds
    /// underneath, and the DEBUG readout sits above the sprite.
    private static let cursorZ: CGFloat = 100
    private static let hudZ: CGFloat = 200

    #if DEBUG
    /// The `-SillHUD 1` readout and its subscriptions to the client. nil unless that argument is set.
    private var hud: DiagnosticsHUDView?
    private var hudSubscriptions = Set<AnyCancellable>()
    #endif

    /// Where a `videoSize` frame is drawn inside `bounds` on a screen of `screenScale` pixels a point (PictureFit): the
    /// letterboxed rect `resizeAspect` draws, or one for one at the top-left where the picture is the pane's own pixels
    /// less a hairline (an iPhone's pixel-for-pixel Virtual Desktop); what maps a touch to a fraction of the frame.
    /// Returns `.zero` while the video size is unknown, so callers can tell "no video" from "top left".
    static func videoRect(in bounds: CGRect, videoSize: CGSize, screenScale: CGFloat?) -> CGRect {
        PictureFit.rect(in: bounds, videoSize: videoSize, screenScale: screenScale)
    }

    /// This view's screen's pixels a point (the pointer sprite's and the readout's `videoRect`).
    private var screenScale: CGFloat? { window?.screen.scale ?? traitCollection.displayScale }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        // The picture takes no touch: the input view over it takes every one. Zoomed (StreamZoom) it is
        // drawn far past its pane, and a clip does not clip hit testing: sideways, where the bar comes
        // before the picture, UIKit's hit test on the bar's buttons found this view at 5× (-SillHitTest).
        isUserInteractionEnabled = false
        displayLayer.videoGravity = .resizeAspect
        layer.addSublayer(cursorLayer)
        observeLayer()
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { layerObservers.forEach(NotificationCenter.default.removeObserver) }

    /// The layer says it could not decode a frame, or that it needs a flush before it decodes again
    /// (iOS says so when Sill goes to the background, or another app takes the decoder): looked at on
    /// `renderQueue` at once, since a still window sends no frame that would show it (`checkLayer`).
    private func observeLayer() {
        let center = NotificationCenter.default
        layerObservers.append(center.addObserver(forName: .AVSampleBufferDisplayLayerFailedToDecode, object: displayLayer,
                                                 queue: nil) { [weak self] note in
            let error = note.userInfo?[AVSampleBufferDisplayLayerFailedToDecodeNotificationErrorKey] as? Error
            let postedAt = CACurrentMediaTime()
            self?.renderQueue?.async { [weak self] in
                // A frame enqueued before the picture came back failed: the flush that preceded the
                // keyframe already dealt with it, and acting now would throw the new picture away.
                guard let self, postedAt >= self.resumedAt else { return }
                self.checkLayer("(its notification)", failedToDecode: error)
            }
        })
        layerObservers.append(center.addObserver(forName: .AVSampleBufferDisplayLayerRequiresFlushToResumeDecodingDidChange,
                                                 object: displayLayer, queue: nil) { [weak self] _ in
            self?.renderQueue?.async { [weak self] in self?.checkLayer("(its notification)") }
        })
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // A standalone layer renders at 1× unless told otherwise; the arrow should be crisp.
        if let scale = window?.screen.scale { cursorLayer.contentsScale = scale }
        if shownRenderer != nil { setNeedsLayout() }      // Picture Smoothing's drawable: this screen's pixels
        followScreen()
    }

    /// The screen's clock on the screen this view is on now, for the stream that runs (FrameClock.follow). At each change
    /// and once a second (`StreamClient.secondClosed`: a window can go to another display with no other word). Main thread.
    func followScreen() {
        clock.register(in: window)
        clock.follow(window?.windowScene, stream: streamRate, counting: countsRefreshes)
        shownRenderer?.refreshes(fast: clock.paces)
        #if DEBUG
        if HDRTest.logs { HDRTest.look(self) }      // -SillHDRLog
        #endif
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        placeCursor()   // rotation and letterbox changes move the video rect under it
        layoutRenderer()
        #if DEBUG
        if let debugFrame {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            debugFrame.frame = Self.videoRect(in: bounds, videoSize: pointerVideoSize, screenScale: screenScale)
            CATransaction.commit()
        }
        if let hud {
            // Rotation reparents this view into a new SwiftUI host; keep the readout above anything
            // added since and pinned to the new bounds (the part of them the zoom shows).
            bringSubviewToFront(hud)
            hud.place(in: zoom.visibleRect(in: bounds.size), scale: zoom.scale)
        }
        #endif
    }

    /// The picture's zoom changed (ZoomedStreamView, as it scales this view): the sprite keeps its size,
    /// and the DEBUG readout its corner. Main thread.
    func setZoom(_ new: StreamZoom) {
        guard new != zoom else { return }
        zoom = new
        placeCursor()
        layoutRenderer()        // Picture Smoothing draws the part that shows, at its zoomed size
        #if DEBUG
        if hud != nil { setNeedsLayout() }
        #endif
    }

    #if DEBUG
    /// Shows the diagnostics readout fed by `client`, when launched with `-SillHUD 1`. Idempotent:
    /// the view is shared across layouts, so every re-host calls this and only the first one counts.
    func attachDiagnostics(to client: StreamClient) {
        guard DiagnosticsHUDView.isEnabled, hud == nil else { return }
        let hud = DiagnosticsHUDView(frame: .zero)
        hud.layer.zPosition = Self.hudZ   // above the pointer sprite
        addSubview(hud)
        self.hud = hud
        // [weak hud]: the view owns the subscriptions, the subscriptions must not own the view.
        Publishers.CombineLatest(client.linkSecond.$stats, client.$videoSize)
            .receive(on: DispatchQueue.main)
            .sink { [weak hud] stats, size in hud?.update(stats: stats, videoSize: size) }
            .store(in: &hudSubscriptions)
        setNeedsLayout()
    }
    #endif

    /// Shows the sprite at `p` (a fraction of the video frame) or hides it (nil): the Mac's pointer
    /// or this device's own, whichever `StreamClient.renderPointer` says. Up to 120 times a second.
    /// Main thread.
    func setPointer(_ p: CGPoint?) {
        pointer = p
        placeCursor()
    }

    #if DEBUG
    /// The layout harness (`-SillPointer`): the frame size the sprite needs, as the host's parameter
    /// sets would give it, for a mock that never streams; and a dim rectangle where that frame is
    /// drawn, so a photo shows what the sprite points into (the mock's picture is black).
    func debugFrameSize(_ size: CGSize) {
        pointerVideoSize = size
        if debugFrame == nil {
            let frame = CALayer()
            frame.backgroundColor = UIColor(white: 0.16, alpha: 1).cgColor
            frame.zPosition = Self.cursorZ - 1
            layer.addSublayer(frame)
            debugFrame = frame
        }
        setNeedsLayout()
        placeCursor()
    }

    /// `debugFrameSize`'s rectangle; nil unless the harness asked for it.
    private var debugFrame: CALayer?
    #endif

    /// Gives the sprite the Mac's current cursor image (I-beam, hand, resize…) with its hotspot at
    /// the layer's anchor, or falls back to the built-in arrow when nil. Sizes are Mac points, drawn
    /// 1:1 in device points. Main thread, never animated.
    func setCursorShape(_ shape: StreamClient.CursorShape?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if let shape, let cg = shape.image.cgImage, shape.size.width > 0, shape.size.height > 0 {
            cursorLayer.path = nil
            cursorLayer.shadowPath = nil
            cursorLayer.shadowOpacity = 0
            cursorLayer.contents = cg
            cursorLayer.contentsGravity = .resize
            cursorLayer.bounds = CGRect(origin: .zero, size: shape.size)
            cursorLayer.anchorPoint = CGPoint(x: shape.hotspot.x / shape.size.width, y: shape.hotspot.y / shape.size.height)
        } else {
            let arrow = Self.arrowPath
            cursorLayer.contents = nil
            cursorLayer.path = arrow
            cursorLayer.shadowPath = arrow
            cursorLayer.shadowOpacity = 0.3
            cursorLayer.bounds = arrow.boundingBox
            cursorLayer.anchorPoint = .zero
        }
        placeCursor()
    }

    /// Puts the sprite's tip on the pointer inside the letterboxed video rect, or hides it when
    /// there is no pointer or no video yet. Never animated: an implicit 0.25 s action on a
    /// standalone layer is exactly the lag the sprite exists to remove. Main thread.
    private func placeCursor() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let rect = Self.videoRect(in: bounds, videoSize: pointerVideoSize, screenScale: screenScale)
        guard let p = pointer, rect.width > 0, rect.height > 0 else {
            cursorLayer.isHidden = true
            return
        }
        let x = min(max(p.x, 0), 1), y = min(max(p.y, 0), 1)
        let place = CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        if place != cursorLayer.position { Moves.moved() }      // the pointer too at the screen's full rate (FullRate)
        cursorLayer.position = place
        // About the anchor, which is the hotspot: the tip stays on the point.
        if hostsInPictureInPicture {
            let visibleWidth = pipVisibleWidth ?? rect.width
            let pipScale = min(1.0, max(0.35, visibleWidth / 390.0))
            cursorLayer.setAffineTransform(pipScale < 0.999 ? CGAffineTransform(scaleX: pipScale, y: pipScale) : .identity)
        } else {
            let unscale = 1 / max(StreamZoom.minScale, zoom.scale)
            cursorLayer.setAffineTransform(zoom.isZoomed ? CGAffineTransform(scaleX: unscale, y: unscale) : .identity)
        }
        cursorLayer.isHidden = false
    }

    /// A macOS-style arrow, about 20 pt tall: white, 1 pt black outline, a soft shadow. Its tip is
    /// the hotspot and sits at the layer's origin, so `position` is the point being pointed at.
    static let arrowPath: CGPath = {
        let arrow = CGMutablePath()
        arrow.addLines(between: [
            CGPoint(x: 0, y: 0),        // tip
            CGPoint(x: 0, y: 16.8),     // down the straight left edge
            CGPoint(x: 4.0, y: 12.8),   // in to the tail
            CGPoint(x: 6.8, y: 19.2),   // tail, lower left
            CGPoint(x: 9.6, y: 18.0),   // tail, lower right
            CGPoint(x: 6.9, y: 12.0),   // back up to the head
            CGPoint(x: 12.0, y: 12.0),  // right wing
        ])
        arrow.closeSubpath()
        return arrow
    }()

    private static func makeCursorLayer() -> CAShapeLayer {
        let arrow = arrowPath
        let shape = CAShapeLayer()
        shape.path = arrow
        shape.fillColor = UIColor.white.cgColor
        shape.strokeColor = UIColor.black.cgColor
        shape.lineWidth = 1
        shape.lineJoin = .round        // a mitred 45° tip would poke 1.3 pt past the hotspot
        shape.bounds = arrow.boundingBox
        shape.anchorPoint = .zero
        shape.shadowPath = arrow       // spares Core Animation an offscreen pass to find the shape
        shape.shadowColor = UIColor.black.cgColor
        shape.shadowOpacity = 0.3
        shape.shadowRadius = 1
        shape.shadowOffset = CGSize(width: 0, height: 1)
        shape.zPosition = cursorZ
        shape.isHidden = true
        return shape
    }

    /// The format of a stream's frames, made from its parameter sets alone, which say its colours and its curve too.
    static func format(_ ps: ParameterSets) -> CMVideoFormatDescription? {
        let buffers = ps.sets.map { set -> UnsafeMutablePointer<UInt8> in
            let p = UnsafeMutablePointer<UInt8>.allocate(capacity: set.count)
            set.copyBytes(to: p, count: set.count)
            return p
        }
        defer { buffers.forEach { $0.deallocate() } }
        let pointers = buffers.map { UnsafePointer($0) }
        var desc: CMVideoFormatDescription?
        let status = CMVideoFormatDescriptionCreateFromHEVCParameterSets(
            allocator: nil, parameterSetCount: pointers.count, parameterSetPointers: pointers,
            parameterSetSizes: ps.sets.map(\.count), nalUnitHeaderLength: Int32(ps.nalUnitHeaderLength),
            extensions: nil, formatDescriptionOut: &desc)
        if desc == nil { print("format description failed: \(status)") }
        return desc
    }

    /// Thread-safe: AVSampleBufferDisplayLayer's enqueue/flush are documented as safe off main.
    func apply(_ ps: ParameterSets) {
        // The host repeats the parameter sets with every keyframe. Only a real change (a new source,
        // a resize) needs a new format description and a blank layer; a repeat must not flicker.
        let encoded = ps.encoded()
        if encoded == lastParameterSets, formatDescription != nil { return }
        lastParameterSets = encoded
        guard let desc = Self.format(ps) else { return }
        formatDescription = desc
        waitingForKeyframe = true
        #if DEBUG
        print("display: the frames' format: \(HDRPicture.told(desc))")
        #endif
        let curve = HDRPicture.curve(desc)
        let curveChanged = curve != hdr
        hdr = curve
        ownRenderer?.setFormat(desc)
        decodeTimer = nil
        clock.sized()
        let dimensions = CMVideoFormatDescriptionGetDimensions(desc)
        let size = CGSize(width: CGFloat(dimensions.width), height: CGFloat(dimensions.height))
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if curveChanged { self.showRange(curve) }
            self.pointerVideoSize = size
            self.onVideoSize?(size)
            self.placeCursor()
            self.onVideoSizeForPointer?(size)
            self.layoutRenderer()      // Picture Smoothing's renderer fits the new size
        }
        // Remove the last frame too: switching sources should show black until the new keyframe,
        // not the previous window frozen in place.
        displayLayer.flushAndRemoveImage()
    }

    /// An HDR picture may be brighter than white; today's leaves the layer as it always was. Main thread.
    /// Nothing more is documented for it, and nothing more is known to be missing: AVSampleBufferDisplayLayer asks for "high" by
    /// itself from the start and hands `preferredDynamicRange` on to its video (read in iOS 27.1's own code, 2026-12-23), and the
    /// frames' format says the curve. The older switch is for iOS 17 to 25. Whether a device then goes over white: `-SillHDRTest 1`.
    private func showRange(_ curve: HDRChoice) {
        displayLayer.wantsExtendedDynamicRangeContent = curve.isOn
        if #available(iOS 26.0, *) { displayLayer.preferredDynamicRange = curve.isOn ? .high : .standard }
        #if DEBUG
        showsHDR = curve.isOn
        print("display: \(HDRWords.codec(curve))")
        #endif
        onHDR?(curve)
    }

    /// Picture in Picture's pause (`on`) and play: paused, frames are dropped before they are decoded and the
    /// layer keeps its last picture; played again, the picture waits for a keyframe, since the frames in
    /// between were never decoded, and the client is told it needs one (`onNeedsKeyframe`: KeyframeRecovery
    /// asks the Mac, which a still window would otherwise never send). On `renderQueue`.
    func setFrozen(_ on: Bool) {
        guard on != frozen else { return }
        frozen = on
        #if DEBUG
        print("display: \(on ? "frozen: Picture in Picture is paused" : "frozen no more: waiting for a keyframe")")
        #endif
        guard !on, formatDescription != nil else { return }
        waitingForKeyframe = true
        onNeedsKeyframe?()
    }

    /// A locked Mac (docs/locked-mac-plan.md): the picture removed at once, nothing shown until the next
    /// keyframe, the format kept. On `renderQueue` (the client's network queue), as `apply` and `enqueue`.
    func blank() {
        waitingForKeyframe = true
        displayLayer.flushAndRemoveImage()
        ownRenderer?.blank()
        clearAfterSystem?.blank()       // a renderer's last picture kept for a handover goes too: the Mac is locked
        flushAfterOwn = false
    }

    // MARK: Picture Smoothing (PictureSmoothing, MetalStreamRenderer)

    /// Where Picture Smoothing's renderer draws: the picture's rect (PictureFit), and zoomed only the part that
    /// shows, at its zoomed size (PictureSmoothing.plan). From layout, a new frame size and the zoom. Main thread.
    private func layoutRenderer() {
        guard let shownRenderer else { return }
        let scale = screenScale ?? 2
        let rect = Self.videoRect(in: bounds, videoSize: pointerVideoSize, screenScale: screenScale)
        // The view sits at the pane's top-left (ZoomedStreamView), so the pane's points are the view's.
        let pane = zoom.pane.width > 0 && zoom.pane.height > 0 ? zoom.pane : bounds.size
        shownRenderer.layout(PictureSmoothing.plan(bounds: bounds.size, screenScale: scale, videoRect: rect,
                                                   zoomScale: zoom.scale, visible: zoom.visibleRect(in: pane)),
                             screenScale: scale)
    }

    /// Picture Smoothing: whose layer shows over the system's (nil: none, the system's layer alone). Main thread;
    /// the stream's queue then hands the frames over (`useRoute`).
    func showRenderer(_ renderer: MetalStreamRenderer?, handover: PictureSmoothing.Handover = .init(keepSystem: false, keepOwn: false)) {
        guard shownRenderer !== renderer else { return }
        // The picture on screen stays until the one that takes over has a frame (PictureSmoothing.handover): a renderer
        // going keeps its layer (`leave`) for a renderer coming or the system's layer it hands over to; one coming is
        // hidden until its first frame is drawn.
        if let old = shownRenderer {
            if renderer != nil || handover.keepOwn { leave(old) } else { old.onFirstDraw = nil; old.layer.removeFromSuperlayer() }
        }
        shownRenderer = renderer
        guard let renderer else { return }
        if leavingRenderer === renderer { leavingRenderer = nil }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        renderer.layer.isHidden = true
        CATransaction.commit()
        renderer.onFirstDraw = { [weak self, weak renderer] in
            guard let self, let renderer, self.shownRenderer === renderer else { return }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            renderer.layer.isHidden = false
            CATransaction.commit()
            if let gone = self.leavingRenderer { self.leavingRenderer = nil; gone.layer.removeFromSuperlayer() }
            self.renderQueue?.async { [weak self] in self?.ownDrew() }
        }
        renderer.awaitFirstDraw()
        layer.insertSublayer(renderer.layer, below: cursorLayer)
        renderer.refreshes(fast: clock.paces)
        layoutRenderer()
    }

    /// A renderer whose route ended: its layer stays, under the one coming, until the system's layer or the new renderer
    /// has a frame. Main thread.
    private func leave(_ old: MetalStreamRenderer) {
        if let earlier = leavingRenderer, earlier !== old { earlier.layer.removeFromSuperlayer() }
        old.onFirstDraw = nil
        leavingRenderer = old
    }

    /// The system's layer showed its first frame of a route that took over from a renderer: that one's layer goes, and
    /// it is cleared. Main thread.
    private func systemShowedOnMain() {
        guard let gone = leavingRenderer, shownRenderer == nil else { return }
        leavingRenderer = nil
        gone.layer.removeFromSuperlayer()
    }

    /// On `renderQueue`: Sill's renderer drew its first frame; the system layer's picture kept for it goes now if the
    /// route no longer feeds it, and a renderer it replaced is cleared.
    private func ownDrew() {
        if flushAfterOwn, !feedsSystem { displayLayer.flushAndRemoveImage() }
        flushAfterOwn = false
        if let r = clearAfterSystem, r !== ownRenderer { r.clear(); clearAfterSystem = nil }
    }

    /// On `renderQueue`: the system's layer took the frame that ends its wait; the renderer it took over from is
    /// cleared, and its layer goes a moment later, once this frame is on screen.
    private func systemShowed() {
        guard let r = clearAfterSystem, r !== ownRenderer else { return }
        clearAfterSystem = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.systemShowedOnMain()
            self?.renderQueue?.async { r.clear() }
        }
    }

    /// The stream's side of a route (PictureSmoothing.route), on `renderQueue`: which of the system's layer and
    /// Sill's renderer are fed the frames. One that starts being fed starts at the next keyframe, as both then
    /// do, and one is asked for (`onNeedsKeyframe`: a still window on the Mac never sends one); one that stops
    /// being fed needs none: a renderer is cleared, and the system's layer keeps no picture that Picture in
    /// Picture could show later. (So Picture in Picture's start, from both to the system's layer alone, never
    /// holds its picture back.)
    func useRoute(system: Bool, own renderer: MetalStreamRenderer?,
                  handover: PictureSmoothing.Handover = .init(keepSystem: false, keepOwn: false)) {
        guard system != feedsSystem || renderer !== ownRenderer else { return }
        let starts = (system && !feedsSystem) || (renderer != nil && renderer !== ownRenderer)
        // The picture on screen stays until the path that takes over has a frame (PictureSmoothing.handover).
        if renderer !== ownRenderer {
            if let old = ownRenderer {
                if let earlier = clearAfterSystem, earlier !== old { earlier.clear() }
                if handover.keepOwn || renderer != nil { clearAfterSystem = old } else { old.clear() }
            }
            if let renderer, renderer === clearAfterSystem { clearAfterSystem = nil }
            ownRenderer = renderer
            renderer?.onNeedsKeyframe = { [weak self] in self?.onNeedsKeyframe?() }
            renderer?.clock = clock
            if let renderer, let desc = formatDescription { renderer.setFormat(desc) }
        }
        feedsSystem = system
        flushAfterOwn = handover.keepSystem
        if !system, !handover.keepSystem { displayLayer.flushAndRemoveImage() }
        guard starts, formatDescription != nil else { return }
        waitingForKeyframe = true
        onNeedsKeyframe?()
    }

    /// Session over: drop the picture and forget the format so the next Mac starts clean. (A frozen picture
    /// is let go by the client on `renderQueue`, after any freeze still queued: `setFrozen(false)`.)
    func clear() {
        formatDescription = nil
        lastParameterSets = nil
        waitingForKeyframe = true
        let wasHDR = hdr.isOn
        hdr = .off
        #if DEBUG
        interruptedAt = nil
        #endif
        displayLayer.flushAndRemoveImage()
        ownRenderer?.clear()
        clearAfterSystem?.clear()       // a handover's kept picture ends with the session
        clearAfterSystem = nil
        flushAfterOwn = false
        // The pointer's copy of the size is main-thread state; the client zeroes its own alongside.
        DispatchQueue.main.async { [weak self] in
            if wasHDR { self?.showRange(.off) }
            self?.streamRate = nil
            self?.pointerVideoSize = .zero
            self?.placeCursor()
            if let gone = self?.leavingRenderer, self?.shownRenderer !== gone { self?.leavingRenderer = nil; gone.layer.removeFromSuperlayer() }
        }
    }

    /// Frames thrown away while the picture waited for a keyframe, since the last `takeWaited` (Stats for Nerds). On
    /// `renderQueue`, a counter and nothing more.
    private var waitedCount = 0

    /// Stats for Nerds: the frames thrown away waiting for a keyframe since the last call. On `renderQueue`.
    func takeWaited() -> Int {
        defer { waitedCount = 0 }
        return waitedCount
    }

    /// What the display layer's renderer says of the frames it showed and dropped since it was made (iOS 17.4 on), for the
    /// clock's next second. Main thread.
    func readLayer() {
        guard #available(iOS 17.4, *) else { return }
        displayLayer.sampleBufferRenderer.loadVideoPerformanceMetrics { [clock] metrics in
            clock.layer(metrics.map { ($0.totalNumberOfFrames, $0.numberOfDroppedFrames) }, at: CACurrentMediaTime())
        }
    }

    /// One frame of the stream; `stamp`: when the Mac made it (the message's header), for what `clock` counts.
    func enqueue(_ data: Data, isKeyframe: Bool, stamp: Double = .nan) {
        // Picture in Picture paused: nothing decoded, the last picture kept (`setFrozen`).
        guard let desc = formatDescription, !frozen else { return }
        let arrived = CACurrentMediaTime()
        let resuming = waitingForKeyframe
        if waitingForKeyframe {
            decodeTimer = nil           // what follows no longer builds on what it decoded
            guard isKeyframe else { waitedCount += 1; return }
            waitingForKeyframe = false
        }
        #if DEBUG
        if HDRTest.logs, isKeyframe, hdr.isOn { measure(data, desc) }
        #endif

        let count = data.count
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: count, blockAllocator: nil,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: count, flags: 0,
                                                 blockBufferOut: &block) == noErr, let block,
              CMBlockBufferAssureBlockMemory(block) == noErr else { return }
        let replaced = data.withUnsafeBytes { raw in
            CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: count)
        }
        guard replaced == noErr else { return }

        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .invalid, decodeTimeStamp: .invalid)
        // While the screen's refreshes are known a frame carries a time, on the host's clock, which the layer reads it on with no
        // timebase of its own: Even Motion's, at which it shows (FramePace.Cushion; the layer decodes it now), else when it
        // arrived, so that it shows as soon as it can. Without one iOS counts a frame it never showed as shown: on Noah's iPhone
        // Duo, 2026-12-22, "482 of 482" of which a look at each refresh found 437, and with times 436 (docs/frame-pacing-plan.md).
        let turn = clock.turn(at: arrived)
        var time = turn?.at ?? (clock.counts(at: arrived) ? arrived : nil)
        #if DEBUG
        if bareFrames, turn == nil { time = nil }
        #endif
        if let t = time {
            // In order over a change between the two, by a refresh or so.
            if lastTime - t < 0.1 { time = max(t, lastTime + 1e-5) }
            lastTime = time ?? t
            timing.presentationTimeStamp = CMTime(seconds: lastTime, preferredTimescale: 1_000_000_000)
        }
        #if DEBUG
        LatencyTest.shared?.came(stamp: stamp, arrived: arrived, at: time)      // -SillLatency
        if stampsFrames, time == nil { timing.presentationTimeStamp = CMTime(seconds: arrived, preferredTimescale: 1_000_000) }
        #endif
        var size = count
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: desc, sampleCount: 1,
                                        sampleTimingEntryCount: 1, sampleTimingArray: &timing,
                                        sampleSizeEntryCount: 1, sampleSizeArray: &size,
                                        sampleBufferOut: &sample) == noErr, let sample else { return }

        // One without a time shows as soon as it is decoded.
        if time == nil, let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as NSArray?,
           let first = attachments.firstObject as? NSMutableDictionary {
            first[kCMSampleAttachmentKey_DisplayImmediately as String] = true
        }

        // Picture Smoothing (`useRoute`): Sill's renderer decodes its own copy; the system's layer is fed only
        // when the route says so (always but with Picture Smoothing). Its decoder gone, it waits for a keyframe by itself
        // (PictureSmoothing.feed), so the system's layer beside it goes on; the keyframe it starts again at is told as any
        // that ends a wait, or the client would go on asking the Mac for one.
        // Never an HDR picture, which it would draw in 8 bits with its light wrong: the client gives those to the system's
        // layer alone (`onHDR`), a moment after their format came.
        var back = resuming
        if let ownRenderer, !hdr.isOn {
            clock.came(at: arrived, own: true, stamp: stamp, turn: turn)
            switch ownRenderer.decode(sample, isKeyframe: isKeyframe, arrived: arrived, at: turn?.at) {
            case .wait: if !feedsSystem { waitedCount += 1 }
            case .restart: back = true
            case .decode: break
            }
        } else {
            if decodeTimer == nil, isKeyframe, clock.timesDecoding(at: arrived) {
                decodeTimer = DecodeTimer(desc) { [weak clock] in clock?.decodes(in: $0) }
            }
            if let timer = decodeTimer, !timer.decode(sample, arrived: arrived) { decodeTimer = nil }
        }
        guard feedsSystem else {
            if back { onPictureBack?() }
            return
        }
        if back, !resuming { onPictureBack?() }
        var lost: Error?
        #if DEBUG
        if resuming, interruptedAt != nil, keyframesToLose > 0 {     // -SillKeyframeLost
            keyframesToLose -= 1
            print("display: -SillKeyframeLost: the keyframe that ends the wait is thrown away, as though the layer still read failed (\(keyframesToLose) more)")
            lost = NSError(domain: "SillKeyframeLost", code: 0)
        }
        #endif
        if checkLayer("at a frame", failedToDecode: lost, droppingKeyframe: resuming) { return }
        if resuming { resumedAt = CACurrentMediaTime() }
        if ownRenderer == nil || hdr.isOn { clock.came(at: arrived, own: false, stamp: stamp, turn: turn) }
        displayLayer.enqueue(sample)
        if resuming { systemShowed() }      // a renderer it took over from goes once this frame shows
        if resuming {
            #if DEBUG
            if let at = interruptedAt {
                print("display: the picture is back, \(Int(((CACurrentMediaTime() - at) * 1000).rounded())) ms after it was interrupted")
                interruptedAt = nil
            }
            armLayerFailure()
            #endif
            onPictureBack?()
        }
    }

    /// Whether the picture was interrupted: the layer failed (its `status`, with its `error`), could
    /// not decode a frame (`failedToDecode`, from its notification), or needs a flush before it
    /// decodes again (Sill was in the background, or another app took the decoder). If so the layer
    /// is flushed (it keeps the last image it showed), waits for a keyframe, and `onNeedsKeyframe` is
    /// told, since a still window on the Mac sends none. The Mac sends its parameter sets before
    /// every keyframe and every sample carries the format, so nothing else needs sending again. From
    /// each frame let through, the layer's notifications, and the picture's window becoming active
    /// (StreamClient). `droppingKeyframe`: the frame is the keyframe that ends the wait, which the
    /// flush throws away: `onPictureBack` is told first, so the client counts the picture back and
    /// lost again and asks again at a repeat's spacing (KeyframeRecovery), rather than taking the
    /// layer's word as part of an interruption whose keyframe already came. On `renderQueue`. True
    /// when it flushed.
    @discardableResult
    func checkLayer(_ why: String, failedToDecode: Error? = nil, droppingKeyframe: Bool = false) -> Bool {
        guard formatDescription != nil else { return false }    // no picture yet: nothing to lose
        guard feedsSystem else { return false }     // Picture Smoothing alone draws: the layer holds nothing
        let failed = displayLayer.status == .failed || displayLayer.error != nil
        let needsFlush = displayLayer.requiresFlushToResumeDecoding
        guard failed || needsFlush || failedToDecode != nil else { return false }
        #if DEBUG
        let what = failedToDecode.map { "could not decode a frame (\(($0 as NSError).code))" }
            ?? (failed ? "failed (\(displayLayer.error.map { "\(($0 as NSError).domain) \(($0 as NSError).code)" } ?? "no error"))"
                       : "needs a flush to decode again")
        print("display: the picture was interrupted \(why): the layer \(what)\(needsFlush && failed ? " and needs a flush" : ""); flushed"
              + (droppingKeyframe ? " with the keyframe it waited for" : "") + ", waiting for a keyframe")
        if interruptedAt == nil { interruptedAt = CACurrentMediaTime() }
        #endif
        displayLayer.flush()
        waitingForKeyframe = true
        if droppingKeyframe { onPictureBack?() }    // first: both reach the client in this order
        onNeedsKeyframe?()
        return true
    }

    #if DEBUG
    /// The frame test (FrameTest, `stamped`): each frame carries when it arrived, on the host's clock, beside being shown
    /// at once. Before the first frame.
    var stampsFrames = false
    /// The frame test (FrameTest, `bare`): no frame carries a time but Even Motion's, as before 2026-12-22.
    var bareFrames = false
    /// An HDR picture shows (HDRTest.look). Main thread.
    private(set) var showsHDR = false
    /// `-SillHDRLog 1`: the light in the last keyframe measured (HDRTest.light). Main thread.
    private(set) var light: HDRPicture.Light?

    /// On `renderQueue`: that keyframe measured, off it.
    private func measure(_ frame: Data, _ format: CMVideoFormatDescription) {
        HDRTest.measures.async { [weak self] in
            let light = HDRTest.light(frame, format)
            DispatchQueue.main.async { self?.light = light }
        }
    }
    /// When the picture was first interrupted, for the console's "back, N ms after" line.
    private var interruptedAt: CFTimeInterval?
    /// `-SillKeyframeLost <n>` (ContentView's harness contract): the first n keyframes that end a wait
    /// after an interruption are thrown away by `checkLayer`'s flush, as though the layer still read
    /// failed when they came (as it can while another app holds the decoder), so the client's next
    /// ask runs for real.
    private var keyframesToLose = UserDefaults.standard.integer(forKey: "SillKeyframeLost")
    /// `-SillLayerFail <s>[,<s>…]` (ContentView's harness contract): at each of these seconds after the
    /// launch's first picture, a frame that cannot decode goes onto the layer, so the recovery runs for
    /// real: the layer's notification, the flush, the client's one ask (kind 44) and the Mac's keyframe.
    private static let layerFailTimes: [Double] = (UserDefaults.standard.string(forKey: "SillLayerFail") ?? "")
        .split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }.filter { $0 > 0 }
    private var layerFailArmed = true

    /// On the first picture of the launch (`enqueue`, on `renderQueue`).
    private func armLayerFailure() {
        guard layerFailArmed, !Self.layerFailTimes.isEmpty, let queue = renderQueue else { return }
        layerFailArmed = false
        print("display: -SillLayerFail: a frame that cannot decode goes onto the layer at \(Self.layerFailTimes) s")
        for time in Self.layerFailTimes {
            queue.asyncAfter(deadline: .now() + time) { [weak self] in self?.breakLayer() }
        }
    }

    /// A sample of noise behind an HEVC NAL length far longer than the sample, marked a keyframe to be
    /// shown at once, in the stream's own format: the decoder refuses it.
    private func breakLayer() {
        guard let desc = formatDescription else { print("display: -SillLayerFail: no picture to break"); return }
        var bytes: [UInt8] = [0x7F, 0xFF, 0xFF, 0xFF, 0x26, 0x01]
        bytes += (0..<506).map { _ in UInt8.random(in: 0...255) }
        var block: CMBlockBuffer?
        var sample: CMSampleBuffer?
        var size = bytes.count
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .invalid, decodeTimeStamp: .invalid)
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes.count, blockAllocator: nil,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: bytes.count, flags: 0,
                                                 blockBufferOut: &block) == noErr, let block,
              CMBlockBufferReplaceDataBytes(with: bytes, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes.count) == noErr,
              CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: desc, sampleCount: 1,
                                        sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1,
                                        sampleSizeArray: &size, sampleBufferOut: &sample) == noErr, let sample else {
            print("display: -SillLayerFail: could not make the frame"); return
        }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as NSArray?,
           let first = attachments.firstObject as? NSMutableDictionary {
            first[kCMSampleAttachmentKey_DisplayImmediately as String] = true
        }
        print("display: -SillLayerFail: a frame that cannot decode goes onto the layer now")
        displayLayer.enqueue(sample)
    }
    #endif
}

/// Unscaled inline anchor in Sill's own window scene (`ZoomedStreamView`): gives AVKit's
/// `activeVideoCallSourceView` the exact visible stream pane frame for enter/exit animations and
/// preserves Sill's real `UIWindowScene` while `HEVCDisplayView` is inside the PiP container.
final class PiPSourceAnchorView: UIView {
    var onAnchorReady: (() -> Void)?
    private var lastReportedSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        notifyIfReady()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastReportedSize {
            lastReportedSize = bounds.size
            notifyIfReady()
        }
    }

    private func notifyIfReady() {
        guard window != nil, bounds.width > 0, bounds.height > 0 else { return }
        onAnchorReady?()
    }
}

private struct PiPSourceAnchor: UIViewRepresentable {
    let client: StreamClient

    func makeUIView(context: Context) -> PiPSourceAnchorView {
        let view = client.pipSourceView
        view.removeFromSuperview()
        return view
    }

    func updateUIView(_ uiView: PiPSourceAnchorView, context: Context) {}
}

/// Inline host container in `StreamView`: keeps `client.displayView` sized to the stream pane while
/// inline, and never steals `displayView` out of `AVPictureInPictureVideoCallViewController` when
/// iOS runs background snapshot layouts during Picture in Picture.
final class StreamInlineContainerView: UIView {
    weak var displayView: HEVCDisplayView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let displayView, displayView.superview === self else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        displayView.frame = bounds
        CATransaction.commit()
    }

    func installIfInline(_ view: HEVCDisplayView, zoom: StreamZoom, pipHosting: Bool) {
        displayView = view
        guard !pipHosting else { return }
        if view.superview !== self {
            view.removeFromSuperview()
            addSubview(view)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        view.transform = .identity
        view.frame = bounds
        CATransaction.commit()
        view.setZoom(zoom)
    }
}

struct StreamView: UIViewRepresentable {
    let client: StreamClient
    /// The picture's zoom, which the sprite counters (`HEVCDisplayView.setZoom`).
    var zoom = StreamZoom()

    /// Hosts the client's inline container view. SwiftUI may build the new layout's host before it
    /// dismantles the old one, so detach the container from wherever it was first; `displayView`
    /// itself is only placed inside when Picture in Picture is not actively hosting it.
    func makeUIView(context: Context) -> StreamInlineContainerView {
        let container = client.inlineContainerView
        container.removeFromSuperview()
        let view = client.displayView
        #if DEBUG
        view.attachDiagnostics(to: client)
        #endif
        wirePointer(view)
        client.currentStreamZoom = zoom
        container.installIfInline(view, zoom: zoom, pipHosting: client.pictureInPicture.hostsDisplayView)
        return container
    }

    /// Connects the client's pointer to the sprite, with no SwiftUI in between (a re-render per move
    /// is the lag this avoids). Runs on every re-host, rotation included: the hooks are plain
    /// assignments, so the newest replaces the last instead of stacking. This is the only place that
    /// sets `onPointerChange`. Main thread, like everything the closures touch.
    private func wirePointer(_ view: HEVCDisplayView) {
        let client = self.client
        client.onCursorShapeChange = { [weak view] shape in view?.setCursorShape(shape) }
        view.setCursorShape(client.cursorShape)
        client.onPointerChange = { [weak view] p in view?.setPointer(p) }
        // A new frame size (another source, an Aa resize) changes what a fraction means: this
        // device's own pointer, while it shows, starts again in the middle and the Mac's goes there
        // too (after the tour, while one shows: `pointerFrameChanged`); the Mac's arrow follows the
        // host's next report.
        view.onVideoSizeForPointer = { [weak client] _ in client?.pointerFrameChanged() }
        // Catch up with what the sprite shows now (a pointer set before this view was hosted).
        client.renderPointer()
    }

    func updateUIView(_ uiView: StreamInlineContainerView, context: Context) {
        // Always accept 1× zoom resets (e.g. when `client.active` switches sources while backgrounded
        // or under Notification Center); only gate zoomed pane adjustments to foreground-active scenes
        // so iOS background snapshot passes do not warp the active PiP crop.
        if zoom.scale <= 1.001 || client.inlineWindowScene?.activationState == .foregroundActive || client.currentStreamZoom.pane == .zero {
            client.currentStreamZoom = zoom
        }
        if !client.pictureInPicture.hostsDisplayView {
            uiView.installIfInline(client.displayView, zoom: zoom, pipHosting: false)
        }
        client.pictureInPicture.syncPresentation()
    }
}

// MARK: - The picture's zoom

/// The picture's zoom for one stream screen (StreamZoom; issue #65): StreamScreen's, so a turn keeps it
/// and the next session starts at 1×. The input view reads it for every touch and writes it while two
/// fingers pinch or move the picture (InputOverlay's `readZoom` and `writeZoom`); only
/// `ZoomedStreamView` watches it, so a pinch redraws the picture's transform and nothing else of the
/// stream screen.
final class StreamZoomModel: ObservableObject {
    @Published private(set) var zoom = StreamZoom()

    func set(_ new: StreamZoom) {
        if new != zoom { zoom = new }
    }

    /// Another source, whoever picked it: the whole picture.
    func reset() {
        var z = zoom
        z.reset()
        set(z)
    }

    /// The picture's pane is another size: the zoom stays on the same point of the picture.
    func paneResized(to size: CGSize) {
        var z = zoom
        z.resized(to: size)
        set(z)
    }

    /// Only a pointer move sent by the on-screen trackpad follows the pointer, never a click,
    /// scroll, direct touch or a pointer report from the Mac; and only with Follow the Pointer on,
    /// which the trackpad checks before it calls this (StreamZoom.FollowPointer, `TrackpadSurface.picture`).
    /// `screenScale`: the screen's pixels a point, so the picture's rect is the one PictureFit draws
    /// (one for one at the pane's top-left for an iPhone's pixel-for-pixel Virtual Desktop, #408).
    func followTrackpadPointer(_ point: CGPoint, videoSize: CGSize, screenScale: CGFloat?) {
        var z = zoom
        let videoRect = HEVCDisplayView.videoRect(in: CGRect(origin: .zero, size: z.pane),
                                                videoSize: videoSize, screenScale: screenScale)
        z.followTrackpadPointer(point, videoRect: videoRect)
        set(z)
    }
}

/// The stream's view as the picture's zoom shows it: scaled about the pane's middle and moved
/// (`.scaleEffect(scale).offset(offset)`, which `StreamZoom`'s mapping is the inverse of), inside the
/// pane's clip; the pointer sprite at its own size (`StreamView.zoom`). The view fills the pane, but for a
/// picture that is the pane's own pixels less a hairline (PictureFit: an iPhone's pixel-for-pixel Virtual
/// Desktop): then it is the picture's own size at the pane's top-left, so the layer draws it one for one,
/// never scaled by a hair; the zoom still scales the whole pane about its middle. `PiPSourceAnchor` stays
/// unscaled at the pane's exact bounds for AVKit's Picture in Picture source frame and scene tracking.
struct ZoomedStreamView: View {
    let client: StreamClient
    @ObservedObject var zoom: StreamZoomModel
    /// The streamed frame's pixel size (StreamClient.videoSize, which the stream screen reads).
    var videoSize: CGSize = .zero
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack {
            PiPSourceAnchor(client: client)
            GeometryReader { pane in
                let bounds = CGRect(origin: .zero, size: pane.size)
                let fit = PictureFit.oneToOne(in: bounds, videoSize: videoSize, screenScale: displayScale)
                    ? PictureFit.rect(in: bounds, videoSize: videoSize, screenScale: displayScale).size : pane.size
                StreamView(client: client, zoom: zoom.zoom)
                    #if DEBUG
                    .overlay(alignment: .topLeading) {
                        // -SillHDRCompare 1: the left half of the picture drawn by this device itself.
                        if HDRCompare.inSession {
                            let at = PictureFit.rect(in: CGRect(origin: .zero, size: fit), videoSize: videoSize, screenScale: displayScale)
                            HDRCompareHalf(half: .left, says: HDRCompare.streamSays).frame(width: at.width, height: at.height).offset(x: at.minX, y: at.minY)
                        }
                    }
                    #endif
                    .frame(width: fit.width, height: fit.height)
                    .frame(width: pane.size.width, height: pane.size.height, alignment: .topLeading)
            }
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { zoom.paneResized(to: $0) }
            .scaleEffect(zoom.zoom.scale)
            .offset(zoom.zoom.offset)
        }
        // Drawn past the pane when zoomed, and a clip does not clip hit testing: never a touch's target
        // (sideways the bar comes before the picture, and its buttons' touches must stay theirs).
        .allowsHitTesting(false)
    }
}
