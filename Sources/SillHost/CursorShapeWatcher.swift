import Foundation
import AppKit
import StreamProtocol

/// Streams the Mac's current cursor shape to the clients, so the pointer they draw themselves
/// turns into an I-beam over text, a hand over a link, a resize arrow at an edge, exactly as on
/// the Mac. `NSCursor.currentSystem` is the cursor the window server is showing, whichever app
/// owns it. Polled at up to 20 Hz only while a source is streaming.
///
/// Reading the system cursor can take hundreds of milliseconds in WindowServer. Keep that call
/// and its image work off the main actor, where the coordinator handles input. The first version
/// fingerprinted a TIFF of every representation (the arrow's is 583 KB across four sizes up to
/// 280×400) at ~1.4 ms per poll, about as much CPU as the whole streaming pipeline. Now the
/// fingerprint is the hotspot, the point size and the pixels of the smallest bitmap (a few KB);
/// the PNG is only made when the shape actually changes, from the representation nearest 2×. And the
/// cursor is read at that rate only while the Mac is used, about twice a second while it is not (CursorPace); then, since
/// 2026-12-30, the timer rests too, and does not wake the main thread twenty times a second to find nothing.
///
/// Each shape also says whether it is one of macOS's standard cursors or an app's own (kind 50,
/// CursorClass), sent just before it.
@MainActor
final class CursorShapeWatcher {
    /// A new shape, already encoded, and whether it is a standard cursor. Main thread.
    var onChange: ((Data, Bool) -> Void)?
    /// The last blob sent, for a client that just connected, and whether it is a standard cursor.
    private(set) var current: Data?
    private(set) var currentIsStandard = true

    var running = false {
        didSet {
            guard running != oldValue else { return }
            if running { start() } else { stop() }
        }
    }

    /// Only values cross from the reader to the main actor. The cursor and its images stay on the reader.
    struct Shape: Sendable {
        let hash: Int
        let blob: Data
        let standard: Bool
    }

    private let queue = DispatchQueue(label: "sill.cursorShape", qos: .userInitiated, autoreleaseFrequency: .workItem)
    private let read: @Sendable (Int?) -> Shape?
    private var reading = false
    private var generation: UInt = 0
    private var timer: DispatchSourceTimer?
    private var lastHash: Int?
    private var pace = CursorPace()
    /// The timer runs at `CursorPace.restingLook`.
    private(set) var resting = false

    /// Input from a device, or the Mac's own pointer on the move again (PointerWatch): what it does to the cursor shows at once.
    func used() {
        pace.used(at: ProcessInfo.processInfo.systemUptime)
        if resting { look(resting: false, from: .now()) }
    }

    /// The timer at one of its two rates.
    private func look(resting rests: Bool, from: DispatchTime? = nil) {
        resting = rests
        let every = rests ? CursorPace.restingLook : CursorPace.look
        timer?.schedule(deadline: from ?? .now() + every, repeating: every, leeway: .milliseconds(rests ? 50 : 10))
    }

    init(read: @escaping @Sendable (Int?) -> Shape? = { CursorShapeWatcher.readShape(lastHash: $0) }) {
        self.read = read
    }

    private func start() {
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.setEventHandler { [weak self] in self?.poll() }
        timer = t
        look(resting: false, from: .now())
        t.resume()
    }

    private func stop() {
        timer?.cancel(); timer = nil
        generation &+= 1
        lastHash = nil
        pace = CursorPace()
    }

    /// Every kind of input there is (kCGAnyInputEventType).
    private static let anyInput = CGEventType(rawValue: ~0)

    private func poll() {
        guard running else { return }
        // Skip ticks during a slow read, even across a stop and restart. Never queue up old shapes.
        // Before the pace, which would take a skipped tick for a read; and counted, so that Sill's log
        // shows a Mac that answers slowly, or not at all.
        guard !reading else { return Stats.shared.bump("cursor.waits") }
        defer {
            let rests = pace.rests(at: ProcessInfo.processInfo.systemUptime)
            if rests != resting { look(resting: rests) }
        }
        if let any = Self.anyInput,
           !pace.reads(events: CGEventSource.counterForEventType(.combinedSessionState, eventType: any),
                       at: ProcessInfo.processInfo.systemUptime) { return }
        reading = true
        queue.async { [weak self, read, lastHash, generation] in
            let shape = read(lastHash)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.reading = false
                // The stream may have stopped (including a lock) and another started during the read.
                guard self.running, self.generation == generation, let shape else { return }
                self.publish(shape)
            }
        }
    }

    private nonisolated static func readShape(lastHash: Int?) -> Shape? {
        guard let cursor = NSCursor.currentSystem else { return nil }
        let image = cursor.image
        let hash = Self.fingerprint(of: image, hotspot: cursor.hotSpot)
        guard hash != lastHash else { return nil }
        // The representation nearest 2× the point size: what a Retina device draws, without the
        // 5× and 10× assets some system cursors carry.
        let wanted = image.size.width * 2
        guard let rep = image.representations.min(by: { abs(CGFloat($0.pixelsWide) - wanted) < abs(CGFloat($1.pixelsWide) - wanted) }),
              let png = Self.png(of: rep) else { return nil }
        let blob = CursorShapeBlob.encode(hotspot: cursor.hotSpot, size: image.size, png: png)
        let widths = image.representations.compactMap { ($0 as? NSBitmapImageRep)?.pixelsWide }
        let standard = CursorClass.isStandard(fingerprint: hash, standards: Self.standards, bitmapWidths: widths,
                                              pointWidth: Double(image.size.width))
        return Shape(hash: hash, blob: blob, standard: standard)
    }

    private func publish(_ shape: Shape) {
        lastHash = shape.hash   // only once the PNG exists, so a failed encode is retried next poll
        current = shape.blob
        currentIsStandard = shape.standard
        onChange?(shape.blob, shape.standard)
        Stats.shared.bump("cursor.shape")
    }

    /// AppKit's standard cursors, fingerprinted once in this process (CursorClass): at the first shape, so on the
    /// reader's queue, and never on the main one. AppKit fetches each one's picture from the window server the first time
    /// it is asked for, so where that is slow the forty-six of them would hold input once more.
    private nonisolated static let standards: Set<Int> = {
        var cursors: [NSCursor] = [.arrow, .iBeam, .iBeamCursorForVerticalLayout, .pointingHand, .closedHand, .openHand, .crosshair,
                                   .resizeLeft, .resizeRight, .resizeLeftRight, .resizeUp, .resizeDown, .resizeUpDown,
                                   .disappearingItem, .operationNotAllowed, .dragLink, .dragCopy, .contextualMenu]
        if #available(macOS 15.0, *) {
            cursors += [.columnResize, .rowResize, .zoomIn, .zoomOut]
            let positions: [NSCursor.FrameResizePosition] = [.top, .left, .bottom, .right, .topLeft, .topRight, .bottomLeft, .bottomRight]
            for position in positions {
                for directions in [NSCursor.FrameResizeDirection.Set.all, .inward, .outward] {
                    cursors.append(.frameResize(position: position, directions: directions))
                }
            }
        }
        return Set(cursors.map { fingerprint(of: $0.image, hotspot: $0.hotSpot) })
    }()

    /// The text cursors (the I-beam, upright and for vertical text), fingerprinted once, and whether the Mac shows one
    /// now: where a click on it was on text (TextFocusReader). It waits for the window server as `readShape` does, so it too
    /// is never asked on the main queue (`Tests/checks/cursor-shape`).
    private nonisolated static let textCursors: Set<Int> = Set([NSCursor.iBeam, .iBeamCursorForVerticalLayout].map { fingerprint(of: $0.image, hotspot: $0.hotSpot) })
    nonisolated static func showsTextCursor() -> Bool {
        autoreleasepool {
            guard let cursor = NSCursor.currentSystem else { return false }
            return textCursors.contains(fingerprint(of: cursor.image, hotspot: cursor.hotSpot))
        }
    }

    private nonisolated static func fingerprint(of image: NSImage, hotspot: NSPoint) -> Int {
        var hasher = Hasher()
        hasher.combine(hotspot.x); hasher.combine(hotspot.y)
        hasher.combine(image.size.width); hasher.combine(image.size.height)
        let bitmaps = image.representations.compactMap { $0 as? NSBitmapImageRep }
        if let small = bitmaps.min(by: { $0.pixelsWide < $1.pixelsWide }), let bytes = small.bitmapData {
            hasher.combine(bytes: UnsafeRawBufferPointer(start: bytes, count: small.bytesPerRow * small.pixelsHigh))
        } else if let tiff = image.tiffRepresentation {
            hasher.combine(tiff)   // no bitmap representation: fall back to the expensive way
        }
        return hasher.finalize()
    }

    private nonisolated static func png(of rep: NSImageRep) -> Data? {
        if let bitmap = rep as? NSBitmapImageRep { return bitmap.representation(using: .png, properties: [:]) }
        guard let cg = rep.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }
}
