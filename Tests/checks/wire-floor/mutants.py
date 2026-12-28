"""Mutants of Sources/StreamProtocol for the first public build's readers: each copies the folder, makes one change, compiles
it with floor.swift and main.swift and expects the check to fail. The samples are the clean tree's: the registry is what
they are made from, and no mutant touches it.
usage: mutants.py WORKTREE"""
import os, shutil, subprocess, sys, tempfile
WT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
MUTANTS = [
    ("a later field of the hello made required (a 0.3.0 device's hello no longer reads)", "Compatibility.swift",
     "    public var appIcon: String?\n", "    public var appIcon: String = \"\"\n"),
    ("a field of 0.3.0's hello no longer on the wire", "Compatibility.swift",
     "    public var device: String?\n", "    public var device: String? { get { nil } set {} }\n"),
    ("a later field of the window list made required (a 0.3.0 Mac's list no longer reads)", "Switcher.swift",
     "    public var nativeTouch: Int?\n", "    public var nativeTouch: Int = 0\n"),
    ("a later field of kind 16 made required (a 0.3.0 Mac's settings no longer read)", "HostSettings.swift",
     "    public var frameRates: [Int]?\n", "    public var frameRates: [Int] = []\n"),
    ("a pointer action of 0.3.0 under another word", "Input.swift",
     "    case move       // cursor only", "    case move = \"moved\"       // cursor only"),
    ("a scroll phase of 0.3.0 under another word", "Input.swift",
     "    case began, ended, momentumBegan, momentumEnded\n", "    case began, ended = \"end\", momentumBegan, momentumEnded\n"),
]

def build(src_dir, out):
    files = sorted(os.path.join(src_dir, f) for f in os.listdir(src_dir) if f.endswith(".swift"))
    r = subprocess.run(["swiftc", "-O", *files, os.path.join(HERE, "floor.swift"), os.path.join(HERE, "main.swift"), "-o", out],
                       capture_output=True, text=True)
    return r.returncode == 0, r.stderr

def main():
    proto = os.path.join(WT, "Sources/StreamProtocol")
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        samples = os.path.join(t, "samples.json")
        made = subprocess.run([sys.executable, os.path.join(HERE, "../wire-registry/check.py"), WT, "--samples"], capture_output=True, text=True)
        if made.returncode != 0:
            print("the samples were not made:", made.stdout[-300:], made.stderr[-300:]); print(f"0 of {len(MUTANTS)} mutants caught"); return 1
        open(samples, "w").write(made.stdout)
        for name, file, old, new in MUTANTS:
            work = os.path.join(t, "src")
            shutil.rmtree(work, ignore_errors=True)
            shutil.copytree(proto, work)
            path = os.path.join(work, file)
            text = open(path).read()
            if text.count(old) != 1:
                print(f"NOT CAUGHT: {name}: its text is in {file} {text.count(old)} times, not once"); continue
            open(path, "w").write(text.replace(old, new))
            ok, err = build(work, os.path.join(t, "check"))
            if not ok:
                print(f"NOT CAUGHT: {name}: the mutant does not compile: {err.strip().splitlines()[0] if err.strip() else ''}"); continue
            r = subprocess.run([os.path.join(t, "check"), samples], capture_output=True, text=True)
            if r.returncode != 0 and "FAIL" in r.stdout:
                caught += 1; print(f"caught: {name}")
            else:
                print(f"NOT CAUGHT: {name}")
    print(f"{caught} of {len(MUTANTS)} mutants caught")
    return 0 if caught == len(MUTANTS) else 1

if __name__ == "__main__":
    sys.exit(main())
