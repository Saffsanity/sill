#!/usr/bin/env python3
"""Runs a check's mutants with ONE compile for all of them that can be a switch, instead of one compile each. Every check's
`run.sh --mutants` goes through it (run_mutants in common.sh); no mutants.py knows of it.

    Tests/checks/<name>/run.sh --mutants                       through one build
    SILL_MUTANTS_OLD=1 Tests/checks/<name>/run.sh --mutants    the old way: a compile a mutant
    python3 Tests/checks/mutants_once.py --plan NAME …         only how many can share a build: compiles and runs nothing
    python3 Tests/checks/mutants_once.py --compare NAME …      both ways: the same verdicts? and the time of each
    python3 Tests/checks/mutants_once.py --in WORKTREE NAME …  another worktree's checks, one whose branch has no such file yet
    (SILL_MUTANTS_KEEP=1 keeps .build/checks/<name>/once: the switched source, the plan, the build's log)

How. A `swiftc` of this file's own stands first in the PATH of the check's scripts, and the check runs three times over:
1. The plan. run.sh, then mutants.py, with a swiftc that compiles nothing: it notes the sources it was given and leaves a
   stand-in for the binary. What a mutant's sources differ in from the check's own is that mutant, whatever wrote it.
2. The build. Where the difference lies in a function's body, a property's first value or a parameter's default
   (swift_bodies.py), that whole place becomes `if __sillOn(7) { the mutant's } else { the original }`, all in one copy of
   the sources, compiled once with the check's own flags. A switch the compiler refuses is taken out and the rest compiled
   again. Then run.sh itself, with this build and no mutant on, must pass: a build that fails it is not used at all.
3. The run. mutants.py again: for a mutant in the build, swiftc writes a script that starts the build with
   SILL_CHECK_MUTANT=7; for any other (a declaration, an enum's raw value, one meant not to compile) the real swiftc
   compiles as before. The verdicts, their words, the count and the time limits are mutants.py's own.

In step 3 a mutant's process, in the build or by itself, is also stopped at 2 GB of memory (on 2026-12-26 one that never
ended took 15): it then counts as its script counts any run that a signal ended. The repository is never changed."""
import difflib, hashlib, json, os, re, shlex, shutil, signal, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
MEMORY = 2 * 1024 * 1024            # KB a mutant may hold
TRIES = 12                          # compiles of the one build, each without the switches the one before refused
NOT_A_BUILD = {"-typecheck", "-parse", "-c", "-frontend", "-emit-library", "-emit-module", "-emit-object", "-version", "--version", "-dump-ast"}
SUPPORT = """import Darwin
/// The mutant that is on in this run (Tests/checks/mutants_once.py); 0: none.
public let __sillMutant: Int32 = getenv("SILL_CHECK_MUTANT").map { atoi($0) } ?? 0
@inline(__always) public func __sillOn(_ n: Int32) -> Bool { __sillMutant == n }
"""


def sha(data): return hashlib.sha1(data).hexdigest()


def read(path):
    with open(path, "rb") as f: return f.read()


def write(path, text, mode=None):
    with open(path, "wb" if isinstance(text, bytes) else "w", **({} if isinstance(text, bytes) else {"encoding": "utf-8", "newline": ""})) as f: f.write(text)
    if mode: os.chmod(path, mode)


# ---- the swiftc the check's scripts find ----

def parsed(argv):
    """(sources, flags, the binary) of a swiftc command that builds a program; None for any other."""
    sources, flags, out, i = [], [], None, 0
    while i < len(argv):
        a = argv[i]
        if a in NOT_A_BUILD: return None
        if a == "-o" and i + 1 < len(argv): out = argv[i + 1]; i += 1
        elif a.endswith(".swift") and os.path.isfile(a): sources.append(os.path.abspath(a))
        else: flags.append(a)
        i += 1
    return (sources, flags, out) if out and sources else None


def key(flags, sources):
    """What a compile is known by: its flags and each source's name and text, in any order. sources: {name: hash}."""
    return sha(json.dumps([flags, sorted(sources.items())]).encode())


def starter(exe, number, note):
    """The script that stands for a mutant's binary: the same process becomes `exe`, watched for its memory from outside
    it (the watcher is no child of it and holds none of its files, so a time limit ends the run as before)."""
    exe = shlex.quote(exe)
    return f"""#!/bin/sh
# {note} (Tests/checks/mutants_once.py)
SILL_CHECK_MUTANT={number}; export SILL_CHECK_MUTANT
( ( while sleep 1; do
      r=$(ps -o rss=,command= -p $$) || exit 0
      case "$r" in *{exe}*) ;; *) exit 0 ;; esac
      set -- $r
      if [ "$1" -gt {MEMORY} ]; then kill -9 $$; exit 0; fi
    done ) </dev/null >/dev/null 2>&1 & )
exec {exe} "$@"
"""


def shim(argv):
    folder, mode, real = os.environ["SILL_ONCE"], os.environ["SILL_ONCE_MODE"], os.environ["SILL_ONCE_SWIFTC"]
    job = parsed(argv)
    if mode != "run":
        if job is None: return 0
        sources, flags, out = job
        names = {}
        for path in sources:
            data = read(path); h = sha(data); names[os.path.basename(path)] = [h, path]
            blob = os.path.join(folder, "texts", h)
            if not os.path.exists(blob): write(blob + f".{os.getpid()}", data); os.replace(blob + f".{os.getpid()}", blob)
        same = False
        if mode == "check": own = names
        else:
            own = {}
            for line in lines_of(os.path.join(folder, "check.jobs")): own.update(line["sources"])
            same = all(n in own and own[n][0] == h for n, (h, _) in names.items())
        with open(os.path.join(folder, mode + ".jobs"), "a") as f:
            f.write(json.dumps({"flags": flags, "sources": names, "doubled": len(names) != len(sources)}) + "\n")
        # The check itself passes, a mutant fails: what each script goes on after.
        write(out, "#!/bin/sh\nexit 0\n" if mode == "check" or same else "#!/bin/sh\necho 'FAIL: planned'\nexit 1\n", 0o755)
        return 0
    if job:
        sources, flags, out = job
        plan = json.loads(read(os.path.join(folder, "plan.json")))
        names = {os.path.basename(p): sha(read(p)) for p in sources}
        found = plan["mutants"].get(key(flags, names)) or plan["checks"].get(key([], names))
        if found:
            if os.path.lexists(out): os.remove(out)
            write(out, starter(found[0], found[1], f"mutant {found[1]} of the one build"), 0o755)
            return 0
        began = time.time()
        status = subprocess.run([real, *argv]).returncode
        with open(os.path.join(folder, "alone.log"), "a") as f: f.write(f"{time.time() - began:.2f} {status}\n")
        if status == 0 and os.path.isfile(out):
            os.replace(out, out + ".real")
            write(out, starter(os.path.abspath(out) + ".real", 0, "a mutant compiled by itself"), 0o755)
        return status
    os.execv(real, [real, *argv])


def lines_of(path):
    if not os.path.exists(path): return []
    with open(path) as f: return [json.loads(l) for l in f.read().split("\n")[:-1]]       # not a line still being written


# ---- the switches ----

def hunks(base, text):
    """The places the two texts differ in: [(start, end in base, what stands there instead)], as one, then as several."""
    a, n = 0, min(len(base), len(text))
    while a < n and base[a] == text[a]: a += 1
    z = 0
    while z < n - a and base[-1 - z] == text[-1 - z]: z += 1
    yield [(a, len(base) - z, text[a:len(text) - z])]
    bl, tl = base.splitlines(True), text.splitlines(True)
    at, to = [0], [0]
    for l in bl: at.append(at[-1] + len(l))
    for l in tl: to.append(to[-1] + len(l))
    found = [(at[i], at[j], text[to[k]:to[m]]) for tag, i, j, k, m in difflib.SequenceMatcher(None, bl, tl, autojunk=False).get_opcodes() if tag != "equal"]
    if len(found) > 1:
        out = []
        for s, e, new in found:
            old, p, q = base[s:e], 0, 0
            while p < min(len(old), len(new)) and old[p] == new[p]: p += 1
            while q < min(len(old), len(new)) - p and old[-1 - q] == new[-1 - q]: q += 1
            out.append((s + p, e - q, new[p:len(new) - q]))
        yield out


def applied(base, changes, start=0, end=None):
    """base[start:end] with the changes that lie in it made."""
    out, at = [], start
    for s, e, new in sorted(changes):
        out += [base[at:s], new]; at = e
    return "".join(out) + base[at:len(base) if end is None else end]


def placed(base, places, text):
    """[(the place, the mutant's own text of it)] for one mutant of one file; None when it cannot be a switch."""
    import swift_bodies
    for changes in hunks(base, text):
        wanted = []
        for change in changes:
            around = [r for r in places if r.start <= change[0] and change[1] <= r.end]
            wanted.append(sorted(around, key=lambda r: r.end - r.start))
        if not all(wanted): continue
        chosen, level = None, 0
        while level < max(map(len, wanted)):               # the smallest place that is still itself with the mutant in it
            tops = {w[min(level, len(w) - 1)] for w in wanted}
            tops = {r for r in tops if not any(o != r and o.start <= r.start and r.end <= o.end for o in tops)}
            trial = []
            for r in tops:
                inside = [c for c in changes if r.start <= c[0] and c[1] <= r.end]
                end = r.end + sum(len(c[2]) - (c[1] - c[0]) for c in inside)
                if not swift_bodies.same_region(applied(base, inside), r, end): break
                trial.append((r, applied(base, inside, r.start, r.end)))
            else:
                chosen = trial; break
            level += 1
        if chosen: return chosen
    return None


def branch(region, text):
    """What stands between a branch's braces."""
    import swift_bodies
    if region.kind != "body": return f"(\n{text}\n)"
    if region.value and swift_bodies.single_expression(text):
        at = swift_bodies.tokens(text)[0].start
        return f"{text[:at]}return {text[at:]}"
    return text


def switched(base, wanted):
    """The file with its switches in: (text, [(first line, last line, the mutants it speaks for)]).
    wanted: {region: [(number, text)]}."""
    out, spans, line = [], [], 1

    def put(s):
        nonlocal line
        out.append(s); line += s.count("\n")

    def original(start, end, inside):
        at = start
        for r in inside:
            if r.start < at: continue                       # inside the one just written
            put(base[at:r.start]); place(r, [x for x in inside if x != r and r.start <= x.start and x.end <= r.end]); at = r.end
        put(base[at:end])

    def place(r, inner):
        first, numbers = line, [n for n, _ in wanted[r]]
        if r.kind == "default":
            for n, text in wanted[r]:
                here = line; put(f"(__sillOn({n}) ? (\n{text}\n) : "); spans.append((here, line, [n]))
            put("(\n"); original(r.start, r.end, inner); put("\n)" + ")" * len(numbers))
        else:
            put(" ")
            for n, text in wanted[r]:
                here = line; put(f"if __sillOn({n}) {{\n{branch(r, text)}\n"); spans.append((here, line, [n])); put("} else ")
            put("{\n")
            whole = base[r.start:r.end]; own = branch(r, whole)
            if r.kind == "first": put("(\n"); original(r.start, r.end, inner); put("\n)")
            else:
                if own != whole:                            # the `return` its one expression now needs
                    at = r.start + next(i for i, (a, b) in enumerate(zip(own, whole + " " * len(own))) if own[i:i + 7] == "return " and own[:i] == whole[:i] and own[i + 7:] == whole[i:])
                    put(base[r.start:at] + "return "); original(at, r.end, inner)
                else: original(r.start, r.end, inner)
            put("\n}" + (" " if r.kind == "body" else ""))
        spans.append((first, line, numbers))

    original(0, len(base), sorted(wanted, key=lambda r: (r.start, -r.end)))
    return "".join(out), spans


class Group:
    """The compiles of one check that take the same flags and the same files: one build."""

    def __init__(self, folder, number, flags, base, called):
        self.folder, self.number, self.flags, self.called = folder, number, flags, called
        self.base = base                                    # {name: (hash, path)}
        self.mutants, self.texts, self.places = {}, {}, {}  # {number: {name: [(region, text)]}}
        self.keys, self.exe = {}, os.path.join(folder, f"build{number}", "check")

    def text(self, h): return read(os.path.join(self.folder, "texts", h)).decode("utf-8")

    def add(self, number, sources):
        """One mutant's sources; the word for why not when it cannot be a switch."""
        import swift_bodies
        edits = {}
        for name, h in sources.items():
            if h == self.base[name][0]: continue
            if name not in self.texts:
                self.texts[name] = self.text(self.base[name][0])
                try: self.places[name] = swift_bodies.regions(self.texts[name])
                except (swift_bodies.Unreadable, IndexError, KeyError): self.places[name] = []
            found = placed(self.texts[name], self.places[name], self.text(h))
            if not found: return "a declaration, or no whole place"
            edits[name] = found
        self.mutants[number], self.keys[number] = edits, key(self.flags, sources)
        return None

    def sources(self):
        """Writes the switched copy: (the files to compile, {file: its spans})."""
        folder = os.path.join(self.folder, f"build{self.number}", "source")
        shutil.rmtree(folder, ignore_errors=True); os.makedirs(folder)
        files, spans = [], {}
        for name, (h, path) in sorted(self.base.items()):
            wanted = {}
            for number, edits in self.mutants.items():
                for region, text in edits.get(name, []): wanted.setdefault(region, []).append((number, text))
            here = os.path.join(folder, name)
            if wanted:
                text, spans[name] = switched(self.texts[name], wanted); write(here, text)
            elif os.path.isfile(path) and sha(read(path)) == h: here = path     # its own path: a check may read #filePath
            else: write(here, read(os.path.join(self.folder, "texts", h)))
            files.append(here)
        support = os.path.join(folder, "SillMutantSwitch.swift"); write(support, SUPPORT)
        return files + [support], spans

    def build(self, swiftc):
        """Compiles it, without the switches the compiler refuses: [(number, why)] of those; None when there is no build."""
        dropped, tries = [], 0
        log = os.path.join(self.folder, f"build{self.number}.log")
        while self.mutants and tries < TRIES:
            tries += 1
            files, spans = self.sources()
            r = subprocess.run([swiftc, *self.flags, *files, "-o", self.exe], capture_output=True, text=True)
            with open(log, "a") as f: f.write(f"== try {tries}: exit {r.returncode}, {len(self.mutants)} switches\n{r.stdout}{r.stderr}\n")
            if r.returncode == 0:
                shutil.rmtree(os.path.dirname(files[-1]), ignore_errors=True) if not os.environ.get("SILL_MUTANTS_KEEP") else None
                return dropped
            bad = refused(r.stdout + r.stderr, spans)
            if not bad: break
            for n in bad: dropped.append((n, "refused by the compiler as a switch")); del self.mutants[n]; del self.keys[n]
        return None


def refused(output, spans):
    """The mutants whose switches the compiler's errors stand in: those of the smallest span round each error."""
    out = set()
    for path, line in set(re.findall(r"^(/[^\n:]+\.swift):(\d+):\d+: error:", output, re.M)):
        around = [s for s in spans.get(os.path.basename(path), []) if s[0] <= int(line) <= s[1]]
        if around: out.update(min(around, key=lambda s: (s[1] - s[0], len(s[2])))[2])
    return out


# ---- a check's run ----

class Once:
    def __init__(self, name, command):
        self.name, self.command = name, command
        self.out = os.path.join(ROOT, ".build", "checks", name)
        self.folder = os.path.join(self.out, "once")
        self.groups, self.alone, self.jobs = [], [], 0      # alone: [(number, why)]

    def environment(self, mode):
        env = dict(os.environ, SILL_ONCE=self.folder, SILL_ONCE_MODE=mode, SILL_ONCE_SWIFTC=self.swiftc, PYTHONUNBUFFERED="1")
        env["PATH"] = os.path.join(self.folder, "bin") + os.pathsep + env.get("PATH", "/usr/bin:/bin")
        return env

    def plan(self):
        """Steps 1 and the choosing: nothing compiled, no program of the repository run."""
        self.swiftc = shutil.which("swiftc") or "/usr/bin/swiftc"
        shutil.rmtree(self.folder, ignore_errors=True)
        os.makedirs(os.path.join(self.folder, "bin")); os.makedirs(os.path.join(self.folder, "texts"))
        write(os.path.join(self.folder, "bin", "swiftc"), f'#!/bin/sh\nexec {shlex.quote(sys.executable)} {shlex.quote(os.path.abspath(__file__))} --swiftc "$@"\n', 0o755)
        quiet = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL, "stdin": subprocess.DEVNULL, "cwd": ROOT}
        script = read(os.path.join(HERE, self.name, "run.sh")).decode()
        if not re.search(r"^[^#\n]*(swiftc|module\.py|build\.sh)", script, re.M): return     # a check of texts, or of C
        jobs = os.path.join(self.folder, "check.jobs")
        p = subprocess.Popen([os.path.join(HERE, self.name, "run.sh")], env=self.environment("check"), start_new_session=True, **quiet)
        began = time.time()
        while p.poll() is None and time.time() - began < 120 and not self.one_file(lines_of(jobs)): time.sleep(0.1)
        if p.poll() is None:
            try: os.killpg(p.pid, signal.SIGTERM)
            except ProcessLookupError: pass
            p.wait()
        checks = lines_of(jobs)
        if not checks or self.one_file(checks): return
        subprocess.run(self.command, env=self.environment("plan"), **quiet)
        jobs = lines_of(os.path.join(self.folder, "plan.jobs"))
        self.jobs = len(jobs)
        by = {}
        for number, job in enumerate(jobs, 1):
            names = tuple(sorted(job["sources"]))
            if job["doubled"]: self.alone.append((number, "two files of one name"))
            else: by.setdefault((tuple(job["flags"]), names), []).append((number, job["sources"]))
        for (flags, names), members in by.items():
            base, called = {}, {}
            for c in checks:                                # a script that calls the mutated file by a name of its own
                left, spare = set(names) - set(c["sources"]), set(c["sources"]) - set(names)
                if len(left) == len(spare) == 1: called = {left.pop(): spare.pop()}; break
            for name in names:
                own = next((c["sources"][n] for n in (name, called.get(name)) for c in checks if n in c["sources"]), None)
                seen = [tuple(s[name]) for _, s in members]
                counts = {}
                for h, _ in seen: counts[h] = counts.get(h, 0) + 1
                most = max(counts, key=counts.get)
                if own and (own[0] in counts or counts[most] * 2 < len(members) or counts[most] < 2): base[name] = tuple(own)
                elif counts[most] > 1: base[name] = next(x for x in seen if x[0] == most)
            if len(base) < len(names):
                self.alone += [(n, "the check's own source not known") for n, _ in members]; continue
            group = Group(self.folder, len(self.groups) + 1, list(flags), base, called)
            known = {}
            for number, sources in members:
                plain = {n: h for n, (h, _) in sources.items()}
                k = key(list(flags), plain)
                if k in known or all(base[n][0] == h for n, h in plain.items()): continue      # the same again, or no mutant
                known[k] = number
                why = group.add(number, plain)
                if why: self.alone.append((number, why))
            if len(group.mutants) < 2:                      # nothing saved
                self.alone += [(n, "the only one of its build") for n in group.mutants]; continue
            self.groups.append(group)

    @staticmethod
    def one_file(checks):
        """A program of one file that is not main.swift (asc's) has no room for a second, and its script tries it for minutes."""
        return bool(checks) and all(len(c["sources"]) == 1 and "main.swift" not in c["sources"] for c in checks)

    def count(self): return sum(len(g.mutants) for g in self.groups)

    def save(self):
        """plan.json, which the swiftc of step 3 reads."""
        mutants, checks = {}, {}
        for g in self.groups:
            for n, k in g.keys.items(): mutants[k] = [g.exe, n]
            for named in ({}, g.called): checks[key([], {named.get(n, n): h for n, (h, _) in g.base.items()})] = [g.exe, 0]
        write(os.path.join(self.folder, "plan.json"), json.dumps({"mutants": mutants, "checks": checks}))

    def build(self):
        for g in list(self.groups):
            os.makedirs(os.path.dirname(g.exe), exist_ok=True)
            all_of_it = list(g.mutants)
            dropped = g.build(self.swiftc)
            if dropped is None:
                self.groups.remove(g); self.alone += [(n, f"no build came of it (build{g.number}.log)") for n in all_of_it]
            else: self.alone += dropped
        self.save()
        if self.groups:
            with open(os.path.join(self.folder, "check.log"), "w") as log:
                status = subprocess.run([os.path.join(HERE, self.name, "run.sh")], env=self.environment("run"), stdout=log, stderr=subprocess.STDOUT, cwd=ROOT).returncode
            if status != 0:
                print(f"mutants_once: the check does not pass in the one build with no mutant on (exit {status}): every mutant the old way")
                self.alone += [(n, "the one build failed the check itself") for g in self.groups for n in g.mutants]
                self.groups = []; self.save()

    def why(self):
        counts = {}
        for _, w in self.alone: counts[w] = counts.get(w, 0) + 1
        return "; ".join(f"{n} {w}" for w, n in sorted(counts.items(), key=lambda x: -x[1]))

    def run(self):
        began = time.time(); self.plan(); planned = time.time()
        self.build(); built = time.time()
        if self.jobs:
            print(f"mutants_once: {self.count()} in {len(self.groups)} build{'s' * (len(self.groups) != 1)}, {len(self.alone)} compiled one by one"
                  f"{' (' + self.why() + ')' if self.alone else ''}; planned in {planned - began:.0f} s, built and checked in {built - planned:.0f} s", flush=True)
        status = subprocess.run(self.command, env=self.environment("run")).returncode
        if self.jobs:
            each = [float(l.split()[0]) for l in open(os.path.join(self.folder, "alone.log"))] if os.path.exists(os.path.join(self.folder, "alone.log")) else []
            print(f"mutants_once: {time.time() - began:.0f} s in all, {len(each)} compiles one by one ({sum(each):.0f} s)", flush=True)
        return status

    def clean(self):
        for f in os.listdir(self.out) if os.path.isdir(self.out) else []:       # the scripts that stand for binaries here
            path = os.path.join(self.out, f)
            if f.endswith(".real"): os.remove(path)
            elif os.path.isfile(path) and os.path.getsize(path) < 4096 and (d := read(path)).startswith(b"#!/bin/sh\n") and (b"mutants_once" in d or d == b"#!/bin/sh\nexit 0\n"): os.remove(path)
        if not os.environ.get("SILL_MUTANTS_KEEP"): shutil.rmtree(self.folder, ignore_errors=True)


def command_of(name):
    """What run.sh gives run_mutants, as it writes it."""
    text = read(os.path.join(HERE, name, "run.sh")).decode()
    m = re.search(r"run_mutants (python3 .*?); exit", text)
    line = m.group(1).replace("$here", os.path.join(HERE, name)).replace("$root", ROOT).replace('"${@:2}"', "")
    return [sys.executable if w == "python3" else w for w in shlex.split(line)]


def verdicts(log):
    """What a mutants run said, a line a mutant, without the parts that differ from run to run (counts of FAIL lines, times)."""
    out = []
    for l in log.splitlines():
        m = re.match(r"\s*(caught|MISSED|NOT APPLIED|DOES NOT COMPILE|SURVIVED|NOT CAUGHT)\b[: ]*(.*)", l)
        if m: out.append((re.sub(r": \d+ failing.*", "", m.group(2)), m.group(1))); continue
        m = re.match(r"(.*?): (caught|MISSED|NOT APPLIED|DOES NOT COMPILE|SURVIVED|NOT CAUGHT|did not compile)", l, re.I)
        if m: out.append((m.group(1), m.group(2)))
    return out


def compare(names):
    """Both ways, one after the other; the exit status is the number of checks that differ."""
    differ = 0
    for name in names:
        logs, times = [], []
        for old in ("", "1"):
            began = time.time()
            r = subprocess.run([os.path.join(HERE, name, "run.sh"), "--mutants"], env=dict(os.environ, SILL_MUTANTS_OLD=old), capture_output=True, text=True, cwd=ROOT)
            times.append(time.time() - began); logs.append(r.stdout + r.stderr)
            write(os.path.join(ROOT, ".build", "checks", name, f"mutants-{'old' if old else 'once'}.log"), logs[-1])
        new, old = map(verdicts, logs)
        same = new == old and len(new) > 0
        differ += not same
        said = next((l[len("mutants_once: "):] for l in logs[0].splitlines() if l.startswith("mutants_once: ")), "nothing to share")
        print(f"{name}: {'the same' if same else 'DIFFERENT'} {len(old)} verdicts; one build {times[0]:.0f} s, one by one {times[1]:.0f} s; {said}", flush=True)
        for a, b in zip(new, old):
            if a != b: print(f"    one build: {a}\n    one by one: {b}")
        if len(new) != len(old): print(f"    {len(new)} verdicts against {len(old)}")
    return differ


def elsewhere(worktree, names):
    """The mutants of another worktree's checks; the exit status is the number of checks with one not caught (run_mutants' rule)."""
    global HERE, ROOT
    ROOT = os.path.abspath(worktree); HERE = os.path.join(ROOT, "Tests", "checks")
    os.chdir(ROOT)
    failed = 0
    for name in names:
        r, said = subprocess.Popen([sys.executable, os.path.abspath(__file__), "--here", ROOT, name], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True), []
        os.makedirs(os.path.join(ROOT, ".build", "checks", name), exist_ok=True)
        with open(os.path.join(ROOT, ".build", "checks", name, "mutants.log"), "w") as log:
            for line in r.stdout:
                print(line, end="", flush=True); log.write(line)
                if (m := re.search(r"(\d+) of (\d+) mutants caught|mutants caught: (\d+) of (\d+)", line)): said = [x for x in m.groups() if x]
        good = r.wait() == 0 and len(said) == 2 and said[0] == said[1]
        failed += not good
        print(f"{name}: every mutant caught ({' of '.join(said)})" if good else f"{name}: mutants FAILED (exit status {r.returncode}; {' of '.join(said) or 'no count printed'})", flush=True)
    return failed


def main(argv):
    global HERE, ROOT
    for s in (signal.SIGTERM, signal.SIGHUP): signal.signal(s, lambda n, _f: sys.exit(128 + n))
    if argv[:1] == ["--swiftc"]: return shim(argv[1:])
    if argv[:1] == ["--compare"] and argv[1:]: return compare(argv[1:])
    if argv[:1] == ["--plan"] and argv[1:]:
        for name in argv[1:]:
            once = Once(name, command_of(name))
            try: once.plan(); print(f"{name}: {once.jobs} compiles; {once.count()} in {len(once.groups)} build(s), {len(once.alone)} one by one{' (' + once.why() + ')' if once.alone else ''}", flush=True)
            finally: once.clean()
        return 0
    if argv[:1] == ["--in"] and argv[2:]: return elsewhere(argv[1], argv[2:])
    if argv[:1] == ["--here"] and len(argv) == 3:
        ROOT = argv[1]; HERE = os.path.join(ROOT, "Tests", "checks"); argv = [argv[2], "--", *command_of(argv[2])]
    if len(argv) > 2 and argv[1] == "--":
        once = Once(argv[0], argv[2:])
        try: return once.run()
        finally: once.clean()
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
