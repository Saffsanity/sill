"""Mutants of StatsForNerds.swift, MicrophoneLevel.swift and MicrophoneMeter.swift (iOSClient): each changes one in one place and must make the check (main.swift) fail.
A mutant that does not compile counts as not caught. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "stats-for-nerds")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/StatsForNerds.swift")
L, W = (os.path.join(ROOT, "iOSClient", n) for n in ("MicrophoneLevel.swift", "MicrophoneMeter.swift"))
# A mutant is (name, old, new) of StatsForNerds.swift, or (name, old, new, file).
MUTANTS = [
    # A Mac's figures (the security review of 2026-12-21)
    ("N1 any finite figure turned into a whole number", "        guard v.isFinite, abs(v) < most else { return \"–\" }\n", "        guard v.isFinite else { return \"–\" }\n"),
    ("N2 only large positive ones refused", "        guard v.isFinite, abs(v) < most else { return \"–\" }\n", "        guard v.isFinite, v < most else { return \"–\" }\n"),
    ("N3 megabits of any size", "        guard v.isFinite, v > 0, v < most else { return \"0\" }\n", "        guard v.isFinite, v > 0 else { return \"0\" }\n"),
    ("N4 jitter of any size", "        return j.isFinite && j < most ? Int(j.rounded()) : nil\n", "        return j.isFinite ? Int(j.rounded()) : nil\n"),
    # HDR
    ("H1 how bright the screen goes left out", "        if let room = f.room { picture.append(Row(text: room, spoken: room.replacingOccurrences(of: \"×\", with: \" times\"))) }\n", ""),
    ("H2 its × spoken as by", "spoken: room.replacingOccurrences(of: \"×\", with: \" times\")", "spoken: room.replacingOccurrences(of: \"×\", with: \" by \")"),
    # The ask
    ("A1 asked again every list", "        guard wanted != asked else { return (asked, .none) }\n", ""),
    ("A2 a stop to a Mac that does not read it", "        return (false, hostSends ? .stop : .none)\n", "        return (false, .stop)\n"),
    ("A3 asks an older Mac", "        let wanted = hostSends && switchOn\n", "        let wanted = switchOn\n"),
    ("A4 on by default", "    static let defaultOn = false\n", "    static let defaultOn = true\n"),
    ("A5 the panel by default", "    static func size(_ raw: String?) -> Size { raw == Size.full.rawValue ? .full : .compact }\n",
     "    static func size(_ raw: String?) -> Size { raw == Size.compact.rawValue ? .compact : .full }\n"),
    # Placement
    ("P1 no inset", "    static let inset: CGFloat = 8\n", "    static let inset: CGFloat = 0\n"),
    ("P2 no gap", "    static let gap: CGFloat = 4\n", "    static let gap: CGFloat = 0\n"),
    ("P3 top right first", "    enum Corner: CaseIterable, Equatable { case topLeading, topTrailing, bottomLeading, bottomTrailing }\n",
     "    enum Corner: CaseIterable, Equatable { case topTrailing, topLeading, bottomLeading, bottomTrailing }\n"),
    ("P4 never narrower than wanted", "        let width = min(wanted.width, usable.width)\n", "        let width = wanted.width\n"),
    ("P5 a block reaching over the top ignored", "                for b in column where b.maxY > usable.minY { limit = min(limit, b.minY) }\n",
     "                for b in column where b.minY > usable.minY { limit = min(limit, b.minY) }\n"),
    ("P6 a block reaching under the bottom ignored", "                for b in column where b.minY < usable.maxY { limit = max(limit, b.maxY) }\n",
     "                for b in column where b.maxY < usable.maxY { limit = max(limit, b.maxY) }\n"),
    ("P7 the height never cut by a block below", "                for b in column where b.maxY > usable.minY { limit = min(limit, b.minY) }\n", ""),
    ("P8 the height never cut by a block above", "                for b in column where b.minY < usable.maxY { limit = max(limit, b.maxY) }\n", ""),
    ("P9 the column by the left edge only", "            let column = blocks.map { $0.insetBy(dx: -gap, dy: -gap) }.filter { $0.maxX > x && $0.minX < x + width }\n",
     "            let column = blocks.map { $0.insetBy(dx: -gap, dy: -gap) }.filter { $0.maxX > x }\n"),
    ("P10 the least height not kept", "                if height >= minHeight, height > 0 { return CGRect(x: x, y: usable.minY, width: width, height: height) }\n",
     "                if height > 0 { return CGRect(x: x, y: usable.minY, width: width, height: height) }\n"),
    ("P11 the bottom corner from the top", "                if height >= minHeight, height > 0 { return CGRect(x: x, y: usable.maxY - height, width: width, height: height) }\n",
     "                if height >= minHeight, height > 0 { return CGRect(x: x, y: usable.minY, width: width, height: height) }\n"),
    ("P12 the least width not kept", "        guard width >= minWidth, width > 0 else { return nil }\n", "        guard width > 0 else { return nil }\n"),
    ("P13 empty rectangles kept off", "        let blocks = keepOff.filter { !$0.isNull && !$0.isEmpty && $0.width.isFinite && $0.height.isFinite }\n",
     "        let blocks = keepOff.filter { !$0.isNull }\n"),
    ("P14 the area's own size, no inset, for the height", "                let height = min(wanted.height, limit - usable.minY)\n",
     "                let height = min(wanted.height, limit - area.minY)\n"),
    ("P15 trailing corners at the leading edge", "            let x = leading ? usable.minX : usable.maxX - width\n", "            let x = usable.minX\n"),
    # Where no corner has room: the bands (the touch controller, #548) and the panel's tighter least height
    ("B1 no bands", "        for x in bandColumns(width: width, usable: usable, blocks: blocks) {\n", "        for x in [CGFloat]() {\n"),
    ("B2 no column at the left edge", "        ([usable.minX] + blocks.map { $0.maxX + gap })", "        (blocks.map { $0.maxX + gap })"),
    ("B3 the first column's band, not the best", "else { continue }\n            if let b = best, !better(r, than: b) { continue }\n", "else { continue }\n            if best != nil { continue }\n"),
    ("B4 a band starting inside a rectangle", "        for y in starts where !column.contains(where: { $0.minY <= y && $0.maxY > y }) {\n", "        for y in starts {\n"),
    ("B5 a band never cut below", "            for b in column where b.minY > y { limit = min(limit, b.minY) }\n", ""),
    ("B6 a band's least height not kept", "            guard height >= minHeight, height > 0 else { continue }\n", "            guard height > 0 else { continue }\n"),
    ("B7 a band's column without the gap", "        let column = blocks.map { $0.insetBy(dx: -gap, dy: -gap) }.filter { $0.minX < x + width - 0.0001 && $0.maxX > x + 0.0001 }\n",
     "        let column = blocks.filter { $0.minX < x + width - 0.0001 && $0.maxX > x + 0.0001 }\n"),
    ("B8 bands only from the top", "        let starts = ([usable.minY] + column.map(\\.maxY).filter { $0 > usable.minY && $0 < usable.maxY }).sorted()\n",
     "        let starts = [usable.minY]\n"),
    ("B9 the bands before the corners", "        for corner in Corner.allCases {\n", "        if let r = bandColumns(width: width, usable: usable, blocks: blocks).lazy.compactMap({ band(x: $0, width: width, wanted: wanted.height, minHeight: minHeight, usable: usable, blocks: blocks) }).first { return r }\n        for corner in Corner.allCases {\n"),
    ("B10 no columns beside the rectangles", "        ([usable.minX] + blocks.map { $0.maxX + gap })", "        ([usable.minX])"),
    ("B11 the rightmost of equals", "        return a.minX < b.minX - e\n", "        return a.minX > b.minX + e\n"),
    ("B12 a column past the area's right edge", "{ $0 >= usable.minX && $0 + width <= usable.maxX }", "{ $0 >= usable.minX }"),
    ("B13 a column's first band, not its best", "height: height)\n            if let b = best, !better(r, than: b) { continue }\n", "height: height)\n            if best != nil { continue }\n"),
    ("B14 the shorter first", "        if abs(a.height - b.height) > e { return a.height > b.height }\n", "        if abs(a.height - b.height) > e { return a.height < b.height }\n"),
    ("B15 the lower first", "        if abs(a.minY - b.minY) > e { return a.minY < b.minY }\n", "        if abs(a.minY - b.minY) > e { return a.minY > b.minY }\n"),
    ("B16 the height not weighed", "        if abs(a.height - b.height) > e { return a.height > b.height }\n", ""),
    ("T1 no tighter panel", "            ?? place(wanted: wanted, minHeight: panelTight, minWidth: minWidth, area: area, keepOff: keepOff)\n", "\n"),
    ("T2 the tighter panel first", "        place(wanted: wanted, minHeight: panelLeast, minWidth: minWidth, area: area, keepOff: keepOff)\n            ?? place(wanted: wanted, minHeight: panelTight, minWidth: minWidth, area: area, keepOff: keepOff)\n",
     "        place(wanted: wanted, minHeight: panelTight, minWidth: minWidth, area: area, keepOff: keepOff)\n            ?? place(wanted: wanted, minHeight: panelLeast, minWidth: minWidth, area: area, keepOff: keepOff)\n"),
    ("T3 a tighter panel of 60", "    static let panelTight: CGFloat = 88\n", "    static let panelTight: CGFloat = 60\n"),
    # The words and the copy
    ("W1 the Mac's name copied", "            let rows = section.rows.filter { !$0.named }\n", "            let rows = section.rows\n"),
    ("W2 the Mac's name not marked", "        if let name = f.macName, !name.isEmpty { mac.append(Row(text: name, spoken: name, named: true)) }\n",
     "        if let name = f.macName, !name.isEmpty { mac.append(Row(text: name, spoken: name)) }\n"),
    ("W3 no time in the copy", "        var lines = [\"Sill Stats for Nerds\", timestamp(date, timeZone: timeZone)]\n", "        var lines = [\"Sill Stats for Nerds\"]\n"),
    ("W4 the Mac's version not copied", "        if let m = f.macSill { versions.append(\"Sill for Mac \\(m)\") }\n", ""),
    ("W4b the key exchange's row left out", "        if let keys = f.keyExchange { network.append(Row(text: keys, spoken: keys.replacingOccurrences(of: \" · \", with: \", \"), mark: f.keyMark)) }\n", ""),
    ("W4c its mark left out", ", mark: f.keyMark)) }", ")) }"),
    ("W5 an older Mac says nothing", "            mac.append(Row(text: Copy.olderMac, spoken: Copy.olderMac))\n", ""),
    ("W6 an older Mac shows the encoder rows", "        if f.olderMac {\n", "        if false {\n"),
    ("W7 a battery row without a battery", "        if let b = f.macBattery {\n", "        if let b = Optional(f.macBattery ?? 0) {\n"),
    ("W8 Sound without sound", "        if f.soundCodec != nil {\n", "        if f.soundCodec != nil || f.soundBehind != nil {\n"),
    ("W9 the strip's round trip the worst", "        var parts = [\"\\(f.arriving) fps\", f.roundTrip.map { \"\\($0.typical) ms\" } ?? \"– ms\", \"\\(mbps(f.mbps)) Mbps\"]\n",
     "        var parts = [\"\\(f.arriving) fps\", f.roundTrip.map { \"\\($0.worst) ms\" } ?? \"– ms\", \"\\(mbps(f.mbps)) Mbps\"]\n"),
    ("W10 no route in the strip", "        if let route = f.route { parts.append(route) }\n        return parts.joined(separator: \" · \")\n",
     "        return parts.joined(separator: \" · \")\n"),
    ("W11 the shown frames as 0 when unknown", "        if let shown = f.shown { rate += \" · \\(shown) shown\"; rateSpoken += \", \\(shown) shown\" }\n",
     "        rate += \" · \\(f.shown ?? 0) shown\"; rateSpoken += \", \\(f.shown ?? 0) shown\"\n"),
    ("W12 the graph nowhere", "        out.append(Section(title: \"Picture\", rows: picture, graphAfter: f.history.count >= 2 ? 2 : nil))\n",
     "        out.append(Section(title: \"Picture\", rows: picture, graphAfter: nil))\n"),
    ("W13 megabits to two decimals", "        return v < 100 ? String(format: \"%.1f\", v) : String(Int(v.rounded()))\n",
     "        return v < 100 ? String(format: \"%.2f\", v) : String(Int(v.rounded()))\n"),
    ("W14 the minute's history unbounded", "        Array((old + [max(0, fps)]).suffix(60))\n", "        old + [max(0, fps)]\n"),
    ("W15 jitter over the samples, not the changes", "        let j = sum / Double(samples.count - 1)\n", "        let j = sum / Double(samples.count)\n"),
    ("W16 the time zone ignored", "        f.timeZone = timeZone\n", "        f.timeZone = TimeZone(identifier: \"UTC\")\n"),
    ("W17 a remote route without its how", "f.remoteHow.map { \"\\(route), \\($0)\" } ?? (told", "(told"),
    ("W18 the Mac's end left out", "f.macSide.map { \"\\(route), \\($0.words)\" } ?? route)", "route)"),
    ("W19 the Mac's end without its speed", "(told != route ? told : f.macSide", "(f.macSide"),
    ("W20 the Mac's ends swapped", "self == .ethernet ? \"to the Mac’s Ethernet\"", "self == .wifi ? \"to the Mac’s Ethernet\""),
    ("W21 a word not known read as Ethernet", "            default: return nil\n            }\n        }\n\n        var words", "            default: self = .ethernet\n            }\n        }\n\n        var words"),
    # Under the Apps list; the battery monitoring (the 0.7.1 reviews).
    ("over the open Apps list", "{ switchOn && !appsListOpen }", "{ switchOn }"),
    ("under the Apps list alone", "{ switchOn && !appsListOpen }", "{ switchOn && appsListOpen }"),
    ("turned on by every window", "mutating func hold() -> Bool { count += 1; return count == 1 }", "mutating func hold() -> Bool { count += 1; return true }"),
    ("put back by the first to go", "            count -= 1\n            return count == 0\n", "            count -= 1\n            return true\n"),
    ("a release too many", "            guard count > 0 else { return false }\n", ""),
    # The microphone (Noah, 2026-12-22)
    ("M1 shown though the Mac does not hear it", "{ shared && recording && macUses }", "{ shared && recording }"),
    ("M2 shown while nothing is shared", "{ shared && recording && macUses }", "{ recording && macUses }"),
    ("M3 the bitrate in bits", 'format.append("\\(number(Double(b) / 1000)) kbps")', 'format.append("\\(b) kbps")'),
    ("M4 no level in its section", "graphAfter: nil, levelAfter: 1))", "graphAfter: nil))"),
    ("M5 the strip says nothing of it", '        if f.microphone != nil { parts.append("the Mac hears the microphone") }\n', ""),
    ("M6 the drops left out", '            sent.append("\\(mic.dropped) dropped in the last minute")\n', '            if mic.dropped > 0 { sent.append("\\(mic.dropped) dropped in the last minute") }\n'),
    ("L1 a level even in amplitude", "    let decibels = 20 * log10(rms)\n", "    let decibels = floor + rms * (ceiling - floor)\n", L),
    ("L2 power's decibels", "20 * log10(rms)", "10 * log10(rms)", L),
    ("L3 past the meter's end", "return min(1, max(0, (decibels - floor) / (ceiling - floor)))", "return max(0, (decibels - floor) / (ceiling - floor))", L),
    ("L4 the leftover lost", "length = i == parts - 1 ? all.count - from : size", "length = min(size, 960)", L),
    ("L5 every part the first", "let from = i * size", "let from = 0 * i", L),
    ("L6 the oldest levels kept", "(old + new).suffix(count)", "(old + new).prefix(count)", L),
    ("L7 the loudest falls at once", "static let hold = 1.0", "static let hold = 0.2", L),
    ("L8 the loudest never falls", "static let fall: Float = 0.8", "static let fall: Float = 0", L),
    ("L9 the loudest under the level now", "value = max(level, value - ", "value = max(0, value - ", L),
    ("L10 the rate without its time", "Int((Double(seconds.reduce(0) { $0 + $1.packets }) / time).rounded())", "seconds.reduce(0) { $0 + $1.packets }", L),
    # Not a mutant: `heard` measuring with no meter on screen. There is nobody to show it to, so only the work is wasted.
    ("W-b a meter gone still fed", "views.remove(view)", "_ = view", W),
    ("W-c the first to go stops the rest", "let any = !views.allObjects.isEmpty", "let any = on", W),
    ("W-d the counts never start again", "            defer { packets = 0; dropped = 0 }\n", "", W),
    ("W-e a dropped message counted as sent", "if taken { packets += carried } else { dropped += carried }", "packets += carried", W),
    ("W-f the end not told", "        show(Array(repeating: 0, count: MicrophoneLevel.slices), after: 0.1)\n", "", W),
    # Why the Mac sent no more frames, and a frame's age on it
    ("LR1 the encoder named for a frame or two", "skipped >= 3, skipped * 10 >= captured", "skipped * 10 >= captured"),
    ("LR2 the encoder named for any skipped frames", "skipped >= 3, skipped * 10 >= captured", "skipped >= 3"),
    ("LR3 the encoder never named", "        if let skipped, skipped >= 3, skipped * 10 >= captured { return .encoder(skipped: skipped, captured: captured) }\n", ""),
    ("LR4 changes counted against the whole rate", "captured * 10 < rate * 9", "captured < rate"),
    ("LR5 a still second explained", "        guard let captured, captured > 0 else { return nil }\n", "        guard let captured else { return nil }\n"),
    ("LR6 the encoder's words for the changes", "            case .picture(let changes): return String(localized: \"Only changes are sent: \\(changes) in the last second\")\n",
     "            case .picture(let changes): return \"The encoder can’t keep up: \\(changes)\"\n"),
    ("LR7 the age without its worst", "let worst = f.macAgeMaxMs.map { \", worst \\(number($0))\" } ?? \"\"", "let worst = \"\""),
    ("LR8 an age of 0 when the Mac says none", "            if let ms = f.macAgeMs {\n", "            if let ms = Optional(f.macAgeMs ?? 0) {\n"),
    ("DV1 before 2026-12-26: iOS said on an iPad", "(f.deviceKind == \"iPad\" ? \"iPadOS\" : \"iOS\") + \" \\(s)\"", "\"iOS \\(s)\""),
    # Between arriving and the screen (docs/frame-pace-plan.md)
    ("OS1 an iPad's system called iOS", "f.deviceKind == \"iPad\" ? \"iPadOS\" : \"iOS\"", "\"iOS\""),
    ("OS2 an iPhone's system called iPadOS", "f.deviceKind == \"iPad\" ? \"iPadOS\" : \"iOS\"", "\"iPadOS\""),
    ("FP1 the reason never said", "            let why = f.rateReason.map { Copy.reason($0, device: f.deviceKind) }\n", "            let why: String? = nil\n"),
    ("FP2 the screen's rate never said", "        if let hz = f.screenRate {\n", "        if let hz = f.screenRate, hz < 0 {\n"),
    ("N15 what the screen was asked for never said", "f.screenAsked.map { \" (asked for \\($0)\" + (f.screenRaised ? \", for a touch or Sill’s own movement)\" : \")\") } ?? \"\"", "\"\""),
    ("N16 the asked said for the screen's own", "screen at \\(hz) Hz\\(asked)", "screen at \\(f.screenAsked ?? hz) Hz\\(asked)"),
    ("FP2f why it was asked for more never said", "f.screenRaised ?", "false ?"),
    ("FP2b the screen nobody's again", "screen.append(\"This \\(f.deviceKind)’s screen at \\(hz) Hz\\(asked)\")", "screen.append(\"Screen \\(hz) Hz\\(asked)\")"),
    ("FP2c an iPad's screen called an iPhone's", "screen.append(\"This \\(f.deviceKind)’s screen at \\(hz) Hz\\(asked)\")", "screen.append(\"This iPhone’s screen at \\(hz) Hz\\(asked)\")"),
    ("FP2d the Mac's display never said", " + (f.macDisplay.map { \", its display at \\($0) Hz\" } ?? \"\")", ""),
    ("FP2e nor spoken", " + (f.macDisplay.map { \", its display at \\($0) hertz\" } ?? \"\")", ""),
    ("FP3 the time to the screen never said", "        if let t = f.toShown {\n", "        if let t = f.toShown, t.worst < 0 {\n"),
    ("FP3b nor its average", "        if let mean = f.toShownMean {", "        if let mean = f.toShownMean, mean < 0 {"),
    ("FP3c an average not called one", "ms on average\")", "ms\")"),
    ("FP4 the decoding's time never said", "        if let d = f.decode {\n", "        if let d = f.decode, d.worst < 0 {\n"),
    ("FP5 a row that starts small", "            screen[0] = s.prefix(1).uppercased() + s.dropFirst()\n", "            screen[0] = String(s)\n"),
    ("FP6 the overtaken never said", "        if let o = f.overtakenMinute { minute.append(\"\\(o) overtaken\") }\n", ""),
    ("FP7 Low Power Mode blamed on the Mac", "            case .lowPower: return String(localized: \"this \\(device)’s Low Power Mode\")\n", "            case .lowPower: return \"its Low Power Mode\"\n"),
    ("FP8 the software encoder called its display", "            case .softwareEncoder: return String(localized: \"its software encoder\")\n", "            case .softwareEncoder: return \"its display\"\n"),
    ("FP9 the graph a row later", "graphAfter: f.history.count >= 2 ? 2 : nil))", "graphAfter: f.history.count >= 2 ? 3 : nil))"),
    ("N10 the repeats of a picture that did not run", "if let e = f.even, let longest = e.longest {", "if let e = f.even { let longest = e.longest ?? 0"),
    ("N11 the Mac's part never said", "e.macs > 0 ? \" (", "e.macs > 1000 ? \" ("),
    ("N14 Even Motion's lead not said", "if let lead = f.lead {", "if let lead = f.lead, lead < 0 {"),
    ("N12 none held said", "if e.held > 0 {", "if e.held >= 0 {"),
    ("N13 the minute's repeats never said", "        if let r = f.repeatedMinute { minute.append(\"\\(r) repeated\") }\n", ""),
    # The link and the Mac's frames
    ("K1 the cable's speed never said", "route == String(localized: \"Wired\") ? route + speed : route", "route"),
    ("K2 a cable's speed on Wi-Fi", "route == String(localized: \"Wired\") ? route + speed : route", "route + speed"),
    ("K3 a gigabit as 1000 megabits", "mbps < 1000 ?", "mbps <= 1000 ?"),
    ("K4 no speed said as 0", "$0 > 0 ? \", \" + speedText($0) : nil", "\", \" + speedText($0)"),
    ("K5 Ethernet's word gone", "route + \" · Mac on Ethernet\" + speed", "route + speed"),
    ("K6 a later word shown", "        default: return route\n", "        default: return route + speed\n"),
    ("K7 the frames sent never said", "        if let sent { out.append(\"sent \\(sent)\") }\n", ""),
    ("K8 the link's drops blamed on the encoder", "(dropped > 0 ? \" (link busy)\" : \"\")", "(dropped > 0 ? \" (encoder busy)\" : \"\")"),
    ("K9 a reason for no frame lost", "(skipped > 0 ? \" (encoder busy)\" : \"\")", "\" (encoder busy)\""),
    ("K10 a target explained though nothing holds it", "guard let asked, asked > target else", "guard let asked, asked >= target else"),
]
caught = 0
for name, old, new, *where in MUTANTS:
    target = where[0] if where else SRC
    orig = open(target).read()
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, os.path.basename(target))
    open(src, "w").write(orig.replace(old, new, 1))
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, *(f for f in (SRC, L, W) if f != target), os.path.join(ROOT, "iOSClient/FramePace.swift"),
                        os.path.join(ROOT, "iOSClient/FrameCushion.swift"), os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    # The check itself takes a second. One that has not ended in a minute is run once more: on 2026-12-24 a mutant (P5) stood still for
    # ten minutes and ended the whole run, and by itself ended at once. One that does not end twice never passes the check.
    r = None
    for _ in range(2):
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=60)
            break
        except subprocess.TimeoutExpired: pass
    if r is None:
        caught += 1
        print(f"{name}: caught (it did not end, twice)")
        continue
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
