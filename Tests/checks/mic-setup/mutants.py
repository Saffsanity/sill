"""Mutants of MicrophoneSetup (Sources/SillHost/MicrophoneSetup.swift): each must compile and make the check fail; and of
the plug-in's version (FILES): the check as it is, run where one of the files it reads is changed, must fail.
usage: mutants.py ROOT"""
import os, shutil, subprocess, sys, tempfile
ROOT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(ROOT, "Sources/SillHost/MicrophoneSetup.swift")
MUTANTS = [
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
    ("the detail uncut", "return head + gapBetween + String(detail.prefix(200))", "return head + gapBetween + detail"),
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
    ("the quarantine and the other attributes kept", "                \"/usr/bin/xattr -crs \\\"$tmp/\\(driverName)\\\" || true\",\n", ""),
    ("a link's file cleared of its attributes", "/usr/bin/xattr -crs ", "/usr/bin/xattr -cr "),
    ("written by anyone who could before", "                \"/bin/chmod -R u=rwX,go=rX \\\"$tmp/\\(driverName)\\\"\",\n", ""),
    ("its group may write", "u=rwX,go=rX", "ug=rwX,o=rX"),
    ("a link's file made everyone's to read", "/bin/chmod -R u=rwX,go=rX ", "/bin/chmod -R -L u=rwX,go=rX "),
    ("the access lists kept", "                \"/bin/chmod -R -N \\\"$tmp/\\(driverName)\\\"\",\n", ""),
    ("the temporary folder kept", "                \"trap '/bin/rm -rf \\\"$tmp\\\"' EXIT\",\n", ""),
    ("not root's", "                \"/usr/sbin/chown -R root:wheel \\\"$tmp/\\(driverName)\\\"\",\n", ""),
    ("root's only once it is in place", ["                \"/usr/sbin/chown -R root:wheel \\\"$tmp/\\(driverName)\\\"\",\n", "                \"/usr/bin/killall coreaudiod || true\",\n            ].joined"],
     ["", "                \"/usr/sbin/chown -R root:wheel \\(quote(installedPath))\",\n                \"/usr/bin/killall coreaudiod || true\",\n            ].joined"]),
    ("the sound not restarted", "                \"/usr/bin/killall coreaudiod || true\",\n            ].joined", "            ].joined"),
    ("remove takes the folder", "return \"set -eu; /bin/rm -rf \\(quote(installedPath)); /usr/bin/killall coreaudiod || true\"",
     "return \"set -eu; /bin/rm -rf \\(quote((installedPath as NSString).deletingLastPathComponent)); /usr/bin/killall coreaudiod || true\""),
    ("without administrator privileges", " with administrator privileges\"", "\""),
    ("a team of nine", "team.count == 10 &&", "team.count >= 9 &&"),
]
PLIST, CODE, MAKE, TABLE = "Sources/SillMicrophone/Info.plist", "Sources/SillMicrophone/SillMicrophone.c", "Scripts/make-app.sh", "Tests/checks/mic-setup/versions.txt"
FILES = [
    ("the plug-in's version the app's build number", MAKE, "cp Sources/SillMicrophone/Info.plist \"$driver/Contents/Info.plist\"\n",
     "cp Sources/SillMicrophone/Info.plist \"$driver/Contents/Info.plist\"\n/usr/libexec/PlistBuddy -c \"Set :CFBundleVersion $build_number\" \"$driver/Contents/Info.plist\"\n"),
    ("the plug-in changed under the same version", CODE, "#include", "/* changed */\n#include"),
    ("its Info.plist changed under the same version", PLIST, "Apache-2.0", "Apache 2.0"),
    ("a version raised for the same plug-in", PLIST, "<string>10000</string>", "<string>10001</string>"),
    ("a table that says another version", TABLE, "\n10000 ", "\n10001 "),
]
caught = 0
orig = open(SRC).read()
for name, old, new in MUTANTS:
    text = orig
    pairs = list(zip(old, new)) if isinstance(old, list) else [(old, new)]
    if any(orig.count(o) != 1 for o, _ in pairs):
        print(f"{name}: NOT APPLIED (pattern found {[orig.count(o) for o, _ in pairs]} times)"); continue
    for o, n in pairs: text = text.replace(o, n, 1)
    with tempfile.TemporaryDirectory() as t:
        src = os.path.join(t, "MicrophoneSetup.swift"); open(src, "w").write(text)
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
with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "check")
    subprocess.run(["swiftc", "-O", "-package-name", "sill", SRC, os.path.join(HERE, "main.swift"), "-o", exe], check=True)
    for name, path, old, new in FILES:
        there = os.path.join(t, "root")
        shutil.rmtree(there, ignore_errors=True)
        for f in (PLIST, CODE, MAKE, TABLE):
            os.makedirs(os.path.dirname(os.path.join(there, f)), exist_ok=True)
            shutil.copy(os.path.join(ROOT, f), os.path.join(there, f))
        text = open(os.path.join(there, path)).read()
        if old not in text:
            print(f"{name}: NOT APPLIED"); continue
        open(os.path.join(there, path), "w").write(text.replace(old, new, 1))
        r = subprocess.run([exe], capture_output=True, text=True, timeout=120, cwd=there)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0: caught += 1; print(f"{name}: caught ({failed[0][:100] if failed else r.returncode})")
        else: print(f"{name}: NOT CAUGHT")
total = len(MUTANTS) + len(FILES)
print(f"mutants caught: {caught} of {total}")
sys.exit(0 if caught == total else 1)
