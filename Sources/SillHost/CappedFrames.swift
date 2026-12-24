import CoreMedia
import CoreVideo
import Foundation

/// A capture's frames on their way to the encoder, held to the stream's rate by `EvenCap`: the one place that does it, for the
/// real capture (WindowCapture) and a test host's (SyntheticCapture and its DisplayFeed). One for each start of a capture.
///
/// The second's stats line counts here: `cap.complete`, the frames taken; `cap.leftOut`, those the cap left out (a newer one
/// took their place); `cap.held`, of those taken, the ones that waited for their slot because nothing newer came; and
/// `cap.gap`, the time between two taken by the display's clock, the second's average and longest in milliseconds ("cap.gap
/// 16.7/16.7": even). A pause of `still` or more is no gap: nothing moved.
///
/// Threading: everything on `queue`, the capture's serial queue: `came` is called on it, and the timer fires on it.
final class CappedFrames: @unchecked Sendable {   // state is confined to `queue`
    static let still = 0.25

    private var cap: EvenCap
    private let give: (CVPixelBuffer, CMTime) -> Void
    /// The newest frame left waiting for its slot, and when it goes out if nothing newer comes (`uptime`). The one buffer kept
    /// of the capture's pool beside the encoder's (its queue is one deeper for it: `buffers`).
    private var held: (buffer: CVPixelBuffer, pts: CMTime, due: Double)?
    /// Made once and moved for each held frame (up to 90 a second); nil where every frame is taken.
    private var timer: DispatchSourceTimer?

    /// `sills`: the display is one of Sill's own, the only ones a slower stream is held on. `give` gets each frame taken, on `queue`.
    init(rate: Int, displayHz: Double?, sills: Bool, queue: DispatchQueue, give: @escaping (CVPixelBuffer, CMTime) -> Void) {
        cap = EvenCap(rate: rate, displayHz: displayHz, sills: sills)
        self.give = give
        guard cap.every > 1 else { return }
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)     // strict: not moved to save power
        timer.schedule(deadline: .distantFuture)
        timer.setEventHandler { [weak self] in self?.due() }
        timer.resume()
        self.timer = timer
    }

    deinit { timer?.cancel() }

    /// The buffers a capture at this rate is given (SCStreamConfiguration.queueDepth): 5, for a wedged encoder may keep one
    /// for good, and one more for the frame held here.
    static func buffers(rate: Int, displayHz: Double?, sills: Bool) -> Int { (StreamRate.every(rate: rate, displayHz: displayHz, sills: sills) ?? 1) > 1 ? 6 : 5 }

    /// A new picture from the capture.
    func came(_ buffer: CVPixelBuffer, _ pts: CMTime) {
        let now = Self.uptime()
        switch cap.came(pts.seconds) {
        case .take(let gap):
            if held != nil {
                held = nil
                timer?.schedule(deadline: .distantFuture)
                Stats.shared.bump("cap.leftOut")
            }
            taken(buffer, pts, gap: gap)
        case .hold(let wait):
            if held != nil { Stats.shared.bump("cap.leftOut") }
            held = (buffer, pts, now + wait)
            timer?.schedule(deadline: .now() + wait, leeway: .microseconds(100))
        }
    }

    /// No frame goes out after this (the capture stopped): called on `queue`.
    func end() {
        held = nil
        timer?.cancel()
        timer = nil
    }

    private func due() {
        // A fire already on its way when a newer frame came: nothing is held, or that one, not due yet.
        guard let frame = held, Self.uptime() >= frame.due - 0.0005 else { return }
        held = nil
        Stats.shared.bump("cap.held")
        taken(frame.buffer, frame.pts, gap: cap.heldGoes())
    }

    private func taken(_ buffer: CVPixelBuffer, _ pts: CMTime, gap: Double?) {
        Stats.shared.bump("cap.complete")
        if let gap, gap >= 0, gap < Self.still { Stats.shared.time("cap.gap", gap) }
        give(buffer, pts)
    }

    private static func uptime() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }
}
