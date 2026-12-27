"""The stand-ins check.py puts first on PATH while a harness's own script runs: `swiftc`, `swift build` and
`xcrun … swiftc` type-check the sources they are given (`swiftc -typecheck`: no code, no linking) and leave a
program that does nothing where the script wants its build; clang, codesign, simctl, open and the like do nothing.
So no program of a harness ever runs, and nothing reaches a simulator, a window or the network.

    stand-in.py TOOL ARGS…     (never by hand: check.py sets HARNESS_LISTS_*)

Each compile adds one line of JSON to HARNESS_LISTS_LOG: {"what", "ok", "errors"}. Sources that were
type-checked already in this run, byte for byte with the same flags, are not type-checked again. After compile
number HARNESS_LISTS_STOP the script is stopped there and then, with everything it started: what follows in it
would run the harness."""
import hashlib, json, os, re, signal, subprocess, sys

tool, args = sys.argv[1], sys.argv[2:]
LOG, CACHE = os.environ["HARNESS_LISTS_LOG"], os.environ["HARNESS_LISTS_CACHE"]
STOP = int(os.environ.get("HARNESS_LISTS_STOP", "0"))
SWIFTC, SWIFT, XCRUN = "/usr/bin/swiftc", "/usr/bin/swift", "/usr/bin/xcrun"


def errors(text):
    """The compiler's errors, each once, without the scratch folder's path."""
    found = []
    for line in text.split("\n"):
        m = re.match(r"(?:.*/)?([^/:]+:\d+):\d+: error: (.*)", line) or re.match(r"()(?:<unknown>:0: )?error: (.*)", line)
        if m:
            said = f"{m.group(1)}: {m.group(2)}" if m.group(1) else m.group(2)
            if said not in found:
                found.append(said)
    return found


def compiled(what, command, sources, produces=None):
    """Runs `command` (a type-check of `sources`), or takes its answer from this run's cache. (ok, errors)"""
    key = hashlib.sha256()
    for part in command:
        key.update((os.path.basename(part) if part in sources or part == produces else part).encode() + b"\0")
    for path in sources:
        try:
            key.update(open(path, "rb").read())
        except OSError:
            return False, [f"no file {os.path.basename(path)}"]
        key.update(b"\0")
    kept = os.path.join(CACHE, key.hexdigest())
    if produces is None and os.path.exists(kept):
        return tuple(json.load(open(kept)))
    r = subprocess.run(command, capture_output=True, text=True)
    found = errors(r.stderr + r.stdout)
    answer = (r.returncode == 0, found or ([] if r.returncode == 0 else [(r.stderr + r.stdout).strip()[-300:]]))
    if produces is None:
        with open(f"{kept}.{os.getpid()}", "w") as f:
            json.dump(answer, f)
        os.replace(f.name, kept)
    return answer


def nothing(path):
    """A program that does nothing, where the script wants what it built."""
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "w") as f:
        f.write("#!/bin/sh\nexit 0\n")
    os.chmod(path, 0o755)


def said(what, ok, found):
    with open(LOG, "a") as f:
        f.write(json.dumps({"what": what, "ok": ok, "errors": found}) + "\n")
    for line in found:
        print(f"error: {line}", file=sys.stderr)
    if STOP and sum(1 for _ in open(LOG)) >= STOP:
        os.killpg(0, signal.SIGKILL)        # check.py gave the script a process group of its own
    sys.exit(0 if ok else 1)


def swiftc(args, through=(SWIFTC,)):
    flags, out, i = [], None, 0
    while i < len(args):
        if args[i] == "-o":
            out, i = args[i + 1], i + 2
        elif args[i] in ("-O", "-Onone", "-Ounchecked") or args[i].endswith(".o"):
            i += 1
        else:
            flags.append(args[i]); i += 1
    sources = [a for a in flags if a.endswith(".swift")]
    ok, found = compiled(out, [*through, "-typecheck", *flags], sources)
    if ok and out:
        nothing(out)
    said(os.path.basename(out or "?"), ok, found)


def swift_build(args):
    """A package a script generated: its targets in the order they need each other, the modules made, the program type-checked."""
    package = args[args.index("--package-path") + 1]
    r = subprocess.run([SWIFT, "package", "dump-package", "--package-path", package], capture_output=True, text=True)
    if r.returncode != 0:
        said(os.path.basename(package), False, errors(r.stderr) or [r.stderr.strip()[-300:]])
    manifest = json.loads(r.stdout)
    targets = {t["name"]: t for t in manifest["targets"]}
    macos = next((p["version"] for p in manifest["platforms"] if p["platformName"] == "macos"), "14.0")
    done, modules = [], os.path.join(package, ".build", "modules")
    os.makedirs(modules, exist_ok=True)

    def build(name):
        if name in done:
            return
        target = targets[name]
        for need in target["dependencies"]:
            build(next(iter(need.values()))[0])
        folder = os.path.join(package, target.get("path") or os.path.join("Sources", name))
        sources = sorted(os.path.join(at, f) for at, _, files in os.walk(folder) for f in files if f.endswith(".swift"))
        flags = ["-module-name", name, "-package-name", manifest["name"], "-I", modules, "-swift-version", "5",
                 "-target", f"{os.uname().machine}-apple-macosx{macos}"]
        for setting in target.get("settings", []):
            if "define" in setting["kind"]:
                flags += ["-D", setting["kind"]["define"]["_0"]]
        made = None
        if target["type"] == "executable":
            command = [SWIFTC, "-typecheck", *flags, *sources]
        else:
            made = os.path.join(modules, f"{name}.swiftmodule")
            command = [SWIFTC, "-emit-module", "-wmo", "-parse-as-library", *flags, *sources, "-emit-module-path", made]
        ok, found = compiled(name, command, sources, made)
        if not ok:
            said(f"{os.path.basename(package)}'s {name}", False, found)
        done.append(name)

    for name in targets:
        build(name)
    for name, target in targets.items():
        if target["type"] == "executable":
            nothing(os.path.join(package, ".build", "release", name))
    said(os.path.basename(package), True, [])


if tool == "swiftc":
    swiftc(args)
elif tool == "swift" and args[:1] == ["build"] and "--package-path" in args:
    swift_build(args)
elif tool == "xcrun" and "swiftc" in args:
    at = args.index("swiftc")
    swiftc(args[at + 1:], (XCRUN, *args[:at], "swiftc"))
elif tool == "xcrun" and "clang" in args:
    sys.exit(0)
elif tool in ("codesign", "otool", "nm"):       # of a program that is not there: nothing said, nothing refused
    sys.exit(0)
else:
    print(f"error: the check's stand-in for {tool} was asked for {args[:3]}: it does nothing", file=sys.stderr)
    sys.exit(1)
