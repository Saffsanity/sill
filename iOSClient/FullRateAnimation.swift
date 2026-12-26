import QuartzCore
import SwiftUI
import os

// Every animation of Sill's, watched (docs/full-rate-plan.md). SwiftUI has no public way to say how fast its animations should
// run, nor whether one runs; but it asks an animation of the app's own (`CustomAnimation`) for its place at every frame. So the
// curves Sill moves with are declared here under SwiftUI's own names: a name declared in the app is the one the app's code gets,
// so each `.easeOut(duration:)` and `.spring(duration:bounce:)` anywhere in Sill, in a `withAnimation`, an `.animation(_:value:)`
// or a phase, is SwiftUI's own curve inside a `Watched`, which says "something moves" each time it is asked for a place
// (`Moves`). Nothing is written where an animation is used, and one added tomorrow is watched too.
//
// Another of SwiftUI's curves is not watched until it has its line here: Tests/checks/full-rate fails on it, and says so.
// The check compiles this file on the Mac and compares each curve with SwiftUI's.

extension Animation {
    static func linear(duration: TimeInterval) -> Animation { Animation.timingCurve(.linear, duration: duration).watched }
    static func easeIn(duration: TimeInterval) -> Animation { Animation.timingCurve(.easeIn, duration: duration).watched }
    static func easeOut(duration: TimeInterval) -> Animation { Animation.timingCurve(.easeOut, duration: duration).watched }
    static func easeInOut(duration: TimeInterval) -> Animation { Animation.timingCurve(.easeInOut, duration: duration).watched }
    static func spring(duration: TimeInterval = 0.5, bounce: Double = 0, blendDuration: Double = 0) -> Animation {
        Animation.spring(Spring(duration: duration, bounce: bounce), blendDuration: blendDuration).watched
    }

    static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation { Animation.spring(.snappy(duration: duration, extraBounce: extraBounce)).watched }

    /// A spring's move with no bounce that is over when the eye sees it at rest (`Settling`): Settings' pane and its pages.
    static func settling(duration: TimeInterval) -> Animation { Animation(Settling(duration: duration)).watched }

    /// This animation, saying at each frame that it moves.
    var watched: Animation { base is Watched ? self : Animation(Watched(self)) }
}

/// As SwiftUI's, and the screen asked at once, a frame before the animation is first drawn; its curve watched, whichever it is.
func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result {
    let animation = animation?.watched
    Moves.begins(animation)
    return try SwiftUI.withAnimation(animation, body)
}

func withAnimation<Result>(_ animation: Animation? = .default, completionCriteria: AnimationCompletionCriteria = .logicallyComplete,
                           _ body: () throws -> Result, completion: @escaping () -> Void) rethrows -> Result {
    let animation = animation?.watched
    Moves.begins(animation)
    return try SwiftUI.withAnimation(animation, completionCriteria: completionCriteria, body, completion: completion)
}

/// One of SwiftUI's animations, unchanged, that says so whenever SwiftUI asks where it is.
struct Watched: CustomAnimation {
    let animation: Animation
    #if DEBUG
    /// Where in Sill it was made, for the count (MoveCount): a return address, taken only while it counts.
    let site: UInt
    #endif

    init(_ animation: Animation) {
        self.animation = animation
        #if DEBUG
        site = Moves.names ? Moves.caller() : 0
        #endif
    }

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        #if DEBUG
        Moves.drew(site, time)
        #else
        Moves.drew()
        #endif
        return animation.animate(value: value, time: time, context: &context)
    }

    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        animation.velocity(value: value, time: time, context: context)
    }

    /// A spring takes over from a spring under way with its speed: SwiftUI compares the two, so it is shown what is inside.
    func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        animation.shouldMerge(previous: (previous.base as? Watched)?.animation ?? previous, value: value, time: time, context: &context)
    }

    static func == (a: Watched, b: Watched) -> Bool { a.animation == b.animation }
    func hash(into hasher: inout Hasher) { hasher.combine(animation) }
}

/// The path of a spring that does not bounce, whole in `duration`. SwiftUI's own goes on creeping by less than a pixel, for three
/// times as long as it says over a screen's height (1.1 s of a "0.35 s" one on Noah's iPhone Duo, 2026-12-24), and until it is
/// over a view that leaves is still there. This is that spring to where it has 0.3 % of its way left, those spread over all of it:
/// at 0.45 s the one it took over from (0.35 s), nowhere more than 4 pt off it, and it stops at less than half a point a refresh.
struct Settling: CustomAnimation {
    /// The spring's own seconds in `duration` (its frequency times them).
    static let turns = 8.0
    let duration: TimeInterval

    /// How much of the way is behind it at `part` of its time, 0…1.
    static func share(_ part: Double) -> Double {
        func way(_ t: Double) -> Double { 1 - (1 + t) * exp(-t) }
        return way(min(max(part, 0), 1) * turns) / way(turns)
    }

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        time < duration ? value.scaled(by: Self.share(time / duration)) : nil
    }
}

/// SwiftUI's own clock at the screen's full rate for as long as this `runs`; nothing to see, and nothing at rest.
///
/// SwiftUI moves an animation on only at the ticks of a display link of its own, whatever else has it draw, and asks that link for
/// more than an iPhone's 60 a second for one thing alone: a view on its way to another place in the layout, at 320 pt a second or
/// more. What is moved as it is drawn (Settings' pane and pages, a fade, a scale) never is one, and ran at 58 beside a screen at
/// 120 (Noah's iPhone Duo, 2026-12-24; docs/full-rate-plan.md, "Why 58"). So while anything of Sill's is animated a point of colour
/// off the screen goes along at 1,000 pt a second, and everything animated beside it gets the rate. Not watched, or it would keep
/// itself going.
struct FastClock: View {
    /// What SwiftUI asks 120 for, points a second (80 for half of it); read in SwiftUI itself, iOS 27.1.
    static let fast = 320.0
    static let travel = 4_000.0, seconds = 4.0
    let runs: Bool
    /// Another number, another point: the one before was lost on its way (ClockWatch).
    var turn = 0

    var body: some View {
        if runs { Runner().id(turn).transition(.identity) }
    }

    /// The point's own, not watched.
    private static var curve: Animation {
        let plain = Animation.timingCurve(.linear, duration: seconds).repeatForever(autoreverses: false)
        #if DEBUG
        return Moves.names ? Animation(Counted(animation: plain)) : plain
        #else
        return plain
        #endif
    }

    #if DEBUG
    /// It says when it is asked for its place, so the count can tell a point that was lost.
    private struct Counted: CustomAnimation {
        let animation: Animation
        func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
            Moves.pointed()
            return animation.animate(value: value, time: time, context: &context)
        }
    }
    #endif

    private struct Runner: View {
        @State private var there = false
        var body: some View {
            Color.black
                .frame(width: 1, height: 1)
                // In the layout: an offset or an effect asks for nothing.
                .padding(.top, there ? FastClock.travel : 0)
                .frame(width: 0, height: 0, alignment: .top)
                .padding(.top, -2 * FastClock.travel)      // above the screen all the way
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onAppear {
                    SwiftUI.withAnimation(FastClock.curve) { there = true }
                }
        }
    }
}

/// What of Sill's moves now, told from any thread, and whether the screen is asked for its full rate for it (FullRatePolicy).
/// FullRate's display links read it at each refresh; the first move after a rest wakes them.
enum Moves {
    private struct State {
        var policy = FullRatePolicy()
        /// The links run, or are about to.
        var asking = false
        /// Their last tick, or the last time they were woken: links that stopped by themselves (an iPhone Duo folded: one
        /// screen, two displays) are woken again.
        var tickedAt = -Double.infinity
        #if DEBUG
        var drawn = Drawn()
        #endif
    }
    private static let state = OSAllocatedUnfairLock(initialState: State())
    /// FullRate's: makes the links. Called on main, at once from there, except while SwiftUI draws. Set once at launch.
    nonisolated(unsafe) static var wake: () -> Void = {}
    /// FullRate's: SwiftUI's clock fast from the frame the animation begins in, where the links ran already (a finger had just
    /// lifted). On main. Set once at launch.
    nonisolated(unsafe) static var begun: () -> Void = {}

    /// An animation begins (nil: a change with none).
    static func begins(_ animation: Animation?) {
        guard let animation else { return }
        #if DEBUG
        let site = (animation.base as? Watched)?.site ?? 0
        state.withLock { $0.drawn.begins(site) }
        #endif
        tell(atOnce: true) { $0.drawn(at: $1) }
        if Thread.isMainThread { begun() }
    }

    #if DEBUG
    fileprivate static func drew(_ site: UInt, _ time: Double) {
        state.withLock { $0.drawn.drew(site, time) }
        tell(atOnce: false) { $0.drawn(at: $1) }
    }
    #else
    fileprivate static func drew() { tell(atOnce: false) { $0.drawn(at: $1) } }
    #endif

    /// Something of Sill's moved that no animation moves: rows, the pointer.
    static func moved() { tell(atOnce: true) { $0.moved(at: $1) } }
    /// Fingers came down (`by` above 0), moved (0) or left.
    static func touched(by change: Int) { tell(atOnce: true) { $0.touched(by: change, at: $1) } }

    private static func tell(atOnce: Bool, _ change: @Sendable (inout FullRatePolicy, Double) -> Void) {
        let now = CACurrentMediaTime()
        let sleeps = state.withLock { s -> Bool in
            change(&s.policy, now)
            guard !s.asking || now - s.tickedAt > 0.5 else { return false }
            s.asking = true
            s.tickedAt = now
            return true
        }
        guard sleeps else { return }
        if atOnce, Thread.isMainThread { wake() } else { DispatchQueue.main.async { wake() } }
    }

    /// At a refresh: whether the screen is still asked, whether SwiftUI draws at it, and when an animation last gave its place.
    /// Once it is not asked, the next move wakes.
    static func refreshed(at now: Double) -> (asks: Bool, draws: Bool, drawn: Double) {
        state.withLock { s in
            s.tickedAt = now
            s.asking = s.policy.asks(at: now)
            return (s.asking, s.policy.draws(at: now), s.policy.drawnAt)
        }
    }

    /// Something of Sill's is animated now.
    static var draws: Bool { state.withLock { $0.policy.draws(at: CACurrentMediaTime()) } }

    #if DEBUG
    // MARK: For the count (DEBUG)

    /// What was drawn since the count last looked.
    struct Drawn {
        /// The site of the animation that began last, with when.
        var began: (site: UInt, at: Double)?
        /// The sites drawn since, in the order they first were.
        var sites: [UInt] = []
        /// The places one animation was asked for (the first drawn since `began`), whoever had SwiftUI draw.
        var places = 0
        /// Seconds between two of those places by SwiftUI's own time, since the count last looked: 8.3 ms where it runs at 120.
        var steps: [Double] = []
        /// Places given on SwiftUI's own thread, not on main.
        var aside = 0
        /// The clock's point went along since the count last looked.
        var pointed = false
        private var last = (site: UInt.max, time: -1.0)

        mutating func begins(_ site: UInt) { began = (site, CACurrentMediaTime()); places = 0; aside = 0; steps = []; last = (.max, -1) }
        mutating func drew(_ site: UInt, _ time: Double) {
            if !sites.contains(site) { sites.append(site) }
            if last.site == .max { last.site = site }
            guard last.site == site, last.time != time else { return }
            if last.time >= 0, time > last.time { steps.append(time - last.time) }
            last.time = time
            places += 1
            if !Thread.isMainThread { aside += 1 }
        }
    }

    /// Animations say where they were made: while MoveCount shows or prints.
    nonisolated(unsafe) static var names = false

    /// Takes what was drawn since the last time; the places go on counting.
    static func takeDrawn() -> Drawn {
        state.withLock { s in
            defer { s.drawn.sites = []; s.drawn.began = nil; s.drawn.steps = []; s.drawn.pointed = false }
            return s.drawn
        }
    }

    /// FastClock's point was asked for its place.
    fileprivate static func pointed() { state.withLock { $0.drawn.pointed = true } }

    /// What came between a tap and the first frame it moves, by name, in the order it was done; "tap" begins it.
    static func step(_ name: String) {
        guard names else { return }
        let now = CACurrentMediaTime()
        steps.withLock { if name == "tap" { $0 = [] }; $0.append((name, now)) }
    }
    /// Those of the tap that began the move at `began`; another's stay.
    static func takeSteps(_ began: Double) -> [(name: String, at: Double)] {
        steps.withLock { all in
            guard let tap = all.first, tap.at <= began, began - tap.at < 0.5 else { return [] }
            defer { all = [] }
            return all
        }
    }
    private static let steps = OSAllocatedUnfairLock(initialState: [(name: String, at: Double)]())

    /// What SwiftUI last asked of its own display link, frames a second; 0: nothing, an iPhone's 60.
    static var clock: Int { asked.withLock { $0 } }
    private static let asked = OSAllocatedUnfairLock(initialState: 0)

    /// Listens to what SwiftUI asks of its display link, which nothing else tells: the setter of CADisplayLink's range, in this
    /// process, passed on as it came. Once, as the count first shows.
    static let listens: Void = {
        let name = #selector(setter: CADisplayLink.preferredFrameRateRange)
        guard let method = class_getInstanceMethod(CADisplayLink.self, name) else { return }
        typealias Setter = @convention(c) (CADisplayLink, Selector, CAFrameRateRange) -> Void
        let was = unsafeBitCast(method_getImplementation(method), to: Setter.self)
        let heard: @convention(block) (CADisplayLink, CAFrameRateRange) -> Void = { link, range in
            if fromSwiftUI() { asked.withLock { $0 = Int(range.preferred ?? 0) } }
            was(link, name, range)
        }
        method_setImplementation(method, imp_implementationWithBlock(heard))
    }()

    private static func fromSwiftUI() -> Bool {
        var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 8)
        let n = Int(backtrace(&frames, 8))
        return frames.prefix(n).contains { frame in
            var info = Dl_info()
            guard let frame, dladdr(frame, &info) != 0, let file = info.dli_fname else { return false }
            return String(cString: file).hasSuffix("/SwiftUICore")
        }
    }

    /// The code that asked for a curve: the first frame that is not this file's.
    fileprivate static func caller() -> UInt {
        var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 10)
        let n = Int(backtrace(&frames, 10))
        for frame in frames.prefix(n) {
            guard let frame, let name = symbol(UInt(bitPattern: frame)) else { continue }
            if !["Watched", "watched", "Animation", "5Moves"].contains(where: name.contains) { return UInt(bitPattern: frame) }
        }
        return 0
    }

    private static func symbol(_ address: UInt) -> String? {
        var info = Dl_info()
        guard let at = UnsafeRawPointer(bitPattern: address), dladdr(at, &info) != 0, let name = info.dli_sname else { return nil }
        return String(cString: name)
    }

    /// A site in words: "open settings" for StreamScreen.openSettings, "AppDrawer" for something in AppDrawer's body.
    static func name(_ site: UInt) -> String {
        guard site != 0, let mangled = symbol(site), let plain = demangled(mangled) else { return "a move" }
        // "closure #1 () -> () in Sill.StreamScreen.(openSettings in _8F…)() -> ()": the last Type.member before the arguments.
        let tidy = plain.replacingOccurrences(of: #"\((\w+) in _[0-9A-F]+\)"#, with: "$1", options: .regularExpression)
        guard let match = tidy.range(of: #"(\w+)\.(\w+)(?=(\.getter|\.setter|\(| :|<))"#, options: .regularExpression) else { return "a move" }
        let parts = tidy[match].split(separator: ".").map(String.init)
        guard parts.count == 2, parts[1] != "body" else { return parts.first ?? "a move" }
        return parts[1].replacingOccurrences(of: "([a-z0-9])([A-Z])", with: "$1 $2", options: .regularExpression).lowercased()
    }

    private static func demangled(_ name: String) -> String? {
        typealias Demangle = @convention(c) (UnsafePointer<CChar>?, Int, UnsafeMutablePointer<CChar>?, UnsafeMutablePointer<Int>?, UInt32) -> UnsafeMutablePointer<CChar>?
        guard let found = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "swift_demangle") else { return nil }
        guard let out = unsafeBitCast(found, to: Demangle.self)(name, name.utf8.count, nil, nil, 0) else { return nil }
        defer { free(out) }
        return String(cString: out)
    }
    #endif
}
