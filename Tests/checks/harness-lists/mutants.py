"""Mutants of the lists harness-lists checks, each in a scratch copy: the check must fail it, and for its own reason (the
words given). First the same harnesses unchanged, which must hold, or a mutant's failure would prove nothing."""
import os, shutil, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
import check

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))


def swap(rel, old, new):
    def change(tree):
        path = os.path.join(tree, rel)
        text = open(path, encoding="utf-8").read()
        if text.count(old) != 1:
            raise SystemExit(f"NOT APPLIED {rel}: {old!r} is there {text.count(old)} times")
        open(path, "w", encoding="utf-8").write(text.replace(old, new))
    return change


def add(rel, text):
    def change(tree):
        os.makedirs(os.path.dirname(os.path.join(tree, rel)), exist_ok=True)
        open(os.path.join(tree, rel), "w", encoding="utf-8").write(text)
    return change


def both(*changes):
    return lambda tree: [c(tree) for c in changes]


NEEDS = both(add("Sources/SillHost/BrandNew.swift", "enum BrandNew { static let on = true }\n"),
             swap("Sources/SillHost/StallRun.swift", "import Foundation\n", "import Foundation\nlet needsIt = BrandNew.on\n"))
# (what, the harnesses to run or "rule", the change, words the failure must have)
MUTANTS = [
    ("the server needs a file neither list has: sound", ["audio"], NEEDS, "cannot find 'BrandNew'"),
    ("the server needs a file neither list has: pacing", ["pacing"], NEEDS, "cannot find 'BrandNew'"),
    ("native touch's files gone from the sound's list, as on main on 2026-12-26", ["audio"],
     swap("Scripts/audio/build.sh", "host_files+=(NativeTouchPolicy TouchscreenReports CaptureScale)\n", ""), "'NativeTouchSettings'"),
    ("a list names a file that is not there", ["audio"], swap("Scripts/audio/build.sh", "host_files+=(TextFocusPolicy)", "host_files+=(TextFocusPolicy NoSuchFile)"),
     "NoSuchFile"),
    ("the menus' reader without AccessibilityPlace, whose script hides the compiler's status", ["menu-check-reader"],
     swap("Scripts/menu-check/build.sh", "MenuPolicy AccessibilityPlace)", "MenuPolicy)"), "'AccessibilityPlace'"),
    ("the touch rig without native touch's stroke", ["touchrig"],
     swap("Tests/touchrig/run.sh", " NativeTouchStroke.swift 2>/dev/null", " 2>/dev/null"), "'NativeTouchLink'"),
    ("a harness's own main.swift no longer compiles", ["away-rate"], swap("Scripts/away-rate-check/main.swift", '"home": nil', '"home": .some(nil)'), "does not compile"),
    ("a list kept in Python names a file that is not there", ["ethernet"], swap("Scripts/ethernet-check/live.py", '"AddressParser", ', '"AddressParsing", '), "AddressParsing"),
    ("the script ends before it compiles", ["update-harness"],
     swap("Tests/update-harness/run.sh", 'echo "== building the harness"', "exit 0"), "0 compiles, 1 expected"),
    ("the script fails after its compile", ["lock-check"], swap("Scripts/lock-check/build.sh", 'echo "built $out/frames"', "exit 3"), "exit status 3"),
    ("a new harness no one listed here: a shell script", ["rule"],
     add("Scripts/new-check/build.sh", "#!/bin/bash\nswiftc -O Sources/SillHost/StallRun.swift main.swift -o out\n"), "Scripts/new-check/build.sh compiles"),
    ("a new harness no one listed here: a package", ["rule"],
     add("Tests/newrig/run.sh", '#!/bin/bash\ncp Sources/SillHost/*.swift x/\nswift build -c release --package-path "$pkg"\n'), "Tests/newrig/run.sh compiles"),
    ("a new harness no one listed here: Python", ["rule"],
     add("Scripts/new-check/live.py", 'F = "Sources/SillHost/StallRun.swift"\nsubprocess.run(["swiftc", "-O", F])\n'), "Scripts/new-check/live.py compiles"),
    ("a harness listed here was removed", ["rule"], lambda tree: shutil.rmtree(os.path.join(tree, "Scripts/frame-check")), "Scripts/frame-check/build.sh is in check.py and not"),
]


def run(names, change, scratch):
    return [wrong for _, wrong in check.check(ROOT, scratch, names, change) if wrong]


def main():
    caught = 0
    with tempfile.TemporaryDirectory(prefix="harness-lists-") as top:
        top = os.path.realpath(top)
        cache = os.path.join(top, "cache")
        os.makedirs(cache)

        def scratch(n):
            folder = os.path.join(top, str(n))
            os.makedirs(folder)
            os.symlink(cache, os.path.join(folder, "cache"))        # what is unchanged is type-checked once
            return folder
        wrong = run(sorted({n for m in MUTANTS for n in m[1]}), None, scratch("unchanged"))
        if wrong:
            sys.exit("unchanged, it fails already: " + "; ".join(wrong))
        for n, (what, names, change, words) in enumerate(MUTANTS):
            folder = scratch(n)
            wrong = "; ".join(run(names, change, folder))
            shutil.rmtree(folder)
            hit = words in wrong
            caught += hit
            print(f"{'caught' if hit else 'NOT CAUGHT'}  {what}" + ("" if hit else f": {wrong or 'the check passed'}"[:400]))
    print(f"{caught} of {len(MUTANTS)} mutants caught")
    sys.exit(0 if caught == len(MUTANTS) else 1)


if __name__ == "__main__":
    main()
