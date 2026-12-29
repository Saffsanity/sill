"""H3 (docs/pointer-visibility-plan.md) mutants of iOSClient/PointerPresence.swift: each changes it in one
place, is compiled with the check and must make it fail. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
F = os.path.join(WT, "iOSClient/PointerPresence.swift")
MUTANTS = [
    # The sprite
    ("no portrait check", "                guard portrait else { return nil }\n", ""),
    ("the Pencil shown by default", "static let pencilShowsPointerByDefault = false", "static let pencilShowsPointerByDefault = true"),
    ("the Pencil's flip does nothing", "return pencilShowsPointer ? own : nil", "return nil"),
    ("a pen's hover hidden", "            case .penHover:\n                return cursorIsAppOwn ? own : nil\n", "            case .penHover:\n                return nil\n"),
    ("a pen's hover follows Q2", "            case .penHover:\n                return cursorIsAppOwn ? own : nil\n", "            case .penHover:\n                return pencilShowsPointer ? own : nil\n"),
    ("a pen's hover over any cursor", "            case .penHover:\n                return cursorIsAppOwn ? own : nil\n", "            case .penHover:\n                return own\n"),
    ("an app's own cursor by default", "    var cursorIsAppOwn = false\n", "    var cursorIsAppOwn = true\n"),
    ("a mouse in the Mac's shape hidden", "            case .mouse:\n                return own\n", "            case .mouse:\n                return nil\n"),
    ("a mouse in the Mac's shape in portrait alone", "            case .mouse:\n                return own\n", "            case .mouse:\n                return portrait ? own : nil\n"),
    ("a new frame moves the mouse's pointer from under it", "        guard origin != .mouse else { return false }\n", ""),
    ("iPadOS's pointer hidden while nothing streams", "on && overPicture && streaming && !covered", "on && overPicture && !covered"),
    ("iPadOS's pointer hidden under a locked Mac's cover", "on && overPicture && streaming && !covered", "on && overPicture && streaming"),
    ("Use the Mac's Pointer on an iPhone", "{ iPad && !onAMac }", "{ !onAMac }"),
    ("a new frame re-centres a hovering Pencil", "control == .here && own != nil && origin != .penHover && sprite(now: now) != nil",
     "control == .here && own != nil && sprite(now: now) != nil"),
    ("shown while nothing streams", "        guard streaming else { return nil }\n", ""),
    ("the Mac's pointer shown off the stream", "return macInside ? mac : nil", "return mac"),
    ("the trackpad's arrow on any input", "            case .none:\n                return nil\n", "            case .none:\n                return own\n"),
    ("a linger by default", "static let trackpadLingerByDefault: Double? = nil", "static let trackpadLingerByDefault: Double? = 2"),
    ("the linger's end hides it already", "if let ends = lingerEnds, now > ends { return nil }", "if let ends = lingerEnds, now >= ends { return nil }"),
    ("a finger down does not stop the linger", "        if fingersOnTrackpad > 0 {\n            trackpadLiftedAt = nil\n        } else if wasDown {",
     "        if fingersOnTrackpad > 0 {\n        } else if wasDown {"),
    ("a lift without a finger down starts the linger", "        } else if wasDown {\n            trackpadLiftedAt = now", "        } else {\n            trackpadLiftedAt = now"),
    # The key row, and a new frame size
    ("the key row hides the Mac's arrow", "        guard macInside, let mac else { return (nil, .none) }\n        return (mac, .trackpad)\n",
     "        return (nil, .none)\n"),
    ("the key row leaves the pad's old cursor", "        guard control == .elsewhere else { return nil }\n        guard macInside, let mac else",
     "        if true { return nil }\n        guard macInside, let mac else"),
    ("the key row keeps the Mac's arrow off the stream", "guard macInside, let mac else { return (nil, .none) }", "guard let mac else { return (nil, .none) }"),
    ("a new frame re-centres under the Mac's control", "control == .here && own != nil && origin != .penHover && sprite(now: now) != nil", "own != nil && origin != .penHover && sprite(now: now) != nil"),
    ("a new frame re-centres a hidden pointer", "control == .here && own != nil && origin != .penHover && sprite(now: now) != nil", "control == .here && own != nil && origin != .penHover"),
    # Freshness and restatements
    ("`>` for `>=` in freshness", "(seen ?? 0) >= sentOnSession", "(seen ?? 0) > sentOnSession"),
    ("the pending move ignored", "!movePending && (seen ?? 0) >= sentOnSession", "(seen ?? 0) >= sentOnSession"),
    ("no seen counts as fresh", "(seen ?? 0) >= sentOnSession", "(seen ?? Int.max) >= sentOnSession"),
    ("a restatement off the stream", "        guard inside else { return false }\n", ""),
    ("a tolerance of 0.02", "static let restatementTolerance = 0.002", "static let restatementTolerance = 0.02"),
    ("only the anchor is restated", "return anchor.map(near) == true || recent.contains(where: near)", "return anchor.map(near) == true"),
    # The feed
    ("a stale report taken", "        guard PointerPresence.isFresh(seen: seen, sentOnSession: sentOnSession, movePending: movePending) else { return .stale }\n", ""),
    ("no carry-over", "        carrying = control == .here\n        return carrying\n", "        carrying = false\n        return control == .here\n"),
    ("the carry-over outlasts input", "        control = .here\n        carrying = false\n", "        control = .here\n"),
    ("the carry-over outlasts news", "            return .restatement\n        }\n        carrying = false\n", "            return .restatement\n        }\n"),
    ("positions of any age are recent", "recent.filter { now - $0.at <= Self.recentFor }.map(\\.point)", "recent.map(\\.point)"),
    ("a scroll's location is not remembered", "        case .scroll(let p):\n            remember(p, now: now)\n", "        case .scroll:\n            break\n"),
    ("the anchor ignores the Mac's position", "            mac = position\n            anchor = position\n", "            mac = position\n"),
    ("the anchor ignores this device's pointer", "            anchor = p\n            remember(p, now: now)\n", "            remember(p, now: now)\n"),
    ("a scroll moves the anchor", "        case .scroll(let p):\n            remember(p, now: now)\n", "        case .scroll(let p):\n            anchor = p\n            remember(p, now: now)\n"),
    ("a re-seed on every report", "        if tookOver || anchor != anchorBefore { reseeds += 1 }\n", "        reseeds += 1\n"),
    ("a re-seed only on a takeover (the review's case)", "        if tookOver || anchor != anchorBefore { reseeds += 1 }\n",
     "        if tookOver { reseeds += 1 }\n"),
    ("a re-seed only when the anchor moves", "        if tookOver || anchor != anchorBefore { reseeds += 1 }\n",
     "        if anchor != anchorBefore { reseeds += 1 }\n"),
    ("off the stream keeps the arrow", "        macInside = position != nil\n", "        if position != nil { macInside = true }\n"),
    ("news always changes something", "changed: before != (control, mac, macInside)", "changed: true"),
    ("input never says it came here", "        return came\n", "        return false\n"),
    ("tearDown forgets the re-seeds", "        carrying = false\n        recent = []\n", "        carrying = false\n        recent = []\n        reseeds = 0\n"),
    ("tearDown keeps the anchor", "        macInside = false\n        anchor = nil\n", "        macInside = false\n"),
    ("the last 3 s unbounded", "        if recent.count >= Self.recentLimit { recent.removeFirst(recent.count - Self.recentLimit + 1) }\n", ""),
    # The pad
    ("no mid-stroke re-seed", "        guard reseeds != reseedsSeen else { return }\n", "        if true { return }\n"),
    ("a re-seed at every move", "        guard reseeds != reseedsSeen else { return }\n", ""),
    ("a stroke ignores the anchor", "        if let anchor { cursor = Self.clamped(anchor) }\n", ""),
    ("the pad's cursor unclamped", "cursor = Self.clamped(CGPoint(x: Double(cursor.x) + dx, y: Double(cursor.y) + dy))",
     "cursor = CGPoint(x: Double(cursor.x) + dx, y: Double(cursor.y) + dy)"),
    # TouchMode (issue #178)
    ("Native Touch before Direct Touch", "    case direct\n    case native\n    case trackpad\n", "    case native\n    case direct\n    case trackpad\n"),
    ("TouchMode defaults to trackpad", "TouchMode(rawValue: raw) ?? .direct", "TouchMode(rawValue: raw) ?? .trackpad"),
    ("TouchMode read without its case", "TouchMode(rawValue: raw) ?? .direct", "TouchMode(rawValue: raw.lowercased()) ?? .direct"),
    ("TouchMode.showsPointer ignores trackpad mode in landscape", "isPortrait || mode == .trackpad || controllerTrackpad", "isPortrait || controllerTrackpad"),
    ("TouchMode.showsPointer ignores the touch controller's trackpad", "isPortrait || mode == .trackpad || controllerTrackpad", "isPortrait || mode == .trackpad"),
    ("TouchMode.showsPointer ignores portrait in direct mode", "isPortrait || mode == .trackpad || controllerTrackpad", "mode == .trackpad || controllerTrackpad"),
    # Who takes what lands on the picture in Trackpad mode (the review's decision 4)
    ("the Pencil kept by the trackpad over the picture", "arrival == .finger ? .trackpad : .picture", "arrival == .finger || arrival == .pencil ? .trackpad : .picture"),
    ("a connected trackpad's click kept by the trackpad", "arrival == .finger ? .trackpad : .picture", "arrival == .finger || arrival == .pointerClick ? .trackpad : .picture"),
    ("the pointer's hover kept by the trackpad", "arrival == .finger ? .trackpad : .picture", "arrival == .finger || arrival == .hover ? .trackpad : .picture"),
    ("the pointer's scroll kept by the trackpad", "arrival == .finger ? .trackpad : .picture", "arrival == .finger || arrival == .scroll ? .trackpad : .picture"),
    ("a trackpad's pinch kept by the trackpad", "arrival == .finger ? .trackpad : .picture", "arrival == .finger || arrival == .transform ? .trackpad : .picture"),
    ("a finger handed on to the picture", "arrival == .finger ? .trackpad : .picture", "arrival == .pencil ? .trackpad : .picture"),
    # The Settings panel's words
    ("the footnote's iPad sentence on an iPhone", '(device == "iPad" ? sentenceGap + String(localized: "The Apple Pencil', '(device != "" ? sentenceGap + String(localized: "The Apple Pencil'),
    ("the footnote's iPad sentence on no device", '(device == "iPad" ? sentenceGap + String(localized: "The Apple Pencil', '(device == "iPadOS" ? sentenceGap + String(localized: "The Apple Pencil'),
    ("the footnote without the pinch", '            + sentenceGap + String(localized: "In Trackpad mode, a pinch doesn’t zoom the picture.")\n', ''),
    ("the footnote without the Mac's name", "works as \\(mac)’s trackpad", "works as the Mac’s trackpad"),
    ("the footnote's two-finger tap left out", "tap to click, tap with two fingers to right-click, touch", "tap to click, touch"),
    # Where Touch Mode meets a Mac (2026-11-30): not offered there
    ("Touch Mode offered on a Mac", "static func offered(isiOSAppOnMac: Bool) -> Bool { !isiOSAppOnMac }",
     "static func offered(isiOSAppOnMac: Bool) -> Bool { true }"),
    ("Touch Mode offered on a Mac alone", "static func offered(isiOSAppOnMac: Bool) -> Bool { !isiOSAppOnMac }",
     "static func offered(isiOSAppOnMac: Bool) -> Bool { isiOSAppOnMac }"),
    # Where Touch Mode meets Hold, Then Drag and Follow the Pointer (2026-11-30): Direct Touch's rows
    ("Native Touch says nothing under Hold, Then Drag", 'case .native: String(localized: "In Native Touch, \\(mac) decides what a touch does.")', "case .native: nil"),
    ("Native Touch's sentence with every Mac", "(native ? nativeNote", "(true ? nativeNote"),
    ("Native Touch's sentences first", '        String(localized: "Direct Touch: tap what you want to click.") + sentenceGap\n            + (native ? nativeNote', '        (native ? nativeNote'),
    ("no badge for Native Touch", "case .native: Self.experimental", "case .native: nil"),
    ("no badge for Direct Touch", "case .direct: Self.recommended", "case .direct: nil"),
    ("Trackpad recommended too", "case .trackpad: nil\n        }\n    }\n    static let recommended", "case .trackpad: Self.recommended\n        }\n    }\n    static let recommended"),
    ("Recommended in another word", 'static let recommended = String(localized: "Recommended")', 'static let recommended = String(localized: "Best")'),
    ("the badge in another word", 'static let experimental = String(localized: "Experimental")', 'static let experimental = String(localized: "Beta")'),
    ("the way out by a mode that is no mouse", "just switch Touch Mode to Trackpad, click", "just switch Touch Mode to Native Touch, click"),
    ("no reason for Recommended", "case .direct: (Self.whyRecommended, [Self.easiest])", "case .direct: nil"),
    ("a reason with no badge", "[Self.nativeNote(mac: mac), Self.stillNew, Self.whenTouchesStop])\n        case .trackpad: nil",
     "[Self.nativeNote(mac: mac), Self.stillNew, Self.whenTouchesStop])\n        case .trackpad: (Self.whyRecommended, [])"),
    ("Experimental without the way out", "Self.stillNew, Self.whenTouchesStop]", "Self.stillNew]"),
    ("Experimental without what it is", "[Self.nativeNote(mac: mac), Self.stillNew", "[Self.stillNew"),
    ("the badges' reasons swapped", "case .direct: (Self.whyRecommended,", "case .direct: (Self.whyExperimental,"),
    ("the way on by a mode that is no click", "For those, just choose Direct Touch.", "For those, just choose Native Touch."),
    ("Direct Touch's rows act in Trackpad mode too", "static func directTouchRowsAct(_ mode: TouchMode) -> Bool { mode == .direct }",
     "static func directTouchRowsAct(_ mode: TouchMode) -> Bool { true }"),
    ("Direct Touch's rows act in Trackpad mode alone", "static func directTouchRowsAct(_ mode: TouchMode) -> Bool { mode == .direct }",
     "static func directTouchRowsAct(_ mode: TouchMode) -> Bool { mode == .trackpad }"),
    ("Hold, Then Drag's line in Trackpad mode says a hold right-clicks", "touch and hold, then drag, always drags, as on a trackpad.",
     "touch and hold right-clicks, as on a trackpad."),
    ("Follow the Pointer's line in Trackpad mode without the pinch", "\"In Trackpad mode, a pinch doesn’t zoom the picture, so it has nothing to follow.\"",
     "\"In Trackpad mode, it has nothing to follow.\""),
    # Trackpad Speed (issues #86 and #428; PR #172)
    ("a stored number ignored", "        guard let number = Double(raw), number.isFinite else { return standard }\n", "        guard let number = Double(raw), number < -9 else { return standard }\n"),
    ("the five steps' words forgotten", "        if let step = steps[raw] { return TrackpadSpeed(tenths: step) }\n", ""),
    ("Fast stands at 1.3×", '"fast": 14', '"fast": 13'),
    ("Slow stands at 0.7×", '"slow": 8', '"slow": 7'),
    ("a word read without its case", "        if let step = steps[raw] {", "        if let step = steps[raw.lowercased()] {"),
    ("the default slow", "static let standard = TrackpadSpeed(tenths: 10)", "static let standard = TrackpadSpeed(tenths: 8)"),
    ("up to 2.0×", "static let range: ClosedRange<Int> = 5...18", "static let range: ClosedRange<Int> = 5...20"),
    ("a stored number not kept in the range before the Int", "let kept = min(max(number, Double(range.lowerBound) / 10), Double(range.upperBound) / 10)", "let kept = number"),
    ("no detent", "static let detent = 0.04", "static let detent = 0.0"),
    ("a wide detent", "static let detent = 0.04", "static let detent = 0.08"),
    ("the slider one even run, 1.0× off its middle", "return t <= middle ? 0.5 * (t - low) / (middle - low) : 0.5 + 0.5 * (t - middle) / (high - middle)", "return (t - low) / (high - low)"),
    ("a place read down to the tenth below", "self.init(tenths: Int(t.rounded()))", "self.init(tenths: Int(t))"),
    ("a place off the slider not kept on it", "let p = min(max(position, 0), 1)", "let p = position * 1.02"),
    ("VoiceOver's step two tenths", "tenths + (up ? 1 : -1)", "tenths + (up ? 2 : -2)"),
    ("a fast finger over 1.0× not felt", "return a != 0 && (b == 0 || (a < 0) != (b < 0))", "return a != 0 && b == 0"),
    ("felt while leaving 1.0×", "return a != 0 && (b == 0 || (a < 0) != (b < 0))", "return b == 0 || (a < 0) != (b < 0)"),
    ("1.0×'s travel not the pad's own", "var travel: CGFloat { 1.25 * CGFloat(tenths) / 10 }", "var travel: CGFloat { 1.2 * CGFloat(tenths) / 10 }"),
    ("the speed not in the travel", "var travel: CGFloat { 1.25 * CGFloat(tenths) / 10 }", "var travel: CGFloat { 1.25 }"),
    ("the number without its sign", 'var label: String { raw + "×" }', "var label: String { raw }"),
    ("the speed ignored across", "return CGPoint(x: dx / width * travel, y: dy / ySpan * travel)", "return CGPoint(x: dx / width * 1.25, y: dy / ySpan * travel)"),
    ("the speed ignored down", "return CGPoint(x: dx / width * travel, y: dy / ySpan * travel)", "return CGPoint(x: dx / width * travel, y: dy / ySpan * 1.25)"),
    ("down measured by the width", "return CGPoint(x: dx / width * travel, y: dy / ySpan * travel)", "return CGPoint(x: dx / width * travel, y: dy / width * travel)"),
    ("the speed squared (an acceleration)", "return CGPoint(x: dx / width * travel, y: dy / ySpan * travel)", "return CGPoint(x: dx * abs(dx) / width * travel, y: dy / ySpan * travel)"),
    ("a pad with no size moves", "        guard width > 0, ySpan > 0 else { return .zero }\n", "        guard width != 0, ySpan != 0 else { return .zero }\n"),
    ("the footnote without Trackpad mode", 'TouchMode.offered(isiOSAppOnMac: isiOSAppOnMac)\n            ? String(localized: ', 'false\n            ? String(localized: '),
    ("the footnote's iPad sentence on a Mac", 'device == "iPad" && !isiOSAppOnMac ?', 'device == "iPad" ?'),
    ("the footnote's iPad sentence on an iPhone", 'device == "iPad" && !isiOSAppOnMac ?', '!isiOSAppOnMac ?'),
]
caught = 0
for name, old, new in MUTANTS:
    src = open(F, encoding="utf-8").read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        mf = os.path.join(t, "PointerPresence.swift"); open(mf, "w", encoding="utf-8").write(src.replace(old, new, 1))
        exe = os.path.join(t, "c")
        b = subprocess.run(["swiftc", "-O", mf, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
        if b.returncode != 0 or not os.path.exists(exe):
            print(f"{name}: did not compile\n{b.stderr[:400]}"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=300)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({failed[0][:100] if failed else f'exit status {r.returncode}'})")
        else:
            print(f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
