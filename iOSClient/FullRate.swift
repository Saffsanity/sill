import QuartzCore
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Every animation and every move of Sill's at the screen's full rate (Noah, 2026-12-23: "Every animation should support up to
/// 120Hz yes"; docs/full-rate-plan.md). One for each window of Sill's, round everything in it (`runsAtFullRate`, SillApp).
///
/// An iPhone gives 60 refreshes a second to an app that asks for nothing, and SwiftUI asks for nothing: its animations run on a
/// display link of its own whose range is the default one, and there is no public way to say otherwise. So while anything of
/// Sill's moves or a finger is down (`Moves`, which hears it from the animations themselves; FullRatePolicy says for how long)
/// this has a display link that asks for the screen's fastest, and while SwiftUI moves something it has SwiftUI's own clock run
/// at it too (`FastClock`): an animation goes on only at that clock's ticks. (Until 2026-12-24 a number a view reads was changed at
/// each tick instead: SwiftUI drew, and showed every place twice.) At rest there is no link.
///
/// It asks beside the stream's clock (FrameClock), whatever that asks for: of two links' ranges the screen runs at the faster,
/// and the other link ticks at its own. Low Power Mode and heat stay iOS's. A screen of 60 Hz has nothing to ask for and gets no
/// link. Main thread.
@MainActor final class FullRate: ObservableObject {
    /// Whether SwiftUI's own clock is kept fast: while an animation runs. An object of its own: only `ClockView` reads it, so
    /// nothing else is made again, and it once as a move begins and once as it ends.
    final class Clock: ObservableObject {
        @Published fileprivate(set) var runs = false
        /// Which point keeps it so: the next, where SwiftUI fell to half the screen's rate (ClockWatch).
        @Published fileprivate(set) var turn = 0
    }

    let clock = Clock()
    private static let all = NSHashTable<FullRate>.weakObjects()
    private var link: CADisplayLink?
    private weak var window: UIWindow?
    private var watch: TouchWatch?

    init() {
        Self.all.add(self)
        Moves.wake = { MainActor.assumeIsolated { FullRate.all.allObjects.forEach { $0.run() } } }
        Moves.begun = { MainActor.assumeIsolated { FullRate.all.allObjects.forEach { if $0.link != nil { $0.keepFast(true) } } } }
    }

    // MARK: The link

    private func run() {
        stop()      // one that ticked no more: its display went
        guard let scene = window?.windowScene, scene.activationState != .background else { return }
        let fastest = StreamClient.screenMaximumFPS(scene.screen)
        var ask = FramePace.full(screen: fastest)
        #if DEBUG
        if !MoveCount.asks { ask = nil }
        MoveCount.shared.asked = ask?.preferred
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
        link?.add(to: .main, forMode: .common)
        ScreenPace.runs(self, at: ask)
        hasMore = ask != nil
        keepFast(Moves.draws)
    }

    /// The screen has a full rate to ask for, and is asked.
    private var hasMore = false
    private var clockWatch = ClockWatch()

    private func keepFast(_ moves: Bool) {
        var runs = moves && hasMore
        #if DEBUG
        runs = runs && MoveCount.clock
        #endif
        if clock.runs != runs { clock.runs = runs }
    }

    private func stop() {
        guard link != nil else { return }
        link?.invalidate()
        link = nil
        ScreenPace.runs(self, at: nil)
        keepFast(false)
    }

    private func ticked(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let scrolled = scrolls()
        if scrolled { Moves.moved() }
        let (asks, draws, drawn) = Moves.refreshed(at: now)
        var lost = clockWatch.refreshed(moves: draws && clock.runs, drawn: drawn)
        #if DEBUG
        lost = lost && MoveCount.again
        MoveCount.shared.refreshed(at: link.timestamp, draws: draws, scrolled: scrolled, over: !asks, again: lost)
        #endif
        keepFast(draws)
        if lost, clock.runs { clock.turn += 1 }
        if !asks { stop() }
    }

    /// The link's target, which it holds: this itself goes with its window.
    @MainActor private final class Ticker: NSObject {
        private weak var pace: FullRate?
        init(_ pace: FullRate) { self.pace = pace }
        @objc func tick(_ link: CADisplayLink) {
            guard let pace else { link.invalidate(); return }
            pace.ticked(link)
        }
    }

    // MARK: Fingers, and what they scroll

    fileprivate func moved(to window: UIWindow?) {
        guard window !== self.window else { return }
        self.window = window
        watch.map { $0.view?.removeGestureRecognizer($0) }
        watch = nil
        scrollers = []
        guard let window else { stop(); return }
        let new = TouchWatch { [weak self] view in self?.landed(on: view) }
        window.addGestureRecognizer(new)
        watch = new
    }

    /// The scroll views a finger landed on and where each stood at the last refresh: they go on by themselves once it lifts,
    /// as SwiftUI's and UIKit's own do, for longer than a touch holds the rate.
    private var scrollers: [(view: Weak<UIScrollView>, at: CGPoint)] = []
    private struct Weak<T: AnyObject> { weak var it: T? }

    private func landed(on view: UIView?) {
        scrollers.removeAll { $0.view.it == nil }
        var next = view
        while let at = next {
            if let scroll = at as? UIScrollView, !scrollers.contains(where: { $0.view.it === scroll }) {
                scrollers.append((Weak(it: scroll), scroll.contentOffset))
            }
            next = at.superview
        }
    }

    /// Whether one of them moved since the last refresh.
    private func scrolls() -> Bool {
        var moved = false
        for i in scrollers.indices {
            guard let view = scrollers[i].view.it, view.contentOffset != scrollers[i].at else { continue }
            scrollers[i].at = view.contentOffset
            moved = true
        }
        return moved
    }

    /// Hears of every touch in the window and takes none: it never recognizes, so it neither has a touch nor stands in another
    /// recognizer's way (EdgeRecognizers waits for none of these).
    private final class TouchWatch: UIGestureRecognizer, WatchesTouchesOnly {
        private let landed: (UIView?) -> Void
        private var held: Set<ObjectIdentifier> = []

        init(_ landed: @escaping (UIView?) -> Void) {
            self.landed = landed
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            touches.forEach { landed($0.view) }
            #if DEBUG
            touches.forEach { InputOverlayView.landed($0) }
            #endif
            hold(held.union(touches.map(ObjectIdentifier.init)))
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { Moves.touched(by: 0) }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lifted(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lifted(touches) }
        /// The stroke is over, however it ended: no finger is held that UIKit no longer tells of.
        override func reset() {
            super.reset()
            if !held.isEmpty { hold([]) }
        }
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

        private func lifted(_ touches: Set<UITouch>) {
            hold(held.subtracting(touches.map(ObjectIdentifier.init)))
            if held.isEmpty { state = .failed }     // ready for the next stroke
        }
        private func hold(_ now: Set<ObjectIdentifier>) {
            let change = now.count - held.count
            held = now
            Moves.touched(by: change)
        }
    }

    #if DEBUG
    // MARK: For the count (DEBUG)

    /// `-SillSettingsGo`'s `roll`: the longest rows on the screen scrolled down and up for `seconds`, 900 pt a second, as if a
    /// finger had landed on them.
    static func roll(_ seconds: Double) {
        func scrollers(_ view: UIView) -> [UIScrollView] { (view as? UIScrollView).map { [$0] } ?? view.subviews.flatMap(scrollers) }
        func room(_ v: UIScrollView) -> CGFloat { v.contentSize.height + v.adjustedContentInset.bottom + v.adjustedContentInset.top - v.bounds.height }
        guard let pace = all.allObjects.first(where: { $0.window != nil }), let window = pace.window,
              let view = scrollers(window).filter({ room($0) > 40 }).max(by: { room($0) < room($1) }) else {
            print("move frames: nothing scrolls here")
            return
        }
        pace.landed(on: view)
        let began = CACurrentMediaTime(), start = -view.adjustedContentInset.top
        let rows = room(view)
        Timer.scheduledTimer(withTimeInterval: 1 / 240, repeats: true) { timer in
            let past = CACurrentMediaTime() - began
            guard past < seconds else { timer.invalidate(); return }
            let far = CGFloat(past) * 900, there = far.truncatingRemainder(dividingBy: 2 * rows)
            MainActor.assumeIsolated { view.contentOffset.y = start + (there > rows ? 2 * rows - there : there) }
            Moves.moved()
        }
    }
    #endif
}

/// Whether the screen runs at its full rate now, for something of Sill's that moves (FullRate) or for the picture and the hand on
/// it (FrameClock). What moves all the time, the style round the iPhone Duo's camera and the microphone's level, goes along at
/// that rate while it does, and holds it up by itself never. Main thread.
enum ScreenPace {
    /// Posted as `fast` or `full` changes.
    static let changed = Notification.Name("SillScreenPace")
    private(set) static var fast = false
    /// Who runs, and what each asks for.
    private static let running = NSMapTable<AnyObject, Asked>.weakToStrongObjects()
    private final class Asked { let ask: FramePace.Ask; init(_ ask: FramePace.Ask) { self.ask = ask } }
    /// What the screen is asked for now, the fastest of them: 120 under a finger, 80 while a picture of 80 moves. With nothing asked,
    /// the fastest any screen has (a slower one gives its own).
    private(set) static var full = most120
    private static let most120 = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)

    /// `who`'s display link runs and asks the screen for `ask`; nil: it rests, or asks for nothing.
    static func runs(_ who: AnyObject, at ask: FramePace.Ask?) {
        if let ask { running.setObject(Asked(ask), forKey: who) } else { running.removeObject(forKey: who) }
        let most = asks(but: nil).max { $0.preferred < $1.preferred }
        let now = most != nil, before = full.preferred
        full = most.map { CAFrameRateRange(minimum: Float($0.minimum), maximum: Float($0.maximum), preferred: Float($0.preferred)) } ?? most120
        guard now != fast || (now && full.preferred != before) else { return }
        fast = now
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// The most anything but `who` asks for now; nil: nothing does.
    static func most(but who: AnyObject) -> Int? { asks(but: who).map(\.preferred).max() }

    private static func asks(but who: AnyObject?) -> [FramePace.Ask] {
        running.keyEnumerator().allObjects.compactMap { let it = $0 as AnyObject; return it === who ? nil : running.object(forKey: it)?.ask }
    }

    /// What an animation of Core Animation's that never ends asks for: the screen's full rate while that runs anyway, else
    /// `rest`.
    static func range(rest: CAFrameRateRange = .default) -> CAFrameRateRange { fast ? full : rest }
}

extension View {
    /// Everything in here that moves, moves at the screen's full rate (FullRate). Round a window's whole content (SillApp), and
    /// round what a sheet or a hosting controller of Sill's shows where something in it is animated: that is a SwiftUI graph of
    /// its own, with a clock of its own.
    func runsAtFullRate() -> some View { modifier(FullRateRoot()) }
}

private struct FullRateRoot: ViewModifier {
    @StateObject private var pace = FullRate()

    func body(content: Content) -> some View {
        content
            .background(alignment: .topLeading) { ClockView(pace: pace, clock: pace.clock) }
            #if DEBUG
            .overlay(alignment: .bottom) { MoveCountLine().ignoresSafeArea() }
            #endif
    }
}

/// Nothing to see: SwiftUI's clock kept fast while something in this window is animated, and the window itself, for the fingers.
private struct ClockView: View {
    let pace: FullRate
    @ObservedObject var clock: FullRate.Clock

    var body: some View {
        Anchor(pace: pace)
            .frame(width: 0, height: 0)
            .background(alignment: .top) { FastClock(runs: clock.runs, turn: clock.turn) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct Anchor: UIViewRepresentable {
        let pace: FullRate

        func makeUIView(context: Context) -> Place { Place(pace) }
        func updateUIView(_ view: Place, context: Context) {}
    }

    private final class Place: UIView {
        private weak var pace: FullRate?
        init(_ pace: FullRate) {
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
