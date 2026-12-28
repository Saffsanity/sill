import Darwin
import Foundation

// Sill for Mac opens itself again after a crash, once and not again within a minute (Noah, 2026-12-27; run.sh says what is
// checked). This program is also the crashing one, the one a crash starts, and the one that waits for the end of another:
// each a run of itself with a first argument. A crash here is real up to the handler and ends there by `_exit(0)`.

typealias P = CrashReopenPolicy
setvbuf(stdout, nil, _IOLBF, 0)
let me = CommandLine.arguments[0]

func append(_ line: String, to path: String) {
    let fd = open(path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
    _ = line.withCString { write(fd, $0, strlen($0)) }
    close(fd)
}

// MARK: The other runs of this program

@inline(never) func deep(_ n: Int) -> Int { n &* 3 == -7 ? n : deep(n &+ 1) &+ Int(getpid()) }
@inline(never) func fault() { UnsafeMutablePointer<Int>(bitPattern: 0x10)!.pointee = 1 }
@inline(never) func trap() { let none: [Int] = []; print(none[Int(getpid())]) }

/// What a crash started: its arguments, and what it has of the one that crashed.
if CommandLine.arguments.count > 1, CommandLine.arguments[1] == P.Asked.word {
    let a = Array(CommandLine.arguments.dropFirst())
    let open = (3..<64).filter { fcntl($0, F_GETFD) != -1 }.count
    var mask = sigset_t()
    pthread_sigmask(SIG_BLOCK, nil, &mask)
    let term = signal(SIGTERM, SIG_DFL).map { unsafeBitCast($0, to: Int.self) } ?? 0
    if let asked = P.Asked(a) {
        append("\(asked.pid) \(asked.signal) \(asked.opened) \(asked.owed.map { "\($0)" } ?? "nil") session \(getsid(0) == getpid()) open \(open) blocked \(mask) term \(term) home \(getenv("HOME") != nil) uptime \(CrashReopen.uptime() - asked.started < 5)\n", to: asked.log)
    }
    exit(0)
}

if CommandLine.arguments.count > 1, CommandLine.arguments[1] == "crash" {
    let how = CommandLine.arguments[2], log = CommandLine.arguments[3], program = CommandLine.arguments[4]
    alarm(20)
    signal(SIGTERM, SIG_IGN)                                // as Sill has it, and none of the next one's business
    _ = open("/dev/null", O_RDONLY)                         // nor its files
    CrashCatch.owes(true)                                   // before the arming: nothing to write to yet
    let armed = CrashCatch.arm(program: program, asked: .init(pid: getpid(), started: CrashReopen.uptime(), opened: how == "null", log: log),
                               environment: ["HOME=/"], ends: { _ in _exit(0) })
    guard armed, !CrashCatch.arm(program: program, asked: .init(pid: 9, started: 0, opened: true, log: log), environment: []) else { _exit(3) }
    switch how {
    case "null": fault()
    case "trap": CrashCatch.owes(false); trap()
    case "overflow": print(deep(1))
    case "abort": CrashCatch.owes(false); CrashCatch.owes(nil); abort()
    case "exception": NSException(name: .genericException, reason: "the check's").raise()
    case "queue": DispatchQueue.global().async { fault() }
    case "kill": kill(getpid(), SIGSEGV)
    case "bus": kill(getpid(), SIGBUS)
    case "ill": kill(getpid(), SIGILL)
    case "fpe": kill(getpid(), SIGFPE)
    case "sys": kill(getpid(), SIGSYS)
    case "held": CrashCatch.hold(); fault()
    case "freed": CrashCatch.hold(); CrashCatch.hold(false); CrashCatch.owes(true); fault()
    case "replaced":
        try! Data(contentsOf: URL(fileURLWithPath: program)).write(to: URL(fileURLWithPath: program), options: .atomic)
        fault()
    case "grown": append("x", to: program); fault()
    case "removed": unlink(program); fault()
    case "many":
        for _ in 0..<8 { Thread.detachNewThread { fault() } }
    case "quit": signal(SIGTERM, SIG_DFL); kill(getpid(), SIGTERM)
    case "forced": kill(getpid(), SIGKILL)
    case "exit": exit(0)
    default: _exit(4)
    }
    sleep(10)
    _exit(5)
}

/// waits N FILE SIGNAL AGAIN WITHIN: a parent that ends in its own way (`how`), and its child, which waits for it.
if CommandLine.arguments.count > 1, CommandLine.arguments[1] == "parent" {
    let how = CommandLine.arguments[2], file = CommandLine.arguments[3]
    alarm(20)
    if how == "deaf" { signal(SIGTERM, SIG_IGN) }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: me)
    p.arguments = ["waiter", String(getpid()), file, how == "leaves" ? "3" : "0.5", "2"]
    try! p.run()
    if how == "leaves" { usleep(400_000); _exit(0) }
    if how == "deaf" { sleep(4); _exit(0) }
    sleep(15)
    _exit(0)
}
if CommandLine.arguments.count > 1, CommandLine.arguments[1] == "waiter" {
    alarm(20)
    let from = CrashReopen.uptime()
    let gone = CrashReopen.wait(for: pid_t(CommandLine.arguments[2])!, signal: SIGTERM, again: Double(CommandLine.arguments[4])!, within: Double(CommandLine.arguments[5])!)
    append(String(format: "%d %.2f\n", gone ? 1 : 0, CrashReopen.uptime() - from), to: CommandLine.arguments[3])
    _exit(0)
}

// MARK: The check

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if !ok { failures += 1; print("FAIL: \(what())") }
}

let env = ProcessInfo.processInfo.environment
let scratch = URL(fileURLWithPath: env["SILL_CHECK_SCRATCH"] ?? NSTemporaryDirectory() + "crash-reopen-\(getpid())", isDirectory: true)
try! FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)

// The decision.
func act(_ signal: Int32 = SIGSEGV, gone: Bool = true, opened: Bool = false, ran: Double = 3600, updating: Bool = false, open: Bool = false,
         past: [Double] = [], wall: Double = 100_000) -> P.Act {
    P.judge(.init(signal: signal, gone: gone, opened: opened, ran: ran, updating: updating, open: open, past: past, wall: wall))
}
do {
    for s in [SIGSEGV, SIGBUS, SIGILL, SIGABRT, SIGTRAP, SIGFPE, SIGSYS] { check(act(s) == .reopen(1), "a crash opens Sill again: \(s)") }
    for s in [SIGTERM, SIGKILL, SIGINT, SIGHUP, SIGQUIT, SIGPIPE, SIGXCPU, SIGUSR1, 0, -1] { check(act(s) == .stay(.notACrash), "no crash, no reopening: \(s)") }
    check(act(ran: 0) == .reopen(1) && act(ran: 5) == .reopen(1), "the first crash opens Sill again however soon after the launch it comes")
    for ran in [0, 0.5, 27, 59.9] { check(act(opened: true, ran: ran) == .stay(.again(ran)), "not again within a minute: \(ran)") }
    for ran in [60, 60.1, 3600] { check(act(opened: true, ran: ran) == .reopen(1), "after a full minute a crash is a new one: \(ran)") }
    check(act(opened: true, ran: .nan) == .stay(.again(0)) && act(opened: true, ran: -4) == .stay(.again(0)), "a time that can't be is no full minute")
    check(act(gone: false) == .stay(.stillThere), "never beside a Sill that is still there")
    check(act(updating: true) == .stay(.update), "an update that proves itself is its watcher's")
    check(act(open: true) == .stay(.open), "never beside another Sill")
    check(act(SIGTERM, opened: true, ran: 1, updating: true) == .stay(.notACrash), "a signal that is no crash first")
    check(P.minute == 60 && P.launchedWithin == 60 && P.goneWithin == 30 && P.againAfter == 1, "the times")

    // A Sill that crashes again and again after `ran` seconds of a life, from a person's opening: how often it opens itself.
    func lives(_ ran: Double) -> Int {
        var opened = false, n = 0
        while n < 50, act(opened: opened, ran: ran) == .reopen(1) { opened = true; n += 1 }
        return n
    }
    for ran in [0, 1, 30, 59.99] { check(lives(ran) == 1, "crashing at \(ran) s each time, it opens itself once: \(lives(ran))") }

    // The bound: three in an hour, whatever each was for (the file has them all, ReopenCount).
    check(act(past: [99_000, 99_100]) == .reopen(3), "the third in an hour")
    check(act(past: [99_000, 99_100, 99_200]) == .stay(.bound), "never a fourth")
    check(act(opened: true, ran: 61, past: [99_000, 99_100, 99_200]) == .stay(.bound), "nor when each had run its full minute")
    check(act(past: [96_400, 99_100, 99_200]) == .reopen(3) && act(past: [96_401, 99_100, 99_200]) == .stay(.bound), "an hour old no longer counts, a second less does")
    check(act(past: [99_998, 99_999, 100_000]) == .stay(.bound) && act(past: [200_000, 200_001, 200_002]) == .reopen(1), "this moment counts, a clock set back since doesn't")
    check(act(opened: true, ran: 5, past: [99_000, 99_100, 99_994]) == .stay(.again(5)), "crashed again at once: that is the reason said")

    // A Sill that crashes `ran` seconds after each opening, for a day; when it stays closed, a person opens it `later`.
    typealias K = ReopenPolicy
    func day(_ ran: Double, later: Double, stuckToo: Bool = false) -> [Double] {
        var kept: [K.Record] = [], all: [Double] = [], opened = false, t = 1_000_000.0, turn = 0
        while t < 1_086_400 {
            t += ran
            turn += 1
            if stuckToo, turn % 2 == 0 {
                guard case .reopen = K.judge(.init(stuck: 60, limit: 60, past: kept.map(\.at), wall: t)) else { t += later; opened = false; continue }
                kept = K.records(K.text(kept, adding: .init(at: t, why: .stuck, owed: nil)))
                opened = false
            } else {
                guard case .reopen = act(opened: opened, ran: ran, past: kept.map(\.at), wall: t) else { t += later; opened = false; continue }
                kept = K.records(K.text(kept, adding: .init(at: t, why: .crash, owed: nil)))
                opened = true
            }
            all.append(t)
        }
        return all
    }
    func most(_ all: [Double]) -> Int { all.map { a in all.filter { $0 >= a && $0 - a < 3600 }.count }.max() ?? 0 }
    for ran in [61.0, 75, 600, 1199] {
        let crashes = day(ran, later: 1), both = day(ran, later: 1, stuckToo: true)
        check(most(crashes) == 3 && most(both) == 3, "crashing \(ran) s after each opening: \(most(crashes)) in an hour, \(most(both)) with every other one stuck")
        check(crashes.count > 48, "and an hour later it opens itself again: \(crashes.count) in a day")
    }
}

// What the crashed Sill hands over.
do {
    var g = SystemRandomNumberGenerator()
    for _ in 0..<2000 {
        let a = P.Asked(pid: .random(in: 2...99999, using: &g), started: (Double.random(in: 0...9e6, using: &g) * 1000).rounded() / 1000, opened: .random(using: &g),
                        log: ["", "/a b/Sill.log", "/Ä/ü.log"].randomElement()!, signal: .random(in: 0...31, using: &g), owed: [nil, true, false].randomElement()!)
        check(P.Asked(a.arguments) == a, "there and back: \(a)")
        check(a.arguments[P.Asked.signalAt].utf8.count == 2 && a.arguments[P.Asked.owedAt].utf8.count == 1, "the two places a crash fills in keep their size")
    }
    let good = P.Asked(pid: 77, started: 12.5, opened: true, log: "/l", signal: 11, owed: false).arguments
    check(good == ["--after-crash", "77", "12.500", "opened", "/l", "11", "h"], "the arguments: \(good)")
    check(P.Asked(Array(good.dropLast())) == nil && P.Asked(good + [""]) == nil && P.Asked([]) == nil, "seven, no more and no less")
    for (i, bad) in [(0, "--pair-code"), (1, "1"), (1, "0"), (1, "-5"), (1, "x"), (2, "nan"), (2, "inf"), (2, "-1"), (3, ""), (3, "yes"), (4, "Sill.log"), (5, "x"), (6, ""), (6, "x")] {
        var a = good
        a[i] = bad
        check(P.Asked(a) == nil, "no Sill wrote \(bad.debugDescription) at \(i)")
    }
}

// The record.
do {
    for owed in [nil, true, false] as [Bool?] {
        let r = P.Record(at: 1_798_400_000.25, crashed: 1_798_399_998.5, signal: SIGTRAP, owed: owed)
        check(P.Record(r.text) == r, "a record there and back: \(r.text)")
    }
    let r = P.Record(at: 1000, crashed: 998, signal: SIGSEGV, owed: true)
    check(r.text == "1000.000 998.000 11 away\n", "its text: \(r.text)")
    for bad in ["", "1000 998 11", "1000 998 11 away x", "nan 998 11 away", "1000 inf 11 away", "1000 998 15 away", "1000 998 x away", "1000 998 11 no", "x 998 11 away"] {
        check(P.Record(bad) == nil, "no record: \(bad.debugDescription)")
    }
    check(P.launched(r, now: 1000) == r && P.launched(r, now: 1060) == r, "the launch it was written for")
    check(P.launched(r, now: 1060.1) == nil && P.launched(r, now: 999.9) == nil && P.launched(nil, now: 1000) == nil, "any other launch is a person's")
}

// The lines.
do {
    let t = "14:02:11"
    check(P.goLine(SIGSEGV, time: t, 2) == "Watch: Sill crashed (SIGSEGV at 14:02:11) and opens itself again now (2 of at most 3 in an hour).", P.goLine(SIGSEGV, time: t, 2))
    let opened = P.openedLine(SIGTRAP, time: t)
    check(opened.contains("opened itself again, once") && opened.contains("SIGTRAP at 14:02:11") && opened.contains("within a minute, it stays closed until you open it."), opened)
    let stays: [P.Stay] = [.stillThere, .open, .update, .again(27.9), .unremembered, .notStarted("open ended with 1"), .bound]
    let lines = stays.map { P.stayLine($0, SIGABRT, time: t) ?? "" }
    check(Set(lines).count == stays.count && lines.allSatisfy { $0.hasPrefix("Watch: Sill crashed (SIGABRT at 14:02:11)") && $0.hasSuffix(".") }, "each reason its line, with what and when: \(lines)")
    check(lines[3].contains(", 27 s after it had opened itself again.") && lines[3].contains("stays closed until you open it"), lines[3])
    check(lines[0].contains("30 s later") && lines[5].contains("(open ended with 1)"), "\(lines[0]) \(lines[5])")
    check(lines[6].contains("opened itself again 3 times in the last hour, after a crash or because it was stuck.") && lines[6].contains("stays closed until you open it"), lines[6])
    check(P.stayLine(.notACrash, SIGTERM, time: t) == nil, "nothing said of no crash")
    check(!lines.contains { $0.contains("\n") }, "one line each")
}

/// The real parts only after rules that hold: with a signal left out of `names` a process of this check would crash for macOS too.
func over() -> Never {
    try? FileManager.default.removeItem(at: scratch)
    print("\(checks) checks, \(failures) failed")
    exit(failures == 0 ? 0 : 1)
}
if failures > 0 { over() }
let onlyWiring = env["SILL_CHECK_ONLY"] == "wiring"

// The handler, for real.
func run(_ arguments: [String]) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: me)
    p.arguments = arguments
    p.standardError = FileHandle.nullDevice
    try! p.run()
    p.waitUntilExit()
    return p.terminationReason == .exit ? p.terminationStatus : -p.terminationStatus
}
/// The lines at `path` once there is one, or after `most` seconds; and then whether more come.
func lines(_ path: String, most: Double) -> [String] {
    let end = Date().addingTimeInterval(most)
    func now() -> [String] { ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
    while now().isEmpty, Date() < end { usleep(20_000) }
    usleep(200_000)
    return now()
}
func crash(_ how: String) -> (end: Int32, told: [String]) {
    let log = scratch.appendingPathComponent("told-\(how)").path, program = scratch.appendingPathComponent("program-\(how)").path
    try? FileManager.default.removeItem(atPath: log)
    try! FileManager.default.copyItem(atPath: me, toPath: program)
    defer { try? FileManager.default.removeItem(atPath: program) }
    let end = run(["crash", how, log, program])
    let nothing = ["held", "replaced", "grown", "removed", "quit", "forced", "exit"].contains(how)
    return (end, lines(log, most: nothing ? 0.8 : 15))
}
if !onlyWiring {
    let expected: [(String, Int32, String)] = [
        ("null", SIGSEGV, "true nil"), ("trap", SIGTRAP, "false false"), ("overflow", SIGSEGV, "false nil"), ("abort", SIGABRT, "false nil"),
        ("exception", SIGABRT, "false nil"), ("queue", SIGSEGV, "false nil"), ("kill", SIGSEGV, "false nil"), ("bus", SIGBUS, "false nil"),
        ("ill", SIGILL, "false nil"), ("fpe", SIGFPE, "false nil"), ("sys", SIGSYS, "false nil"), ("freed", SIGSEGV, "false true"), ("many", SIGSEGV, "false nil"),
    ]
    for (how, signal, what) in expected {
        let (end, told) = crash(how)
        // Swift's trap is an illegal instruction on an Intel Mac.
        let named = told.first.map { $0.contains(" \(signal) \(what) ") || (how == "trap" && $0.contains(" \(SIGILL) \(what) ")) } ?? false
        check(end == 0 && told.count == 1 && named, "\(how): one process started, told of signal \(signal) and \(what); it ended with \(end): \(told)")
        check(told.first?.hasSuffix("session true open 0 blocked 0 term 0 home true uptime true") == true, "\(how): with a session of its own, nothing of the crashed one's, and its clock: \(told)")
    }
    for (how, end) in [("held", 0), ("replaced", 0), ("grown", 0), ("removed", 0), ("quit", -SIGTERM), ("forced", -SIGKILL), ("exit", 0)] as [(String, Int32)] {
        let got = crash(how)
        check(got.end == end && got.told.isEmpty, "\(how): nothing started; it ended with \(got.end): \(got.told)")
    }
}

// The wait for the end of the crashed one, for real.
if !onlyWiring {
    func waited(_ how: String) -> [Double] {
        let file = scratch.appendingPathComponent("waited-\(how)").path
        _ = run(["parent", how, file])
        return lines(file, most: 10).first?.split(separator: " ").compactMap { Double($0) } ?? []
    }
    let leaves = waited("leaves"), stays = waited("stays"), deaf = waited("deaf")
    check(leaves.first == 1 && leaves.last! < 2.5, "one that ends by itself: gone as it ends, \(leaves)")
    check(stays.first == 1 && stays.last! >= 0.49 && stays.last! < 1.9, "one that is still there gets its signal once more: \(stays)")
    check(deaf.first == 0 && deaf.last! >= 1.9, "one that does not end is still there: \(deaf)")
    check(CrashReopen.wait(for: 1_999_999, signal: SIGTERM), "one that is not its parent is gone")
    // Its number may be another process's by then: that one is neither waited for nor sent anything.
    let other = Process()
    other.executableURL = URL(fileURLWithPath: "/bin/sleep")
    other.arguments = ["20"]
    try! other.run()
    let from = CrashReopen.uptime(), gone = CrashReopen.wait(for: other.processIdentifier, signal: SIGTERM, again: 3, within: 4), took = CrashReopen.uptime() - from
    check(gone && took < 1.5 && other.isRunning, "nor is another process with its number waited for: \(gone), \(took) s, left alone \(other.isRunning)")
    other.terminate()
}

// The short run after a crash, whole, with a folder and a command of its own.
if !onlyWiring {
    func whole(_ name: String, signal: Int32 = SIGSEGV, opened: Bool = false, ran: Double = 5, command: [String]? = nil, updating: Bool = false, open: Bool = false,
               gone: Bool = true, folder made: URL? = nil) -> (act: P.Act, record: P.Record?, opened: P.Record?, asked: Int) {
        let folder = made ?? scratch.appendingPathComponent("folder-\(name)", isDirectory: true)
        // The command copies the record: there before the next Sill opens, and what that one will read.
        let copy = scratch.appendingPathComponent("copy-\(name)")
        var asks = 0
        let act = CrashReopen.run(.init(pid: 2, started: CrashReopen.uptime() - ran, opened: opened, log: "", signal: signal, owed: true),
                                  command: command ?? ["/bin/cp", CrashReopen.file(in: folder).path, copy.path], folder: folder,
                                  updating: { asks += 1; return updating }, open: { asks += 1; return open }, wait: { _ in gone })
        return (act, CrashReopen.record(in: folder), (try? String(contentsOf: copy, encoding: .utf8)).flatMap { P.Record($0) }, asks)
    }
    let first = whole("first")
    let now = Date().timeIntervalSince1970
    check(first.act == .reopen(1) && first.opened != nil && first.opened == first.record && first.asked == 2, "opened again, written down before: \(first)")
    check(first.opened.map { $0.signal == SIGSEGV && $0.owed == true && abs($0.at - now) < 5 && $0.crashed <= $0.at && P.launched($0, now: now) != nil } == true, "with what it crashed of, when, and the lock owed: \(first)")
    let old = whole("old", opened: true, ran: 61)
    check(old.act == .reopen(1) && old.opened != nil, "a minute later it is a new crash: \(old)")
    for (name, w, why) in [("again", whole("again", opened: true, ran: 20), 20.0)] {
        guard case .stay(.again(let ran)) = w.act else { check(false, "\(name): \(w)"); continue }
        check(abs(ran - why) < 2 && w.record == nil && w.opened == nil, "within the minute it stays closed: \(w)")
    }
    check(whole("update", updating: true).act == .stay(.update) && whole("open", open: true).act == .stay(.open), "not when something else opens one")
    let there = whole("there", gone: false)
    check(there.act == .stay(.stillThere) && there.asked == 0 && there.opened == nil, "not beside one that is still there: \(there)")
    let fails = whole("fails", command: ["/usr/bin/false"]), missing = whole("missing", command: ["/nothing/here"])
    check(fails.act == .stay(.notStarted("open ended with 1")) && fails.record == nil, "a Sill that did not open: the next launch is a person's: \(fails)")
    if case .stay(.notStarted) = missing.act { check(missing.record == nil, "nor is one that can't be: \(missing)") } else { check(false, "\(missing)") }
    // A folder that can't be written: no record, so nothing opens.
    let file = scratch.appendingPathComponent("a-file")
    try! Data("x".utf8).write(to: file)
    let unwritten = whole("unwritten", command: ["/usr/bin/touch", scratch.appendingPathComponent("opened-unwritten").path], folder: file.appendingPathComponent("in"))
    check(unwritten.act == .stay(.unremembered) && !FileManager.default.fileExists(atPath: scratch.appendingPathComponent("opened-unwritten").path), "not written down, not opened: \(unwritten)")
    check(whole("none", signal: SIGTERM).act == .stay(.notACrash), "no crash, nothing")

    // The count, one file for both: what a stuck Sill wrote counts here, and what a crash writes counts there.
    typealias K = ReopenPolicy
    func counted(_ name: String, _ past: [(ago: Double, why: K.Record.Why)]) -> URL {
        let folder = scratch.appendingPathComponent("folder-\(name)", isDirectory: true)
        for p in past { check(ReopenCount.remember(.init(at: Date().timeIntervalSince1970 - p.ago, why: p.why, owed: nil), in: folder), "written down: \(p)") }
        return folder
    }
    check(ReopenCount.file(in: scratch).lastPathComponent == "reopenings", "the file a stuck Sill has counted in all along")
    let third = counted("third", [(900, .stuck), (300, .dark)])
    let thirdRun = whole("third", folder: third), kept = ReopenCount.records(in: third)
    check(thirdRun.act == .reopen(3) && thirdRun.opened != nil, "the third in an hour, two of them a stuck Sill's: \(thirdRun)")
    check(kept.map(\.why) == [.stuck, .dark, .crash] && kept.last?.owed == true && abs((kept.last?.at ?? 0) - Date().timeIntervalSince1970) < 5, "counted with them: \(kept)")
    let fourth = whole("fourth", opened: true, ran: 70, folder: third)
    check(fourth.act == .stay(.bound) && fourth.opened == nil && fourth.record == nil && ReopenCount.records(in: third).count == 3, "the fourth stays closed, and counts for nothing: \(fourth)")
    check(K.judge(.init(stuck: 60, limit: 60, past: kept.map(\.at), wall: Date().timeIntervalSince1970)) == .stay(.bound), "nor does a stuck one open itself then")
    let later = whole("later", folder: counted("later", [(3700, .crash), (3650, .stuck), (3601, .crash)]))
    check(later.act == .reopen(1) && later.opened != nil, "an hour later it opens itself again: \(later)")
    // A count that can't be written down is as bad as no record.
    let blocked = scratch.appendingPathComponent("folder-blocked", isDirectory: true), touched = scratch.appendingPathComponent("opened-blocked").path
    try! FileManager.default.createDirectory(at: ReopenCount.file(in: blocked).appendingPathComponent("in"), withIntermediateDirectories: true)
    check(whole("blocked", command: ["/usr/bin/touch", touched], folder: blocked).act == .stay(.unremembered) && !FileManager.default.fileExists(atPath: touched), "not counted, not opened")
}

// The wiring, read as text.
if let path = env["SILL_CHECK_ROOT"] {
    let root = URL(fileURLWithPath: path)
    func source(_ p: String) -> String { (try? String(contentsOf: root.appendingPathComponent(p), encoding: .utf8)) ?? "" }
    func part(_ text: String, from: String, to: String) -> String {
        guard let a = text.range(of: from), let b = text.range(of: to, range: a.upperBound..<text.endIndex) else { return "" }
        return String(text[a.lowerBound..<b.lowerBound])
    }
    func inOrder(_ text: String, _ steps: [String]) -> Bool {
        var at = text.startIndex
        for s in steps { guard let r = text.range(of: s, range: at..<text.endIndex) else { return false }; at = r.upperBound }
        return true
    }
    let main = source("Sources/SillMenuBar/main.swift"), after = source("Sources/SillMenuBar/AfterCrash.swift"), reopener = source("Sources/SillHost/Reopener.swift")
    let catching = source("Sources/SillHost/CrashCatch.swift")
    let handler = part(catching, from: "    private static let caught:", to: "\n    }\n}").split(separator: "\n").filter { !$0.drop(while: { $0 == " " }).hasPrefix("//") }.joined(separator: "\n")
    check(catching.contains("        sigaltstack(&stack, nil)\n") && catching.contains("            a.sa_flags = SA_SIGINFO | SA_ONSTACK\n") && catching.contains("            sigfillset(&a.sa_mask)\n"), "a stack of its own for the main thread's overflow, and no signal inside the handler")
    let reader = main.range(of: "AppArgument.read("), short = main.range(of: "\nAfterCrash.runIfAsked()\n")
    check(reader != nil && short != nil && short!.upperBound <= reader!.lowerBound && inOrder(main, ["\nAfterCrash.runIfAsked()\n", "\nHostLog.shared.configure(", "\nAfterCrash.arm()\n", "\nlet app = NSApplication.shared\n"]),
          "the run after a crash ends before the arguments are read, which would refuse it, and before the app and its log; the watch is set before the app runs")
    check(after.contains("        guard AppModel.bundled else { exit(2) }\n") && after.contains("        if AppModel.bundled { Reopener.armForCrash() }\n"), "Sill.app only")
    check(after.contains("updating: { UpdateInstaller.readNote(AppUpdater.pendingNote) != nil }"), "an update's watcher asked, as for a stuck Sill")
    check(after.contains("excluding: getpid())\n                .contains { $0.uid == getuid() && ProcessLife.parent(of: $0.pid) == 1 }"), "another Sill: this account's, and one macOS opened")
    // The handler: nothing after its own process but the crash itself.
    check(CrashReopenPolicy.names.allSatisfy { handler.contains("signal(\($0.name), SIG_DFL)") }, "every signal's own end back before the crash goes on")
    check(inOrder(handler, ["os_unfair_lock_trylock(m.first)", "posix_spawn(", "signal(SIGSEGV, SIG_DFL)", "if let ends = m.ends { ends(sig); return }", "if let info, info.pointee.si_pid != 0 { pthread_kill(pthread_self(), sig) }"]),
          "one process, then the crash as it was, a sent signal sent again")
    check(!["print(", "String", "Array", "[Int32]", "for ", "Data", "\\(", "DispatchQueue"].contains { handler.contains($0) }, "nothing in it that allocates")
    // Every orderly end, and a stuck Sill's.
    check(source("Sources/SillHost/LastRunStore.swift").contains("        package static func quitting() {\n            Reopener.quits()\n") && reopener.contains("    package static func quits() { CrashCatch.hold() }\n"), "a crash on the way out opens nothing")
    check(source("Sources/SillMenuBar/AppDelegate.swift").contains("        terminating = true\n        Reopener.quits()"), "from the moment a person quits")
    let go = part(reopener, from: "    private static func go(_ command: [String]", to: "\n    }\n")
    check(inOrder(go, ["guard remember(.stuck)", "        CrashCatch.hold()", "        defer { CrashCatch.hold(false) }", "try launch(command)", "_exit(70)"]),
          "a stuck Sill opens the next one itself: a crash in between opens no second")
    check(reopener.contains("        state.withLockUnchecked { $0.owed = away }\n        CrashCatch.owes(away)\n"), "the lock owed kept where a crash can hand it over")
    let arm = part(reopener, from: "    package static func armForCrash(", to: "\n    }\n")
    check(inOrder(arm, ["CrashReopenPolicy.launched(CrashReopen.record(in: folder)", "CrashReopen.forget(in: folder)", "defaults.object(forKey: ReopenPolicy.key) == nil || defaults.bool(forKey: ReopenPolicy.key)", "opened: r != nil", "CrashCatch.arm("]),
          "the record read once and gone; off with the stuck Sill's own default")
    let launched = part(reopener, from: "    static func launched()", to: "\n    }\n")
    check(inOrder(launched, ["if let r = crash.withLock({ $0 }) { return (CrashReopenPolicy.openedLine(r.signal", "r.owed) }", "ReopenPolicy.launched("]), "the next Sill says it, and takes over the lock owed")
    check(reopener.contains("folder.withLock { $0 }.map { ReopenCount.records(in: $0) } ?? []") && reopener.contains("return ReopenCount.remember(") && reopener.contains("folder.withLock { $0 = sillFolder }"),
          "a stuck Sill counts in the same file, in the same folder")
    let run = part(reopener, from: "    package static func afterCrash(", to: "\n    }\n")
    check(inOrder(run, ["DarkenPolicy.reopenCommand(bundlePath: Bundle.main.bundleURL.path)", "command.insert(\"-F\", at: 1)", "HostLog.shared.configure(keepLines: 0", "CrashReopen.run(asked, command: command, folder: folder, updating: updating, open: open)", "HostLog.shared.flush()"]),
          "opened as a stuck Sill is, without asking about its windows, and its lines on the disk before it ends")
}

over()
