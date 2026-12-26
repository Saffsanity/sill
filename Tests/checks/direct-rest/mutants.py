"""Each mutant of DirectRest.swift, or of its wiring, must fail the check (main.swift). usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "direct-rest")
os.makedirs(OUT, exist_ok=True)
RULE = "Sources/SillHost/DirectRest.swift"
SERVER = "Sources/SillHost/StreamServer.swift"
COORD = "Sources/SillHost/StreamCoordinator.swift"
MODEL = "Sources/SillMenuBar/AppModel.swift"
SETTINGS = "Sources/SillMenuBar/HostSettings.swift"
MUTANTS = [
    # resting
    ("R1 rests under a direct device", RULE, "d.direct == 0 && d.other > 0", "d.other > 0"),
    ("R2 rests with nobody connected", RULE, "d.direct == 0 && d.other > 0", "d.direct == 0"),
    ("R3 offered while it rests", RULE, "on && !resting }", "on }"),
    ("R4 rests with the setting off", RULE, "        resting = on && Self.rests(devices)\n    }", "        resting = Self.rests(devices)\n    }"),
    ("R5 turned on beside a device: not at once", RULE, "        resting = on && Self.rests(devices)\n    }", "        resting = false\n    }"),
    ("R6 the waits swapped", RULE, "rest ? Self.restAfter : Self.offerAfter", "rest ? Self.offerAfter : Self.restAfter"),
    ("R7 no wait before offering", RULE, "offerAfter: TimeInterval = 10", "offerAfter: TimeInterval = 0"),
    ("R8 a wait's end not judged again", RULE, "        guard rest != resting else { return false }\n        resting = rest", "        resting.toggle()"),
    ("R9 off: a device starts a wait", RULE, "        let rest = on && Self.rests(devices)\n        return rest == resting", "        let rest = Self.rests(devices)\n        return rest == resting"),
    ("R10 resting said as off", RULE, 'resting ? "resting" : "on"', 'resting ? "off" : "on"'),
    # the hint
    ("U1 a week", RULE, "days = 14", "days = 7"),
    ("U2 asked again after an answer", RULE, "guard !answered, let unusedSince", "guard let unusedSince"),
    ("U3 every launch starts the days", RULE, "if unusedSince.map({ $0 > now }) ?? true { unusedSince = now }", "unusedSince = now"),
    ("U4 a clock set back", RULE, "unusedSince.map({ $0 > now }) ?? true", "unusedSince == nil"),
    ("U5 a direct connection not noted", RULE, "        if unusedSince != nil { unusedSince = now }\n", ""),
    ("U6 a use while it shows is no answer", RULE, "        if hintDue(now: now) { answered = true }\n        if unusedSince != nil", "        if unusedSince != nil"),
    ("U7 the switch off is no answer", RULE, "            if hintDue(now: now) { answered = true }\n            unusedSince = nil", "            unusedSince = nil"),
    ("U8 off keeps the days", RULE, "            unusedSince = nil\n            return", "            return"),
    ("U9 off is always an answer", RULE, "            if hintDue(now: now) { answered = true }\n            unusedSince = nil", "            answered = true\n            unusedSince = nil"),
    ("U10 noted while off", RULE, "if unusedSince != nil { unusedSince = now }", "unusedSince = now"),
    # the words
    ("C1 the cost unsaid", RULE, "        + \"While no device is connected, this Mac’s Wi\\u{2011}Fi pauses for a moment about twice a second. \"\n", ""),
    ("C2 the second device unsaid", RULE, "; no other device can connect directly until that one leaves", ""),
    # the wiring
    ("W1 a rest disconnects direct devices", SERVER, "        if !direct.on { disconnectPeerToPeerClients() }\n    }\n\n    /// On `queue`, once the setting", "        if !peerToPeer { disconnectPeerToPeerClients() }\n    }\n\n    /// On `queue`, once the setting"),
    ("W2 turned off while resting: direct devices stay", SERVER, "            print(direct.unchangedLine)\n            if !direct.on { disconnectPeerToPeerClients() }", "            print(direct.unchangedLine)"),
    ("W3 a rest refuses a held direct device", SERVER, "swap == .idle, !direct.on, runsPeerToPeer(c)", "swap == .idle, !peerToPeer, runsPeerToPeer(c)"),
    ("W4 the setting ignores the rest", SERVER, "            direct.set(on: on, devices: directDevices)\n            wantedPeerToPeer = direct.offered", "            direct.set(on: on, devices: directDevices)\n            wantedPeerToPeer = on"),
    ("W5 a device's coming unseen", SERVER, "        directDevicesChanged()\n        updateTicking()\n        updateSweep()\n        return true", "        updateTicking()\n        updateSweep()\n        return true"),
    ("W6 its leaving unseen", SERVER, "        directDevicesChanged()\n        updateTicking()\n        updateSweep()\n        updatePictureRests()\n        if client.audioCodec", "        updateTicking()\n        updateSweep()\n        updatePictureRests()\n        if client.audioCodec"),
    ("W7 the listener not replaced", SERVER, "                onDirectResting?(direct.resting)\n                beginSwap()\n", "                onDirectResting?(direct.resting)\n"),
    ("W8 a wait started over and over", SERVER, "            guard directItem == nil else { return }\n", ""),
    ("W9 a remote device taken for direct", SERVER, "{ !$0.route.isRemote && runsPeerToPeer($0.connection) }.count", "{ runsPeerToPeer($0.connection) }.count"),
    ("W10 direct connections never noted", COORD, "                if link == .direct { self.onDirectSession?() }\n", ""),
    ("W11 the days never start", MODEL, "            settings.noteDirectUse()\n        }\n        settings.noteDirectUse()\n", "        }\n"),
    ("W12 Keep On turns it off", SETTINGS, "if turnOff { config.directWireless = false }", "config.directWireless = false"),
    ("W13 Turn Off unanswered", SETTINGS, "        directUse.answered = true\n        if turnOff", "        if turnOff"),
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
