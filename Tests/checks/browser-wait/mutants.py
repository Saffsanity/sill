"""Each mutant of DiscoveryPolicy's waiting network browser, or of its glue in StreamClient.swift, must fail the
check (main.swift). usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "browser-wait")
os.makedirs(OUT, exist_ok=True)
RULE = "iOSClient/DiscoveryPolicy.swift"
CLIENT = "iOSClient/StreamClient.swift"
MUTANTS = [
    # the rule
    ("B1 a wait counts at once", RULE, "    static let browserWaitLimit = 5.0", "    static let browserWaitLimit = 0.0"),
    ("B2 a wait counts after 30 s", RULE, "    static let browserWaitLimit = 5.0", "    static let browserWaitLimit = 30.0"),
    ("B3 a wait in the background counts", RULE, "        guard foreground, let waitingSince else { return (false, nil) }",
     "        guard let waitingSince else { return (false, nil) }"),
    ("B4 becoming active changes nothing", RULE, "        if becameActive { return (true, nil) }\n", ""),
    ("B5 a wait never counts", RULE, "        return now >= due ? (true, nil) : (false, due)\n    }\n\n    /// Whether the browser made at the return",
     "        return (false, due)\n    }\n\n    /// Whether the browser made at the return"),
    ("B6 strict at the limit", RULE, "        return now >= due ? (true, nil) : (false, due)\n    }\n\n    /// Whether the browser made at the return",
     "        return now > due ? (true, nil) : (false, due)\n    }\n\n    /// Whether the browser made at the return"),
    ("B7 every activation watches", RULE, "        madeAtReturn && !ready", "        !ready"),
    ("B8 a ready browser watched at active", RULE, "        madeAtReturn && !ready", "        madeAtReturn"),
    # the glue
    ("G1 a wait ignored (the old way)", CLIENT, "                browserWaiting(kind, e)   // any other wait", "                _ = e   // any other wait"),
    ("G2 PolicyDenied's wait counts", CLIENT, "            browserStoppedWaiting(kind)   // Local Network's denial is the status's, never a failure\n", ""),
    ("G3 ready never stops the clock", CLIENT, "        case .ready:\n            browserStoppedWaiting(kind)\n", "        case .ready:\n"),
    ("G4 ready never marked", CLIENT, "            networkLife.ready = true\n", ""),
    ("G5 the clock restarts at each wait", CLIENT, "        guard self[keyPath: key].waitingSince == nil else { return }\n        self[keyPath: key].waitingSince",
     "        self[keyPath: key].waitingSince"),
    ("G6 the wait never looked at as it begins", CLIENT, "        lookAtWaitingBrowser(kind, becameActive: false)\n    }\n", "    }\n"),
    ("G7 a lasting wait never a failure", CLIENT, "            browserFailed(kind, life.waitError ?? .posix(.ENETDOWN))\n", ""),
    ("G8 the wait never looked at again", CLIENT,
     "            let work = DispatchWorkItem { [weak self] in self?.lookAtWaitingBrowser(kind, becameActive: false) }\n            self[keyPath: key].waitWork = work\n            DispatchQueue.main.asyncAfter",
     "            let work = DispatchWorkItem { }\n            self[keyPath: key].waitWork = work\n            DispatchQueue.main.asyncAfter"),
    ("G9 becoming active not watched", CLIENT, "            self?.becameActive()\n", ""),
    ("G10 not watched at active", CLIENT, "            networkLife.waitingSince = ProcessInfo.processInfo.systemUptime\n", ""),
    ("G10b the watch never looked at", CLIENT, "            lookAtWaitingBrowser(.network, becameActive: false)\n        }\n    }\n", "        }\n    }\n"),
    ("G11 a wait not judged at active", CLIENT, "            lookAtWaitingBrowser(.network, becameActive: true)\n", ""),
    ("G12 more than once per return", CLIENT, "        networkLife.madeAtReturn = false\n", ""),
    ("G13 never marked made at the return", CLIENT, "        life.madeAtReturn = cameForward ", "        life.madeAtReturn = false "),
    ("G14 a new browser keeps the old one's ready", CLIENT, "        self[keyPath: lifeKey(kind)].ready = false\n", ""),
    ("G15 a failure leaves the wait's look", CLIENT,
     "        self[keyPath: key].waitWork?.cancel()\n        self[keyPath: key].waitWork = nil\n        self[keyPath: key].waitingSince = nil\n        self[keyPath: key].kept",
     "        self[keyPath: key].kept"),
    ("G16 becoming active resets the reconnect's dials", CLIENT, "        let madeAtReturn = networkLife.madeAtReturn\n",
     "        let madeAtReturn = networkLife.madeAtReturn\n        if var r = reconnect { r.rowDials = 0; reconnect = r }\n"),
    ("G17 the hook a failure", CLIENT, "self.browserChanged(.network, .waiting(.posix(.ENETDOWN)))", "self.browserChanged(.network, .failed(.posix(.ENETDOWN)))"),
]
caught = 0
for name, path, old, new in MUTANTS:
    full = os.path.join(ROOT, path)
    orig = open(full).read()
    if orig.count(old) != 1:
        print(f"MISSED {name}: pattern found {orig.count(old)} times"); continue
    try:
        open(full, "w").write(orig.replace(old, new))
        b = subprocess.run(["swiftc", "-O", os.path.join(ROOT, RULE), os.path.join(SP, "main.swift"),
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
