"""Mutants of the Language row (AppLanguage.swift, its two rows, the two Info.plist files): each changes one of them in one
place and must make the check (main.swift) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "app-language")
os.makedirs(OUT, exist_ok=True)
R, P, M, I, D = FILES = ["Sources/StreamProtocol/AppLanguage.swift", "iOSClient/HostSettingsPanel.swift", "Sources/SillMenuBar/SettingsPanes.swift",
                         "iOSClient/Info.plist", "iOSClient/Info-Debug.plist"]
KEY = "\t<key>UIPrefersShowingLanguageSettings</key>\n\t<true/>\n"
MUTANTS = [
    ("R1 a row with one language", R, ".count > 1,", ".count > 0,"),
    ("R2 a row only with three", R, ".count > 1,", ".count > 2,"),
    ("R3 Base counted", R, '.subtracting(["Base"])', ""),
    ("R4 one said twice counted twice", R, 'Set(localizations).subtracting(["Base"]).count', 'localizations.filter { $0 != "Base" }.count'),
    ("R5 the first language Sill has, not the one it is in", R, "let now = preferred.first", "let now = localizations.first"),
    ("R6 the name in English", R, "let locale = Locale(identifier: language)", 'let locale = Locale(identifier: "en")'),
    ("R7 no capital", R, "String(first).uppercased(with: locale) + name.dropFirst()", "name"),
    ("R8 the code", R, "        return name(now)", "        return now"),
    ("R9 another pane", R, "com.apple.Localization-Settings.extension", "com.apple.Keyboard-Settings.extension"),
    ("P1 Language & Region's link on the device", P, "if let language = AppLanguage.ofThisApp {\n            Rows {\n                Button {\n                    if let url = URL(string: UIApplication.openSettingsURLString)",
     "if let language = AppLanguage.ofThisApp {\n            Rows {\n                Button {\n                    if let url = URL(string: AppLanguage.macSettings)"),
    ("P2 the row on a Mac", P, "h.language = AppLanguage.ofThisApp != nil && !Self.onAMac", "h.language = AppLanguage.ofThisApp != nil"),
    ("P3 VoiceOver not told the language", P, "                .accessibilityValue(language)\n", ""),
    ("P4 no footnote", P, "            Footnote(text: Self.languageFooter)\n", ""),
    ("P5 the footnote without the way to a second language", P, " If Language isn’t there, first add a second language in the Settings app under General › Language & Region.", ""),
    ("M1 the Mac's row whatever Sill has", M, "if let language = previewLanguage ?? AppLanguage.ofThisApp {", 'if let language = Optional(previewLanguage ?? "English") {'),
    ("M2 the Mac's link gone elsewhere", M, "URL(string: AppLanguage.macSettings)", 'URL(string: "x-apple.systempreferences:")'),
    ("M3 the footnote without where the list is", M, " under Applications in Language & Region: click +, then choose Sill and a language.", " in System Settings."),
    ("I1 the release's Info.plist without the key", I, KEY, ""),
    ("I2 the Debug one", D, KEY, ""),
]
texts = {f: open(os.path.join(ROOT, f)).read() for f in FILES}
def build(src, exe):
    if os.path.exists(exe): os.remove(exe)
    return subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
same = os.path.join(OUT, "same")
c = build(os.path.join(ROOT, R), same)
if c.returncode != 0: print(c.stderr); sys.exit(1)
caught = 0
for name, file, old, new in MUTANTS:
    n = texts[file].count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    changed = os.path.join(OUT, "mutant-" + os.path.basename(file))
    open(changed, "w").write(texts[file].replace(old, new, 1))
    exe = same
    if file == R:
        exe = os.path.join(OUT, "mutant")
        c = build(changed, exe)
        if c.returncode != 0:
            print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    args = [changed if f == file else os.path.join(ROOT, f) for f in FILES[1:]]
    r = subprocess.run([exe] + args, capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
