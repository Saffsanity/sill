"""Builds and runs a check that compiles the app's files as one module, their `import StreamProtocol`,
`import SillHostCore` and `import SillAudio` lines dropped, with the check's own main.swift: the files its `module.txt` lists (paths from the
repository's root, globs allowed; a line `flags: …` adds swiftc flags, a line `alone: WHY` has the check run by itself: `alone` below). Home pairing's checks
(door-policy, cable-link, ask-limits, home-records, home-device, home-txt, home-model) came with this
from the branch's own scratch folder (docs/home-pairing-plan.md, Results), where it was `lib.py`.

    python3 Tests/checks/module.py CHECK ROOT OUT     build CHECK against ROOT into OUT and run it;
                                                      the exit status is the check's (2: no build)

From a check's mutants.py: `module.mutate(CHECK, MUTANTS, ROOT)`, where each mutant is (name, path
from ROOT, old, new), or with `old` and `new` lists of the same length for several replacements at
once. Each must be found exactly once, compile, and make the check fail; the last line printed counts
them ("N of M mutants caught"), which is what run_mutants in common.sh reads. The repository is never
changed: sources and mutants are copied to a temporary directory.

A check that writes files (file-store, file-hub, device-files) does so in the scratch folder each run
is given, SILL_CHECK_SCRATCH: ROOT/.build/checks/CHECK/scratch-<this process's id>, removed before the
run and after it however it ends (passed, failed, crashed, past its time limit, this script stopped by
a signal), and any scratch-<id> folder there whose process is gone (one SIGKILL left) at the next run.
A device-files run made 375 MB of them, and 11 GB had to be removed by hand on 2026-11-18."""
import glob, os, shutil, signal, stat, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
# How long one run of a check may take: past it the run is stopped and counts as failed (exit -9).
LIMIT = 300

# A signal that stops this script (a heavy job stopped, a terminal closed) unwinds it, so `run`'s
# `finally` removes the scratch folder and subprocess.run stops the check it was running.
for _sig in (signal.SIGTERM, signal.SIGHUP):
    signal.signal(_sig, lambda n, _f: sys.exit(128 + n))


def module(check):
    """The files and swiftc flags of `check`, from its module.txt."""
    files, flags = [], []
    for line in open(os.path.join(HERE, check, "module.txt")):
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        if line.startswith("flags:"):
            flags += line[len("flags:"):].split()
        elif line.startswith("alone:"):
            continue
        else:
            files.append(line)
    return files, flags


def sources(check, root):
    patterns, _ = module(check)
    out = []
    for pattern in patterns:
        found = sorted(glob.glob(os.path.join(root, pattern)))
        if not found:
            raise SystemExit(f"{check}: module.txt names {pattern}, which is not in {root}")
        out += found
    return out


def build(check, root, exe, overrides=None):
    """Compiles `check` against `root` into `exe`; `overrides` maps a path relative to root to new
    text. Returns (ok, compiler output)."""
    overrides = overrides or {}
    _, flags = module(check)
    with tempfile.TemporaryDirectory() as t:
        for f in sources(check, root):
            rel = os.path.relpath(f, root)
            text = overrides.get(rel, open(f).read())
            lines = [l for l in text.split("\n") if l.strip() not in ("import StreamProtocol", "import SillHostCore", "import SillAudio")]
            open(os.path.join(t, os.path.basename(f)), "w").write("\n".join(lines))
        open(os.path.join(t, "main.swift"), "w").write(open(os.path.join(HERE, check, "main.swift")).read())
        # -wmo: the module in one pass. Without it swiftc starts a compiler for each few files, and each reads all of the
        # others again: with StreamProtocol's 59 files that took half as long again, for the same optimised code.
        r = subprocess.run(["swiftc", "-O", "-wmo", *flags, *sorted(glob.glob(os.path.join(t, "*.swift"))), "-o", exe],
                           capture_output=True, text=True)
        return r.returncode == 0, r.stdout + r.stderr


def alone(check):
    """common.sh's `alone`, for a check whose module.txt says `alone: WHY` (it waits on real time, or answers on loopback):
    under run-all.sh --jobs it waits here, compiled, until nothing else runs; anywhere else, nothing."""
    turn = os.environ.pop("SILL_CHECK_TURN", None)
    if not turn or not any(l.startswith("alone:") for l in open(os.path.join(HERE, check, "module.txt"))):
        return
    fifo = os.open(turn, os.O_RDWR)     # held open from before the question, so the answer is never lost
    with open(os.path.join(os.path.dirname(turn), "events"), "a") as events:
        events.write(f"waits {os.path.basename(turn)}\n")
    os.read(fifo, 1)
    os.close(fifo)


def remove_tree(path):
    """`path` and everything in it, whatever a check left read-only or closed to everybody; never follows a link out of it."""
    tried = set()
    def retry(_func, p, _exc):
        # What failed may be the removing, or the opening of a folder nobody may open (a fault in device-files leaves one):
        # after the modes are mended the same answer serves both, once for each path.
        if p in tried:
            return
        tried.add(p)
        try:
            os.chmod(os.path.dirname(p), stat.S_IRWXU)
            if not os.path.islink(p) and os.path.isdir(p):
                os.chmod(p, stat.S_IRWXU)
                shutil.rmtree(p, onerror=retry)
            else:
                os.unlink(p)
        except OSError:
            pass
    if os.path.lexists(path):
        shutil.rmtree(path, onerror=retry)


def sweep(base):
    """Every scratch-<id> folder in `base` whose process is gone (a run stopped by SIGKILL, or a check run
    by hand that crashed): removed. A live process's is left alone."""
    for entry in glob.glob(os.path.join(base, "scratch-*")):
        pid = os.path.basename(entry)[len("scratch-"):].split("-")[0]
        if not pid.isdigit():
            continue
        try:
            os.kill(int(pid), 0)
            continue                  # alive: its own run removes it
        except ProcessLookupError:
            remove_tree(entry)
        except PermissionError:
            continue                  # alive, another user's


def run(exe, check=None, root=None):
    """Runs a check's binary: (its exit status, its output). With `check` and `root`, in a scratch folder of
    its own (SILL_CHECK_SCRATCH), removed however the run ends; past LIMIT the run is stopped (-9)."""
    env, scratch = None, None
    if check and root:
        base = os.path.join(root, ".build", "checks", check)
        os.makedirs(base, exist_ok=True)
        sweep(base)
        scratch = os.path.join(base, f"scratch-{os.getpid()}")
        remove_tree(scratch)
        env = dict(os.environ, SILL_CHECK_SCRATCH=scratch)
    try:
        r = subprocess.run([exe], capture_output=True, text=True, timeout=LIMIT, env=env)
        return r.returncode, r.stdout + r.stderr
    except subprocess.TimeoutExpired as e:
        out = "".join(x.decode(errors="replace") if isinstance(x, bytes) else (x or "") for x in (e.stdout, e.stderr))
        return -9, out + f"\nFAIL: stopped after {LIMIT} s\n"
    finally:
        if scratch:
            remove_tree(scratch)


def mutate(check, mutants, root):
    """Each mutant (name, path, old, new) must be found once, compile and make the check fail."""
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "m")
        for name, rel, old, new in mutants:
            src = open(os.path.join(root, rel)).read()
            pairs = list(zip(old, new)) if isinstance(old, list) else [(old, new)]
            counts = [src.count(o) for o, _ in pairs]
            if any(n != 1 for n in counts):
                print(f"NOT APPLIED {name}: pattern found {counts} times", flush=True)
                continue
            for o, n in pairs:
                src = src.replace(o, n)
            ok, log = build(check, root, exe, {rel: src})
            if not ok:
                print(f"DOES NOT COMPILE {name}: {log[:400]}", flush=True)
                continue
            code, out = run(exe, check, root)
            failed = [l[5:] for l in out.splitlines() if l.startswith("FAIL")]
            hit = code != 0
            caught += hit
            crash = f" (crashed: exit {code})" if code < 0 else ""
            print(f"{'caught' if hit else 'MISSED'} {name}: {len(failed)} failing{crash}"
                  f"{', e.g. ' + failed[0][:110] if failed else ''}", flush=True)
    print(f"{caught} of {len(mutants)} mutants caught")
    return caught == len(mutants)


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit("usage: module.py CHECK ROOT OUT")
    check, root, exe = sys.argv[1:]
    ok, log = build(check, root, exe)
    if not ok:
        print(log)
        sys.exit(2)
    alone(check)
    code, out = run(exe, check, root)
    print(out, end="")
    sys.exit(code)
