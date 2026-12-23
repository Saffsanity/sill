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

// MARK: Beside the stream (#611: the screen follows the stream's rate)

/// What the screen is asked for at each of `seconds`' frames, a stream of `stream` fps moving all the time, on a screen of
/// `screen` Hz: the faster of the two asks, 60 where neither asks. Its times, from 0.
func rates(stream: Int, screen: Int, seconds: Int, _ play: (inout FullRatePolicy, Double) -> Void = { _, _ in }) -> [(t: Double, hz: Int, moves: Bool)] {
    var motion = FramePace.Motion(), policy = FullRatePolicy()
    return (0..<seconds * stream).map { frame in
        let t = Double(frame) / Double(stream), now = 1_000 + t
        motion.frame(at: now)
        play(&policy, t)
        let picture = motion.moves(at: now) ? FramePace.ask(stream: stream, screen: screen)?.preferred : nil
        let own = policy.asks(at: now) ? FramePace.ask(stream: screen, screen: screen)?.preferred : nil
        return (t, max(picture ?? 60, own ?? 60), motion.moves(at: now))
    }
}
do {
    let r = rates(stream: 60, screen: 120, seconds: 60)
    check("a 60 fps stream, its picture moving, nothing of Sill's: the screen rests at 60 throughout", r.dropFirst(4).allSatisfy(\.moves) && r.allSatisfy { $0.hz == 60 })
}
check("a 30 fps one too", rates(stream: 30, screen: 120, seconds: 10).allSatisfy { $0.hz == 60 })
do {
    let r = rates(stream: 60, screen: 120, seconds: 10) { p, t in if t >= 3 && t < 4 { p.drawn(at: 1_000 + t) } }
    check("over it a move of a second: 120 from its first frame to half a second after its last, 60 before and after",
          r.allSatisfy { $0.hz == ($0.t >= 3 && $0.t < 4.48 ? 120 : 60) })
}
check("a 120 fps stream: its own ask, a move or not", rates(stream: 120, screen: 120, seconds: 10) { p, t in if t < 2 { p.drawn(at: 1_000 + t) } }.dropFirst(4).allSatisfy { $0.hz == 120 })
check("a 60 Hz screen: 60, whatever moves", rates(stream: 120, screen: 60, seconds: 10) { p, t in p.drawn(at: 1_000 + t) }.allSatisfy { $0.hz == 60 })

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
check("watched once", inside(Animation.easeOut(duration: 0.2).watched) == inside(.easeOut(duration: 0.2)))
check("two of the same are the same", Animation.easeOut(duration: 0.2) == .easeOut(duration: 0.2) && Animation.easeOut(duration: 0.2) != .easeOut(duration: 0.3))

// MARK: Drawn by SwiftUI

var woken = 0
Moves.wake = { woken += 1 }

final class Model: ObservableObject { @Published var on = false; @Published var by = false; @Published var held = false }
struct Moving: View {
    @ObservedObject var model: Model
    let drew: (CGFloat) -> Void
    var body: some View {
        ZStack {
            Color.red.frame(width: 20, height: 20).modifier(Slide(x: model.on ? 200 : 0, drew: drew))
            Color.blue.frame(width: 20, height: 20).modifier(Slide(x: model.by ? 200 : 0, drew: drew))
                .animation(.easeOut(duration: 0.3), value: model.by)
            Color.green.frame(width: 20, height: 20).modifier(Slide(x: model.held ? 200 : 0, drew: drew))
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
    var seen: [CGFloat] = []
    let host = NSHostingView(rootView: Moving(model: model) { seen.append($0) })
    host.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
    // In a window that is never shown: SwiftUI draws in it when it is laid out.
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.contentView = host
    /// `seconds` of the run loop, the view laid out 100 times a second; whether SwiftUI was to draw at each hundredth.
    func run(_ seconds: Double) -> [Bool] {
        let began = CACurrentMediaTime()
        var draws: [Bool] = []
        while CACurrentMediaTime() - began < seconds {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            host.needsLayout = true
            host.layoutSubtreeIfNeeded()
            draws.append(Moves.refreshed(at: CACurrentMediaTime()).draws)
        }
        return draws
    }
    _ = run(0.8)
    check("nothing of Sill's moves in a view at rest", run(0.3).allSatisfy { !$0 } && !Moves.refreshed(at: CACurrentMediaTime()).asks)

    var before = woken
    withAnimation(.easeOut(duration: 0.3)) { model.on = true }
    check("withAnimation wakes the screen at once, before a frame is drawn", woken == before + 1)
    var draws = run(1)
    check("SwiftUI asks its place until it stands still, and no longer", draws.first == true && draws.filter { $0 }.count > draws.count / 5
          && draws.filter { $0 }.count < draws.count * 3 / 5 && draws.last == false && !Moves.refreshed(at: CACurrentMediaTime()).asks)
    check("and it goes all the way, through places between", seen.contains(200) && Set(seen.filter { $0 > 1 && $0 < 199 }).count > 5)

    seen = []; before = woken
    model.by = true
    draws = run(1)
    check(".animation(_:value:) wakes it too, with nothing said where it is written", woken > before && draws.contains(true) && draws.last == false
          && Set(seen.filter { $0 > 1 && $0 < 199 }).count > 5)

    model.held = true
    draws = run(1.2)
    check("one that repeats until it is stopped moves all the while", draws.last == true && draws.dropFirst(5).allSatisfy { $0 })
    model.held = false
    check("and then rests", run(1).last == false)

    before = woken
    withAnimation(nil) { model.on = false }
    check("a change with no animation wakes nothing", woken == before && !run(0.2).contains(true))
    withAnimation { model.on = true }
    check("no curve named: SwiftUI's own, watched", woken > before && run(0.3).contains(true))
    before = woken
    _ = run(1.6)
    var ended = false
    withAnimation(.spring(duration: 0.2, bounce: 0.1)) { model.on = false } completion: { ended = true }
    check("with a completion as well", woken == before + 1 && !run(1.2).allSatisfy { !$0 } && ended)
    Moves.moved()
    _ = run(0.6)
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
