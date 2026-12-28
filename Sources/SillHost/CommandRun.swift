import Foundation

/// One of Apple's own commands run to its end, off the main thread, and never past its time: what it printed (`output`, cut
/// at `most` bytes) and how it ended. For the Shortcuts app's `shortcuts` (MacKeyDoer). Nothing it prints as an error is
/// kept, for it may name what is the person's own.
///
/// No process is left behind: one past its time, or running as Sill quits (`stopAll`), is asked to end (SIGTERM) and, two
/// seconds later, ended (SIGKILL). It gets no input, so it can wait for none. Tests/checks/mac-keys runs it with /bin/echo,
/// /bin/sleep and the shell in the command's place.
final class CommandRun: @unchecked Sendable {
    enum End: Equatable, Sendable {
        case exited(Int32)
        /// Stopped at the end of its time, or as Sill quits.
        case stopped
        /// It could not be started.
        case noStart
    }
    struct Result: Equatable, Sendable {
        var end: End
        var output: Data
    }

    static let shared = CommandRun()
    /// The seconds between asking a process to end and ending it.
    static let grace = 2.0

    private let lock = NSLock()
    private var running: [ObjectIdentifier: Process] = [:]
    private var stopped: Set<ObjectIdentifier> = []
    private var closed = false

    /// How many run now.
    var count: Int { lock.lock(); defer { lock.unlock() }; return running.count }

    func run(_ path: String, _ arguments: [String], within seconds: Double, most: Int = 1 << 20) async -> Result {
        await withCheckedContinuation { (c: CheckedContinuation<Result, Never>) in
            // A thread of its own for the length of the run: it waits in a read and in waitUntilExit.
            Thread.detachNewThread { c.resume(returning: self.runNow(path, arguments, within: seconds, most: most)) }
        }
    }

    private func runNow(_ path: String, _ arguments: [String], within seconds: Double, most: Int) -> Result {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        p.standardInput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        p.standardOutput = pipe
        let id = ObjectIdentifier(p)
        lock.lock()
        guard !closed else { lock.unlock(); return Result(end: .noStart, output: Data()) }
        do { try p.run() } catch { lock.unlock(); return Result(end: .noStart, output: Data()) }
        running[id] = p
        lock.unlock()
        try? pipe.fileHandleForWriting.close()
        // Read on a thread of its own: a process of the command's own may keep the pipe open after the command ended.
        let read = Collected()
        let reader = pipe.fileHandleForReading
        Thread.detachNewThread {
            while let part = try? reader.read(upToCount: 65536), !part.isEmpty { read.add(part, most: most) }
            read.done.signal()
        }
        let timer = DispatchSource.makeTimerSource(queue: .global())
        timer.schedule(deadline: .now() + max(0, seconds))
        timer.setEventHandler { [weak self] in self?.end(p) }
        timer.resume()
        p.waitUntilExit()
        timer.cancel()
        _ = read.done.wait(timeout: .now() + 1)
        lock.lock()
        running[id] = nil
        let wasStopped = stopped.remove(id) != nil
        lock.unlock()
        return Result(end: wasStopped ? .stopped : .exited(p.terminationReason == .exit ? p.terminationStatus : -p.terminationStatus), output: read.data)
    }

    private func end(_ p: Process) {
        lock.lock()
        let runs = running[ObjectIdentifier(p)] != nil && p.isRunning
        if runs { stopped.insert(ObjectIdentifier(p)) }
        lock.unlock()
        guard runs else { return }
        p.terminate()
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.grace) { if p.isRunning { kill(p.processIdentifier, SIGKILL) } }
    }

    /// Sill quits: nothing more starts, and what runs ends now.
    func stopAll() {
        lock.lock()
        closed = true
        let all = Array(running.values)
        for p in all { stopped.insert(ObjectIdentifier(p)) }
        lock.unlock()
        for p in all where p.isRunning { p.terminate() }
    }

    private final class Collected: @unchecked Sendable {
        private let lock = NSLock()
        private var kept = Data()
        let done = DispatchSemaphore(value: 0)
        var data: Data { lock.lock(); defer { lock.unlock() }; return kept }
        func add(_ part: Data, most: Int) {
            lock.lock(); defer { lock.unlock() }
            if kept.count < most { kept.append(part.prefix(most - kept.count)) }
        }
    }
}
