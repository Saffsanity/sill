import Darwin
import Foundation
import os

/// The watch on Sill's main queue, carried out (MainWatchPolicy decides): a timer on a queue of its own, `sill.watch`,
/// asks the main queue to answer, and says in the log when it has not. Started once, by the coordinator, for the process's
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
    }
    private let state = OSAllocatedUnfairLock(initialState: Inner())
    private let queue = DispatchQueue(label: "sill.watch", qos: .utility)
    // On `queue`.
    private var timer: DispatchSourceTimer?
    private var close = false
    private var times: MainWatchPolicy.Times
    private var readsStack = false

    /// `times`: the check's own.
    init(times: MainWatchPolicy.Times = .init()) { self.times = times }

    /// Starts it, once. `appKitLoop`: the main queue is the main thread's (Sill.app), whose calls the log then shows; the
    /// CLI's is drained by whichever thread dispatchMain has. `testHost`: whether the TEST ONLY variables count.
    func start(appKitLoop: Bool, testHost: Bool, environment env: [String: String] = ProcessInfo.processInfo.environment) {
        MainStack.note()
        queue.async { [self] in
            guard timer == nil else { return }
            readsStack = appKitLoop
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
        let now = MainWork.uptime()
        let (limit, closeLimit) = (times.limit, times.closeLimit)
        let (act, stillClose) = state.withLock { s in
            let isClose = s.watch.isClose(at: now)
            return (s.watch.tick(at: now, limit: isClose ? closeLimit : limit), isClose)
        }
        if close, !stillClose {
            close = false
            schedule()
        }
        switch act {
        case .wait:
            return
        case .ask:
            DispatchQueue.main.async { [self] in
                let now = MainWork.uptime()
                let after = state.withLock { s -> Double? in
                    s.answeredAt = Date()
                    return s.watch.answered(at: now)
                }
                if let after { print(MainWatchPolicy.backLine(after)) }
            }
        case .hung(let seconds):
            print(MainWatchPolicy.hungLine(seconds, since: Self.time(state.withLock { $0.answeredAt }), crumbs: MainWork.words(at: now)))
            if readsStack { Self.printCalls() }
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

    package static func run<T>(_ what: StaticString, _ body: () throws -> T) rethrows -> T {
        guard onMain else { return try body() }
        let now = uptime()
        crumbs.withLock { $0.enter(what, at: now) }
        defer { crumbs.withLock { $0.leave() } }
        return try body()
    }

    static func words(at now: Double) -> String { crumbs.withLock { $0.words(at: now) } }

    /// Seconds on a clock that stops while the Mac sleeps.
    static func uptime() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }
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
