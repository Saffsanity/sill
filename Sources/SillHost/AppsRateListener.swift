import AppKit
import QuartzCore

/// The rate macOS runs the display links of a display's open apps at, by one of Sill's own there: made before the display's rate changes and asked after
/// it, as an app that was open all along would be (VirtualDesktopSize.appsRate, RateInPlace). A browser or a game draws once a tick of its own, and one
/// whose link kept the old rate draws at it, whatever the display does (Noah's report of 2026-12-22: 30 on a display raised to 120).
///
/// That Sill's link is told what another app's is, is taken from Color, where the two agreed five times of five (docs/steps, 2026-12-25-hdr-in-place on its
/// branch); for the rate nobody has measured it. It runs for the second or so of a change and then ends: nothing ticks at rest. The main actor.
@MainActor
final class AppsRateListener: NSObject {
    private var link: CADisplayLink?
    private var times: [Double] = []

    /// Nil where AppKit does not list the display (a host without NSApplication, a display on its way).
    init?(display: CGDirectDisplayID) {
        guard let screen = VirtualStage.screen(for: display) else { return nil }
        super.init()
        let link = screen.displayLink(target: self, selector: #selector(tick(_:)))
        // As a game or a page that moves asks: every refresh it can have.
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 120, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)           // it keeps its target until `end`
        self.link = link
    }

    /// The rate now, from its last ticks; nil while it does not tick.
    var hz: Double? { VirtualDesktopSize.appsRate(times, now: CACurrentMediaTime()) }

    func end() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        times.append(link.timestamp)
        if times.count > VirtualDesktopSize.rateTicks { times.removeFirst() }
    }
}
