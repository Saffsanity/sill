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

    /// An animation begins (nil: a change with none).
    static func begins(_ animation: Animation?) {
        guard let animation else { return }
        #if DEBUG
        let site = (animation.base as? Watched)?.site ?? 0
        state.withLock { $0.drawn.begins(site) }
        #endif
        tell(atOnce: true) { $0.drawn(at: $1) }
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

    /// At a refresh: whether the screen is still asked, and whether SwiftUI draws at it. Once it is not, the next move wakes.
    static func refreshed(at now: Double) -> (asks: Bool, draws: Bool) {
        state.withLock { s in
            s.tickedAt = now
            s.asking = s.policy.asks(at: now)
            return (s.asking, s.policy.draws(at: now))
        }
    }

    #if DEBUG
    // MARK: For the count (DEBUG)

    /// SwiftUI draws at each refresh now (`-SillFullRateBeat`'s timer).
    static var draws: Bool { state.withLock { $0.policy.draws(at: CACurrentMediaTime()) } }

    /// What was drawn since the count last looked.
    struct Drawn {
        /// The site of the animation that began last, with when.
        var began: (site: UInt, at: Double)?
        /// The sites drawn since, in the order they first were.
        var sites: [UInt] = []
        /// The places one animation was asked for (the first drawn since `began`), whoever had SwiftUI draw.
        var places = 0
        private var last = (site: UInt.max, time: -1.0)

        mutating func begins(_ site: UInt) { began = (site, CACurrentMediaTime()); places = 0; last = (.max, -1) }
        mutating func drew(_ site: UInt, _ time: Double) {
            if !sites.contains(site) { sites.append(site) }
            if last.site == .max { last.site = site }
            guard last.site == site, last.time != time else { return }
            last.time = time
            places += 1
        }
    }

    /// Animations say where they were made: while MoveCount shows or prints.
    nonisolated(unsafe) static var names = false

    /// Takes what was drawn since the last time; the places go on counting.
    static func takeDrawn() -> Drawn {
        state.withLock { s in
            defer { s.drawn.sites = []; s.drawn.began = nil }
            return s.drawn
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
