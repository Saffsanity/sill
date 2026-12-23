import QuartzCore
import UIKit

/// The screen's clock beside the picture (docs/frame-pace-plan.md): while the picture or the person's hand moves
/// (FramePace.Motion) it asks the screen for its full rate (FramePace.ask), and it keeps the running second's count of
/// what became of the frames (FramePace.Counts), ticking at each of the screen's refreshes to know which frames a newer
/// one overtook. One per HEVCDisplayView.
///
/// Two things follow from the ask on an iPhone, which iOS holds to 60 Hz for whatever does not ask: the picture is shown
/// at up to 120, each frame at the next of twice as many refreshes; and UIKit hands touches over once a refresh, so a
/// scroll or a drag reaches the Mac 120 times a second instead of 60, and each of its steps sooner.
///
/// It never holds a frame: each goes to its layer the moment it comes, as before, and the clock only hears of it. With
/// nothing to ask and nothing to count there is no display link at all, and at rest it is paused.
///
/// Threads: the display link and `follow` on main (UIKit's own update cycle, which hands the touches over, runs there);
/// `came`, the renderer's reports and `close` on whatever queue they happen, the counts under `lock`. A tick that a busy
/// main thread takes late is laid out over the refreshes it covers (FramePace.Counts.refreshed).
final class FrameClock {
    private let lock = NSLock()
    // Under `lock`:
    private var counts = FramePace.Counts()
    private var motion = FramePace.Motion()
    /// There is a display link for this screen and stream (`follow`), and whether it ticks now.
    private var hasLink = false
    private var ticking = false
    /// When it last ticked, or was last started.
    private var tickedAt = 0.0
    // Main thread:
    private var link: CADisplayLink?
    private var ask: FramePace.Ask?
    private weak var screen: UIScreen?

    deinit { link?.invalidate() }

    /// Each window's clock (HEVCDisplayView.followScreen), for the views over its picture.
    private static let clocks = NSMapTable<UIWindow, FrameClock>.weakToWeakObjects()

    /// How many steps a second a scroll coasts in over the picture in `window` (FramePace.steps). Main thread.
    static func steps(in window: UIWindow?) -> Int { FramePace.steps(window.flatMap { clocks.object(forKey: $0) }?.ask) }

    /// This is the clock of the picture in `window`. Main thread.
    func register(in window: UIWindow?) { if let window { Self.clocks.setObject(self, forKey: window) } }

    #if DEBUG
    /// `-SillScreenAsk 0`: the screen is asked for nothing, as before 2026-12-22 (the frame test's "not asked").
    static let asks = UserDefaults.standard.object(forKey: "SillScreenAsk") == nil || UserDefaults.standard.bool(forKey: "SillScreenAsk")
    #else
    static let asks = true
    #endif

    // MARK: From main

    /// The picture is on `scene`'s screen (nil: on none) and the Mac streams at `stream` frames a second; `counting`:
    /// Stats for Nerds shows. Makes the screen's display link, makes it again for another screen, another ask, or when it
    /// should tick and has not for a second (its display went: an iPhone Duo folded, one screen with two displays), or
    /// lets it go. Called at every change and once a second: nothing happens while nothing changed. Main thread.
    func follow(_ scene: UIWindowScene?, stream: Int?, counting: Bool, asks: Bool = FrameClock.asks) {
        let on = scene?.screen
        let fastest = on.map { StreamClient.screenMaximumFPS($0) } ?? 0
        let ask = asks ? FramePace.ask(stream: stream, screen: fastest) : nil
        // Counting alone never raises a screen's rate: only where the screen has no faster one to raise it to.
        let wanted = on != nil && (ask != nil || (counting && fastest <= FramePace.unasked))
        let now = CACurrentMediaTime()
        lock.lock()
        let stopped = ticking && now - tickedAt > 1 && scene?.activationState != .background
        lock.unlock()
        guard wanted != (link != nil) || (wanted && (on !== screen || ask != self.ask || stopped)) else { return }
        link?.invalidate()
        link = nil
        self.ask = ask
        screen = on
        if wanted, let scene, let on {
            let ticker = Ticker(self)
            if #available(iOS 27.0, *) {
                link = scene.displayLink(target: ticker, selector: #selector(Ticker.tick(_:)))
            } else {
                link = on.displayLink(withTarget: ticker, selector: #selector(Ticker.tick(_:)))
            }
            if let ask {
                link?.preferredFrameRateRange = CAFrameRateRange(minimum: Float(ask.minimum), maximum: Float(ask.maximum), preferred: Float(ask.preferred))
            }
        }
        lock.lock()
        hasLink = link != nil
        ticking = hasLink && motion.moves(at: now)
        tickedAt = now
        let tick = ticking
        lock.unlock()
        link?.isPaused = !tick
        link?.add(to: .main, forMode: .common)
        #if DEBUG
        let asked = ask.map { "asks for \($0.preferred) Hz (\($0.minimum) to \($0.maximum)) while anything moves" } ?? "counts only"
        let of = stream.map { "\($0) fps" } ?? "unknown"
        print("screen clock: \(link == nil ? "off" : asked) (the stream \(of), the screen \(fastest) Hz at most)\(stopped ? "; made again, it had stopped" : "")")
        #endif
    }

    /// The person touched, moved, scrolled or typed: from here on the touches come at the screen's full rate, before the
    /// first frame they cause is back. Main thread.
    func used() {
        guard link != nil else { return }
        lock.lock()
        let now = CACurrentMediaTime()
        motion.input(at: now)
        let starts = !ticking
        if starts { ticking = true; tickedAt = now }
        lock.unlock()
        if starts { link?.isPaused = false }
    }

    // MARK: The frames, from any queue

    /// A frame handed on, at `t` (CACurrentMediaTime): to Sill's own renderer (`own`), else to iOS's layer.
    func came(at t: Double, own: Bool) {
        lock.lock()
        motion.frame(at: t)
        let starts = hasLink && !ticking && motion.moves(at: t)
        if starts { ticking = true; tickedAt = t }
        counts.came(at: t, own: own, clocked: ticking)
        lock.unlock()
        if starts { DispatchQueue.main.async { [weak self] in self?.link?.isPaused = false } }
    }

    /// Sill's renderer: a frame that arrived at `arrived` decoded; replaced by a newer one before it was drawn; on the
    /// screen at `at` (0: never shown).
    func decoded(arrived: Double, at t: Double) { lock.lock(); counts.decoded(arrived: arrived, at: t); lock.unlock() }
    func replaced() { lock.lock(); counts.replaced(); lock.unlock() }
    func presented(arrived: Double, at: Double) { lock.lock(); counts.presented(arrived: arrived, at: at); lock.unlock() }

    /// iOS's own running totals for its video layer (HEVCDisplayView.readLayer), nil where it does not say.
    func layer(_ totals: (frames: Int, dropped: Int)?, at t: Double) {
        lock.lock()
        if let totals { counts.layer(frames: totals.frames, dropped: totals.dropped, at: t) } else { counts.layerSilent() }
        lock.unlock()
    }

    /// The second's end, `elapsed` seconds after the last one: what became of its frames.
    func close(elapsed: Double) -> FramePace.Second {
        lock.lock(); defer { lock.unlock() }
        return counts.close(elapsed: elapsed)
    }

    // MARK: The display link

    /// A refresh began. Main thread.
    private func ticked(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        lock.lock()
        tickedAt = now
        counts.refreshed(at: link.timestamp, next: link.targetTimestamp, asked: ask != nil)
        let moves = motion.moves(at: now)
        if !moves { ticking = false }
        lock.unlock()
        // A frame that comes from here on finds the clock stopped and starts it again (`came`), after this returns.
        if !moves { link.isPaused = true }
    }

    /// The link's target, which it holds: the clock itself goes with its view.
    private final class Ticker: NSObject {
        private weak var clock: FrameClock?
        init(_ clock: FrameClock) { self.clock = clock }
        @objc func tick(_ link: CADisplayLink) {
            guard let clock else { link.invalidate(); return }
            clock.ticked(link)
        }
    }
}
