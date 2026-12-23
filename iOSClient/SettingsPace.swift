import QuartzCore
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
#if DEBUG
import Combine
import os
#endif

/// Settings at the screen's full rate (Noah, 2026-12-23, on his iPhone Duo: "The settings menu looks low frame rate when it
/// appears and is in use to me on duo outer screen and inner screen. It should run at 120Hz for 120Hz displays";
/// docs/settings-pane-plan.md, "At the screen's rate").
///
/// An iPhone gives 60 refreshes a second to an app that asks for nothing, and SwiftUI asks for nothing: its animations run on a
/// display link of its own whose range is the default one, and there is no public way to say otherwise. The stream's clock
/// (FrameClock) asks only while the picture moves, or by its own rule for the stream's rate. So, while Settings moves or the
/// person uses it (`SettingsRate`), this has a display link of its own that asks for the screen's fastest, and while SwiftUI
/// moves something it changes a number a view reads at each tick (`Beat`): SwiftUI then draws at each, and an animation shows
/// where it is at the time of each drawing, whoever asked for it. At rest there is no link.
///
/// It asks beside the stream's clock, whatever that asks for: of two links' ranges the screen runs at the faster, and the other
/// link ticks at its own. A screen of 60 Hz has nothing to ask for and gets no link. One per stream screen. Main thread.
@MainActor final class SettingsPace: ObservableObject {
    /// Changed at each refresh while something moves. An object of its own: only `SettingsBeat` reads it, so nothing else is
    /// made again.
    final class Beat: ObservableObject {
        @Published fileprivate(set) var count = 0
    }

    enum Move: String {
        case open = "opened", close = "closed", page = "page", back = "back", settle = "let go"
        var seconds: Double { self == .close ? SettingsPane.closeSeconds : SettingsPane.openSeconds }
    }

    let beat = Beat()
    private var rate = SettingsRate()
    private var link: CADisplayLink?
    /// The link's last tick, or its making.
    private var tickedAt = 0.0
    private var open = false
    private weak var window: UIWindow?
    private var watch: TouchWatch?

    // MARK: What moves

    /// One of Settings' moves begins now; said just before its `withAnimation`.
    func moves(_ move: Move) {
        #if DEBUG
        rate.moves(at: CACurrentMediaTime(), lasting: move.seconds * SlowMotion.factor)
        SettingsFrames.shared.begin(move.rawValue)
        #else
        rate.moves(at: CACurrentMediaTime(), lasting: move.seconds)
        #endif
        run()
    }

    /// A finger is on the pane, or was a moment ago.
    fileprivate func touched() {
        rate.used(at: CACurrentMediaTime())
        run()
    }

    /// The rows scrolled a step, under a finger or on their own after it (SettingsMark tells it for each row).
    func scrolled() {
        guard open else { return }
        #if DEBUG
        SettingsFrames.shared.scrolled()
        #endif
        touched()
    }

    // MARK: The link

    private func run() {
        let now = CACurrentMediaTime()
        if link != nil {
            // Its display went (an iPhone Duo folded: one screen, two displays): made again.
            guard now - tickedAt > 0.5 else { return }
            stop()
        }
        guard let scene = window?.windowScene else { return }
        let fastest = StreamClient.screenMaximumFPS(scene.screen)
        var ask = FramePace.ask(stream: fastest, screen: fastest)
        #if DEBUG
        if !SettingsFrames.asks { ask = nil }
        SettingsFrames.shared.asked = ask?.preferred
        startTimer()
        #else
        guard ask != nil else { return }
        #endif
        let ticker = Ticker(self)
        if #available(iOS 27.0, *) {
            link = scene.displayLink(target: ticker, selector: #selector(Ticker.tick(_:)))
        } else {
            link = scene.screen.displayLink(withTarget: ticker, selector: #selector(Ticker.tick(_:)))
        }
        if let ask {
            link?.preferredFrameRateRange = CAFrameRateRange(minimum: Float(ask.minimum), maximum: Float(ask.maximum), preferred: Float(ask.preferred))
        }
        tickedAt = now
        link?.add(to: .main, forMode: .common)
    }

    private func stop() {
        link?.invalidate()
        link = nil
        #if DEBUG
        timer?.cancel()
        timer = nil
        SettingsFrames.shared.end()
        #endif
    }

    private func ticked(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        tickedAt = now
        #if DEBUG
        rolls(now)
        SettingsFrames.shared.refreshed(at: link.timestamp, moving: rate.draws(at: now))
        if SettingsFrames.asks, SettingsFrames.timed == 0, rate.draws(at: now) { beat.count &+= 1 }
        #else
        if rate.draws(at: now) { beat.count &+= 1 }
        #endif
        if !rate.asks(at: now) { stop() }
    }

    /// The link's target, which it holds: the pace itself goes with its screen.
    @MainActor private final class Ticker: NSObject {
        private weak var pace: SettingsPace?
        init(_ pace: SettingsPace) { self.pace = pace }
        @objc func tick(_ link: CADisplayLink) {
            guard let pace else { link.invalidate(); return }
            pace.ticked(link)
        }
    }

    // MARK: The screen it is on

    fileprivate func moved(to window: UIWindow?) {
        self.window = window
        watches()
    }

    /// Settings covers the stream screen, or began to leave it. The client is told once it has gone, so nothing under it is
    /// drawn again while it moves.
    fileprivate func covers(_ open: Bool, _ client: StreamClient) {
        self.open = open
        watches()
        #if DEBUG
        SettingsFrames.shared.watch(client, open: open)
        let hides = SettingsFrames.asks, after = SettingsPane.closeSeconds * SettingsRate.settles * SlowMotion.factor
        #else
        let hides = true, after = SettingsPane.closeSeconds * SettingsRate.settles
        #endif
        if open {
            client.underSettings = hides
        } else if client.underSettings {
            DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self, weak client] in
                if self?.open != true { client?.underSettings = false }
            }
        }
    }

    /// The stream screen went, Settings or not (Disconnect).
    fileprivate func gone(_ client: StreamClient) {
        open = false
        watches()
        stop()
        client.underSettings = false
    }

    /// Hears of every touch in the window while Settings is open, and takes none.
    private func watches() {
        if open, let window {
            guard watch?.view !== window else { return }
            watch.map { $0.view?.removeGestureRecognizer($0) }
            let new = TouchWatch { [weak self] in self?.touched() }
            window.addGestureRecognizer(new)
            watch = new
        } else {
            watch.map { $0.view?.removeGestureRecognizer($0) }
            watch = nil
        }
    }

    /// Never recognizes, so it neither takes a touch nor stands in another recognizer's way.
    private final class TouchWatch: UIGestureRecognizer {
        private let used: () -> Void
        init(_ used: @escaping () -> Void) {
            self.used = used
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
        }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { used() }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { used() }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { over(event) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { over(event) }
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
        /// The last finger lifted: ready for the next touch.
        private func over(_ event: UIEvent) {
            used()
            let held = event.touches(for: self)?.contains { $0.phase != .ended && $0.phase != .cancelled } ?? false
            if !held { state = .failed }
        }
    }

    #if DEBUG
    // MARK: For the count (DEBUG)

    private var rolling: (from: Double, until: Double, view: UIScrollView, start: CGFloat)?
    private var timer: DispatchSourceTimer?

    /// `-SillSettingsGo`'s `roll`: the longest rows on the screen scrolled down and up for `seconds`, 900 pt a second.
    func roll(_ seconds: Double) {
        func scrollers(_ view: UIView) -> [UIScrollView] { (view as? UIScrollView).map { [$0] } ?? view.subviews.flatMap(scrollers) }
        func room(_ v: UIScrollView) -> CGFloat { v.contentSize.height + v.adjustedContentInset.bottom + v.adjustedContentInset.top - v.bounds.height }
        guard let window, let view = scrollers(window).filter({ room($0) > 40 }).max(by: { room($0) < room($1) }) else {
            print("settings frames: nothing scrolls here")
            return
        }
        let now = CACurrentMediaTime()
        rolling = (now, now + seconds, view, -view.adjustedContentInset.top)
        touched()
    }

    private func rolls(_ now: Double) {
        guard let r = rolling else { return }
        guard now < r.until else { rolling = nil; return }
        let room = r.view.contentSize.height + r.view.adjustedContentInset.bottom + r.view.adjustedContentInset.top - r.view.bounds.height
        let far = CGFloat(now - r.from) * 900, there = far.truncatingRemainder(dividingBy: 2 * room)
        r.view.contentOffset.y = r.start + (there > room ? 2 * room - there : there)
        rate.used(at: now)
    }

    /// `-SillSettingsBeat N`: the beat N times a second whatever the screen, so a simulator's 60 Hz shows whether SwiftUI
    /// draws at each.
    private func startTimer() {
        guard SettingsFrames.timed > 0, timer == nil else { return }
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        t.schedule(deadline: .now(), repeating: 1 / Double(SettingsFrames.timed), leeway: .nanoseconds(0))
        t.setEventHandler { [weak self] in
            MainActor.assumeIsolated { if let self, self.rate.draws(at: CACurrentMediaTime()) { self.beat.count &+= 1 } }
        }
        t.resume()
        timer = t
    }
    #endif
}

/// What StreamScreen gives Settings' pace: the beat's view in its own SwiftUI graph, its window, and when Settings covers it.
struct SettingsPaced: ViewModifier {
    let pace: SettingsPace
    let client: StreamClient
    let open: Bool

    func body(content: Content) -> some View {
        content
            .background(alignment: .topLeading) { SettingsBeat(pace: pace, beat: pace.beat) }
            .onChange(of: open, initial: true) { _, open in pace.covers(open, client) }
            .onDisappear { pace.gone(client) }
    }
}

/// Nothing to see: read anew at each beat, which has SwiftUI draw its screen, whatever moves on it, at that refresh.
private struct SettingsBeat: View {
    let pace: SettingsPace
    @ObservedObject var beat: SettingsPace.Beat

    var body: some View {
        Anchor(pace: pace, count: beat.count)
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct Anchor: UIViewRepresentable {
        let pace: SettingsPace
        /// In it, so each beat is a change.
        let count: Int

        func makeUIView(context: Context) -> Place { Place(pace) }
        func updateUIView(_ view: Place, context: Context) {}
    }

    private final class Place: UIView {
        private weak var pace: SettingsPace?
        init(_ pace: SettingsPace) {
            self.pace = pace
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }
        required init?(coder: NSCoder) { fatalError("not used") }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            pace?.moved(to: window)
        }
    }
}

#if DEBUG
/// DEBUG: how many frames a second Settings itself draws while it opens, closes, changes pages and scrolls. Each move's line is
/// on the console, and the four latest at the pane's foot (`SettingsFramesLine`) with `-SillSettingsFrames 1`, or on a device
/// while Stats for Nerds is on.
///
/// A frame is a refresh of the screen before which something in Settings changed its place. On a simulator the screen is the
/// Mac's window at 60: there the numbers that count are Sill's own work for a frame and, with `-SillSettingsBeat 120`, the
/// `places` a second; the rate itself only a device says.
/// * `-SillSettingsRate 0`: nothing asked and nothing told, as before 2026-12-23, to compare.
/// * `-SillSettingsNoise 1`: a window's picture comes every quarter second, as while a Mac streams.
final class SettingsFrames: ObservableObject {
    static let shared = SettingsFrames()
    static let asks = UserDefaults.standard.object(forKey: "SillSettingsRate") == nil || UserDefaults.standard.bool(forKey: "SillSettingsRate")
    static let timed = UserDefaults.standard.integer(forKey: "SillSettingsBeat")
    static let shown = UserDefaults.standard.bool(forKey: "SillSettingsFrames")

    /// The pane's line: the latest of each move, "opened 120 · page 119 · scrolled 118 a second".
    @Published private(set) var said = ""
    var asked: Int?

    /// Where Settings last stood, from SwiftUI's drawing, on any thread.
    private struct Drawn { var x: CGFloat = .nan; var y: CGFloat = .nan; var changed = false; var places = 0 }
    private let drawn = OSAllocatedUnfairLock(initialState: Drawn())

    private struct Run {
        let name: String
        let began: Double
        var first: Double?
        var last: Double?
        var frames = 0          // steps of `spans`
        var spans = 0.0         // seconds between one frame and the next, the hand's rests left out
        var longest = 0.0
        var work: [Double] = []
        var publishes = 0
        var refreshes = 0
        var since: Double?
        var until: Double?
    }
    private var run: Run?
    private var order: [String] = []
    private var latest: [String: Int] = [:]
    private var subscription: AnyCancellable?
    private var noise: Timer?

    func drew(x: CGFloat, y: CGFloat) {
        drawn.withLock {
            guard $0.x != x || $0.y != y else { return }
            $0.x = x; $0.y = y; $0.changed = true; $0.places += 1
        }
    }

    func scrolled() {
        if run == nil { begin("scrolled") }
        guard run?.name == "scrolled" else { return }
        drawn.withLock { $0.changed = true }
    }

    func begin(_ name: String) {
        end()
        drawn.withLock { $0.changed = false; $0.places = 0 }
        run = Run(name: name, began: CACurrentMediaTime())
    }

    /// The screen refreshed: what changed since the last one is a frame.
    func refreshed(at t: Double, moving: Bool) {
        guard run != nil else { return }
        if run!.name != "scrolled", !moving { end(); return }
        let changed = drawn.withLock { d -> Bool in defer { d.changed = false }; return d.changed }
        run!.refreshes += 1
        if run!.since == nil { run!.since = t }
        run!.until = t
        if changed {
            if let last = run!.last {
                // A finger that rests, or the moment between two flicks, is no late frame.
                if run!.name != "scrolled" || t - last < 0.1 {
                    run!.frames += 1; run!.spans += t - last; run!.longest = max(run!.longest, t - last)
                }
            } else {
                run!.first = t
            }
            run!.last = t
        }
        // Sill's own work for this refresh, from its tick to the end of the main thread's turn, Core Animation's commit in it.
        let began = CACurrentMediaTime()
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 3_000_000) { [weak self] _, _ in
            self?.run?.work.append(CACurrentMediaTime() - began)
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    func end() {
        guard let r = run else { return }
        run = nil
        guard let first = r.first, let last = r.last, r.frames > 4, r.spans > 0 else { return }
        let rate = Int((Double(r.frames) / r.spans).rounded())
        let screen = r.refreshes > 1 ? Int((Double(r.refreshes - 1) / max((r.until ?? 0) - (r.since ?? 0), 0.001)).rounded()) : 0
        let places = drawn.withLock { $0.places }
        let work = r.work.sorted()
        func ms(_ s: Double) -> String { String(format: "%.1f", s * 1000) }
        var line = "settings frames: \(r.name): \(r.frames + 1) frames, \(rate) a second, the longest \(ms(r.longest)) ms; the screen \(screen) Hz"
        line += asked.map { ", asked for \($0)" } ?? ", not asked"
        if let typical = work.isEmpty ? nil : work[work.count / 2], let worst = work.last {
            line += "; Sill's work for one \(ms(typical)) ms (worst \(ms(worst)))"
        }
        if r.name != "scrolled" {
            line += "; the first \(ms(first - r.began)) ms after the tap; \(places) places, \(Int((Double(places) / max(last - r.began, 0.001)).rounded())) a second"
        }
        line += "; the client published \(r.publishes) times"
        print(line)
        order.removeAll { $0 == r.name }
        order.append(r.name)
        latest[r.name] = rate
        said = order.suffix(4).map { "\($0) \(latest[$0] ?? 0)" }.joined(separator: " · ") + " a second"
    }

    /// Counts what the client publishes while Settings shows; and the noise.
    func watch(_ client: StreamClient, open: Bool) {
        subscription = open ? client.objectWillChange.sink { [weak self] in self?.run?.publishes += 1 } : nil
        noise?.invalidate()
        noise = nil
        guard open, UserDefaults.standard.bool(forKey: "SillSettingsNoise") else { return }
        noise = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak client] _ in
            guard let client, let (id, image) = client.thumbnails.first else { return }
            client.showThumbnail(image, of: id)
        }
    }
}

/// SettingsFrames' line, at the pane's foot in the home indicator's room.
struct SettingsFramesLine: View {
    @ObservedObject private var frames = SettingsFrames.shared
    @AppStorage(StatsForNerds.key) private var stats = StatsForNerds.defaultOn

    var body: some View {
        if !frames.said.isEmpty, SettingsFrames.shown || (stats && UserDefaults.standard.string(forKey: "SillLayout") == nil) {
            Text(verbatim: frames.said)
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color.orange)
                .padding(.bottom, 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
#endif
