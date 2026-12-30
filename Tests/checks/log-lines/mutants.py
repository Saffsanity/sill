"""One-place mutants of the log's lines. SCAN: a change to a file scan.py reads as text. MODULE: one to a file main.swift is
compiled with. usage: mutants.py ROOT; MUTANTS_TEXT=1 only says whether each pattern still matches."""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
ROOT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__)); S = "Sources/SillHost/"
B, A, W, P = S + "LineBudget.swift", S + "CaptureAsks.swift", S + "TextFocusWhy.swift", S + "TextFocusPolicy.swift"
C, V, X, O = S + "StreamCoordinator.swift", S + "StreamServer.swift", S + "WindowCapture.swift", S + "AudioCapture.swift"
SCAN = [
    ("the picture started without a line", X, "stream.askStart(of, again: again) {", "stream.startCapture {"),
    ("the picture stopped without a line", X, "stream.askStop(of) { error in", "stream.stopCapture { error in"),
    ("a late stream stopped without a line", X, "stream.askStop(of) { _ in }", "stream.stopCapture { _ in }"),
    ("the sound started without a line", O, "stream.askStart(of, again: false, ", "stream.startCapture(completionHandler: "),
    ("a capture elsewhere", C, "        testPicture.stop(givesBack: false)      // a Conn", "        stream.stopCapture { _ in }\n        testPicture.stop(givesBack: false)      // a Conn"),
    ("an answer that is not told", X, "        startCapture { error in\n            CaptureAsks.shared.answered(ask, error)\n", "        startCapture { error in\n"),
    ("a stop said to be a start", X, "what: .stop, of: of", "what: .start, of: of"),
    ("a restart said to be a start", C, "again: restartOf == source)", "again: false)"),
    ("a word without its reason", C, "server.sendTextFocus(focus, why: why?.words)", "server.sendTextFocus(focus, why: nil)"),
    ("a tap without its reason", C, "to: connection, why: why?.words) }", "to: connection, why: nil) }"),
    ("a device that begins, without its reason", C, "why: textFocus.why?.words, joined: true)", "why: nil)"),
    ("said though it was not sent", V, "if sent { textFocusLines", "do { textFocusLines"),
    ("on the CLI's stdout", V, "at: ProcessInfo.processInfo.systemUptime).forEach { HostLog.shared.append($0) }", "at: ProcessInfo.processInfo.systemUptime).forEach { print($0) }"),
    ("the asks on the CLI's stdout", A, "CaptureAsks { HostLog.shared.append($0) }", "CaptureAsks { print($0) }"),
    ("a window's title", C, "        let display = Self.display(under: id)\n        return .window", "        let display = Self.display(under: id), title = catalog.window(id: id)?.title\n        return .window"),
    ("the lines not begun anew after a lock", V, "                textFocusLines.withheld()\n", ""),
    ("a click waits for its line", C, "        inject(event, in: rect, from: device)\n        logClick(event, in: rect)\n", "        logClick(event, in: rect)\n        inject(event, in: rect, from: device)\n"),
    ("a held one does", C, "inject(event, in: rect, from: device); logClick(event, in: rect)", "logClick(event, in: rect); inject(event, in: rect, from: device)"),
    ("a Pencil's does", C, "        injector.pen(pen, in: rect, from: device)\n        if let event = PenTablet.pointerEvent(for: pen) { logClick(event, in: rect) }\n    }", "        if let event = PenTablet.pointerEvent(for: pen) { logClick(event, in: rect) }\n        injector.pen(pen, in: rect, from: device)\n    }"),
    ("an answer taken of an app no longer in front", S + "TextFocusWatcher.swift", "self.appToAsk() == .app(app) {", "self.appToAsk() != .no(.locked) {"),
]
MODULE = [
    ("one more than the most", B, "written.count < most", "written.count <= most"),
    ("no room again", B, "        written.removeAll { now - $0 >= Self.span }\n", ""),
    ("what was left out not counted", B, "left += 1; return nil", "return nil"),
    ("what was left out said for ever", B, "        defer { left = 0 }\n", ""),
    ("ten minutes for one", B, "span = 60.0", "span = 600.0"),
    ("a restart said as a start", A, 'verb = "restart"', 'verb = "start"'),
    ("Sill's display said as the Mac's", A, 'sills ? "Sill\'s display" : "display") \\($0)', 'sills ? "display" : "display") \\($0)'),
    ("looked at after 2 s", A, "stands: [Double] = [1, 5, 30]", "stands: [Double] = [2, 5, 30]"),
    ("30 s not looked at", A, "stands: [Double] = [1, 5, 30]", "stands: [Double] = [1, 5]"),
    ("a number used twice", A, "        last += 1\n", "        last = max(1, last)\n"),
    ("the asks without a limit", A, "mostAsks = 30,", "mostAsks = 9999,"),
    ("trouble without a limit", A, "mostTrouble = 30", "mostTrouble = 9999"),
    ("a look too soon says it stands", A, "        guard stood >= Self.stands[0] - 0.001 else { return ([], next) }\n", ""),
    ("an answered ask still open", A, "        defer { open[number] = nil }\n", ""),
    ("an answer to a line that was left out", A, "return one.named ? [", "return true ? ["),
    ("one that stood is answered in silence", A, "        open[number]?.named = true\n", ""),
    ("a failure said as an answer", A, "        if let failure { return tell(", "        if let failure, failure.isEmpty { return tell("),
    ("trouble does not say what was asked", A, '\\(what) (\\(one.ask.words))."', '\\(what)."'),
    ("the time since the last look", A, "let stood = now - one.at", "let stood = min(1, now - one.at)"),
    ("an error's words", A, 'return "\\(e.domain) \\(e.code)"', 'return e.localizedDescription + ", \\(e.domain) \\(e.code)"'),
    ("nothing looks by itself", A, "        look(at: number, in: CaptureAskBook.stands[0])\n", ""),
    ("the asks left out not told", A, "(left > 0 ? [\"Capture asks: \\(left) before", "(left < 0 ? [\"Capture asks: \\(left) before"),
    ("a role as the app says it", W, 'else { return "a role of the app\'s own" }', "else { return role }"),
    ("a role of any length", W, "role.count <= 40, ", ""),
    ("why no app was asked not told", W, "if let why = look.notAsked {", "if let why = look.notAsked, why == .locked {"),
    ("macOS and the app said to agree", W, "(appNamedOne ? ", "(false ? "),
    ("a terminal's other view taken for its text", W, 'look.terminal && e.role == "AXTextArea" ?', "look.terminal ?"),
    ("a silent app's cursor not told", W, "assumed ? .assumed :", "false ? .assumed :"),
    ("a slider takes text", W, "let takes = TextFocusPolicy.state(look, assumed: false)?.editable == true", "let takes = e.valueSettable"),
    ("the tap known by its frame alone", W, "look.under == .field ? .onIt : look.textCursor ? .textCursor : .inFrame", ".inFrame"),
    ("how long it was so not told", W, "if let settled { out", "if let settled, settled > 9 { out"),
    ("looks without an answer not told", W, "if unanswered > 0 {", "if unanswered > 99 {"),
    ("the words without a limit", W, "static let most = 60", "static let most = 9999"),
    ("a second word for a field written", W, "let again = focus.editable && inField == true && focus.tap != true && !joined", "let again = false"),
    ("a second word after a tap written", W, "        inField = focus.editable\n", "        if focus.tap != true { inField = focus.editable }\n"),
    ("a tap after a field left out", W, "inField == true && focus.tap != true && !joined", "inField == true && !joined"),
    ("a device that begins left out", W, "inField == true && focus.tap != true && !joined", "inField == true && focus.tap != true"),
    ("none after none left out", W, "let again = focus.editable && inField == true", "let again = focus.editable == inField"),
    ("the first word after a lock left out", W, "mutating func withheld() { inField = nil }", "mutating func withheld() {}"),
    ("a second word counted among the missing", W, "guard !again, let left = budget.take(at: now) else { return [] }", "guard let left = budget.take(at: now), !again else { return [] }"),
    ("a role that says what kind of field it is", W, ', !role.contains("Secure")', ""),
    ("a tap said as a state", W, 'focus.tap == true ? "a tap in a text field" : ', ""),
    ("a device that begins told as a change", W, "let reason = joined ?", "let reason = joined && why == nil ?"),
    ("a tap's reason not kept", P, "                say(TextFocusWhy(look, assumed: assumed != nil, tapped: true, unanswered: unanswered))\n", ""),
    ("a state's reason not kept", P, "        say(TextFocusWhy(look, assumed: assumed != nil, settled: debounce.held(at: now), unanswered: unanswered))\n", ""),
    ("a look with no answer not counted", P, "if look.focus == .noAnswer { unanswered += 1 }", ""),
    ("looks without an answer told again", P, "        self.why = why\n        unanswered = 0\n", "        self.why = why\n"),
    ("a tap's role as the app says it", P, "return TextFocusWhy.said(e.role)", 'return e.role ?? "no role"'),
]
text = {rel: open(os.path.join(ROOT, rel), encoding="utf-8").read() for _, rel, _, _ in SCAN + MODULE}
if os.environ.get("MUTANTS_TEXT"):
    off = [f"{name}: {text[rel].count(old)}" for name, rel, old, _ in SCAN + MODULE if text[rel].count(old) != 1]
    print("\n".join(off) or f"all {len(SCAN + MODULE)} patterns match once"); sys.exit(1 if off else 0)
caught = 0
with tempfile.TemporaryDirectory() as t:
    for name, rel, old, new in SCAN:
        if text[rel].count(old) != 1: print(f"NOT APPLIED {name}: pattern found {text[rel].count(old)} times", flush=True); continue
        path = os.path.join(t, os.path.basename(rel))
        with open(path, "w", encoding="utf-8") as f: f.write(text[rel].replace(old, new))
        r = subprocess.run([sys.executable, "-I", os.path.join(HERE, "scan.py"), ROOT, f"{rel}={path}"], capture_output=True, text=True)
        fails = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        hit = r.returncode == 1 and bool(fails); caught += hit
        print(f"{'caught' if hit else 'MISSED'} {name}{': ' + fails[0][6:120] if fails else ' ' + r.stderr[-300:]}", flush=True)
every = module.mutate("log-lines", MODULE, ROOT)
print(f"{caught + len(MODULE) if every else caught} of {len(SCAN + MODULE)} mutants caught")
sys.exit(0 if every and caught == len(SCAN) else 1)
