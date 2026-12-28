"""Each mutant of ServiceRefresh.swift, or of its wiring in StreamServer.swift, StreamCoordinator.swift and
TestHooks.swift, must fail the check (main.swift). usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "service-refresh")
os.makedirs(OUT, exist_ok=True)
RULE = "Sources/SillHost/ServiceRefresh.swift"
SERVER = "Sources/SillHost/StreamServer.swift"
COORD = "Sources/SillHost/StreamCoordinator.swift"
HOOKS = "Sources/SillHost/TestHooks.swift"
MUTANTS = [
    # the rule
    ("R1 the first try at once", RULE, "[5, 15, 60, 300, 900]", "[0, 15, 60, 300, 900]"),
    ("R2 never stops (a loop)", RULE, "guard n >= 1, n <= delays.count else { return nil }\n        return delays[n - 1]",
     "guard n >= 1 else { return nil }\n        return delays[min(n, delays.count) - 1]"),
    ("R3 the waits one step ahead", RULE, "return delays[n - 1]", "return delays[min(n, delays.count - 1)]"),
    ("R4 every try replaces", RULE, "n <= 1 ? .setService : .replaceListener", ".replaceListener"),
    ("R5 every try only sets", RULE, "n <= 1 ? .setService : .replaceListener", ".setService"),
    ("R6 a series restarts while one runs", RULE, "if running || listenerFailing { return false }", "if listenerFailing { return false }"),
    ("R7 a series beside ListenerRetry", RULE, "if running || listenerFailing { return false }", "if running { return false }"),
    ("R8 a removal while registered starts one", RULE, "return cause == .removed ? !registered : true", "return true"),
    ("R9 a wake only while unregistered", RULE, "return cause == .removed ? !registered : true", "return !registered"),
    ("R10 a wake's first try only while unregistered", RULE, "if n <= 1, cause != .removed { return true }\n", ""),
    ("R11 later tries while registered", RULE, "        return !registered\n    }\n\n    /// The network as", "        return true\n    }\n\n    /// The network as"),
    ("R12 tries while the listener failed", RULE, "        if listenerFailing { return false }\n        if n <= 1", "        if n <= 1"),
    ("R13 the first network is a change", RULE, "guard let old else { return false }", "guard let old else { return new.satisfied }"),
    ("R14 an unusable network is a change", RULE, "return new.satisfied && new != old", "return new != old"),
    ("R15 the order matters", RULE, "self.interfaces = interfaces.sorted()", "self.interfaces = interfaces"),
    ("R16 the gateways ignored", RULE, "self.gateways = gateways.sorted()", "self.gateways = []"),
    ("R17 peer-to-peer Wi-Fi counts", RULE, 'wifiOrWired && !name.hasPrefix("awdl") && !name.hasPrefix("llw")', "wifiOrWired"),
    ("R18 any interface counts", RULE, 'wifiOrWired && !name.hasPrefix("awdl") && !name.hasPrefix("llw")',
     '!name.hasPrefix("awdl") && !name.hasPrefix("llw")'),
    ("R19 ready always Registering", RULE, "package static func nameAtReady(registered name: String?) -> String? { name }",
     "package static func nameAtReady(registered name: String?) -> String? { nil }"),
    ("R20 the removal's name dropped", RULE, '(name.map { " as “\\($0)”" } ?? "")', '""'),
    ("R21 the wait unsaid", RULE, 'in \\(Int(d)) s (try \\(n) of \\(delays.count)).', '(try \\(n) of \\(delays.count)).'),
    ("R22 the test events unsorted", RULE, "events.sorted { $0.at < $1.at }", "events"),
    ("R23 a negative second taken", RULE, "at >= 0, at.isFinite", "at.isFinite"),
    ("R24 an old name's going a loss", RULE, "return registered == nil || registered == name", "return true"),
    ("R25 a rename's old name a loss", RULE, "        if retired.contains(name) { return false }\n", ""),
    ("R26 a removal with nothing registered passed over", RULE, "return registered == nil || registered == name", "return registered == name"),
    ("R27 no removal a loss", RULE, "return registered == nil || registered == name", "return registered == nil"),
    # the wiring
    ("W0 any removal a loss", SERVER, "                guard ServiceRefresh.loses(name, retired: retiredServiceNames, registered: registeredServiceName) else { return }\n", "                _ = name\n"),
    ("W1 the CLI refreshes", SERVER, "serviceNameAndType != nil && (onListenerFailed != nil || (testHost && serviceIsTest && Self.testRegistration != nil))",
     "serviceNameAndType != nil"),
    ("W2 a test host refreshes unasked", SERVER, "(testHost && serviceIsTest && Self.testRegistration != nil)", "(testHost && serviceIsTest)"),
    ("W3 a registration not counted", SERVER, "                registered(name)\n                if !serviceIsTest", "                if !serviceIsTest"),
    ("W4 a removal not counted", SERVER, "                registrationRemoved()\n                if !serviceIsTest { onServiceRegistered?(nil) }",
     "                if !serviceIsTest { onServiceRegistered?(nil) }"),
    ("W5 a test registration reaches the status", SERVER, "                if !serviceIsTest { onServiceRegistered?(name) }", "                onServiceRegistered?(name)"),
    ("W6 a registration leaves the series running", SERVER,
     "        guard refreshCause != nil else { return }\n        refreshItem?.cancel(); refreshItem = nil\n        refreshCause = nil\n",
     "        guard refreshCause != nil else { return }\n"),
    ("W7 a removal keeps the name", SERVER, "portLock.lock(); let name = registeredName; registeredName = nil; portLock.unlock()",
     "portLock.lock(); let name = registeredName; portLock.unlock()"),
    ("W8 a removal starts nothing", SERVER, "        print(ServiceRefresh.removedLine(name: name))\n        startRefresh(.removed)\n",
     "        print(ServiceRefresh.removedLine(name: name))\n"),
    ("W9 a failed listener keeps the name", SERVER,
     "                registrationGone()   // a failed listener's registration went with it: ListenerRetry's now\n", ""),
    ("W10 a failed replacement keeps the name", SERVER, "        registrationGone()   // the listener it replaced, and its registration, are gone\n", ""),
    ("W11 a failure leaves the series", SERVER,
     "        portLock.lock(); registeredName = nil; portLock.unlock()\n        refreshItem?.cancel(); refreshItem = nil\n        refreshCause = nil\n",
     "        portLock.lock(); registeredName = nil; portLock.unlock()\n"),
    ("W12 a series beside a running one", SERVER, "running: refreshCause != nil, listenerFailing", "running: false, listenerFailing"),
    ("W13 the series never stops", SERVER, "            print(ServiceRefresh.stopLine(cause))\n            refreshCause = nil\n            return\n",
     "            print(ServiceRefresh.stopLine(cause))\n            scheduleRefresh(try: 1)\n            return\n"),
    ("W14 the try at once", SERVER, "queue.asyncAfter(deadline: .now() + wait, execute: item)", "queue.asyncAfter(deadline: .now(), execute: item)"),
    ("W15 every try made", SERVER, "guard ServiceRefresh.tryNeeded(cause, try: n, registered: registeredName != nil, listenerFailing: listenerFailures > 0) else {",
     "guard true else {"),
    ("W16 the service never set", SERVER, "            if swap == .idle { listener.service = makeService() }\n", "            break\n"),
    ("W17 the listener never replaced", SERVER, "        case .replaceListener:\n            beginSwap(retry: true)\n", "        case .replaceListener:\n            break\n"),
    ("W18 one try only", SERVER, "        scheduleRefresh(try: n + 1)\n", "        refreshCause = nil\n"),
    ("W19 a network change ignored", SERVER, "            if changed { startRefresh(.network) }\n", ""),
    ("W20 the last network never kept", SERVER, "            lastNetwork = network\n            if changed", "            if changed"),
    ("W21 the network never watched", SERVER, "            if refreshes { watchNetwork() }", "            if false { watchNetwork() }"),
    ("W22 the test events anywhere", SERVER, "guard testHost, serviceIsTest, let events = Self.testRegistration else { return }",
     "guard let events = Self.testRegistration else { return }"),
    ("W23 a test drop not as a removal", SERVER, "if event.cause == .removed { registrationRemoved() } else { startRefresh(event.cause) }",
     "startRefresh(event.cause)"),
    ("W24 the wake not passed on", COORD, "if woke { self?.server.refreshRegistration(.woke) }", "if woke { }"),
    ("W25 ready shows Registering while registered", COORD,
     "            } else if let name = ServiceRefresh.nameAtReady(registered: server.registeredServiceName) {\n                $0.network = .advertising(name)\n",
     "            } else if false, let name = ServiceRefresh.nameAtReady(registered: server.registeredServiceName) {\n                $0.network = .advertising(name)\n"),
    ("W26 the hook honoured anywhere", HOOKS, '"SILL_TEST_SWAP_FAIL", "SILL_TEST_REGISTRATION",', '"SILL_TEST_SWAP_FAIL",'),
]
caught = 0
for name, path, old, new in MUTANTS:
    full = os.path.join(ROOT, path)
    orig = open(full).read()
    if orig.count(old) != 1:
        print(f"MISSED {name}: pattern found {orig.count(old)} times"); continue
    try:
        open(full, "w").write(orig.replace(old, new))
        b = subprocess.run(["swiftc", "-O", "-package-name", "sill", os.path.join(ROOT, RULE), os.path.join(SP, "main.swift"),
                            "-o", os.path.join(OUT, "mutant")], capture_output=True, text=True, cwd=ROOT)
        if b.returncode != 0:
            print(f"MISSED {name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
        try:
            r = subprocess.run([os.path.join(OUT, "mutant")], capture_output=True, text=True, timeout=120, cwd=ROOT)
        except subprocess.TimeoutExpired:   # a check that never ends is no pass: the mutant counts as missed
            print(f"MISSED {name}: the check did not end in 120 s"); continue
    finally:
        open(full, "w").write(orig)
    failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    ok = r.returncode != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {failed[:2]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
