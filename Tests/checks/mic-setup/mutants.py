"""Mutants of MicrophoneSetup (Sources/SillHost/MicrophoneSetup.swift): each must compile and make the check fail.
usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
ROOT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(ROOT, "Sources/SillHost/MicrophoneSetup.swift")
MUTANTS = [
    ("reclaim manual override", "if !fresh {", "if false {"),
    ("override user on restart", "if current != sill { remember(nil) }", "if false { remember(nil) }"),
    ("lose original on takeover", "if current == sill { return true }", "if current == sill { remember(nil); return true }"),
    ("forget pending selection", "guard fresh, request != nil else { return nil }", "guard fresh, request != nil else { return false }"),
    ("confirm a pending restore", "return nil\n                }\n                fresh = request", "return true\n                }\n                fresh = request"),
    ("skip quit retry", "retryAt = 0\n            _ = update(nil", "_ = update(nil"),
    ("unlimited periodic resumes", "resumes.count < 6, ", ""),
    ("no backoff", "let delays = [1.0, 4, 15, 60]", "let delays = [1.0]"),
    ("selecting the feed always tears down", "return running ? .keep : .resume", "return .reset"),
    ("a stopped engine stays stopped", "return running ? .keep : .resume", "return .keep"),
    ("another output can play", "guard let feed, output == feed", "guard let feed"),
    ("two missing devices match", "guard let feed, output == feed", "guard output == feed"),
    ("not loaded read as set up", "        guard feedFound else { return .notLoaded }\n", ""),
    ("old never said", "        if let bundled, installed < bundled { return .old }\n", ""),
    ("old for the same version", "if let bundled, installed < bundled { return .old }", "if let bundled, installed <= bundled { return .old }"),
    ("missing read as unavailable", "guard let installed else { return bundled == nil ? .unavailable : .missing }", "guard let installed else { return .unavailable }"),
    ("old not ready", "package static func ready(_ s: State) -> Bool { s == .setUp || s == .old }", "package static func ready(_ s: State) -> Bool { s == .setUp }"),
    ("letters in a build number", "s.allSatisfy({ $0.isASCII && $0.isNumber })", "s.allSatisfy({ $0.isASCII })"),
    ("the row while unavailable", "package static func rowShown(switchOn: Bool, _ s: State) -> Bool { s != .unavailable && (switchOn || removable(s)) }",
     "package static func rowShown(switchOn: Bool, _ s: State) -> Bool { switchOn || removable(s) }"),
    ("the row with the switch off", "s != .unavailable && (switchOn || removable(s))", "s != .unavailable && switchOn"),
    ("removable when missing", "package static func removable(_ s: State) -> Bool { s == .notLoaded || s == .old || s == .setUp }",
     "package static func removable(_ s: State) -> Bool { s != .unavailable }"),
    ("restart offered as install", "            case .notLoaded: return restart\n", "            case .notLoaded: return install\n"),
    ("a straight quote", "\"Sill Microphone isn’t installed.", "\"Sill Microphone isn't installed."),
    ("the detail uncut", "return head + \" \" + String(detail.prefix(200))", "return head + \" \" + detail"),
    ("quote leaves a quote", "s.replacingOccurrences(of: \"'\", with: \"'\\\\''\")", "s.replacingOccurrences(of: \"'\", with: \"\\\\'\")"),
    ("AppleScript backslashes unescaped", ".replacingOccurrences(of: \"\\\\\", with: \"\\\\\\\\\")", ""),
    ("AppleScript quotes unescaped", ".replacingOccurrences(of: \"\\\"\", with: \"\\\\\\\"\")", ""),
    ("no signature check", "                \"/usr/bin/codesign --verify --strict -R=\\(quote(requirement(team: team))) \\\"$tmp/\\(driverName)\\\"\",\n", ""),
    ("any team", "        return id + \" and anchor apple generic and certificate leaf[subject.OU] = \\\"\\(team)\\\"\"", "        return id"),
    ("a bad team taken", "            if let team, !validTeam(team) { return nil }\n", ""),
    ("a relative path taken", "guard app.hasPrefix(\"/\"), app.hasSuffix(\".app\")", "guard app.hasSuffix(\".app\")"),
    ("a line break taken", ", !app.contains(\"\\n\") else { return nil }", " else { return nil }"),
    ("not set -e", "                \"set -eu\",\n", ""),
    ("copied straight into place", "                \"/usr/bin/ditto \\(quote(source)) \\\"$tmp/\\(driverName)\\\"\",", "                \"/usr/bin/ditto \\(quote(source)) \\(quote(installedPath))\","),
    ("the temporary folder kept", "                \"trap '/bin/rm -rf \\\"$tmp\\\"' EXIT\",\n", ""),
    ("not root's", "                \"/usr/sbin/chown -R root:wheel \\(quote(installedPath))\",\n", ""),
    ("the sound not restarted", "                \"/usr/bin/killall coreaudiod || true\",\n            ].joined", "            ].joined"),
    ("remove takes the folder", "return \"set -eu; /bin/rm -rf \\(quote(installedPath)); /usr/bin/killall coreaudiod || true\"",
     "return \"set -eu; /bin/rm -rf \\(quote((installedPath as NSString).deletingLastPathComponent)); /usr/bin/killall coreaudiod || true\""),
    ("without administrator privileges", " with administrator privileges\"", "\""),
    ("a team of nine", "team.count == 10 &&", "team.count >= 9 &&"),
]
caught = 0
orig = open(SRC).read()
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        src = os.path.join(t, "MicrophoneSetup.swift"); open(src, "w").write(orig.replace(old, new, 1))
        exe = os.path.join(t, "check")
        c = subprocess.run(["swiftc", "-O", "-package-name", "sill", src, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile\n{c.stderr[:300]}"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=120)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1; print(f"{name}: caught ({failed[0][:100] if failed else r.returncode})")
        else:
            print(f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
