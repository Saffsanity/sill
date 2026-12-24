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
    ("a slow home called good", R, "judge(t.middle, 10, 30), judge(t.lostShare, 0.02, 0.1)", "judge(t.middle, 40, 90), judge(t.lostShare, 0.02, 0.1)"),
    ("away judged as home", R, "r.away ? judge(t.middle, 40, 90)", "r.away ? judge(t.middle, 10, 30)"),
    ("lost round trips forgiven", R, "judge(t.lostShare, 0.02, 0.1)", "judge(t.lostShare, 0.2, 0.5)"),
    ("half of the speed is not enough", R, "share < 0.5 ? .good", "share < 0.6 ? .good"),
    ("the speed's fair without its limit", R, "share <= LimitsOfFit.most ? .fair", "share <= 0.8 ? .fair"),
    ("the router by its middle alone", R, "judge(t.most, 25, 60)", "Verdict.good"),
    ("pings lost forgiven", R, "judge(t.lostShare, 0.05, 0.15)", "judge(t.lostShare, 0.5, 0.9)"),
    ("a weak signal is good", R, "judge(Double(-signal), 67, 75)", "judge(Double(-signal), 80, 90)"),
    ("a signal on Ethernet", R, "if s.link == Link.wifi.rawValue, let signal = s.signal { out", "if let signal = s.signal { out"),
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
    ("a quality that does not fit", R, "<= down * 1_000_000 * LimitsOfFit.most", "<= down * 1_000_000"),
    ("a higher quality advised", R, "$0.rawValue < bitrate && ", ""),
    ("Direct Wireless blamed on Ethernet", R, "r.mac?.directWireless == true && r.mac?.link == Link.wifi.rawValue", "r.mac?.directWireless == true"),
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
    ("a skipped part looks judged", W, "case nil: return skipped\n            }\n        }\n\n        public static func part", "case nil: return \"Good\"\n            }\n        }\n\n        public static func part"),
    ("the reason left out", W, "return because(why, v).dropLast() + \", so \\(what).\"", "return nil"),
    ("Low Power Mode where nothing suffers", W, "if picture > .good {", "if r.device.lowPower == true || picture > .good {"),
    ("no advice for the cable's other end", W, "if directWirelessCosts(r), max(mac, between, picture) > .good {", "if directWirelessCosts(r) {"),
    ("90 fps whatever the encoder takes", R, "$0 > 60 && $0 < fps && e <= 1000 / Double($0)", "$0 > 60 && $0 < fps"),
    ("90 fps again at 90", R, "$0 > 60 && $0 < fps && e <= 1000 / Double($0)", "$0 > 60 && e <= 1000 / Double($0)"),
    ("90 fps whatever gets through", R, "$0 > 60 && $0 < fps && Double(bitrate) * Double($0) / 60 <= down * 1_000_000 * LimitsOfFit.most", "$0 > 60 && $0 < fps"),
    ("a rate the Mac does not take", W, "rateTheEncoderHolds(r, of: v.frameRates)", "rateTheEncoderHolds(r, of: SettingsChoices.maxFPS)"),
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
