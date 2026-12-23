"""Mutants of PhoneKeyRow.swift (iOSClient, issues #287 and #297): each changes it in one place (or two, for a swap) and must
make the check (main.swift, compiled with PhonePortraitLayout.swift as it is) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "phone-key-row")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/PhoneKeyRow.swift")
LAYOUT = os.path.join(ROOT, "iOSClient/PhonePortraitLayout.swift")
orig = open(SRC).read()
STOPS_F = "case .functions: stops += stride(from: start, to: end, by: whole).map { min($0, last) }"
FITS = "let fits = Int(((rowWidth + gap + 0.01) / (PhoneKeyRow.minCapWidth + gap)).rounded(.down))"
REST = "return way >= turn ? rests[next] : rests[here]"
MUTANTS = [
    # K1 the switches.
    ("M1 Arrow Keys on by default", "static let arrowKeysDefault = false", "static let arrowKeysDefault = true"),
    ("M2 Arrow Keys under another key", "static let arrowKeysKey = \"Sill.arrowKeys\"", "static let arrowKeysKey = \"Sill.arrowKey\""),
    ("M3 Arrow Keys offered on an iPad", "static func offered(phoneArrangement: Bool) -> Bool { phoneArrangement }",
        "static func offered(phoneArrangement: Bool) -> Bool { true }"),
    ("M4 Function Keys on by default", "static let functionKeysDefault = false", "static let functionKeysDefault = true"),
    ("M5 Function Keys under another key", "static let functionKeysKey = \"Sill.functionKeys\"", "static let functionKeysKey = \"Sill.fKeys\""),
    # K2 the caps.
    ("M6 five caps that name a key", "static let named = 6", "static let named = 5"),
    ("M7 two arrows", "static let arrows = 4", "static let arrows = 2"),
    ("M8 F1 to F10", "static let functions = 12", "static let functions = 10"),
    ("M9 F1 to F12 before the arrows", "(arrowKeys ? [.arrows] : []) + (functionKeys ? [.functions] : [])",
        "(functionKeys ? [.functions] : []) + (arrowKeys ? [.arrows] : [])"),
    ("M10 the arrows with Function Keys", "(arrowKeys ? [.arrows] : [])", "(arrowKeys || functionKeys ? [.arrows] : [])"),
    ("M11 Function Keys alone never slides", "{ arrowKeys || functionKeys || !toggles.isEmpty }", "{ arrowKeys || !toggles.isEmpty }"),
    ("M12 the row slides only with both", "{ arrowKeys || functionKeys || !toggles.isEmpty }", "{ arrowKeys && functionKeys || !toggles.isEmpty }"),
    # K3 the row that slides.
    ("M13 caps down to 40 pt", "static let minCapWidth: CGFloat = 44", "static let minCapWidth: CGFloat = 40"),
    ("M14 fewer than six whole on a narrow screen", "min(count, most, max(least, fits))", "min(count, most, fits)"),
    ("M15 six at the most, however wide the row", "min(count, most, max(least, fits))", "min(count, most, least)"),
    ("M16 more whole than there are caps", "max(1, min(count, most, max(least, fits)))", "max(1, max(least, fits))"),
    ("M17 the last cap's own gap counted", FITS, "let fits = Int(((rowWidth + 0.01) / (PhoneKeyRow.minCapWidth + gap)).rounded(.down))"),
    ("M18 a cap of exactly 44 pt dropped", FITS, "let fits = Int(((rowWidth + gap - 0.01) / (PhoneKeyRow.minCapWidth + gap)).rounded(.down))"),
    ("M19 a peek of the next cap, as before", "capWidth = max(0, (rowWidth - CGFloat(whole - 1) * gap) / CGFloat(whole))",
        "capWidth = max(0, (rowWidth - CGFloat(whole) * gap) / (CGFloat(whole) + 0.6))"),
    ("M20 a gap too many in the row", "(rowWidth - CGFloat(whole - 1) * gap)", "(rowWidth - CGFloat(whole) * gap)"),
    # K4 where it rests.
    ("M21 the arrows at the leading edge", "case .arrows: stops.append(max(0, end - whole))", "case .arrows: stops.append(start)"),
    ("M22 no rest for the arrows", "case .arrows: stops.append(max(0, end - whole))", "case .arrows: break"),
    ("M23 F1 not at the leading edge", STOPS_F, "case .functions: stops += stride(from: start + 1, to: end, by: whole).map { min($0, last) }"),
    ("M24 the next group overlaps by one", STOPS_F, "case .functions: stops += stride(from: start, to: end, by: whole - 1).map { min($0, last) }"),
    ("M25 the last group past the row's end", STOPS_F, "case .functions: stops += stride(from: start, to: end, by: whole)"),
    ("M26 F1's group alone", STOPS_F, "case .functions: stops.append(min(start, last))"),
    ("M27 a rest twice", "{ if $0.last != $1 { $0.append($1) } }", "{ $0.append($1) }"),
    ("M28 the rests without the gaps", "stops.map { CGFloat($0) * (capWidth + gap) }", "stops.map { CGFloat($0) * capWidth }"),
    ("M29 the content without its gaps", "CGFloat(count) * capWidth + CGFloat(max(0, count - 1)) * gap }", "CGFloat(count) * capWidth }"),
    ("M30 it slides a cap past its end", "max(0, content - rowWidth) }", "max(0, content - rowWidth + capWidth) }"),
    # K5 how a slide ends.
    ("M31 half of the way turns the row", "static let turn: CGFloat = 1.0 / 3", "static let turn: CGFloat = 1.0 / 2"),
    ("M32 a hard flick to the end", REST, "return way >= 2 ? (next > here ? rests[rests.count - 1] : rests[0]) : way >= turn ? rests[next] : rests[here]"),
    ("M33 a slide ends where the finger's speed takes it", REST, "return way >= turn ? to : rests[here]"),
    ("M34 every slide turns the row", REST, "return rests[next]"),
    ("M35 no slide turns it", REST, "return rests[here]"),
    ("M36 back only from most of the way", REST, "return way >= (next > here ? turn : 0.9) ? rests[next] : rests[here]"),
    ("M37 a slide always goes on", "let next = to > rests[here] ? here + 1 : here - 1", "let next = here + 1"),
    # K6 the fade and the dots.
    ("M38 the first dot always", "rests.indices.min { abs(rests[$0] - scrolled) < abs(rests[$1] - scrolled) } ?? 0", "0"),
    ("M39 the farthest rest's dot", "rests.indices.min { abs(rests[$0]", "rests.indices.max { abs(rests[$0]"),
    ("M40 the edges fade at rest", "return min(1, abs(rests[stop(scrolled: scrolled, rests: rests)] - scrolled) / fadeWidth)",
        "return min(1, 0.5 + abs(rests[stop(scrolled: scrolled, rests: rests)] - scrolled) / fadeWidth)"),
    ("M41 a fade past whole", "return min(1, abs(rests[", "return min(9, abs(rests["),
    ("M42 the fade 24 pt long", "static let fadeWidth: CGFloat = 12", "static let fadeWidth: CGFloat = 24"),
    # K7 VoiceOver.
    ("M43 the action to the group's last cap", "return (cap, stop ?? cap)", "return (cap + group.caps - 1, stop ?? cap)"),
    ("M44 the arrows' action where the row never rests", "stops.first { $0 <= cap && cap + group.caps <= $0 + whole }", "cap"),
    ("M45 a group the row has not, at its start", "guard let i = groups.firstIndex(of: group) else { return nil }", "guard let i = groups.firstIndex(of: group) else { return (0, 0) }"),
    ("M46 every group offered everywhere", "return stop > reach.cap || reach.cap + group.caps > stop + whole", "return true"),
    ("M46b a group cut at the end not offered", "return stop > reach.cap || reach.cap + group.caps > stop + whole", "return stop > reach.cap"),
    ("M46c the function keys offered from among them", "if group == .functions { return stop < reach.stop }", "if group == .functions { return stop != reach.stop }"),
    ("M46d the last rest with the group", "stops.first { $0 <= cap", "stops.last { $0 <= cap"),
    ("M47 the arrows' and the modifiers' words swapped", ["case .modifiers: return \"Show the modifier keys\"", "case .arrows: return \"Show the arrow keys\""],
        ["case .modifiers: return \"Show the arrow keys\"", "case .arrows: return \"Show the modifier keys\""]),
    # K11 Mic and Camera.
    ("M52 Camera before Mic", "(microphone ? [.microphone] : []) + (camera ? [.camera] : [])", "(camera ? [.camera] : []) + (microphone ? [.microphone] : [])"),
    ("M53 both or neither", "(microphone ? [.microphone] : []) + (camera ? [.camera] : [])", "(microphone && camera ? [.microphone, .camera] : [])"),
    ("M54 after the arrows", "(toggles.isEmpty ? [] : [.toggles(toggles)]) + (arrowKeys ? [.arrows] : [])", "(arrowKeys ? [.arrows] : []) + (toggles.isEmpty ? [] : [.toggles(toggles)])"),
    ("M55 the row with one of them never slides", "arrowKeys || functionKeys || !toggles.isEmpty }", "arrowKeys || functionKeys }"),
    ("M56 a rest of their own always", "if groups[(i + 1)...].first == .arrows, end + PhoneKeyRow.arrows - whole <= start { break }", ""),
    ("M57 no rest of their own", "if groups[(i + 1)...].first == .arrows, end + PhoneKeyRow.arrows - whole <= start { break }", "break"),
    ("M58 none beside the arrows, in view there or not", "if groups[(i + 1)...].first == .arrows, end + PhoneKeyRow.arrows - whole <= start { break }", "if groups[(i + 1)...].first == .arrows { break }"),
    ("M59 in the halves before Keyboard", "[.modifiers, .arrows, .tools(spotlight: spotlight)] + (toggles.isEmpty ? [] : [.toggles(toggles)])",
        "[.modifiers, .arrows] + (toggles.isEmpty ? [] : [.toggles(toggles)]) + [.tools(spotlight: spotlight)]"),
    ("M60 F1 to F12 beside the halves' caps on an iPad", "min(count, most, max(least, fits))", "min(count, max(least, fits))"),
    ("M61 Spotlight's cap always counted", "case .tools(let spotlight): return spotlight ? 2 : 1", "case .tools: return 2"),
    ("M62 another word", "case .microphone: return \"Mic\"", "case .microphone: return \"Microphone\""),
    ("M63 the microphone's action for both", "toggles == [.camera] ? \"Show the camera key\"", "toggles.contains(.camera) ? \"Show the camera key\""),
    # K12 Flip.
    ("M64 Flip whether the camera is shared or not", "(camera && sharing ? [.flip] : [])", "(camera ? [.flip] : [])"),
    ("M65 Flip without Camera", "(camera && sharing ? [.flip] : [])", "(sharing ? [.flip] : [])"),
    ("M66 Flip before Camera", "(camera ? [.camera] : []) + (camera && sharing ? [.flip] : [])", "(camera && sharing ? [.flip] : []) + (camera ? [.camera] : [])"),
    ("M67 settled at the start", "return (keeping.isEmpty ? stops : keeping).min { abs($0 - was) < abs($1 - was) } ?? 0", "return 0"),
    ("M68 settled where it stood, a rest or not", "return (keeping.isEmpty ? stops : keeping).min { abs($0 - was) < abs($1 - was) } ?? 0", "return was"),
    ("M69 settled at the same dot", "return (keeping.isEmpty ? stops : keeping).min { abs($0 - was) < abs($1 - was) } ?? 0", "return stops[min(max(0, stop), stops.count - 1)]"),
    ("M70 a rest the row had not", "before.stops[min(max(0, stop), before.stops.count - 1)]", "before.stops[min(max(0, stop), 0)]"),
    ("M71 the nearest, Camera there or not", "before.showsCamera(at: was) ? stops.filter(showsCamera) : []", "[Int]()"),
    ("M72 back to Camera from anywhere", "before.showsCamera(at: was) ? stops.filter(showsCamera) : []", "stops.filter(showsCamera)"),
    ("M73 Flip's word", "case .flip: return \"Flip\"", "case .flip: return \"Camera\""),
    ("M74 Camera and Flip said as Mic too", "toggles == [.camera, .flip] ? \"Show the camera keys\"", "toggles == [.flip] ? \"Show the camera keys\""),
    # K8 the halves.
    ("M48 the second page without the gap", "var rests: [CGFloat] { [0, rowWidth + gap] }", "var rests: [CGFloat] { [0, rowWidth] }"),
    # K9 the words.
    ("M49 the switch named otherwise", "static let title = \"Arrow Keys\"", "static let title = \"Arrows\""),
    ("M50 the group named otherwise", "static let group = \"Keys\"", "static let group = \"Key Row\""),
    ("M51 the footnote without the swipe", " Swipe the row to reach them.\"", "\""),
]
# The check must pass on the rule as it is first: a check that fails anyway catches every mutant for nothing.
base = os.path.join(OUT, "unmutated")
c = subprocess.run(["swiftc", "-O", SRC, LAYOUT, os.path.join(SP, "main.swift"), "-o", base], capture_output=True, text=True)
if c.returncode != 0 or subprocess.run([base], capture_output=True, text=True, timeout=600).returncode != 0:
    print("the check fails on the rule as it is: no mutant can be judged"); print(f"0 of {len(MUTANTS)} mutants caught"); sys.exit(1)
caught = 0
for name, old, new in MUTANTS:
    pairs = list(zip(old, new)) if isinstance(old, list) else [(old, new)]
    if any(orig.count(o) != 1 for o, _ in pairs):
        print(f"{name}: NOT APPLIED (pattern found {[orig.count(o) for o, _ in pairs]} times)"); continue
    src = os.path.join(OUT, "PhoneKeyRow.swift")
    text = orig
    for o, n in pairs: text = text.replace(o, n, 1)
    open(src, "w").write(text)
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, LAYOUT, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:160] if failed else ''})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
