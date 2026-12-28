"""Mutants of VirtualDesktopApps.swift (Sources/SillHost) and of Open Apps on the Virtual Desktop's words in
VirtualDesktopWords.swift (Sources/StreamProtocol): each changes one of them in one place, is compiled with the check
(main.swift; DesktopWindowLedger.swift and WindowRestore.swift too, unmutated) and must make it fail. A mutant that does
not compile is not counted as caught.
usage: mutants.py [U1 T16 …]   (only those, by their first word)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "vd-apps")
os.makedirs(OUT, exist_ok=True)
FILES = {"apps": os.path.join(ROOT, "Sources/SillHost/VirtualDesktopApps.swift"),
         "words": os.path.join(ROOT, "Sources/StreamProtocol/VirtualDesktopWords.swift"),
         "ledger": os.path.join(ROOT, "Sources/SillHost/DesktopWindowLedger.swift"),     # compiled, never mutated
         "restore": os.path.join(ROOT, "Sources/SillHost/WindowRestore.swift")}         # compiled, never mutated
MUTANTS = [
    # Where a launch goes
    ("A1 the switch not asked", "apps", "        appsOn && shown && exists ? .virtualDesktop : .pick", "        shown && exists ? .virtualDesktop : .pick"),
    ("A2 the stream not asked", "apps", "        appsOn && shown && exists ? .virtualDesktop : .pick", "        appsOn && exists ? .virtualDesktop : .pick"),
    ("A3 its display not asked", "apps", "        appsOn && shown && exists ? .virtualDesktop : .pick", "        appsOn && shown ? .virtualDesktop : .pick"),
    ("A4 either way", "apps", "        appsOn && shown && exists ? .virtualDesktop : .pick", "        appsOn || shown && exists ? .virtualDesktop : .pick"),
    # Which window
    ("C1 one there already not looked for", "apps",
     "        if let w = standard.first(where: { DesktopWindowLedger.isOn($0.frame, vd, among: screens) }) { return .there(w.id) }\n", ""),
    ("C2 one there already, any window", "apps",
     "        if let w = standard.first(where: { DesktopWindowLedger.isOn($0.frame, vd, among: screens) }) { return .there(w.id) }",
     "        if let w = windows.first(where: { DesktopWindowLedger.isOn($0.frame, vd, among: screens) }) { return .there(w.id) }"),
    ("C3 the last there, not the frontmost", "apps",
     "        if let w = standard.first(where: { DesktopWindowLedger.isOn($0.frame, vd, among: screens) }) { return .there(w.id) }",
     "        if let w = standard.last(where: { DesktopWindowLedger.isOn($0.frame, vd, among: screens) }) { return .there(w.id) }"),
    ("C4 a panel taken", "apps", "        let standard = windows.filter(\\.standard)\n", "        let standard = windows\n"),
    ("C5 a window in full screen moved", "apps", "        let movable = standard.filter { !$0.fullScreen }\n", "        let movable = standard\n"),
    ("C6 the frontmost before the main window", "apps", "        if let w = movable.first(where: \\.main) ?? movable.first { return .move(w.id) }",
     "        if let w = movable.first { return .move(w.id) }"),
    ("C7 the backmost when none is main", "apps", "        if let w = movable.first(where: \\.main) ?? movable.first { return .move(w.id) }",
     "        if let w = movable.first(where: \\.main) ?? movable.last { return .move(w.id) }"),
    ("C8 only in full screen: none", "apps", "        if let w = standard.first(where: \\.main) ?? standard.first { return .fullScreen(w.id) }\n", ""),
    ("C9 only in full screen: the frontmost, not the main", "apps",
     "        if let w = standard.first(where: \\.main) ?? standard.first { return .fullScreen(w.id) }",
     "        if let w = standard.first { return .fullScreen(w.id) }"),
    # Where it goes
    ("P1 never made to fit", "apps", "        return CGRect(x: spot.minX, y: spot.minY, width: min(frame.width, to.width.rounded(.down)),\n                      height: min(frame.height, to.height.rounded(.down)))",
     "        return CGRect(x: spot.minX, y: spot.minY, width: frame.width, height: frame.height)"),
    ("P2 the width made to fit by the height", "apps", "width: min(frame.width, to.width.rounded(.down)),", "width: min(frame.width, to.height.rounded(.down)),"),
    ("P3 the height never made to fit", "apps", "                      height: min(frame.height, to.height.rounded(.down)))", "                      height: frame.height)"),
    ("P4 a fit of fractions", "apps", "width: min(frame.width, to.width.rounded(.down)),", "width: min(frame.width, to.width),"),
    ("P5 always at the area's corner", "apps", "        return CGRect(x: spot.minX, y: spot.minY, width:", "        return CGRect(x: to.minX, y: to.minY, width:"),
    ("P6 centred, not its share", "apps", "        return CGRect(x: spot.minX, y: spot.minY, width:",
     "        return CGRect(x: (to.midX - min(frame.width, to.width) / 2).rounded(), y: spot.minY, width:"),
    ("P7 fitted at the area's size itself", "apps", "        frame.width > area.width.rounded(.down) || frame.height", "        frame.width >= area.width.rounded(.down) || frame.height"),
    ("P8 fitted by the width alone", "apps", "        frame.width > area.width.rounded(.down) || frame.height > area.height.rounded(.down)",
     "        frame.width > area.width.rounded(.down)"),
    # The way over
    ("B1 not judged by where it is", "apps", "        guard let took = a.frame(w), DesktopWindowLedger.isOn(took, vd, among: screens) else { return .refused }",
     "        guard let took = a.frame(w) else { return .refused }"),
    ("B2 judged by the put alone", "apps", "        _ = a.put(w, at: placed(frame, from: from, to: area))\n        guard let took = a.frame(w), DesktopWindowLedger.isOn(took, vd, among: screens) else { return .refused }",
     "        guard a.put(w, at: placed(frame, from: from, to: area)), let took = a.frame(w) else { return .refused }"),
    ("B3 its home never kept", "apps", "        homes.brought(id, from: frame)\n        return .moved(took)", "        return .moved(took)"),
    ("B4 its home where it went", "apps", "        homes.brought(id, from: frame)\n        return .moved(took)", "        homes.brought(id, from: took)\n        return .moved(took)"),
    ("B5 placed from its own frame, not its display's area", "apps",
     "        let from = a.visibleArea(around: frame).flatMap { $0.intersects(frame) ? $0 : nil } ?? frame",
     "        let from = frame"),
    ("B6 a closed one refused", "apps", "        guard let frame = a.frame(w) else { return .gone }\n        let from", "        guard let frame = a.frame(w) else { return .refused }\n        let from"),
    # And back
    ("H1 home never overwritten", "apps", "        mutating func brought(_ id: CGWindowID, from frame: CGRect) { frames[id] = frame }",
     "        mutating func brought(_ id: CGWindowID, from frame: CGRect) { if frames[id] == nil { frames[id] = frame } }"),
    ("H2 never forgotten", "apps", "        mutating func keep(_ ids: Set<CGWindowID>) { frames = frames.filter { ids.contains($0.key) } }",
     "        mutating func keep(_ ids: Set<CGWindowID>) { }"),
    ("H3 keep forgets all", "apps", "        mutating func keep(_ ids: Set<CGWindowID>) { frames = frames.filter { ids.contains($0.key) } }",
     "        mutating func keep(_ ids: Set<CGWindowID>) { frames = [:] }"),
    ("G1 full screen not left", "apps",
     "        if a.isFullScreen(w), !a.leaveFullScreen(w) { return .fullScreen }\n        guard let frame = a.frame(w) else { return .gone }\n        let done",
     "        guard let frame = a.frame(w) else { return .gone }\n        let done"),
    ("G2 its frame read before full screen is left", "apps",
     "        if a.isFullScreen(w), !a.leaveFullScreen(w) { return .fullScreen }\n        guard let frame = a.frame(w) else { return .gone }\n        let done",
     "        guard let frame = a.frame(w) else { return .gone }\n        if a.isFullScreen(w), !a.leaveFullScreen(w) { return .fullScreen }\n        let done"),
    ("G3 one that cannot be resized refused", "apps",
     "        guard done || took.map({ WindowRestore.same($0.origin, home.origin) }) == true else { return .refused }",
     "        guard done else { return .refused }"),
    ("G4 a refusal taken as gone home", "apps",
     "        guard done || took.map({ WindowRestore.same($0.origin, home.origin) }) == true else { return .refused }\n", ""),
    ("G5 not kept in the book", "apps",
     "        book.movedOut(id, handle: w, entry: DesktopWindowLedger.Entry(was: frame, area: area, put: took ?? home, fullScreen: full))\n", ""),
    ("G6 the book told it went where it was asked", "apps",
     "DesktopWindowLedger.Entry(was: frame, area: area, put: took ?? home, fullScreen: full))", "DesktopWindowLedger.Entry(was: frame, area: area, put: home, fullScreen: full))"),
    ("G7 its place there not kept", "apps",
     "DesktopWindowLedger.Entry(was: frame, area: area, put: took ?? home, fullScreen: full))", "DesktopWindowLedger.Entry(was: home, area: area, put: took ?? home, fullScreen: full))"),
    ("G8 full screen there forgotten", "apps", "put: took ?? home, fullScreen: full))", "put: took ?? home))"),
    ("G9 only what is in full screen as it is moved", "apps", "        let full = wasFull || a.isFullScreen(w)\n", "        let full = a.isFullScreen(w)\n"),
    ("G10 those left there not told", "apps", "on: &a, into: &book, full: full)", "on: &a, into: &book)"),
    ("M1 homes kept whole", "apps", "        homes.keep(Set(windows.map { $0.id }))\n", ""),
    ("M2 every window to the main display", "apps", "            guard let frame = homes.home(id) else { rest.append((id, w)); continue }",
     "            guard let frame = homes.home(id), false else { rest.append((id, w)); continue }"),
    ("M3 a brought one twice", "apps", "            if case .moved = goHome(id, w, home: frame, area: area, on: &a, into: &book, wasFull: full.contains(id)) { home += 1 }",
     "            if case .moved = goHome(id, w, home: frame, area: area, on: &a, into: &book, wasFull: full.contains(id)) { home += 1 }\n            rest.append((id, w))"),
    ("M4 home counted unmoved", "apps", "            if case .moved = goHome(id, w, home: frame, area: area, on: &a, into: &book, wasFull: full.contains(id)) { home += 1 }",
     "            _ = goHome(id, w, home: frame, area: area, on: &a, into: &book, wasFull: full.contains(id)); home += 1"),
    ("M5 the count of all, not the rest", "apps", "        return (n.moved, n.of, home)", "        return (n.moved + home, n.of + home, home)"),
    ("U1 the one in full screen twice", "apps", "        full + then.filter { t in !full.contains { $0.id == t.id } }", "        full + then"),
    ("U2 the one in full screen lost", "apps", "        full + then.filter { t in !full.contains { $0.id == t.id } }", "        then"),
    ("U3 those under it lost", "apps", "        full + then.filter { t in !full.contains { $0.id == t.id } }", "        full"),
    # The wait
    ("W1 the wait ends a moment late", "apps", "            let out = asked.filter { now - $0.value.at >= seconds }.keys.sorted()",
     "            let out = asked.filter { now - $0.value.at > seconds }.keys.sorted()"),
    ("W2 the wait's ends in no order", "apps", "            let out = asked.filter { now - $0.value.at >= seconds }.keys.sorted()",
     "            let out = asked.filter { now - $0.value.at >= seconds }.keys.sorted(by: >)"),
    ("W3 an ended wait kept", "apps", "            for b in out { asked[b] = nil }\n", ""),
    ("W4 took nothing", "apps", "        mutating func took(_ bundleID: String) { asked[bundleID] = nil }", "        mutating func took(_ bundleID: String) { }"),
    ("W5 never cleared", "apps", "            defer { asked = [:] }\n", ""),
    ("W6 a minute", "apps", "        static let seconds: Double = 30\n", "        static let seconds: Double = 60\n"),
    ("W7 its device not kept", "apps", "asked[bundleID] = Ask(at: now, device: device)", "asked[bundleID] = Ask(at: now, device: \"\")"),
    # The lines
    ("L1 the opening line without its device", "apps", "opening \\(app) there for \\(device); its first", "opening \\(app) there; its first"),
    ("L2 fitted never said", "apps", "            + (fitted ? \", made to fit.\" : \".\")", "            + \".\""),
    ("L3 the picked line's reason dropped", "apps", "stays where it is (\\(why.words)); picked it as before.", "stays where it is; picked it as before."),
    ("L4 the wait's seconds unrounded", "apps", "within \\(Int(seconds.rounded())) s;", "within \\(seconds) s;"),
    ("L5 a home line for none", "apps", "        guard n > 0 else { return nil }\n", ""),
    ("L6 one window said as many", "apps", "        return n == 1 ? \"Virtual Desktop: 1 window", "        return n == 0 ? \"Virtual Desktop: 1 window"),
    ("L7 no Accessibility said as refused", "apps", "            case .noAccessibility: return \"Sill needs Accessibility to move windows\"",
     "            case .noAccessibility: return \"Accessibility did not move it there\""),
    # TEST ONLY: the said apps
    ("T1 any wait taken", "apps", "                    guard let s = Double(entry.dropFirst(5)), s.isFinite, s >= 1, s <= 120 else { return nil }",
     "                    guard let s = Double(entry.dropFirst(5)) else { return nil }"),
    ("T2 a name of any characters", "apps", "                guard f.count >= 3, !f[0].isEmpty, f[0].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),",
     "                guard f.count >= 3, !f[0].isEmpty,"),
    ("T3 a name twice", "apps", "                      t.app(bundleID(f[0])) == nil else { return nil }", "                      true else { return nil }"),
    ("T4 never with more after it", "apps", "                case (\"closed\", 3) where f[2] == \"never\":", "                case (\"closed\", _) where f[2] == \"never\":"),
    ("T5 any seconds", "apps", "guard let r = rect(f[2]), let s = Double(f[3]), s.isFinite, s >= 0, s <= 60,",
     "guard let r = rect(f[2]), let s = Double(f[3]),"),
    ("T6 refuses never said", "apps", "                        case \"refuses\": app.refuses = true", "                        case \"refuses\": break"),
    ("T7 a word not known taken", "apps", "                        case \"fixed\": app.fixed = true\n                        default: return nil",
     "                        case \"fixed\": app.fixed = true\n                        default: break"),
    ("T16 fixed never said", "apps", "                        case \"fixed\": app.fixed = true", "                        case \"fixed\": break"),
    ("T17 any word after a closed app's seconds", "apps", ", f.count == 4 || f[4] == \"fixed\" else { return nil }", " else { return nil }"),
    ("T18 one without a window as one not running", "apps", "; app.bare = f[1] == \"bare\"", ""),
    ("T19 one of one size sized", "apps", "            frames[w] = fixed.contains(w) ? CGRect(origin: frame.origin, size: old.size) : frame", "            frames[w] = frame"),
    ("T20 no full screen never said", "apps", "                        case \"nofull\": app.noFullScreen = true", "                        case \"nofull\": break"),
    ("T21 stays never said", "apps", "            if a.stays { stays.insert(a.id) }\n", ""),
    ("T8 no app at all taken", "apps", "            guard !t.apps.isEmpty else { return nil }\n", ""),
    ("T9 the open ones not on screen", "apps", "            for a in t.apps where a.open { t.mac.show(a) }\n", ""),
    ("T10 a frame of no size taken", "apps", "guard wh.count == 2, xy.count == 2, wh[0] > 0, wh[1] > 0,", "guard wh.count == 2, xy.count == 2,"),
    ("T11 taken on any host", "apps", "            guard testHost, on else {", "            guard on else {"),
    ("T12 no menu bar", "apps", "            return CGRect(x: d.minX, y: d.minY + Self.menuBar, width: d.width, height: max(0, d.height - Self.menuBar))",
     "            return d"),
    ("T13 a refusing window moved", "apps", "            if refuses.contains(w) { return false }\n", ""),
    ("T14 full screen never left", "apps", "            fullScreen.remove(w)\n            return true", "            return true"),
    ("T15 a closed app's window never appears", "apps", "            guard let a = app(bundleID), a.frame != nil else { return false }\n            mac.show(a)",
     "            guard let a = app(bundleID), a.frame != nil else { return false }"),
    # The words
    ("L9 looked away said as gone", "apps", "\"Virtual Desktop: no device looks at it any more; \\(app)'s window", "\"Virtual Desktop: it went before \\(app)'s window"),
    ("V1 the device's row without its name", "words", 'String(localized: "Open Apps on the Virtual Desktop")', 'String(localized: "Open Apps There")'),
    # V2 and V4 (the Mac's switch and its footnote) went with the Mac's row on 2026-12-15 (Bring Windows to the Desktop).
    ("V3 the footnotes swapped", "words", '        on ? String(localized: "An app you open from the Apps list while', '        !on ? String(localized: "An app you open from the Apps list while'),
]
if sys.argv[1:]: MUTANTS = [m for m in MUTANTS if m[0].split()[0] in sys.argv[1:]]   # only those, by their first word
caught = 0
for name, key, old, new in MUTANTS:
    src = open(FILES[key]).read()
    n = src.count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    paths = []
    for k, f in FILES.items():
        text = src.replace(old, new) if k == key else open(f).read()
        p = os.path.join(OUT, "mutant-" + os.path.basename(f))
        open(p, "w").write(text)
        paths.append(p)
    b = subprocess.run(["swiftc", "-O", "-package-name", "sill", *paths, os.path.join(SP, "main.swift"), "-o", os.path.join(OUT, "mutant")],
                       capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    r = subprocess.run([os.path.join(OUT, "mutant")], capture_output=True, text=True, timeout=300)
    failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    ok = r.returncode != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {[f[:110] for f in failed[:2]]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
