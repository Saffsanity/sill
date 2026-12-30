// The Mac's one-second line and the share of the processor in it (Stats.line, ProcessorUse). Run by run.sh.
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print((ok ? "ok   " : "FAIL ") + what)
    if !ok { failures += 1 }
}
func matches(_ pattern: String, _ text: String) -> [[String]] {
    let r = try! NSRegularExpression(pattern: pattern), t = text as NSString
    return r.matches(in: text, range: NSRange(location: 0, length: t.length)).map { m in
        (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : t.substring(with: m.range(at: $0)) }
    }
}

// The line
let full = Stats.line(counts: ["net.sent": 118, "cap.complete": 118, "enc.out": 118, "net.bytes": 3_412_499, "net.key": 1],
                      times: ["enc.ms": (2, 0.0166, 0.011), "net.wait": (4, 0.0032, 0.0042)], cpu: 4.12, load: 9.06, clients: 1)
check(full == "[1s] cap.complete 118  cpu 4.1%  enc.ms 8.3/11.0  enc.out 118  load 9.1  net.kB 3412  net.key 1  net.sent 118  net.wait 0.8/4.2 · 1 client",
      "a second in motion: \(full)")
let plain = Stats.line(counts: ["enc.out": 60], times: [:], cpu: nil, load: nil, clients: 2)
check(plain == "[1s] enc.out 60 · 2 clients", "what is not known is left out: \(plain)")
let still = Stats.line(counts: ["net.bytes": 499], times: [:], cpu: 0.3, load: 2, clients: 1)
check(still == "[1s] nothing captured  cpu 0.30%  load 2.0  net.kB 0 · 1 client", "a still second: \(still)")
check(Stats.line(counts: [:], times: [:], cpu: nil, load: nil, clients: 0) == "[1s] nothing captured · 0 clients", "nothing at all")
check(Stats.line(counts: [:], times: ["net.wait": (1, 0.001, 0.001)], cpu: nil, load: nil, clients: 1) == "[1s] net.wait 1.0/1.0 · 1 client",
      "a time alone is something")
check(Stats.line(counts: ["a": 1], times: ["b": (0, 0, 0)], cpu: nil, load: nil, clients: 1) == "[1s] a 1 · 1 client", "a time of nothing is left out")
check(Stats.restLine(windows: 7, cpu: 0.04) == "[30s] idle · 0 clients · 7 windows · cpu 0.04%", "the idle line: \(Stats.restLine(windows: 7, cpu: 0.04))")
check(Stats.restLine(windows: 7, cpu: nil) == "[30s] idle · 0 clients · 7 windows", "the idle line without")

// As the scripts read it: Scripts/encoder-check/rates.py, no-device.sh, Scripts/speed-record/record.py, Scripts/pacing/summarize.py.
check(matches(#"\[1s\] .* · (\d+) clients?$"#, full).first?[1] == "1", "who is connected ends the line")
let body = matches(#"\[1s\] (.*) · \d+ client"#, full)[0][1]
let counters = Dictionary(uniqueKeysWithValues: matches(#"(\S+) (\d+)(?= |$)"#, body).map { ($0[1], $0[2]) })
check(counters == ["cap.complete": "118", "enc.out": "118", "net.kB": "3412", "net.key": "1", "net.sent": "118"],
      "the counters alone read as counters: \(counters)")
let pairs = Dictionary(uniqueKeysWithValues: matches(#"(\S+) (-?[\d.]+)/(-?[\d.]+)"#, body).map { ($0[1], $0[2] + " " + $0[3]) })
check(pairs == ["enc.ms": "8.3 11.0", "net.wait": "0.8 4.2"], "the times alone read as times: \(pairs)")
check(matches(#"· (\d+) clients?"#, Stats.restLine(windows: 7, cpu: 0.04)).last?[1] == "0", "nobody, in the idle line")

// The share
let one = ProcessorUse(used: 10, at: 100)
check(ProcessorUse(used: 10.5, at: 102).percent(since: one) == 25, "half a second in two is a quarter of a core")
check(ProcessorUse(used: 13, at: 101).percent(since: one) == 300, "three cores")
check(ProcessorUse(used: 10, at: 101).percent(since: one) == 0, "at rest")
check(ProcessorUse(used: 11, at: 101).percent(since: nil) == nil, "no reading before")
check(ProcessorUse(used: 11, at: 100).percent(since: one) == nil && ProcessorUse(used: 11, at: 99).percent(since: one) == nil, "one not earlier")
check(ProcessorUse(used: 9, at: 101).percent(since: one) == nil, "one that had used more")
check(ProcessorUse(used: 11, at: 103).percent(since: one, within: 3) != nil && ProcessorUse(used: 11, at: 103.1).percent(since: one, within: 3) == nil,
      "one too old")
let said: [(Double, String)] = [(0, "0.00%"), (0.04, "0.04%"), (0.994, "0.99%"), (0.996, "1.0%"), (4.12, "4.1%"), (9.94, "9.9%"), (9.96, "10%"), (112.4, "112%"),
                                (.nan, "?"), (.infinity, "?"), (-1, "?"), (1e300, "100000%")]
for (p, words) in said { check(ProcessorUse.words(p) == words, "\(p) in words: \(ProcessorUse.words(p))") }

// The real reading: this process, at rest and at work.
func reading(_ work: () -> Void) -> Double {
    let before = ProcessorUse.now()
    work()
    return ProcessorUse.now()?.percent(since: before) ?? -1
}
let rest = reading { Thread.sleep(forTimeInterval: 0.3) }
var x = 1.0
let work = reading { let end = Date().addingTimeInterval(0.3); while Date() < end { x = (x * 1.0000001).truncatingRemainder(dividingBy: 7) } }
let kernel = reading { let end = Date().addingTimeInterval(0.3); while Date() < end { _ = open("/nowhere/at/all", O_RDONLY) } }
check(rest >= 0 && rest < 20, "at rest: \(rest) %")
check(work > rest + 5 && work < 130, "one busy thread, on a Mac however busy: \(work) %, \(x > 0)")
var r = rusage(); getrusage(RUSAGE_SELF, &r)
let system = Double(r.ru_stime.tv_sec) + Double(r.ru_stime.tv_usec) / 1e6, all = ProcessorUse.now()!.used
let user = Double(r.ru_utime.tv_sec) + Double(r.ru_utime.tv_usec) / 1e6
check(kernel > 0 && system > 0.01 && abs(all - system - user) < 0.05, "the system's time for it counts too: \(all) s, of them \(system)")

print(failures == 0 ? "stats-line: all passed" : "stats-line: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
