"""Each mutant of ListenerRetry.swift, or of its wiring in StreamServer.swift, StreamCoordinator.swift and
StatusText.swift, must fail the check (main.swift). usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "listener-retry")
os.makedirs(OUT, exist_ok=True)
RULE = "Sources/SillHost/ListenerRetry.swift"
SERVER = "Sources/SillHost/StreamServer.swift"
COORD = "Sources/SillHost/StreamCoordinator.swift"
STATUS = "Sources/SillMenuBar/StatusText.swift"
MUTANTS = [
    # the rule
    ("R1 the first try later", RULE, "[2, 5, 15, 30]", "[5, 5, 15, 30]"),
    ("R2 gives up after the fourth", RULE, "delays[min(max(failures, 1), delays.count) - 1]", "delays[max(failures, 1) - 1]"),
    ("R3 the count off by one", RULE, "delays[min(max(failures, 1), delays.count) - 1]", "delays[min(max(failures, 1), delays.count - 1)]"),
    ("R4 no floor at the first", RULE, "min(max(failures, 1), delays.count)", "min(max(failures, 0), delays.count)"),
    ("R5 ready ends an advertised run", RULE, "advertises ? registered : ready", "ready || registered"),
    ("R6 unadvertised never recovers", RULE, "advertises ? registered : ready", "registered"),
    ("R7 the wait unsaid", RULE, '"Listener: trying again in \\(Int(delay(afterFailures: failures))) s (try \\(failures))."',
     '"Listener: trying again (try \\(failures))."'),
    ("R8 the port dropped", RULE, '(port.map { " on port \\($0)" } ?? "")', '""'),
    ("R9 advertised unsaid", RULE, '(advertised ? ", advertised again." : ".")', '"."'),
    ("R10 the old subtitle", RULE, '"\\(error). Sill is trying again."', '"\\(error). Quit and reopen Sill to try again."'),
    # the wiring
    ("W1 a failure never tried again", SERVER, "                handler(e)\n                scheduleRetry()\n", "                handler(e)\n"),
    ("W2 a failed replacement never tried again", SERVER, "        if !peerToPeer, !swapIsRetry { disconnectPeerToPeerClients() }\n        scheduleRetry()\n",
     "        if !peerToPeer, !swapIsRetry { disconnectPeerToPeerClients() }\n"),
    ("W3 a failed try disconnects peer-to-peer devices", SERVER, "if !peerToPeer, !swapIsRetry { disconnectPeerToPeerClients() }",
     "if !peerToPeer { disconnectPeerToPeerClients() }"),
    ("W4 failures never counted", SERVER, "        listenerFailures += 1\n", ""),
    ("W5 the try at once", SERVER, ".now() + ListenerRetry.delay(afterFailures: listenerFailures), execute: item)", ".now(), execute: item)"),
    ("W6 a try needs Direct Wireless to change", SERVER, "retry || wantedPeerToPeer != peerToPeer", "wantedPeerToPeer != peerToPeer"),
    ("W7 a toggle leaves the try pending", SERVER, "        retryItem?.cancel(); retryItem = nil      // this replacement is the try",
     "        // this replacement is the try"),
    ("W8 a try speaks as Direct Wireless", SERVER, "        if swapIsRetry {\n            print(ListenerRetry.backLine", "        if false {\n            print(ListenerRetry.backLine"),
    ("W9 a try never marked", SERVER, "        swapIsRetry = retry\n", ""),
    ("W10 a registered service keeps the count", SERVER,
     "if ListenerRetry.recovered(ready: false, registered: true, advertises: true) { listenerFailures = 0 }", ""),
    ("W11 ready never resets", SERVER,
     "if ListenerRetry.recovered(ready: true, registered: false, advertises: serviceNameAndType != nil) { listenerFailures = 0 }", ""),
    ("W12 a wake waits", SERVER, "            item.cancel(); retryItem = nil\n            beginSwap(retry: true)\n", "            _ = item\n"),
    ("W13 the wake not passed on", COORD, "if woke { self?.server.retryFailedListenerNow() }", "if woke { }"),
    ("W14 the screens' wake taken for the Mac's", COORD, "let woke = note.name == NSWorkspace.didWakeNotification",
     "let woke = note.name == NSWorkspace.screensDidWakeNotification"),
    ("W15 the menu still says quit", STATUS, 'ListenerRetry.subtitle(error: error))', '"\\(error). Quit and reopen Sill to try again.")'),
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
        r = subprocess.run([os.path.join(OUT, "mutant")], capture_output=True, text=True, timeout=120, cwd=ROOT)
    finally:
        open(full, "w").write(orig)
    failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    ok = r.returncode != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {failed[:2]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
