import QuartzCore
import UIKit
import os

/// The screen's clock beside the picture (docs/frame-pace-plan.md): it asks the screen for the rate of the pictures that arrive
/// (FramePace.Follow: 80 for a stream of 80, 30 while a film of 30 plays in it, nothing at rest), for its full rate while the person's
/// hand is at it, and it keeps the running second's count of what became of the frames (FramePace.Counts), ticking at each of the
/// screen's refreshes to know which frames a newer one overtook. One per HEVCDisplayView.
///
/// Two things follow from the ask on an iPhone, which iOS holds to 60 Hz for whatever does not ask: a picture of more than 60 is
/// shown at its own rate; and UIKit hands touches over once a refresh, so a scroll or a drag reaches the Mac 120 times a second
/// instead of 60, and each of its steps sooner.
///
/// It never holds a frame: each goes to its layer the moment it comes, and the clock only hears of it. With Even Motion on
/// (EvenMotion, a switch in Settings, on unless turned off) it also says for which refresh the layer keeps it (`turn`,
/// FramePace.Cushion), by how long this device takes to decode one (`lead`, FramePace.Lead). With nothing to ask and nothing
/// to count there is no display link at all, and at rest it is paused.
///
/// Threads: the display link and `follow` on main (UIKit's own update cycle, which hands the touches over, runs there);
/// `came`, the renderer's reports and `close` on whatever queue they happen, the counts under `lock`. A tick that a busy
/// main thread takes late is laid out over the refreshes it covers (FramePace.Counts.refreshed).
final class FrameClock {
    private let lock = NSLock()
    // Under `lock`:
    private var counts = FramePace.Counts()
    private var follows = FramePace.Follow()
    /// There is a display link for this screen and stream (`follow`), and whether it ticks now.
    private var hasLink = false
    private var ticking = false
    /// When it last ticked, or was last started.
    private var tickedAt = 0.0
    /// The screen's refreshes by the last tick, and the cushion that gives them out.
    private var grid: FramePace.Grid?
    private var cushion = FramePace.Cushion()
    private var pace = FramePace.Lead()
    private var note = FramePace.DecodeNote()
    /// The screen is asked for a rate (`ask`): only then does Even Motion hold anything.
    private var asking = false
    /// The time between two frames of the stream, by the rate the Mac says.
    private var period: Double?
    /// The cushion gave out refreshes in this second, and in the one before.
    private var turned = (now: false, before: false)
    /// When this size's decoding was last timed by a decoder of its own (DecodeTimer); nil: not yet, or the device's warmth changed.
    private var timedAt: Double?
    /// Sill's renderer's frames not on the screen yet: when each arrived, the Mac's stamp, and whether it was held.
    private var underway: [(arrived: Double, stamp: Double, held: Bool)] = []
    // Main thread:
    private var link: CADisplayLink?
    /// What the stream asks of this screen (FramePace.ask), and what the link asks for now (FramePace.Follow.ask).
    private var ask: FramePace.Ask?
    private var asked: FramePace.Ask?
    /// How many steps a second a scroll coasts in over this stream.
    private var coast = FramePace.unasked
    /// Stats for Nerds shows: the link goes on at rest too, to count the refreshes.
    private var counting = false
    private weak var screen: UIScreen?

    private var warmth: NSObjectProtocol?

    init() {
        // Warmer or cooler, the device decodes at another speed: timed again at the next keyframe.
        _ = ProcessInfo.processInfo.thermalState      // read once, or its notification never comes (Apple's rule)
        warmth = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.lock.lock(); self.pace.afresh(sameSize: true); self.timedAt = nil; self.lock.unlock()
        }
    }

    deinit {
        link?.invalidate()
        if let warmth { NotificationCenter.default.removeObserver(warmth) }
    }

    /// Each window's clock (HEVCDisplayView.followScreen), for the views over its picture.
    private static let clocks = NSMapTable<UIWindow, FrameClock>.weakToWeakObjects()

    /// How many steps a second a scroll coasts in over the picture in `window` (FramePace.coast). Main thread.
    static func steps(in window: UIWindow?) -> Int { window.flatMap { clocks.object(forKey: $0) }?.coast ?? FramePace.unasked }

    /// This is the clock of the picture in `window`. Main thread.
    func register(in window: UIWindow?) { if let window { Self.clocks.setObject(self, forKey: window) } }

    #if DEBUG
    /// `-SillScreenAsk 0`: the screen is asked for nothing, as before 2026-12-22 (the frame test's "not asked").
    static let asks = UserDefaults.standard.object(forKey: "SillScreenAsk") == nil || UserDefaults.standard.bool(forKey: "SillScreenAsk")
    #else
    static let asks = true
    #endif

    /// Even Motion's switch as it stands, for every window's picture: read once, then told by the row (`setEven`).
    private static let switchOn = OSAllocatedUnfairLock(initialState: EvenMotion.stored())
    static func setEven(_ on: Bool) { switchOn.withLock { $0 = on } }
    /// This clock's own, whatever the switch says (the frame test, before the first frame).
    var evens: Bool?
    private var even: Bool { evens ?? Self.switchOn.withLock { $0 } }
    /// `-SillEvenLead <ms>`: that lead in place of the measured one, to try others on a device; in every build.
    private static let leadAsked: Double? = {
        let ms = UserDefaults.standard.double(forKey: "SillEvenLead")
        return ms > 0 && ms <= 40 ? ms / 1000 : nil
    }()
    /// This clock's own (the frame test's `leadN`).
    var fixedLead = FrameClock.leadAsked

    /// The screen is asked for a rate of the stream's now: a screen faster than 60 Hz. Main thread.
    var paces: Bool { ask != nil }

    #if DEBUG
    /// The frame test's: this rate asked for in place of the rule's (`askN`).
    var askRate: Int?
    #endif

    // MARK: From main

    /// The picture is on `scene`'s screen (nil: on none) and the Mac streams at `stream` frames a second; `counting`:
    /// Stats for Nerds shows. Makes the screen's display link, makes it again for another screen, another ask, or when it
    /// should tick and has not for a second (its display went: an iPhone Duo folded, one screen with two displays), or
    /// lets it go. Called at every change and once a second: nothing happens while nothing changed. Main thread.
    func follow(_ scene: UIWindowScene?, stream: Int?, counting: Bool, asks: Bool = FrameClock.asks) {
        let on = scene?.screen
        let fastest = on.map { StreamClient.screenMaximumFPS($0) } ?? 0
        let phone = UIDevice.current.userInterfaceIdiom == .phone
        var ask = asks ? FramePace.ask(stream: stream, screen: fastest, phone: phone) : nil
        var itself = true
        #if DEBUG
        if let rate = askRate, ask != nil {
            ask = rate < fastest ? .only(rate) : FramePace.full(screen: fastest)
            itself = false
        }
        #endif
        coast = FramePace.coast(stream: asks ? stream : nil, screen: fastest, phone: phone)
        // Counting alone never raises a screen's rate: only where the screen has no faster one to raise it to.
        let wanted = on != nil && (ask != nil || (counting && fastest <= FramePace.unasked))
        let now = CACurrentMediaTime()
        lock.lock()
        let stopped = ticking && now - tickedAt > 1 && scene?.activationState != .background
        period = stream.flatMap { $0 > 0 ? 1 / Double($0) : nil }
        lock.unlock()
        guard wanted != (link != nil) || (wanted && (on !== screen || ask != self.ask || counting != self.counting || stopped)) else { return }
        link?.invalidate()
        link = nil
        self.ask = ask
        self.counting = counting
        screen = on
        if wanted, let scene, let on {
            let ticker = Ticker(self)
            if #available(iOS 27.0, *) {
                link = scene.displayLink(target: ticker, selector: #selector(Ticker.tick(_:)))
            } else {
                link = on.displayLink(withTarget: ticker, selector: #selector(Ticker.tick(_:)))
            }
        }
        lock.lock()
        hasLink = link != nil
        asking = self.ask != nil
        follows.runs(top: ask, screen: fastest, phone: phone, follows: itself)
        tickedAt = now
        grid = nil              // another screen's, or none: known again at its first tick
        lock.unlock()
        asked = nil
        link?.isPaused = true
        link?.add(to: .main, forMode: .common)
        apply()
        #if DEBUG
        let asked = ask.map { "asks for \($0.preferred) Hz (\($0.minimum) to \($0.maximum)) for this stream, less for fewer frames, the most while the hand moves" } ?? "counts only"
        let of = stream.map { "\($0) fps" } ?? "unknown"
        print("screen clock: \(link == nil ? "off" : asked) (the stream \(of), the screen \(fastest) Hz at most)\(stopped ? "; made again, it had stopped" : "")")
        #endif
    }

    /// The link asks for what the pictures and the hand want now, and stands still where that is nothing. Main thread.
    private func apply() {
        guard let link else { ScreenPace.runs(self, at: nil); return }
        let now = CACurrentMediaTime()
        lock.lock()
        let ask = follows.ask(at: now, watched: counting), runs = follows.moves || ask != nil
        if runs, !ticking { tickedAt = now }
        ticking = runs
        lock.unlock()
        if let ask, ask != asked { link.preferredFrameRateRange = CAFrameRateRange(minimum: Float(ask.minimum), maximum: Float(ask.maximum), preferred: Float(ask.preferred)) }
        asked = ask
        if link.isPaused == runs { link.isPaused = !runs }
        // A film's 24 or 30 is no rate for what of Sill's goes along with the screen (ScreenPace).
        ScreenPace.runs(self, at: ask.flatMap { $0.minimum >= FramePace.unasked ? $0 : nil })
    }

    /// The person touched, moved, scrolled or typed: from here on the screen's full rate, and the touches come at it, before
    /// the first frame they cause is back. Main thread.
    func used() {
        guard link != nil else { return }
        lock.lock()
        let changed = follows.used(at: CACurrentMediaTime())
        lock.unlock()
        if changed { apply() }
    }

    // MARK: The frames, from any queue

    /// A frame handed on, at `t` (CACurrentMediaTime): to Sill's own renderer (`own`), else to iOS's layer.
    /// `stamp`: when the Mac made it; `turn`: what `turn` said of it.
    func came(at t: Double, own: Bool, stamp: Double = .nan, turn: FramePace.Cushion.Turn? = nil) {
        lock.lock()
        let rises = follows.frame(at: t) && hasLink
        if rises, !ticking { ticking = true; tickedAt = t }
        // Counted against the refresh it can be decoded for.
        let ready = t + (pace.decode ?? FramePace.ready)
        counts.came(at: ready, own: own, clocked: ticking && follows.moves && turn == nil)
        if let grid = running(at: t) {
            if own, Self.saysShown {
                underway.append((t, stamp, turn?.held ?? false))      // placed when the screen says when it was shown
                if underway.count > 16 { underway.removeFirst() }
            } else {
                counts.placed(at: turn?.refresh ?? grid.refresh(from: ready), stamp: stamp, interval: grid.interval, period: period,
                              held: turn?.held ?? false, cushioned: turn != nil)
            }
        }
        lock.unlock()
        if rises { DispatchQueue.main.async { [weak self] in self?.apply() } }
    }

    /// With Even Motion on, the refresh the frame that arrived at `t` is for and when to show it; nil, at once: the switch off,
    /// the screen not asked (one of 60 or less), the clock not ticking (a still picture, Sill in the background).
    func turn(at t: Double) -> FramePace.Cushion.Turn? {
        guard even else { return nil }
        lock.lock(); defer { lock.unlock() }
        guard asking, let grid = running(at: t) else { return nil }
        turned.now = true
        return cushion.turn(arrived: t, grid: grid, lead: fixedLead ?? pace.value(interval: grid.interval), period: period)
    }

    /// The screen's refreshes are known at `t`: iOS's layer is then given each frame's time, with which alone it counts one it
    /// never showed (HEVCDisplayView.enqueue).
    func counts(at t: Double) -> Bool { lock.lock(); defer { lock.unlock() }; return running(at: t) != nil }

    // MARK: How long decoding takes (FramePace.Lead)

    #if DEBUG
    /// What was measured, in milliseconds (the frame test).
    var decodeSaid: Double? { lock.lock(); defer { lock.unlock() }; return pace.decode.map { FramePace.Spread.tenth($0 * 1000) } }
    #endif

    /// Another format: another size, so another time.
    func sized() { lock.lock(); pace.afresh(sameSize: false); timedAt = nil; note = .init(); lock.unlock() }

    /// A keyframe came for iOS's layer, which does not say how long it decodes: whether to time it now with a decoder beside
    /// it (DecodeTimer). Once a size, and again half a minute later at the soonest, while Even Motion acts.
    func timesDecoding(at t: Double) -> Bool {
        guard even, fixedLead == nil else { return false }
        lock.lock(); defer { lock.unlock() }
        guard asking, timedAt.map({ t - $0 > 30 }) ?? true else { return false }
        timedAt = t
        return true
    }

    /// DecodeTimer's answer, in seconds, and how long its decoder took to make. The line for the Mac's log, if there is one to say.
    func decodes(in time: Double, made: Double) -> String? {
        lock.lock()
        pace.measured(time)
        let lead = grid.map { pace.value(interval: $0.interval) }
        let line = note.line(decode: time, made: made, lead: lead)
        lock.unlock()
        #if DEBUG
        print("even motion: a frame decodes in \(FramePace.Spread.tenth(time * 1000)) ms" + (lead.map { ", so it comes \(FramePace.Spread.tenth($0 * 1000)) ms before its refresh" } ?? ""))
        #endif
        return line
    }

    /// The refreshes, while they are known: a tick in the last quarter of a second. None at rest, where the link only watches: no
    /// frame waits for a refresh of its. Under `lock`.
    private func running(at t: Double) -> FramePace.Grid? {
        guard ticking, follows.moves, let grid, t - grid.tick < 0.25 else { return nil }
        return grid
    }

    #if targetEnvironment(simulator)
    private static let saysShown = false     // there "presented" is when a frame was drawn (MetalStreamRenderer)
    #else
    private static let saysShown = true
    #endif

    /// Sill's renderer: a frame that arrived at `arrived` decoded; replaced by a newer one before it was drawn; on the
    /// screen at `at` (0: never shown).
    func decoded(arrived: Double, at t: Double) { lock.lock(); counts.decoded(arrived: arrived, at: t); lock.unlock() }
    func replaced() { lock.lock(); counts.replaced(); lock.unlock() }
    func presented(arrived: Double, at: Double) {
        #if DEBUG
        LatencyTest.shared?.presented(arrived: arrived, at: at)     // -SillLatency
        #endif
        lock.lock(); defer { lock.unlock() }
        counts.presented(arrived: arrived, at: at)
        guard let n = underway.firstIndex(where: { $0.arrived == arrived }) else { return }
        let frame = underway[n]
        underway.removeSubrange(...n)
        guard at > 0, let grid else { return }
        counts.placed(at: at, stamp: frame.stamp, interval: grid.interval, period: period, held: frame.held, cushioned: false)
    }

    /// iOS's own running totals for its video layer (HEVCDisplayView.readLayer), nil where it does not say.
    func layer(_ totals: (frames: Int, dropped: Int)?, at t: Double) {
        lock.lock()
        if let totals { counts.layer(frames: totals.frames, dropped: totals.dropped, at: t) } else { counts.layerSilent() }
        lock.unlock()
    }

    /// The second's end, `elapsed` seconds after the last one: what became of its frames, which the lead learns from.
    func close(elapsed: Double) -> FramePace.Second {
        lock.lock(); defer { lock.unlock() }
        var second = counts.close(elapsed: elapsed)
        if second.own {
            if let decode = second.decode { pace.measured(decode.typical / 1000) }
        } else if turned.now, turned.before, let lost = second.dropped {
            pace.second(lost: lost, shared: second.even?.unseen ?? 0)
        }
        if turned.now, let grid { second.lead = FramePace.Spread.tenth((fixedLead ?? pace.value(interval: grid.interval)) * 1000) }
        turned = (false, turned.now)
        return second
    }

    // MARK: The display link

    /// A refresh began. Main thread.
    private func ticked(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        // What this refresh was asked at, by this clock or by what of Sill's moves (FullRate), whichever is more.
        let asked = self.asked.map { max($0.preferred, ScreenPace.most(but: self) ?? 0) }
        lock.lock()
        tickedAt = now
        if link.targetTimestamp > link.timestamp { grid = .init(tick: link.timestamp, interval: link.targetTimestamp - link.timestamp) }
        counts.refreshed(at: link.timestamp, next: link.targetTimestamp, asked: asked, raised: (asked ?? 0) > (ask?.preferred ?? .max))
        let changed = follows.refreshed(at: now), rests = !follows.moves
        lock.unlock()
        // A frame that comes from here on finds the clock at rest and starts it again (`came`), after this returns.
        if changed || rests { apply() }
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
