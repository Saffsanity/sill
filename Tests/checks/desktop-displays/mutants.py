"""Mutants of DesktopDisplays.swift (Sources/StreamProtocol): each changes it in one place, is compiled with the
check (main.swift) and must make it fail. A mutant that does not compile is not counted as caught.
usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "desktop-displays")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/StreamProtocol/DesktopDisplays.swift")
orig = open(SRC).read()
SHOWN_FILTER = "        let shown = displays.filter { $0.role == .screen && $0.online }\n"
ROLE_MADE = "        if madeByStage && (vendor == noMonitor || vendor == 0) { return .stage }\n"
ROLE_STAGE = "        if vendor == sillVendor && product == stageProduct { return .stage }\n"
ROLE_DESKTOP = "        if vendor == sillVendor && product == desktopProduct { return .sillDesktop }\n"
ROLE_STANDIN = "        if vendor == 0x756e6b6e && product == 0x76697274 { return .standIn }   // 'unkn', 'virt'\n"
MIRROR = "            return primary.mirrors == d.id\n"
SORT = "        let sorted = stops.sorted { ($0.frame.minX, $0.frame.minY, $0.id) < ($1.frame.minX, $1.frame.minY, $1.id) }\n"
TURN = "        let screens = mainStop.map { Array(sorted[$0...] + sorted[..<$0]) } ?? sorted\n"
MAIN_MIRROR = "            ?? displays.first { $0.id == main }?.mirrors.flatMap { m in sorted.firstIndex { $0.id == m } }\n"
CHOSEN = "        if !mainOnly, let chosen, let d = candidates.first(where: { $0.uuid == chosen }) { return d }\n"
RESOLVE_FIRST = "        return candidates.first\n    }\n\n    /// The stop whose display"
KEEP = "        return now >= leftAt && now - leftAt < choiceGrace\n"
FEW = "        guard candidates.count > 1 else { return nil }\n"
AT = "        guard let i = candidates.firstIndex(where: { $0.id == current }) else { return candidates[0] }\n"
STEP = "        return candidates[(i + 1) % candidates.count]\n"
RATE = "        return min(wanted, max(24, Int(hz.rounded())))\n"
RATE_GUARD = "        guard let hz = refreshHz, hz > 0, hz < 1000 else { return wanted }    // NaN is not > 0\n"
DOTS = "        let dots = desktopStreams && count <= maxDots ? count : 0\n"
COUNTER = "                      counter: desktopStreams && count > maxDots ? \"\\(at)/\\(count)\" : nil,\n"
HINT = '                      accessibilityHint: returns ? returnsHint : desktopStreams ? String(localized: "Shows the next display.") : String(localized: "Shows the Mac’s desktop."),\n'
VALUE = "        return name.isEmpty ? String(localized: \"Display \\(n) of \\(count)\") : String(localized: \"Display \\(n) of \\(count), \\(name)\")\n"
NAME = "        let name = names.flatMap { $0.count == count && (1...count).contains(n) ? $0[n - 1] : nil }?\n"
SHOWN = "        guard let displays, displays > 1, let current, (1...displays).contains(current) else { return nil }\n"
ON = "        if let pointer, frame.contains(pointer) { return nil }\n"
VD_LAST = "        return virtualDesktop ? screens + [virtualStop(displays)] : screens\n"
VD_MADE = "        var stop = displays.first { $0.role == .sillDesktop && $0.online }\n"
VD_SYMBOL = "        return Button(symbol: onVirtual ? virtualSymbol : desktopSymbol,\n"
VD_VALUE = "                      accessibilityValue: onVirtual ? String(localized: \"Virtual Desktop, \\(at) of \\(count)\") : value(n, of: count, names: names, at: at),\n"
HOLD_GUARD = "        guard tapSendsNext(desktopStreams: desktopStreams, displays: displays, current: current), let displays, let current else { return nil }\n"
HOLD_NEXT = "        return StepHold(displays: displays, expected: current % displays + 1, names: names, virtual: virtual)\n"
HOLD_TIME = "        if elapsed >= stepHoldSeconds || elapsed < 0 { return false }\n"
HOLD_SHOWN = "        return current != hold.expected\n"
START = "        asked && idle && virtualNumber(in: candidates) != nil && (outright || chosen == nil || chosen == virtualDesktopChoice)\n"
FIRST = "        on && startOffered(host: host) && virtual != nil\n"
PLACE = "        return (n - virtual + count) % count + 1\n"
PLACE_GUARD = "        guard virtualFirst, let virtual, count > 0, (1...count).contains(virtual), (1...count).contains(n) else { return n }\n"
LISTED = "        guard idle, let start = resolve(chosen: chosen, among: candidates, mainOnly: mainOnly) else { return number(of: id, in: candidates) }\n"
AT_VALUE = '        if let at, at != n { return name.isEmpty ? String(localized: "Display \\(n), \\(at) of \\(count)") : String(localized: "Display \\(n), \\(name), \\(at) of \\(count)") }\n'
MUTANTS = [
    # Start on the Virtual Desktop (Noah, 2026-12-22): which stop first
    ("S1 started there unasked", START, START.replace("asked && ", "")),
    ("S2 a stream another device shows moved", START, START.replace("idle && ", "")),
    ("S3 a screen chosen within the 30 s left", START, START.replace(" && (outright || chosen == nil || chosen == virtualDesktopChoice)", "")),
    ("S4 back on it, not a start", START, START.replace("chosen == nil || chosen == virtualDesktopChoice", "chosen == nil")),
    ("S5 only a choice of it is a start", START, START.replace("chosen == nil || chosen == virtualDesktopChoice", "chosen == virtualDesktopChoice")),
    ("S6 started on a stop that is not there", START, START.replace("virtualNumber(in: candidates) != nil && ", "")),
    ("S7 a quick launch held to the stop that stands", START, START.replace("outright || ", "")),
    ("S8 a quick launch's word that of the switch", "public static let startOutright = 2", "public static let startOutright = 1"),
    ("N1 an empty ask is no step", "guard !payload.isEmpty else { return .next }", "guard !payload.isEmpty else { return .unknown }"),
    ("N2 what it does not know steps", "from: payload) else { return .unknown }", "from: payload) else { return .next }"),
    ("N3 any name the Virtual Desktop's", "named.stop == virtualName ? .virtualDesktop : .unknown", ".virtualDesktop"),
    ("N4 another word on the wire", 'private static let virtualName = "virtual"', 'private static let virtualName = "virtualDesktop"'),
    ("N5 of any length", "guard payload.count <= 256, let named", "guard let named"),
    ("N6 it steps where it shows", "number(of: id, in: candidates) == virtual ? .stays : .goes", "number(of: id, in: candidates) == virtual ? .goes : .goes"),
    ("N7 only from the stop before it", "number(of: id, in: candidates) == virtual ? .stays : .goes", "number(of: id, in: candidates) != virtual - 1 ? .stays : .goes"),
    ("N8 not from a window", "return desktop && number(of: id, in: candidates) == virtual", "return number(of: id, in: candidates) == virtual"),
    ("N9 none to go to, a window kept", "else { return desktop ? .stays : .desktop }", "else { return .stays }"),
    ("N10 none to go to, the Desktop started again", "else { return desktop ? .stays : .desktop }", "else { return .desktop }"),
    ("N11 never waited for", "public static let askWaits: Double = 5", "public static let askWaits: Double = 0"),
    ("S7 on by default", "    public static let startDefaultOn = false\n", "    public static let startDefaultOn = true\n"),
    ("S8 offered by any Mac", "{ (host ?? 0) >= startGeneration }", "{ true }"),
    ("S9 the list says the main display while it is made", LISTED, LISTED.replace("guard idle, let", "guard false, let")),
    ("S10 the list says it while the main display streams", LISTED, LISTED.replace("guard idle, let", "guard let")),
    ("S11 the list says it while locked", LISTED, LISTED.replace("mainOnly: mainOnly", "mainOnly: false")),
    # …and the order of the stops
    ("S12 first with the switch off", FIRST, FIRST.replace("on && ", "")),
    ("S13 first with a Mac that does not start there", FIRST, FIRST.replace("startOffered(host: host) && ", "")),
    ("S14 the places as the Mac's", PLACE, "        return n\n"),
    ("S15 the places backwards", PLACE, "        return (virtual - n + count) % count + 1\n"),
    ("S16 the places from 0", PLACE, "        return (n - virtual + count) % count\n"),
    ("S17 the Virtual Desktop and the main display change places alone", PLACE, "        return n == virtual ? 1 : n == 1 ? virtual : n\n"),
    ("S18 the order turned with the switch off", PLACE_GUARD, PLACE_GUARD.replace("guard virtualFirst, let", "guard let")),
    ("S19 a number past the count placed", PLACE_GUARD, PLACE_GUARD.replace(", (1...count).contains(n)", "")),
    ("S20 the lit dot the Mac's number", "dots: dots, lit: dots > 0 ? at : 0,", "dots: dots, lit: dots > 0 ? n : 0,"),
    ("S21 the counter the Mac's number", COUNTER, COUNTER.replace("(at)", "(n)")),
    ("S22 VoiceOver's place on it the Mac's number", VD_VALUE, VD_VALUE.replace("(at) of", "(n) of")),
    ("S23 VoiceOver's place on a display the Mac's number", AT_VALUE, ""),
    ("S24 VoiceOver names the display by its place", AT_VALUE, AT_VALUE.replace("Display \\(n), ", "Display \\(at), ")),
    # The stops
    ("D1 the stage's display a stop", SHOWN_FILTER, "        let shown = displays.filter { ($0.role == .screen || $0.role == .stage) && $0.online }\n"),
    ("D2 macOS's stand-in a stop", SHOWN_FILTER, "        let shown = displays.filter { ($0.role == .screen || $0.role == .standIn) && $0.online }\n"),
    ("D3 a mirror set as many stops as displays", MIRROR, "            return true\n"),
    ("D4 two displays mirroring each other both lost", MIRROR, "            return false\n"),
    ("D5 macOS's own order kept", SORT, "        let sorted = stops\n"),
    ("D6 top to bottom first", SORT, "        let sorted = stops.sorted { ($0.frame.minY, $0.frame.minX, $0.id) < ($1.frame.minY, $1.frame.minX, $1.id) }\n"),
    ("D7 right to left", SORT, "        let sorted = stops.sorted { ($0.frame.minX, $0.frame.minY, $0.id) > ($1.frame.minX, $1.frame.minY, $1.id) }\n"),
    ("D8 by ID", SORT, "        let sorted = stops.sorted { $0.id < $1.id }\n"),
    ("D9 no tie by ID", SORT, "        let sorted = stops.sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }\n"),
    ("D10 not turned to the main display (#173's leftmost first)", TURN, "        let screens = sorted\n"),
    ("D11 the main display last", TURN, "        let screens = mainStop.map { Array(sorted[($0 + 1)...] + sorted[...$0]) } ?? sorted\n"),
    ("D12 the main display, then the rest left to right", TURN,
     "        let screens = mainStop.map { i in [sorted[i]] + sorted.enumerated().filter { $0.offset != i }.map(\\.element) } ?? sorted\n"),
    ("D13 a main display that mirrors another not followed", MAIN_MIRROR, ""),
    # The stop the Desktop shows
    ("D14 locked, the chosen stop all the same", CHOSEN, "        if let chosen, let d = candidates.first(where: { $0.uuid == chosen }) { return d }\n"),
    ("D15 the choice ignored", CHOSEN, ""),
    ("D16 the choice by ID, not UUID", CHOSEN, "        if !mainOnly, let chosen, let d = candidates.first(where: { String($0.id) == chosen }) { return d }\n"),
    ("D17 nothing chosen: the last stop", RESOLVE_FIRST, "        return candidates.last\n    }\n\n    /// The stop whose display"),
    # The choice's span
    ("D18 a span of 300 s", "    public static let choiceGrace: Double = 30\n", "    public static let choiceGrace: Double = 300\n"),
    ("D19 no span", "    public static let choiceGrace: Double = 30\n", "    public static let choiceGrace: Double = 0\n"),
    ("D20 a connected device does not keep it", "        if devices > 0 { return true }\n", ""),
    ("D21 a clock set back keeps it", KEEP, "        return now - leftAt < choiceGrace\n"),
    ("D22 kept at exactly 30 s", KEEP, "        return now >= leftAt && now - leftAt <= choiceGrace\n"),
    ("D23 none left yet: gone", "        guard let leftAt else { return true }\n", "        guard let leftAt else { return false }\n"),
    # The next stop
    ("D24 a next with one stop", FEW, "        guard !candidates.isEmpty else { return nil }\n"),
    ("D25 no next with two", FEW, "        guard candidates.count > 2 else { return nil }\n"),
    ("D26 a display not listed: none", AT, "        guard let i = candidates.firstIndex(where: { $0.id == current }) else { return nil }\n"),
    ("D27 no wrap", STEP, "        return candidates[min(i + 1, candidates.count - 1)]\n"),
    ("D28 the same stop again", STEP, "        return candidates[i]\n"),
    ("D29 backwards", STEP, "        return candidates[(i + candidates.count - 1) % candidates.count]\n"),
    # After a step, its number, where input lands
    ("D30 a stop that never streams kept", "        streamed ? stepped : previous\n", "        stepped\n"),
    ("D31 a stop that streams dropped", "        streamed ? stepped : previous\n", "        previous\n"),
    ("D32 counting from 0", "        candidates.firstIndex { $0.id == current }.map { $0 + 1 }\n", "        candidates.firstIndex { $0.id == current }\n"),
    ("D33 input lands on the first stop, whatever streams", "        candidates.first { $0.id == id }?.frame\n", "        candidates.first?.frame\n"),
    ("D34 input never lands on the streamed stop", "        candidates.first { $0.id == id }?.frame\n", "        nil\n"),
    # The pointer after a step
    ("D35 the pointer always moved", ON, ""),
    ("D36 the pointer never moved", ON, "        return nil\n"),
    ("D37 the display's origin, not its centre", "        return CGPoint(x: frame.midX, y: frame.midY)\n", "        return frame.origin\n"),
    # The rate
    ("D38 the stop's rate ignored", RATE, "        return wanted\n"),
    ("D39 the stop's rate whatever the devices ask", RATE, "        return max(24, Int(hz.rounded()))\n"),
    ("D40 no floor of 24", RATE, "        return min(wanted, Int(hz.rounded()))\n"),
    ("D41 truncated, not rounded", RATE, "        return min(wanted, max(24, Int(hz)))\n"),
    ("D42 a rate of 0 held to", RATE_GUARD, "        guard let hz = refreshHz, hz >= 0, hz < 1000 else { return wanted }\n"),
    ("D43 no ceiling on a reported rate (a trap)", RATE_GUARD, "        guard let hz = refreshHz, hz > 0 else { return wanted }\n"),
    # The device's button
    ("D44 seven dots", "    public static let maxDots = 6\n", "    public static let maxDots = 7\n"),
    ("D45 today's VoiceOver label lost", "    public static var todaysLabel: String { String(localized: \"Show the full Mac desktop\") }\n", "    public static var todaysLabel: String { String(localized: \"Desktop\") }\n"),
    ("D46 dots while a window streams", DOTS, "        let dots = count <= maxDots ? count : 0\n"),
    ("D47 the first dot always filled", "                      label: label(displays: count, current: n, virtual: virtual), dots: dots, lit: dots > 0 ? at : 0,\n",
     "                      label: label(displays: count, current: n, virtual: virtual), dots: dots, lit: dots > 0 ? 1 : 0,\n"),
    ("D48 3/7 while a window streams", COUNTER, "                      counter: count > maxDots ? \"\\(at)/\\(count)\" : nil,\n"),
    ("D49 the counter without the count", COUNTER, "                      counter: desktopStreams && count > maxDots ? \"\\(at)\" : nil,\n"),
    ("D50 the hint always the next display", HINT, "                      accessibilityHint: \"Shows the next display.\",\n"),
    ("D51 a tap steps while a window streams", "                      steps: desktopStreams || returns)\n", "                      steps: true)\n"),
    ("D52 today's VoiceOver label with two stops", "                      accessibilityLabel: String(localized: \"Desktop\"),\n",
     "                      accessibilityLabel: todaysLabel,\n"),
    ("D53 VoiceOver's value without the name", VALUE, "        return String(localized: \"Display \\(n) of \\(count)\")\n"),
    ("D54 names not one per stop taken", NAME, "        let name = names.flatMap { (1...$0.count).contains(n) ? $0[n - 1] : nil }?\n"),
    ("D55 a name not trimmed", NAME + "            .trimmingCharacters(in: .whitespacesAndNewlines) ?? \"\"\n",
     "        let name = names.flatMap { $0.count == count && (1...count).contains(n) ? $0[n - 1] : nil } ?? \"\"\n"),
    ("D56 a number with one stop", SHOWN, "        guard let displays, displays > 0, let current, (1...displays).contains(current) else { return nil }\n"),
    ("D57 a number past the count", SHOWN, "        guard let displays, displays > 1, let current, current >= 1 else { return nil }\n"),
    ("D58 a number of 0", SHOWN, "        guard let displays, displays > 1, let current, current <= displays else { return nil }\n"),
    ("D59 the label without its number", "        return n == virtual ? virtualLabel : String(localized: \"Desktop \\(n)\")\n", "        return n == virtual ? virtualLabel : String(localized: \"Desktop\")\n"),
    ("D60 a tap steps whatever the stops", "        button(displays: displays, current: current, names: nil, desktopStreams: desktopStreams).steps\n",
     "        desktopStreams\n"),
    # Fault B of Noah's test (2026-11-12): what a display is, and a display gone since the last look
    ("D61 a display an old look lists after it went a stop", SHOWN_FILTER, "        let shown = displays.filter { $0.role == .screen }\n"),
    ("D62 Sill's Desktop display a stop in phase 1", SHOWN_FILTER,
     "        let shown = displays.filter { ($0.role == .screen || $0.role == .sillDesktop) && $0.online }\n"),
    ("D63 the stage known by its identity alone (the IDs it made ignored)", ROLE_MADE, ""),
    ("D64 every display with Sill's vendor the stage's", ROLE_STAGE, "        if vendor == sillVendor { return .stage }\n"),
    ("D65 another Sill's stage a screen", ROLE_STAGE, ""),
    ("D66 Sill's Desktop display a screen", ROLE_DESKTOP, ""),
    ("D67 the stand-in by its vendor alone", ROLE_STANDIN, "        if vendor == 0x756e6b6e { return .standIn }\n"),
    ("D68 the stand-in never judged", ROLE_STANDIN, ""),
    ("D69 the stage's product the Desktop's", "    public static let stageProduct: UInt32 = 0x0001\n", "    public static let stageProduct: UInt32 = 0x0002\n"),
    ("D70 an ID the stage once had the stage's whatever it reads now", ROLE_MADE, "        if madeByStage { return .stage }\n"),
    ("D71 a removed display's 0xFFFFFFFF not taken for no monitor", ROLE_MADE, "        if madeByStage && vendor == 0 { return .stage }\n"),
    ("D72 no monitor read as vendor 0 alone", "    public static let noMonitor: UInt32 = 0xFFFF_FFFF\n", "    public static let noMonitor: UInt32 = 0\n"),
    # The Virtual Desktop's stop and its button (phase 2b of docs/virtual-desktop-plan.md as revised 2026-11-18, §3).
    ("V1 the Virtual Desktop never a stop", VD_LAST, "        return screens\n"),
    ("V2 the Virtual Desktop the first stop", VD_LAST, "        return virtualDesktop ? [virtualStop(displays)] + screens : screens\n"),
    ("V3 the Virtual Desktop a stop with its switch off", VD_LAST, "        return screens + [virtualStop(displays)]\n"),
    ("V4 its display taken while offline", VD_MADE, "        var stop = displays.first { $0.role == .sillDesktop }\n"),
    ("V5 the stage's display taken for it", VD_MADE, "        var stop = displays.first { ($0.role == .sillDesktop || $0.role == .stage) && $0.online }\n"),
    ("V6 its choice its display's UUID", "        stop.uuid = virtualDesktopChoice\n", ""),
    ("V7 its name macOS's", "        stop.name = virtualDesktopName\n", ""),
    ("V8 its number with one stop", "        guard candidates.count >= 2 else { return nil }\n", ""),
    ("V9 its number counted from 0", "        return candidates.firstIndex { $0.role == .sillDesktop }.map { $0 + 1 }\n",
     "        return candidates.firstIndex { $0.role == .sillDesktop }\n"),
    ("V10 the dashed screen on every stop", VD_SYMBOL, "        return Button(symbol: virtualSymbol,\n"),
    ("V11 a plain screen on its stop", VD_SYMBOL, "        return Button(symbol: desktopSymbol,\n"),
    ("V12 VoiceOver's value for it as a display's", VD_VALUE, "                      accessibilityValue: value(n, of: count, names: names, at: at),\n"),
    ("V13 its label a number", "        return n == virtual ? virtualLabel : String(localized: \"Desktop \\(n)\")\n", "        return String(localized: \"Desktop \\(n)\")\n"),
    ("V14 on it judged by the count", "        let onVirtual = virtual == n\n", "        let onVirtual = virtual == count\n"),
    ("V15 the dashed symbol misnamed", "    public static let virtualSymbol = \"rectangle.dashed\"\n", "    public static let virtualSymbol = \"rectangle.dashed.badge.record\"\n"),
    ("V16 its choice's key a display's", "    public static let virtualDesktopChoice = \"sill-virtual-desktop\"\n", "    public static let virtualDesktopChoice = \"BUILTIN\"\n"),
    # The stop the Desktop streams while the Virtual Desktop's has no display yet (commit 8 of phase 2b).
    ("V17 a stop with no display streamed", "        return d.id != 0 ? d : candidates.first { $0.id != 0 }\n", "        return d\n"),
    ("V18 meanwhile the last stop", "        return d.id != 0 ? d : candidates.first { $0.id != 0 }\n", "        return d.id != 0 ? d : candidates.last { $0.id != 0 }\n"),
    ("V19 meanwhile the first stop, display or not", "        return d.id != 0 ? d : candidates.first { $0.id != 0 }\n", "        return d.id != 0 ? d : candidates.first\n"),
    ("V20 streamed ignores the lock", "        guard let d = resolve(chosen: chosen, among: candidates, mainOnly: mainOnly) else { return nil }\n",
     "        guard let d = resolve(chosen: chosen, among: candidates) else { return nil }\n"),
    # A device's own step kept on its button
    ("the kept step: a tap that does not step keeps one", HOLD_GUARD, "        guard let displays, let current else { return nil }\n"),
    ("the kept step: the stop itself, not the next", HOLD_NEXT, HOLD_NEXT.replace("current % displays + 1", "current")),
    ("the kept step: past the last, not around to the first", HOLD_NEXT, HOLD_NEXT.replace("current % displays + 1", "current + 1")),
    ("the kept step: its names dropped", HOLD_NEXT, HOLD_NEXT.replace("names: names", "names: nil")),
    ("the kept step: the Virtual Desktop's stop dropped", HOLD_NEXT, HOLD_NEXT.replace("virtual: virtual", "virtual: nil")),
    ("back from full screen: one stop's tap picks the Desktop", "accessibilityHint: returns ? returnsHint : nil, steps: returns)", "accessibilityHint: returns ? returnsHint : nil, steps: false)"),
    ("back from full screen: one stop's hint missing", "accessibilityHint: returns ? returnsHint : nil, steps: returns)", "accessibilityHint: nil, steps: returns)"),
    ("back from full screen: the hint of a step", 'accessibilityHint: returns ? returnsHint : desktopStreams ? String(localized: "Shows', 'accessibilityHint: desktopStreams ? String(localized: "Shows'),
    ("back from full screen: a window streams, the tap picks the Desktop", "steps: desktopStreams || returns)", "steps: desktopStreams)"),
    ("the kept step: never let go by time", HOLD_TIME, "        if elapsed < 0 { return false }\n"),
    ("the kept step: kept at the very second the time is up", HOLD_TIME, HOLD_TIME.replace(">=", ">")),
    ("the kept step: a clock set back keeps it", HOLD_TIME, "        if elapsed >= stepHoldSeconds { return false }\n"),
    ("the kept step: kept though the Mac shows it", HOLD_SHOWN, "        return true\n"),
    ("the kept step: let go at any list", HOLD_SHOWN, "        return false\n"),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "DesktopDisplays.swift")
    open(src, "w").write(orig.replace(old, new, 1))
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({failed[0][:110] if failed else f'exit {r.returncode}'})")
    else:
        print(f"{name}: NOT CAUGHT")
os.remove(os.path.join(OUT, "DesktopDisplays.swift"))
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
