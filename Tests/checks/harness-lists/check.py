"""Every harness that compiles the apps' own files from a list kept by hand still builds (README.md).
usage: check.py ROOT OUT [NAME …]    (run.sh). ROOT is only read: the scripts run in a copy under OUT."""
import concurrent.futures, json, os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CALL = "import importlib.util, sys; s = importlib.util.spec_from_file_location('live', sys.argv[1]); " \
       "m = importlib.util.module_from_spec(s); s.loader.exec_module(m); getattr(m, sys.argv[2])(sys.argv[3])"

# Each harness: the script that compiles it, how it is run here (from the repository's root; OUT is a scratch
# folder), and how many compiles it makes. "stop": the script goes on to run what it built, so it is stopped at its
# last compile (stand-in.py); the others end by themselves, and must end well.
HARNESSES = {
    "audio": ("Scripts/audio/build.sh", ["Scripts/audio/build.sh"], 2),
    "pacing": ("Scripts/pacing/build.sh", ["Scripts/pacing/build.sh", "HEAD"], 2),
    "encoder-hardware": ("Scripts/encoder-check/harness/build.sh", ["Scripts/encoder-check/harness/build.sh"], 2),
    "encoder-check": ("Scripts/encoder-check/run.sh", ["Scripts/encoder-check/run.sh", "probe", "encoder"], 2),
    "camera-check": ("Scripts/camera-check/encoder.sh", ["Scripts/camera-check/encoder.sh"], 1),
    "frame-check": ("Scripts/frame-check/build.sh", ["Scripts/frame-check/build.sh"], 1),
    "hdr-check": ("Scripts/hdr-check/run.sh", ["Scripts/hdr-check/run.sh"], 1),
    "latency": ("Scripts/latency/build.sh", ["Scripts/latency/build.sh"], 3),
    "lock-check": ("Scripts/lock-check/build.sh", ["Scripts/lock-check/build.sh"], 1),
    "menu-check-reader": ("Scripts/menu-check/build.sh", ["Scripts/menu-check/build.sh", "reader", "OUT/reader"], 1),
    "menu-check-budget": ("Scripts/menu-check/build.sh", ["Scripts/menu-check/build.sh", "reader", "OUT/budget", "0.005"], 1),
    "menu-check-mirror": ("Scripts/menu-check/build.sh", ["Scripts/menu-check/build.sh", "mirror", "OUT/mirror"], 1),
    "menu-check-close": ("Scripts/menu-check/build.sh", ["Scripts/menu-check/build.sh", "close", "OUT/close"], 1),
    "mic-check": ("Scripts/mic-check/build.sh", ["Scripts/mic-check/build.sh", "OUT"], 2),
    "recording-check": ("Scripts/recording-check/build.sh", ["Scripts/recording-check/build.sh"], 2),
    "display-modes": ("Scripts/display-modes-probe/run.sh", ["Scripts/display-modes-probe/run.sh"], 1),
    "display-modes-p2b": ("Scripts/display-modes-probe/p2b/run.sh", ["Scripts/display-modes-probe/p2b/run.sh", "--build"], 1),
    "display-modes-p2c": ("Scripts/display-modes-probe/p2c/run.sh", ["Scripts/display-modes-probe/p2c/run.sh", "--build"], 1),
    "display-modes-p3": ("Scripts/display-modes-probe/p3/run.sh", ["Scripts/display-modes-probe/p3/run.sh", "--build"], 1),
    "display-modes-p4": ("Scripts/display-modes-probe/p4/run.sh", ["Scripts/display-modes-probe/p4/run.sh", "--build"], 1),
    "restore-probe": ("Scripts/restore-probe/run.sh", ["Scripts/restore-probe/run.sh"], 2, "stop"),
    "away-rate": ("Scripts/away-rate-check/live.py", ["python3", "-c", CALL, "Scripts/away-rate-check/live.py", "rule", "OUT"], 1),
    "ethernet": ("Scripts/ethernet-check/live.py", ["python3", "-c", CALL, "Scripts/ethernet-check/live.py", "tool", "OUT"], 1),
    "identity-check": ("Scripts/identity-check/build.sh", ["Scripts/identity-check/build.sh"], 1),
    "identity-old": ("Scripts/identity-check/old.sh", ["Scripts/identity-check/old.sh", ".", "OUT/old"], 1),
    "tls-check": ("Scripts/tls-check/build.sh", ["Scripts/tls-check/build.sh"], 1),
    "trackpad-mockup": ("Scripts/trackpad-mockup/build.sh", ["Scripts/trackpad-mockup/build.sh", "OUT/page.html"], 1),
    "sign-nightly": ("Scripts/sign-nightly.sh", ["Scripts/sign-nightly.sh", "--new-key", "--key-file", "OUT/none"], 1, "stop"),
    "sign-update": ("Scripts/sign-update.sh", ["Scripts/sign-update.sh", "--install-signer", "--yes"], 1, "stop"),
    "touchrig": ("Tests/touchrig/run.sh", ["Tests/touchrig/run.sh", "lists"], 1, "stop"),
    "update-harness": ("Tests/update-harness/run.sh", ["Tests/update-harness/run.sh"], 1, "stop"),
}
# What compiles the apps' files but keeps no list this check could try: each with what does try it.
ELSEWHERE = {
    "Scripts/release-ios.sh": "the Xcode project (CI builds it) and Scripts/asc.swift alone (Tests/checks/asc)",
    "Scripts/sync-strings.sh": "each module whole, as the package's and the Xcode project's own builds have it (CI builds both)",
    "Scripts/harness-photos/photos.py": "the Xcode project (CI builds it) and its own two files alone",
}
TOOLS = ("swiftc", "swift", "xcrun", "codesign", "otool", "nm", "clang", "open", "osascript", "xcodebuild", "hdiutil", "killall", "pkill")


def compiling(root, files):
    """The scripts outside Tests/checks that run a Swift compile and name the apps' folders (comments and prose left out)."""
    found = []
    for rel in files:
        if not re.match(r"(Scripts|Tests)/(?!checks/).*\.(sh|py|zsh|bash|command)$", rel):
            continue
        text = "\n".join(l for l in open(os.path.join(root, rel), encoding="utf-8").read().split("\n") if not l.lstrip().startswith("#"))
        if re.search(r"""(^|[\s;&|(!])(xcrun\s+(-?-sdk\s+\S+\s+)?)?swiftc\s+[-"$]|["']swiftc["'],|swift build [^\n]*--package-path|\bxcodebuild["', ]""", text, re.M) \
                and re.search(r"Sources/|iOSClient/", text):
            found.append(rel)
    return found


def copy(root, to):
    """What git knows of ROOT's working tree, and what is new in it, at `to` (of the checks, the one Scripts/tls-check compiles files of)."""
    listed = subprocess.run(["git", "-C", root, "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "Scripts", "Sources", "Tests",
                             "iOSClient", "Package.swift"], capture_output=True, check=True).stdout.decode().split("\0")
    files = [f for f in listed if f and (not f.startswith("Tests/checks/") or f.startswith("Tests/checks/tls-hello/")) and os.path.isfile(os.path.join(root, f))]
    for f in files:
        os.makedirs(os.path.dirname(os.path.join(to, f)) or to, exist_ok=True)
        shutil.copy2(os.path.join(root, f), os.path.join(to, f))


def commit(to):
    """`to` as a repository of its own with one commit: two harnesses build an older commit beside the working tree."""
    git = ["git", "-C", to, "-c", "user.name=check", "-c", "user.email=check@localhost", "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null",
           "-c", "gc.auto=0", "-c", "maintenance.auto=false"]
    for command in (["init", "-q"], ["add", "-A", "-f"], ["commit", "-q", "-m", "the working tree"]):
        subprocess.run([*git, *command], check=True, capture_output=True)


def stand_ins(to):
    os.makedirs(to)
    for tool in TOOLS:
        path = os.path.join(to, tool)
        with open(path, "w") as f:
            f.write(f'#!/bin/sh\nexec /usr/bin/python3 "{HERE}/stand-in.py" {tool} "$@"\n')
        os.chmod(path, 0o755)


def attempt(name, tree, scratch):
    """Runs one harness's script in `tree`. What is wrong with it, or None."""
    script, command, compiles, *how = HARNESSES[name]
    out = os.path.join(scratch, "out", name)
    os.makedirs(os.path.join(out, "tmp"))
    env = {**os.environ, "PATH": os.path.join(scratch, "bin") + ":/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": os.path.join(out, "tmp"),
           "HOME": out, "SILL_SIGNER_DIR": os.path.join(out, "signer"), "ENCODER_CHECK_BASE": "HEAD", "PYTHONDONTWRITEBYTECODE": "1",
           "HARNESS_LISTS_LOG": os.path.join(out, "compiles"), "HARNESS_LISTS_CACHE": os.path.join(scratch, "cache"),
           "HARNESS_LISTS_STOP": str(compiles) if how else "0"}
    try:
        r = subprocess.run([a.replace("OUT", out) if a.startswith("OUT") else a for a in command], cwd=tree, env=env, stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=600, start_new_session=True)
        status, said = r.returncode, r.stdout
    except subprocess.TimeoutExpired:
        return "not done in 10 minutes"
    except OSError as e:
        return str(e)
    log = os.path.join(out, "compiles")
    done = [json.loads(l) for l in open(log)] if os.path.exists(log) else []
    bad = [c for c in done if not c["ok"]]
    if bad:
        return "; ".join(f"{c['what']} does not compile: " + " | ".join(c["errors"][:6])
                         + (f" | and {len(c['errors']) - 6} more" if len(c["errors"]) > 6 else "") for c in bad)
    last = " | ".join([l for l in said.strip().split("\n") if l.strip()][-3:])
    if len(done) != compiles:
        return f"{len(done)} compiles, {compiles} expected (exit status {status}): {last}"
    if not how and status != 0:
        return f"exit status {status}: {last}"
    return None


def check(root, scratch, names=None, change=None):
    """[(what, wrong or None)]: the rule that every such script is here ("rule"), then each harness, or those in `names`.
    `change(tree)`: a mutant's change to the copy."""
    tree = os.path.join(scratch, "tree")
    os.makedirs(tree); os.makedirs(os.path.join(scratch, "cache"), exist_ok=True)
    copy(root, tree)
    if change:
        change(tree)
    files = sorted(os.path.relpath(os.path.join(at, f), tree) for at, _, names_ in os.walk(tree) for f in names_)
    commit(tree)
    if not os.path.isdir(os.path.join(scratch, "bin")):
        stand_ins(os.path.join(scratch, "bin"))
    results = []
    if names is None or "rule" in names:
        known = {h[0] for h in HARNESSES.values()} | set(ELSEWHERE)
        found = compiling(tree, files)
        missing, gone = sorted(set(found) - known), sorted(known - set(files))
        results.append((f"each of the {len(found)} scripts that compile the apps' files is tried here, or says what tries it",
                        ("; ".join([f"{f} compiles the apps' files and is not in check.py's HARNESSES (or ELSEWHERE, with what does try it)" for f in missing]
                                   + [f"{f} is in check.py and not in the repository" for f in gone])) or None))
    # Two at a time: each type-check is one core's work.
    tried = [n for n in HARNESSES if names is None or n in names]
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        for name, wrong in zip(tried, pool.map(lambda n: attempt(n, tree, scratch), tried)):
            results.append((f"{name}: {HARNESSES[name][0]}'s list builds", wrong))
    return results


def main():
    root, out, names = sys.argv[1], sys.argv[2], sys.argv[3:]
    unknown = [n for n in names if n not in HARNESSES and n != "rule"]
    if unknown:
        sys.exit(f"no harness {', '.join(unknown)}; there are {', '.join(HARNESSES)}")
    with tempfile.TemporaryDirectory(dir=out, prefix="scratch-") as scratch:
        results = check(root, os.path.realpath(scratch), names or None)
    for what, wrong in results:
        print(f"FAIL {what}: {wrong}" if wrong else f"ok   {what}")
    failed = sum(1 for _, wrong in results if wrong)
    print(f"harness-lists: {len(results) - failed} of {len(results)} hold"
          + (" (a file a harness compiles now needs another: add it to that script's list)" if failed else ""))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
