import QuartzCore
import UIKit

/// The screen's clock beside the picture (docs/frame-pace-plan.md): while the picture moves it asks the screen for its
/// full rate (FramePace.ask) and ticks at each of its refreshes, and it keeps the running second's count of what became
/// of the frames (FramePace.Counts). One per HEVCDisplayView.
///
/// It never holds a frame: each goes to its layer the moment it comes, as before, and the clock only hears of it. With
/// nothing to ask and nothing to count there is no display link at all, and a still picture pauses it (`FramePace.linger`),
/// so the screen rests.
///
/// Threads: `follow` on main; `came`, the renderer's reports and `close` on whatever queue they happen (the counts are
/// under `lock`); the display link on a thread of its own (`LinkThread`), so a busy main thread neither delays its ticks
/// nor is woken 120 times a second.
final class FrameClock {
    private let lock = NSLock()
    // Under `lock`:
    private var counts = FramePace.Counts()
    private var lastFrame: Double?
    /// There is a display link for this screen and stream (`follow`), and whether it ticks now.
    private var hasLink = false
    private var ticking = false
    /// What the screen is asked for while it ticks; nil: nothing, it only counts.
    private var ask: FramePace.Ask?
    // Main thread: what the display link was made for.
    private weak var screen: UIScreen?
    private var made = false
    private var madeAsk: FramePace.Ask?
    // On LinkThread only.
    private var link: CADisplayLink?

    deinit {
        // The link holds its ticker, never this object; it goes with it.
        if let link { LinkThread.shared.perform { link.invalidate() } }
    }

    #if DEBUG
    /// `-SillScreenAsk 0`: the screen is asked for nothing, as before 2026-12-22 (the frame test's "not asked").
    static let asks = UserDefaults.standard.object(forKey: "SillScreenAsk") == nil || UserDefaults.standard.bool(forKey: "SillScreenAsk")
    #else
    static let asks = true
    #endif

    // MARK: From main

    /// The picture is on `scene`'s screen (nil: on none) and the Mac streams at `stream` frames a second; `counting`:
    /// Stats for Nerds shows. Makes the screen's display link, makes it again for another screen or another ask, or lets
    /// it go. Called at every change and once a second: nothing happens while nothing changed. Main thread.
    func follow(_ scene: UIWindowScene?, stream: Int?, counting: Bool, asks: Bool = FrameClock.asks) {
        let on = scene?.screen
        let fastest = on.map { StreamClient.screenMaximumFPS($0) } ?? 0
        let ask = asks ? FramePace.ask(stream: stream, screen: fastest) : nil
        // Counting alone never raises a screen's rate: only where the screen has no faster one to raise it to.
        let wanted = on != nil && (ask != nil || (counting && fastest <= FramePace.unasked))
        guard wanted != made || (wanted && (on !== screen || ask != madeAsk)) else { return }
        made = wanted
        screen = on
        madeAsk = ask
        var next: CADisplayLink?
        if wanted, let scene, let on {
            let ticker = Ticker(self)
            if #available(iOS 27.0, *) {
                next = scene.displayLink(target: ticker, selector: #selector(Ticker.tick(_:)))
            } else {
                next = on.displayLink(withTarget: ticker, selector: #selector(Ticker.tick(_:)))
            }
            if let ask {
                next?.preferredFrameRateRange = CAFrameRateRange(minimum: Float(ask.minimum), maximum: Float(ask.maximum), preferred: Float(ask.preferred))
            }
        }
        lock.lock()
        hasLink = next != nil
        self.ask = next == nil ? nil : ask
        ticking = hasLink && FramePace.moves(lastFrame: lastFrame, now: CACurrentMediaTime())
        let tick = ticking
        lock.unlock()
        LinkThread.shared.perform { [weak self] in
            guard let self else { next?.invalidate(); return }
            self.link?.invalidate()
            self.link = next
            next?.isPaused = !tick
            next?.add(to: .current, forMode: .common)
        }
        #if DEBUG
        print("screen clock: " + (next == nil ? "off" : ask.map { "asks for \($0.preferred) Hz (\($0.minimum) to \($0.maximum)) while the picture moves" } ?? "counts only")
              + " (the stream \(stream.map { "\($0) fps" } ?? "unknown"), the screen \(fastest) Hz at most)")
        #endif
    }

    // MARK: The frames, from any queue

    /// A frame handed on, at `t` (CACurrentMediaTime): to Sill's own renderer (`own`), else to iOS's layer.
    func came(at t: Double, own: Bool) {
        lock.lock()
        lastFrame = t
        let starts = hasLink && !ticking
        if starts { ticking = true }
        counts.came(at: t, own: own, clocked: ticking)
        lock.unlock()
        if starts { LinkThread.shared.perform { [weak self] in self?.link?.isPaused = false } }
    }

    /// Sill's renderer: a frame that arrived at `arrived` decoded; replaced by a newer one before it was drawn; on the
    /// screen at `at` (0: never shown).
    func decoded(arrived: Double, at t: Double) { lock.lock(); counts.decoded(arrived: arrived, at: t); lock.unlock() }
    func replaced() { lock.lock(); counts.replaced(); lock.unlock() }
    func presented(arrived: Double, at: Double) { lock.lock(); counts.presented(arrived: arrived, at: at); lock.unlock() }

    /// iOS's own running totals for its video layer (HEVCDisplayView.loadShownFrames), nil where it does not say.
    func layer(_ totals: (frames: Int, dropped: Int)?, at t: Double) {
        lock.lock()
        if let totals { counts.layer(frames: totals.frames, dropped: totals.dropped, at: t) } else { counts.layerSilent() }
        lock.unlock()
    }

    /// The second's end, `elapsed` seconds after the last one: what became of its frames.
    func close(elapsed: Double) -> FramePace.Second {
        lock.lock(); defer { lock.unlock() }
        return counts.close(elapsed: elapsed, asks: ask != nil)
    }

    // MARK: The display link

    /// A refresh began. On LinkThread.
    fileprivate func ticked(_ link: CADisplayLink) {
        lock.lock()
        counts.refreshed(at: link.timestamp, next: link.targetTimestamp)
        let moves = FramePace.moves(lastFrame: lastFrame, now: CACurrentMediaTime())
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

/// The thread every screen clock's display link runs on: a run loop that sleeps until a link ticks or `perform` wakes
/// it. Made at the first link, kept for the app's life.
private final class LinkThread {
    static let shared = LinkThread()
    private var loop: CFRunLoop!

    private init() {
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [self] in
            loop = CFRunLoopGetCurrent()
            RunLoop.current.add(NSMachPort(), forMode: .common)     // so the loop has something to wait on with no link
            ready.signal()
            while true { autoreleasepool { _ = RunLoop.current.run(mode: .default, before: .distantFuture) } }
        }
        thread.name = "sill.screen"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
    }

    func perform(_ work: @escaping () -> Void) {
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue, work)
        CFRunLoopWakeUp(loop)
    }
}
