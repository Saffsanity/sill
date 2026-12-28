// Every animation and move of Sill's at the screen's full rate (Noah, 2026-12-23: "Every animation should support up to 120Hz
// yes"; docs/full-rate-plan.md): when the screen is asked (FullRatePolicy), beside what the stream asks (FramePace); the curves
// Sill moves with, each SwiftUI's own and each watched (FullRateAnimation), one drawn by SwiftUI itself in a view that is on no
// screen; and the style round the iPhone Duo's camera (CameraCorner.pace). rules.py reads the app's text beside it.
import AppKit
import SwiftUI

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok  ", name) } else { fails += 1; print("FAIL", name) } }

// MARK: When the screen is asked

do {
    var p = FullRatePolicy()
    check("at rest: nothing asked, nothing drawn", !p.asks(at: 100) && !p.draws(at: 100))
    p.drawn(at: 100)
    check("an animation: asked, and drawn at each refresh", p.asks(at: 100) && p.draws(at: 100))
    check("and still so between two frames, one lost at 30 a second", p.draws(at: 100.08))
    check("no longer drawn a tenth of a second after its last frame", !p.draws(at: 100.11))
    check("asked half a second after it", p.asks(at: 100.49) && !p.asks(at: 100.51))
    p.moved(at: 200)
    check("rows or the pointer moved: asked, and nothing for SwiftUI to draw", p.asks(at: 200.4) && !p.draws(at: 200) && !p.asks(at: 200.51))
    p.touched(by: 1, at: 300)
    check("a finger down: asked for as long as it is, moving or not", p.asks(at: 300) && p.asks(at: 360) && !p.draws(at: 300))
    p.touched(by: 1, at: 361); p.touched(by: -1, at: 362)
    check("one of two lifted: still", p.fingers == 1 && p.asks(at: 400))
    p.touched(by: -1, at: 401)
    check("the last lifted: half a second more, then the screen rests", p.fingers == 0 && p.asks(at: 401.49) && !p.asks(at: 401.51))
    p.touched(by: -1, at: 500)
    check("never fewer than none", p.fingers == 0)
    p.drawn(at: 600); p.drawn(at: 599.9); p.moved(at: 599.8)
    check("times a little out of order never end it sooner", p.draws(at: 600.09) && p.asks(at: 600.49))
}

// MARK: SwiftUI's clock, started again where it was lost

/// Which of the refreshes start the clock again: at each, whether an animation gave its place (`fresh`).
func again(_ fresh: [Bool], moves: Bool = true, _ w: inout ClockWatch) -> [Int] {
    var drawn = 1_000.0
    return fresh.enumerated().filter { i, new in
        if new { drawn += 0.001 }
        return w.refreshed(moves: moves, drawn: drawn)
    }.map(\.offset)
}
func again(_ fresh: [Bool]) -> [Int] { var w = ClockWatch(); return again(fresh, &w) }
do {
    let full = [Bool](repeating: true, count: 54), half = (0..<54).map { $0 % 2 == 0 }
    check("a move at the screen's rate: its clock left alone", again(full).isEmpty)
    let lost = again(half)
    check("one at half of it, as Settings' openings were: started again within an eighth of a second, and once more, then no longer",
          lost.count == ClockWatch.most && lost[0] <= 14 && lost[1] - lost[0] <= 14)
    check("three frames at half, as any move begins, then at the full rate: left alone", again(Array(half.prefix(6)) + full).isEmpty)
    check("a late frame of three refreshes in it, and another: left alone", again(Array(full.prefix(9)) + [false, false] + Array(full.prefix(9)) + [false, false] + full).isEmpty)
    check("lost on its way: started again, and once is enough where it helps", again(Array(full.prefix(20)) + Array(half.prefix(14)) + full).count == 1)
    check("not at once when there is little to go by", (again([Bool](repeating: false, count: 40)).first ?? 0) >= ClockWatch.looks)
    var w = ClockWatch()
    _ = again(half, &w)
    check("nothing animated: all forgotten, so the next move has its own", again([false, false], moves: false, &w).isEmpty && w.again == 0 && again(half, &w).count == ClockWatch.most)
    w = ClockWatch()
    check("nothing animated, however long: never", again([Bool](repeating: false, count: 200), moves: false, &w).isEmpty)
}

// MARK: Beside the stream (#611: the screen follows the stream's rate)

/// What the screen is asked for at each of `seconds`' frames, a stream of `stream` fps moving all the time, on a screen of
/// `screen` Hz: the faster of the two asks, 60 where neither asks. Its times, from 0.
func rates(stream: Int, screen: Int, seconds: Int, _ play: (inout FullRatePolicy, Double) -> Void = { _, _ in }) -> [(t: Double, hz: Int, moves: Bool)] {
    var follows = FramePace.Follow(), policy = FullRatePolicy()
    follows.runs(top: FramePace.ask(stream: stream, screen: screen, phone: true), screen: screen, phone: true)
    return (0..<seconds * stream).map { frame in
        let t = Double(frame) / Double(stream), now = 1_000 + t
        _ = follows.frame(at: now)
        _ = follows.refreshed(at: now)
        play(&policy, t)
        let own = policy.asks(at: now) ? FramePace.full(screen: screen)?.preferred : nil
        return (t, max(follows.ask(at: now)?.preferred ?? (follows.moves ? 0 : 60), own ?? 0), follows.moves)
    }
}
for stream in [30, 60, 80] {
    let r = rates(stream: stream, screen: 120, seconds: 60)
    check("a \(stream) fps stream, its picture moving, nothing of Sill's: the screen at \(stream) throughout", r.dropFirst(4).allSatisfy { $0.moves && $0.hz == stream })
    let m = rates(stream: stream, screen: 120, seconds: 10) { p, t in if t >= 3 && t < 4 { p.drawn(at: 1_000 + t) } }.dropFirst(4)
    check("over it a move of a second: 120 from its first frame to half a second after its last, \(stream) before and after",
          m.allSatisfy { $0.hz == ($0.t >= 3 && $0.t < 4.5 - 1 / Double(stream) - 0.0001 ? 120 : stream) || abs($0.t - 4.5) < 0.05 })
}
check("a 120 fps stream: its own ask, a move or not", rates(stream: 120, screen: 120, seconds: 10) { p, t in if t < 2 { p.drawn(at: 1_000 + t) } }.dropFirst(4).allSatisfy { $0.hz == 120 })
check("a 60 Hz screen: nothing asked, whatever moves", rates(stream: 120, screen: 60, seconds: 10) { p, t in p.drawn(at: 1_000 + t) }.dropFirst(4).allSatisfy { $0.hz == 0 })

// MARK: The curves

/// What a curve declared in FullRateAnimation has inside, or nil where it is not watched.
func inside(_ a: Animation) -> Animation? { (a.base as? Watched)?.animation }
// SwiftUI's own come from names Sill does not declare: each of these is the same curve by another name.
check("ease out is SwiftUI's, watched", inside(.easeOut(duration: 0.35)) == .easeOut)
check("ease in", inside(.easeIn(duration: 0.35)) == .easeIn)
check("ease in and out", inside(.easeInOut(duration: 0.35)) == .easeInOut)
check("linear", inside(.linear(duration: 0.35)) == .linear)
check("each for as long as it says", inside(.easeOut(duration: 0.2)) != .easeOut && inside(.easeIn(duration: 0.2)) != .easeIn
      && inside(.easeInOut(duration: 0.2)) != .easeInOut && inside(.linear(duration: 0.2)) != .linear)
check("the spring", inside(.spring()) == .spring && inside(.spring(duration: 0.35, bounce: 0)) == .smooth(duration: 0.35)
      && inside(.spring(duration: 0.4, bounce: 0.15)) == .smooth(duration: 0.4, extraBounce: 0.15) && inside(.spring(duration: 0.4, bounce: 0.5)) == .bouncy(duration: 0.4, extraBounce: 0.2))
check("the snappy one", inside(.snappy(duration: 0.5)) == .snappy && inside(.snappy(duration: 0.4)) == .smooth(duration: 0.4, extraBounce: 0.15))
// Settings' own: a spring that is over when it looks it.
do {
    let steps = (0...54).map { Settling.share(Double($0) / 54) }       // 0.45 s at 120 a second
    let widest = 951.0      // the pane's way up the Duo's inner screen, points
    check("a settling move goes from its start to its end, all the way and never back", steps.first == 0 && steps.last == 1 && zip(steps, steps.dropFirst()).allSatisfy { $0 < $1 })
    check("and no further, whatever time it is asked for", Settling.share(-1) == 0 && Settling.share(2) == 1)
    check("it stops with less than half a point a refresh to go", (1 - steps[53]) * widest < 0.5)
    check("it is the spring it was, to 4 pt", (0...54).allSatisfy { i in
        let spring = Spring(duration: 0.35, bounce: 0).value(target: 1.0, initialVelocity: 0, time: 0.45 * Double(i) / 54)
        return abs(steps[i] - spring) * widest < 4
    })
    check("watched as the others are, each for as long as it says", inside(.settling(duration: 0.45)) == Animation(Settling(duration: 0.45))
          && inside(.settling(duration: 0.45)) != inside(.settling(duration: 0.35)))
}
check("SwiftUI's clock is kept well over what it asks 120 for", FastClock.travel / FastClock.seconds >= 2 * FastClock.fast && FastClock.fast == 320)
check("watched once", inside(Animation.easeOut(duration: 0.2).watched) == inside(.easeOut(duration: 0.2)))
check("two of the same are the same", Animation.easeOut(duration: 0.2) == .easeOut(duration: 0.2) && Animation.easeOut(duration: 0.2) != .easeOut(duration: 0.3))

// MARK: Drawn by SwiftUI

var woken = 0
Moves.wake = { woken += 1 }

final class Model: ObservableObject { @Published var on = false; @Published var by = false; @Published var held = false }
struct Moving: View {
    @ObservedObject var model: Model
    let drew: (Int, CGFloat) -> Void
    var body: some View {
        ZStack {
            Color.red.frame(width: 20, height: 20).modifier(Slide(x: model.on ? 200 : 0) { drew(0, $0) })
            Color.blue.frame(width: 20, height: 20).modifier(Slide(x: model.by ? 200 : 0) { drew(1, $0) })
                .animation(.easeOut(duration: 0.3), value: model.by)
            Color.green.frame(width: 20, height: 20).modifier(Slide(x: model.held ? 200 : 0) { drew(2, $0) })
                .animation(model.held ? .easeInOut(duration: 0.1).repeatForever(autoreverses: true) : .easeOut(duration: 0.1), value: model.held)
        }
        .frame(width: 300, height: 100)
    }
}
struct Slide: GeometryEffect {
    var x: CGFloat
    let drew: (CGFloat) -> Void
    var animatableData: CGFloat { get { x } set { x = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform { drew(x); return ProjectionTransform(CGAffineTransform(translationX: x, y: 0)) }
}

@MainActor func drawn() {
    let model = Model()
    var seen: [CGFloat] = [], places: [Int: CGFloat] = [:]
    /// When one of the three was last drawn at a new place: its animation was asked for it just before.
    var placed = -Double.infinity
    let host = NSHostingView(rootView: Moving(model: model) { who, x in
        seen.append(x)
        if places.updateValue(x, forKey: who) != x { placed = CACurrentMediaTime() }
    })
    host.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
    // In a window that is never shown: SwiftUI draws in it when it is laid out.
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.contentView = host

    // Judged by the clock and by what SwiftUI drew, never by how many looks there were (until 2026-12-23: a fifth to three
    // fifths of them had to draw). A busy Mac wakes a resting run loop five times a second, not a hundred, while SwiftUI keeps a
    // moving one awake, so there most looks are the move's: CI's runner failed on it (#622), and `taskpolicy -b` on the
    // built check does here.
    /// A look: when, whether SwiftUI was to draw then, and when something was last drawn at a new place.
    typealias Look = (at: Double, draws: Bool, placed: Double)
    /// The run loop, the view laid out up to 100 times a second, a look after each, for `seconds`, or for as long as `more`.
    func run(_ seconds: Double, while more: () -> Bool = { true }) -> [Look] {
        let began = CACurrentMediaTime()
        var looks: [Look] = []
        while CACurrentMediaTime() - began < seconds, more() {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            host.needsLayout = true
            host.layoutSubtreeIfNeeded()
            let now = CACurrentMediaTime()
            looks.append((now, Moves.refreshed(at: now).draws, placed))
        }
        return looks
    }
    /// Until the screen is no longer asked: half a second after the last move; a minute at most, on any Mac.
    func rest() -> [Look] {
        var asks = true
        return run(60) { defer { asks = Moves.refreshed(at: CACurrentMediaTime()).asks }; return asks }
    }
    /// At every look just after a new place SwiftUI was to draw (a look a stall kept waiting says nothing), and at more than one.
    func asked(_ looks: [Look]) -> Bool {
        let moving = looks.filter { $0.at - $0.placed < 0.05 }
        return moving.count > 1 && moving.allSatisfy(\.draws)
    }
    /// And from a fifth of a second after the last of them, at none; the screen let go.
    func over(_ looks: [Look]) -> Bool {
        let rested = looks.filter { $0.at - placed > 0.2 }
        return !rested.isEmpty && rested.allSatisfy { !$0.draws } && !Moves.refreshed(at: CACurrentMediaTime()).asks
    }
    func between() -> Int { Set(seen.filter { $0 > 1 && $0 < 199 }).count }

    _ = rest()
    check("nothing of Sill's moves in a view at rest", run(0.3).allSatisfy { !$0.draws } && !Moves.refreshed(at: CACurrentMediaTime()).asks)

    var before = woken
    withAnimation(.easeOut(duration: 0.3)) { model.on = true }
    check("withAnimation wakes the screen at once, before a frame is drawn", woken == before + 1 && Moves.refreshed(at: CACurrentMediaTime()).draws)
    var looks = rest()
    check("SwiftUI asks its place until it stands still, and no longer", asked(looks) && over(looks))
    check("and it goes all the way, through places between", seen.contains(200) && between() > 5)

    seen = []; before = woken
    model.by = true
    // SwiftUI sees the change at its next frame, which wakes the screen.
    looks = run(60) { woken == before } + rest()
    check(".animation(_:value:) wakes it too, with nothing said where it is written", woken > before && asked(looks) && over(looks) && between() > 5)

    model.held = true
    looks = run(1.2)
    check("one that repeats until it is stopped moves all the while", asked(looks) && looks.contains { $0.placed > looks[0].at + 0.6 })
    model.held = false
    _ = run(0.3)
    looks = rest()
    check("and then rests", over(looks))

    before = woken
    withAnimation(nil) { model.on = false }
    check("a change with no animation wakes nothing", woken == before && run(0.2).allSatisfy { !$0.draws })
    withAnimation { model.on = true }
    check("no curve named: SwiftUI's own, watched", woken > before && asked(rest()))
    var ended = false
    before = woken
    withAnimation(.spring(duration: 0.2, bounce: 0.1)) { model.on = false } completion: { ended = true }
    check("with a completion as well", woken == before + 1 && asked(rest()) && ended)
    // A move of Settings' is over in its time: SwiftUI's spring asked for its place three times as long. Twice its time, for a busy Mac.
    let began = CACurrentMediaTime()
    withAnimation(.settling(duration: 0.5)) { model.on = true }
    looks = run(60) { Moves.refreshed(at: CACurrentMediaTime()).draws }
    check("a settling move is over when it says", CACurrentMediaTime() - began < 1.1 && seen.last == 200)
    _ = rest()
    Moves.moved()
    _ = rest()
    before = woken
    Moves.touched(by: 1)
    check("a finger wakes it", woken == before + 1 && Moves.refreshed(at: CACurrentMediaTime()).asks)
    Moves.touched(by: 0); Moves.touched(by: 0)
    check("once, not at each of its moves", woken == before + 1)
    Thread.sleep(forTimeInterval: 0.6)
    Moves.touched(by: 0)
    check("and again where the screen's link stopped ticking by itself (a fold)", woken == before + 2)
    Moves.touched(by: -1)
}
MainActor.assumeIsolated { drawn() }

// MARK: The style round the camera

typealias Corner = CameraCorner
check("the screen fast for anything else: the style too", Corner.pace(fast: true, since: 0) == .full && Corner.pace(fast: true, since: 99) == .full)
check("and a second after", Corner.pace(fast: false, since: 0) == .full && Corner.pace(fast: false, since: 0.99) == .full)
check("alone, at its resting rate, which lets the screen rest", Corner.pace(fast: false, since: 1) == .rest && Corner.rest.preferred <= 30 && Corner.rest.maximum <= 30)
check("never as slow as shows: under 24 a second", Corner.rest.preferred >= 24 && Corner.rest.minimum <= Corner.rest.preferred && Corner.rest.preferred <= Corner.rest.maximum)

print("full-rate: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
