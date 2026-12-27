import Foundation
import os

// CursorShapeWatcher with a scripted reader in place of macOS's cursor (#561, by mrkinglollipop): a read that takes long
// leaves the main queue free, one read is out at a time, and what a stopped or restarted watcher's read brings is
// thrown away. The first scenario is the author's; the others hold what his Mac showed (reads of several 50 ms polls)
// and what a lock, a restart and a device that joins rely on. Nothing here reads this Mac's cursor. Where else Sill asks
// for the pointer, scan.py reads in the source.

typealias Shape = CursorShapeWatcher.Shape

/// The reader a scenario gives the watcher. It answers as macOS's cursor does: the shape there is now, or nil when the
/// watcher already has it (`previous`). The first read can be held until `release`.
final class Reader: Sendable {
    private struct State { var shape: Shape?; var asked: [Int?] = [] }
    private let state: OSAllocatedUnfairLock<State>
    private let gate: DispatchSemaphore?

    init(_ shape: Shape?, holdsFirst: Bool = false) {
        state = OSAllocatedUnfairLock(initialState: State(shape: shape))
        gate = holdsFirst ? DispatchSemaphore(value: 0) : nil
    }

    /// What each read so far was told the last shape was.
    var asked: [Int?] { state.withLock { $0.asked } }
    /// The cursor changes.
    func show(_ shape: Shape?) { state.withLock { $0.shape = shape } }
    func release() { gate?.signal() }

    @Sendable func read(_ previous: Int?) -> Shape? {
        dispatchPrecondition(condition: .notOnQueue(.main))
        // The shape as it is when the read begins: a held read brings an old one.
        let (n, shape) = state.withLock { s in s.asked.append(previous); return (s.asked.count, s.shape) }
        if n == 1 { gate?.wait() }
        guard let shape, shape.hash != previous else { return nil }
        return shape
    }
}

func shape(_ n: Int, standard: Bool = true) -> Shape { Shape(hash: n, blob: Data([UInt8(n)]), standard: standard) }

@main
@MainActor
struct Check {
    struct Sent: Equatable { var blob: Data; var standard: Bool }
    private static var sent: [Sent] = []
    private static var passes = 0, fails = 0

    private static func check(_ ok: Bool, _ what: String) {
        if ok { passes += 1; print("ok   \(what)") } else { fails += 1; print("FAIL \(what)") }
    }

    private static func watcher(_ reader: Reader) -> CursorShapeWatcher {
        sent = []
        let w = CursorShapeWatcher(read: reader.read)
        w.onChange = { [weak w] blob, standard in
            dispatchPrecondition(condition: .onQueue(.main))
            // A device that joins during the call gets `current` with its kind: both are the new ones already.
            check(w?.current == blob && w?.currentIsStandard == standard, "a shape goes out with its own kind, kept for a device that joins")
            sent.append(Sent(blob: blob, standard: standard))
        }
        return w
    }

    /// The stream starts, and somebody uses the Mac: the cursor is looked at twenty times a second (CursorPace), whether or
    /// not anybody is at the Mac this check runs on.
    private static func start(_ w: CursorShapeWatcher) {
        w.running = true
        w.used()
    }

    /// Looks again every few milliseconds, on the main queue, until `done` or five seconds.
    private static func until(_ done: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(5)
        while Date() < end {
            if done() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return done()
    }

    static func main() async {
        // A main queue that is held, or polls that never come, fail the check rather than hang it.
        DispatchQueue.global().asyncAfter(deadline: .now() + 60) { print("FAIL the check did not finish"); exit(1) }

        // The author's: the stream stops and another starts while a read is out.
        do {
            let r = Reader(shape(1), holdsFirst: true), w = watcher(r)
            start(w)
            check(await until { r.asked.count == 1 }, "a poll begins a read, off the main queue")
            w.running = false
            r.show(shape(2, standard: false))
            start(w)
            r.release()
            check(await until { r.asked.count >= 3 }, "the polls go on after a read whose shape is thrown away")
            check(sent == [Sent(blob: Data([2]), standard: false)], "the old stream's shape is thrown away, the new one's goes out once: \(sent)")
            check(r.asked.prefix(3).elementsEqual([nil, nil, 2]), "the read after the restart is told nothing, the next one the shape that went out: \(r.asked.prefix(4))")
            w.running = false
        }

        // A read of several polls, as the author's Mac showed (up to a second).
        do {
            let r = Reader(shape(1), holdsFirst: true), w = watcher(r)
            start(w)
            check(await until { r.asked.count == 1 }, "a slow read begins")
            var turns = 0
            let end = Date().addingTimeInterval(0.4)             // eight polls' time
            while Date() < end { turns += 1; w.used(); try? await Task.sleep(for: .milliseconds(5)) }
            check(turns >= 10, "the main queue ran on meanwhile (\(turns) turns)")
            check(r.asked.count == 1 && sent.isEmpty, "no other read waits behind it")
            r.release()
            check(await until { r.asked.count >= 4 }, "the polls go on after it")
            check(r.asked.dropFirst().allSatisfy { $0 == 1 }, "each read after it knows its shape: \(r.asked.prefix(6))")
            check(sent.count == 1, "its shape went out once: \(sent.count)")
            // The same cursor for a while, then another.
            r.show(shape(3, standard: false))
            check(await until { sent.count == 2 }, "a change after reads that found the same shape goes out")
            check(sent.last == Sent(blob: Data([3]), standard: false), "with its kind")
            w.running = false
        }

        // A lock while a read is out: the watcher stops and stays stopped.
        do {
            let r = Reader(shape(1), holdsFirst: true), w = watcher(r)
            start(w)
            check(await until { r.asked.count == 1 }, "a read is out as the Mac locks")
            w.running = false
            r.release()
            try? await Task.sleep(for: .milliseconds(200))
            check(sent.isEmpty && w.current == nil, "nothing read before the lock goes out after it")
            check(r.asked.count == 1, "nothing is read while stopped")
            // The unlock.
            start(w)
            check(await until { sent.count == 1 }, "the shape goes out after the unlock")
            check(r.asked.count >= 2 && r.asked[1] == nil, "from a read of its own")
            w.running = false
        }

        // A restart with the same cursor: the shape goes out again (a device cleared it with its last picture).
        do {
            let r = Reader(shape(4)), w = watcher(r)
            start(w)
            check(await until { sent.count == 1 }, "a shape goes out")
            w.running = false
            start(w)
            check(await until { sent.count == 2 }, "and again after a restart, though it is the same")
            w.running = false
        }

        // No cursor to read (macOS says none): the polls go on until there is one.
        do {
            let r = Reader(nil), w = watcher(r)
            start(w)
            check(await until { r.asked.count >= 3 } && sent.isEmpty, "no cursor: nothing goes out, the polls go on")
            r.show(shape(5))
            check(await until { sent.count == 1 }, "the first one there is goes out")
            w.running = false
        }

        print(fails == 0 ? "ALL PASS (\(passes))" : "\(fails) FAIL, \(passes) pass")
        exit(fails == 0 ? 0 : 1)
    }
}
