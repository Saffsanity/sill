import Foundation

// LastRun (Sources/SillHost/LastRun.swift): how the last run of Sill for Mac ended, said at the next launch (issue #380): the
// mark a run keeps, the four ends, macOS's crash report cut down to one line, the last line of the log before this run, and
// the words. Compiled with StreamProtocol's SafeText. The reports here are made up in the shape of macOS 27.3's.

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if !ok { failures += 1; print("FAIL \(what())") }
}
typealias L = LastRun

// MARK: The mark

let boot = "50C79CF7-4FB6-4B91-9312-F96926104D7C"
let mark = L.Mark(pid: 98233, started: 1_797_859_586.4, boot: boot)
check(mark.text == "98233 1797859586 \(boot)\n", "the mark's text (\(mark.text))")
check(L.Mark(mark.text) == L.Mark(pid: 98233, started: 1_797_859_586, boot: boot), "read back, to the second")
for bad in ["", "98233", "98233 1797859586", "x 1797859586 \(boot)", "98233 soon \(boot)", "0 1797859586 \(boot)", "98233 1797859586 \(boot) more", "98233 nan \(boot)"] {
    check(L.Mark(bad) == nil, "no mark: “\(bad)”")
}

// MARK: The ends

let none: (Int32) -> Bool = { _ in false }, itself: (Int32) -> Bool = { $0 == 98233 }
check(L.end(nil, boot: boot, runs: itself) == .quit, "no mark: it quit")
check(L.end(mark, boot: boot, runs: none) == .stopped, "a mark of this start of the Mac, its process gone: it stopped")
check(L.end(mark, boot: boot, runs: itself) == .stillRuns, "its process is a Sill: beside this one")
check(L.end(mark, boot: "ANOTHER", runs: none) == .macRestarted, "a mark of another start of the Mac: that restarted")
check(L.end(mark, boot: "ANOTHER", runs: itself) == .macRestarted, "…whatever has its number now")

// MARK: macOS's report

/// A report of macOS's: a heading line, then the report, with `changes` laid over the body.
func report(pid: Int = 98233, bundleID: String? = "me.saffer.sill.mac", _ changes: [String: Any] = [:]) -> String {
    var head: [String: Any] = ["app_name": "Sill", "timestamp": "2026-11-12 09:31:20.00 -0500", "bug_type": "309"]
    if let bundleID { head["bundleID"] = bundleID }
    var body: [String: Any] = [
        "pid": pid, "procName": "Sill", "captureTime": "2026-11-12 09:31:19.1234 -0500",
        "exception": ["type": "EXC_BAD_ACCESS", "signal": "SIGSEGV", "codes": "0x1, 0x10"],
        "termination": ["namespace": "SIGNAL", "code": 11, "indicator": "Segmentation fault: 11"],
        "faultingThread": 0,
        "usedImages": [["name": "Sill"], ["name": "SkyLight"], ["name": "CoreGraphics"], ["name": "libdispatch.dylib"]],
        "threads": [
            ["triggered": true, "queue": "com.apple.main-thread",
             "frames": [["imageIndex": 1, "symbol": "SLSCompleteDisplayConfiguration", "imageOffset": 4], ["imageIndex": 2, "symbol": "CGCompleteDisplayConfiguration"],
                        ["imageIndex": 0, "imageOffset": 1052672]]],
            ["queue": "sill.lock", "frames": [["imageIndex": 3, "symbol": "_dispatch_workloop_worker_thread"]]],
        ],
    ]
    for (k, v) in changes { body[k] = v is NSNull ? nil : v }
    let line = { (o: [String: Any]) in String(decoding: try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]), as: UTF8.self) }
    return line(head) + "\n" + line(body)
}
func crash(_ text: String) -> L.Crash? { L.crash(text, pid: 98233, bundleID: "me.saffer.sill.mac") }

check(crash(report()) == L.Crash(at: "2026-11-12 09:31:19", words: "EXC_BAD_ACCESS (SIGSEGV) on the main thread, in SkyLight SLSCompleteDisplayConfiguration, "
                                 + "CoreGraphics CGCompleteDisplayConfiguration, Sill +1052672"), "one line of it (\(crash(report())?.words ?? "nil"))")
check(crash(report(["faultingThread": 1]))?.words == "EXC_BAD_ACCESS (SIGSEGV) on thread 1 (sill.lock), in libdispatch.dylib _dispatch_workloop_worker_thread", "another thread, with its queue")
check(crash(report(pid: 98234)) == nil, "another process's report: none")
check(crash(report(bundleID: "me.saffer.sill")) == nil, "the iPhone app's, from the Simulator, of the same number: none")
check(crash(report(bundleID: nil)) != nil, "one whose heading names no program: its number says enough")
check(L.crash(report(), pid: 98233, bundleID: nil) != nil, "…as does a Sill with no name of its own")
for bad in ["", "not a report", "{}\n", "{}\n{}", "{\"a\":1}\n[1]"] { check(crash(bad) == nil, "no report: “\(bad)”") }
// Swift says why it stops, and an exception why it was raised, and from where.
let trap = crash(report(["exception": ["type": "EXC_BREAKPOINT", "signal": "SIGTRAP"], "asi": ["libswiftCore.dylib": ["Fatal error:\n Duplicate values for key: '42'"]]]))
check(trap?.words.hasPrefix("EXC_BREAKPOINT (SIGTRAP), “Fatal error: Duplicate values for key: '42'” on the main thread, in ") == true, "what Swift said, on one line (\(trap?.words ?? "nil"))")
let raised = crash(report(["lastExceptionBacktrace": [["imageIndex": 0, "symbol": "raises"]]]))
check(raised?.words.hasSuffix(", in Sill raises") == true, "an exception's own calls, not the abort's")
let long = crash(report(["asi": ["x": [String(repeating: "a", count: 900)]]]))
check((long?.words.count ?? 9_999) < 420, "a long reason is cut")
// Why macOS ended it, when that is more than the signal again.
let refused = crash(report(["exception": ["type": "EXC_CRASH", "signal": "SIGKILL (Code Signature Invalid)"],
                            "termination": ["namespace": "CODESIGNING", "code": 4, "indicator": "Launch Constraint Violation"]]))
check(refused?.words.hasPrefix("EXC_CRASH (SIGKILL (Code Signature Invalid)), Launch Constraint Violation on") == true, "macOS's own reason (\(refused?.words ?? "nil"))")
// Fourteen calls at most, and nothing that is not there.
let deep = crash(report(["threads": [["frames": (0..<40).map { ["imageIndex": 0, "symbol": "call\($0)"] }]]]))
check(deep?.words.hasSuffix("Sill call13") == true, "the fourteen innermost calls")
let wordy = crash(report(["threads": [["frames": [["imageIndex": 0, "symbol": String(repeating: "x", count: 400)], ["imageIndex": 0, "symbol": "next"]]]]]))
check(wordy?.words.hasSuffix("in Sill " + String(repeating: "x", count: 110) + "…, Sill next") == true, "a name of hundreds of characters is cut")
check(crash(report(["faultingThread": 7]))?.words == "EXC_BAD_ACCESS (SIGSEGV)", "a thread that is not in it: none said")
check(crash(report(["usedImages": NSNull()]))?.words.contains("? SLSCompleteDisplayConfiguration") == true, "no images: a question mark each")
check(crash(report(["captureTime": NSNull()]))?.at == "", "no time: none")

// MARK: The last line before this run's

let log = """
2026-11-12 09:31:16.900 [1s] cap.complete 60
2026-11-12 09:31:17.281 Selecting window 666 a helper
2026-11-12 09:31:18.073 Removed virtual display 13
2026-11-12 09:31:18.100 [1s] cap.complete 0
2026-11-12 09:31:18.200 client iPad: 0 fps
2026-11-12 09:31:18.300 [30s] idle
a line's second line
2026-11-12 09:31:44.324 Status: Starting…
"""
check(L.lastLine(in: log, before: "2026-11-12 09:31:44.324") == "2026-11-12 09:31:18.073 Removed virtual display 13", "#380's first: the line it ended on")
check(L.lastLine(in: log, before: "2026-11-12 09:31:18.000") == "2026-11-12 09:31:17.281 Selecting window 666 a helper", "none from after that moment")
check(L.lastLine(in: log, before: "2026-11-12 09:31:17.000") == nil && L.lastLine(in: "", before: "2026") == nil, "nothing before it: none")
check(L.lastLine(in: "2026-11-12 09:31:18.073 client iPad (iPad16,5) says: Full Screen", before: "2027") == nil, "a device's lines are none of Sill's")

// MARK: The words

let found = crash(report())!
check(L.line(.quit, crash: found, file: "a", lastLine: "b") == nil && L.line(.stillRuns, crash: found, file: "a", lastLine: "b") == nil, "it quit, or runs: no line")
check(L.line(.macRestarted, crash: nil, file: nil, lastLine: nil) == "Last run: this Mac restarted while Sill ran.", "the Mac restarted")
check(L.line(.stopped, crash: found, file: "Sill-2026-11-12-093120.ips", lastLine: "2026-11-12 09:31:18.073 Removed virtual display 13")
      == "Last run: Sill stopped by itself at 2026-11-12 09:31:19: \(found.words). macOS's report: Sill-2026-11-12-093120.ips. Its last line: 2026-11-12 09:31:18.073 Removed virtual display 13",
      "#380's, had it been said")
check(L.line(.stopped, crash: nil, file: nil, lastLine: nil)
      == "Last run: Sill ended without quitting, and macOS has no report of a crash: it was force-quit, or something else ended it.", "no report")
check(L.line(.stopped, crash: nil, file: nil, lastLine: "x")?.hasSuffix(" Its last line: x") == true, "…and where it was")

print("last-run: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
