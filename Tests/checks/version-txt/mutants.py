"""Mutants of VersionTXT.swift (Sources/StreamProtocol): each changes it in one place and must make the check
(main.swift) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "version-txt")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/StreamProtocol/VersionTXT.swift")
orig = open(SRC).read()
MUTANTS = [
    ("K1 another key", 'public static let key = "v"', 'public static let key = "version"'),
    ("V1 a release says its build too", "guard nightly, let build, isBuild(build) else { return version }", "guard let build, isBuild(build) else { return version }"),
    ("V2 a nightly's build never said", 'return "\\(version) (\\(build))"', "return version"),
    ("V3 any version said (\"dev\")", "guard let version, isVersion(version) else { return nil }", "guard let version else { return nil }"),
    ("V4 a build not checked", "guard nightly, let build, isBuild(build) else { return version }", "guard nightly, let build else { return version }"),
    ("S1 any value shown", "guard let raw else { return nil }", "guard let raw else { return nil }\n        if !raw.isEmpty { return raw }"),
    ("S2 a lone value not checked", "if parts.count == 1 { return isVersion(raw) ? raw : nil }", "if parts.count == 1 { return raw }"),
    ("S3 the build's parentheses not checked", 'parts[1].hasPrefix("("), parts[1].hasSuffix(")"),', ""),
    ("S4 a build shown whatever it holds", "isBuild(String(parts[1].dropFirst().dropLast())) else { return nil }", "true else { return nil }"),
    ("S5 a nightly's value never shown", "guard parts.count == 2, isVersion", "guard parts.count == 3, isVersion"),
    ("F1 one part a version", "return (2...4).contains(parts.count)", "return (1...4).contains(parts.count)"),
    ("F2 five parts a version", "return (2...4).contains(parts.count)", "return (2...5).contains(parts.count)"),
    ("F3 empty parts a version", "parts.allSatisfy { (1...4).contains($0.count)", "parts.allSatisfy { (0...4).contains($0.count)"),
    ("F4 long parts a version", "parts.allSatisfy { (1...4).contains($0.count)", "parts.allSatisfy { (1...9).contains($0.count)"),
    ("F5 any digit (not only ASCII)", "static func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }", "static func isDigit(_ c: Character) -> Bool { c.isNumber }"),
    ("F6 ten-digit builds", "static func isBuild(_ s: String) -> Bool { (1...9).contains(s.count)", "static func isBuild(_ s: String) -> Bool { (1...10).contains(s.count)"),
    ("B1 beside any word", "guard saysRoute, let version else { return word }", "guard let version else { return word }"),
    ("B2 the version without its dot", 'return "\\(word) · \\(version)"', 'return "\\(word) \\(version)"'),
    ("B3 VoiceOver beside any word", 'guard saysRoute, let version else { return "" }', 'guard let version else { return "" }'),
    ("B4 VoiceOver without Sill", 'return ", Sill \\(version)"', 'return ", \\(version)"'),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "VersionTXT.swift")
    open(src, "w").write(orig.replace(old, new, 1))
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe], capture_output=True, text=True, timeout=120)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
