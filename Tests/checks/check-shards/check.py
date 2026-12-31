"""See README.md. usage: check.py ROOT [--shards FILE] [--run-all FILE] [--ci FILE] [--common FILE] [--module FILE] (a mutant's copy in its place)"""
import importlib.util, itertools, os, re, shutil, subprocess, sys, tempfile
sys.dont_write_bytecode = True
ROOT = os.path.abspath(sys.argv[1])
HERE = os.path.join(ROOT, "Tests/checks")
given = dict(zip(sys.argv[2::2], sys.argv[3::2]))
SHARDS = given.get("--shards", os.path.join(HERE, "shards.py"))
RUN_ALL = given.get("--run-all", os.path.join(HERE, "run-all.sh"))
COMMON = given.get("--common", os.path.join(HERE, "common.sh"))
MODULE = given.get("--module", os.path.join(HERE, "module.py"))
CI = open(given.get("--ci", os.path.join(ROOT, ".github/workflows/ci.yml")), encoding="utf-8").read()
passed = failed = 0


def check(ok, what, detail=""):
    global passed, failed
    passed, failed = passed + bool(ok), failed + (not ok)
    print(("ok   " if ok else "FAIL ") + what + ("" if ok or not detail else ": " + str(detail)[:400]))


def run(*args, env=None, cwd=None):
    r = subprocess.run(args, capture_output=True, text=True, timeout=60, cwd=cwd, env=dict(os.environ, PYTHONDONTWRITEBYTECODE="1", **(env or {})))
    return r.returncode, r.stdout, r.stderr


T = tempfile.mkdtemp(prefix="check-shards.")
try:
    # CI's own number of shards, needed below.
    def job(name):
        m = re.search(r"^  %s:\n((?:(?:    .*)?\n)+)" % re.escape(name), re.sub(r"^ *#.*\n", "", CI, flags=re.M), re.M)
        return m.group(1) if m else ""
    listed = re.search(r"^        shard: \[([\d, ]+)\]$", job("checks"), re.M)
    numbers = [int(n) for n in listed.group(1).split(",")] if listed else []
    N = len(numbers)

    # 1. This repository's checks, through the two scripts as CI runs them: a folder of links, so a mutant's copy takes its place.
    folders = sorted(d for d in os.listdir(HERE) if os.path.isfile(os.path.join(HERE, d, "run.sh")))
    real = os.path.join(T, "real/Tests/checks"); os.makedirs(real)
    for d in folders: os.symlink(os.path.join(HERE, d), os.path.join(real, d))
    shutil.copy(os.path.join(HERE, "shard-seconds.tsv"), real)
    def scripts(folder):
        shutil.copy(SHARDS, os.path.join(folder, "shards.py")); shutil.copy(RUN_ALL, os.path.join(folder, "run-all.sh"))
        return os.path.join(folder, "run-all.sh")
    all_ = scripts(real)
    ask = lambda script, *a: run("/bin/bash", script, *a)
    status, out, err = ask(all_, "--list")
    check(status == 0 and sorted(out.split()) == folders, "run-all.sh alone takes all %d checks" % len(folders), err or out)
    for n in sorted(set(range(1, 7)) | {N or 3}):
        parts = [ask(all_, "--list", "--shard", "%d/%d" % (i, n)) for i in range(1, n + 1)]
        got = [name for _, o, _ in parts for name in o.split()]
        check(all(s == 0 and o.split() for s, o, _ in parts) and sorted(got) == folders,
              "%d shards: each check is in exactly one" % n + (" (CI's own number)" if n == N else ""),
              "in none: %s; in two: %s; %s" % (sorted(set(folders) - set(got)), sorted({g for g in got if got.count(g) > 1}), parts[0][2]))
        again = [ask(all_, "--list", "--shard", "%d/%d" % (i, n))[1] for i in range(1, n + 1)]
        check(again == [o for _, o, _ in parts], "%d shards: asked twice, the same" % n)
    for bad in (("--shard", "0/3"), ("--shard", "4/3"), ("--shard", "2"), ("--shard", ""), ("--shard",), ("--shard", "1/0"), ("--shard", "1/3", "policy")):
        status, out, err = ask(all_, *(("--list",) + bad))
        check(status == 2 and not out and "error:" in err, "refused, with nothing named: run-all.sh %s" % " ".join(b or "''" for b in bad), (status, out, err))
    status, out, err = run(sys.executable, os.path.join(real, "shards.py"), "4/3")
    check(status == 2 and not out and err.startswith("usage:"), "the split itself, asked for a shard past the last, says how it is asked and stops there", (status, out, err))

    # 2. The split's rules, on folders of its own.
    spec = importlib.util.spec_from_file_location("shards_under_test", SHARDS)
    s = importlib.util.module_from_spec(spec); spec.loader.exec_module(s)
    names = ["c%02d" % i for i in range(30)]
    seconds = {n: (i * 37) % 23 + 1 for i, n in enumerate(names)}
    before, sums = s.split(names, seconds, 3)
    check(max(sums) - min(sums) <= max(seconds.values()) and sums == [sum(seconds[n] for n in p) for p in before], "the shards end together: the longest is at most one check longer", sums)
    check(max(sums) - min(sums) <= 3, "and nearly at once, since the longest checks go first", sums)
    least = sums.index(min(sums))
    after, _ = s.split(names + ["a-new"], seconds, 3)
    check([sorted(set(a) - set(b)) for a, b in zip(after, before)] == [["a-new"] if i == least else [] for i in range(3)] and all(set(b) <= set(a) for a, b in zip(after, before)),
          "a new check, not measured, goes to the lightest shard and moves no other", after)
    several, _ = s.split(names + ["new%d" % i for i in range(9)], seconds, 3)
    check(sorted(sum(n.startswith("new") for n in p) for p in several) == [3, 3, 3], "nine new ones spread over the three", several)
    check(s.split(names, dict(seconds, gone=5000), 3)[0] == before, "a measured name that is no check any more changes nothing")
    check(sorted(len(p) for p in s.split(names, {}, 3)[0]) == [10, 10, 10], "with nothing measured the split is even")
    check(s.split(list(reversed(names)), seconds, 3)[0] == before, "the order the folders are read in changes nothing")
    whole = [["a", "b"], ["c"]]
    check(s.problems(whole, ["a", "b", "c"]) == [], "a whole split has no problem")
    check("in no shard: d" in s.problems(whole, ["a", "b", "c", "d"]), "a check in no shard is a problem, named")
    check("in two shards: a" in s.problems([["a", "b"], ["a", "c"]], ["a", "b", "c"]), "a check in two shards is a problem, named")
    check(s.problems([[], []], []) and s.problems([["a"], []], ["a"]), "no checks at all, or a shard with nothing to do, is a problem")
    check(s.problems([[], []], []) == ["there are no checks"], "no checks at all is said as that, not as a shard with nothing to do")

    # 3. A repository of its own with stand-in checks: what is run, what fails, and git's word against the folder's.
    box = os.path.join(T, "box/Tests/checks"); os.makedirs(box)
    for n, code in (("one", 0), ("two", 0), ("three", 3), ("four", 0)):
        os.makedirs(os.path.join(box, n)); f = os.path.join(box, n, "run.sh")
        open(f, "w").write("#!/bin/bash\necho ran %s\nexit %d\n" % (n, code)); os.chmod(f, 0o755)
    small = scripts(box)
    open(os.path.join(box, "run.log"), "w").write("".join("2026-12-28T09:57:28.5Z   %s  %4ds  %-26s ok: 3 checks\n" % l for l in
        (("passed", 40, "one"), ("passed", 30, "two"), ("passed", 21, "three"), ("passed", 12, "four"), ("passed", 10, "four"), ("passed", 900, "one --mutants"), ("FAILED", 700, "two"))))
    status, out, err = run(sys.executable, os.path.join(box, "shards.py"), "--from-log", os.path.join(box, "run.log"))
    check(status == 0 and s.measured(box) == {"one": 40, "two": 30, "three": 21, "four": 12}, "--from-log keeps the longest passing time of each check, never its mutants' or a failure's", (out, err, s.measured(box)))
    status, out, err = run(sys.executable, os.path.join(box, "shards.py"), "--from-log", small)
    check(status == 1 and s.measured(box).get("one") == 40, "--from-log leaves the file alone when a log has no times in it", (status, out, err))
    git = lambda *a: run("git", "-C", os.path.join(T, "box"), "-c", "core.hooksPath=/dev/null", *a)
    git("init", "-q"); git("add", "-A")
    results = {i: ask(small, "--shard", "%d/2" % i) for i in (1, 2)}
    ran = {i: re.findall(r"^==> (\S+)$", results[i][1], re.M) for i in results}
    check(sorted(ran[1] + ran[2]) == ["four", "one", "three", "two"] and ran[1] and ran[2], "run-all.sh --shard runs its own checks, and both shards all four", ran)
    bad = 1 if "three" in ran[1] else 2
    check(results[bad][0] == 1 and "FAILED: three" in results[bad][1] and results[3 - bad][0] == 0 and "All passed." in results[3 - bad][1], "the shard with the failing check fails, and only it", results)
    os.rename(os.path.join(box, "four/run.sh"), os.path.join(box, "four/walk.sh"))
    for i in (1, 2):
        status, out, err = ask(small, "--shard", "%d/2" % i)
        check(status != 0 and "==>" not in out and "in no shard: four" in err, "a check git has and no shard has: shard %d runs nothing and fails" % i, (status, out, err))

    # 4. ci.yml: the shards, and the one result.
    check(N >= 2 and numbers == list(range(1, N + 1)), "ci.yml's shards are 1 to %d" % N, numbers)
    checks = job("checks")
    check("          SHARD: ${{ matrix.shard }}/${{ strategy.job-total }}\n" in checks and re.search(r'^        run: Tests/checks/run-all\.sh --jobs 3 --shard "\$SHARD"$', checks, re.M), "each runs its own of as many as there are, three at a time")
    check("\n      fail-fast: false\n" in checks, "a shard that fails stops no other")
    names = re.findall(r"^  ([\w-]+):\n    name: ", CI, re.M)
    parts = [n for n in names if n not in ("build", "mutant-checks", "mutants", "asked", "answered")]
    final, answered = job("build"), job("answered")
    needs = lambda text: re.findall(r"[\w-]+", (re.search(r"^    needs: \[(.*)\]$", text, re.M) or re.match("()", "")).group(1))
    check(len(parts) >= 3 and "checks" in parts and sorted(needs(final)) == sorted(parts), "\"Build and check\" waits for every job of the check: " + ", ".join(parts), needs(final))
    check(sorted(needs(answered)) == sorted(parts + ["asked", "build"]), "the status's job waits for them too", needs(answered))
    check("    name: Build and check\n" in final and re.search(r"^    if: always\(\) && \(github\.event_name != 'pull_request' \|\| !github\.event\.pull_request\.draft\)$", final, re.M),
          "it runs also when a part failed or was stopped (skipped would count as passed), but not on a draft")
    drafts = "    if: github.event_name != 'pull_request' || !github.event.pull_request.draft\n"
    check(all(drafts in job(p) for p in parts), "no part runs on a draft, and each runs otherwise", [p for p in parts if drafts not in job(p)])
    check(not any("continue-on-error" in job(p) for p in names), "nothing in it may fail unseen")
    def script(text):
        env = dict(re.findall(r"^          (\w+): (.+)$", text.split("        env:\n")[-1].split("        run: |\n")[0], re.M))
        return env, re.sub(r"^          ", "", text.split("        run: |\n")[-1], flags=re.M)
    def fill(env, results):
        return {k: re.sub(r"\$\{\{ needs\.([\w-]+)\.result \}\}", lambda m: results.get(m.group(1), "?"), v) for k, v in env.items()}
    env, body = script(final)
    outcomes = ("success", "failure", "cancelled", "skipped", "")
    wrong = []
    for combo in itertools.product(outcomes, repeat=len(parts)):
        status = run("/bin/bash", "--noprofile", "--norc", "-eo", "pipefail", "-c", body, env=fill(env, dict(zip(parts, combo))))[0]
        if (status == 0) != (set(combo) == {"success"}): wrong.append((combo, status))
    check(not wrong, "its script, run for the %d combinations of results: green for %d successes alone" % (len(outcomes) ** len(parts), len(parts)), wrong)
    env, body = script(answered)
    tools = os.path.join(T, "bin"); os.makedirs(tools)
    open(os.path.join(tools, "gh"), "w").write('#!/bin/bash\nprintf "%s\\n" "$@"\n'); os.chmod(os.path.join(tools, "gh"), 0o755)
    ok = ("success",) * len(parts)
    for build, combo, state, words in (("success", ok, "success", "Passed"), ("failure", ("failure",) + ok[1:], "failure", "FAILED"), ("failure", ok[1:] + ("failure",), "failure", "FAILED"),
                                       ("failure", ("cancelled", "failure") + ok[2:], "failure", "FAILED"), ("failure", ("cancelled",) + ok[1:], "pending", "NOT CHECKED"),
                                       ("cancelled", ok, "pending", "NOT CHECKED"), ("skipped", ("skipped",) * len(parts), "pending", "NOT CHECKED")):
        _, out, err = run("/bin/bash", "--noprofile", "--norc", "-eo", "pipefail", "-c", body, env=dict(fill(env, dict(zip(parts, combo), build=build)), PATH=tools + ":" + os.environ["PATH"]))
        check("\nstate=%s\n" % state in out and "\ndescription=%s" % words in out, "\"Check asked for\" says %s for %s (Build and check %s)" % (words, ", ".join(combo), build), out + err)

    # 5. Side by side (run-all.sh --jobs), on stand-in checks that write down what they do and when.
    side = os.path.join(T, "side/Tests/checks"); os.makedirs(side)
    many = scripts(side)
    shutil.copy(COMMON, os.path.join(side, "common.sh")); shutil.copy(MODULE, os.path.join(side, "module.py"))
    log, sill, bin_ = os.path.join(T, "side/order"), os.path.join(T, "side/Sill.log"), os.path.join(T, "side/bin"); os.makedirs(bin_)
    def stand_in(name, body):
        os.makedirs(os.path.join(side, name)); f = os.path.join(side, name, "run.sh")
        open(f, "w").write('#!/bin/bash\nhere="$(cd "$(dirname "$0")" && pwd)"\nsource "$here/../common.sh"\nsay() { echo "$*" >> "%s"; }\n'
                           '# Goes on once N of them have begun, or after ten seconds alone.\n'
                           'meet() { local n; for n in $(seq 200); do if [ "$(grep -c "^begins" "%s")" -ge "$1" ]; then return; fi; sleep 0.05; done; say "never met"; }\n%s\n' % (log, log, body))
        os.chmod(f, 0o755)
    for n in "abc": stand_in(n, "say begins %s; meet ${MEET:-1}; sleep 0.3; say ends %s; echo ok %s" % (n, n, n))
    stand_in("fails", "say begins fails; meet ${MEET:-1}; say ends fails; echo FAIL: it does; exit 3")
    # Two that must run alone: one says so in its script, one is compiled by module.py and says so in its module.txt.
    stand_in("lone", "say begins lone; meet ${MEET:-1}; say ends lone; alone; say alone lone; sleep 0.4; say done lone; echo ok lone")
    stand_in("module", 'python3 "$here/../module.py" "$name" "$root" "$out/check"')
    open(os.path.join(side, "module/module.txt"), "w").write("flags: -one\nalone: it waits\n"); open(os.path.join(side, "module/main.swift"), "w").write("\n")
    open(os.path.join(bin_, "swiftc"), "w").write('#!/bin/bash\necho begins module >> "%s"; sleep 1.2; echo ends module >> "%s"\nfor last; do :; done\n'
        'if [ "${BAD:-}" ]; then echo "error: no such name" >&2; exit 4; fi\n'
        'printf \'#!/bin/bash\\necho alone module >> "%s"; sleep 0.4; echo done module >> "%s"; echo ok module\\n\' > "$last"; chmod +x "$last"\n' % (log, log, log, log))
    os.chmod(os.path.join(bin_, "swiftc"), 0o755)
    def beside(*args, sills="x \u00b7 1 client\nx \u00b7 0 clients\n", age=0, **env):
        """(exit status, what it printed, its errors, the summary with the seconds out, what the checks wrote down)."""
        open(log, "w").close(); open(sill, "w", encoding="utf-8").write(sills); os.utime(sill, (os.stat(sill).st_mtime - age,) * 2)
        status, out, err = run("/bin/bash", many, *args, env=dict(env, SILL_CHECKS_LOG=sill, PATH=bin_ + ":" + os.environ["PATH"]))
        summary = [re.sub(r"\d+s", "s", l) for l in out.split("\nPure checks")[-1].split("\n")[1:]]
        return status, out, err, summary, open(log).read().split("\n")[:-1]
    def most(wrote):
        """How many were at work at once, at most."""
        now = top = 0
        for l in wrote: now += {"begins": 1, "ends": -1}.get(l.split()[0], 0); top = max(top, now)
        return top
    everything = ["a", "b", "c", "fails", "lone", "module"]
    one, three = beside(*everything), beside("--jobs", "3", *everything, MEET="3")
    check(one[0] == 1 and most(one[4]) == 1 and [l.split()[1] for l in one[4] if l.startswith("begins")] == everything, "one after another unless asked, in the order asked", one)
    check(three[0] == one[0] and three[3] == one[3] and len(one[3]) >= 8 and "FAILED: fails" in one[3], "--jobs 3 ends with the same words in the same order, and the same exit status", (one[3], three[3]))
    check(most(three[4]) == 3 and "never met" not in three[4], "three at once, and never a fourth", three[4])
    turns = [l for l in three[4] if l.split()[0] in ("alone", "done")]
    check(three[4][-4:] == turns and sorted(turns) == ["alone lone", "alone module", "done lone", "done module"] and turns[0].split()[1] == turns[1].split()[1],
          "those that must run alone compile beside the others, and run after all of them, one at a time", three[4])
    check("---- fails failed (exit status 3); its FAIL lines:\nFAIL: it does\n" in three[1], "a failure is told as before", three[1])
    said = dict(re.findall(r"^==> (\S+)\n    (\d+) s compiling, \d+ s the rest$", three[1], re.M))
    check(sorted(said) == everything and int(said["module"]) in (1, 2, 3) and said["a"] == "0", "each check says how long it compiled", said)
    rows = [l.split("\t") for l in open(os.path.join(T, "side/.build/checks/times.tsv")) if not l.startswith("#")]
    check(sorted(r[0] for r in rows) == everything and all(len(r) == 4 for r in rows) and all(1.1 < float(r[1]) <= float(r[2]) for r in rows if r[0] == "module"), "and times.tsv has them all", rows)
    wrong = beside("module", BAD="1")
    check(wrong[0] == 1 and "error: no such name" in wrong[1], "what the compiler says and how it ends come through the clock", wrong)
    # Above, module's compiling outlasts every other check, so it would run last without waiting at all. Here another still
    # runs when it is compiled (it goes on a second after module's compiler ends, by the log and not by a clock).
    stand_in("slow", 'say begins slow; for n in $(seq 400); do if grep -q "^ends module" "%s"; then break; fi; sleep 0.05; done; sleep 1; say ends slow; echo ok slow' % log)
    late = beside("--jobs", "3", "slow", "module")
    check(late[0] == 0 and late[4][-3:] == ["ends slow", "alone module", "done module"], "one compiled by module.py waits for its turn while another still runs", late[4])
    check(most(beside("--jobs", "3", "a", "b", "c", sills="x \u00b7 0 clients\nx \u00b7 1 client\n")[4]) == 1, "one at a time while a device is connected to this Mac's Sill")
    check(most(beside("--jobs", "3", "a", "b", "c", MEET="3", sills="x \u00b7 1 client\n", age=600)[4]) == 3, "a log nobody has written to for ten minutes counts for nothing")
    stand_in("killed", 'say begins killed; kill -9 $PPID')
    gone = beside("--jobs", "2", "killed", "a", "lone")
    check(gone[0] == 1 and [l.split() for l in gone[3][:3]] == ["FAILED s killed exit status 137".split(), "passed s a ok a".split(), "passed s lone ok lone".split()], "a check that is killed has failed, and the others go on", gone)
    for bad in (("--jobs", "0"), ("--jobs", "x"), ("--jobs",), ("--jobs", "2", "--mutants"), ("--jobs", "2", "-v")):
        status, out, err, _, wrote = beside(*bad, "a") if bad != ("--jobs",) else beside(*bad)
        check(status == 2 and not wrote and "error:" in err, "refused, with nothing run: run-all.sh %s" % " ".join(bad), (status, out, err))

    # 6. Every check of the repository that sleeps, reads a clock or listens says that it runs alone, or why it need not.
    swift = re.compile(r"\bNWListener\(|\busleep\(|\b(?:Thread|Task)\.sleep|\.asyncAfter\(|\bRunLoop\.\w+\.run\(|\bDispatchTime\.now|\bsystemUptime\b|\bCACurrentMediaTime\b|\bCFAbsoluteTimeGetCurrent\b|\bTimer\.scheduled")
    python = re.compile(r"\btime\.(?:sleep|time|monotonic|perf_counter)\(|\bsocket\.\w+\(|\bHTTPServer\b")
    shell = re.compile(r"(?:^|[;&|(\s])sleep [\d.$]", re.M)
    def timed(path):
        text = re.sub(r'"""(?:.|\n)*?"""', "", open(path, encoding="utf-8").read())
        if path.endswith(".swift"): return swift.search(re.sub(r"//.*", "", re.sub(r'"(?:[^"\\\n]|\\.)*"', "", text)))
        if path.endswith(".py"): return python.search(re.sub(r"#.*", "", re.sub(r"""(["'])(?:(?!\1)[^\\\n]|\\.)*\1""", "", text)))
        return shell.search(re.sub(r"(?m)^\s*#.*", "", text))
    def says(folder):
        text = open(os.path.join(folder, "run.sh"), encoding="utf-8").read(); listed = os.path.join(folder, "module.txt")
        return bool(re.search(r"^alone(?:   # .+)$", text, re.M) or re.search(r"^# Beside others: .+", text, re.M)
                    or "module.py" in text and os.path.isfile(listed) and re.search(r"^alone: .+", open(listed, encoding="utf-8").read(), re.M))
    clocks = {}
    for d in folders:
        for f in sorted(os.listdir(os.path.join(HERE, d))):
            if f.endswith((".swift", ".py", ".sh")) and f != "mutants.py" and d != "check-shards" and (m := timed(os.path.join(HERE, d, f))): clocks.setdefault(d, f + ": " + m.group().strip())
    silent = {d: why for d, why in clocks.items() if not says(os.path.join(HERE, d))}
    check(len(clocks) > 20 and not silent, "each of the %d checks that sleep, read a clock or listen says `alone` (common.sh), or `# Beside others: WHY` in its run.sh" % len(clocks), silent)

    # 8. module.py clears a check's leavings away, also a folder nobody may open (a fault in device-files leaves one, and the
    # list of faults died there: `open() missing required argument`, 2026-12-31).
    spec = importlib.util.spec_from_file_location("module_under_test", MODULE)
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    left, outside = os.path.join(T, "left"), os.path.join(T, "outside")
    os.makedirs(os.path.join(left, "shut", "in")); open(os.path.join(left, "shut", "in", "file"), "w").close()
    os.makedirs(os.path.join(left, "read-only")); open(os.path.join(left, "read-only", "file"), "w").close()
    open(outside, "w").close(); os.symlink(outside, os.path.join(left, "link"))
    # A link to a folder outside, alone in a folder that is read-only: taking the link away fails first, and mending must not reach through it.
    beyond = os.path.join(T, "beyond"); os.makedirs(beyond); open(os.path.join(beyond, "file"), "w").close(); os.chmod(beyond, 0o750)
    os.makedirs(os.path.join(left, "with-link")); os.symlink(beyond, os.path.join(left, "with-link", "out"))      # alone there, so it is what fails first
    for d, mode in (("with-link", 0o500), ("read-only", 0o500), (os.path.join("shut", "in"), 0o500), ("shut", 0)): os.chmod(os.path.join(left, d), mode)
    try:
        m.remove_tree(left); said = ""
    except Exception as e:      # any, so the check says it and goes on
        said = repr(e)
    kept = os.path.isfile(outside) and os.path.isfile(os.path.join(beyond, "file")) and os.stat(beyond).st_mode & 0o777 == 0o750
    check(not said and not os.path.lexists(left) and kept, "module.py clears away a folder nobody may open and one that is read-only, and touches nothing a link leads out to",
          said or (os.path.lexists(left), os.path.isfile(outside), oct(os.stat(beyond).st_mode & 0o777)))
    for d in (os.path.join(left, "shut"), os.path.join(left, "shut", "in"), os.path.join(left, "read-only"), os.path.join(left, "with-link")):
        if os.path.isdir(d): os.chmod(d, 0o700)
finally:
    shutil.rmtree(T)
print("check-shards: %d of %d hold" % (passed, passed + failed))
sys.exit(1 if failed else 0)
