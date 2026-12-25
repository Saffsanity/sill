// ListenerRetry (Sources/SillHost/ListenerRetry.swift) on its own, and its wiring in StreamServer.swift,
// StreamCoordinator.swift and StatusText.swift read as text (issue #318: Sill for Mac said "Not Visible on
// the Network" with "-65563: ServiceNotRunning" until it was reopened, because a failed home listener was
// never built again).
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if ok { print("ok   \(what)") } else { print("FAIL \(what)"); failures += 1 }
}
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a)" + (a == b ? "" : " (wanted \(b))")) }

// The waits: 2 s first, growing, then every 30 s as the remote door's retry, never giving up.
same(ListenerRetry.delay(afterFailures: 1), 2, "the first try 2 s after the failure")
same(ListenerRetry.delay(afterFailures: 2), 5, "the second 5 s after")
same(ListenerRetry.delay(afterFailures: 3), 15, "the third 15 s after")
same(ListenerRetry.delay(afterFailures: 4), 30, "the fourth 30 s after")
same(ListenerRetry.delay(afterFailures: 50), 30, "every 30 s from then on, never giving up")
same(ListenerRetry.delay(afterFailures: 0), 2, "no failure counted yet: as the first")
same(ListenerRetry.delay(afterFailures: -3), 2, "a count below zero: as the first")
check(ListenerRetry.delays == ListenerRetry.delays.sorted(), "the waits never shrink")
check((1...20).allSatisfy { ListenerRetry.delay(afterFailures: $0) <= 30 }, "never more than 30 s between tries")

// The run of failures ends when the listener is back.
check(ListenerRetry.recovered(ready: false, registered: true, advertises: true), "advertised: its service registered ends the run")
check(!ListenerRetry.recovered(ready: true, registered: false, advertises: true),
      "advertised: ready alone does not (ServiceNotRunning comes from the registration, after ready)")
check(ListenerRetry.recovered(ready: true, registered: false, advertises: false), "not advertised: ready ends the run")
check(!ListenerRetry.recovered(ready: false, registered: false, advertises: false), "not advertised: nothing yet")

// The words.
same(ListenerRetry.waitLine(failures: 1), "Listener: trying again in 2 s (try 1).", "the log's line before the first try")
same(ListenerRetry.waitLine(failures: 7), "Listener: trying again in 30 s (try 7).", "the log's line before the seventh")
same(ListenerRetry.backLine(port: 51234, advertised: true), "Listener: listening on port 51234 again, advertised again.", "back, advertised")
same(ListenerRetry.backLine(port: nil, advertised: false), "Listener: listening again.", "back, no port known, not advertised")
same(ListenerRetry.subtitle(error: "-65563: ServiceNotRunning"), "-65563: ServiceNotRunning. Sill is trying again.",
     "the menu's subtitle for the reporter's error")
check(!ListenerRetry.subtitle(error: "x").contains("Quit"), "the subtitle no longer says to quit and reopen")

// The wiring, read as text.
func source(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
func squeeze(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
let server = squeeze(source("Sources/SillHost/StreamServer.swift"))
let coordinator = squeeze(source("Sources/SillHost/StreamCoordinator.swift"))
let status = squeeze(source("Sources/SillMenuBar/StatusText.swift"))
check(!server.isEmpty && !coordinator.isEmpty && !status.isEmpty, "the sources read")
func has(_ text: String, _ piece: String, _ what: String) { check(text.contains(squeeze(piece)), what) }

has(server, """
    print("Listener failed: \\(e)")
    guard let handler = onListenerFailed else { exit(1) }   // the CLI, as always
    handler(e)
    scheduleRetry()
    default:
    """, "a failed listener: the CLI exits as always, the app tries again")
has(server, """
    handler(e)
    onListenerState?(.failed(e))
    if !direct.on, !swapIsRetry { disconnectPeerToPeerClients() }
    scheduleRetry()
    """, "a replacement that failed on every port: tried again too, without disconnecting anyone for it")
has(server, "listenerFailures += 1", "each failure counts")
has(server, "print(ListenerRetry.waitLine(failures: listenerFailures))", "each wait is said in the log")
has(server, "queue.asyncAfter(deadline: .now() + ListenerRetry.delay(afterFailures: listenerFailures), execute: item)",
    "the try waits ListenerRetry's delay for the count")
has(server, "retryItem = nil\n beginSwap(retry: true)", "the try is a replacement of the listener")
has(server, "guard started, swap == .idle, retry || wantedPeerToPeer != peerToPeer else { return }",
    "a try replaces the listener even when Direct Wireless is unchanged")
has(server, "retryItem?.cancel(); retryItem = nil      // this replacement is the try",
    "any replacement is the try: no second one after it")
has(server, "swapIsRetry = retry", "the replacement knows it is a try")
has(server, """
    if swapIsRetry {
    print(ListenerRetry.backLine(port: l.port?.rawValue, advertised: serviceNameAndType != nil))
    return
    }
    """, "a try once listening: its own line, and no Direct Wireless disconnects")
has(server, "if ListenerRetry.recovered(ready: true, registered: false, advertises: serviceNameAndType != nil) { listenerFailures = 0 }",
    "ready ends the run where nothing is advertised")
has(server, "if ListenerRetry.recovered(ready: false, registered: true, advertises: true) { listenerFailures = 0 }",
    "a registered service ends the run")
has(server, """
    guard let item = retryItem else { return }
    item.cancel(); retryItem = nil
    beginSwap(retry: true)
    """, "at a wake, a waiting try runs at once")
has(coordinator, "let woke = note.name == NSWorkspace.didWakeNotification", "the coordinator tells a wake from the screens' sleep")
has(coordinator, "if woke { self?.server.retryFailedListenerNow() }", "a wake tries a failed listener now")
has(status, "return (String(localized: \"Not Visible on the Network\"), ListenerRetry.subtitle(error: error))", "the menu says Sill is trying again")

print(failures == 0 ? "listener-retry: all passed" : "listener-retry: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
