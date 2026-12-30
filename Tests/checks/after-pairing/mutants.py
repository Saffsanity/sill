"""Faults the rules of after-pairing must see. usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
ROOT, HERE = sys.argv[1], os.path.dirname(os.path.abspath(__file__))
S, R, H = "iOSClient/StreamClient.swift", "iOSClient/StreamClient+Remote.swift", "iOSClient/StreamClient+Home.swift"
END = "        endAfterPairingWatch()\n"
M = [
    ("a tap on another Mac cut off (0.8.0's)", S, END, ""),
    ("Connect Remotely cut off", R, END + "        reconnect = nil\n", "        reconnect = nil\n"),
    ("the next pairing's card taken away", R, END + "        pairingAttempt += 1\n", "        pairingAttempt += 1\n"),
    ("the next pairing's at home", H, END, ""),
    ("the watch goes on", R, "        watch.cancel()\n        afterPairingWatch = nil\n        if case", "        afterPairingWatch = nil\n        if case"),
    ("the checkmark stays", R, "        afterPairingWatch = nil\n        if case .paired = pairing { pairing = .idle }\n    }", "        afterPairingWatch = nil\n    }"),
    ("any card goes", R, "        afterPairingWatch = nil\n        if case .paired = pairing { pairing = .idle }\n    }", "        afterPairingWatch = nil\n        pairing = .idle\n    }"),
    ("the pairing's failed dial takes the next one's card", R, "        case .afterPairing:\n            endAfterPairingWatch() ", "        case .afterPairing:\n            pairing = .idle "),
    ("a pairing at home never watched", H, "        afterPairingWatch = watch\n", ""),
]
FILES = sorted({m[1] for m in M})
text = {f: open(os.path.join(ROOT, f), encoding="utf-8").read() for f in FILES}
caught = 0
for name, f, old, new in M:
    if text[f].count(old) != 1: print(f"NOT APPLIED {name}: its pattern is in {f} {text[f].count(old)} times"); continue
    with tempfile.TemporaryDirectory() as t:
        for g, body in text.items():
            os.makedirs(os.path.dirname(os.path.join(t, g)), exist_ok=True)
            open(os.path.join(t, g), "w", encoding="utf-8").write(body.replace(old, new) if g == f else body)
        hit = subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True).returncode == 1
        caught += hit
        print(("caught " if hit else "MISSED ") + name, flush=True)
print(f"{caught} of {len(M)} mutants caught")
sys.exit(0 if caught == len(M) else 1)
