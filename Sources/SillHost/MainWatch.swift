import Darwin
import Foundation
import os

/// The watch on Sill's main queue, carried out (MainWatchPolicy decides): a timer on a queue of its own, `sill.watch`,
/// asks the main queue to answer, says in the log when it has not, and then has Sill opened again when ReopenPolicy says so
/// (Reopener does it, on this queue: the main thread is what is stuck). Started once, by the coordinator, for the process's
/// life: every 20 s, at the lowest of priorities, with leeway, so an idle Mac wakes for it as little as for the status line;
/// every second for ten after a change of Sill's own displays (`closely`, SillDisplays').
///
/// Threading: the timer and the lines on `queue`; the answer comes from the main queue; the state is under a lock.
final class MainWatch: @unchecked Sendable {
    static let shared = MainWatch()

    private struct Inner {
        var watch = MainWatchPolicy.Watch()
        /// When the main queue last answered, by the clock on the wall, for the line.
        var answeredAt = Date()
        /// For the reopening: the time as this process saw it, and whether the main run loop turns.
        var seen = ReopenPolicy.Seen()
        var loop = ReopenPolicy.LoopAsk()
        /// It answered since `consider` last looked: the next hang's lines are new ones.
        var fresh = true
    }

    /// What a reopening needs (Reopener.start; the check's own in Tests/checks/main-watch). `go` ends this process, and
    /// comes back only when it did not, with why; its argument says whether the main thread is still stuck.
    struct Reopening: Sendable {
        var on: Bool
        var opens: Bool
        var past: @Sendable () -> [Double]
        var updating: @Sendable () -> Bool
        var go: @Sendable (_ still: @Sendable () -> Bool) -> ReopenPolicy.Stay
    }
    private let state = OSAllocatedUnfairLock(initialState: Inner())
    private let queue = DispatchQueue(label: "sill.watch", qos: .utility)
    // On `queue`.
    private var timer: DispatchSourceTimer?
    private var close = false
    private var times: MainWatchPolicy.Times
    private var readsStack = false
    private var reopening: Reopening?
    /// What was said of this hang's reopening: why not now, and that it is settled.
    private var held: ReopenPolicy.Hold?
    private var settled = false

    /// `times`: the check's own.
    init(times: MainWatchPolicy.Times = .init()) { self.times = times }

    /// Starts it, once. `appKitLoop`: the main queue is the main thread's (Sill.app), whose calls the log then shows; the
    /// CLI's is drained by whichever thread dispatchMain has. `testHost`: whether the TEST ONLY variables count.
    func start(appKitLoop: Bool, testHost: Bool, reopening: Reopening, environment env: [String: String] = ProcessInfo.processInfo.environment) {
        MainStack.note()
        queue.async { [self] in
            guard timer == nil else { return }
            readsStack = appKitLoop
            self.reopening = reopening
            if testHost, let (tick, limit) = MainWatchPolicy.pair(env["SILL_TEST_MAIN_WATCH"], max: 60) {
                times = MainWatchPolicy.Times(tick: tick, limit: limit)
            }
            if testHost, let (at, length) = MainWatchPolicy.pair(env["SILL_TEST_MAIN_STALL"], max: 120) {
                print("Test watch: the main queue is held for \(MainWatchPolicy.seconds(length)) in \(MainWatchPolicy.seconds(at)) (SILL_TEST_MAIN_STALL).")
                DispatchQueue.main.asyncAfter(deadline: .now() + at) {
                    MainWork.run("the test's own hold") { Thread.sleep(forTimeInterval: length) }
                }
            }
            state.withLock { $0.answeredAt = Date() }
            let t = DispatchSource.makeTimerSource(queue: queue)
            timer = t
            schedule()
            t.setEventHandler { [weak self] in self?.look() }
            t.resume()
        }
    }

    /// Sill makes or removes a display of its own: called on the main queue just before the private calls. Nothing before
    /// `start` (the self test).
    func closely() {
        let now = MainWork.uptime()
        let after = state.withLock { s -> Double? in
            s.answeredAt = Date()
            s.seen.answered(at: now)
            s.loop = ReopenPolicy.LoopAsk()
            s.fresh = true
            return s.watch.closely(at: now)
        }
        if let after { print(MainWatchPolicy.backLine(after)) }
        queue.async { [self] in
            guard timer != nil, !close else { return }
            close = true
            schedule()
        }
    }

    /// The next asks, on `queue`: every `tick`, or closer.
    private func schedule() {
        let tick = close ? times.closeTick : times.tick, leeway = close ? 0 : times.leeway
        timer?.schedule(deadline: .now() + tick, repeating: tick, leeway: .milliseconds(Int(leeway * 1000)))
    }

    /// On `queue`.
    private func look() {
        // `every`: of the timer as it was set for this tick, before it is set anew below.
        let every = (close ? times.closeTick : times.tick + times.leeway) + ReopenPolicy.slack
        let now = MainWork.uptime(), asleep = MainWork.asleep()
        let (limit, closeLimit) = (times.limit, times.closeLimit)
        let (act, stillClose) = state.withLock { s in
            s.seen.tick(at: now, asleep: asleep, every: every)
            let isClose = s.watch.isClose(at: now)
            return (s.watch.tick(at: now, limit: isClose ? closeLimit : limit), isClose)
        }
        if close, !stillClose {
            close = false
            schedule()
        }
        switch act {
        case .wait:
            consider(at: now)
        case .ask:
            DispatchQueue.main.async { [self] in
                let now = MainWork.uptime()
                let after = state.withLock { s -> Double? in
                    s.answeredAt = Date()
                    s.seen.answered(at: now)
                    s.loop = ReopenPolicy.LoopAsk()
                    s.fresh = true
                    return s.watch.answered(at: now)
                }
                if let after { print(MainWatchPolicy.backLine(after)) }
            }
        case .hung(let seconds):
            print(MainWatchPolicy.hungLine(seconds, since: Self.time(state.withLock { $0.answeredAt }), crumbs: MainWork.words(at: now)))
            if readsStack { Self.printCalls() }
            consider(at: now)
        }
    }

    /// On `queue`, at each tick over an ask left unanswered: whether the main run loop turns, and, once the hang is said,
    /// whether Sill opens itself again (ReopenPolicy.judge).
    private func consider(at now: Double) {
        let limit = times.limit, question = MainWork.question
        let (runs, ask, said, stuck, fresh) = state.withLock { s in
            defer { s.fresh = false }
            let l = readsStack ? s.loop.tick() : (runs: false, ask: false)
            // A question that is over: the main thread, busy with what comes after it, is not stuck since before it.
            if let end = question.until { s.seen.question(until: end) }
            if l.runs { s.seen.question(until: now) }
            // A close watch says a hang after 5 s: nothing of a reopening is judged before `limit` all the same.
            return (l.runs, l.ask, s.watch.said && now - (s.watch.last ?? now) >= limit, s.seen.stuck(at: now), s.fresh)
        }
        if ask {
            CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) { [self] in state.withLock { $0.loop.turned() } }
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        if fresh { held = nil; settled = false }
        guard said, !settled, let reopening else { return }
        let facts = ReopenPolicy.Facts(stuck: stuck, limit: limit, on: reopening.on, opens: reopening.opens, loopRuns: runs,
                                       asks: question.now, updating: reopening.updating(), past: reopening.past(),
                                       wall: Date().timeIntervalSince1970)
        switch ReopenPolicy.judge(facts) {
        case .wait:
            return
        case .hold(let h):
            if held != h { print(ReopenPolicy.holdLine(h)) }
            held = h
        case .stay(let s):
            settled = true
            if let line = ReopenPolicy.stayLine(s) { print(line) }
        case .reopen(let n):
            settled = true
            print(ReopenPolicy.goLine(n))
            let why = reopening.go { [self] in state.withLock { $0.watch.said } }
            if let line = ReopenPolicy.stayLine(why) { print(line) }
        }
    }

    /// The main thread's calls now, a line each. Also PrivacyWatchdog's, before it ends a hung Sill. Never on the main
    /// thread. The names come last: looking them up may wait for a lock the hung thread holds, and the line before is out.
    static func printCalls() {
        let addresses = MainStack.addresses()
        guard !addresses.isEmpty else { return }
        print(MainWatchPolicy.callsLine)
        for (i, a) in addresses.enumerated() { print(MainWatchPolicy.frameLine(i, MainStack.frame(a, innermost: i == 0))) }
    }

    private static func time(_ date: Date) -> String {
        var t = time_t(date.timeIntervalSince1970), parts = tm()
        localtime_r(&t, &parts)
        return String(format: "%02d:%02d:%02d", parts.tm_hour, parts.tm_min, parts.tm_sec)
    }
}

/// What Sill's own code does on the main queue, noted for MainWatch's line (MainWatchPolicy.Crumbs): `run` around a call
/// that waits on another part of macOS, `began` where a handler with waits of its own starts. Two uncontended locks a call.
/// Nothing is noted off the main queue, where some of the same calls run too.
package enum MainWork {
    private static let crumbs = OSAllocatedUnfairLock(initialState: MainWatchPolicy.Crumbs())
    /// Marks the main queue, on whichever thread drains it (the CLI's dispatchMain has a worker do it).
    private static let key: DispatchSpecificKey<Bool> = {
        let k = DispatchSpecificKey<Bool>()
        DispatchQueue.main.setSpecific(key: k, value: true)
        return k
    }()
    private static var onMain: Bool { DispatchQueue.getSpecific(key: key) == true }

    package static func began(_ what: StaticString) {
        guard onMain else { return }
        let now = uptime()
        crumbs.withLock { $0.began(what, at: now) }
    }

    /// `mayAsk`: macOS may put a question on this Mac's screen and answer the call only once a person answers it.
    package static func run<T>(_ what: StaticString, mayAsk: Bool = false, _ body: () throws -> T) rethrows -> T {
        guard onMain else { return try body() }
        let now = uptime()
        crumbs.withLock { $0.enter(what, at: now, mayAsk: mayAsk) }
        defer {
            let now = uptime()
            crumbs.withLock { $0.leave(at: now) }
        }
        return try body()
    }

    static func words(at now: Double) -> String { crumbs.withLock { $0.words(at: now) } }
    /// Whether Sill is in a call that macOS may answer with a question, and when it last came back from one.
    static var question: (now: Bool, until: Double?) { crumbs.withLock { ($0.mayAsk, $0.askedUntil) } }

    /// Seconds on a clock that stops while the Mac sleeps.
    static func uptime() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }
    /// Seconds the Mac has slept since it started.
    static func asleep() -> Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 - uptime() }
}

/// The main thread's calls, read by another thread of this same process: its registers (`thread_get_state`, its own
/// thread's, which needs no right and no debugger), then up its frames, each checked to lie in that thread's stack before
/// it is read (MainWatchPolicy.walk). Only for a main thread that has not run for a while: a running one's would change
/// underfoot, and the walk then ends early.
enum MainStack {
    private struct Main: Sendable {
        let port: mach_port_t
        /// The end of its stack, which grows down from there.
        let high: UInt
    }
    private static let main = OSAllocatedUnfairLock<Main?>(initialState: nil)

    /// Notes the main thread, from itself: the watch's start, which Sill.app makes there. Nothing from any other thread.
    static func note() {
        guard pthread_main_np() != 0 else { return }
        let me = pthread_self()
        let noted = Main(port: pthread_mach_thread_np(me), high: UInt(bitPattern: pthread_get_stackaddr_np(me)))
        main.withLock { $0 = noted }
    }

    /// The main thread's calls now, the innermost first; none before `note`, nor asked from the main thread itself.
    static func addresses() -> [UInt] {
        guard pthread_main_np() == 0, let main = Self.main.withLock({ $0 }) else { return [] }
        let port = main.port, high = main.high
        #if arch(arm64)
        var s = arm_thread_state64_t()
        var count = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let got = withUnsafeMutablePointer(to: &s) { p in
            p.withMemoryRebound(to: natural_t.self, capacity: Int(count)) { thread_get_state(port, thread_state_flavor_t(ARM_THREAD_STATE64), $0, &count) }
        }
        guard got == KERN_SUCCESS else { return [] }
        let (pc, lr, fp, sp) = (UInt(s.__pc), UInt(s.__lr), UInt(s.__fp), UInt(s.__sp))
        #else
        var s = x86_thread_state64_t()
        var count = mach_msg_type_number_t(MemoryLayout<x86_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let got = withUnsafeMutablePointer(to: &s) { p in
            p.withMemoryRebound(to: natural_t.self, capacity: Int(count)) { thread_get_state(port, thread_state_flavor_t(x86_THREAD_STATE64), $0, &count) }
        }
        guard got == KERN_SUCCESS else { return [] }
        let (pc, lr, fp, sp) = (UInt(s.__rip), UInt(0), UInt(s.__rbp), UInt(s.__rsp))
        #endif
        // A return address may carry a signature in its top bits (arm64e code); an address has 47.
        let plain: UInt = 0x0000_7fff_ffff_ffff
        return MainWatchPolicy.walk(pc: pc, lr: lr & plain, fp: fp, low: sp, high: high) {
            UnsafePointer<UInt>(bitPattern: $0)?.pointee ?? 0
        }.map { $0 & plain }
    }

    /// An address as the log shows it. A return address belongs to the call just before it.
    static func frame(_ address: UInt, innermost: Bool) -> MainWatchPolicy.Frame {
        var info = Dl_info()
        let at = innermost ? address : address &- 1
        guard let p = UnsafeRawPointer(bitPattern: at), dladdr(p, &info) != 0, let base = info.dli_fbase else {
            return MainWatchPolicy.Frame(image: "?", symbol: nil, offset: address)
        }
        let image = info.dli_fname.map { String(cString: $0) }.map { String($0.split(separator: "/").last ?? "?") } ?? "?"
        if let name = info.dli_sname, let start = info.dli_saddr {
            return MainWatchPolicy.Frame(image: image, symbol: String(cString: name), offset: address &- UInt(bitPattern: start))
        }
        return MainWatchPolicy.Frame(image: image, symbol: nil, offset: address &- UInt(bitPattern: base))
    }
}
