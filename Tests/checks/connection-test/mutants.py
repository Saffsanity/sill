"""Mutants of Connection Test's rules (Sources/StreamProtocol/ConnectionTest.swift, ConnectionTestWords.swift,
ConnectionTestWire.swift, RouterPing.swift): each changes one of them in one place and must make the check (main.swift) fail.
A mutant that does not compile counts as not caught. usage: mutants.py [name ...]"""
import os, shutil, subprocess, sys, glob
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "connection-test")
SRC = os.path.join(ROOT, "Sources", "StreamProtocol")
R, W, M, P = "ConnectionTest.swift", "ConnectionTestWords.swift", "ConnectionTestWire.swift", "RouterPing.swift"
MUTANTS = [
    # The verdicts' limits.
    ("a slow home called good", R, ": judge(t.middle, 10, 30), away ?", ": judge(t.middle, 40, 90), away ?"),
    ("away judged as home", R, "away ? judge(t.middle, 40, 90)", "away ? judge(t.middle, 10, 30)"),
    ("lost round trips forgiven", R, "judge(t.lostShare, 0.02, 0.1)", "judge(t.lostShare, 0.2, 0.5)"),
    # Little room to spare costs nothing by itself (Noah's fifth run, 2026-12-24).
    ("a whole picture Fair for its little room", R, "guard limit(r) == .way else { return .good }", ""),
    ("no picture, and the speed says nothing", R, "return judge(share, LimitsOfFit.most, 1) }", "return .good }"),
    ("no picture, and it need not fit", R, "judge(share, LimitsOfFit.most, 1)", "judge(share, LimitsOfFit.most, 2)"),
    ("round trips of a still picture judged for motion", R, "if verdict(.picture, r) != nil, let busy = r.between.busy { ", "if false, let busy = r.between.busy { "),
    ("round trips of a picture that never came judged", R, "if verdict(.picture, r) != nil, let busy", "if let busy"),
    ("a worst under the middle", R, "t.worst = max(busy.worst, t.middle)", "t.worst = busy.worst"),
    ("one ping under way is lost", R, "t.lost < 2 ? .good : ", ""),
    ("a little room costs the way something", R, "(speedJudged(r) ?? .good) > .good || limit(r) == .way", "(need(r) ?? 0) >= 0.5 || limit(r) == .way"),
    ("a whole picture advised a lower Quality", W, "if (speedJudged(r) ?? .good) > .good, let why", "if share >= 0.5, let why"),
    ("little room not said", W, ': share <= 1 ? String(localized: "Carries \\(name), which uses', ': share <= 0 ? String(localized: "Carries \\(name), which uses'),
    ("good news under Fair", W, 'if share > 1 { return String(localized: "\\(name) needs', 'if share > 0 { return String(localized: "\\(name) needs'),
    ("frames that only arrived said to be shown", W, 'arrivedOnly == true ? arrive :', 'arrivedOnly == false ? arrive :'),
    ("half of the speed is not enough", R, "share < 0.5 ? .good", "share < 0.6 ? .good"),
    ("the speed's fair without its limit", R, "share <= LimitsOfFit.most ? .fair", "share <= 0.8 ? .fair"),
    ("the router by its middle alone", R, "judge(t.middle, 10, 30), judge(t.most, 25, 60), judge(t.lostShare, 0.05, 0.15)", "judge(t.middle, 10, 30), judge(t.lostShare, 0.05, 0.15)"),
    ("pings lost forgiven", R, "judge(t.lostShare, 0.05, 0.15)", "judge(t.lostShare, 0.5, 0.9)"),
    ("a weak signal is good", R, "judge(Double(-signal), 67, 75)", "judge(Double(-signal), 80, 90)"),
    ("a signal on Ethernet", R, "if s.link == Link.wifi.rawValue, let signal = s.signal, unmeasured", "if let signal = s.signal, unmeasured"),
    ("iOS's poor word is fair", R, "case \"minimal\": out.append(Finding(.quality, .poor))", "case \"minimal\": out.append(Finding(.quality, .fair))"),
    ("heat never matters", R, "case \"critical\": out.append(Finding(.heat, .poor))", "case \"critical\": break"),
    ("a firewall that blocks is fine", R, "if s.firewall == \"blocks\" { out.append(Finding(.firewall, .poor)) }", ""),
    ("frames missing forgiven", R, "share >= 0.97 ? .good", "share >= 0.9 ? .good"),
    ("one of two online is enough", R, "said.allSatisfy { $0 } ? .good", "said.contains(true) ? .good"),
    # The whole.
    ("the internet counts at home", R, "part != .internet || r.away", "true"),
    ("the internet never counts", R, "part != .internet || r.away", "part != .internet"),
    ("what suffers is blamed", R, "var weak = bad.first", "var weak = bad.last"),
    ("always the device of the two", R, "? .mac : .device\n        } else if", "? .device : .device\n        } else if"),
    ("a skipped part called whole", R, "r.speedSkip != nil || r.pictureSkip != nil || r.mac == nil", "r.mac == nil"),
    ("a quality that does not fit", R, "Double(max(fps, 1)) / 60 <= down * 1_000_000 * LimitsOfFit.most", "Double(max(fps, 1)) / 60 <= down * 1_000_000"),
    ("a higher quality advised", R, "$0.rawValue < bitrate && ", ""),
    ("Direct Wireless blamed on Ethernet", R, "guard r.mac?.directWireless == true, r.mac?.link == Link.wifi.rawValue else", "guard r.mac?.directWireless == true else"),
    ("the radio leaves: not read of the Mac", R, "r.mac?.radioLeaves == true, r.mac?.link", "r.mac?.radioLeaves != false, r.mac?.link"),
    ("the radio leaves: on Ethernet", R, "r.mac?.radioLeaves == true, r.mac?.link == Link.wifi.rawValue, ", "r.mac?.radioLeaves == true, "),
    ("the radio leaves: away from home", R, "guard !r.away, r.mac?.radioLeaves", "guard r.mac?.radioLeaves"),
    ("the radio leaves: beside Direct Wireless", R, "Link.wifi.rawValue, !directWirelessCosts(r) else", "Link.wifi.rawValue else"),
    ("the radio leaves: with nothing measured", R, "return tripsJudged(r).map { judge(trips: $0, away: false) > .good } == true || limit(r) == .way", "return true"),
    ("the radio leaves: for any slow picture", R, "judge(trips: $0, away: false) > .good } == true || limit(r) == .way", "judge(trips: $0, away: false) > .good } == true || limit(r) != nil"),
    ("the radio leaves: lost frames no cost", R, "judge(trips: $0, away: false) > .good } == true || limit(r) == .way", "judge(trips: $0, away: false) > .good } == true"),
    ("the radio leaves: never said", W, "            if leaves { add(radioLeaves(v.mac)) }\n", ""),
    ("the radio leaves: move the Mac closer all the same", W, "                case .router? where leaves: break\n", ""),
    ("the radio leaves: restart the router all the same", W, "device == .good, !leaves {", "device == .good {"),
    # How much.
    ("home's bytes away", R, "away ? (up ? 5_000_000 : 8_000_000) : 100_000_000", "100_000_000"),
    ("the picture without its limit", R, "return min(picture, max(1, (bits / (Double(max(mbps, 1)) * 1_000_000)).rounded(.down)))", "return picture"),
    ("a megabyte always waits", R, "min(1 << 20, max(4 * piece, Int(bytesPerSecond * 0.05)))", "1 << 20"),
    ("a burst's slow beginning counted", R, "let from = began + min(0.5, (last.at - began) / 4)", "let from = began"),
    ("a very quick burst says nothing", R, "static let least = 0.01", "static let least = 0.05"),
    ("a moment is a speed", R, "static let least = 0.01", "static let least = 0.0"),
    ("the ninth of ten is the worst", R, "* 0.9).rounded(.up)", "* 1.0).rounded(.up)"),
    # The copied text's privacy.
    ("the model copied as it came", R, "s.model = Self.cleanModel(model); ", ""),
    ("the versions copied as they came", R, "s.system = Self.cleanVersion(system); s.app = Self.cleanVersion(app)", ""),
    ("an address passes for a version", R, "{0,2}( \\([0-9.]{1,8}\\))?$\"#", "{0,3}( \\([0-9.]{1,8}\\))?$\"#"),
    ("the copy not cleaned", W, "let clean = r.cleaned()", "let clean = r"),
    ("any number counted with", R, "v.flatMap { $0.isFinite && $0 >= 0 && $0 < 10_000_000 ? $0 : nil }", "v"),
    ("a band of any words", R, "if ![\"2.4\", \"5\", \"6\"].contains(band) { s.band = nil }", ""),
    ("a cellular kind of any words", R, "if ![\"5G\", \"LTE\", \"3G\"].contains(cellular) { s.cellular = nil }", ""),
    ("a picture for hours", M, ".map { min($0, ConnectionTest.Limits.picture) }", ""),
    ("more lost than sent", R, " && (0...sent).contains(lost)", ""),
    ("the copy with the screen's names", W, "let v = Viewer.nobody(Viewer.kind(ofModel: clean.device.model), frameRates: frameRates)", "let v = Viewer.device(Viewer.kind(ofModel: clean.device.model), mac: \"Mac mini\")"),
    # The words.
    ("a skipped part looks judged", W, "case (nil, _): return skipped", "case (nil, _): return \"Good\""),
    ("a part's word taken for another's verdict", W, "case (.poor?, .picture?): return String(localized: \"Poor (the picture)\", defaultValue: \"Poor\"", "case (.poor?, .picture?): return String(localized: \"Poor (the picture)\", defaultValue: \"Fair\""),
    ("the reason left out", W, "// Each of the three a sentence of its own", "return nil // Each of the three a sentence of its own"),
    ("one thing missing said as two", W, "let both = r.speedSkip != nil && r.pictureSkip != nil, speed", "let both = r.speedSkip != nil || r.pictureSkip != nil, speed"),
    # What a line of advice needs (Noah's first runs, 2026-12-24).
    ("round trips that jump are fine", R, "away ? judge(t.most, 90, 180) : judge(t.most, 25, 60), ", ""),
    ("jumpy away as at home", R, "away ? judge(t.most, 90, 180)", "away ? judge(t.most, 25, 60)"),
    ("iOS's word alone", R, "        if linkCosts(p, r) {\n            switch s.quality", "        if true {\n            switch s.quality"),
    ("the signal alone", R, "let signal = s.signal, unmeasured || linkCosts(p, r)", "let signal = s.signal"),
    ("the Mac alone has no signal", R, "let signal = s.signal, unmeasured || linkCosts(p, r)", "let signal = s.signal, linkCosts(p, r)"),
    ("a router's pings alone", R, "if let t = s.router, unmeasured || wayCosts(r)", "if let t = s.router"),
    ("the other's trouble is this one's", R, "return wayCosts(r) && (slow(own) || !slow(other))", "return wayCosts(r)"),
    ("heat where every frame came", R, "guard picture > .good else { return false }", "guard picture > .good else { return true }"),
    ("heat of the one that holds nothing back", R, "case .mac?: return p == .mac\n", "case .mac?: return true\n"),
    ("the least loss blamed", R, "return lost.max { $0.1 < $1.1 }?.0", "return lost.min { $0.1 < $1.1 }?.0"),
    ("Direct Wireless for any slow picture", R, " || limit(r) == .way\n    }\n\n    /// The Mac's Wi-Fi leaves", " || limit(r) != nil\n    }\n\n    /// The Mac's Wi-Fi leaves"),
    ("Direct Wireless for a hot Mac", R, "&& cause(.mac, r) != .heat ", ""),
    ("a setting on already advised", W, "} else if sharp {", "} else if sharp || unhurried {"),
    ("Prioritize Encoding Speed on already advised", W, "unhurried = r.picture.prioritized != true", "unhurried = true"),
    ("a setting blamed for a busy Mac", W, "e > 1000 / Double(max(fps, 1)) {", "e > 0, fps > 0 {"),
    ("the Mac's Low Power Mode at any rate", W, "case .way:\n", "case .way, .device where r.mac?.lowPower == true: add(\"Turn off Low Power Mode on \\(v.macInside.after).\")\n                case .way:\n"),
    ("a lower Quality never for lost frames", W, "if (speedJudged(r) ?? .good) > .good, let why", "if share > LimitsOfFit.most, let why"),
    ("the router for a cable's trouble", W, ": cable ? String(localized: \"Unplug the USB cable and plug it in again.\")", ""),
    ("a device on Ethernet moved", W, "case Link.ethernet.rawValue: add(String(localized: \"Check \\(v.deviceInside.after)’s network cable, and restart the router.\"))\n", ""),
    # The steady seconds.
    ("the first seconds judged", R, "$0.at - 1 >= Limits.settle", "$0.at >= 1"),
    ("settled after one second", R, "static let settle = 3.0", "static let settle = 1.0"),
    ("one steady second is enough", R, "static let steadySeconds = 2", "static let steadySeconds = 1"),
    ("a second half before it began", R, "seconds.filter { $0.at >= 1 && $0.at <= length + 0.1 }", "seconds.filter { $0.at <= length + 0.1 }"),
    ("a second past its end", R, "seconds.filter { $0.at >= 1 && $0.at <= length + 0.1 }", "seconds.filter { $0.at >= 1 }"),
    ("the slowest second judged", R, "frames = tenth(middle(s.map(\\.frames)))", "frames = tenth(least)"),
    ("a short picture judged", R, "first.frames / sent >= 0.97 else", "first.frames >= 0 else"),
    ("a short picture never counts", R, "first.frames / sent >= 0.97 else", "first.frames / sent >= 9 else"),
    ("more shown than sent", R, "func held(_ v: Double) -> Double { min(v, p.sent ?? v) }", "func held(_ v: Double) -> Double { v }"),
    ("a slow first second told of any", R, "first < 0.9 * shown else", "first < 2 * shown else"),
    ("the picture's bytes as before", R, "away ? 12_000_000 : 300_000_000", "away ? 12_000_000 : 100_000_000"),
    ("a short picture's reason left out", W, "return missing(r, v).map { out + gapBetween + $0 } ?? out", "return out"),
    # 80 fps (2026-12-24).
    ("80 fps whatever the encoder takes", R, "$0 > 60 && $0 < fps && e <= 1000 / Double($0) &&", "$0 > 60 && $0 < fps &&"),
    ("80 fps again at 80", R, "$0 > 60 && $0 < fps && e <= 1000 / Double($0)", "$0 > 60 && e <= 1000 / Double($0)"),
    ("80 fps whatever gets through", R, "$0 > 60 && $0 < fps && Double(bitrate) * Double($0) / 60 <= down * 1_000_000 * LimitsOfFit.most", "$0 > 60 && $0 < fps"),
    ("a rate the Mac does not take", W, "rateTheEncoderHolds(r, of: v.frameRates)", "rateTheEncoderHolds(r, of: SettingsChoices.maxFPS)"),
    ("80 fps to a Mac that fell behind it", R, " && (r.picture.encoded ?? .infinity) >= 0.97 * Double($0)", ""),
    ("Standard resolution on already, with 80", W, "add(sharp ? String(localized: \"Choose \\(holds) fps, or", "add(sharp || true ? String(localized: \"Choose \\(holds) fps, or"),
    ("four things to do", W, "Array(out.prefix(3))", "Array(out.prefix(2))"),
    ("the way through a router on the cable", W, "if cable || r.device.link", "if r.device.link"),
    ("minutes promised", W, "let mb = Limits.most(away: away) / 1_000_000\n            return away ?", "let mb = Limits.most(away: false) / 1_000_000\n            return away ?"),
    # The Mac's turn.
    ("two tests at once", M, "if let owner, owner != who, !expired(now) { return false }", ""),
    ("a step again", M, "(order.firstIndex(of: $0) ?? 0) < i })", "(order.firstIndex(of: $0) ?? 0) <= i })"),
    ("another test's step", M, "guard owner == who, self.test == test, ", "guard owner == who, "),
    ("another device's step", M, "guard owner == who, self.test == test, ", "guard self.test == test, "),
    ("refused speeds done anyway", M, "case .down, .up: guard speedSkip == nil else { return false }", "case .down, .up: break"),
    ("an end without a beginning", M, "case .upEnd: guard done.contains(.up) else { return false }", "case .upEnd: break"),
    ("padding at any time", M, "guard takes, burst.bytes + bytes", "guard burst.bytes + bytes"),
    ("padding without end", M, "guard takes, burst.bytes + bytes <= Limits.burstBytes(away: away, up: true) + 2 * Limits.piece else { return false }", "guard takes else { return false }"),
    ("a test without end", M, "now - began > Limits.mostSeconds || ", ""),
    ("a device gone quiet kept", M, " || now - heard > Limits.quiet", ""),
    ("a large JSON read", M, "guard data.count <= maxJSON + 1 else { return nil }", ""),
    ("padding all alike", M, "arc4random_buf(base, raw.count)", "_ = base"),
    ("sent to anyone", M, "(said ?? 0) >= generation", "(said ?? 1) >= generation"),
    # The pings.
    ("another's reply taken", P, "UInt16(p[from + 4]) << 8 | UInt16(p[from + 5]) == id", "id == id"),
    ("a request taken for a reply", P, "p[from] == 0, p[from + 1] == 0", "p[from + 1] == 0"),
    ("the IP header read as the ping", P, "if let first = p.first, first >> 4 == 4 { from = Int(first & 0x0F) * 4 }", "from += 0"),
]


def main():
    names = sys.argv[1:]
    work = os.path.join(OUT, "mutant"); shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
    chosen = [m for m in MUTANTS if not names or m[0] in names]
    caught = 0
    # The files the mutants never touch and the check needs, compiled with each: the whole module, as run.sh does.
    files = sorted(glob.glob(os.path.join(SRC, "*.swift")))
    for name, file, old, new in chosen:
        text = open(os.path.join(SRC, file)).read()
        if text.count(old) != 1:
            print(f"NOT APPLIED {name}: found {text.count(old)} times"); continue
        mutant = os.path.join(work, file)
        open(mutant, "w").write(text.replace(old, new))
        sources = [mutant if os.path.basename(f) == file else f for f in files]
        binary = os.path.join(work, "check")
        built = subprocess.run(["swiftc", "-Onone", *sources, os.path.join(HERE, "main.swift"), "-o", binary], capture_output=True, text=True)
        if built.returncode != 0:
            print(f"NO BUILD    {name}: {[l for l in built.stderr.splitlines() if 'error:' in l][:1]}")
        else:
            try: status = subprocess.run([binary], capture_output=True, timeout=60).returncode
            except subprocess.TimeoutExpired: status = 1
            if status != 0: caught += 1; print(f"caught      {name}")
            else: print(f"SURVIVED    {name}")
        os.remove(mutant)
    shutil.rmtree(work, ignore_errors=True)
    print(f"{caught} of {len(chosen)} mutants caught")
    sys.exit(0 if caught == len(chosen) else 1)


main()
