import Darwin
import Foundation

/// Opens Sill again after a crash (CrashReopenPolicy decides, CrashCatch tells): the record on the disk, and the one short
/// process a crash starts (Sill's own program with `--after-crash …`, before anything of the app): it waits until the crashed
/// Sill is gone, decides, opens the next one or says in the log why not, and ends.
///
/// Every place and every other part of Sill it needs is handed to it, so Tests/checks/crash-reopen runs it for real, with a
/// folder and a command of its own.
enum CrashReopen {
    typealias Policy = CrashReopenPolicy

    /// Seconds on a clock that stops while the Mac sleeps, the same for every process.
    static func uptime() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }

    static func time(_ at: Double) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date(timeIntervalSince1970: at))
    }

    // MARK: The record

    static func file(in folder: URL) -> URL { folder.appendingPathComponent("opened-after-crash") }

    static func record(in folder: URL) -> Policy.Record? {
        guard let handle = try? FileHandle(forReadingFrom: file(in: folder)) else { return nil }
        defer { try? handle.close() }
        return Policy.Record(String(decoding: (try? handle.read(upToCount: 256)) ?? Data(), as: UTF8.self))
    }

    /// On the disk before this returns true.
    static func remember(_ r: Policy.Record, in folder: URL) -> Bool {
        let file = file(in: folder)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(r.text.utf8).write(to: file, options: .atomic)
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.synchronize()
        } catch { return false }
        return record(in: folder)?.text == r.text
    }

    static func forget(in folder: URL) { unlink(file(in: folder).path) }

    // MARK: After the crash

    /// Waits until the process that started this one is gone: a wait in the kernel, `goneWithin` at most. One that is still
    /// there after `againAfter` gets its signal once more (CrashReopenPolicy.againAfter), and only while it is this one's parent.
    static func wait(for pid: pid_t, signal: Int32, again: Double = Policy.againAfter, within: Double = Policy.goneWithin) -> Bool {
        let gone = DispatchSemaphore(value: 0)
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .global())
        source.setEventHandler { gone.signal() }
        source.resume()
        defer { source.cancel() }
        guard getppid() == pid else { return true }
        if gone.wait(timeout: .now() + again) == .success { return true }
        guard getppid() == pid else { return true }
        kill(pid, signal)
        return gone.wait(timeout: .now() + max(0, within - again)) == .success || getppid() != pid
    }

    /// The whole of it. `updating` and `open` are asked once the crashed Sill is gone.
    static func run(_ asked: Policy.Asked, command: [String], folder: URL, updating: () -> Bool, open: () -> Bool,
                    wait: (Policy.Asked) -> Bool = { CrashReopen.wait(for: $0.pid, signal: $0.signal) }) -> Policy.Act {
        let crashed = Date().timeIntervalSince1970, ran = uptime() - asked.started
        let gone = wait(asked)
        var act = Policy.judge(.init(signal: asked.signal, gone: gone, opened: asked.opened, ran: ran, updating: gone && updating(), open: gone && open()))
        if act == .reopen {
            if !remember(.init(at: Date().timeIntervalSince1970, crashed: crashed, signal: asked.signal, owed: asked.owed), in: folder) {
                act = .stay(.unremembered)
            } else {
                print(Policy.goLine(asked.signal, time: time(crashed)))
                if let why = start(command) { act = .stay(.notStarted(why)) }
            }
        }
        if case .stay(let why) = act {
            forget(in: folder)      // the next launch is a person's
            if let line = Policy.stayLine(why, asked.signal, time: time(crashed)) { print(line) }
        }
        return act
    }

    /// Runs `open`; why it did not work, or nil. macOS answers it within a second or so; past 20 s it is left to itself.
    private static func start(_ command: [String]) -> String? {
        let p = Process(), done = DispatchSemaphore(value: 0)
        p.executableURL = URL(fileURLWithPath: command[0])
        p.arguments = Array(command.dropFirst())
        p.terminationHandler = { _ in done.signal() }
        do { try p.run() } catch { return error.localizedDescription }
        guard done.wait(timeout: .now() + 20) == .success else { return nil }
        return p.terminationStatus == 0 ? nil : "open ended with \(p.terminationStatus)"
    }
}
