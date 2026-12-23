"""Mutants of DesktopPick.swift (Sources/StreamProtocol) and DesktopBring.swift (Sources/SillHost): each changes one of them
in one place, is compiled with the check (main.swift; VirtualDesktopApps.swift, DesktopWindowLedger.swift and
WindowRestore.swift too, unmutated) and must make it fail. A mutant that does not compile is not counted as caught.
usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "desktop-pick")
os.makedirs(OUT, exist_ok=True)
FILES = {"pick": os.path.join(ROOT, "Sources/StreamProtocol/DesktopPick.swift"),
         "bring": os.path.join(ROOT, "Sources/SillHost/DesktopBring.swift"),
         "apps": os.path.join(ROOT, "Sources/SillHost/VirtualDesktopApps.swift"),        # compiled, never mutated
         "ledger": os.path.join(ROOT, "Sources/SillHost/DesktopWindowLedger.swift"),     # compiled, never mutated
         "restore": os.path.join(ROOT, "Sources/SillHost/WindowRestore.swift")}         # compiled, never mutated
MUTANTS = [
    # The device
    ("D1 off by default", "pick", "    public static let defaultOn = true\n", "    public static let defaultOn = false\n"),
    ("D2 Fill off by default", "pick", "    public static let fillDefaultOn = true\n", "    public static let fillDefaultOn = false\n"),
    ("D3 any host offered", "pick", "    public static func offered(host: Int?) -> Bool { (host ?? 0) >= generation }",
     "    public static func offered(host: Int?) -> Bool { true }"),
    ("D4 a host saying 0 offered", "pick", "{ (host ?? 0) >= generation }", "{ (host ?? 1) >= generation }"),
    ("D5 brings without the host", "pick", "    public static func brings(on: Bool, host: Int?) -> Bool { on && offered(host: host) }",
     "    public static func brings(on: Bool, host: Int?) -> Bool { on }"),
    ("D6 brings with the switch off", "pick", "{ on && offered(host: host) }", "{ offered(host: host) }"),
    ("D7 the old way with a new Mac too", "pick", "        !offered(host: host) && opensAppsOnVirtualDesktop", "        opensAppsOnVirtualDesktop"),
    ("D8 the old way never", "pick", "        !offered(host: host) && opensAppsOnVirtualDesktop", "        false"),
    ("D9 seeded again", "pick", "        guard !seeded, let macApps else { return nil }", "        guard let macApps else { return nil }"),
    ("D10 seeded on whatever the Mac said", "pick", "        return macApps\n", "        return true\n"),
    ("D11 the keys shared", "pick", "    public static let fillKey = \"bringWindowsFill\"", "    public static let fillKey = \"bringWindowsToDesktop\""),
    # The words
    ("W1 the row's name", "pick", "    public static let row = \"Bring Windows to the Desktop\"", "    public static let row = \"Bring Windows Here\""),
    ("W2 the footnotes swapped", "pick", "        return fill ? \"A window", "        return !fill ? \"A window"),
    ("W3 off's footnote without the way on", "pick", " Turn this on to bring it to the Desktop you’re showing instead.\"", "\""),
    ("W4 an older Mac's line without its name", "pick", "on \\(mac.isEmpty ? \"the Mac\" : mac).\"", "on the Mac.\""),
    ("W5 the Mac's footnote without the way back", "pick", " One brought to the Virtual Desktop goes back where it was when the Virtual Desktop goes.\"", "\""),
    # How often a waited app is looked at
    ("K6 the app asked without a window", "bring", "        list.contains { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && (", "        list.isEmpty || list.contains { ("),
    ("K7 a menu bar item counts", "bring", " && ($0[kCGWindowLayer as String] as? Int) == 0\n", "\n"),
    ("K8 an unseen window counts", "bring", "\n            && ($0[kCGWindowAlpha as String] as? Double ?? 1) > 0 }", " }"),
    ("K9 a look a second long", "bring", "    static let lookTimeout = 0.2\n", "    static let lookTimeout = 1.0\n"),
    ("K10 a slow app asked as often", "bring", "min(1, max(lookEvery, 4 * took))", "lookEvery"),
    ("K11 a slow app all but forgotten", "bring", "min(1, max(lookEvery, 4 * took))", "max(lookEvery, 40 * took)"),
    ("K1 the catalog's 2 s again", "bring", "    static let lookEvery = 0.1\n", "    static let lookEvery = 2.0\n"),
    ("K2 looked at after it was brought", "bring", "        fill != nil && waited && elapsed >= 0 && elapsed < wait", "        waited && elapsed >= 0 && elapsed < wait"),
    ("K3 looked at when no longer waited for", "bring", "        fill != nil && waited && elapsed >= 0 && elapsed < wait", "        fill != nil && elapsed >= 0 && elapsed < wait"),
    ("K4 looked at past the wait", "bring", "        fill != nil && waited && elapsed >= 0 && elapsed < wait", "        fill != nil && waited && elapsed >= 0"),
    ("K5 a clock gone back", "bring", "        fill != nil && waited && elapsed >= 0 && elapsed < wait", "        fill != nil && waited && elapsed < wait"),
    # When a launch is a plain pick
    ("L1 a device with the switch routed the old way", "bring", "        knows ? .pick : VirtualDesktopApps.route(", "        VirtualDesktopApps.route("),
    ("L2 every launch a plain pick", "bring", "        knows ? .pick : VirtualDesktopApps.route(appsOn: appsOn, shown: shown, exists: exists)", "        .pick"),
    # Which Desktop
    ("T1 the Virtual Desktop before it is made", "bring", "            guard let vd = virtualDesktop, !vd.isEmpty else { return nil }",
     "            guard let vd = virtualDesktop ?? stop, !vd.isEmpty else { return nil }"),
    ("T2 the Virtual Desktop keeps no home", "bring", "name: \"the Virtual Desktop\", virtual: true)", "name: \"the Virtual Desktop\", virtual: false)"),
    ("T3 a stop of no size taken", "bring", "        if let stop, !stop.isEmpty { return", "        if let stop { return"),
    ("T4 the stop not asked", "bring", "        if let stop, !stop.isEmpty { return Target(", "        if false, let stop, !stop.isEmpty { return Target("),
    ("T5 an empty name kept", "bring", "stopName.flatMap { $0.isEmpty ? nil : $0 } ?? \"the main display\"", "stopName ?? \"the main display\""),
    # Which window
    ("C1 a thumbnail's window: the app's choice", "bring", "        guard let id else {\n", "        guard let id, false else {\n"),
    ("C2 a panel moved", "bring", "        if !w.standard { return .cannotMove(id) }\n", ""),
    ("C3 full screen moved", "bring", "        if w.fullScreen { return .fullScreen(id) }\n", ""),
    ("C4 full screen before cannot move", "bring", "        if !w.standard { return .cannotMove(id) }\n        if w.fullScreen { return .fullScreen(id) }",
     "        if w.fullScreen { return .fullScreen(id) }\n        if !w.standard { return .cannotMove(id) }"),
    ("C5 there never", "bring", "        return DesktopWindowLedger.isOn(w.frame, target, among: screens) ? .there(id) : .move(id)", "        return .move(id)"),
    ("C6 an app's there as moved", "bring", "            case .there(let w): return .there(w)", "            case .there(let w): return .move(w)"),
    ("C7 an app in full screen: none", "bring", "            case .fullScreen(let w): return .fullScreen(w)", "            case .fullScreen: return .none"),
    ("C8 a window gone taken as moved", "bring", "        guard let w = windows.first(where: { $0.id == id }) else { return .none }",
     "        guard let w = windows.first(where: { $0.id == id }) else { return .move(id) }"),
    # The frames
    ("F1 filled past the area's edge", "bring", "        let x = area.minX.rounded(.up), y = area.minY.rounded(.up)", "        let x = area.minX.rounded(.down), y = area.minY.rounded(.down)"),
    ("F2 a negative side", "bring", "width: max(0, area.maxX.rounded(.down) - x)", "width: area.maxX.rounded(.down) - x"),
    ("F3 filled by the width twice", "bring", "height: max(0, area.maxY.rounded(.down) - y))", "height: max(0, area.maxX.rounded(.down) - y))"),
    ("C9 centred off the area's left", "bring", "        let x = max(area.minX.rounded(.up), (area.midX - size.width / 2).rounded())",
     "        let x = (area.midX - size.width / 2).rounded()"),
    ("C10 centred by the height off its top", "bring", "        let y = max(area.minY.rounded(.up), (area.midY - size.height / 2).rounded())",
     "        let y = (area.midY - size.height / 2).rounded()"),
    ("C11 centred in fractions", "bring", "(area.midX - size.width / 2).rounded())", "(area.midX - size.width / 2))"),
    ("S1 never filled", "bring", "        if fill { return filled(area) }\n", ""),
    ("S2 there already moved to its share", "bring", "        return there ? frame : VirtualDesktopApps.placed(frame, from: from, to: area)",
     "        return VirtualDesktopApps.placed(frame, from: from, to: area)"),
    ("S3 moved without its share", "bring", "        return there ? frame : VirtualDesktopApps.placed(frame, from: from, to: area)", "        return there ? frame : area"),
    ("S4 a size two points off the same", "bring", "abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1", "abs(a.width - b.width) <= 2 && abs(a.height - b.height) <= 2"),
    ("S5 the same size by the width alone", "bring", "abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1", "abs(a.width - b.width) <= 1"),
    # The way there
    ("B1 not judged by where it is", "bring", "        guard var took = a.frame(w), DesktopWindowLedger.isOn(took, target, among: screens) else { return .refused }",
     "        guard var took = a.frame(w) else { return .refused }"),
    ("B2 never centred", "bring", "        if fill, !sameSize(took.size, want.size) {", "        if false, fill, !sameSize(took.size, want.size) {"),
    ("B3 centred without fill", "bring", "        if fill, !sameSize(took.size, want.size) {", "        if !sameSize(took.size, want.size) {"),
    ("B4 centred, never read back", "bring", "                took = a.frame(w) ?? took\n", ""),
    ("B5 a home kept off the Virtual Desktop", "bring", "        if keepsHome { homes.brought(id, from: frame) }", "        homes.brought(id, from: frame)"),
    ("B6 no home kept", "bring", "        if keepsHome { homes.brought(id, from: frame) }\n", ""),
    ("B7 a home kept where it went", "bring", "        if keepsHome { homes.brought(id, from: frame) }", "        if keepsHome, let now = a.frame(w) { homes.brought(id, from: now) }"),
    ("B8 there already said moved", "bring", "        if there { return .stayed(took) }\n", ""),
    ("B9 its own placement from its frame", "bring",
     "        let from = a.visibleArea(around: frame).flatMap { $0.intersects(frame) ? $0 : nil } ?? frame\n        let want",
     "        let from = frame\n        let want"),
    ("B10 a home kept for one there already", "bring", "        if there { return .stayed(took) }\n        if keepsHome",
     "        if keepsHome, there { homes.brought(id, from: frame) }\n        if there { return .stayed(took) }\n        if keepsHome"),
    ("B11 put when nothing changes", "bring", "        if want != frame { _ = a.put(w, at: want) }", "        _ = a.put(w, at: want)"),
    # The lines
    ("N1 filling said as fitted", "bring", "(filled ? \", filling it.\" : fitted ? \", made to fit.\" : \".\")", "(fitted ? \", made to fit.\" : filled ? \", filling it.\" : \".\")"),
    ("N2 the there line never filling", "bring", "for \\(device)\" + (filled ? \", filling it.\" : \".\")", "for \\(device).\""),
    ("N3 full screen in other words", "bring", "            case .fullScreen: return \"it is in full screen on this Mac\"",
     "            case .fullScreen: return \"Accessibility did not move it there\""),
    ("N4 the wait's seconds unrounded", "bring", "within \\(Int(seconds.rounded())) s;", "within \\(seconds) s;"),
    # The said apps
    ("X1 said: the window not looked up", "bring", "        guard let a = window.flatMap({ self.app(window: $0) }) ?? bundleID.flatMap({ self.app($0) }) else { return nil }",
     "        guard let a = bundleID.flatMap({ self.app($0) }) else { return nil }"),
    ("X2 said: refused not by itself", "bring", "            case .refused, .gone:\n                return (DesktopBring.byItselfLine(app: a.name, why: .refused, device: device) + saidPick, id)",
     "            case .refused, .gone:\n                return (DesktopBring.byItselfLine(app: a.name, why: .refused, device: device) + saidPick, nil)"),
    ("X3 said: never filling", "bring", "screens: screens, fill: fill, keepsHome: target.virtual,", "screens: screens, fill: false, keepsHome: target.virtual,"),
    ("X4 said: the Virtual Desktop keeps no home", "bring", "fill: fill, keepsHome: target.virtual,", "fill: fill, keepsHome: false,"),
]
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
