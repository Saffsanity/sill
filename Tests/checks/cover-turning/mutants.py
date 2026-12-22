"""Mutants of the closed iPhone Duo's rule and its wiring: each changes iOSClient/CoverTurning.swift, or a copy of the app
sources the check reads, in one place and must fail the check (main.swift). usage: mutants.py"""
import os, shutil, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "cover-turning")
CLIENT = os.path.join(ROOT, "iOSClient")
COPY = os.path.join(OUT, "client")           # the sources the wiring is read from, one of them changed
R, K, D, A = "CoverTurning.swift", "CoverTurningKeeper.swift", "SillAppDelegate.swift", "SillApp.swift"
P = "Sill.xcodeproj/project.pbxproj"
GUARD = "guard hingeDownOnly, hinge == .closed, !innerLit else { return standard }"
MUTANTS = [
    ("the two ways sideways swapped", R, "standard.subtracting(.hingeUp)", "standard.subtracting(.hingeDown)"),
    ("upright alone", R, "standard.subtracting(.hingeUp)", "standard.subtracting([.hingeUp, .hingeDown])"),
    ("upright gone too", R, "standard.subtracting(.hingeUp)", "standard.subtracting([.hingeUp, .upright])"),
    ("nothing left out", R, "standard.subtracting(.hingeUp)", "standard"),
    ("hinge down given UIKit's landscapeLeft", R, "static let hingeDown = Ways(rawValue: 1 << 3)", "static let hingeDown = Ways(rawValue: 1 << 4)"),
    ("hinge up given UIKit's landscapeRight", R, "static let hingeUp = Ways(rawValue: 1 << 4)", "static let hingeUp = Ways(rawValue: 1 << 3)"),
    ("the switch ignored", R, GUARD, "guard hinge == .closed, !innerLit else { return standard }"),
    ("half folded limited too", R, GUARD, "guard hingeDownOnly, hinge == .closed || hinge == .partiallyOpen, !innerLit else { return standard }"),
    ("every device limited", R, GUARD, "guard hingeDownOnly, !innerLit else { return standard }"),
    ("a device without a hinge limited", R, GUARD, "guard hingeDownOnly, hinge == .closed || hinge == .unknown, !innerLit else { return standard }"),
    ("the inner screen limited while the hinge still reads closed", R, GUARD, "guard hingeDownOnly, hinge == .closed else { return standard }"),
    ("none at all", R, "return kept.isEmpty ? standard : kept", "return kept"),
    ("more than the Info.plist's", R, "return kept.isEmpty ? standard : kept", "return kept.isEmpty ? standard : kept.union(.upright)"),
    ("off by default", R, "static let defaultOn = true", "static let defaultOn = false"),
    ("another key", R, '"Sill.coverHingeDownOnly"', '"Sill.coverHingeDown"'),
    ("other words", R, '"Hinge Down When Sideways"', '"Landscape Lock"'),
    ("the delegate answers everything", D, "CoverTurningKeeper.supported(for: window)", ".all"),
    ("the hinge's change not heard", K, "{ _, now in CoverTurningKeeper.changed(hinge: now) }", "{ _, _ in }"),
    ("the switch's change not heard", K, "{ CoverTurningKeeper.changed(hinge: duo.hinge) }", "{ }"),
    ("UIKit not asked again", K, "setNeedsUpdateOfSupportedInterfaceOrientations()", "setNeedsStatusBarAppearanceUpdate()"),
    ("a list of its own, not the Info.plist's", K, "UIApplication.shared.supportedInterfaceOrientations(for: window)", "UIInterfaceOrientationMask.all"),
    ("not at the root", A, ".keepsHingeDown()", ""),
]
os.makedirs(OUT, exist_ok=True)
caught = 0
for name, file, old, new in MUTANTS:
    text = open(os.path.join(CLIENT, file)).read()
    if text.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)"); continue
    shutil.rmtree(COPY, ignore_errors=True)
    os.makedirs(os.path.join(COPY, os.path.dirname(P)))
    for f in (R, K, D, A, P):
        shutil.copy(os.path.join(CLIENT, f), os.path.join(COPY, f))
    open(os.path.join(COPY, file), "w").write(text.replace(old, new))
    b = subprocess.run(["swiftc", "-O", os.path.join(COPY, R), os.path.join(CLIENT, "DuoPosture.swift"), os.path.join(SP, "main.swift"),
                        "-o", os.path.join(OUT, "mutant")], capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    r = subprocess.run([os.path.join(OUT, "mutant"), COPY], capture_output=True, text=True, timeout=300)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    ok = r.returncode != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {[f[:110] for f in failed[:2]]}")
shutil.rmtree(COPY, ignore_errors=True)
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
