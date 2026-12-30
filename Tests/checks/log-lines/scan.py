"""The source's way to the lines: no start or stop of a capture asked outside SCStream.askStart and askStop, whose ask comes before
the call and whose answer is told; no word of text focus sent without its reason; and no line of either on the CLI's stdout.
usage: scan.py ROOT [REL=FILE ...]   (FILE stands for REL: the mutants)"""
import glob, os, re, sys
root, over = sys.argv[1], dict(a.split("=", 1) for a in sys.argv[2:])
rels = sorted(os.path.relpath(p, root) for p in glob.glob(os.path.join(root, "Sources/SillHost/*.swift")))
text = {r: open(over.get(r, os.path.join(root, r)), encoding="utf-8").read() for r in rels}
code = {r: "\n".join(line.split("//")[0] for line in t.split("\n")) for r, t in text.items()}
at = lambda name: code["Sources/SillHost/" + name]
wrong = []
def check(right, what):
    if not right: wrong.append(what)
    print(("ok: " if right else "FAIL: ") + what)

CAPTURE = "Sources/SillHost/WindowCapture.swift"
# TEST ONLY: a synthetic host's capture of a display (SILL_TEST_SYNTHETIC_DISPLAY).
TESTS = {"Sources/SillHost/SyntheticCapture.swift"}
asks = re.compile(r"(?<!func )\b(startCapture|stopCapture)\b\s*(\(|\{)")
found = [(r, m[1]) for r in rels if r not in TESTS for m in asks.finditer(code[r])]
check(sorted(found) == [(CAPTURE, "startCapture"), (CAPTURE, "stopCapture")], f"macOS is asked for a start and a stop in one place each: {found}")
for name, call, what in (("askStart", "startCapture", "again ? .restart : .start"), ("askStop", "stopCapture", ".stop")):
    body = re.search(r"func " + name + r"\(.*?\n    }\n", at("WindowCapture.swift"), re.S)
    order = [body[0].find(s) for s in ("CaptureAsks.shared.ask(CaptureAsk(what: " + what + ", of: of))", call + " { error in",
                                       "CaptureAsks.shared.answered(ask, error)", "answer(error)")] if body else [-1]
    check(-1 not in order and order == sorted(order), f"{name}: the ask's line, the ask, the answer's line, then the answer")
check(len(re.findall(r"\.askStart\(", at("WindowCapture.swift"))) == 1 and len(re.findall(r"\.askStop\(", at("WindowCapture.swift"))) == 2, "the picture's start, its stop, and the stop of one that started late")
check(len(re.findall(r"\.askStart\(", at("AudioCapture.swift"))) == 1 and len(re.findall(r"\.askStop\(", at("AudioCapture.swift"))) == 2, "the sound's three")
check("again: restartOf == source)" in at("StreamCoordinator.swift"), "a restart is told from a start")

sends = [(r, m[0]) for r in rels for m in re.finditer(r"(?<!func )\bsendTextFocus\((?!to: connection\)).*", code[r])]
check(len(sends) == 3 and all("why: why?.words)" in s or "why: textFocus.why?.words, joined: true)" in s for _, s in sends), f"each word of text focus goes with its reason: {len(sends)} places")
told = re.search(r"func sendTextFocus\(.*?\n    }\n", at("StreamServer.swift"), re.S)[0]
check("client.lastTextFocus = nil }\n                textFocusLines.withheld()\n                return" in told, "and anew after a lock")
check("if sent { textFocusLines.told(focus, why: why, joined: joined" in told and "HostLog.shared.append" in told and "print(" not in told, "said once it is sent, in the log alone")
check("if self.mayRead(), self.appToAsk() == .app(app) {" in at("TextFocusWatcher.swift"), "an answer is taken only of the app still in front")
check(all("print(" not in at(n) for n in ("CaptureAsks.swift", "LineBudget.swift", "TextFocusWhy.swift")) and "CaptureAsks { HostLog.shared.append($0) }" in at("CaptureAsks.swift"), "no line on the CLI's stdout")
made = re.search(r"private func captureOf\(.*?\n    }\n", at("StreamCoordinator.swift"), re.S)
check(bool(made) and "title" not in made[0] and "name" not in made[0].lower(), "what a capture is of, by kind and display")
clicks = [m.start() for m in re.finditer(r"(?<!func )\blogClick\(", at("StreamCoordinator.swift"))]
before = [at("StreamCoordinator.swift")[max(0, i - 160):i] for i in clicks]
check(len(clicks) == 4 and all(re.search(r"(inject\(event, in: rect, from: device\)|injector\.pen\(pen, in: rect, from: device\))[;\s]*(if let event = PenTablet\.pointerEvent\(for: pen\) \{ )?$", b) for b in before),
      f"a click's line, which reads every window on the screens, comes after the click: {len(clicks)} places")
print(f"scan: {len(wrong)} failed")
sys.exit(1 if wrong else 0)
