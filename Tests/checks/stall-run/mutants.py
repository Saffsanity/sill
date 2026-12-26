"""Each mutant of StallRun.swift, or of its wiring in Door.swift, StreamServer.swift, RemoteAccess.swift, TestHooks.swift and
StatusText.swift, must fail the check (main.swift). The repository is never changed: a mutant of the rule is compiled from a
copy, one of the wiring is read from a copy (SILL_CHECK_ROOT). usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
ROOT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
RULE = "Sources/SillHost/StallRun.swift"
DOOR = "Sources/SillHost/Door.swift"
SERVER = "Sources/SillHost/StreamServer.swift"
ACCESS = "Sources/SillHost/RemoteAccess.swift"
HOOKS = "Sources/SillHost/TestHooks.swift"
STATUS = "Sources/SillMenuBar/StatusText.swift"
MUTANTS = [
    # the rule
    ("R1 said at the second", RULE, "static let says = 3", "static let says = 2"),
    ("R2 over after an hour", RULE, "static let span: Double = 600", "static let span: Double = 3600"),
    ("R3 the listener replaced at every run", RULE, "{ now - $0 >= Self.replaceEvery } ?? true", "{ _ in true } ?? true"),
    ("R4 never replaced", RULE, "{ now - $0 >= Self.replaceEvery } ?? true", "{ now - $0 >= Self.replaceEvery } ?? false"),
    ("R5 replaced within the hour, not after", RULE, "now - $0 >= Self.replaceEvery", "now - $0 < Self.replaceEvery"),
    ("R6 an old run goes on", RULE, "        if isOver(now: now) { forget() }\n", ""),
    ("R7 a source named each time", RULE, "        if !from.contains(source) { from.append(source) }\n", "        from.append(source)\n"),
    ("R8 no help said without a replacement", RULE, "        guard replacedNow else { return .nothing }\n", ""),
    ("R9 no help said at every one after", RULE, "return since == Self.says ? .noHelp : .nothing", "return since >= Self.says ? .noHelp : .nothing"),
    ("R10 no help said at once", RULE, "return since == Self.says ? .noHelp : .nothing", "return since == 1 ? .noHelp : .nothing"),
    ("R11 a device that gets in leaves the count", RULE, "        defer { forget() }\n", ""),
    ("R12 the end said though the run was not", RULE, "guard said, !isOver(now: now) else { return .quiet }", "guard count > 0, !isOver(now: now) else { return .quiet }"),
    ("R13 the end said of a run long over", RULE, "guard said, !isOver(now: now) else { return .quiet }", "guard said else { return .quiet }"),
    ("R14 an earlier run's replacement named", RULE, "replacedNow ? replacedAt.map { now - $0 } : nil", "replacedAt.map { now - $0 }"),
    ("R15 the last replacement forgotten with the run", RULE, "replacedNow = false; lastAt = -.infinity }", "replacedNow = false; replacedAt = nil; lastAt = -.infinity }"),
    ("R16 no run is over too", RULE, "count > 0 && now - lastAt >= Self.span", "now - lastAt >= Self.span"),
    ("R17 this Mac's own connections count", RULE, "        !fromThisMac && [", "        ["),
    ("R18 the internet's count", RULE, '["lan", "direct"]', '["lan", "direct", "internet"]'),
    ("R19 a VPN's count", RULE, '["lan", "direct"]', '["lan", "direct", "vpn"]'),
    ("R24 peer-to-peer Wi-Fi's do not", RULE, '["lan", "direct"]', '["lan"]'),
    ("R20 the replacement unsaid", RULE, '(replacing ? " Replacing the listener once, on its own port." : "")', '""'),
    ("R21 the firewall named while it is off", RULE, '        firewallOff ? String(localized: "A network filter or security app', '        !firewallOff ? String(localized: "A network filter or security app'),
    ("R22 the sources unsaid", RULE, ", from \\(from), and none", ", and none"),
    ("R23 the time since the replacement unsaid", RULE, ", \\(Int($0.rounded())) s after the listener was replaced", ", \\(Int($0.rounded()) * 0) s after the listener was replaced"),
    # the wiring
    ("W1 a refused key leaves the run", DOOR, "                refusals.count(word)\n                gotIn(p)            // the door judged what it sent: nothing held it\n", "                refusals.count(word)\n"),
    ("W2 a finished handshake leaves the run", DOOR, "            if let p = pending[id] { gotIn(p) }\n", ""),
    ("W3 a stall not in the run", DOOR, "            Stats.shared.bump(\"door.stalled\")\n            stalled(p)\n", "            Stats.shared.bump(\"door.stalled\")\n"),
    ("W4 this Mac's failures not counted", DOOR, "failedHere: error.map(Self.failedHere) ?? false", "failedHere: false"),
    ("W5 the summary without its sources", DOOR, "stalls.count(DoorPolicy.stallCount(end, from: from(p)))", "stalls.count(end)"),
    ("W6 said while a device is connected", DOOR, "guard isADevices(p), server?.servesDevice(remote: kind == .remote) != true else { return }", "guard isADevices(p) else { return }"),
    ("W7 whoever it is", DOOR, "guard isADevices(p), server?.servesDevice(remote: kind == .remote) != true else { return }", "guard server?.servesDevice(remote: kind == .remote) != true else { return }"),
    ("W8 the remote door replaces the home door's listener", DOOR, "replace && kind == .home && server?.replaceStalledListener() == true", "replace && server?.replaceStalledListener() == true"),
    ("W9 the menu never told", DOOR, "from: DoorPolicy.names(stallRun.from), replacing: replacing))\n            onStalls?(true)\n", "from: DoorPolicy.names(stallRun.from), replacing: replacing))\n"),
    ("W10 the menu's line for good", DOOR, "            stallRun.forget()\n            onStalls?(false)\n", "            stallRun.forget()\n"),
    ("W11 a device in leaves the menu's line", DOOR, "        print(StallRun.overLine(door: DoorPolicy.name(kind), replacedAgo: ago))\n        onStalls?(false)\n", "        print(StallRun.overLine(door: DoorPolicy.name(kind), replacedAgo: ago))\n"),
    ("W12 the test hook on any host", DOOR, "if testHost, Self.testStalls { return true }", "if Self.testStalls { return true }"),
    ("W13 the CLI's listener replaced", SERVER, "guard onListenerFailed != nil || (testHost && Door.testStalls), started, swap == .idle, retryItem == nil else { return false }", "guard started, swap == .idle, retryItem == nil else { return false }"),
    ("W14 replaced beside another replacement", SERVER, "(testHost && Door.testStalls), started, swap == .idle, retryItem == nil else { return false }", "(testHost && Door.testStalls), started else { return false }"),
    ("W15 a client on this Mac is a device", SERVER, "$0.route.isRemote == remote && StallRun.counts(origin: $0.route.origin.rawValue, fromThisMac: false) }", "$0.route.isRemote == remote }"),
    ("W16 the remote door's run untold", ACCESS, "        door.onStalls = { [weak self] on in Task { @MainActor in self?.stallsChanged(.remote, on) } }\n", ""),
    ("W17 the home door's run untold", ACCESS, "            home.onStalls = { [weak self] on in Task { @MainActor in self?.stallsChanged(.home, on) } }\n", ""),
    ("W18 the status without it", ACCESS, "        remote.connectionsStall = !stalling.isEmpty\n", ""),
    ("W19 the hook unlisted", HOOKS, ' "SILL_TEST_STALLS",', ""),
    ("W20 beside the firewall's own line", STATUS, "let stalls = !homeDoorClosed && firewallBlocks == nil && s.remote?.connectionsStall == true", "let stalls = s.remote?.connectionsStall == true"),
    ("W21 the icon as ever", STATUS, "|| firewallBlocks != nil || stalls", "|| firewallBlocks != nil"),
    ("W22 the firewall named though off", STATUS, "StallRun.subtitle(firewallOff: s.firewall == .off)", "StallRun.subtitle(firewallOff: false)"),
]
caught = 0
with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "check")
    def build(rule, to):
        return subprocess.run(["swiftc", "-O", "-package-name", "sill", rule, os.path.join(HERE, "main.swift"), "-o", to], capture_output=True, text=True)
    b = build(os.path.join(ROOT, RULE), exe)
    if b.returncode != 0: sys.exit(f"the check does not compile:\n{b.stderr[:800]}")
    for name, path, old, new in MUTANTS:
        text = open(os.path.join(ROOT, path)).read()
        if text.count(old) != 1:
            print(f"MISSED {name}: pattern found {text.count(old)} times"); continue
        copy = os.path.join(t, "root", path)
        os.makedirs(os.path.dirname(copy), exist_ok=True)
        open(copy, "w").write(text.replace(old, new))
        run, env = exe, dict(os.environ, SILL_CHECK_ROOT=os.path.join(t, "root"))
        if path == RULE:
            run = os.path.join(t, "mutant")
            b = build(copy, run)
            if b.returncode != 0:
                print(f"MISSED {name}: DOES NOT COMPILE\n{b.stderr[:600]}"); os.remove(copy); continue
        r = subprocess.run([run], capture_output=True, text=True, timeout=120, cwd=ROOT, env=env)
        os.remove(copy)
        failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
        ok = r.returncode != 0
        caught += ok
        print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing" + (f", e.g. {failed[0][:110]}" if failed else ""))
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
