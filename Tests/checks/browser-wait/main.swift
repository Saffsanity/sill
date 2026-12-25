// DiscoveryPolicy's waiting network browser (iOSClient/DiscoveryPolicy.swift) on its own, and its glue in
// StreamClient.swift read as text: a Mac at home shown as Remote after about a day (asked for by mail,
// 2026-12-20). A network browser left `.waiting` was never made again, only a failed one was (issue #69).
import Foundation

typealias P = DiscoveryPolicy
var failures = 0
func check(_ ok: Bool, _ what: String) {
    if ok { print("ok   \(what)") } else { print("FAIL \(what)"); failures += 1 }
}

// MARK: A browser that waits

func waits(_ since: Double?, fg: Bool = true, active: Bool = false, _ now: Double) -> (Bool, Double?) {
    let r = P.waitingBrowserFails(waitingSince: since, foreground: fg, becameActive: active, now: now)
    return (r.fails, r.recheckAt)
}
check(P.browserWaitLimit == 5, "browserWaitLimit: 5 s")
check(waits(nil, 100) == (false, nil) && waits(nil, active: true, 100) == (false, nil), "a browser that does not wait is left alone")
check(waits(10, 10) == (false, 15) && waits(10, 14.999) == (false, 15), "one that waits is looked at again 5 s after it began")
check(waits(10, 15) == (true, nil) && waits(10, 500) == (true, nil), "one still waiting 5 s on counts as failed")
check(waits(10, active: true, 10.2) == (true, nil), "one that waits counts as failed at once when Sill becomes active")
check(waits(10, fg: false, 15) == (false, nil) && waits(10, fg: false, active: true, 9999) == (false, nil),
      "never in the background (the return makes it again anyway)")

// MARK: The browser made at the return, as Sill becomes active

check(P.watchAtActive(madeAtReturn: true, ready: false), "made at the return and not ready when Sill becomes active: watched as a waiting one")
check(!P.watchAtActive(madeAtReturn: true, ready: true), "made at the return and ready: left alone")
check(!P.watchAtActive(madeAtReturn: false, ready: false), "not made at the return (Control Center, a call): left alone")
// Watched from the activation: its ready a moment later ends it; still not ready 5 s on, it counts as failed.
check(waits(20.3, 20.4) == (false, 25.3) && waits(20.3, 25.3) == (true, nil), "the one made at the return, not ready at 20.3: failed at 25.3 unless ready")

// MARK: A model of `-SillBrowserWait 2` as the glue runs it (StreamClient.browserWaiting, lookAtWaitingBrowser,
// browserFailed, rebuildIfDue): each of the first two browsers says it waits 0.5 s after it starts; the third does not.
var made = [0.0], count = 0, started = 0.0
for _ in 0..<2 {
    let since = started + 0.5
    var t = since, looks = 0
    while !waits(since, t).0, looks < 20 { t = waits(since, t).1 ?? t + 1; looks += 1 }   // bounded: a mutant fails, not hangs
    let failedAt = t
    count = P.browserFailures(previous: count, startedAt: started, now: failedAt)
    var r = failedAt
    for _ in 0..<20 {
        let due = P.rebuildBrowser(failedAt: failedAt, failures: count, cameForward: false, foreground: true, now: r)
        if due.rebuild { break }
        r = due.recheckAt ?? r + 1
    }
    made.append(r); started = r
}
check(made == [0, 6.5, 14], "-SillBrowserWait 2: made at 0, 6.5 and 14 s (\(made))")
check(count == 2, "-SillBrowserWait 2: two failures in a row, counted as #69 counts them")
// The longest such cycle: 5 s of waiting, then the back-off's longest wait.
check(P.browserWaitLimit + P.browserRetryDelay(afterFailures: 50) == 35 && P.browserWaitLimit + P.browserRetryDelay(afterFailures: 1) == 6,
      "a browser that always waits is made again every 35 s at most, never faster than 6 s")

// MARK: The rows through it (#69's settle rules): while the waiting browser is failed and waits to be made again
// its rows stay as they were (no end), and the new one's settle shows them beside its own for 3 s.
typealias Row = (name: String, from: String)
let kept: [Row] = [("Studio", "old")]
func shown(_ fresh: [Row], ends: Double?, _ now: Double) -> [String] {
    P.browserResults(kept: kept, fresh: fresh, name: { $0.name }, settleEnds: ends, now: now).map { "\($0.name)@\($0.from)" }
}
check(shown([], ends: .infinity, 1e6) == ["Studio@old"], "failed after waiting: the rows as they were until the new browser")
check(shown([], ends: 6.5 + P.rebuildSettle, 7) == ["Studio@old"] && shown([("Studio", "new")], ends: 9.5, 7.1) == ["Studio@new"],
      "the new browser: the old rows beside it, its own as it lists them")

// MARK: The glue, read as text.
func source(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
func squeeze(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
let client = squeeze(source("iOSClient/StreamClient.swift"))
check(!client.isEmpty, "the source reads")
func has(_ piece: String, _ what: String) { check(client.contains(squeeze(piece)), what) }
func body(after start: String, before end: String) -> String {
    guard let a = client.range(of: squeeze(start)), let b = client.range(of: squeeze(end), range: a.upperBound..<client.endIndex) else { return "" }
    return String(client[a.lowerBound..<b.lowerBound])
}

has("""
    guard case .dns(let code) = e, code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) else {
    browserWaiting(kind, e)
    """, "a wait with any error but PolicyDenied starts the wait's clock")
has("""
    browserStoppedWaiting(kind)   // Local Network's denial is the status's, never a failure
    guard !localNetworkDenied else { return }
    """, "PolicyDenied stops the clock and stays the status's")
has("""
    case .ready:
    browserStoppedWaiting(kind)
    networkLife.ready = true
    """, "ready stops the clock and marks the browser ready")
has("""
    guard self[keyPath: key].waitingSince == nil else { return }
    self[keyPath: key].waitingSince = ProcessInfo.processInfo.systemUptime
    """, "the clock starts at the first wait only")
has("#endif\n lookAtWaitingBrowser(kind, becameActive: false)\n }", "the wait is looked at as it begins")
has("""
    let due = DiscoveryPolicy.waitingBrowserFails(waitingSince: life.waitingSince, foreground: appInForeground,
    becameActive: becameActive, now: now)
    if due.fails {
    self[keyPath: key].waitingSince = nil
    browserFailed(kind, life.waitError ?? .posix(.ENETDOWN))
    """, "a wait that lasts becomes a failure, with #69's count and back-off")
has("""
    let work = DispatchWorkItem { [weak self] in self?.lookAtWaitingBrowser(kind, becameActive: false) }
    self[keyPath: key].waitWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - now), execute: work)
    }
    }

    /// Sill became active.
    """, "the wait is looked at again at its end")
has("""
    NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
    self?.becameActive()
    }
    """, "Sill becoming active looks at the browser")
has("""
    if networkLife.waitingSince != nil {
    lookAtWaitingBrowser(.network, becameActive: true)
    } else if DiscoveryPolicy.watchAtActive(madeAtReturn: madeAtReturn, ready: networkLife.ready), networkLife.failedAt == nil {
    networkLife.waitingSince = ProcessInfo.processInfo.systemUptime
    """, "as Sill becomes active: a wait judged at once, else the browser made at the return watched as waiting if not ready")
has("lookAtWaitingBrowser(.network, becameActive: false)\n }\n }", "that watch is looked at at its end")
has("networkLife.madeAtReturn = false", "once per return")
has("life.madeAtReturn = cameForward", "marked when made at the return")
has("""
    self[keyPath: lifeKey(kind)].ready = false
    self[keyPath: lifeKey(kind)].waitingSince = nil
    self[keyPath: lifeKey(kind)].waitWork?.cancel()
    """, "a new browser starts not ready and not waiting")
has("""
    self[keyPath: key].waitWork?.cancel()
    self[keyPath: key].waitWork = nil
    self[keyPath: key].waitingSince = nil
    self[keyPath: key].kept = self[keyPath: resultsKey(kind)]
    """, "a failure ends the wait's look, the rows kept as before")
let active = body(after: "private func becameActive() {", before: "/// `kind`'s browser failed")
check(!active.isEmpty && !active.contains("rowDials") && !active.contains("reconnect"), "becoming active leaves the automatic reconnect's counts alone")
has("print(\"browser: -SillBrowserWait: the network browser reported waiting (ENETDOWN), as one made before Wi-Fi is back might be\")",
    "-SillBrowserWait says what it does")
has("self.browserChanged(.network, .waiting(.posix(.ENETDOWN)))", "-SillBrowserWait goes the way a real wait does")

print(failures == 0 ? "browser-wait: all passed" : "browser-wait: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
