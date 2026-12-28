"""Mutants of native touch's pure files: each changes one file in one place, is compiled with the check by build.sh and must
make the check fail. usage: mutants.py WORKTREE; MUTANTS_TEXT=1 only says whether each pattern still matches; MUTANTS_ONLY and
MUTANTS_JOBS as gamepad-host's."""
import concurrent.futures, os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
P = "Sources/SillHost/NativeTouchPolicy.swift"
R = "Sources/SillHost/TouchscreenReports.swift"
W = "Sources/StreamProtocol/NativeTouch.swift"
B = "Sources/SillHost/NativeTouchTitleBar.swift"
D = "iOSClient/NativeTouchStroke.swift"
T = "iOSClient/PointerPresence.swift"
MUTANTS = [
    # The message
    ("eleven fingers", W, "(1...NativeTouch.fingers).contains(t.id)", "(1...11).contains(t.id)"),
    ("a finger numbered 0", W, "(1...NativeTouch.fingers).contains(t.id)", "(0...NativeTouch.fingers).contains(t.id)"),
    ("a number twice taken", W, ", Set(touches.map(\\.id)).count == touches.count else", " else"),
    ("a place that is no number taken", W, "t.x.isFinite, t.y.isFinite,", "t.y.isFinite,"),
    ("an end it does not know taken", W, "t.end == nil || t.end == Finger.up || t.end == Finger.cancel", "t.end != \"\""),
    ("nothing said is a message", W, "        guard on != nil || touches != nil else { return nil }\n", ""),
    ("the Mac waits less than a repeat", W, "silence = 0.7", "silence = 0.09"),
    # The reports
    ("a hand, not a finger, on the lift", R, "case .lifted: r.append(0b0100)", "case .lifted: r.append(0)"),
    ("a hand, not a finger, down", R, "case .down: r.append(0b0111)", "case .down: r.append(0b0011)"),
    ("a cancel that is only a touch", R, "case .cancelled: r.append(0b1111)", "case .cancelled: r.append(0b0111)"),
    ("a lift still in range", R, "case .lifted: r.append(0b0100)", "case .lifted: r.append(0b0110)"),
    ("X and Y in each other's place", R, "r += le16(units(f.x)) + le16(units(f.y))", "r += le16(units(f.y)) + le16(units(f.x))"),
    ("no count", R, "r.append(UInt8(list.count))", "r.append(0)"),
    ("the descriptor without Untouch", R, "0x09, 0x47, 0x09, 0x34,", "0x09, 0x47, 0x09, 0x33,"),
    ("a place past the display's edge", R, "min(1, max(0, v.isNaN ? 0 : v))", "max(0, v.isNaN ? 0 : v)"),
    # Whether there can be one
    ("a device still asking after off and on", P, "refused = []; asking = []", "refused = []"),
    ("offered with the switch off", P, "{ on && takes(macOS: v) && entitled }", "{ takes(macOS: v) && entitled }"),
    ("offered on an older macOS", P, "{ on && takes(macOS: v) && entitled }", "{ on && entitled }"),
    ("offered without Apple's approval", P, "{ on && takes(macOS: v) && entitled }", "{ on && takes(macOS: v) }"),
    ("the hidden switch over Settings'", P, "{ saved == nil ? former : nil }", "{ former }"),
    ("the hidden switch forgotten unread", P, "{ saved == nil ? former : nil }", "{ nil }"),
    ("the hidden switch's no taken for a yes", P, "{ saved == nil ? former : nil }", "{ saved == nil ? former.map { _ in true } : nil }"),
    ("on without its switch", P, "        if !mac.on { return .off }\n", ""),
    ("on macOS 27.2", P, "static let macOS = (major: 27, minor: 3)", "static let macOS = (major: 27, minor: 2)"),
    ("without the approval", P, "        if !mac.entitled { return .notApproved }\n", ""),
    ("without Accessibility", P, "        if !mac.accessibility { return .noAccessibility }\n", ""),
    ("a lock keeps the finger", P, "return (locked ? takeBack() : []) + settle()", "return settle()"),
    ("for another user", P, "        if mac.lock == .offConsole { return .otherUser }\n", ""),
    ("on a darkened screen", P, "        if mac.dark { return .darkened }\n", ""),
    ("with nothing shown", P, "        if !shown { return .nothingShown }\n", ""),
    ("a label that is no UUID", P, ", UUID(uuidString: target.uuid) != nil else { return .noDisplay }", " else { return .noDisplay }"),
    ("on a turned display", P, "        if target.rotation.truncatingRemainder(dividingBy: 360) != 0 { return .turned }\n", ""),
    ("asked again where macOS refused", P, "        if refused.contains(target.uuid) { return .refused }\n", ""),
    # Where a finger lands
    ("the frame taken for the display", P, "let px = Double(rect.minX) + InputLanding.unit(x) * Double(rect.width)", "let px = InputLanding.unit(x) * Double(rect.width)"),
    ("the display's own place forgotten", P, "(py - Double(target.bounds.minY)) / Double(target.bounds.height)", "py / Double(target.bounds.height)"),
    ("a finger landing off the display lands at its edge", P, "        if landing, fx < 0 || fx > 1 || fy < 0 || fy > 1 { return nil }\n", ""),
    ("one moving off it is gone", P, "        if landing, fx < 0", "        if fx < 0"),
    ("scaled to the backing before the test", P, "static let spansBacking = false", "static let spansBacking = true"),
    ("the backing upside down", P, "Double(t.pixels.height / t.backing.height)", "Double(t.backing.height / t.pixels.height)"),
    # The touchscreen
    ("made before a device asks", P, "no == nil && !asking.isEmpty ? target?.key : nil", "no == nil ? target?.key : nil"),
    ("a display made again keeps the old touchscreen", P, 'var key: String { "\\(displayID) \\(uuid)" }', "var key: String { uuid }"),
    ("ready before macOS took it", P, "isReady ? NativeTouch.ready : NativeTouch.can", "screen != .none ? NativeTouch.ready : NativeTouch.can"),
    ("a refusal forgotten", P, "        refused.insert(asked.uuid)\n", ""),
    ("a refusal kept for good", P, "refused = []; asking = []", "asking = []"),
    ("an answer about another display taken", P, "guard screen == .making(asked.key) else { return [] }", "guard screen != .none else { return [] }"),
    ("the touchscreen goes under a finger", P, "out += takeBack() + [.remove]; screen = .none", "out += [.remove]; screen = .none"),
    ("the reason said each time", P, "        if no != lineSaid, no != .nothingShown {", "        if no != .nothingShown {"),
    ("a line for nothing shown", P, "        if no != lineSaid, no != .nothingShown {", "        if no != lineSaid {"),
    ("gone, said while another is being made", P, "        guard screen == .none else { return nil }\n", ""),
    ("gone, said beside its reason", P, "        case .some: return nil\n", "        case .some(let no): return no.words\n"),
    ("gone for want of a device, said to be Sill's quitting", P, '(asking.isEmpty ? "no device', '(!asking.isEmpty ? "no device'),
    ("gone with nothing shown, not said", P, 'case .nothingShown?: return "Native Touch: the touchscreen is gone: " + NativeTouchPolicy.No.nothingShown.words', "case .nothingShown?: return nil"),
    ("a device that leaves said to ask", P, '(on ? "asks for it."', '(!on ? "asks for it."'),
    ("Sill quits with the touchscreen there", P, "        return back + [.remove]\n", "        return back\n"),
    # The fingers
    ("the same fingers reported again", P, "        guard !next.isEmpty, next != was", "        guard !next.isEmpty, true || next != was"),
    ("a cancel that is a lift", P, "f.end == TouchFrame.Finger.up ? .lifted : .cancelled", "true ? .lifted : .cancelled"),
    ("a cancel never lifted", P, "        return [.report(next)] + (cancels ?", "        return [.report(next)] + (false ?"),
    ("one lifting lifted twice", P, ".filter { $0.state != .lifted || wasCancelled($0.id, next) }", ""),
    ("a finger no longer named stays", P, "for (id, was) in down where !here.contains(id) {", "for (id, was) in down where false && !here.contains(id) {"),
    ("one off the display lands as it slides on", P, "                    outside.insert(f.id)\n", ""),
    ("one off the display for good", P, "            if f.end != nil { outside.remove(f.id) }\n        }\n        outside.formIntersection(here)\n", "        }\n"),
    ("two devices at once", P, "        if let owner, owner != session {", "        if let owner, owner != session, false {"),
    ("a second device's finger lands when the first is gone", P, "        if let owner, owner != session {\n            if !left { barred.insert(session) }\n", "        if let owner, owner != session {\n"),
    ("a finger from before it was ready", P, "            if !left { barred.insert(session) }\n            return []\n        }\n        if let owner", "            return []\n        }\n        if let owner"),
    # A landing that waits for the touchscreen
    ("the first touch after the display changed is lost", P, "            if waits(fingers, from: session, in: rect, at: now) { return [] }\n", ""),
    ("what waited is never played", P, " + settle() + played(at: now)", " + settle()"),
    ("a finger waits for good", P, "guard now - w.since <= Self.patience else { forgetWaiting(); return [] }", "guard true else { return [] }"),
    ("a finger resting waits for good", P, "guard now - w.since <= Self.patience else { waiting = nil; return false }", ""),
    ("the landing forgotten for the move", P, "w.frames.suffix(2).map(\\.fingers)\n        if two.count == 2, ", "w.frames.suffix(1).map(\\.fingers)\n        if "),
    ("a second finger's landing forgotten for its move", P, "(two + [fingers])", "([two[1]] + [fingers])"),
    ("every move waits", P, "            w.frames.removeLast()\n", ""),
    ("a second device's fingers wait with the first's", P, "        guard w.session == session else { return false }\n", ""),
    ("a lift alone waits", P, "            guard !Self.left(fingers) else { return false }\n", ""),
    ("what waited goes to the next picture", P, "        forgetWaiting()\n        owner = nil\n", "        owner = nil\n"),
    ("a finger that waited in vain lands after all", P, "!Self.left(last.fingers) { barred.insert(w.session) }", "!Self.left(last.fingers) { _ = w }"),
    ("a finger waits though its device left", P, "owner == session || waiting?.session == session", "owner == session"),
    ("one that waits is not known to be there", P, ".union(waiting.map { [$0.session] } ?? [])", ""),
    ("another user, before the lock was read", P, "        if !mac.lockRead { return .lockUnread }\n", ""),
    ("the lock's reading passes unseen", P, " && a.lockRead == b.lockRead", ""),
    ("a finger taken back lands again", P, "        if let owner { barred.insert(owner) }\n", ""),
    ("barred for good", P, "            if left { barred.remove(session) }\n", ""),
    ("a device that asks afresh is still barred", P, "if asking.insert(session).inserted { barred.remove(session) }", "asking.insert(session)"),
    ("taken back with no lift", P, "return [.report(held), .report(held.map(lifted))]", "return [.report(held)]"),
    ("taken back as a tap", P, "var r = r; r.state = .cancelled; return r }\n        down = [:]", "var r = r; r.state = .lifted; return r }\n        down = [:]"),
    ("a quiet device's finger stays", P, "        guard !down.isEmpty, now - heardAt >= NativeTouch.silence else { return [] }", "        guard false else { return [] }"),
    ("the quiet counted from the landing", P, "        heardAt = now\n", "        if down.isEmpty { heardAt = now }\n"),
    ("a display of another size keeps the finger", P, "return (moved ? takeBack() : []) + settle()", "return settle()"),
    ("a device that leaves keeps its finger", P, "        let back = holds(session) ? takeBack() : []\n        asking.remove(session)\n        barred", "        let back: [Effect] = []\n        asking.remove(session)\n        barred"),
    ("a device whose mode changes keeps its finger", P, "let back = !on && holds(session) ? takeBack() : []", "let back: [Effect] = []"),
    # The device
    ("fingers before the touchscreen is there", D, "mode == .native && mac == NativeTouch.ready", "mode == .native && (mac ?? 0) >= NativeTouch.can"),
    ("fingers in Direct Touch", D, "mode == .native && mac == NativeTouch.ready", "mac == NativeTouch.ready"),
    ("asked for in another app", D, "mac != nil && connected && inFront", "mac != nil && connected"),
    ("asked of a Mac that has none", D, "mode == .native && mac != nil && connected", "mode == .native && connected"),
    ("a number used again at once", D, "        last = id\n", ""),
    ("an eleventh finger takes a number in use", D, ".first(where: { !taken.contains($0) }) else { return nil }", ".first else { return nil }"),
    ("a move that is none sent", D, "if now != was { down[touch] = now; changed = true }", "down[touch] = now; changed = true"),
    ("a finger that leaves without a word", D, "        gone.end = cancelled ? Finger.cancel : Finger.up\n", ""),
    # A touch the device cancelled, and the log's counts
    ("a tap said to be cancelled", P, "        if next.contains(where: { $0.state == .lifted }) { stroke.left = true }\n", ""),
    ("a cancelled touch said of one that never landed", P, "left && stroke.landed && !stroke.left", "left && !stroke.left"),
    ("said while a finger is still down", P, "left && stroke.landed && !stroke.left", "cancels && stroke.landed && !stroke.left"),
    ("one lift silences every later cancel", P, "        if left { stroke = (false, false) }\n", ""),
    ("a finger no longer named taken for the device's cancel", P, "            cancels = true\n            stroke.left = true\n", "            cancels = true\n"),
    ("a cancel counted as a lift too", P, "if down.remove(f.id) != nil { n.lifted += 1 }", "n.lifted += 1"),
    ("a landing counted at each report", P, "if down.insert(f.id).inserted { n.landed += 1 }", "down.insert(f.id); n.landed += 1"),
    ("a cancel left out of the line", D, "(cancelled ? \"CANCELLED by iOS\" : \"lifted\")", "\"lifted\""),
    ("a touch before the touchscreen called native", D, "        if begins(mode: mode, mac: mac) { return nil }\n", "        if mode == .native, mac != nil { return nil }\n"),
    ("iOS's cancel sent as a lift", D, "cancelled ? Finger.cancel : Finger.up", "Finger.up"),
    # A finger at a window's top
    ("a click unless told otherwise", B, "way.flatMap(Way.init(rawValue:)) ?? .touch", "way.flatMap(Way.init(rawValue:)) ?? .click"),
    ("a cure unless told otherwise", B, "cure.flatMap(Cure.init(rawValue:)) ?? .off", "cure.flatMap(Cure.init(rawValue:)) ?? .click"),
    ("any depth taken", B, "points.isFinite && (1...200).contains(points) ? points : NativeTouchTitleBar.points", "points"),
    ("the test hook on a real Mac", B, 'guard synthetic, let v = env["SILL_TEST_TITLE_BAR"]', 'guard let v = env["SILL_TEST_TITLE_BAR"]'),
    ("the strip from the display's top", B, "let d = Double(point.y - window.minY)", "let d = Double(point.y)"),
    ("the whole window is the strip", B, "return d < points ? d : nil", "return d"),
    ("the strip beside the window too", B, "        guard window.contains(point) else { return nil }\n", ""),
    ("a window's button clicked, not touched", B, "way == .click && !on.isLight", "way == .click"),
    ("a touch wherever the buttons were not read", B, "way == .click && !on.isLight", "way == .click && on == .nothing"),
    ("every top a click", B, "way == .click && !on.isLight", "!on.isLight"),
    ("a button's edge does not count", B, "f.insetBy(dx: -lightMargin, dy: -lightMargin)", "f"),
    ("a wide margin", B, "static let lightMargin = 4.0", "static let lightMargin = 5.0"),
    ("the last button near enough", B, "if away < found?.away ?? .infinity {", "if true {"),
    ("a button without a size", B, "f.width > 0, f.height > 0, f.insetBy", "f.insetBy"),
    ("asked at every landing", B, "        guard min(point.x - window.minX, window.maxX - point.x) < lightReach else { return .nothing }\n", ""),
    ("the buttons at the left alone", B, "min(point.x - window.minX, window.maxX - point.x) < lightReach", "point.x - window.minX < lightReach"),
    ("buttons not read are none", B, "guard let lights = lights() else { return .unread }", "guard let lights = lights() else { return .nothing }"),
    ("not read, and not said", B, 'on == .unread ? "; where', 'on == .nothing ? "; where'),
    ("a tap on a button does not say which", B, 'place = ", on its \\(light.rawValue) button"', 'place = ""'),
    ("another window's buttons, of its size", B, "abs(a.minX - b.minX) <= 4 && abs(a.minY - b.minY) <= 4 && ", ""),
    ("another window's buttons, at its place", B, " && abs(a.width - b.width) <= 4 && abs(a.height - b.height) <= 4", ""),
    ("a press before the finger moved", B, ") > slop {", ") >= 0 {"),
    ("a drag down the frame unseen", B, "hypot((f.x - start.x) * Double(picture.width), (f.y - start.y) * Double(picture.height))", "abs((f.x - start.x) * Double(picture.width))"),
    ("a drag from where the finger is", B, "[.pointer(.move, x: start.x, y: start.y), .pointer(.leftDown, x: start.x, y: start.y)]\n", "[.pointer(.move, x: f.x, y: f.y), .pointer(.leftDown, x: f.x, y: f.y)]\n"),
    ("a drag never lets go", B, "        return [.pointer(.leftUp, x: last.x, y: last.y)]", "        return []"),
    ("a drag lets go twice", B, "        dragging = false\n", ""),
    ("a drag's lift clicks too", B, "        if dragging { return (events + letGo(), .over(.drag)) }\n", "        events += letGo()\n"),
    ("a touch taken back clicks", B, "        guard end == Finger.up else { return ([], .over(nil)) }\n", ""),
    ("a hold clicks", B, "if now - since >= Self.hold {", "if false {"),
    ("another hold than Direct Touch's", B, "static let hold = 0.45", "static let hold = 0.451"),
    ("a second finger changes nothing", B, "if fingers.contains(where: { $0.id != id && $0.end == nil }) {", "if false {"),
    ("a second finger under a drag is a touch", B, "            let up = letGo()\n            return (up, up.isEmpty ? .touches : .barred)", "            let up = letGo()\n            return (up, .touches)"),
    ("another finger named in its place is the end", B, "fingers.contains { $0.end == nil } ? (up.isEmpty ? .touches : .barred) : .over(nil)", ".over(nil)"),
    ("the slop by the looser side", B, "max(picture.width / panel.width, picture.height / panel.height)", "min(picture.width / panel.width, picture.height / panel.height)"),
    ("the slop without an end", B, "min(40, max(slop, slop *", "min(4000, max(slop, slop *"),
    ("HID's buttons said as the session's", B, "\\(Self.words(hid)) (HID)", "\\(Self.words(session)) (HID)"),
    ("a window that moved is said to stay", B, 'window = a == b ? "the window stays"', 'window = a.size == b.size ? "the window stays"'),
    ("a click with a menu open", B, '        if menuOpen { return .none("a menu is open") }\n', ""),
    ("a click on the camera", B, "if let notch, notch.width > 0, needs.minX < notch.maxX, notch.minX < needs.maxX", "if let notch, notch.contains(CGPoint(x: x, y: bar.midY))"),
    ("a click past a full bar", B, '        guard needs.maxX <= bar.maxX else { return .none("the menu bar is full") }\n', ""),
    ("a click by another display's menus", B, "guard menus.allSatisfy({ bar.insetBy(dx: -1, dy: -1).contains(CGPoint(x: $0.midX, y: $0.midY)) }) else", "guard true else"),
    ("a click right of the first menu", B, "guard let last = menus.map(\\.maxX).max()", "guard let last = menus.map(\\.maxX).min()"),
    ("a click where the menus were not read", B, 'else { return .none("the menus of the app in front could not be read") }', "?? bar.minX as CGFloat? else { return .none(\"\") }"),
    ("one place asked about", B, "[p, CGPoint(x: p.x - clear.side, y: p.y), CGPoint(x: p.x + clear.side, y: p.y)]", "[p]"),
    ("Finder made active where the finger was in Finder", B, "if let finder, finder != pid { return finder }", "if let finder { return finder }"),
    ("the same app is the other one", B, "return running.first { $0 != pid }", "return running.first"),
    # Touch Mode
    ("Native Touch where nothing was chosen", T, "guard let raw, !raw.isEmpty else { return .direct }", "guard let raw, !raw.isEmpty else { return offersNative(mac) ? .native : .direct }"),
    ("a third choice with every Mac", T, "offersNative(mac) ? allCases : [.direct, .trackpad]", "allCases"),
    ("Native Touch the first choice", T, "    case direct\n    case native\n    case trackpad\n", "    case native\n    case direct\n    case trackpad\n"),
    ("Native Touch the last choice", T, "    case direct\n    case native\n    case trackpad\n", "    case direct\n    case trackpad\n    case native\n"),
    ("Trackpad before Direct Touch", T, "offersNative(mac) ? allCases : [.direct, .trackpad]", "offersNative(mac) ? allCases : [.trackpad, .direct]"),
    ("Native Touch with a Mac that has none", T, "return mode == .native && !offersNative(mac) ? .direct : mode", "return mode"),
    ("a stray value is Native Touch", T, "TouchMode(rawValue: raw) ?? .direct\n        return", "TouchMode(rawValue: raw) ?? .native\n        return"),
]
if os.environ.get("MUTANTS_TEXT"):
    bad = [m[0] for m in MUTANTS if open(os.path.join(WT, m[1])).read().count(m[2]) != 1]
    print(f"{len(MUTANTS) - len(bad)} of {len(MUTANTS)} patterns match" + "".join("\n  not: " + b for b in bad)); sys.exit(1 if bad else 0)
# MUTANTS_ONLY=<text>[,<text>]: only the mutants of the files whose path holds one of them; MUTANTS_JOBS=<n>: that many at a time.
if os.environ.get("MUTANTS_ONLY"):
    MUTANTS = [m for m in MUTANTS if any(t in m[1] for t in os.environ["MUTANTS_ONLY"].split(","))]


def tried(mutant):
    """Whether the check caught it, and what to say."""
    name, rel, old, new = mutant
    src = open(os.path.join(WT, rel)).read()
    if src.count(old) != 1: return False, f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "c")
        mf = os.path.join(t, os.path.basename(rel)); open(mf, "w").write(src.replace(old, new, 1))
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, f"{os.path.basename(rel)}={mf}"], capture_output=True, text=True,
                       env={**os.environ, "CHECK_OPT": "-Onone"})
        if not os.path.exists(exe): return False, f"{name}: did not compile"
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
        except subprocess.TimeoutExpired:
            return True, f"{name}: caught (timed out)"
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode == 0: return False, f"{name}: SURVIVED"
        return True, f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else r.stdout.strip()[-150:]})"


caught = 0
with concurrent.futures.ThreadPoolExecutor(int(os.environ.get("MUTANTS_JOBS") or 1)) as pool:
    for ok, line in pool.map(tried, MUTANTS):
        caught += ok
        print(line, flush=True)
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
