"""Mutants of iOSClient/SettingsFold.swift and of the views it reads as text: each changes one of them in one place and must fail
the check (main.swift). usage: mutants.py [name...]"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "settings-fold")
os.makedirs(OUT, exist_ok=True)
F, R, P, T, I = "fold", "rest", "panel", "test", "icons"
FILES = {F: "iOSClient/SettingsFold.swift", R: "iOSClient/SettingsFoldRest.swift", P: "iOSClient/HostSettingsPanel.swift",
         T: "iOSClient/ConnectionTestPage.swift", I: "iOSClient/AppIconPicker.swift"}
CARD = "fill(Palette.control))\n            .modifier(FoldMark(.row))\n"
MUTANTS = [
    # The fold line.
    ("M1 the band's top, not its middle", F, "return band.midY - list.minY", "return band.minY - list.minY"),
    ("M2 from the screen's top, not the list's", F, "return band.midY - list.minY", "return band.midY"),
    ("M3 the book pose's fold too", F, "band.width >= band.height, ", ""),
    ("M4 a list that begins inside the band", F, "band.minY >= list.minY, ", ""),
    ("M5 a list that ends at the fold", F, ", band.maxY <= list.maxY else", " else"),
    # Between the rows.
    ("M6 the fold line through a heading", F, "if row.top - end > gap {", "if row.top - end > 1000 {"),
    ("M7 at a row's top, not between the two", F, "seams.append((end + row.top) / 2)", "seams.append(row.top)"),
    ("M8 none between a card's rows", F, "return (seams + lines.filter { $0 > first.top && $0 < end }).sorted()", "return seams"),
    ("M9 a divider past the rows", F, "lines.filter { $0 > first.top && $0 < end }", "lines"),
    ("M10 an empty card", F, "rows.filter { $0.bottom - $0.top > 1 }", "rows"),
    ("M11 rows as they come, not from the top down", F, ".sorted { $0.top < $1.top }", ""),
    ("M12 a card in a card ends it", F, "end = max(end, row.bottom)", "end = row.bottom"),
    ("M13 words right under a card", F, "row.top >= end - 1 {", "row.top > end {"),
    ("M14 not at the last row's end", F, "        seams.append(end)\n", ""),
    # The rest.
    ("M15 a switch turned moves the list", F, "abs(to - from) > 0.5, ", ""),
    ("M16 the top out of reach", F, "to > 0, ", ""),
    ("M17 the end out of reach", F, "to < furthest - 0.5 else", "to > -1000 else"),
    ("M18 any way from where it would stop", F, "away <= farthest else", "away >= 0 else"),
    ("M19 no further than 40 pt", F, "static let farthest: CGFloat = 88", "static let farthest: CGFloat = 40"),
    ("M20 past the top", F, " && $0 >= 0 &&", " &&"),
    ("M21 past the end", F, " && $0 <= furthest }", " }"),
    ("M22 of two as near, the one before", F, "}.max() ?? to", "}.min() ?? to"),
    ("M23 the wrong way", F, "seams.map { $0 - line }", "seams.map { $0 + line }"),
    ("M24 any place, not the nearest", F, "abs($0 - to) <= away + 0.01 && ", ""),
    # The views.
    ("V1 the scroll view does not ask", R, "            .scrollTargetBehavior(FoldRest(seams: seams, band: band))\n", ""),
    ("V2 a row of icons that scrolls sideways", R, ", context.axes.contains(.vertical) else", " else"),
    ("V3 the rows asked on every screen", R, ".environment(\\.foldSeams, band == nil ? nil : seams)", ".environment(\\.foldSeams, seams)"),
    ("V4 a row's place on the screen", R, "geo.frame(in: .named(SettingsPlaceKeeper.rows))", "geo.frame(in: .global)"),
    ("V5 a row that went kept", R, "                seams.rows[id] = nil\n", ""),
    ("V6 the end without the list's own height", R, "context.contentSize.height - context.containerSize.height", "context.contentSize.height"),
    ("V7 the two pages too", P, "layout.arrangement == .oneColumn ? fold.horizontalBand : nil", "fold.band"),
    ("V8 the lists as they were", P, "            .modifier(SettingsFoldRest())\n", ""),
    ("V9 a card says nothing", P, CARD, "fill(Palette.control))\n"),
    ("V10 a divider says nothing", P, ".padding(.leading, 14).modifier(FoldMark(.line))", ".padding(.leading, 14)"),
    ("V11 the words under a card say nothing", P, "        .modifier(FoldMark(.row))\n        .padding(.horizontal, 14)\n", "        .padding(.horizontal, 14)\n"),
    ("V12 a notice says nothing", P, "        .modifier(FoldMark(.row))\n        .padding(.bottom, 10)\n", "        .padding(.bottom, 10)\n"),
    ("V13 Connection Test's cards say nothing", T, CARD, "fill(Palette.control))\n"),
    ("V14 its notes say nothing", T, "            .modifier(FoldMark(.row))\n            .padding(.horizontal, 14).padding(.top, top)", "            .padding(.horizontal, 14).padding(.top, top)"),
    ("V15 All Figures' lines say nothing", T, "                            .modifier(FoldMark(.line))\n", ""),
    ("V16 the icons' categories say nothing", I, ".modifier(FoldMark(.line))", ""),
    ("V17 the pane's space gone", P, "        .coordinateSpace(.named(SettingsFoldRest.pane))\n", ""),
]
wanted = sys.argv[1:]
if wanted: MUTANTS = [m for m in MUTANTS if any(m[0].split(" ")[0] == w for w in wanted)]
originals = {k: open(os.path.join(ROOT, v), encoding="utf-8").read() for k, v in FILES.items()}
exe, plain = os.path.join(OUT, "mutant"), os.path.join(OUT, "mutant-plain")


def build(source, to):
    return subprocess.run(["swiftc", "-O", source, os.path.join(SP, "main.swift"), "-o", to], capture_output=True, text=True, timeout=300)


assert build(os.path.join(ROOT, FILES[F]), plain).returncode == 0, "the check does not compile"
caught = 0
for name, which, old, new in MUTANTS:
    n = originals[which].count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    paths = {k: os.path.join(ROOT, v) for k, v in FILES.items()}
    paths[which] = os.path.join(OUT, os.path.basename(FILES[which]))
    open(paths[which], "w", encoding="utf-8").write(originals[which].replace(old, new, 1))
    if which == F:
        c = build(paths[F], exe)
        if c.returncode != 0:
            print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    try:
        r = subprocess.run([exe if which == F else plain, paths[R], paths[P], paths[T], paths[I]], capture_output=True, text=True, timeout=60)
    except subprocess.TimeoutExpired:
        caught += 1; print(f"{name}: caught (it did not end)"); continue
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
