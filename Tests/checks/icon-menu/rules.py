"""What the sources around the icon's menu must keep to, which no compiled check sees. usage: rules.py [ROOT]"""
import os, re, sys
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
def read(p): return open(os.path.join(root, "iOSClient", p), encoding="utf-8").read()
def code(t): return "\n".join(re.sub(r"(^|\s)//.*", "", l) for l in t.split("\n"))
def body(t, head):
    i = t.find(head)
    return "" if i < 0 else t[i:t.index("\n    }\n", i)]
pure, door, app = code(read("IconMenu.swift")), code(read("IconMenuDoor.swift")), code(read("SillAppDelegate.swift"))
remote, home, window, quick = (code(read(f"StreamClient+{n}.swift")) for n in ("Remote", "Home", "Window", "QuickOpen"))
rules = []
def rule(ok, name): rules.append(bool(ok)); print(("ok   " if ok else "FAIL ") + name)

rule(re.findall(r"^import (\w+)", pure, re.M) == ["Foundation"] and re.findall(r"^import (\w+)", door, re.M) == ["UIKit"],
     "Foundation and UIKit alone")
rule(not re.search(r"forSecurityApplicationGroupIdentifier|WidgetKit|AppIntents", pure + door), "no App Group and no extension")
rule(door.count("UIApplicationShortcutItem(type:") == 1 and door.count("localizedSubtitle: nil") == 1 and "localizedTitle: row.name" in door
     and "UIApplicationShortcutIcon(systemImageName: row.symbol)" in door and "userInfo: [IconMenu.key: row.macID as NSString])" in door,
     "a row carries the Mac's name, its picture and its ID alone")
rule(not re.search(r"fingerprint|recognitionKey|addresses|typedAddresses|bundleID|\.title\b", pure + door), "no key, address, app or window's title near it")
give = body(door, "func publishIconMenu()")
rule("guard !savedMacsSeeded, !macNicknamesSeeded else { return }" in give and "guard !mockDiscovery else { return }" in give, "never a seeded run's Macs, nor the harness's")
rule("IconMenu.rows(savedMacs, name: displayName)" in give, "the saved Macs, by the names the connect screen shows")
rule("guard rows != IconMenuDoor.listed else { return }" in give, "given to iOS only when they changed")
for head in ("func storeSavedMacs()", "private func storeNicknames(", "func startRemote()"):
    rule("publishIconMenu()" in body(remote, head), f"the rows follow: {head}")
take = body(door, "func takeIconMenu()")
rule("self.quickOpen(request)" in take and "IconMenu.request(macID, connected: self.connected, session: self.session?.macID)" in take
     and not re.search(r"\bconnect\(|dialSaved\(|dialRow\(|\bdial\(", door), "a tap goes through quick launch and dials nothing itself")
begin = body(quick, "func quickOpen(_ request:")
rule("$0.revoked != true && $0.newKey != true && $0.fingerprintData != nil" in begin, "which never dials a Mac that must be paired again")
connect = begin[begin.find("case .connect:"):begin.find("case .leaveFirst:")]
rule("reconnectAtReturn = nil" in connect and "if connection != nil || remoteDial != nil { disconnect() }" in connect
     and connect.find("disconnect()") < connect.find("quickOpening = pending"), "a reconnect held or under way gives way to it")
knock = "IconMenuDoor.knock("
rule(knock in body(door, "func scene(_ scene: UIScene, willConnectTo") and knock in body(door, "func windowScene(_ windowScene"), "a tap is heard as Sill starts and while it runs")
rule("openURLContexts" not in door and "UIWindow(" not in door, "links and the window stay SwiftUI's")
rule("if connectingSceneSession.role == .windowApplication { configuration.delegateClass = SillSceneDelegate.self }" in app, "Sill's windows have that delegate, and no other scene")
rule("forName: IconMenuDoor.knocked" in window and "takeIconMenu()" in body(window, "func shown(in window:"), "the window's client takes it, whichever is first")
rule("SavedMacs.used(id, at: Date(), in: seen)" in body(home, "func homeSessionReady()"), "a session at home counts as use")
rule("if named { mac.lastConnectedAt = Date() }" in remote and "let named = session?.macID == nil" in remote, "so does one whose Mac is known only once it says so")
print(f"rules: {sum(rules)} passed, {len(rules) - sum(rules)} failed")
sys.exit(0 if all(rules) else 1)
