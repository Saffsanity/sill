// ServiceRefresh (Sources/SillHost/ServiceRefresh.swift) on its own, and its wiring in StreamServer.swift,
// StreamCoordinator.swift and TestHooks.swift read as text (a Mac on home Wi-Fi shown as Remote on the device
// after about a day, asked for by mail, 2026-12-20: its Bonjour registration went and nothing set it again).
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if ok { print("ok   \(what)") } else { print("FAIL \(what)"); failures += 1 }
}
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a)" + (a == b ? "" : " (wanted \(b))")) }
typealias R = ServiceRefresh

// The waits: 5 s, then longer, five tries in all, then none: never a loop.
same((0...7).map { R.delay(beforeTry: $0) }, [nil, 5, 15, 60, 300, 900, nil, nil], "the waits before tries 0…7")
check(R.delays == R.delays.sorted(), "the waits never shrink")
same(R.delays.count, 5, "five tries in a series")
check(R.delays.reduce(0, +) < 30 * 60, "a series is over within half an hour")
same(R.delay(beforeTry: -2), nil, "no try before the first")

// What each try does.
same(R.step(try: 1), .setService, "the first try sets the service again")
same((2...5).map { R.step(try: $0) }, Array(repeating: R.Step.replaceListener, count: 4), "the later ones replace the listener")
same(R.step(try: 0), .setService, "a count of 0: as the first")

// Which removal is the loss of the registration (the review of 2026-12-21).
check(R.loses("Kitchen", retired: [], registered: "Kitchen"), "the registered name removed: lost")
check(!R.loses("Kitchen (2)", retired: [], registered: "Kitchen"), "“Kitchen (2)” going once “Kitchen” is registered: none")
check(R.loses("Kitchen (2)", retired: ["Kitchen"], registered: "Kitchen (2)"), "the numbered one removed while it is the registered one: lost")
check(!R.loses("Study", retired: ["Study"], registered: "Kitchen") && !R.loses("Study", retired: ["Study"], registered: nil), "a name a rename gave up: none, before the new one is there too")
check(R.loses("Kitchen (2)", retired: ["Study"], registered: nil) && R.loses("Kitchen", retired: [], registered: nil), "nothing registered: a removal starts the tries, as before")
check(R.loses(nil, retired: ["Kitchen"], registered: "Kitchen"), "a removal that names nothing: taken as the loss, as before")

// What starts a series.
check(R.starts(.removed, running: false, listenerFailing: false, registered: false), "a removal with nothing registered starts one")
check(!R.starts(.removed, running: false, listenerFailing: false, registered: true), "a removal of a name a new one already replaced does not")
check(R.starts(.woke, running: false, listenerFailing: false, registered: true), "a wake starts one even while registered")
check(R.starts(.network, running: false, listenerFailing: false, registered: true), "a network change starts one even while registered")
check(R.starts(.network, running: false, listenerFailing: false, registered: false), "a network change with nothing registered starts one")
check(R.Cause.allCases.allSatisfy { !R.starts($0, running: true, listenerFailing: false, registered: false) },
      "nothing starts one while one runs (its waits are kept: causes that come often never hurry the tries)")
check(R.Cause.allCases.allSatisfy { !R.starts($0, running: false, listenerFailing: true, registered: false) },
      "nothing starts one while the listener has failed (ListenerRetry's)")

// When a due try is still needed.
check(!R.tryNeeded(.removed, try: 1, registered: true, listenerFailing: false), "a removal's first try: not once registered again")
check(R.tryNeeded(.removed, try: 1, registered: false, listenerFailing: false), "a removal's first try: while nothing is registered")
check(R.tryNeeded(.woke, try: 1, registered: true, listenerFailing: false), "a wake's first try even while registered")
check(R.tryNeeded(.network, try: 1, registered: true, listenerFailing: false), "a network change's first try even while registered")
check(!R.tryNeeded(.woke, try: 2, registered: true, listenerFailing: false), "a wake's later tries: not while registered")
check(R.tryNeeded(.network, try: 3, registered: false, listenerFailing: false), "a network change's later tries: while nothing is registered")
check(R.Cause.allCases.allSatisfy { c in (1...5).allSatisfy { !R.tryNeeded(c, try: $0, registered: false, listenerFailing: true) } },
      "no try while the listener has failed")

// A series modelled as StreamServer runs it: a removal at 0, no registration ever: tries at 5, 20, 80, 380 and
// 1280 s, then it stops; with a registration at 21 s, two tries and nothing more.
func series(_ cause: R.Cause, registeredAt: Double?) -> [(at: Double, step: R.Step)] {
    var made: [(at: Double, step: R.Step)] = [], t = 0.0, n = 1
    while let d = R.delay(beforeTry: n), n <= 50 {   // bounded: a mutant that never stops fails here, not hangs
        t += d
        let reg = registeredAt.map { t >= $0 } ?? false
        guard R.tryNeeded(cause, try: n, registered: reg, listenerFailing: false) else { break }
        made.append((t, R.step(try: n))); n += 1
    }
    return made
}
same(series(.removed, registeredAt: nil).map(\.at), [5, 20, 80, 380, 1280], "never registered: five tries, then it stops")
same(series(.removed, registeredAt: nil).map(\.step), [.setService, .replaceListener, .replaceListener, .replaceListener, .replaceListener],
     "never registered: set, then replaced")
same(series(.removed, registeredAt: 21).map(\.at), [5, 20], "registered at 21 s: two tries")
same(series(.woke, registeredAt: 0).map(\.at), [5], "a wake while registered: the service set once, nothing more")

// The network.
typealias N = R.Network
let home = N(satisfied: true, interfaces: ["en0"], gateways: ["192.168.1.1"])
check(!R.networkChanged(from: nil, to: home), "the first network seen (at launch) is no change")
check(!R.networkChanged(from: home, to: N(satisfied: true, interfaces: ["en0"], gateways: ["192.168.1.1"])), "the same network is none")
check(R.networkChanged(from: home, to: N(satisfied: true, interfaces: ["en0"], gateways: ["10.0.0.1"])), "another gateway is one")
check(R.networkChanged(from: home, to: N(satisfied: true, interfaces: ["en0", "en7"], gateways: ["192.168.1.1"])), "a wired interface coming is one")
check(!R.networkChanged(from: home, to: N(satisfied: false, interfaces: [], gateways: [])), "a network that is not usable is none")
check(R.networkChanged(from: N(satisfied: false, interfaces: [], gateways: []), to: home), "the network coming back is one")
check(!R.networkChanged(from: N(satisfied: true, interfaces: ["en7", "en0"], gateways: ["b", "a"]),
                        to: N(satisfied: true, interfaces: ["en0", "en7"], gateways: ["a", "b"])), "the order of interfaces and gateways is no change")
check(R.homeInterface(name: "en0", wifiOrWired: true), "Wi-Fi or wired counts")
check(!R.homeInterface(name: "utun4", wifiOrWired: false), "a VPN does not")
check(!R.homeInterface(name: "awdl0", wifiOrWired: true) && !R.homeInterface(name: "llw0", wifiOrWired: true), "peer-to-peer Wi-Fi never does")

// The status at ready.
same(R.nameAtReady(registered: "Studio"), "Studio", "ready while registered: its name, not Registering")
same(R.nameAtReady(registered: nil), nil, "ready with nothing registered: Registering")

// The log's lines.
same(R.removedLine(name: "Studio"), "Bonjour: the registration as “Studio” was removed.", "the removal's line")
same(R.removedLine(name: nil), "Bonjour: the registration was removed.", "the removal's line, no name known")
same(R.waitLine(.removed, try: 1), "Bonjour: the registration was removed; setting the service again in 5 s (try 1 of 5).", "the first wait's line")
same(R.waitLine(.woke, try: 2), "Bonjour: the Mac woke; trying again in 15 s (try 2 of 5).", "a later wait's line")
same(R.waitLine(.network, try: 6), R.stopLine(.network), "past the last: the stop line")
same(R.stepLine(.setService, try: 1), "Bonjour: setting the service again (try 1).", "the first try's line")
same(R.stepLine(.replaceListener, try: 3), "Bonjour: no registration yet; replacing the listener (try 3).", "a later try's line")
same(R.registeredLine(name: "Studio"), "Bonjour: registered as “Studio” again.", "the end's line")
same(R.stopLine(.removed), "Bonjour: still not registered after 5 tries (the registration was removed); trying again at the next wake or network change.",
     "the stop line")

// SILL_TEST_REGISTRATION.
let ev = R.testEvents("wake@30, drop@3,network@45,bogus@1,drop@x,drop@-1,drop")
same(ev?.map(\.cause), [.removed, .woke, .network], "the test events, in time order, the rest left out")
same(ev?.map(\.at), [3, 30, 45], "their seconds")
check(R.testEvents("nothing@3") == nil && R.testEvents("") == nil, "nothing left: nil")

// The wiring, read as text.
func source(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
func squeeze(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
let server = squeeze(source("Sources/SillHost/StreamServer.swift"))
let coordinator = squeeze(source("Sources/SillHost/StreamCoordinator.swift"))
let hooks = squeeze(source("Sources/SillHost/TestHooks.swift"))
check(!server.isEmpty && !coordinator.isEmpty && !hooks.isEmpty, "the sources read")
func has(_ text: String, _ piece: String, _ what: String) { check(text.contains(squeeze(piece)), what) }

has(server, "serviceNameAndType != nil && (onListenerFailed != nil || (testHost && serviceIsTest && Self.testRegistration != nil))",
    "the refresh runs in Sill.app and on a test host that asks, never in the CLI")
// The removal's lines after #542's names (build-b): a rename's old registration going returns first, so it starts
// no refresh; any other removal feeds it.
has(server, """
    registered(name)
    if !serviceIsTest { onServiceRegistered?(name) }
    } else if case .remove(let endpoint) = change {
    // An old name going (a rename's, or a "(2)" no longer needed) is no loss of the one registered now.
    var name: String?
    if case .service(let n, _, _, _) = endpoint { name = n }
    guard ServiceRefresh.loses(name, retired: retiredServiceNames, registered: registeredServiceName) else { return }
    registrationRemoved()
    if !serviceIsTest { onServiceRegistered?(nil) }
    """, "a registration and a removal feed the refresh, and reach the status as before (never a test one's)")
has(server, """
    portLock.lock(); registeredName = name; portLock.unlock()
    guard refreshCause != nil else { return }
    refreshItem?.cancel(); refreshItem = nil
    refreshCause = nil
    """, "a registration ends a series")
has(server, """
    portLock.lock(); let name = registeredName; registeredName = nil; portLock.unlock()
    guard refreshes else { return }
    print(ServiceRefresh.removedLine(name: name))
    startRefresh(.removed)
    """, "a removal clears the name and, where the refresh runs, starts a series")
has(server, """
    registrationGone()   // a failed listener's registration went with it: ListenerRetry's now
    print("Listener failed: \\(e)")
    """, "a failed listener clears the name and stops a series")
has(server, """
    registrationGone()   // the listener it replaced, and its registration, are gone
    print("Listener failed: \\(e)")
    """, "a replacement that failed on every port too")
has(server, """
    portLock.lock(); registeredName = nil; portLock.unlock()
    refreshItem?.cancel(); refreshItem = nil
    refreshCause = nil
    """, "what a failure clears")
has(server, """
    guard refreshes, started,
    ServiceRefresh.starts(cause, running: refreshCause != nil, listenerFailing: listenerFailures > 0,
    registered: registeredName != nil) else { return }
    refreshCause = cause
    scheduleRefresh(try: 1)
    """, "a series starts when ServiceRefresh says so, at its first try")
has(server, """
    guard let wait = ServiceRefresh.delay(beforeTry: n) else {
    print(ServiceRefresh.stopLine(cause))
    refreshCause = nil
    return
    }
    """, "past the last try the series stops")
has(server, "queue.asyncAfter(deadline: .now() + wait, execute: item)", "each try waits ServiceRefresh's delay")
has(server, """
    guard ServiceRefresh.tryNeeded(cause, try: n, registered: registeredName != nil, listenerFailing: listenerFailures > 0) else {
    refreshCause = nil
    return
    }
    """, "a try no longer needed ends the series")
has(server, """
    case .setService:
    if swap == .idle { listener.service = makeService() }
    case .replaceListener:
    beginSwap(retry: true)
    }
    scheduleRefresh(try: n + 1)
    """, "a try sets the service or replaces the listener, then the next waits")
has(server, """
    let changed = ServiceRefresh.networkChanged(from: lastNetwork, to: network)
    lastNetwork = network
    if changed { startRefresh(.network) }
    """, "a network change starts a series")
has(server, "ServiceRefresh.homeInterface(name: $0.name, wifiOrWired: $0.type == .wifi || $0.type == .wiredEthernet)",
    "only Wi-Fi and wired interfaces count")
has(server, "if refreshes { watchNetwork() }", "the network is watched only where the refresh runs")
has(server, "func refreshRegistration(_ cause: ServiceRefresh.Cause) { queue.async { [self] in startRefresh(cause) } }",
    "a cause from outside starts a series on the network queue")
has(server, "guard testHost, serviceIsTest, let events = Self.testRegistration else { return }", "the test events only on a test host's test registration")
has(server, "if event.cause == .removed { registrationRemoved() } else { startRefresh(event.cause) }", "a test drop goes the way a removal does")
has(coordinator, "if woke { self?.server.refreshRegistration(.woke) }", "a wake starts a series")
has(coordinator, """
    } else if let name = ServiceRefresh.nameAtReady(registered: server.registeredServiceName) {
    $0.network = .advertising(name)
    } else {
    $0.network = .registering
    }
    """, "ready while registered shows the name, not Registering")
has(hooks, "\"SILL_TEST_REGISTRATION\"", "SILL_TEST_REGISTRATION is a test host's hook alone")

print(failures == 0 ? "service-refresh: all passed" : "service-refresh: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
