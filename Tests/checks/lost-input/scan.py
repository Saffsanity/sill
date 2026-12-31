"""Reads the way a device's input takes through the source, on the Mac and on the device, and fails on a way out that says
nothing: `return`, `continue` or `break` in one of the functions of PATHS that neither counts what it drops (LostInputs,
Stats, NativeTouchState's `lose`, `refusedWhileLocked`; on the device UnsentInput) nor stands in passes.txt with the reason
nothing is lost there. Then the names: every case of LostInput and UnsentInput is used, and docs/BUILD-AND-RUN.md's table
("Where input goes nowhere") has exactly the counters there are.

    scan.py ROOT [FILE=OVERRIDE ...]     FILE a path from ROOT, read from OVERRIDE instead (the mutants')
    scan.py ROOT --list                  every way out, said or passed, to write passes.txt from

What it cannot see: a drop with no way out of its own (an `if` without its `else`). The cases that stand for one of those
are held by "every case is used" alone."""
import collections, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = sys.argv[1]
OVER = dict(a.split("=", 1) for a in sys.argv[2:] if "=" in a)
S, D = "Sources/SillHost/", "iOSClient/"
# Each file's functions on the input's way, by a piece of the source that is there once and ends before its body.
PATHS = {
    S + "StreamServer.swift": ["private func receiveLoop("],
    S + "StreamCoordinator.swift": [
        "private func handle(", "private func dictatedBreak(", "private func refusedWhileLocked(", "for item in dropped {", "private func bringForward(_ steps: ",
        "private func deliver(_ event: InputEvent", "private func deliver(pen: PenInput", "private func releaseHeldInput(",
        "private func raiseIfInteracting(", "private func queueGesture(", "private func performGesture(", "private func tookTouches(",
        "private func handleUnlock("],
    S + "InputInjector.swift": [
        "func apply(_ event: InputEvent", "private func post(_ event: CGEvent)", "private func pinch(", "private func postGesture(",
        "private func pointer(", "func pen(_ input: PenInput", "private func perform(", "private func scroll(", "private func scrollGesture(",
        "private func postScroll(", "private func type(", "func typeUnlock(", "private func key(", "private func post(_ strokes: [KeyStroke]",
        "func chord(", "private func switchInputSource(", "private func specialKey(", "private func post(_ buttons:",
        "private func remindAboutAccessibilityIfNeeded("],
    S + "NativeTouchPolicy.swift": ["mutating func took(_ fingers: [TouchFrame.Finger]", "mutating func bar(", "mutating func tick(", "private mutating func takeBack("],
    S + "NativeTouchHub.swift": ["func took("],
    S + "VirtualTouchscreen.swift": ["func report("],
    S + "VirtualPads.swift": ["func report("],
    S + "PadHub.swift": ["func received("],
    D + "InputOverlay.swift": [
        "strokes.onGesture = {", "@objc private func handleTap(", "private func tap(at", "@objc private func handleLongPress(", "@objc private func handlePan(",
        "private func nativeTouch(", "private func sendMac(", "func scroll(_ state:", "private func scrolled(",
        "override func gestureRecognizerShouldBegin(", "private func pencilDown(", "private func pointerBegan("],
    D + "TrackpadView.swift": [
        "@objc private func handleTap(", "@objc private func handleTwoFingerTap(", "@objc private func handleLongPress(",
        "private func gestureDecided(", "private func sendPadPinch("],
    D + "StreamClient.swift": ["private func sendInput(", "func sendGesture(", "private func sendTouches("],
    D + "SessionLink.swift": ["    func send("],
}
SAID = re.compile(r"\b(LostInputs\.count|UnsentInput\.note|noteNoFinger|Stats\.shared\.bump|refusedWhileLocked|lose|onUnsent\?)\(")
COUNTER = re.compile(r'"((?:in|win|disp|lock|unlock|touch|pad)\.[A-Za-z][\w.>]*)"')
# Files whose every counter is the input's, whatever function it stands in, and the counters no literal on the way names.
WHOLE = [S + "InputInjector.swift", S + "NativeTouchHub.swift", S + "VirtualTouchscreen.swift", S + "VirtualPads.swift", S + "PadHub.swift"]
NAMED = {"disp.heldPress": (S + "DisplayWake.swift", 'heldKey = "disp.heldPress"'), "pad.refused.…": (S + "PadHub.swift", '"pad.refused.\\(why.rawValue)"'),
         "ptr.mac": (S + "PointerWatch.swift", 'bump("ptr.mac")'), "menu.refused": (S + "MenuMirror.swift", 'bump("menu.refused")'),
         "in.ownKeys": (S + "DeviceKeys.swift", 'counter = "in.ownKeys"')}
EXIT = re.compile(r"\b(return|continue|break)\b")
LABEL = re.compile(r"(?m)^[ \t]*(?:case\b[^\n]*?:|default:)")
failed = passed = 0


def rule(ok, what, detail=""):
    global failed, passed
    if ok: passed += 1; print("ok   " + what)
    else: failed += 1; print("FAIL " + what + (": " + detail if detail else ""))


def read(rel):
    with open(OVER.get(rel, os.path.join(ROOT, rel)), encoding="utf-8") as f: return f.read()


def masked(s):
    """`s` with every comment and string blanked, each character where it was."""
    out, i, n = list(s), 0, len(s)

    def blank(a, b):
        for k in range(a, b):
            if out[k] != "\n": out[k] = " "

    def string(i):
        triple = s.startswith('"""', i)
        i += 3 if triple else 1
        while i < n:
            if s.startswith("\\(", i):
                i, depth = i + 2, 1
                while i < n and depth:
                    if s[i] == '"': i = string(i); continue
                    depth += {"(": 1, ")": -1}.get(s[i], 0)
                    i += 1
            elif s[i] == "\\": i += 2
            elif triple and s.startswith('"""', i): return i + 3
            elif not triple and s[i] in '"\n': return i + 1
            else: i += 1
        return n

    while i < n:
        a = i
        if s.startswith("//", i): i = s.find("\n", i); i = n if i < 0 else i
        elif s.startswith("/*", i): i = s.find("*/", i) + 2; i = n if i < 2 else i
        elif s[i] == '"': i = string(i)
        else: i += 1; continue
        blank(a, i)
    return "".join(out)


def body(m, at, piece):
    """Where the braces of what begins at `at` open and close."""
    if piece.endswith("{"): i = at + len(piece) - 1
    else:
        i, depth = m.index("(", at), 0
        while True:
            depth += {"(": 1, ")": -1}.get(m[i], 0)
            i += 1
            if not depth: break
        i = m.index("{", i)
    start, depth = i, 0
    while True:
        depth += {"{": 1, "}": -1}.get(m[i], 0)
        i += 1
        if not depth: return start, i


def exits(s, m, start, end):
    """Each way out between the two: its words (its line, with the line before where it stands alone) and whether it is said."""
    for e in EXIT.finditer(m, start, end):
        i, depth, direct = e.start() - 1, 0, []         # back to the brace this one stands in, leaving out blocks closed before
        while True:
            c = m[i]
            if c == "}": depth += 1
            elif c == "{":
                if not depth: break
                depth -= 1
            elif not depth: direct.append(c)
            i -= 1
        direct = "".join(reversed(direct))
        labels = list(LABEL.finditer(direct))
        if labels: direct = direct[labels[-1].end():]
        a = s.rfind("\n", 0, e.start()) + 1
        code = lambda a: " ".join("".join(c if m[k + a] != " " or c == " " else c for k, c in enumerate(s[a:s.find("\n", a)][:cut(a)])).split())
        cut = lambda a: next((k for k in range(s.find("\n", a) - a) if s.startswith("//", a + k) and m[a + k] == " "), None)
        words = code(a)
        while words in ("return", "break", "continue", "return []", "return nil", "return true", "return false") or words == "":
            a = s.rfind("\n", 0, a - 1) + 1
            before = code(a)
            if before: words = before + " | " + words; break
        yield words, bool(SAID.search(direct))


found, counted, listing = collections.Counter(), set(), []
for rel, pieces in PATHS.items():
    s = read(rel); m = masked(s)
    for piece in pieces:
        if s.count(piece) != 1:
            rule(False, f"{rel} has {piece!r} once", f"{s.count(piece)} times: the scan no longer knows this part of the way"); continue
        start, end = body(m, s.index(piece), piece)
        counted |= set(COUNTER.findall(s[start:end]))
        for words, said in exits(s, m, start, end):
            listing.append((rel, piece, words, said))
            if not said: found[(os.path.basename(rel), piece.strip(), words)] += 1
if "--list" in sys.argv:
    for x in listing: print("said  " if x[3] else "SILENT", os.path.basename(x[0]), "@", x[1].strip(), "@", x[2])
    sys.exit(0)

passes, where = collections.Counter(), None
for n, l in enumerate(open(os.path.join(HERE, "passes.txt"), encoding="utf-8"), 1):
    l = l.rstrip("\n")
    if not l or l.startswith("#"): continue
    if l.startswith("@ "): where = tuple(x.strip() for x in l[2:].split(" @ ")); continue
    words, _, why = l.partition("  ## ")
    if not why.strip(): rule(False, f"passes.txt line {n} says why", l); continue
    times = re.match(r"(\d+)× ", words)
    passes[where + (words[times.end():] if times else words,)] += int(times.group(1)) if times else 1
new = [f"{k[0]}, {k[1]}: {k[2]!r}" + (f" ({n - passes[k]} more than passes.txt has)" if passes[k] else "") for k, n in found.items() if n > passes[k]]
gone = [f"{k[0]}, {k[1]}: {k[2]!r}" for k, n in passes.items() if found[k] < n]
rule(not new, f"each of the {len(listing)} ways out of the input's way says what it drops ({sum(x[3] for x in listing)}) or stands in passes.txt",
     "\n       ".join([""] + new) + "\n     Where it drops something of a device's: a case of LostInput and LostInputs.count (UnsentInput.note on the device). "
     "Where nothing is lost: its line in passes.txt, with why.")
rule(not gone, "passes.txt has no line for a way out that is gone or says something now", "\n       ".join([""] + gone))

everything = {}
for folder in (S, D):
    for f in sorted(os.listdir(os.path.join(ROOT, folder))):
        if f.endswith(".swift") and f not in ("LostInput.swift", "LostInputs.swift", "UnsentInput.swift"): everything[folder + f] = read(folder + f)
host = "\n".join(t for f, t in everything.items() if f.startswith(S)); device = "\n".join(t for f, t in everything.items() if f.startswith(D))
lost = dict(re.findall(r'(?m)^    case (\w+) = "([^"]+)"', read(S + "LostInput.swift")))
unsent = re.findall(r'(?m)^    case (\w+) = "', read(D + "UnsentInput.swift"))
uses = lambda t: set(re.findall(r"\.(\w+)", " ".join(re.findall(r"(?:LostInputs\.count|UnsentInput\.note|\blose)\(([^\n]*)", t))))
idle = [c for c in lost if c not in uses(host)] + [c for c in unsent if c not in uses(device)]
rule(lost and unsent and not idle, f"each of LostInput's {len(lost)} and UnsentInput's {len(unsent)} cases is said somewhere", ", ".join(idle))
# A case the host says at more than one place is said at each of them: with two, taking one away left it "said somewhere".
PLACES = {"forwardLate": 2}     # the app that let the question run out its time, and the one that never came to the front
short = [f"{c} at {n}, not {want}" for c, want in PLACES.items() if (n := len(re.findall(r"(?:LostInputs\.count|\blose)\(\.%s\b" % c, host))) != want]
rule(not short, f"a case said at several places is said at each ({', '.join(f'{c}: {n}' for c, n in PLACES.items())})", ", ".join(short))
release = re.sub(r"(?s)#if DEBUG\n.*?#endif", "", read(D + "UnsentInput.swift"))
rule("print(" not in release and "said" not in masked(release), "a Release build of the app says nothing and keeps nothing (UnsentInput)")
doc = read("docs/BUILD-AND-RUN.md")
table = doc.partition("## Where input goes nowhere\n")[2].partition("\n## ")[0]
rows = re.findall(r"(?m)^\| `([^`]+)` \| (.+) \|$", table)
for f in WHOLE: counted |= set(COUNTER.findall(read(f)))
lying = [n for n, (f, text) in NAMED.items() if text not in read(f)]
rule(not lying, "the counters named by hand are where they are said to be", ", ".join(lying))
names, want = [r[0] for r in rows], set(lost.values()) | counted | set(NAMED)
rule(len(names) == len(set(names)) and set(names) == want, f"docs/BUILD-AND-RUN.md's table has the {len(want)} counters, each once",
     "missing: " + (", ".join(sorted(want - set(names))) or "none") + "; not counted on the way: " + (", ".join(sorted(set(names) - want)) or "none")
     + "; twice: " + (", ".join(sorted({n for n in names if names.count(n) > 1})) or "none"))
print(f"{passed} of {passed + failed} rules")
sys.exit(1 if failed else 0)
