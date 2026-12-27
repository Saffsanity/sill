import ApplicationServices
import Foundation
import os

/// Opens Sill again when it is stuck: the one way both watches do it (PrivacyWatchdog behind the black, MainWatch
/// everywhere), and the file that counts it (ReopenPolicy decides). Never on the main thread, which is what is stuck: on
/// the queue of the watch that asks. Every step that may wait has an end, and Sill never ends before its successor started.
/// And after a crash (CrashReopen), with a rule and a record of its own.
package enum Reopener {
    private static let folder = OSAllocatedUnfairLock<URL?>(initialState: nil)
    private static let update = OSAllocatedUnfairLock<(@Sendable () -> Bool)?>(initialState: nil)

    /// Sill.app's: whether an update put this Sill in place and still watches it (AppUpdater's note). Set before the start.
    package static func whileUpdating(_ look: @escaping @Sendable () -> Bool) { update.withLock { $0 = look } }

    /// What MainWatch needs to reopen. `real`: Sill.app itself, by the watchdog's command. A test host with
    /// SILL_TEST_REOPEN=<folder> (TEST ONLY) starts its own binary with its own arguments, its count kept in that folder.
    /// Anything else only says that it does not.
    static func start(real: Bool, testHost: Bool, environment env: [String: String] = ProcessInfo.processInfo.environment,
                      defaults: UserDefaults = .standard) -> MainWatch.Reopening {
        var command: [String]?
        if real {
            command = DarkenPolicy.reopenCommand(bundlePath: Bundle.main.bundleURL.path)
            folder.withLock { $0 = sillFolder }
        } else if testHost, let path = env["SILL_TEST_REOPEN"], path.hasPrefix("/"), let me = Bundle.main.executablePath {
            command = [me] + CommandLine.arguments.dropFirst()
            folder.withLock { $0 = URL(fileURLWithPath: path, isDirectory: true) }
            print("Test watch: process \(getpid()) starts itself again when it is stuck (SILL_TEST_REOPEN).")
        }
        let opens = command
        return MainWatch.Reopening(on: defaults.object(forKey: ReopenPolicy.key) == nil || defaults.bool(forKey: ReopenPolicy.key),
                                   opens: opens != nil,
                                   past: { records().map(\.at) },
                                   updating: { update.withLock { $0 }?() ?? false },
                                   go: { still in opens.map { go($0, dry: !real, still: still) } ?? .notApp })
    }

    /// Ends this Sill once the next one is on its way; back only when it did not. `still`: the main thread is still stuck.
    private static func go(_ command: [String], dry: Bool, still: () -> Bool) -> ReopenPolicy.Stay {
        within(2) { fflush(stdout); HostLog.shared.flush() }
        guard still() else { return .recovered }
        guard remember(.stuck) else { return .unremembered }
        within(3) { LeftBehind.putRight(dry: dry) }
        CrashCatch.hold()       // the next Sill is this one's to open: a crash from here on opens none
        defer { CrashCatch.hold(false) }        // this one stays after all
        do {
            let p = try launch(command)
            // `open` says whether macOS started it; a test host's own copy just runs.
            if command[0] == "/usr/bin/open" {
                let end = DispatchTime.now() + 5
                while p.isRunning, DispatchTime.now() < end { usleep(50_000) }
                if !p.isRunning, p.terminationStatus != 0 { return .notStarted("open ended with \(p.terminationStatus)") }
            }
        } catch { return .notStarted(error.localizedDescription) }
        within(1) { LastRun.Store.quitting(); fflush(stdout); HostLog.shared.flush() }     // Sill ends itself, and has just said why
        _exit(70)
    }

    /// The command that opens Sill again, started (DarkenPolicy.reopenCommand).
    @discardableResult
    static func launch(_ command: [String]) throws -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: command[0])
        p.arguments = Array(command.dropFirst())
        try p.run()
        return p
    }

    /// Runs `body` on another thread and waits for it, `seconds` at most: what it waits on may be what is stuck.
    private static func within(_ seconds: Double, _ body: @escaping @Sendable () -> Void) {
        let done = DispatchSemaphore(value: 0)
        Thread.detachNewThread { body(); done.signal() }
        _ = done.wait(timeout: .now() + seconds)
    }

    // MARK: The count

    /// ~/Library/Application Support/Sill/reopenings; none on a host that never reopens.
    private static var file: URL? { folder.withLock { $0 }?.appendingPathComponent("reopenings") }

    private static func records() -> [ReopenPolicy.Record] {
        guard let file, let handle = try? FileHandle(forReadingFrom: file) else { return [] }
        defer { try? handle.close() }
        return ReopenPolicy.records(String(decoding: (try? handle.read(upToCount: 4096)) ?? Data(), as: UTF8.self))
    }

    /// One more, on the disk before this returns true.
    @discardableResult
    static func remember(_ why: ReopenPolicy.Record.Why) -> Bool {
        guard let file else { return false }
        let r = ReopenPolicy.Record(at: Date().timeIntervalSince1970, why: why, owed: LeftBehind.owed)
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(ReopenPolicy.text(records(), adding: r).utf8).write(to: file, options: .atomic)
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.synchronize()
        } catch { return false }
        return records().last?.text == r.text
    }

    /// At a launch: whether Sill made it itself, its line, and what the Sill before it owed this Mac's lock.
    static func launched() -> (line: String?, owed: Bool?) {
        let past = records(), now = Date().timeIntervalSince1970
        if let r = crash.withLock({ $0 }) { return (CrashReopenPolicy.openedLine(r.signal, time: CrashReopen.time(r.crashed)), r.owed) }
        guard let r = ReopenPolicy.launched(past, now: now) else { return (nil, nil) }
        return (r.why == .stuck ? ReopenPolicy.openedLine(ReopenPolicy.counted(past.map(\.at), now: now)) : nil, r.owed)
    }

    // MARK: After a crash

    /// ~/Library/Application Support/Sill.
    private static var sillFolder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("Sill", isDirectory: true)
    }
    /// The crash this Sill was opened after, if it was.
    private static let crash = OSAllocatedUnfairLock<CrashReopenPolicy.Record?>(initialState: nil)

    /// Sill.app's, first thing at its launch and on the main thread, with the log open: should it crash, it opens itself again,
    /// once. Off for a run with the stuck Sill's own hidden default (ReopenPolicy.key).
    package static func armForCrash(defaults: UserDefaults = .standard) {
        guard let folder = sillFolder, let program = Bundle.main.executablePath, DarkenPolicy.reopenCommand(bundlePath: Bundle.main.bundleURL.path) != nil else { return }
        let r = CrashReopenPolicy.launched(CrashReopen.record(in: folder), now: Date().timeIntervalSince1970)
        CrashReopen.forget(in: folder)      // it was for this launch alone: the next one may be a person's
        crash.withLock { $0 = r }
        guard defaults.object(forKey: ReopenPolicy.key) == nil || defaults.bool(forKey: ReopenPolicy.key) else { return }
        let asked = CrashReopenPolicy.Asked(pid: getpid(), started: CrashReopen.uptime(), opened: r != nil, log: HostLog.shared.fileURL?.path ?? "")
        CrashCatch.arm(program: program, asked: asked, environment: ["PATH=/usr/bin:/bin:/usr/sbin:/sbin", "HOME=\(NSHomeDirectory())"])
    }

    /// Sill ends in order (LastRun.Store.quitting, AppDelegate): a crash on the way out opens nothing.
    package static func quits() { CrashCatch.hold() }

    /// The argument that makes a Sill the one a crash started.
    package static var afterCrashWord: String { CrashReopenPolicy.Asked.word }

    /// `Sill --after-crash …`: opens Sill again or says why not. False for arguments no Sill wrote.
    package static func afterCrash(_ arguments: [String], updating: () -> Bool, open: () -> Bool) -> Bool {
        guard let asked = CrashReopenPolicy.Asked(Array(arguments.dropFirst())), let folder = sillFolder,
              var command = DarkenPolicy.reopenCommand(bundlePath: Bundle.main.bundleURL.path) else { return false }
        // Without its windows of before (Sill has none to bring back): after crashes macOS may ask at the launch whether to
        // reopen them, and until somebody at this Mac answers, no device gets in.
        command.insert("-F", at: 1)
        HostLog.shared.configure(keepLines: 0, fileURL: asked.log.isEmpty ? nil : URL(fileURLWithPath: asked.log))
        _ = CrashReopen.run(asked, command: command, folder: folder, updating: updating, open: open)
        HostLog.shared.flush()
        return true
    }
}

/// What Sill would leave behind on this Mac if it ended now, noted by the main actor as it changes and kept where any thread
/// can read it, for an end that cannot ask a stuck main thread: the keys and buttons devices hold down, the windows Sill
/// sized for a device, and whether the lock when the last device leaves is owed. (The window on Sill's own display is
/// VirtualStage.emergencyRestore's; the displays, the black and the camera's feed go with the process.)
enum LeftBehind {
    private struct State {
        var keys: Set<UInt16> = []
        var left = false
        var right = false
        var windows: [(AXUIElement, WindowRestore.Record)] = []
        var owed: Bool?
    }
    private static let state = OSAllocatedUnfairLock(uncheckedState: State())

    static func key(_ virtualKey: UInt16, down: Bool) {
        state.withLockUnchecked { if down { $0.keys.insert(virtualKey) } else { $0.keys.remove(virtualKey) } }
    }
    static func posted(_ type: CGEventType) {
        switch type {
        case .leftMouseDown, .leftMouseUp: state.withLockUnchecked { $0.left = type == .leftMouseDown }
        case .rightMouseDown, .rightMouseUp: state.withLockUnchecked { $0.right = type == .rightMouseDown }
        default: break
        }
    }
    static func windows(_ w: [(AXUIElement, WindowRestore.Record)]) { state.withLockUnchecked { $0.windows = w } }
    static func owes(_ away: Bool?) {
        state.withLockUnchecked { $0.owed = away }
        CrashCatch.owes(away)
    }
    static var owed: Bool? { state.withLockUnchecked { $0.owed } }

    /// Puts it right, from any thread but the main one, and says what. `dry`: a test host posts and moves nothing.
    static func putRight(dry: Bool) {
        let s = state.withLockUnchecked { s in defer { s.keys = []; s.left = false; s.right = false; s.windows = [] }; return s }
        var moved = 0
        if !dry {
            // The modifiers last, as KeyStrokes.releaseAll: 54 to 63 on every Mac keyboard.
            let modifiers = s.keys.filter { (54...63).contains($0) }
            for key in s.keys.subtracting(modifiers).sorted() + modifiers.sorted() {
                let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false)
                up?.flags = []
                up?.post(tap: .cghidEventTap)
            }
            let at = CGEvent(source: nil)?.location ?? .zero
            if s.left { CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: at, mouseButton: .left)?.post(tap: .cghidEventTap) }
            if s.right { CGEvent(mouseEventSource: nil, mouseType: .rightMouseUp, mouseCursorPosition: at, mouseButton: .right)?.post(tap: .cghidEventTap) }
            for (window, record) in s.windows {
                guard let now = WindowSizer.frame(of: window) else { continue }
                switch WindowRestore.decide(record, current: now, fullScreen: WindowSizer.isFullScreen(window), area: nil) {
                case .restore(let frame, _), .settle(let frame): if WindowSizer.put(window, at: frame) { moved += 1 }
                case .gone, .home, .leave: break
                }
            }
            VirtualStage.emergencyRestore()
        }
        if let line = ReopenPolicy.putBackLine(keys: s.keys.count, buttons: (s.left ? 1 : 0) + (s.right ? 1 : 0), windows: moved, dry: dry) { print(line) }
    }
}
