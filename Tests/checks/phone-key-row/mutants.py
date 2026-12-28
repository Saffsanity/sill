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
STOPS = "stops = Self.stops(groups, count: count, whole: whole)"
CUT = "let cut = arrow < next && next < arrow + PhoneKeyRow.arrows"
WIDTH = "guard stops.indices.contains(page + 1) else { return capWidth }"
PAGE = "stops.lastIndex { $0 <= index } ?? 0"
FITS = "let fits = Int(((rowWidth + gap + 0.01) / (PhoneKeyRow.minCapWidth + gap)).rounded(.down))"
TURNS = "return (to - rests[here]) / (rests[next] - rests[here]) >= turn ? next : here"
FLICKS = "return min(max(0, here + (carry > 0 ? 1 : -1)), rests.count - 1)"
BACK = "guard (scrolled - rests[here]) * carry >= 0 else { return here }"
ARRIVED = "if abs(scrolled - rests[page]) < 0.5 { gliding = false; dot = page }"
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
    # K4 where it rests: whole pages.
    ("M21 the last page full to the trailing edge, over the one before", STOPS, "stops = stride(from: 0, to: max(1, count), by: whole).map { [count, whole] in min($0, max(0, count - whole)) }"),
    ("M22 a page overlaps the one before by a cap", STOPS, "stops = Array(stride(from: 0, to: max(1, count), by: max(1, whole - 1)))"),
    ("M23 a page skips a cap", STOPS, "stops = Array(stride(from: 0, to: max(1, count), by: whole + 1))"),
    ("M24 a rest at every cap", STOPS, "stops = Array(0..<max(1, count))"),
    ("M25 a page more than there are caps for", STOPS, "stops = Array(stride(from: 0, through: max(1, count), by: whole))"),
    ("M26 no page after the first", STOPS, "stops = [0]"),
    ("M27 tab first on the second page, as Noah found it", STOPS, "stops = [0] + (count > whole ? [1] : []) + stride(from: whole, to: max(1, count), by: whole)"),
    ("M28 the rests without the gaps", "stops.indices.map { CGFloat($0) * (rowWidth + gap) }", "stops.indices.map { CGFloat($0) * rowWidth }"),
    ("M29 the content without the last page's empty room", "CGFloat(stops.count) * (rowWidth + gap) - gap }", "CGFloat(count) * (capWidth + gap) - gap }"),
    ("M30 it slides a gap past its last page", "CGFloat(stops.count) * (rowWidth + gap) - gap }", "CGFloat(stops.count) * (rowWidth + gap) }"),
    # K14 the arrows together.
    ("M86 the arrows cut, as before", STOPS, "stops = Array(stride(from: 0, to: max(1, count), by: whole))"),
    ("M87 cut after the first arrow", CUT, "let cut = arrow + 1 < next && next < arrow + PhoneKeyRow.arrows"),
    ("M88 cut before the last arrow", CUT, "let cut = arrow < next && next < arrow + PhoneKeyRow.arrows - 1"),
    ("M89 moved with nothing cut, a full page's end after the last", CUT, "let cut = arrow < next && next <= arrow + PhoneKeyRow.arrows"),
    ("M90 the arrows always first on a page", CUT, "let cut = arrow < next"),
    ("M91 the last two arrows alone move", "stops.append(cut && arrow > first ? arrow : next)", "stops.append(cut && arrow > first ? arrow + 2 : next)"),
    ("M92 the cap before them moves too", "stops.append(cut && arrow > first ? arrow : next)", "stops.append(cut && arrow > first ? arrow - 1 : next)"),
    ("M93 Mic, Camera and Flip kept together, not the arrows", "groups.prefix { $0 != .arrows }", "groups.prefix { if case .toggles = $0 { return false } else { return true } }"),
    ("M94 F1 to F4 kept together, not the arrows", "groups.prefix { $0 != .arrows }", "groups.prefix { $0 != .functions }"),
    ("M95 a page after them as if they had not moved", "stops.append(cut && arrow > first ? arrow : next)", "stops.append(next); if cut && arrow > first { stops[stops.count - 1] = arrow; stops.append(next + whole) }"),
    ("M96 empty room on the page they left", "return max(0, (rowWidth - (caps - 1) * gap) / caps)", "return capWidth"),
    ("M97 the last page filled too", WIDTH, "guard stops.indices.contains(page + 1) else { let caps = CGFloat(count - stops[page]); return max(0, (rowWidth - (caps - 1) * gap) / caps) }"),
    ("M98 the first page alone filled", WIDTH, "guard page == 0, stops.count > 1 else { return capWidth }"),
    ("M99 every page as wide as the first page's caps", "let caps = CGFloat(stops[page + 1] - stops[page])", "let caps = CGFloat(stops[1] - stops[0])"),
    ("M100 a gap too many on the page they left", "return max(0, (rowWidth - (caps - 1) * gap) / caps)", "return max(0, (rowWidth - caps * gap) / caps)"),
    ("M101 the rests by a cap's width, not a page's", "stops.indices.map { CGFloat($0) * (rowWidth + gap) }", "stops.map { CGFloat($0) * (capWidth + gap) }"),
    # K5 how a slide ends.
    ("M31 half of the way turns the page", "static let turn: CGFloat = 1.0 / 3", "static let turn: CGFloat = 1.0 / 2"),
    ("M32 a hard flick to the end", FLICKS, "return abs(carry) > 1_000 ? (carry > 0 ? rests.count - 1 : 0) : min(max(0, here + (carry > 0 ? 1 : -1)), rests.count - 1)"),
    ("M33 a flick past the last page", FLICKS, "return here + (carry > 0 ? 1 : -1)"),
    ("M34 every slide turns the page", TURNS, "return next"),
    ("M35 only a flick turns it", TURNS, "return here"),
    ("M36 back only from most of the way", TURNS, "return (to - rests[here]) / (rests[next] - rests[here]) >= (next > here ? turn : 0.9) ? next : here"),
    ("M37 a slide always goes on", "let next = to > rests[here] ? here + 1 : here - 1", "let next = here + 1"),
    ("M37b a flick is a slide like another", "if abs(carry) >= flick {", "if false {"),
    ("M37c a flick from 500 pt a second", "static let flick: CGFloat = 125", "static let flick: CGFloat = 250"),
    ("M37d dragged on and flicked back, the page before", BACK, ""),
    ("M37e flicked the other way round", FLICKS, "return min(max(0, here + (carry > 0 ? -1 : 1)), rests.count - 1)"),
    ("M37f from the page nearest to the finger, not the one it was on", "let here = min(max(0, page), rests.count - 1)", "let here = stop(scrolled: scrolled, rests: rests)"),
    # K6 the fade and the dots.
    ("M38 the first rest always", "rests.indices.min { abs(rests[$0] - scrolled) < abs(rests[$1] - scrolled) } ?? 0", "0"),
    ("M39 the farthest rest", "rests.indices.min { abs(rests[$0]", "rests.indices.max { abs(rests[$0]"),
    ("M40 the edges fade at rest", "return min(1, abs(rests[stop(scrolled: scrolled, rests: rests)] - scrolled) / fadeWidth)",
        "return min(1, 0.5 + abs(rests[stop(scrolled: scrolled, rests: rests)] - scrolled) / fadeWidth)"),
    ("M41 a fade past whole", "return min(1, abs(rests[", "return min(9, abs(rests["),
    ("M42 the fade 24 pt long", "static let fadeWidth: CGFloat = 12", "static let fadeWidth: CGFloat = 24"),
    ("M42b the dot of the page it is on, whatever the finger does", "else if !gliding {", "else if false {"),
    ("M42q pages away, the dot next to the page it left", "abs(near - page) > 1 ? near :", "false ? near :"),
    ("M42r a slide counted from the page a finger last turned to", "let here = gliding ? page : PhoneKeyRow.stop(scrolled: from, rests: rests)", "let here = page"),
    ("M42s a row caught on its way counted from where it is", "let here = gliding ? page : PhoneKeyRow.stop(scrolled: from, rests: rests)", "let here = PhoneKeyRow.stop(scrolled: from, rests: rests)"),
    ("M42c on its way, the dot of where it is", "gliding = abs(scrolled - rests[page]) >= 0.5", "gliding = false"),
    ("M42d never arrived", ARRIVED, "if abs(scrolled - rests[page]) < 0.5 { dot = page }"),
    ("M42e sent where it stands, for ever on its way", "gliding = abs(scrolled - rests[page]) >= 0.5", "gliding = true"),
    ("M42f the dot waits until it arrives", "            dot = page\n            gliding", "            gliding"),
    ("M42g a page the row has not", "guard rests.indices.contains(page) else { return }\n            self.page", "self.page"),
    ("M42h a new width: the first page", "if let index = caps.firstIndex(of: one) { return page(at: index) }", "if caps.contains(one) { return 0 }"),
    ("M42i a cap gone: the one before it", "Array(all[old...]) + all[..<old].reversed()", "[key] + all[..<old].reversed() + Array(all[old...])"),
    ("M42j a cap gone: the first page", "Array(all[old...]) + all[..<old].reversed()", "[key]"),
    ("M42k the page after a cap's", PAGE, "stops.lastIndex { $0 <= index + 1 } ?? 0"),
    ("M42l pages counted by whole ones", PAGE, "min(max(0, index / whole), stops.count - 1)"),
    ("M42m right to left as left to right", "rightToLeft ? content - rowWidth - x : x", "x"),
    ("M42n right to left a row off", "rightToLeft ? content - rowWidth - x : x", "rightToLeft ? content - x : x"),
    ("M42o F1 to F12 on the halves' first page", "if case .function = cap { return 1 } else { return 0 }", "return 0"),
    ("M42p the one order without Spotlight", "halves(toggles: Toggle.allCases, spotlight: true, functionKeys: true).flatMap", "halves(toggles: Toggle.allCases, spotlight: false, functionKeys: true).flatMap"),
    # K7 VoiceOver.
    ("M43 the action to the group's last cap", "else { return (cap, there) }", "else { return (cap + group.caps - 1, there) }"),
    ("M44 a group cut at the end: back to its first cap, which is in view", "guard there == page, self.page(at: cap + group.caps - 1) > page else", "guard false else"),
    ("M45 a group the row has not, at its start", "guard let i = groups.firstIndex(of: group) else { return nil }", "guard let i = groups.firstIndex(of: group) else { return (0, 0) }"),
    ("M46 every group offered everywhere", "return group == .functions ? page < from : from != page || to != page", "return true"),
    ("M46b a group cut at the end not offered", "page < from : from != page || to != page", "page < from : from != page"),
    ("M46c the function keys offered from among them", "return group == .functions ? page < from : from != page || to != page", "return from != page || to != page"),
    ("M46d the next page always", "guard there == page, self.page(at: cap + group.caps - 1) > page else", "guard page + 1 < stops.count else"),
    ("M47 the arrows' and the modifiers' words swapped", ["case .modifiers: return String(localized: \"Show the modifier keys\")", "case .arrows: return String(localized: \"Show the arrow keys\")"],
        ["case .modifiers: return \"Show the arrow keys\"", "case .arrows: return \"Show the modifier keys\""]),
    # K11 Mic and Camera.
    ("M52 Camera before Mic", "(microphone ? [.microphone] : []) + (sound ? [.sound] : []) + (camera ? [.camera, .flip] : [])", "(camera ? [.camera, .flip] : []) + (sound ? [.sound] : []) + (microphone ? [.microphone] : [])"),
    ("M53 both or neither", "(microphone ? [.microphone] : []) + (sound ? [.sound] : []) + (camera ? [.camera, .flip] : [])", "(microphone && camera ? [.microphone] + (sound ? [.sound] : []) + [.camera, .flip] : [])"),
    ("M54 after the arrows", "(toggles.isEmpty ? [] : [.toggles(toggles)]) + (arrowKeys ? [.arrows] : [])", "(arrowKeys ? [.arrows] : []) + (toggles.isEmpty ? [] : [.toggles(toggles)])"),
    ("M55 the row with one of them never slides", "arrowKeys || functionKeys || !toggles.isEmpty }", "arrowKeys || functionKeys }"),
    ("M59 the arrows before them on the inner display", "groups(toggles: toggles, arrowKeys: true, functionKeys: false) + (spotlight ? [.spotlight] : [])",
        "[.modifiers, .arrows] + (toggles.isEmpty ? [] : [.toggles(toggles)]) + (spotlight ? [.spotlight] : [])"),
    ("M59b Spotlight before the arrows", "groups(toggles: toggles, arrowKeys: true, functionKeys: false) + (spotlight ? [.spotlight] : [])",
        "groups(toggles: toggles, arrowKeys: false, functionKeys: false) + (spotlight ? [.spotlight] : []) + [.arrows]"),
    ("M59c the arrows only with Arrow Keys", "groups(toggles: toggles, arrowKeys: true, functionKeys: false) +", "groups(toggles: toggles, arrowKeys: false, functionKeys: false) +"),
    ("M59d Keyboard slides away", "groups(toggles: toggles, arrowKeys: true, functionKeys: false) + (spotlight ? [.spotlight] : [])",
        "groups(toggles: toggles, arrowKeys: true, functionKeys: false) + [.tools(spotlight: spotlight)]"),
    ("M59e Spotlight always", "(spotlight ? [.spotlight] : []) + (functionKeys", "[.spotlight] + (functionKeys"),
    ("M59f the halves' own caps in another order", "[.modifiers, .arrows, .tools(spotlight: spotlight)] }", "[.modifiers, .tools(spotlight: spotlight), .arrows] }"),
    ("M60 more than twelve beside Keyboard", "least: whole, most: whole)", "least: whole, most: whole + 1)"),
    ("M60b eleven at the least", "max(PhoneKeyRow.functions, most)", "max(PhoneKeyRow.functions - 1, most)"),
    ("M60i twelve at the most, → out of sight", "holds(own, PhoneKeyRow.narrow) ? own : holds(arrows, PhoneKeyRow.narrowest) ? arrows : 0", "0"),
    ("M60j Spotlight never in the first view", "holds(own, PhoneKeyRow.narrow) ? own : holds(", "holds("),
    ("M60k Spotlight or nothing more", "holds(arrows, PhoneKeyRow.narrowest) ? arrows : 0", "0"),
    ("M60l F1 beside the rest", "let own = count - (groups.last == .functions ? PhoneKeyRow.functions : 0)", "let own = count"),
    ("M60m narrower still", "static let narrow: CGFloat = 40", "static let narrow: CGFloat = 37"),
    ("M60p the arrows out of sight with all four", "static let narrowest: CGFloat = 38", "static let narrowest: CGFloat = 40"),
    ("M60q the arrows in caps narrower still", "static let narrowest: CGFloat = 38", "static let narrowest: CGFloat = 36"),
    ("M60n Keyboard's room not counted", "CGFloat(caps + 1) * least", "CGFloat(caps) * least"),
    ("M60o the arrows counted with Spotlight", "own - (groups.contains(.spotlight) ? 1 : 0)", "own - 0"),
    ("M60c as far apart as ever", "let close = min(gap, max(room, PhoneKeyRow.leastGap))", "let close = gap"),
    ("M60d always as close as can be", "let close = min(gap, max(room, PhoneKeyRow.leastGap))", "let close = min(gap, PhoneKeyRow.leastGap)"),
    ("M60e caps against each other", "static let leastGap: CGFloat = 5", "static let leastGap: CGFloat = 0"),
    ("M60f farther apart on an iPad", "let close = min(gap, max(room, PhoneKeyRow.leastGap))", "let close = max(0, max(room, PhoneKeyRow.leastGap))"),
    ("M60g Keyboard narrower than the rest", "strip = Strip(rowWidth: max(0, rowWidth - cap - close)", "strip = Strip(rowWidth: max(0, rowWidth - cap)"),
    ("M60h no most", "min(count, most, max(least, fits))", "min(count, max(least, fits))"),
    ("M61 Spotlight's cap always counted", "case .tools(let spotlight): return spotlight ? 2 : 1", "case .tools: return 2"),
    ("M61b Spotlight's own cap counted twice", "case .spotlight: return 1", "case .spotlight: return 2"),
    ("M61c an arrow taken for a key that has a name", "return (0..<caps).map(Cap.arrow)", "return (0..<caps).map(Cap.named)"),
    ("M61d Keyboard before Spotlight", "return spotlight ? [.spotlight, .keyboard] : [.keyboard]", "return spotlight ? [.keyboard, .spotlight] : [.keyboard]"),
    ("M61e Spotlight said as Keyboard", "return String(localized: \"Show the Spotlight key\")", "return String(localized: \"Show the keyboard key\")"),
    ("M62 another word", "case .microphone: return String(localized: \"Mic\")", "case .microphone: return \"Microphone\""),
    ("M63 the microphone's action for both", "case (true, false, true): return String(localized: \"Show the microphone and camera keys\")", "case (true, false, true): return String(localized: \"Show the microphone key\")"),
    # K12 Flip.
    ("M64 no Flip", "camera ? [.camera, .flip] : []", "camera ? [.camera] : []"),
    ("M65 Flip without Camera", "(camera ? [.camera, .flip] : [])", "(camera ? [.camera] : []) + [.flip]"),
    ("M66 Flip before Camera", "camera ? [.camera, .flip] : []", "camera ? [.flip, .camera] : []"),
    ("M67 Flip live whatever Share Camera says", "{ toggle != .flip || sharing }", "{ true }"),
    ("M68 Flip never live", "{ toggle != .flip || sharing }", "{ toggle != .flip }"),
    ("M69 Camera grey while it is off, so never on again", "{ toggle != .flip || sharing }", "{ toggle == .microphone || sharing }"),
    ("M70 all three grey", "{ toggle != .flip || sharing }", "{ sharing }"),
    ("M71 another reason", "\"Turn on Share Camera to switch cameras.\"", "\"Dimmed\""),
    ("M73 Flip's word", "case .flip: return String(localized: \"Flip\",", "case .flip: return String(localized: \"Camera\","),
    ("M74 Camera and Flip said as Mic too", "case (false, false, _): return String(localized: \"Show the camera keys\")", "case (false, false, _): return String(localized: \"Show the microphone and camera keys\")"),
    ("M74b Sound left out of the three", "case (true, true, true): return String(localized: \"Show the microphone, sound and camera keys\")", "case (true, true, true): return String(localized: \"Show the microphone and camera keys\")"),
    # K14 Sound.
    ("M86 Sound after Camera", "(sound ? [.sound] : []) + (camera ? [.camera, .flip] : [])", "(camera ? [.camera, .flip] : []) + (sound ? [.sound] : [])"),
    ("M87 Sound always", "(sound ? [.sound] : [])", "[.sound]"),
    ("M88 no closer with Sound", "return toggles.contains(.sound)", "return false"),
    ("M89 closer with any toggle", "return toggles.contains(.sound)", "return !toggles.isEmpty"),
    ("M90 farther apart than ever where there is room", "return max(least, min(gap, (rowWidth", "return max(least, max(gap, (rowWidth"),
    ("M91 as close as can be where one more fits", "max(least, min(gap, (rowWidth - CGFloat(most) * minCapWidth) / CGFloat(most - 1)))", "least"),
    ("M92 room made for caps there are none of", "let most = min(groups.reduce(0) { $0 + $1.caps }, fits)", "let most = fits"),
    ("M93 a row that holds all of it slides", "var still: Bool { stops.count == 1 }", "var still: Bool { false }"),
    ("M94 a row with more to show stands still", "var still: Bool { stops.count == 1 }", "var still: Bool { stops.count < 3 }"),
    ("M95 Sound said as Mic", "case .sound: return String(localized: \"Sound\")", "case .sound: return String(localized: \"Mic\")"),
    # K8 the halves.
    ("M48 the second page without the gap", "var rests: [CGFloat] { [0, rowWidth + gap] }", "var rests: [CGFloat] { [0, rowWidth] }"),
    # K13 Keyboard, last on every page.
    ("M75 no Keyboard on F1 to F12's page", "keyboard = max(0, min(there, max(room - keys * PhoneKeyRow.minCapWidth, room / (keys + 1))))", "keyboard = 0"),
    ("M76 Keyboard an F key's width there", "keyboard = max(0, min(there, max(room - keys * PhoneKeyRow.minCapWidth, room / (keys + 1))))", "keyboard = max(0, room / (keys + 1))"),
    ("M77 Keyboard as wide as ever, whatever the F keys get", "min(there, max(room - keys * PhoneKeyRow.minCapWidth, room / (keys + 1)))", "there"),
    ("M78 Keyboard gives way to nothing", "max(room - keys * PhoneKeyRow.minCapWidth, room / (keys + 1))", "room - keys * PhoneKeyRow.minCapWidth"),
    ("M79 Keyboard wider than on the row's own page", "min(there, max(room", "max(there, max(room"),
    ("M80 the F keys as far apart as ever", "let close = min(gap, max((rowWidth - there - keys * PhoneKeyRow.minCapWidth) / keys, PhoneKeyRow.leastGap))", "let close = gap"),
    ("M81 always as close as can be", "let close = min(gap, max((rowWidth - there - keys * PhoneKeyRow.minCapWidth) / keys, PhoneKeyRow.leastGap))", "let close = min(gap, PhoneKeyRow.leastGap)"),
    ("M82 a gap short in the line", "cap = max(0, (room - keyboard) / keys)", "cap = max(0, (room + close - keyboard) / keys)"),
    ("M83 the row's own gaps not counted", "let there = max(0, (rowWidth - (caps - 1) * gap) / caps)", "let there = max(0, rowWidth / caps)"),
    ("M84 a word from edge to edge", "static let wordAir: CGFloat = 3", "static let wordAir: CGFloat = 0"),
    ("M85 a word that never shrinks", "static let wordShrink: CGFloat = 0.75", "static let wordShrink: CGFloat = 0.8"),
    # K9 the words.
    ("M49 the switch named otherwise", "static let title = String(localized: \"Arrow Keys\")", "static let title = \"Arrows\""),
    ("M50 the group named otherwise", "static let group = String(localized: \"Keys\")", "static let group = \"Key Row\""),
    ("M51 the footnote without the swipe", " Swipe the row to reach them.\"", "\""),
    # The dots under the whole row's middle (2026-12-24).
    ("M-dots the dots under the sliding line's own middle", "var dotsShift: CGFloat { (strip.capWidth + strip.gap) / 2 }", "var dotsShift: CGFloat { 0 }"),
    ("M-dots2 the dots a whole cap over", "var dotsShift: CGFloat { (strip.capWidth + strip.gap) / 2 }", "var dotsShift: CGFloat { strip.capWidth + strip.gap }"),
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
