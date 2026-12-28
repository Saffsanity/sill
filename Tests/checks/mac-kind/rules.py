"""Every Mac the iPhone and iPad app draws is drawn as its kind (MacIcon), and the Mac says its kind in kind 18.
usage: rules.py [ROOT]"""
import glob, os, re, sys
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
def read(p): return open(os.path.join(root, p), encoding="utf-8").read()
def code(t): return "\n".join(re.sub(r"(^|\s)//.*", "", l) for l in t.split("\n"))
def body(t, head):
    i = t.index(head); return t[i:t.index("\n    }\n", i)]
content, test, panel = (code(read("iOSClient/" + f)) for f in ("ContentView.swift", "ConnectionTestPage.swift", "HostSettingsPanel.swift"))
remote, host, this = code(read("iOSClient/StreamClient+Remote.swift")), code(read("Sources/SillHost/RemoteAccess.swift")), code(read("Sources/SillHost/ThisMac.swift"))
rules = []
def rule(ok, name): rules.append(bool(ok)); print(("ok   " if ok else "FAIL ") + name)

for head in ("private func macRow(", "private func macTile("):
    rule("Image(systemName: client.macSymbol(mac))" in body(content, head), f"the connect screen draws the Mac's own kind: {head})")
rule("node(macSymbol, mac)" in test and "macSymbol: client.sessionMacSymbol" in panel, "Connection Test draws the kind of the Mac this session is with")
row = body(remote, "func macSymbol(")
rule("ConnectionList.tileMac(macID: mac.macID, savedByName: mac.savedByName)" in row and "savedMac($0) }?.kind" in row,
     "a row's kind is its saved Mac's, the one its picture is of")
# `kind: "macmini"` is a Mac's kind, not a picture (the widgets' made-up shelf).
symbols = re.compile(r'(?<!kind: )"(desktopcomputer|macbook[a-z0-9.]*|laptopcomputer|macmini[a-z0-9.]*|macstudio[a-z0-9.]*|macpro[a-z0-9.]*)"')
found = sorted({os.path.basename(f) for f in glob.glob(os.path.join(root, "iOSClient", "*.swift")) if symbols.search(code(open(f, encoding="utf-8").read()))})
# TourPolicy's are the Desktop button's own picture and, as SettingsTourPolicy's, Laptop Keyboard's, not a Mac's.
rule(found == ["MacIcon.swift", "SettingsTourPolicy.swift", "TourPolicy.swift"], f"no other file names a Mac's picture itself: {found}")
rule("kind: ThisMac.kind)" in body(host, "private func currentInfo()"), "the Mac says its kind in kind 18")
rule(not re.search(r"serial|UUID|uuid|unique|platform-", this), "nothing else of this Mac is read for it")
print(f"rules: {sum(rules)} passed, {len(rules) - sum(rules)} failed")
sys.exit(0 if all(rules) else 1)
