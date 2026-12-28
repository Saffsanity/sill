"""Mutants of the runner that gives a check's mutants one build: each changes mutants_once.py or swift_bodies.py in one place,
in a copy, and must make the text part of check.py fail. A pattern not there exactly once is an error. usage: mutants.py ROOT"""
import os, shutil, subprocess, sys, tempfile
HERE, CHECKS = os.path.dirname(os.path.abspath(__file__)), os.path.join(sys.argv[1], "Tests", "checks")
O, B = "mutants_once.py", "swift_bodies.py"
MUTANTS = [
    ("the original where the mutant should be", O, 'put(f"if __sillOn({n}) {{\\n{branch(r, text)}\\n")', 'put(f"if __sillOn({n}) {{\\n{branch(r, base[r.start:r.end])}\\n")'),
    ("a default's mutant the original", O, 'put(f"(__sillOn({n}) ? (\\n{text}\\n) : ")', 'put(f"(__sillOn({n}) ? (\\n{base[r.start:r.end]}\\n) : ")'),
    ("every switch the first mutant's", O, 'put(f"if __sillOn({n}) {{', 'put(f"if __sillOn({wanted[r][0][0]}) {{'),
    ("the mutant's text in the original's place too", O, "put(base[r.start:at] + \"return \"); original(at, r.end, inner)", "put(branch(r, wanted[r][0][1]))"),
    ("one expression not returned", O, 'return f"{text[:at]}return {text[at:]}"', "return text"),
    ("a place in another forgotten", O, "place(r, [x for x in inside if x != r and r.start <= x.start and x.end <= r.end])", "place(r, [])"),
    ("the mutant in a place not checked to be itself", O, "if not swift_bodies.same_region(applied(base, inside), r, end): break", "if False: break"),
    ("only the largest place tried", O, "chosen, level = None, 0", "chosen, level = None, max(map(len, wanted)) - 1"),
    ("a mutant in two places never one", O, "    if len(found) > 1:\n", "    if len(found) > 9:\n"),
    ("half of a mutant in two places", O, "for changes in hunks(base, text):", "for changes in ([h[0]] for h in hunks(base, text)):"),
    ("an inner place beside the one round it", O, "tops = {r for r in tops if not any(", "tops = {r for r in tops if True or not any("),
    ("an error blamed on the whole place", O, "out.update(min(around,", "out.update(max(around,"),
    ("a warning an error", O, r":(\d+):\d+: error:", r":(\d+):\d+: \w+:"),
    ("another file's error", O, "for s in spans.get(os.path.basename(path), [])", "for s in next(iter(spans.values()))"),
    ("the lines counted one off", O, "out, spans, line = [], [], 1", "out, spans, line = [], [], 3"),
    ("a compile known without its flags", O, "sha(json.dumps([flags, sorted(sources.items())]).encode())", "sha(json.dumps([0, sorted(sources.items())]).encode())"),
    ("a compile known by its names", O, "sha(json.dumps([flags, sorted(sources.items())]).encode())", "sha(json.dumps([flags, sorted(sources)]).encode())"),
    ("a type-check taken for a build", O, 'NOT_A_BUILD = {"-typecheck", ', "NOT_A_BUILD = {"),
    ("no binary asked for, a build all the same", O, "if out and sources else None", "if sources else None"),
    ("always the original", O, "SILL_CHECK_MUTANT={number}; export", "SILL_CHECK_MUTANT=0; export"),
    ("the number kept to itself", O, "; export SILL_CHECK_MUTANT\n", "\n"),
    ("the arguments lost", O, 'exec {exe} "$@"', "exec {exe}"),
    ("another process than the one started", O, 'exec {exe} "$@"', '{exe} "$@"'),
    ("the watcher keeps the output open", O, "</dev/null >/dev/null 2>&1 & )", "</dev/null 2>&1 & )"),
    ("the memory never looked at", O, 'if [ "$1" -gt {MEMORY} ]', 'if [ "$1" -lt 0 ]'),
    ("4 GB", O, "MEMORY = 2 * 1024", "MEMORY = 4 * 1024"),
    ("a brace in a comment counted", B, 'if src.startswith("//", i):\n            j = src.find("\\n", i); i = n if j < 0 else j; continue', 'if src.startswith("//", i): i += 2; continue'),
    ("a comment in a comment ends both", B, "if 0 <= a < b: depth", "if False: depth"),
    ("a string's brackets inside another's", B, "i = string_end(src, i); continue", "i += 1; continue"),
    ("raw strings read as plain", B, 'close, escape = quote + "#" * hashes', "close, escape = quote"),
    ("brackets not paired", B, 'not in ("()", "[]", "{}")', 'in ("",)'),
    ("a protocol's requirement a body", B, 'place != "protocol" and (', "("),
    ("a local value a place", B, '(place == "type" or place == "file" and', '(place != "protocol" or place == "file" and'),
    ("the second of two values lost", B, 'if self.at(i) != ",": return\n            i += 1', "return"),
    ("a value goes on into the next line's", B, "or i > first and t.newline and not goes_on(self.src, self.ts[i - 1], t): break\n                if", "or i > first and t.newline and t.text in DECLS: break\n                if"),
    ("a value ends at its first line", B, "or i > first and t.newline and not goes_on(self.src, self.ts[i - 1], t): break\n                if", "or i > first and t.newline: break\n                if"),
    ("a setter gives a value", B, 'self.pair[i], word == "get")', "self.pair[i], True)"),
    ("get and set one body", B, "if not self.accessors(i): self.add", "if True: self.add"),
    ("a function without -> gives a value", B, 'value = "->" in said and', 'value = "->" not in said or'),
    ("defaults not read", B, 'self.add("default", k + 1, e); k = e', "k = e"),
    ("a default ends at a comma in its brackets", B, 'e = self.pair[e] + 1 if self.at(e) in ("(", "[", "{") else e + 1', "e += 1"),
    ("two statements one expression", B, "or i and t.newline and not goes_on(text, ts[i - 1], t): return False", ": return False"),
    ("a statement one expression", B, "if not ts or ts[0].text in STATEMENTS or", "if not ts or"),
    ("the place anywhere", B, "r.start == region.start and r.end == end and", "r.start == region.start and"),
]
texts = {f: open(os.path.join(CHECKS, f), encoding="utf-8").read() for f in (O, B)}
for name, f, old, new in MUTANTS:
    if texts[f].count(old) != 1 or old == new: sys.exit(f"error: {name}: its pattern is in {f} {texts[f].count(old)} times")
caught = 0
for name, f, old, new in MUTANTS:
    with tempfile.TemporaryDirectory() as t:
        for g, text in texts.items():
            with open(os.path.join(t, g), "w", encoding="utf-8") as out: out.write(text.replace(old, new) if g == f else text)
        try: r = subprocess.run([sys.executable, os.path.join(HERE, "check.py"), t, "--text"], capture_output=True, text=True, timeout=120)
        except subprocess.TimeoutExpired: caught += 1; print(f"{name}: caught (timed out)"); continue
        said = [l for l in r.stdout.splitlines() if l.startswith("FAIL")] or r.stderr.strip().splitlines()[-1:]
        caught += r.returncode != 0
        print(f"{name}: " + (f"caught ({said[0][:120] if said else r.returncode})" if r.returncode else "SURVIVED"))
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
