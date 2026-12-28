"""Mutants of the arguments' reading and tables: each changes one file in one place and must make the check fail. The first
list's are compiled with the check as one module (../module.py); the second's are files it reads as text, so the check's own
binary runs once for each with that file changed (SILL_CHECK_OVERLAY).
usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

E = "Sources/SillHost/CommandLineArguments.swift"
H = "Sources/SillHostCLI/HostArguments.swift"
A = "Sources/SillMenuBar/AppArguments.swift"
COMPILED = [
    ("E1 an unknown argument ignored, as before", E, 'return .refused("\\(shown(argument)): \\(program) has no such argument (\\(program) --help lists them).")', "continue"),
    ("E40 one long dash taken for a window's name", E, "if let first = argument.first, longDashes.contains(first) {", "if false, let first = argument.first, longDashes.contains(first) {"),
    ("E41 only the longest of them known", E, '["\\u{2010}", "\\u{2011}", "\\u{2012}", "\\u{2013}", "\\u{2014}", "\\u{2015}", "\\u{2212}"]', '["\\u{2014}"]'),
    ("E2 --help only alone", E, 'given.contains("--help") || given.contains("-h")', 'given == ["--help"] || given == ["-h"]'),
    ("E3 -h not known", E, 'given.contains("--help") || given.contains("-h")', 'given.contains("--help")'),
    ("E4 a wrong value ignored, as before", E, 'if let why = name.refusal(value) { return .refused("\\(shown(argument)): \\(why)") }', "if name.refusal(value) != nil { continue }"),
    ("E5 a value where none belongs taken", E, 'case (.none, _?): return "\\(rawValue) takes no value."', "case (.none, _?): return nil"),
    ("E6 a missing value taken", E, 'refusal(value ?? "") ?? (value == nil ? "takes a value: \\(rawValue)=\\(shown)." : nil)', "value.flatMap(refusal)"),
    ("E7 a missing name taken", E, '(value == nil ? "takes a value: \\(rawValue)=\\(shown)." : nil)', "nil"),
    ("E8 one dash left alone by every program", E, 'if leavesSingleDash, !argument.hasPrefix("--")', 'if !argument.hasPrefix("--")'),
    ("E9 one dash refused by every program", E, 'if leavesSingleDash, !argument.hasPrefix("--") { continue }', ""),
    ("E10 --internet alone starts a host", E, 'if let other = name.needs, !all.contains(other) { return .refused("\\(name.rawValue) needs \\(other.rawValue).") }', "_ = name.needs"),
    ("E11 the words never judged", E, "if let why = refusal(words: words, given: all) { return .refused(why) }", ""),
    ("E12 a value cut at its last =", E, 'argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)', 'argument.split(separator: "=", omittingEmptySubsequences: false)'),
    ("E13 an empty value read as none", E, "let value = parts.count == 2 ? parts[1] : nil", "let value = parts.count == 2 && !parts[1].isEmpty ? parts[1] : nil"),
    ("E14 the last of two counts", E, "named.first { $0.name == name }?.value", "named.last { $0.name == name }?.value"),
    ("E15 a refusal as long as what was typed", E, "SafeText.label(argument, limit: 120)", "SafeText.label(argument, limit: 9000)"),
    ("E16 a line break kept in the refusal", E, "let label = SafeText.label(argument, limit: 120)", "let label = argument"),
    ("E17 exit status 0 for a refusal", E, "static var refusedStatus: Int32 { 2 }", "static var refusedStatus: Int32 { 0 }"),
    ("E18 the list without the ones that end", E, "+ rows(true) +", "+"),
    ("E19 a self-test takes any words", E, "} else { return word }", "}"),
    ("E20 a rate of nothing", E, "(1...1000).contains($0)", "$0 < 1000"),
    ("E21 a size of no width", E, "w > 0, h > 0", "h > 0"),
    ("E22 SillHost run from Xcode refused", E, "given.removeSubrange(at..<min(at + 2, given.count))", "_ = at"),
    ("E23 Xcode's YES read as a window", E, "min(at + 2, given.count)", "min(at + 1, given.count)"),
    ("H1 port 80", H, "(1024...65535)", "(1...65535)"),
    ("H2 any port at all", H, 'Int($0).map((1024...65535).contains) == true ? nil : "takes a port from 1024 to 65535."', "$0.isEmpty ? \"takes a port from 1024 to 65535.\" : nil"),
    ("H3 any size of desktop", H, "VirtualDesktopBudget.flagRefusal($0)", "$0.isEmpty ? VirtualDesktopBudget.flagRefusal($0) : nil"),
    ("H4 --darken=off taken", H, "HostConfig.Darken.allCases.filter { $0 != .off }.map(\\.rawValue)", "HostConfig.Darken.allCases.map(\\.rawValue)"),
    ("H5 any color", H, "HDRChoice.typed($0) != nil ? nil : HDRWords.typed", "$0.isEmpty ? HDRWords.typed : nil"),
    ("H6 a wait of 7 s to lock", H, "case .lockWait: return .oneOf(HostConfig.LockWait.allCases.map { String($0.rawValue) }", 'case .lockWait: return .oneOf(["5", "7", "30"]'),
    ("H7 one lock word wrong is enough to take it", H, 'split(separator: ",").allSatisfy', 'split(separator: ",").contains'),
    ("H8 --internet needs nothing", H, "self == .internet ? .remote : nil", "nil"),
    ("H9 two windows' names", H, "words.count < 2 ? nil", "words.count < 3 ? nil"),
    ("H10 an empty window name", H, 'if words.contains("") { return', "if false { return"),
    ("H11 a self-test's words read as a window", H, "if given.contains(.virtualDisplaySelfTest) {", "if given.isEmpty {"),
    ("H12 a misspelled argument in the table", H, '"--no-clipboard-images"', '"--no-clipboard-image"'),
    ("H13 --synthetic changed", H, 'case synthetic = "--synthetic"', 'case synthetic = "--test"'),
    ("H14 --print-windows listed as starting a host", H, "case .printReachability, .printCable, .printWindows, .encoderSelfTest, .menuSelfTest", "case .printReachability, .printCable, .encoderSelfTest, .menuSelfTest"),
    ("H15 a changed line of --help the page has not", H, '"take no files from devices"', '"take no files"'),
    ("H16 the command line leaves one dash alone", H, "static let leavesSingleDash = false", "static let leavesSingleDash = true"),
    ("A1 Sill.app refuses macOS's own arguments", A, "static let leavesSingleDash = true", "static let leavesSingleDash = false"),
    ("A2 Sill.app does not know --synthetic", A, 'case synthetic = "--synthetic"', 'case synthetic = "--test-pattern"'),
    ("A3 --no-qr alone starts Sill", A, "self == .noQR ? .pairCode : nil", "nil"),
    ("A4 --menu-selftest takes no app", A, 'self == .menuSelfTest ? .optional("APP") { _ in nil } : .none', ".none"),
]
C = "Sources/SillHostCLI/main.swift"
M = "Sources/SillMenuBar/main.swift"
D = "docs/BUILD-AND-RUN.md"
READ = "let arguments = HostArgument.read(CommandLine.arguments).orExit()\n"
TEXT = [
    ("T1 SillHost touches the window server before it reads its arguments", C, READ, "_ = CGMainDisplayID()\n" + READ),
    ("T2 a flag read past the table", C, "arguments.has(.noFillPicture)", 'CommandLine.arguments.contains("--no-fill-picture")'),
    ("T3 an argument listed and never used", C, "config.offConsoleView = arguments.has(.offConsoleView)", ""),
    ("T4 Sill.app starts its log first", M, "let arguments = AppArgument.read(", "HostLog.shared.configure(keepLines: 1, fileURL: nil)\nlet arguments = AppArgument.read("),
    ("T5 Sill.app reads an argument past the table", "Sources/SillMenuBar/AppModel.swift", 'let synthetic = CommandLine.arguments.contains("--synthetic")', 'let synthetic = CommandLine.arguments.contains("--test")'),
    ("T8 Sill.app reads one in a function of its own", "Sources/SillMenuBar/AppModel.swift", 'let synthetic = CommandLine.arguments.contains("--synthetic")',
     'let synthetic = Set(CommandLine.arguments).contains("--test")'),
    ("T9 the run a crash starts is refused", M, "AfterCrash.runIfAsked()\n", "_ = AppArgument.read(CommandLine.arguments).orExit()\nAfterCrash.runIfAsked()\n"),
    ("T6 the page without one argument", D, "  --pen-selftest ", "  --pen-test "),
    ("T7 the page shows a command that is refused", D, "SillHost --print-cable #", "SillHost --print-cables #"),
]


def text_mutants(root):
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "check")
        ok, log = module.build("cli-arguments", root, exe)
        if not ok: raise SystemExit(log[:400])
        for i, (name, rel, old, new) in enumerate(TEXT):
            text = open(os.path.join(root, rel)).read()
            if text.count(old) != 1:
                print(f"NOT APPLIED {name}: pattern found {text.count(old)} times", flush=True); continue
            over = os.path.join(t, str(i)); os.makedirs(os.path.dirname(os.path.join(over, rel)))
            open(os.path.join(over, rel), "w").write(text.replace(old, new))
            r = subprocess.run([exe], capture_output=True, text=True, cwd=root, env=dict(os.environ, SILL_CHECK_OVERLAY=over))
            failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
            caught += r.returncode != 0
            print(f"{'caught' if r.returncode else 'MISSED'} {name}: {len(failed)} failing{', e.g. ' + failed[0][:110] if failed else ''}", flush=True)
    return caught


root = os.path.abspath(sys.argv[1])
os.chdir(root)   # the check reads the repository from where it runs
said = text_mutants(root)
compiled = module.mutate("cli-arguments", COMPILED, root)
print(f"the files read as text: {said} of {len(TEXT)}")
if said != len(TEXT) or not compiled: print("mutants caught: 0 of 1"); sys.exit(1)
print(f"mutants caught: {len(TEXT) + len(COMPILED)} of {len(TEXT) + len(COMPILED)}")
