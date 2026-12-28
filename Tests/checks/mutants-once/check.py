"""The runner that gives a check's mutants one build (../mutants_once.py, ../swift_bodies.py). Usage: check.py CHECKS [--text]
CHECKS: the folder those two files are in. --text: without the toy check run both ways (that part compiles Swift)."""
import os, re, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKS = os.path.abspath(sys.argv[1])
sys.dont_write_bytecode = True
sys.path.insert(0, CHECKS)
import mutants_once as once, swift_bodies as bodies

passed = failed = 0


def check(ok, what):
    global passed, failed
    if ok: passed += 1
    else: failed += 1; print(f"FAIL: {what}")


SAMPLE = open(os.path.join(HERE, "sample.swift"), encoding="utf-8").read()
PLACES = bodies.regions(SAMPLE)


def place(kind, begins):
    """The one place of this kind whose text begins so."""
    found = [r for r in PLACES if r.kind == kind and SAMPLE[r.start:r.end].strip().startswith(begins)]
    return found[0] if len(found) == 1 else None


# 1. The places of the sample: these and no others.
WANT = [
    ("first", ["5", '"a } brace', "0.6", "0.65", "[", '#"raw', "1\n        + 2\n        + 3", "3", "0", "{ let k = 4; return k }"]),
    ("default", ["7", "1", "[1, 2]", "{ $0 + 1 }"]),
    ("body", ["count += 1", '"sample"', "x + 1", "x = newValue - 1", "switch x", "String(rawValue", "self.x = x", "x * i", "a.x < b.x", "count",
              "x = f(v)", "func inner", "m * 2", "a < b ?", 'print("""']),
]
for kind, begins in WANT:
    have = sorted(SAMPLE[r.start:r.end].strip() for r in PLACES if r.kind == kind)
    check(len(have) == len(begins) and all(any(h.startswith(b) for h in have) for b in begins), f"the sample's places of kind {kind}: {[h[:20] for h in have]}")
check([SAMPLE[r.start:r.end] for r in PLACES if r.kind == "first"][:4] == ["5", '"a } brace \\(["k": 1].map { "\\($0.key)){" }.count) in a string"', "0.6", "0.65"],
      "each value of `let a = 1, b = 2` by itself, a string whole")
for begins, value in [('"sample"', True), ("x + 1", True), ("x = newValue", False), ("count += 1", False), ("self.x = x", False), ("x * i", True), ('print("""', False)]:
    r = place("body", begins)
    check(r is not None and r.value == value, f"whether the body {begins!r} gives a value")
for text, one in [(" a + b ", True), (" a\n    .b()\n    + c ", True), ("a ? b : c // d\n", True), ("a; b", False), ("a\nb", False), ("x = 3", False), ("let a = 1", False),
                  ("return a", False), ("switch a { default: 1 }", False), ("f { $0 = 1 }", True), ("a == b", True), ("try a()", True), ("a!\nb()", False), ("x += 1", False), ("", False)]:
    check(bodies.single_expression(text) == one, f"one expression or not: {text!r}")
for broken in ['let a = "open', "func f() { (", "func f() { ( } )", "/* open", "let r = #/a/#"]:
    try: bodies.regions(broken); check(False, f"read, though it cannot be: {broken!r}")
    except bodies.Unreadable: check(True, "")


# 2. A switch says what the mutant says, and with no mutant on what the original says: the switched file with every choice
#    made, token for token (without the brackets, braces and `return` the switch itself needs).
def chosen(text, number):
    """The switched text as a run with this mutant on reads it."""
    def closing(at):
        """After the bracket that closes the one at `at`."""
        depth = 0
        for t in tokens_from(text, at):
            depth += (t.text in ("(", "{", "[")) - (t.text in (")", "}", "]"))
            if depth == 0: return t.end
    while (m := re.search(r"if __sillOn\(\d+\) \{|\(__sillOn\((\d+)\) \? \(", text)):
        if m.group(1):                                      # (on ? (its) : …)
            after, end = closing(m.start()), closing(m.end() - 1)
            taken = text[m.end():end - 1] if int(m.group(1)) == number else text[end + len(" : "):after - 1]
        else:                                               # if on { its } else if … else { the original }
            at, taken = m.start(), None
            while (on := re.compile(r"if __sillOn\((\d+)\) ").match(text, at)):
                end = closing(on.end())
                if int(on.group(1)) == number and taken is None: taken = text[on.end() + 1:end - 1]
                at = end + len(" else ")
            after = closing(at)
            if taken is None: taken = text[at + 1:after - 1]
        text = text[:m.start()] + taken + text[after:]
    return text


def tokens_from(text, at):
    """The tokens from `at` on, as far as they can be read."""
    i = at
    while i < len(text):
        if text[i].isspace(): i += 1; continue
        if text.startswith("//", i): i = (text + "\n").index("\n", i); continue
        if text.startswith("/*", i): i = text.index("*/", i) + 2; continue
        end = bodies.string_end(text, i) if text[i] == '"' or re.match(r'#+"', text[i:i + 8]) else i + 1
        yield bodies.Token("", text[i:end], i, end, False); i = end


def plain(text): return [t.text for t in bodies.tokens(text) if t.text not in ("return", "(", ")")]


MUTANTS = [     # (old, new, how many places; 0: not a switch)
    ("wait = 0.6", "wait = 0.7", 1), ("glint = 0.65", "glint = 0.6", 1), ("(rawValue.prefix(1))", "(rawValue.prefix(2))", 1), ("x + 1 }", "x + 2 }", 1),
    ("newValue - 1", "newValue", 1), ("count += 1", "count -= 1", 1), ("        + 2\n", "", 1), ("_ v: Int = 7", "_ v: Int = 8", 1), ("{ $0 + 1 }", "{ $0 }", 1), ("[Int] = [1, 2]", "[Int] = [1, 3]", 1),
    ("if i > 5 { break }", "", 1), ("m * 2", "m * 3", 1), ("sum += inner(i)", "sum += i", 1), ("x = f(v)", "guard v > 0 else { return }\n        x = f(v)", 1),
    ("a < b ? [a, b] : [b, a]", "let c = [a, b]; return c", 1), ("case 0: .none", "case 1: .none", 1), ("self.x = x", "self.x = x + 1", 1),
    ('{ "three" ', '{ "four" ', 1), ('"one": [1, 2]', '"one": [1]', 1), ("5, other", "6, other", 1), ("count) in a", "count) in the", 1), ("x: Int = 3 {", "x: Int = 4 {", 1),
    ('none = "no"', 'none = "none"', 0), ("static let wait", "static var wait", 0), ("func told() -> Int { count }", "func told() -> Int { count + 0 }; func more() { }", 0),
    ("init(x: Int) { self", "init(x: Int, y: Int = 0) { self", 0), ("{ x * i }", "{ x * i } }\nstruct More {", 0), ("var count = 0", "var count: Int8 = 0", 0),
]
texts, wanted, n = {}, {}, 0
for old, new, places in MUTANTS:
    check(SAMPLE.count(old) == 1, f"the sample has {old!r} once")
    mutated = SAMPLE.replace(old, new)
    found = once.placed(SAMPLE, PLACES, mutated)
    check(len(found or []) == places, f"{old!r} for {new!r}: {len(found or [])} places, not {places}")
    if not found: continue
    n += 1; texts[n] = mutated
    for r, text in found: wanted.setdefault(r, []).append((n, text))
# One mutant in two places, and one in a function and in the function inside it: the outer place holds both.
for pair, places in [((("wait = 0.6", "wait = 0.8"), ("m * 2", "m * 4")), 2), ((("m * 2", "m * 5"), ("i > 5", "i > 6")), 1),
                     ((("glint = 0.65", "glint = 0.75"), ("m * 2", "m * 6"), ("i > 5", "i > 7")), 2)]:
    mutated = SAMPLE
    for old, new in pair: mutated = mutated.replace(old, new)
    found = once.placed(SAMPLE, PLACES, mutated)
    check(len(found or []) == places, f"{pair}: {len(found or [])} places, not {places}")
    if found:
        n += 1; texts[n] = mutated
        for r, text in found: wanted.setdefault(r, []).append((n, text))
switched, spans = once.switched(SAMPLE, wanted)
check(plain(chosen(switched, 0)) == plain(SAMPLE), "no mutant on: the original")
for number, mutated in texts.items():
    check(plain(chosen(switched, number)) == plain(mutated), f"mutant {number} on: its own text")
check(len({tuple(plain(chosen(switched, x))) for x in [0, *texts]}) == len(texts) + 1, "every mutant another text")
for body in ("m * 2", "x + 1", "a < b ? "):
    check(f"return {body}" in switched, f"one expression among several is returned by name: {body}")
check("if __sillOn" in switched and "switch __sill" not in switched, "ifs, never a switch statement: a `break` in a mutant leaves its loop")

# 3. An error of the compiler's takes out the mutants it stands in, and no others.
lines = switched.split("\n")
at = next(i for i, l in enumerate(lines, 1) if "sum += i" in l and "inner" not in l)
beside = next(i for i, l in enumerate(lines, 1) if "m * 3" in l)
who = once.refused(f"/x/sample.swift:{at}:9: error: no\n/x/sample.swift:{beside}:1: warning: no\n/x/other.swift:{beside}:1: error: no\n", {"sample.swift": spans})
check(len(who) == 1 and "sum += i\n" in texts[next(iter(who), 1)], f"the error in one mutant's text: {who}")
check(all(f"__sillOn({s[2][0]})" in lines[s[0] - 1] for s in spans if len(s[2]) == 1), "each mutant's lines begin where it does")
check(once.refused("/x/sample.swift:1:1: error: no\n", {"sample.swift": spans}) == set(), "an error outside every switch names none")
whole = max(spans, key=lambda s: len(s[2]))
check(once.refused(f"/x/sample.swift:{whole[1]}:1: error: no\n", {"sample.swift": spans}) <= set(whole[2]), "an error in the place itself names its own mutants")

# 4. What a compile is known by.
check(once.key(["-O"], {"a": "1", "b": "2"}) == once.key(["-O"], {"b": "2", "a": "1"}), "in any order")
check(len({once.key(["-O"], {"a": "1"}), once.key([], {"a": "1"}), once.key(["-O"], {"a": "2"}), once.key(["-O"], {"b": "1"})}) == 4, "flags, text and name count")
with tempfile.TemporaryDirectory() as t:
    a = os.path.join(t, "a.swift"); open(a, "w").close()
    check(once.parsed(["-O", a, "-o", "x", "-package-name", "sill"]) == ([a], ["-O", "-package-name", "sill"], "x"), "a build read")
    check(once.parsed(["-typecheck", a, "-o", "x"]) is None and once.parsed([a]) is None and once.parsed(["-emit-library", a, "-o", "x"]) is None, "what is no program is left to swiftc")

    # 5. The script that stands for a mutant's binary: the mutant's number, its arguments and exit, the same process, the memory.
    def started(program, number=7, seconds=30):
        exe, path = os.path.join(t, "program"), os.path.join(t, "start")
        once.write(exe, f"#!{sys.executable}\n{program}\n", 0o755); once.write(path, once.starter(exe, number, "a test"), 0o755)
        began = time.time(); r = subprocess.Popen([path, "one two"], stdout=subprocess.PIPE, text=True)
        try: out = r.communicate(timeout=seconds)[0]
        except subprocess.TimeoutExpired: r.kill(); out = r.communicate()[0]
        return r.returncode, out.split("\n")[0], r.pid, time.time() - began
    status, out, pid, _ = started("import os, sys\nprint(os.environ['SILL_CHECK_MUTANT'], sys.argv[1], os.getpid())\nsys.exit(3)")
    check(status == 3 and out == f"7 one two {pid}", f"started as itself: {status} {out!r}")
    status, _, _, took = started("import time\ntime.sleep(20)", seconds=2)
    check(status == -9 and took < 6, f"a time limit ends it, and nothing keeps its output open: {status} after {took:.0f} s")
    quickest = min(started("print()")[3] for _ in range(5))
    check(quickest < 0.9, f"over when its program is, not a second later with its watcher: {quickest:.1f} s")
    kept, once.MEMORY = once.MEMORY, 150 * 1024
    status, _, _, took = started("import time\nx = b'1' * (300 << 20)\ntime.sleep(20)")
    check(status == -9 and took < 15, f"stopped at its memory: {status} after {took:.0f} s")
    once.MEMORY = kept
    check(kept == 2 << 20, "2 GB")

# 6. Both ways, on a check of its own with a mutant of each sort: the same words for each, and which shared the build.
EXPECTED = {"a body of one expression": "caught", "a first value": "caught", "a value nobody checks": "SURVIVED", "a default": "caught", "a loop not left": "caught",
            "two statements for one expression": "caught", "code nobody runs": "SURVIVED", "an enum's raw value": "caught", "a signature": "caught",
            "no such name": "DOES NOT COMPILE", "never ends": "caught"}
if "--text" not in sys.argv:
    with tempfile.TemporaryDirectory() as t:
        t = os.path.realpath(t); here = os.path.join(t, "Tests", "checks"); os.makedirs(here)
        for f in ("common.sh", "mutants_once.py", "swift_bodies.py"): shutil.copy(os.path.join(CHECKS, f), here)
        shutil.copytree(os.path.join(HERE, "toy"), os.path.join(here, "toy"))
        def both(old):
            r = subprocess.run([os.path.join(here, "toy", "run.sh"), "--mutants"], capture_output=True, text=True, env=dict(os.environ, SILL_MUTANTS_OLD=old))
            lines = r.stdout.splitlines()
            return r.returncode, [l for l in lines if not l.startswith("mutants_once:")], [l for l in lines if l.startswith("mutants_once:")], r.stderr
        new, old = both(""), both("1")
        check(new[:2] == old[:2], "both ways the same words:\n  " + "\n  ".join(new[1]) + "\nagainst\n  " + "\n  ".join(old[1]))
        got = dict(once.verdicts("\n".join(new[1])))
        check(got == EXPECTED, f"the verdicts: {got}")
        check(new[0] == 1 and "8 of 11 mutants caught" in new[1], f"the count, and a failure for it: {new[0]}")
        check(bool(new[2]) and new[2][0].startswith("mutants_once: 8 in 1 build, 3 compiled one by one (") and "2 a declaration" in new[2][0]
              and "1 refused by the compiler" in new[2][0], f"which shared the build: {new[2]} {new[3][-300:]}")
        check(not old[2], "SILL_MUTANTS_OLD=1: the script alone")
        check(os.listdir(os.path.join(t, ".build", "checks", "toy")) == ["mutants.log"], f"nothing left: {os.listdir(os.path.join(t, '.build', 'checks', 'toy'))}")
        r = subprocess.run([sys.executable, os.path.join(CHECKS, "mutants_once.py"), "--in", t, "toy"], capture_output=True, text=True)
        there = [l for l in r.stdout.splitlines() if not l.startswith("mutants_once:")]
        check(r.returncode == 1 and there[:-1] == new[1] and there[-1].startswith("toy: mutants FAILED (exit status 1; 8 of 11)"), f"another worktree's, the same words: {there[-3:]}")
        # A build that fails the check with no mutant on is not used.
        broken = os.path.join(here, "mutants_once.py"); text = open(broken).read()
        open(broken, "w").write(text.replace("__sillMutant == n }", "__sillMutant == n || n == 1 }"))
        r = both("")
        check(r[1] == old[1] and any("does not pass in the one build" in l for l in r[2]) and any("mutants_once: 0 in 0 builds" in l for l in r[2]), f"a build that is not the check: {r[2]}")
print(f"mutants-once: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
