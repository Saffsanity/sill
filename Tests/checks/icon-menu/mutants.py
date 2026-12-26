"""Mutants of the icon's menu: each changes one place and must make the check (main.swift, or rules.py for the sources around
it) fail. usage: mutants.py ROOT [--text] (--text: only that every pattern is still in its file once)"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import module
ROOT = sys.argv[1]
I, S = "iOSClient/IconMenu.swift", "iOSClient/SavedMacs.swift"
M = [
    ("the one used longest ago first", I, "{ (usedAt($0), $1.macID) > (usedAt($1), $0.macID) }", "{ (usedAt($0), $1.macID) < (usedAt($1), $0.macID) }"),
    ("a tie as the list has it", I, "{ (usedAt($0), $1.macID) > (usedAt($1), $0.macID) }", "{ usedAt($0) > usedAt($1) }"),
    ("a tie the other way", I, "{ (usedAt($0), $1.macID) > (usedAt($1), $0.macID) }", "{ (usedAt($0), $0.macID) > (usedAt($1), $1.macID) }"),
    ("by the pairing alone", I, "mac.lastConnectedAt ?? mac.pairedAt", "mac.pairedAt"),
    ("never connected to, last", I, "mac.lastConnectedAt ?? mac.pairedAt", "mac.lastConnectedAt ?? .distantPast"),
    ("five rows", I, "static let cap = 4", "static let cap = 5"),
    ("three rows", I, "static let cap = 4", "static let cap = 3"),
    ("a name over two lines", I, 'QuickOpen.line(name(mac.macID)) ?? "Mac"', "name(mac.macID)"),
    ("the Mac's own name", I, "QuickOpen.line(name(mac.macID))", "QuickOpen.line(mac.name)"),
    ("every Mac one picture", I, "MacIcon.symbol(mac.kind)", "MacIcon.symbol(nil)"),
    ("the type renamed", I, '"me.saffer.sill.mac"', '"me.saffer.sill.open"'),
    ("the key renamed", I, 'key = "mac"', 'key = "id"'),
    ("any type", I, "guard type == Self.type, let id", "guard let id"),
    ("any word a Mac", I, ", QuickOpen.isMacID(id) else", " else"),
    ("the Mac that streams asked for again", I, "connected && session == macID ? nil : ", ""),
    ("only dialling it is enough", I, "connected && session == macID", "session == macID"),
    ("any session is enough", I, "connected && session == macID", "connected"),
    ("its last window", I, "target: .desktop)", "target: .lastWindow)"),
    ("a session leaves no trace", S, "        next[i].lastConnectedAt = at\n", ""),
    ("used by its pairing", S, "next[i].lastConnectedAt = at", "next[i].pairedAt = at"),
    ("the first Mac used", S, "guard let i = list.firstIndex(where: { $0.macID == id }) else { return nil }\n        var next = list\n        next[i].last", "guard let i = list.indices.first else { return nil }\n        var next = list\n        next[i].last"),
]
D, A = "iOSClient/IconMenuDoor.swift", "iOSClient/SillAppDelegate.swift"
R, H, W, Q = ("iOSClient/StreamClient+%s.swift" % n for n in ("Remote", "Home", "Window", "QuickOpen"))
RULES = [
    ("R: an address under the name", D, "localizedSubtitle: nil", "localizedSubtitle: savedMac(row.macID)?.lastRoute"),
    ("R: a seeded run's Macs given", D, "guard !savedMacsSeeded, !macNicknamesSeeded else", "guard !macNicknamesSeeded else"),
    ("R: the harness's Macs given", D, "        guard !mockDiscovery else { return }\n", ""),
    ("R: given to iOS every time", D, "        guard rows != IconMenuDoor.listed else { return }\n", ""),
    ("R: a paired Mac not listed", R, "        publishQuickOpenShelf()\n        publishIconMenu()\n", "        publishQuickOpenShelf()\n"),
    ("R: a new name not listed", R, "        retitleSession()\n        publishIconMenu()\n", "        retitleSession()\n"),
    ("R: nothing listed at launch", R, "there was one\n        publishIconMenu()\n", "there was one\n"),
    ("R: dials by itself", D, "self.quickOpen(request)", "self.dialSaved(request.macID, why: .tap)"),
    ("R: a refused Mac dialled", Q, "$0.revoked != true && ", ""),
    ("R: the held reconnect comes too", Q, "            reconnectAtReturn = nil\n", ""),
    ("R: a dial under way goes on", Q, "            if connection != nil || remoteDial != nil { disconnect() }\n", ""),
    ("R: deaf as Sill starts", D, "if let item = connectionOptions.shortcutItem { IconMenuDoor.knock(item, at: scene) }", "_ = connectionOptions"),
    ("R: deaf while it runs", D, "completionHandler(IconMenuDoor.knock(shortcutItem, at: windowScene))", "completionHandler(true)"),
    ("R: no scene delegate", A, "configuration.delegateClass = SillSceneDelegate.self", "_ = configuration"),
    ("R: a tap before the window's client lost", W, "        takeIconMenu()", "        "),
    ("R: a tap in a window that is there lost", W, "IconMenuDoor.knocked", "UIScene.didActivateNotification"),
    ("R: a session at home no use", H, "SavedMacs.used(id, at: Date(), in: seen)", "SavedMacs.seenOverTLS([id], in: seen)"),
    ("R: a Mac known later no use", R, "        if named { mac.lastConnectedAt = Date() }\n", ""),
]
FILES = sorted({m[1] for m in M + RULES})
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
if not module.mutate("icon-menu", M, ROOT) or caught != len(RULES):
    sys.exit(f"{caught} of {len(RULES)} rules' mutants; {len(M)} others, see above")
print(f"{caught + len(M)} of {len(M + RULES)} mutants caught")
