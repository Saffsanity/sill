"""Faults the rules of held-reconnect must see. usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
ROOT, HERE = sys.argv[1], os.path.dirname(os.path.abspath(__file__))
S, R = "iOSClient/StreamClient.swift", "iOSClient/StreamClient+Remote.swift"
AT = "        r.lostAt = ProcessInfo.processInfo.systemUptime\n"
M = [
    ("the return's network taken for the session's (0.8.0's)", S, AT, AT + "        r.pathAtLoss = pathSignature\n"),
    ("its times count from the session's end", S, AT, ""),
    ("beside another reconnect", S, "guard !connected, reconnect == nil else { return }\n" + AT, "guard !connected else { return }\n" + AT),
    ("the network never noted", R, "pathAtLoss: pathSignature,", 'pathAtLoss: "",'),
    ("the network never asked about", R, "pathChangedSinceLoss: pathSignature != r.pathAtLoss", "pathChangedSinceLoss: false"),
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
