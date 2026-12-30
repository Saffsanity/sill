"""Mutants of LatencyCode.swift and LatencyMath.swift (iOSClient): each changes one of them in one place and must make the check
(main.swift) fail. A mutant that does not compile counts as not caught. usage: mutants.py [name ...]"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "latency")
os.makedirs(OUT, exist_ok=True)
SRC, SRC2 = (os.path.join(ROOT, f) for f in ("Sources/StreamProtocol/LatencyCode.swift", "iOSClient/LatencyMath.swift"))
orig, orig2 = open(SRC).read(), open(SRC2).read()
CODE = [
    ("C1 the sum not looked at", "guard number(body, 16) == check(Array(squares[..<body])) else { return nil }", "_ = check"),
    ("C2 another sum", "crc ^= 0x1021", "crc ^= 0x8005"),
    ("C3 the clicks not round", "((taps % tapWrap) + tapWrap) % tapWrap", "min(taps, tapWrap - 1)"),
    ("C4 a long wait cut short", "s >= 0, s * 10_000 < Double(none) else { return none }", "s >= 0 else { return none }"),
    ("C5 a wait before the drawing", "s.isFinite, s >= 0, s * 10_000", "s.isFinite, s * 10_000"),
    ("C6 milliseconds", "let time = Int((wall * 10_000)", "let time = Int((wall * 1_000)"),
    ("C7 the time as it came", "((n - Double(time)) / wrap).rounded() * wrap", "((n - Double(time)) / wrap).rounded(.down) * wrap"),
    ("C8 the first row the other way round", "[(0..<columns).map { $0 % 2 == 0 }]", "[(0..<columns).map { $0 % 2 == 1 }]"),
    ("C9 the middle guessed", "if v < 0.35 { out.append(true) } else if v > 0.65 { out.append(false) } else { return nil }", "out.append(v < 0.5)"),
    ("C10 any contrast", "whitest - blackest > 60", "whitest - blackest > 20"),
    ("C11 black and white taken, not measured", "let v = (square(column, row) - low) / (high - low)", "let v = (square(column, row) - 16) / 160"),
    ("C12 past the right edge", "place.x + end <= Double(p.width)", "end <= Double(p.width)"),
    ("C13 past the bottom", "place.y + bottom <= Double(p.height)", "bottom <= Double(p.height)"),
    ("C14 runs of any length", "abs(Double(starts[i + 1] - starts[i]) - side) > max(3, side / 4) { return nil }", "starts[i + 1] <= starts[i] { return nil }"),
    ("C15 runs all but equal", "> max(3, side / 4)", "> 0.4"),
    ("C16 the place where the line met it", "while top > 0, Double(y - top) < side + 2, alternates(top - 1) { top -= 1 }", "_ = alternates(top); top += 0"),
    ("C17 the first ruler ends the search", "if dark, runs > columns, let place = place(p, starts, y: y), let reading = read(p, at: place) { return (place, reading) }",
     "if dark, runs > columns, let place = place(p, starts, y: y) { return read(p, at: place).map { (place, $0) } }"),
    ("C18 every hundredth line", "stride(from: 2, to: p.height, by: 4)", "stride(from: 2, to: p.height, by: 100)"),
    ("C19 the pixel's first byte", "Int(base[y * row + x * step])", "Int(base[y * row + x])"),
    ("C20 the wait and the age changed round", "tapAge: next(ageBits), toRefresh: next(refreshBits)", "tapAge: next(refreshBits), toRefresh: next(ageBits)"),
]
MATH = [
    ("M1 the whole round trip", "offset: way - round / 2,", "offset: way - round,"),
    ("M2 no way at all", "offset: way - round / 2,", "offset: way,"),
    ("M3 no error said", "error: round / 2 + Self.drift", "error: Self.drift"),
    ("M4 the slowest message", "way = min(way, one.way)", "way = way.isFinite ? max(way, one.way) : one.way"),
    ("M5 the slowest round trip", "round = min(round, one.round)", "round = round.isFinite ? max(round, one.round) : one.round"),
    ("M6 the last message", ".way = min(seconds[Int(at.rounded(.down))]?.way ?? .infinity, at - stamp)", ".way = at - stamp"),
    ("M7 all the time there is", "static let reach = 5.0", "static let reach = 500.0"),
    ("M8 an estimate without a round trip", "guard way.isFinite, round.isFinite else { return nil }\n", "guard way.isFinite else { return nil }\n            if !round.isFinite { round = 0 }\n"),
    ("M9 a round trip below nothing", "guard took.isFinite, took >= 0, at.isFinite", "guard took.isFinite, at.isFinite"),
    ("M10 a clock set not seen", "return abs(x.offset - y.offset) > ", "return abs(x.offset - y.offset) > 1 + "),
    ("M11 a clock that drifts taken for one set", "x.error + y.error + 100e-6 * abs(b - a)", "0.0001"),
    ("M12 there and back changed", "func there(_ device: Double) -> Double { device - offset }", "func there(_ device: Double) -> Double { device + offset }"),
    ("M13 no pictures read as 0", "guard !seconds.isEmpty else { return nil }", "guard !seconds.isEmpty else { typical = 0; most = 0; worst = 0; count = 0; return }"),
    ("M14 the upper of the middle two", "(s[mid - 1] + s[mid]) / 2)", "s[mid])"),
    ("M15 90 in 100", "* 0.95)", "* 0.90)"),
    ("M16 the worst but one", "worst = Self.tenth(s[s.count - 1])", "worst = Self.tenth(s[max(0, s.count - 2)])"),
    ("M17 whole milliseconds", "(s * 10_000).rounded() / 10 }", "(s * 1_000).rounded() }"),
    ("M18 the Mac's clock taken for this one's", "let took = p.shown - c.here(p.drawn)", "let took = p.shown - p.drawn"),
    ("M19 what was shown before it was drawn", "guard took > -c.error, took < longest", "guard took < longest"),
    ("M20 what came seconds later", "guard took > -c.error, took < longest", "guard took > -c.error"),
    ("M21 the parts of what was left out", "kept.compactMap(part)", "s.pictures.compactMap(part)"),
    ("M22 the wait for the refresh left in", "stamp - p.drawn - $0", "stamp - p.drawn - 0 * $0"),
    ("M23 the way on two clocks", "way.append(f.arrived - c.here(f.stamp))", "way.append(f.arrived - f.stamp)"),
    ("M24 decoding from the Mac", "p.arrived.map { d - $0 }", "p.arrived.map { _ in d - p.drawn }"),
    ("M25 to the screen from arriving", "toScreen: each { p in p.decoded.map { p.shown - $0 } }", "toScreen: each { p in p.arrived.map { p.shown - $0 } }"),
    ("M26 the way not taken off", "all.typical - m - $0.typical", "all.typical - m - 0 * $0.typical"),
    ("M27 the Mac's part to its refresh alone", "s.pictures.compactMap { p in p.stamp.map { $0 - p.drawn } }", "s.pictures.compactMap { p in p.stamp.map { $0 - p.drawn - (p.toRefresh ?? 0) } }"),
    ("M28 the seconds from no beginning", "bySecond[Int((p.shown - s.pictures[0].shown).rounded(.down)), default: []]", "bySecond[0, default: []]"),
    ("M29 the least error", "error = max(error, c.error)", "error = min(error, c.error)"),
    ("M30 the first finger, not the last", "free.lastIndex(where:", "free.firstIndex(where:"),
    ("M31 a finger answers twice", "            free.removeSubrange(...n)\n", ""),
    ("M32 any finger before", "clicked - $0.up < 1 && $0.up < a.shown", "$0.up < a.shown"),
    ("M33 a finger still down", "$0.up <= clicked + c.error && clicked - $0.up < 1 &&", "clicked - $0.up < 1 &&"),
    ("M34 from the finger down", "Spread(known.map { $0.0.answer.shown - $0.0.touch.up })", "Spread(known.map { $0.0.answer.shown - $0.0.touch.down })"),
    ("M35 the click on the wrong clock", "$0.1.here($0.0.answer.clicked) - $0.0.touch.up", "$0.0.answer.clicked - $0.0.touch.up"),
    ("M36 a clock set not said", "moved ? \"The clocks", "!moved ? \"The clocks"),
    ("M37 what was not read not said", "if r.unread > 0 {", "if r.unread > 1_000 {"),
    ("M38 the last round trip", ".round = min(seconds[Int(at.rounded(.down))]?.round ?? .infinity, took)", ".round = took"),
    ("A1 the clocks taken as set alike, as before", "let offset = best?.estimate.offset ?? alike", "let offset = alike"),
    ("A2 the whole ping for the way here", "offset: q.at - q.stamp - ping / 2, error", "offset: q.at - q.stamp - ping, error"),
    ("A3 none of it", "offset: q.at - q.stamp - ping / 2, error", "offset: q.at - q.stamp, error"),
    ("A4 the newest comparison, a full link's too", ": new.error <= off { best", ": true { best"),
    ("A5 the first comparison for good", ": new.error <= off { best", ": best == nil { best"),
    ("A6 one second that contradicts believed", "if contradicts ? doubted : new", "if contradicts ? true : new"),
    ("A7 a clock set never believed", "if contradicts ? doubted : new", "if contradicts ? false : new"),
    ("A8 the last small message, not the quickest", "            if let q = quickest, q.at - q.stamp <= at - stamp { return }\n", ""),
    ("A9 the slowest", "q.at - q.stamp <= at - stamp { return }", "q.at - q.stamp >= at - stamp { return }"),
    ("A10 a large frame taken for a quick one", "guard bytes < Self.small, (at - stamp).isFinite else { return }", "guard (at - stamp).isFinite else { return }"),
    ("A11 an age below 0", "min(max(($0 - offset) * 1000, 0), Self.most)", "min(($0 - offset) * 1000, Self.most)"),
    ("A12 an endless one", "min(max(($0 - offset) * 1000, 0), Self.most)", "max(($0 - offset) * 1000, 0)"),
    ("A13 a second's frames told again", "            arrivals.removeAll(keepingCapacity: true)\n", ""),
    ("A14 seconds, not milliseconds", "max(($0 - offset) * 1000, 0)", "max($0 - offset, 0)"),
    ("A15 a stamp that is no time", "            guard (at - stamp).isFinite else { return }\n            arrivals", "            arrivals"),
]
only = sys.argv[1:]
caught = ran = 0
for source, name, old, new in [(orig, *m) for m in CODE] + [(orig2, *m) for m in MATH]:
    if only and name.split()[0] not in only: continue
    ran += 1
    n = source.count(old)
    if n != 1:
        print(f"PATTERN FOUND {n} TIMES  {name}"); continue
    src = os.path.join(OUT, "Mutant.swift")
    open(src, "w").write(source.replace(old, new))
    other = SRC2 if source is orig else SRC
    exe = os.path.join(OUT, "mutant")
    built = subprocess.run(["swiftc", "-O", "-D", "DEBUG", src, other, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if built.returncode != 0:
        print(f"DOES NOT COMPILE  {name}: {built.stderr.strip().splitlines()[:2]}"); continue
    try:
        r = subprocess.run([exe], capture_output=True, text=True, timeout=120)
        failed = r.returncode != 0
        first = next((l for l in r.stdout.splitlines() if l.startswith("FAIL")), r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "")
    except subprocess.TimeoutExpired:
        failed, first = True, "timed out"
    caught += failed
    print(f"{'caught' if failed else 'NOT CAUGHT'}  {name}  {first[:120]}")
print(f"{caught} of {ran} mutants caught")
sys.exit(0 if caught == ran else 1)
