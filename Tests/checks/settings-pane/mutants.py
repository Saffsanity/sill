"""Mutants of iOSClient/SettingsPane.swift (docs/settings-pane-plan.md): each changes it in one place and must
fail the check (main.swift), compiled with DuoPosture.swift as the check is. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "settings-pane")  # the mutants' sources and binaries
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/SettingsPane.swift")
DUO = os.path.join(ROOT, "iOSClient/DuoPosture.swift")
orig = open(SRC).read()
MUTANTS = {
    # The numbers.
    "M1 margins of 8": ("static let margin: CGFloat = 16", "static let margin: CGFloat = 8"),
    "M3 a book page's column from 280": ("static let minColumn: CGFloat = 300", "static let minColumn: CGFloat = 280"),
    "M6 one column at the full width": ("let column = min(SettingsPane.maxColumn, max(0, W - 2 * m))", "let column = max(0, W - 2 * m)"),
    # The laptop pose: one list over the whole screen, across the fold (Noah, 2026-12-25: "just one list that scrolls the
    # entire screen"): a list each side of the fold, either half alone, or the fold kept to must fail the check.
    "M57 the laptop pose in two lists again, one each side of the fold": (
        "macScroll = CGRect(x: -L, y: 0, width: W + L + T, height: H)\n            deviceScroll = macScroll",
        "let across = fold.horizontalBand\n            macScroll = CGRect(x: -L, y: 0, width: W + L + T, height: across?.minY ?? H)\n"
        "            deviceScroll = across.map { CGRect(x: -L, y: $0.maxY, width: W + L + T, height: max(0, H - $0.maxY)) } ?? macScroll"),
    "M58 the laptop pose's list ends at the fold": ("macScroll = CGRect(x: -L, y: 0, width: W + L + T, height: H)",
                                                    "macScroll = CGRect(x: -L, y: 0, width: W + L + T, height: fold.horizontalBand?.minY ?? H)"),
    "M59 the laptop pose's fold kept to": ("            band = nil\n", "            band = fold.horizontalBand\n"),
    # The book pose.
    "M12 the book pose's fold ignored": ("let b = kept ?? CGRect(", "let b = CGRect("),
    "M13 the fold not mirrored right to left": ("rightToLeft ? CGRect(x: width - r.maxX, y: r.minY, width: r.width, height: r.height) : r",
                                                "r"),
    "M14 the leading column against the fold": ("mac = CGRect(x: (leadingPage - first) / 2, y: 0, width: first, height: H)",
                                                "mac = CGRect(x: leadingPage - m - first, y: 0, width: first, height: H)"),
    "M15 the trailing column from the fold's edge": ("device = CGRect(x: b.maxX + (trailingPage - second) / 2, y: 0, width: second, height: H)",
                                                     "device = CGRect(x: b.maxX, y: 0, width: second, height: H)"),
    "M16 the pages' columns without their margins": ("let first = min(SettingsPane.maxColumn, leadingPage - 2 * m)",
                                                     "let first = min(SettingsPane.maxColumn, leadingPage)"),
    "M17 narrow pages kept to": (" && $0.minX - 2 * m >= SettingsPane.minColumn ? $0 : nil }", " ? $0 : nil }"),
    "M18 a fold off the middle kept to": ("abs($0.midX - W / 2) <= 0.5 && ", ""),
    # Two pages side by side (Noah, 2026-12-25: "2 pages only when the screen is wider than tall and at least 800 by 560 points").
    "N1 two pages from 700 pt across": ("static let twoFrom = CGSize(width: 800, height: 560)", "static let twoFrom = CGSize(width: 700, height: 560)"),
    "N2 two pages on an iPhone on its side": ("static let twoFrom = CGSize(width: 800, height: 560)", "static let twoFrom = CGSize(width: 800, height: 390)"),
    "N3 two pages upright": ("area.width > area.height && area.width", "area.width"),
    "N4 from more than 800 by 560": ("area.width >= twoFrom.width && area.height >= twoFrom.height", "area.width > twoFrom.width && area.height > twoFrom.height"),
    "N5 the status bar's room not counted": ("height: H + max(0, topInset))) {", "height: H)) {"),
    "N6 the room beside the screen not counted": ("CGSize(width: W + L + T, height: H + max", "CGSize(width: W, height: H + max"),
    "N7 a gap between two halves": ("CGRect(x: W / 2, y: 0, width: 0, height: H)", "CGRect(x: W / 2 - 20, y: 0, width: 40, height: H)"),
    "N8 a fold said where there is none": ("band = kept\n", "band = b\n"),
    "N9 the pages moving on by the leading page's width, short of the fold": ("var turn: CGFloat { device.minX - mac.minX }", "var turn: CGFloat { mac.width + 2 * mac.minX }"),
    "N10 the page gone back over the list left in view": ("CGFloat(place) * turn : page(deviceScroll)", "CGFloat(place) * turn / 2 : page(deviceScroll)"),
    "N11 a page standing from the stream screen's edge, not the pane's": ("return from - span.x", "return from"),
    # One column wherever no fold is kept to (Noah, 2026-11-23: "Settings should not be 2 columns, please make
    # it 1 column"): two columns brought back without a fold must fail the check.
    "M21 one column at the leading edge": ("mac = CGRect(x: centred, y: 0, width: column, height: H)\n            device = mac",
                                           "mac = CGRect(x: m, y: 0, width: column, height: H)\n            device = mac"),
    "M35 two columns again on a screen held sideways": ("arrangement = .oneColumn", "arrangement = W > H ? .twoColumns : .oneColumn"),
    "M36 two pages on every screen": ("if SettingsPane.sideBySide(", "if W > 0 || SettingsPane.sideBySide("),
    # Each scroll view across its page, the whole screen in one column, out to the screen's edges through the safe area
    # beside it (Noah, 2026-11-23: "on iPad in landscape, you have to touch the middle 3rd of the display to scroll
    # instead of anywhere on the screen"): a scroll view narrowed back to its column, short of the screen's edge, or on
    # the fold, must fail the check.
    "M37 one column's scroll view narrowed back to its column": ("macScroll = CGRect(x: -L, y: 0, width: W + L + T, height: H)",
                                                                 "macScroll = mac"),
    "M38 one column's device part in a scroll view of its own, at the column": ("deviceScroll = macScroll", "deviceScroll = device"),
    "M39 the book pose's leading scroll view narrowed to its column": ("macScroll = CGRect(x: -L, y: 0, width: leadingPage + L, height: H)",
                                                                       "macScroll = mac"),
    "M40 the book pose's trailing scroll view narrowed to its column":
        ("deviceScroll = CGRect(x: b.maxX, y: 0, width: trailingPage + T, height: H)", "deviceScroll = device"),
    "M41 the book pose's leading scroll view across the fold's band": ("macScroll = CGRect(x: -L, y: 0, width: leadingPage + L, height: H)",
                                                                       "macScroll = CGRect(x: -L, y: 0, width: b.maxX + L, height: H)"),
    "M45 one column's scroll view short of the safe area beside the screen":
        ("macScroll = CGRect(x: -L, y: 0, width: W + L + T, height: H)", "macScroll = CGRect(x: 0, y: 0, width: W, height: H)"),
    "M46 the leading and trailing strips swapped": ("let L = max(0, leadingInset), T = max(0, trailingInset)",
                                                    "let L = max(0, trailingInset), T = max(0, leadingInset)"),
    "M47 the book pose's trailing page's scroll view short of its strip":
        ("deviceScroll = CGRect(x: b.maxX, y: 0, width: trailingPage + T, height: H)",
         "deviceScroll = CGRect(x: b.maxX, y: 0, width: trailingPage, height: H)"),
    "M48 a page laid out in the safe area beside the screen": ("let from = max(0, scroll.minX), to = min(max(0, size.width), scroll.maxX)",
                                                                "let from = scroll.minX, to = scroll.maxX"),
    # A page's own width and its header (Noah, 2026-12-22).
    "M54 a page as wide as the stream screen, not the screen": (
        "let from = min(macScroll.minX, deviceScroll.minX), to = max(macScroll.maxX, deviceScroll.maxX)", "let from: CGFloat = 0, to = size.width"),
    "M55 a page as wide as the Mac's half": (
        "let from = min(macScroll.minX, deviceScroll.minX), to = max(macScroll.maxX, deviceScroll.maxX)", "let from = macScroll.minX, to = macScroll.maxX"),
    "M56 a page's name on its way back": ("static let titleGap: CGFloat = 16", "static let titleGap: CGFloat = 2"),
    # The header.
    "M23 the header over the Mac's column only": ("arrangement == .twoColumns ? (mac.minX, device.maxX - mac.minX) : (mac.minX, mac.width)",
                                                   "(mac.minX, mac.width)"),
    "M24 the header's words across both columns": ("arrangement == .twoColumns ? max(0, mac.width - 2 * Self.headerInset) : nil",
                                                    "arrangement == .twoColumns ? max(0, device.maxX - mac.minX) : nil"),
    "M25 the header's words without its insets": ("arrangement == .twoColumns ? max(0, mac.width - 2 * Self.headerInset) : nil",
                                                   "arrangement == .twoColumns ? mac.width : nil"),
    # The bottom.
    "M26 the home indicator forgotten": ("self.bottom = max(0, bottomInset)", "self.bottom = 0"),
    "M32 Disconnect in the home indicator's room": ("var footBottom: CGFloat { max(bottom, SettingsPane.footGap) }",
                                                     "var footBottom: CGFloat { SettingsPane.footGap }"),
    "M34 Disconnect at the very foot without a home indicator": ("static let footGap: CGFloat = 16", "static let footGap: CGFloat = 0"),
    # iOS's own scroll edge effect off every edge of both scroll views, on every screen (2026-11-24: left on, it blurred
    # all but the last rows of the 13-inch iPad's sideways harness photos): left on, or off only where the photo showed
    # it, must fail the check.
    "M49 the system's edge effect left on": ("var systemEdgeEffectHidden: SettingsPane.Edges { .all }",
                                             "var systemEdgeEffectHidden: SettingsPane.Edges { [] }"),
    "M50 the system's edge effect off at the top alone": ("var systemEdgeEffectHidden: SettingsPane.Edges { .all }",
                                                          "var systemEdgeEffectHidden: SettingsPane.Edges { .top }"),
    "M51 the system's edge effect off on screens held sideways alone": (
        "var systemEdgeEffectHidden: SettingsPane.Edges { .all }",
        "var systemEdgeEffectHidden: SettingsPane.Edges { size.width > size.height ? .all : [] }"),
    "M52 the system's edge effect off in one column alone, not around the fold": (
        "var systemEdgeEffectHidden: SettingsPane.Edges { .all }",
        "var systemEdgeEffectHidden: SettingsPane.Edges { arrangement == .oneColumn ? .all : [] }"),
    "M53 every edge without the sides": ("static let all: Edges = [.top, .leading, .bottom, .trailing]",
                                         "static let all: Edges = [.top, .bottom]"),
    # The card a tapped badge opens.
    "M54 a card on the other page of the fold": ("let page = there ? lower : page(macScroll), column = there ? device : mac",
                                                 "let page = page(macScroll), column = mac"),
    "M55 a card past the column's end": ("let x = min(max(badge.minX - 12, column.minX), column.maxX - room.width)", "let x = max(badge.minX - 12, column.minX)"),
    "M56 a card before the column's start": ("let x = min(max(badge.minX - 12, column.minX), column.maxX - room.width)", "let x = min(badge.minX - 12, column.maxX - room.width)"),
    "M57 a card always under its badge": ("y: under + tall <= end ? under : over >= top ? over : end - tall", "y: under"),
    "M58 a card over the page's top": ("under : over >= top ? over : end - tall", "under : over"),
    "M59 a card taller than its page": ("let tall = min(height(room), room.height)", "let tall = height(room)"),
    "M60 a card on the home indicator": ("? SettingsPane.noteGap : max(bottom, SettingsPane.noteGap)))", "? SettingsPane.noteGap : SettingsPane.noteGap))"),
    "M61 a card wider than its column": ("width: min(SettingsPane.noteWidest, column.width)", "width: SettingsPane.noteWidest"),
    "M62 a card never over its badge": ("under : over >= top ? over : end - tall", "under : end - tall"),
    # Closing.
    "M27 the overlay puts the keyboard back":("var backToStream: Bool { self == .done || self == .harness }",
                                               "var backToStream: Bool { self == .done || self == .harness || self == .overlay }"),
    "M28 the harness's close keeps it down": ("var backToStream: Bool { self == .done || self == .harness }", "var backToStream: Bool { self == .done }"),
    "M29 the tour under the closing pane": ("var waitsForClose: Bool { self == .tour || self == .fullScreen }", "var waitsForClose: Bool { self == .fullScreen }"),
    "M30 the overlay waits": ("var waitsForClose: Bool { self == .tour || self == .fullScreen }",
                              "var waitsForClose: Bool { self == .tour || self == .fullScreen || self == .overlay }"),
    "M31 a slower close": ("static let closeSeconds: Double = 0.25", "static let closeSeconds: Double = 0.4"),
    "M32 its top left at the screen's foot": ("{ max(0, height) + max(0, topInset) }", "{ max(0, height) }"),
    "M33 the card over the fold": ("            if band != nil { return .page }\n", ""),
    "M33a the card on one of two pages without a fold": ("            if band != nil { return .page }\n", "            if arrangement != .oneColumn { return .page }\n"),
    "M33b the card over the laptop pose's fold": ("belowFold(fold) == nil ? cardPlace : .page", "cardPlace"),
    "M33c the card's page from the screen's top": ("return CGRect(x: 0, y: across.maxY, width: size.width", "return CGRect(x: 0, y: 0, width: size.width"),
    "M33d a page below a fold by the screen's foot": ("size.height - across.maxY - bottom >= SettingsPane.minCardPage", "true"),
    "M33e a page below a fold by the screen's top": ("across.minY >= SettingsPane.minCardPage", "true"),
    "M34 the card in the middle of a low screen": ("size.width >= SettingsPane.cardCentres && size.height >= SettingsPane.cardCentres", "size.width >= SettingsPane.cardCentres"),
    "M35 the card in the middle of a narrow screen": ("size.width >= SettingsPane.cardCentres && size.height >= SettingsPane.cardCentres", "size.height >= SettingsPane.cardCentres"),
    "M36 a card as wide as the screen": ("min(SettingsPane.maxCard, cardPlace == .page", "max(0, cardPlace == .page"),
    "M37 a page's card as wide as the screen": ("cardPlace == .page ? device.width :", "false ? device.width :"),
    "M38 thrown and not closed": ("drawn > 0 && (drawn > 90 || heading > 220)", "drawn > 90"),
    "M39 closed by a finger drawing up": ("drawn > 0 && (drawn > 90 || heading > 220)", "drawn > 90 || heading > 220"),
}
caught = 0
for name, (old, new) in MUTANTS.items():
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    path = os.path.join(OUT, "mutant.swift")
    open(path, "w").write(orig.replace(old, new))
    b = subprocess.run(["swiftc", "-O", path, DUO, os.path.join(SP, "main.swift"), "-o", os.path.join(OUT, "mutant")],
                       capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    r = subprocess.run([os.path.join(OUT, "mutant")], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    ok = r.returncode != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {[f[:110] for f in failed[:2]]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
