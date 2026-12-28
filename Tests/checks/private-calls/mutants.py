"""Faults that look.py must see: a macOS without a call, a library that is not there, a source or a page that names another.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import look

read = lambda f: open(os.path.join(sys.argv[1], f), encoding="utf-8").read()
cases = [(f"no {name}", look.faults(read, lambda n, gone=name: n != gone, "99.0"), "macOS 99.0 has no " + name) for name, _, _ in look.NEEDED]
for name, file, _ in look.NEEDED:
    cases.append((f"{file} looks up another", look.faults(lambda f, t=file, n=name: read(f).replace(n, n + "2") if f == t else read(f), lambda n: True), f"doesn't look up {name}"))
    cases.append((f"{name} not on the page", look.faults(lambda f, n=name: read(f).replace(n, "") if f.endswith(".md") else read(f), lambda n: True), f"doesn't name {name}"))
cases.append(("a name no macOS has", [] if look.there("SLSNoSuchCallOfSills") else ["no"], "no"))
cases.append(("a library that is not there", [] if look.there("SLSSetAppearanceThemeLegacy", "/nowhere/SkyLight") else ["no"], "no"))
caught = 0
for name, wrong, says in cases:
    hit = any(says in w for w in wrong)
    caught += hit
    print(("caught " if hit else "MISSED ") + name)
fine = not look.faults(read, lambda n: True)
print("the source as it is: " + ("no fault" if fine else "FAULTS"))
print(f"{caught} of {len(cases)} mutants caught")
sys.exit(0 if fine and caught == len(cases) else 1)
