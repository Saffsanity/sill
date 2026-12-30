"""Faults the rules of dial-limits must see. usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
ROOT, HERE = sys.argv[1], os.path.dirname(os.path.abspath(__file__))
S, H = "iOSClient/StreamClient.swift", "iOSClient/StreamClient+Home.swift"
W = "guard let self, self.connection === c, !self.connected, c.state != .ready else { return }"
R = "guard let self, self.connection === c, !self.connected, self.reconnect != nil, c.state != .ready else { return }"
M = [
    ("a connection that got through late is cut off (0.8.0's)", S, W, W.replace(", c.state != .ready", "")),
    ("a session is cut off", S, W, W.replace(", !self.connected", "")),
    ("another dial is cut off", S, W, W.replace(" self.connection === c,", "")),
    ("the reconnect's cuts off one that got through", S, R, R.replace(", c.state != .ready", "")),
    ("the reconnect's limit on a tap", S, R, R.replace(" self.reconnect != nil,", "")),
    ("no limit for the first window list", S, "self.awaitFirstList(c)   // connected at its first window list", "_ = c   // connected at its first window list"),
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
