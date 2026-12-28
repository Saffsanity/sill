"""Mutants of what kind of Mac a Mac is: each changes one place and must make the check (main.swift, or rules.py for the
sources around it) fail. usage: mutants.py ROOT [--text] (--text: only that every pattern is still in its file once)"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import module
ROOT = sys.argv[1]
K, S, I, W, T = "Sources/StreamProtocol/MacKind.swift", "iOSClient/SavedMacs.swift", "iOSClient/MacIcon.swift", "Sources/StreamProtocol/Remote.swift", "Sources/SillHost/ThisMac.swift"
M = [
    ("a word renamed", K, 'macMini = "macmini"', 'macMini = "mini"'),
    ("macOS's table not asked", K, "        if let family = families.first(where: { conforms(typeName($0.kind)) }) { return family.kind }\n", ""),
    ("the name not asked", K, "        if let productName, let family", "        if let productName, false, let family"),
    ("the plain MacBook before the others", K, '        (macBookAir, "MacBook Air"),', '        (macBook, "MacBook"), (macBookAir, "MacBook Air"),'),
    ("a name that only begins like one", K, "return product.dropFirst(name.count).first.map { !$0.isLetter && !$0.isNumber } ?? true", "return true"),
    ("a name may not end there", K, "!$0.isNumber } ?? true", "!$0.isNumber } ?? false"),
    ("an iMac Pro says nothing", K, '        if letters == "imacpro" { return iMac }\n', ""),
    ("the identifier's case kept", K, '.contains($0) }.lowercased()', '.contains($0) }.description'),
    ("Apple silicon guessed", K, "return families.first { $0.kind == letters }?.kind", "return families.first { $0.kind.hasPrefix(letters) }?.kind"),
    ("any length kept", K, "(1...longest).contains(said.utf8.count)", "!said.isEmpty"),
    ("an empty word kept", K, "(1...longest)", "(0...longest)"),
    ("capitals kept", K, "(0x61...0x7A)", "(0x41...0x7A)"),
    ("digits dropped", K, " || (0x30...0x39).contains($0)", ""),
    ("one past the digits", K, "(0x30...0x39)", "(0x2F...0x3A)"),
    ("one past the letters", K, "(0x61...0x7A)", "(0x60...0x7B)"),
    ("kind 18 loses it", W, "self.addresses = addresses; self.kind = kind", "self.addresses = addresses"),
    ("the table's tag misspelled", T, '"com.apple.device-model-code"', '"com.apple.device-model"'),
    ("the name not passed on", T, "productName: productName, model: model)\n    }", "productName: nil, model: model)\n    }"),
    ("the word taken as it came", S, "if let kind = MacKind.clean(info.kind) { next.kind = kind }", "if let kind = info.kind { next.kind = kind }"),
    ("a silent Mac forgotten", S, "if let kind = MacKind.clean(info.kind) { next.kind = kind }", "next.kind = MacKind.clean(info.kind)"),
    ("a first word stays for good", S, "{ next.kind = kind }", "{ next.kind = next.kind ?? kind }"),
    ("paired again, forgotten", S, "            mac.kind = mac.kind ?? old.kind\n", ""),
    ("paired again, the old word stays", S, "mac.kind = mac.kind ?? old.kind", "mac.kind = old.kind ?? mac.kind"),
    ("an unknown Mac is an iMac again", I, 'static let unknown = "menubar.dock.rectangle"', 'static let unknown = "desktopcomputer"'),
    ("a MacBook Pro unknown", I, '"macbookair", "macbookpro":', '"macbookair":'),
    ("a Mac mini drawn as a Mac Studio", I, 'return "macmini.gen3"', 'return "macstudio"'),
    ("a notch on every MacBook", I, '"macbookneo", "macbook": return "macbook.gen1"', '"macbookneo", "macbook": return "macbook.gen2"'),
    ("every Mac mini the small one", I, 'return "macmini.gen2"', 'return "macmini.gen3"'),
    ("the M1 MacBook Pro with a notch", K, "major < 18", "major < 17"),
    ("the first one with a notch without it", K, "major < 18", "major < 19"),
    ("the 13-inch MacBook Pro of 2022 with a notch", K, ' || model == "Mac14,7"', ""),
    ("the M2 Pro Mac mini the small one", K, ' || model == "Mac14,12"', ""),
    ("the earlier shapes never said", K, ".map { earlier($0, model: model) ?? $0 }", ""),
    ("a name SF Symbols has not", I, 'return "desktopcomputer"', 'return "imac"'),
]
C, P, N, R, H = "iOSClient/ContentView.swift", "iOSClient/ConnectionTestPage.swift", "iOSClient/HostSettingsPanel.swift", "iOSClient/StreamClient+Remote.swift", "Sources/SillHost/RemoteAccess.swift"
RULES = [
    ("R: the rows an iMac again", C, "client.macSymbol(mac))\n                    .font", '"desktopcomputer")\n                    .font'),
    ("R: the tiles an iMac again", C, "client.macSymbol(mac))\n                                .font", '"desktopcomputer")\n                                .font'),
    ("R: Connection Test an iMac again", P, "node(macSymbol, mac)", 'node("desktopcomputer", mac)'),
    ("R: Connection Test not told", N, "macSymbol: client.sessionMacSymbol", "macSymbol: MacIcon.unknown"),
    ("R: a row by its tag alone", R, "ConnectionList.tileMac(macID: mac.macID, savedByName: mac.savedByName)", "mac.macID"),
    ("R: the Mac never says it", H, "kind: ThisMac.kind)", "kind: nil)"),
]
FILES = sorted({m[1] for m in M + RULES} | {"iOSClient/TourPolicy.swift", "iOSClient/SettingsTourPolicy.swift"})
text = {f: open(os.path.join(ROOT, f), encoding="utf-8").read() for f in FILES}
for name, f, old, new in M + RULES:
    if text[f].count(old) != 1 or old == new: sys.exit(f"error: {name}: its pattern is in {f} {text[f].count(old)} times")
print(f"{len(M + RULES)} patterns match")
if "--text" in sys.argv: sys.exit(0)

caught = 0
for name, f, old, new in RULES:
    with tempfile.TemporaryDirectory() as t:
        for g, body in text.items():
            os.makedirs(os.path.dirname(os.path.join(t, g)), exist_ok=True)
            open(os.path.join(t, g), "w", encoding="utf-8").write(body.replace(old, new) if g == f else body)
        hit = subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True).returncode == 1
        caught += hit
        print(("caught " if hit else "MISSED ") + name, flush=True)
if not module.mutate("mac-kind", M, ROOT) or caught != len(RULES):
    sys.exit(f"{caught} of {len(RULES)} rules' mutants; {len(M)} others, see above")
print(f"{caught + len(M)} of {len(M + RULES)} mutants caught")
