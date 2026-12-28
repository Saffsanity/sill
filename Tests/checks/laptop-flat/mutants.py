"""LaptopFlat.swift's mutants, DuoPosture's part of it, and the wiring's: each must make laptop-flat/main.swift fail.
usage: mutants.py ROOT"""
import os, shutil, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F, D = "iOSClient/LaptopFlat.swift", "iOSClient/DuoPosture.swift"
ROOT = sys.argv[1]
GUARD = "guard on, hinge == .fullyOpen, size.height > size.width, let fold, fold.width > fold.height else"
RULE = [
    ("on unless turned off", F, "static let defaultOn = false", "static let defaultOn = true"),
    ("Laptop Keyboard's own key", F, '"Sill.laptopKeyboardFlat"', '"Sill.laptopKeyboard"'),
    ("on without Laptop Keyboard", F, "{ laptopKeyboard && whenFlat }", "{ whenFlat }"),
    ("on with Laptop Keyboard alone", F, "{ laptopKeyboard && whenFlat }", "{ laptopKeyboard }"),
    ("either switch", F, "{ laptopKeyboard && whenFlat }", "{ laptopKeyboard || whenFlat }"),
    ("without the switch", F, GUARD, GUARD.replace("on, ", "")),
    ("the closed Duo and the bent one too", F, GUARD, GUARD.replace("hinge == .fullyOpen, ", "")),
    ("the bent one alone", F, GUARD, GUARD.replace(".fullyOpen", ".partiallyOpen")),
    ("sideways too", F, GUARD, GUARD.replace("size.height > size.width, ", "")),
    ("a square is upright", F, GUARD, GUARD.replace("size.height > size.width", "size.height >= size.width")),
    ("sideways alone", F, GUARD, GUARD.replace("size.height > size.width", "size.height < size.width")),
    ("whichever way the fold lies", F, GUARD, GUARD.replace(", fold.width > fold.height", "")),
    ("still open flat to the layouts", F, "DuoPosture(hinge: .partiallyOpen, fold: fold, openFlat: true)", "DuoPosture(hinge: .fullyOpen, fold: fold, openFlat: true)"),
    ("the fold lost", F, "DuoPosture(hinge: .partiallyOpen, fold: fold, openFlat: true)", "DuoPosture(hinge: .partiallyOpen, fold: nil, openFlat: true)"),
    ("not marked as open flat", F, "fold: fold, openFlat: true)", "fold: fold)"),
    ("iOS's keyboard by the layout", F, "{ openFlat ? .known(nil) : info(in: size) }", "{ info(in: size) }"),
    ("iOS's keyboard always as open flat", F, "{ openFlat ? .known(nil) : info(in: size) }", "{ .known(nil) }"),
    ("the console says the same of both", D, 'openFlat ? "taken as in the way, open flat" : ', ""),
    ("Full Screen keeps the fold", D, "guard controlsHidden, hinge == .partiallyOpen else", "guard controlsHidden, hinge == .partiallyOpen, !openFlat else"),
    ("Full Screen keeps the mark", D, "return DuoPosture(hinge: .fullyOpen, fold: fold)", "return DuoPosture(hinge: .fullyOpen, fold: fold, openFlat: true)"),
    ("a size by whichever layout reported last", F, "{ sizes[layout] = size }", "{ sizes[layout] = size; showing = layout }"),
    ("one size for every layout", F, "{ sizes[layout] = size }", "{ sizes[layout] = size; for k in sizes.keys { sizes[k] = size } }"),
    ("the first size kept", F, "{ sizes[layout] = size }", "{ if sizes[layout] == nil { sizes[layout] = size } }"),
    ("only the one on screen may report", F, "{ sizes[layout] = size }", "{ if layout == showing { sizes[layout] = size } }"),
    ("any size there is", F, "showing.flatMap { sizes[$0] } ?? .zero", "showing.flatMap { sizes[$0] } ?? sizes.values.first ?? .zero"),
    # A screen without a fold
    ("on its side too", F, "{ size.height > size.width && size.width >= least.width", "{ size.width >= least.width"),
    ("a square window too", F, "{ size.height > size.width && size.width >= least.width", "{ size.height >= size.width && size.width >= least.width"),
    ("any width", F, "size.width >= least.width && size.height", "size.height"),
    ("any height", F, " && size.height >= least.height }", " }"),
    ("wider than the Duo alone", F, "size.width >= least.width", "size.width > least.width"),
    ("taller than the Duo alone", F, "size.height >= least.height", "size.height > least.height"),
    ("the 13-inch iPad alone", F, "static let least = CGSize(width: 669", "static let least = CGSize(width: 1000"),
    ("half an iPhone more is enough", F, "static let least = CGSize(width: 669", "static let least = CGSize(width: 600"),
    ("less room than the crease's", F, "static let crease: CGFloat = 40", "static let crease: CGFloat = 20"),
    ("the crease over the middle, a smaller picture", F, "y: (size.height / 2).rounded(),", "y: (size.height / 2).rounded() - crease / 2,"),
    ("the crease off whole points", F, "y: (size.height / 2).rounded(),", "y: size.height / 2,"),
    ("the Duo open flat by its size", F, "guard case .inferred = fold else { return fold.horizontalBand }", "if let band = fold.horizontalBand { return band }"),
    ("no laptop pose", F, "guard case .inferred = fold else { return fold.horizontalBand }", "guard case .inferred = fold else { return nil }"),
    ("whatever the size", F, "guard holds(size) else { return nil }\n", ""),
    ("no row on an iPad", F, "foldable || (iPad && !onAMac)", "foldable"),
    ("a row on every device", F, "foldable || (iPad && !onAMac)", "!onAMac"),
    ("a row on a Mac", F, "foldable || (iPad && !onAMac)", "foldable || iPad"),
    ("renamed", F, '"Use When Open Flat"', '"Use Open Flat"'),
    ("nothing about upright", F, "Open your iPhone flat, hold it upright, and", "Open your iPhone flat and"),
    ("the text fields' line gone", F, "open and upright, Laptop Keyboard takes its place.", "open, Laptop Keyboard takes its place."),
    ("the Apps list's line gone", F, "open and upright, it always waits for that tap.", "open, it always waits for that tap."),
]
S, P, H, R = "StreamScreen.swift", "PortraitStreamScreen.swift", "HostSettingsPanel.swift", "DuoPostureReader.swift"
WIRING = [
    ("the layouts by the hinge as read", S, "let posture = posed.forLayout(", "let posture = read.forLayout("),
    ("Laptop Keyboard's switch not asked", S, "LaptopFlat.on(laptopKeyboard: laptopKeyboardOn, whenFlat", "LaptopFlat.on(laptopKeyboard: true, whenFlat"),
    ("the switch under another key", S, "@AppStorage(LaptopFlat.switchKey)", "@AppStorage(LaptopKeyboard.switchKey)"),
    ("the touch controller by the hinge", S, "touchPadPlace(geo, posture: posed,", "touchPadPlace(geo, posture: read,"),
    ("the swipe in by the hinge", S, "size: geo.size, posture: posed,", "size: geo.size, posture: read,"),
    ("iOS's keyboard comes over it", S, "LaptopScreen.place(geo.size, fold: posed.info(", "LaptopScreen.place(geo.size, fold: read.info("),
    ("Settings comes apart open flat", S, "                        .environment(\\.duoFold, posture.bentInfo(in: geo.size))", "                        .environment(\\.duoFold, posture.info(in: geo.size))"),
    ("the swipe in's keyboard by the layout", S, ".environment(\\.duoBentFold, posture.bentInfo(in: size))", ".environment(\\.duoBentFold, posture.info(in: size))"),
    ("one fold for both", R, "bent: posture.bentInfo(in: size)", "bent: posture.info(in: size)"),
    ("the layout on screen not told", S, "{ _, now in panels.showing = now }", "{ _, now in _ = now }"),
    ("the upright size under one name", S, "if !preview { panels.report($0, by: duo) }", "if !preview { panels.report($0, by: .innerPortrait) }"),
    ("the swipe in's preview reports", S, "if !preview { panels.report($0, by: duo) }", "panels.report($0, by: duo)"),
    ("the sideways size under one name", S, "panels.report($0, by: DuoLayout.of(screen))", "panels.report($0, by: .innerLandscape)"),
    ("the glass by the layout", P, "lastFlat: keyboardFrame.lastFlat, size: size, fold: duoBentFold,", "lastFlat: keyboardFrame.lastFlat, size: size, fold: duoFold,"),
    ("the readings by the layout", P, "return duoBentFold.horizontalBand != nil\n", "return duoFold.horizontalBand != nil\n"),
    ("the readings as in the pose", P, "openFlat: duoBentFold.horizontalBand == nil)", "openFlat: duoFold.horizontalBand == nil)"),
    ("a bend not told", P, ".onChange(of: duoBentFold) {", ".onChange(of: duoFold) {"),
    ("the halves by the display", P, "DuoPosture.portraitSplit(size, duoFold,", "DuoPosture.portraitSplit(size, duoBentFold,"),
    ("the crease in Full Screen", S, "laptopPlace: hidden ? nil : LaptopScreen", "laptopPlace: LaptopScreen"),
    ("the crease of no screen", S, "tourReads: tour != nil, laptopPlace: laptopPlace,", "tourReads: tour != nil,"),
    ("Laptop Keyboard by the fold alone", P, "folded: !metrics.phone && laptopPlace != nil,", "folded: !metrics.phone && duoFold.horizontalBand != nil,"),
    ("the crease's room twice on the Duo", P, "{ duoFold.horizontalBand == nil ? laptopPlace?.height ?? 0 : 0 }", "{ laptopPlace?.height ?? 0 }"),
    ("the bar under the crease's room too", P, "laptop ? keysTop ?? creaseOver + LaptopKeyboard.top : metrics.padTop", "creaseOver + (laptop ? LaptopKeyboard.top : metrics.padTop)"),
    ("the Duo's keys on an iPad", P, "width: width, keyHeight: keyHeight,", "width: width,"),
    ("the room of the whole half", P, "room: height - top - metrics.rowGap", "room: height - metrics.rowGap"),
    ("the iPhone's words on an iPad", H, "Footnote(text: folds ? LaptopKeyboard.Copy.footnote : LaptopKeyboard.Copy.footnoteIPad)", "Footnote(text: LaptopKeyboard.Copy.footnote)"),
    ("Use When Open Flat on an iPad", H, "                    if folds {\n                        RowDivider()\n                        one(.laptopFlat)", "                    if true {\n                        RowDivider()\n                        one(.laptopFlat)"),
    ("the row on the Duo alone", H, "        if offersLaptopKeyboard {\n            keysHeading", "        if folds {\n            keysHeading"),
    ("its row always there", H, "                if laptopKeyboard {\n                    if folds {", "                if true {\n                    if folds {"),
    ("its line always there", H, "if folds { Footnote(text: LaptopFlat.Copy.footnote) }", "Footnote(text: LaptopFlat.Copy.footnote)"),
]


def wiring():
    """The check built once, run over a folder of the four files with one changed."""
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "check")
        ok, log = module.build("laptop-flat", ROOT, exe)
        if not ok:
            raise SystemExit(log[:600])
        os.environ["SILL_CHECK_SOURCES"] = t
        for f in (S, P, H, R):
            shutil.copy(os.path.join(ROOT, "iOSClient", f), t)
        if module.run(exe)[0] != 0:
            raise SystemExit("the wiring check fails unchanged")
        for name, f, old, new in WIRING:
            path = os.path.join(t, f)
            text = open(path).read()
            if text.count(old) != 1:
                print(f"NOT APPLIED {name}: pattern found {text.count(old)} times", flush=True)
                continue
            open(path, "w").write(text.replace(old, new))
            code, _ = module.run(exe)
            open(path, "w").write(text)
            caught += code != 0
            print(f"{'caught' if code else 'MISSED'} {name}", flush=True)
        del os.environ["SILL_CHECK_SOURCES"]
    print(f"wiring: {caught} of {len(WIRING)}")
    return caught


import contextlib, io, re
wired = wiring()
class Tee(io.StringIO):
    def write(self, s):
        sys.__stdout__.write(s if "mutants caught" not in s else ""); sys.__stdout__.flush()
        return super().write(s)
with contextlib.redirect_stdout(Tee()) as said:
    module.mutate("laptop-flat", RULE, ROOT)
ruled = int(re.search(r"(\d+) of \d+ mutants caught", said.getvalue()).group(1))
print(f"\n{ruled + wired} of {len(RULE) + len(WIRING)} mutants caught")
sys.exit(0 if ruled + wired == len(RULE) + len(WIRING) else 1)
