import Darwin
import Foundation

/// Sill's own word that it is crashing (docs/steps/2026-12-27-reopen-after-crash.md): a handler for the signals macOS ends a
/// crashed program with (CrashReopenPolicy.names). It starts one small process, whose command was made while Sill was
/// well, and then lets the crash go on as it would have: macOS writes its report and shows its own window. Nothing runs, and
/// nothing wakes, until then.
///
/// WHAT THE HANDLER MAY DO. It runs in the middle of anything: another thread may hold the allocator's lock, or this one.
/// So it allocates nothing, takes no lock it could wait for, calls no Objective-C and no Swift that might, and touches
/// only `memory` (made by `arm`, never freed): `stat`, `posix_spawn` and `signal`, which are calls into the kernel.
///
/// It has no word in a stack overflow on a thread other than the main one (the main one has a stack for it): macOS
/// ends the program there without asking.
enum CrashCatch {
    typealias Ends = @convention(c) (Int32) -> Void
    private typealias Strings = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>

    /// What the handler reads. Every field is plain, each pointer's memory its own and there for good.
    private struct Memory {
        var on: UnsafeMutablePointer<Int32>
        var first: UnsafeMutablePointer<os_unfair_lock_s>
        var arguments: Strings
        var environment: Strings
        var signal: UnsafeMutablePointer<CChar>
        var owed: UnsafeMutablePointer<CChar>
        var attributes: UnsafeMutablePointer<posix_spawnattr_t?>
        var actions: UnsafeMutablePointer<posix_spawn_file_actions_t?>
        var program: UnsafeMutablePointer<stat>
        var now: UnsafeMutablePointer<stat>
        var pid: UnsafeMutablePointer<pid_t>
        var ends: Ends?
    }
    private static let memory: UnsafeMutablePointer<Memory?> = {
        let m = UnsafeMutablePointer<Memory?>.allocate(capacity: 1)
        m.initialize(to: nil)
        return m
    }()

    private static func made<T>(_ value: T) -> UnsafeMutablePointer<T> {
        let p = UnsafeMutablePointer<T>.allocate(capacity: 1)
        p.initialize(to: value)
        return p
    }
    private static func strings(_ s: [String]) -> Strings {
        let p = Strings.allocate(capacity: s.count + 1)
        for (i, one) in s.enumerated() { p[i] = strdup(one) }
        p[s.count] = nil
        return p
    }

    /// Once, on the main thread (its stack overflow then has a stack to be told on). `program` with `asked`'s arguments is
    /// what a crash starts. `ends`: a check's own end in place of the crash's.
    @discardableResult
    static func arm(program: String, asked: CrashReopenPolicy.Asked, environment: [String], ends: Ends? = nil) -> Bool {
        var file = stat()
        guard memory.pointee == nil, stat(program, &file) == 0 else { return false }
        let arguments = strings([program] + asked.arguments)
        guard let signal = arguments[1 + CrashReopenPolicy.Asked.signalAt], let owed = arguments[1 + CrashReopenPolicy.Asked.owedAt], strlen(signal) == 2, strlen(owed) == 1 else { return false }

        // A session of its own, so it outlives Sill; none of Sill's files and connections, none of its signals' settings.
        let attributes = made(posix_spawnattr_t?.none), actions = made(posix_spawn_file_actions_t?.none)
        var none = sigset_t(), all = sigset_t()
        sigemptyset(&none)
        sigfillset(&all)
        guard posix_spawnattr_init(attributes) == 0, posix_spawn_file_actions_init(actions) == 0,
              posix_spawnattr_setsigmask(attributes, &none) == 0, posix_spawnattr_setsigdefault(attributes, &all) == 0,
              posix_spawnattr_setflags(attributes, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF)) == 0 else { return false }
        for fd: Int32 in 0...2 { posix_spawn_file_actions_addopen(actions, fd, "/dev/null", fd == 0 ? O_RDONLY : O_WRONLY, 0) }

        memory.pointee = Memory(on: made(1), first: made(os_unfair_lock_s()), arguments: arguments, environment: strings(environment),
                                signal: signal, owed: owed, attributes: attributes, actions: actions, program: made(file), now: made(stat()),
                                pid: made(0), ends: ends)

        let size = 131_072
        var stack = stack_t(ss_sp: UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 16384), ss_size: size, ss_flags: 0)
        sigaltstack(&stack, nil)
        for (signal, _) in CrashReopenPolicy.names {
            var a = sigaction()
            a.__sigaction_u.__sa_sigaction = caught
            a.sa_flags = SA_SIGINFO | SA_ONSTACK
            sigfillset(&a.sa_mask)
            sigaction(signal, &a, nil)
        }
        return true
    }

    /// Sill ends in order from here on, or something else opens the next one: a crash on the way starts nothing.
    /// `false` takes it back (the next one did not start). Any thread.
    static func hold(_ held: Bool = true) { memory.pointee?.on.pointee = held ? 0 : 1 }

    /// The lock owed to this Mac should Sill end now (LeftBehind.owes). Any thread.
    static func owes(_ owed: Bool?) { memory.pointee?.owed.pointee = CChar(bitPattern: CrashReopenPolicy.Asked.letter(owed)) }

    private static let caught: @convention(c) (Int32, UnsafeMutablePointer<__siginfo>?, UnsafeMutableRawPointer?) -> Void = { sig, info, _ in
        guard let m = CrashCatch.memory.pointee else { signal(sig, SIG_DFL); return }
        // Two threads crash at once: the second waits here for the end the first brings (every signal is blocked in here).
        guard os_unfair_lock_trylock(m.first) else { while true { pause() } }
        // Not when Sill's program was replaced meanwhile (an update, an install by hand): what stands there is another Sill.
        if m.on.pointee != 0, stat(m.arguments[0]!, m.now) == 0, m.now.pointee.st_ino == m.program.pointee.st_ino,
           m.now.pointee.st_dev == m.program.pointee.st_dev, m.now.pointee.st_size == m.program.pointee.st_size,
           m.now.pointee.st_mtimespec.tv_sec == m.program.pointee.st_mtimespec.tv_sec,
           m.now.pointee.st_mtimespec.tv_nsec == m.program.pointee.st_mtimespec.tv_nsec {
            m.signal[0] = CChar(truncatingIfNeeded: 48 &+ sig / 10)
            m.signal[1] = CChar(truncatingIfNeeded: 48 &+ sig % 10)
            _ = posix_spawn(m.pid, m.arguments[0]!, m.actions, m.attributes, m.arguments, m.environment)
        }
        // Then the crash itself, as if nobody had asked: a fault happens again at the same place once this returns, with
        // no handler left, so macOS's report is the one it would have been. A signal that was sent (abort) is sent again.
        signal(SIGSEGV, SIG_DFL); signal(SIGBUS, SIG_DFL); signal(SIGILL, SIG_DFL); signal(SIGTRAP, SIG_DFL)
        signal(SIGABRT, SIG_DFL); signal(SIGFPE, SIG_DFL); signal(SIGSYS, SIG_DFL)
        if let ends = m.ends { ends(sig); return }
        if let info, info.pointee.si_pid != 0 { pthread_kill(pthread_self(), sig) }
    }
}
