// The arguments of SillHost and of Sill.app's own program: run.sh says what this compiles and checks. Nothing is started.
import Foundation

typealias H = HostArgument
typealias A = AppArgument

if CommandLine.arguments.contains("--help-text") { print(H.list + "\n\n" + A.list); exit(0) }

var passes = 0, fails = 0
func check(_ ok: Bool, _ name: String) { if ok { passes += 1; print("ok  ", name) } else { fails += 1; print("FAIL", name) } }

/// The repository, or a mutant's changed copy of a file it reads as text (mutants.py).
let root = FileManager.default.currentDirectoryPath
func source(_ path: String) -> String {
    if let over = ProcessInfo.processInfo.environment["SILL_CHECK_OVERLAY"], let s = try? String(contentsOfFile: over + "/" + path, encoding: .utf8) { return s }
    return (try? String(contentsOfFile: root + "/" + path, encoding: .utf8)) ?? ""
}

func host(_ a: String...) -> ArgumentsRead<H> { H.read(["/x/SillHost"] + a) }
func app(_ a: String...) -> ArgumentsRead<A> { A.read(["/x/Sill"] + a) }
func line<N>(_ r: ArgumentsRead<N>) -> String? { if case .refused(let l) = r { return l }; return nil }
func given<N>(_ r: ArgumentsRead<N>) -> GivenArguments<N>? { if case .run(let g) = r { return g }; return nil }
func isHelp<N>(_ r: ArgumentsRead<N>) -> Bool { if case .help = r { return true }; return false }

// MARK: Every argument SillHost knows

/// Values each takes, as main.swift has always read them; nil: the argument alone.
let good: [H: [String?]] = [
    .remote: [nil, "1024", "7455", "65535"], .name: ["Studio", "Noah’s Mac", "a=b", ""], .menuSelfTest: [nil, "TextEdit", "812", ""],
    .virtualDesktop: [nil, "device", "main", "1920x1080@2", "3440x1440@1", "1920x1080@2:60", "5120x2880@1:60", "device:30", "main:120"],
    .virtualDesktopWait: ["5", "30"], .hdr: ["sdr", "hdr", "off", "pq"],
    .lockAfterSession: [nil, "away", "nosleep", "afterunlock", "away,nosleep", "away,nosleep,afterunlock", ""],
    .lockWait: ["5", "30"], .darken: ["away", "any"], .darkenKeys: ["lock", "pass"], .darkenWait: ["5", "30"], .darkenPointer: ["hide", "show"],
    .darkenDrops: ["cover", "wait"], .darkenVoiceOver: ["lock", "pass"], .darkenSpeakers: ["silence", "play"]]
/// Values each refuses, and what its line must say.
let bad: [H: [(String?, String)]] = [
    .remote: [("80", "1024 to 65535"), ("1023", "1024 to 65535"), ("65536", "1024 to 65535"), ("", "1024 to 65535"), ("http", "1024 to 65535"), ("99999999999999999999", "1024 to 65535")],
    .name: [(nil, "--name=NAME")],
    .virtualDesktop: [("", "takes device, main"), ("huge", "takes device, main"), ("1920x1080", "takes device, main"), ("3840x2160@2:120", "up to 5504 × 4128 at 120 Hz"),
                      ("1920x1080@2:7", "24 to 120"), ("device:0", "takes device, main")],
    .virtualDesktopWait: [(nil, "5 or 30"), ("7", "5 or 30"), ("", "5 or 30"), ("5s", "5 or 30")],
    .hdr: [(nil, "sdr or hdr"), ("hlg", "sdr or hdr"), ("HDR", "sdr or hdr"), ("", "sdr or hdr")],
    .lockAfterSession: [("home", "away, nosleep, afterunlock"), ("away,home", "away, nosleep, afterunlock"), ("away nosleep", "away, nosleep, afterunlock")],
    .lockWait: [(nil, "5 or 30"), ("7", "5 or 30"), ("", "5 or 30")],
    .darken: [(nil, "away or any"), ("off", "away or any"), ("yes", "away or any"), ("", "away or any")],
    .darkenKeys: [(nil, "lock or pass"), ("hide", "lock or pass")], .darkenWait: [(nil, "5 or 30"), ("60", "5 or 30")],
    .darkenPointer: [(nil, "hide or show"), ("lock", "hide or show")], .darkenDrops: [(nil, "cover or wait"), ("5", "cover or wait")],
    .darkenVoiceOver: [(nil, "lock or pass"), ("on", "lock or pass")], .darkenSpeakers: [(nil, "silence or play"), ("mute", "silence or play")]]

for name in H.allCases {
    let with = name == .internet ? ["--remote"] : []
    for value in good[name] ?? [nil] {
        let typed = name.rawValue + (value.map { "=" + $0 } ?? "")
        let g = given(H.read(["SillHost", typed] + with))
        check(g?.has(name) == true && g?.value(name) == value && g?.typed(name) == typed && g?.words == [], "\(typed): taken, as typed")
    }
    let refused = good[name] == nil ? [("1", "takes no value"), ("", "takes no value")] : (bad[name] ?? [])
    check(!refused.isEmpty || name == .menuSelfTest, "\(name.rawValue): what it refuses is checked")
    for (value, says) in refused {
        let typed = name.rawValue + (value.map { "=" + $0 } ?? ""), l = line(H.read(["SillHost", typed] + with))
        check(l?.hasPrefix("\(typed): ") == true && l?.contains(says) == true && l?.contains("\n") == false, "\(typed): refused, \(l ?? "TAKEN")")
    }
}
check(given(host())?.named.isEmpty == true && given(host())?.words == [], "nothing given: the host starts, as ever")
check(HostConfig.LockWait.allCases.map(\.rawValue) == [5, 30] && HostConfig.DarkenWait.allCases.map(\.rawValue) == [5, 30]
      && HostConfig.VirtualDesktopWait.allCases.map(\.rawValue) == [5, 30], "the waits are Settings' own")
let twice = given(host("--lock-wait=5", "--synthetic", "--lock-wait=30"))
check(twice?.value(.lockWait) == "5" && twice?.has(.synthetic) == true, "one given twice: the first counts, as it always did")

// MARK: What it does not know

for typed in ["--hlep", "--version", "--synthetics", "--Synthetic", "--synth", "-synthetic", "-v", "-H", "-", "--", "---help", "--remote-port", "--darken-foo=1", "--helpful",
              "-requirePairing", "-AppleLanguages", "--pair-code", "--no-sound", "--=x"] {
    let l = line(host(typed))
    check(l == "\(typed): SillHost has no such argument (SillHost --help lists them).", "\(typed): refused, \(l ?? "TAKEN")")
    check(line(host("--synthetic", typed)) == l && line(host("Safari", typed)) == l, "\(typed): refused beside ones it knows")
}
check(line(host("--no\nway\u{1B}[2J")) == "--no way[2J: SillHost has no such argument (SillHost --help lists them).", "a line break or an escape in it: still one plain line")
check((line(host("--" + String(repeating: "x", count: 5000))) ?? "").count < 200, "a very long one: cut")
// What a page or a message makes of two dashes: one long one. Taken for a window's name, it started a real host.
for typed in ["—help", "–help", "―help", "−−help", "‐‐help", "‑‑help", "‒help", "—synthetic", "—"] {
    check([line(host(typed)), line(host("--synthetic", typed)), line(host("Safari", typed))].allSatisfy { $0 == "\(typed): that is one long dash; SillHost's arguments start with two plain ones (SillHost --help lists them)." }
          && line(app(typed)) == "\(typed): that is one long dash; Sill's arguments start with two plain ones (Sill --help lists them).", "\(typed): refused by both, \(line(host(typed)) ?? "TAKEN")")
}
check(given(host("Notes — Groceries"))?.words == ["Notes — Groceries"], "a long dash inside a window's name is part of it")
check(ArgumentsRead<H>.refusedStatus == 2, "a refusal's exit status is 2, as --internet's always was")

check(given(host("-NSDocumentRevisionsDebugMode", "YES"))?.words == [] && given(host("--synthetic", "-NSDocumentRevisionsDebugMode", "YES", "Safari"))?.words == ["Safari"]
      && given(host("-NSDocumentRevisionsDebugMode"))?.words == [], "the two words Xcode adds to a program it runs are nobody's argument")
check(line(host("-NSDocumentRevisionsDebugMode", "YES", "--hlep"))?.hasPrefix("--hlep:") == true, "and hide no other")

// MARK: Which exit comes first

for h in ["--help", "-h"] {
    check(isHelp(host(h)), "\(h): the list")
    check(isHelp(host("--hlep", h)) && isHelp(host(h, "--remote=1")) && isHelp(host("--internet", h)) && isHelp(host("a", "b", h)) && isHelp(host("--print-windows", h)),
          "\(h) beside anything, right or wrong: the list, and nothing else")
}
check(line(host("--help=all")) == "--help=all: SillHost has no such argument (SillHost --help lists them).", "--help=all is not --help")
check(line(host("--internet")) == "--internet needs --remote.", "--internet alone: its line as CI reads it")
check(given(host("--internet", "--remote")) != nil && given(host("--remote=2000", "--internet")) != nil, "--internet with --remote, either order")
check(line(host("--internet", "--hlep"))?.hasPrefix("--hlep:") == true, "an unknown argument before one that needs another")
check(line(host("--remote=1", "--hlep"))?.hasPrefix("--remote=1:") == true && line(host("--hlep", "--remote=1"))?.hasPrefix("--hlep:") == true, "of two that cannot be, the first given")
check(line(host("a", "b", "--internet")) == "--internet needs --remote.", "one that needs another before the words")
check(line(host("a", "b", "--hlep"))?.hasPrefix("--hlep:") == true, "an unknown argument before the words")
check(line(host("--print-cable", "--hlep")) != nil && line(host("--encoder-selftest", "--hlep")) != nil, "a self-test beside an unknown argument does not run")

// MARK: The words

check(given(host("Safari"))?.words == ["Safari"] && given(host("--synthetic", "Google Chrome"))?.words == ["Google Chrome"], "a window's name, with a space too")
check(line(host("Google", "Chrome")) == "Chrome: SillHost takes one window's name; a name with a space goes in quotes.", "two words: the second refused")
check(line(host("")) == "\"\": an empty argument names no window.", "an empty argument (a script's empty variable)")
check(line(host("help")) == nil, "\"help\" is a window's name")
for words in [[], ["120"], ["60", "800x830"], ["800x830", "60"], ["754X784"]] {
    check(given(H.read(["SillHost", "--virtual-display-selftest"] + words))?.words == words, "--virtual-display-selftest \(words.joined(separator: " "))")
}
for (words, first) in [(["fast"], "fast"), (["60", "120"], "120"), (["800x830", "60", "754x784"], "754x784"), (["0"], "0"), (["nan"], "nan"), (["inf"], "inf"), (["800x"], "800x"), ([""], "\"\"")] {
    check(line(H.read(["SillHost", "--virtual-display-selftest"] + words))?.hasPrefix("\(first): --virtual-display-selftest takes one rate") == true,
          "--virtual-display-selftest \(words.joined(separator: " ")): \(first) refused")
}
check(SelfTestDisplay.hz("60") == 60 && SelfTestDisplay.hz("800x830") == nil && SelfTestDisplay.points("800x830")! == (800, 830) && SelfTestDisplay.points("60") == nil
      && SelfTestDisplay.points("0x830") == nil, "a rate is no size, a size no rate")

// MARK: Random command lines against the rules

struct Seeded: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 29) } }
var random = Seeded(s: 20261226)
var rights: [String] = [], wrongs: [String] = ["--hlep", "-x", "--", "--synthetic=1"]
for name in H.allCases where name != .internet && name != .virtualDisplaySelfTest {
    rights += (good[name] ?? [nil]).map { name.rawValue + ($0.map { "=" + $0 } ?? "") }
    wrongs += (bad[name] ?? []).map { name.rawValue + ($0.0.map { "=" + $0 } ?? "") }
}
var broken = 0, runs = 0, refusals = 0
for _ in 0..<20_000 {
    var typed = (0..<Int.random(in: 0...6, using: &random)).map { _ in rights.randomElement(using: &random)! }
    for _ in 0..<Int.random(in: 0...2, using: &random) { typed.insert(wrongs.randomElement(using: &random)!, at: Int.random(in: 0...typed.count, using: &random)) }
    let wrong = typed.first { wrongs.contains($0) }
    switch H.read(["SillHost"] + typed) {
    case .run(let g): runs += 1; if wrong != nil || g.named.map({ $0.name.rawValue + ($0.value.map { "=" + $0 } ?? "") }) != typed { broken += 1 }
    case .refused(let l): refusals += 1; if wrong == nil || !l.hasPrefix("\(wrong!): ") || l.contains("\n") { broken += 1 }
    case .help: broken += 1
    }
}
check(broken == 0 && runs > 4000 && refusals > 4000, "20,000 random command lines: \(runs) taken whole, \(refusals) refused by their first wrong argument, \(broken) otherwise")

// MARK: Sill.app's own program

for name in A.allCases { check(given(A.read(["Sill", name.rawValue] + (name == .noQR ? ["--pair-code"] : [])))?.has(name) == true, "Sill \(name.rawValue): taken") }
check(given(app())?.named.isEmpty == true, "Sill with nothing, as Finder, `open`, the login item and an update start it: it starts")
for left in [["-psn_0_12345"], ["-NSDocumentRevisionsDebugMode", "YES"], ["-AppleLanguages", "(de)"], ["-ApplePersistenceIgnoreState", "YES"], ["-requirePairing", "NO"],
             ["-SillLogFile", "/tmp/x y", "-SillReopenWhenStuck", "NO"], ["-SillPrivacyStep", "2"], ["/Users/x/a.txt"], ["-"]] {
    check(given(A.read(["Sill"] + left))?.named.isEmpty == true && given(A.read(["Sill", "--synthetic"] + left))?.has(.synthetic) == true, "Sill \(left.joined(separator: " ")): left alone")
}
for typed in ["--hlep", "--version", "--remote", "--", "--synthetic=1", "--pair-codes"] {
    let l = line(app(typed))
    check(l?.hasPrefix("\(typed): ") == true && l?.contains("SillHost") == false, "Sill \(typed): refused, \(l ?? "TAKEN")")
}
check(line(app("--no-qr")) == "--no-qr needs --pair-code.", "Sill --no-qr alone: refused")
check(isHelp(app("--help")) && isHelp(app("-h")) && isHelp(app("-requirePairing", "NO", "--help")), "Sill --help: the list, not a second Sill")
check(given(app("--menu-selftest=TextEdit"))?.value(.menuSelfTest) == "TextEdit", "Sill --menu-selftest=APP")
check(given(app("--virtual-display-selftest", "60", "800x830"))?.words == ["60", "800x830"], "Sill --virtual-display-selftest's rate and size reach it")
check(A.pairCode.rawValue == TerminalPairing.flag && A.noQR.rawValue == TerminalPairing.qrOffFlag, "pairing's two are TerminalPairing's")

// MARK: --help's lists

func listed<N: ArgumentName>(_ type: N.Type) {
    let lines = N.list.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    let missing = N.allCases.filter { n in !lines.contains { $0 == "  " + n.form || $0.hasPrefix("  " + n.form + " ") } }
    check(missing.isEmpty, "\(N.program) --help lists every argument\(missing.isEmpty ? "" : ", but not " + missing.map(\.form).joined(separator: ", "))")
    check(N.allCases.allSatisfy { !$0.help.isEmpty && !$0.help.contains("\n") && !$0.help.hasSuffix(".") }, "\(N.program): each in one line")
    let split = lines.firstIndex(of: "These print or test something, then end:") ?? 0
    check(N.allCases.allSatisfy { n in ((lines.firstIndex { $0 == "  " + n.form || $0.hasPrefix("  " + n.form + " ") } ?? -1) > split) == n.exits }, "\(N.program): those that end by themselves are under their own line")
    check(lines.last?.contains("--help, -h") == true, "\(N.program): --help itself")
    let docs = source("docs/BUILD-AND-RUN.md")
    check(docs.contains("```\n" + N.list + "\n```"), "docs/BUILD-AND-RUN.md carries \(N.program) --help's list word for word (Tests/checks/cli-arguments/run.sh --help-text prints it)")
}
listed(H.self); listed(A.self)

// MARK: The command lines the documents show, and what the gates pass

/// The arguments after `SillHost ` on a line of a document, up to a comment or the end of the code.
func shown(_ text: String) -> [[String]] {
    var out: [[String]] = []
    for l in text.split(separator: "\n") {
        for part in l.components(separatedBy: "SillHost ").dropFirst() where part.hasPrefix("--") || part.hasPrefix("Safari") {
            let code = part.prefix { !"`#|&;()\"“”,:".contains($0) }
            let words = code.split(separator: " ").map(String.init)
            // Up to the first word of prose; a form with brackets ("[=device|main]") is the table's, checked above.
            out.append(Array(words.prefix { $0.hasPrefix("--") || $0 == "Safari" }).map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 })
        }
    }
    return out.filter { !$0.isEmpty && !$0.contains { $0.contains("[") || $0.contains("…") || $0.hasSuffix("=") } }
}
for doc in ["docs/BUILD-AND-RUN.md", "docs/DEVELOPMENT.md", "README.md"] {
    let lines = shown(source(doc)), refused = lines.filter { l in !(l.first == "--help") && line(H.read(["SillHost"] + l)) != nil }
    check(refused.isEmpty && (doc == "README.md" || lines.count > 5), "\(doc): its \(lines.count) SillHost command lines are taken\(refused.isEmpty ? "" : ", but not " + refused.map { $0.joined(separator: " ") }.joined(separator: "; "))")
}
let ci = source(".github/workflows/ci.yml")
check(ci.contains(".build/release/SillHost --internet 2>&1") && ci.contains("\"--internet needs --remote.\"") && ci.contains("SillHost --print-reachability"), "CI's own two runs end before a host starts, with the line it reads")
/// What every gate in Scripts starts a host with (grep of 2026-12-26), beside --synthetic.
for passed in ["", "--audio", "--pairing", "--remote", "--pairing --remote", "--direct-wireless", "--no-files", "--no-files --pairing", "--no-headless-display", "--off-console-view", "--let-devices-unlock",
               "--virtual-desktop", "--virtual-desktop --pairing", "--virtual-desktop --no-virtual-desktop-apps", "--virtual-desktop --virtual-desktop-only-while-shown", "--virtual-desktop --virtual-desktop-mirrored", "--virtual-desktop --darken=any --virtual-desktop-wait=30", "--virtual-desktop=5120x2880@1:60",
               "--hdr=hdr", "--virtual-desktop --hdr=hdr", "--lock-after-session", "--lock-after-session=away", "--lock-after-session=nosleep", "--lock-after-session=afterunlock --darken=any", "--lock-after-session --lock-wait=5", "--lock-wait=5",
               "--darken=away", "--darken=any --darken-keys=pass", "--darken=any --darken-pointer=show", "--darken=any --darken-wait=30", "--darken=any --darken-drops=wait", "--darken=any --darken-voiceover=pass", "--darken=any --darken-speakers=silence"] {
    check(given(H.read(["SillHost", "--synthetic"] + passed.split(separator: " ").map(String.init))) != nil, "a gate's --synthetic \(passed)")
}

// MARK: Where the programs read them

/// A source without its comments and blank lines.
func code(_ path: String) -> [String] {
    source(path).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.hasPrefix("//") && !$0.hasPrefix("*") && !$0.hasPrefix("/*") }
}
let cli = code("Sources/SillHostCLI/main.swift"), mac = code("Sources/SillMenuBar/main.swift")
check(Array(cli.filter { !$0.hasPrefix("import ") }.prefix(2)) == ["setvbuf(stdout, nil, _IOLBF, 0)", "let arguments = HostArgument.read(CommandLine.arguments).orExit()"],
      "SillHost reads its arguments before anything else")
check(cli.filter { $0.contains("CommandLine") || $0.contains("processInfo.arguments") }.count == 1, "SillHost reads them nowhere else: a new one goes in the table (HostArgument)")
check(Array(mac.filter { !$0.hasPrefix("import ") }.prefix(5)) == ["setvbuf(stdout, nil, _IOLBF, 0)", "signal(SIGPIPE, SIG_IGN)", "AfterCrash.runIfAsked()",
      "if TerminalPairing.mode(CommandLine.arguments) == .help { TerminalPairingLink.runIfAsked() }", "let arguments = AppArgument.read(CommandLine.arguments).orExit()"],
      "Sill.app's program reads its arguments before anything else but the run a crash starts and --pair-code's own help")
check(mac.filter { $0.contains("CommandLine") }.count == 2, "Sill.app's main reads them nowhere else")
let used = cli.joined(separator: "\n")
let unused = H.allCases.filter { n in !["has", "value"].contains { used.contains("arguments.\($0)(.\(n))") } }
check(unused.isEmpty, "every argument in the table is one main.swift uses\(unused.isEmpty ? "" : ", but not " + unused.map(\.rawValue).joined(separator: ", "))")
/// The five that read them another way: the run a crash starts, whose arguments only a Sill writes; pairing's command, whose two are in the table (checked above); an agent's, whose
/// `--mcp` is; a test host's own command line, for its copy; and the program's path.
let own = [(file: "TerminalPairingLink.swift", line: "static func runIfAsked(_ arguments: [String] = CommandLine.arguments) {"),
           (file: "AgentHost.swift", line: "static func runIfAsked(_ arguments: [String] = CommandLine.arguments) {"),
           (file: "AfterCrash.swift", line: "static func runIfAsked(_ arguments: [String] = CommandLine.arguments) {"),
           (file: "Reopener.swift", line: "command = [me] + CommandLine.arguments.dropFirst()"),
           (file: "FirewallCheck.swift", line: "Bundle.main.executablePath ?? CommandLine.arguments.first")]
var strays: [String] = [], looks = 0
for folder in ["Sources/SillMenuBar", "Sources/SillHost"] {
    for f in (try? FileManager.default.contentsOfDirectory(atPath: root + "/" + folder)) ?? [] where f.hasSuffix(".swift") {
        for l in code(folder + "/" + f) where l.contains("CommandLine.arguments") || l.contains("processInfo.arguments") {
            if folder + "/" + f == "Sources/SillMenuBar/main.swift" { continue }        // read above
            let parts = l.components(separatedBy: "arguments.contains(\"").dropFirst()
            looks += parts.count
            let known = !parts.isEmpty && parts.allSatisfy { A(rawValue: String($0.prefix { $0 != "\"" })) != nil }
            if !known, !own.contains(where: { $0.file == f && l.contains($0.line) }) { strays.append("\(f): \(l)") }
        }
    }
}
check(strays.isEmpty && looks >= 3, "every argument Sill.app reads elsewhere is in its table, AppArgument (\(looks) places)\(strays.isEmpty ? "" : ": " + strays.joined(separator: "; "))")

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
