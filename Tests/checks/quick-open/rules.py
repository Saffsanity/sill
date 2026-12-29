"""What the sources around quick launch must keep to, which no compiled check sees. usage: rules.py [ROOT]"""
import os, re, sys
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
def read(p): return open(os.path.join(root, "iOSClient", p), encoding="utf-8").read()
def code(t): return "\n".join(re.sub(r"(^|\s)//.*", "", l) for l in t.split("\n"))
def body(t, head):
    i = t.index(head); return t[i:t.index("\n    }\n", i)]
shared, policy, wiring = code(read("QuickOpen.swift")), code(read("QuickOpenPolicy.swift")), code(read("StreamClient+QuickOpen.swift"))
remote, client, screen = code(read("StreamClient+Remote.swift")), code(read("StreamClient.swift")), code(read("StreamScreen.swift"))
pager = code(read("SettingsPager.swift"))
rules = []
def rule(ok, name): rules.append(bool(ok)); print(("ok   " if ok else "FAIL ") + name)

rule(re.findall(r"^import (\w+)", shared, re.M) == ["Foundation"] and re.findall(r"^import (\w+)", policy, re.M) == ["Foundation"],
     "the shared file and the rule import Foundation alone")
keys = r"DeviceIdentity|SecItem|kSec|UnlockPasswordStore|recognitionKey|addresses|macPreviews"
rule(not re.search(keys, shared + policy + wiring), "no key, password, address or picture in quick launch's files")
opened = body(remote, "func handleOpenURL(")
rule("if QuickOpen.isLink(url) { quickOpen(link: url); return }" in opened and opened.index("QuickOpen.isLink") < opened.index("PairLink.parse"),
     "a quick launch's link is taken before the pairing link's reader")
link = body(wiring, "func quickOpen(link url: URL)")
rule("case .data(let data): pass = QuickOpen.decode(data)?.pass\n" in link and "QuickOpen.request(from: url, pass: pass) else" in link and link.count("quickOpen(request, from: .link)") == 1 and link.count("quickOpen(") == 2,
     "a link counts only with the shelf's own pass")
go = body(wiring, "func continueQuickOpen()")
rule("pinned: row.savedID == pending.macID && homeDecision(row, macID: pending.macID, tap: true) == .pinned)" in go
     and wiring.count("connect(to:") == 1 and "dialSaved(" not in wiring and "dialRow(" not in wiring, "only a saved Mac's row is dialled, pinned to its key")
rule(go.count("quickOpening = nil") == 1 and "expired(pending, now: ProcessInfo.processInfo.systemUptime) else { quickOpening = nil; quickOpenSays(QuickOpenPolicy.ended(.late)); return }" in go,
     "a tap still on its way to its Mac is given up for its time alone, never for what a row reads meanwhile")
begin = body(wiring, "func quickOpen(_ request:")
rule("$0.revoked != true && $0.newKey != true && $0.fingerprintData != nil" in begin, "a Mac that must be paired again is not usable")
rule("quickOpening = QuickOpenPolicy.here(request.target, macID: request.macID, since: pending.since)\n" in begin and "quickOpenList()" not in begin,
     "a session from before the tap is asked nothing at once")
rule("quickOpening = quickOpening.map(QuickOpenPolicy.sessionEnded)" in body(client, "func tearDown(") and "quickOpening = nil" not in client
     and "self.quickOpenHeard(sent: sent)" in client, "a session's end leaves the request to the next, and the Mac's answers reach it")
rule("self.rememberForQuickOpen()\n                if firstList { self.startOnLastWindow() }\n                if self.quickOpenList() { return }" in client
     and "guard quickOpening == nil, let id = session?.macID, savedMac(id) != nil," in body(wiring, "func startOnLastWindow()"),
     "Start on the Last Window: at a connection's first list alone, a saved Mac's, never over a quick launch of the person's")
rule(wiring.count("onDesktop") == 2 and "onDesktop" not in body(wiring, "func rememberForQuickOpen(") and "onDesktop" not in client
     and "guard !(desktop && quickOpenActs)," in body(wiring, "func chose(desktop: Bool)"),
     "that the Desktop streams is never taken for the person's choice: a locked Mac, a window brought there and another device make it stream too")
rule("chose(desktop: source == .desktop)" in body(client, "func select(_ source: StreamSource)") and body(client, "func tapDesktop()").count("chose(desktop: true)") == 2
     and all("chose(desktop: false)" in body(client, f) for f in ("func bringToDesktop(window", "func launch(bundleID: String)")),
     "chosen: by a pick, the Desktop's button and its steps, a window or an app brought to the Desktop, an app opened")
rule("if next == nil, [.desktop, .virtualDesktop].contains(QuickOpen.opening(pending.target)) { chose(desktop: true) }" in body(wiring, "func quickOpenList()"),
     "and by a widget, even where the Desktop shows already")
rule("if byPerson, QuickOpenPolicy.inputEnds(streaming: active != .none, locked: macLocked) { endQuickOpen() }" in client,
     "the person's input ends it by the rule alone")
rule("rememberBrought(window: window, app: app)" in body(client, "func bringToDesktop(window") and "if let brought { memory = QuickOpenPolicy.watching(brought, in: memory) }" in wiring,
     "what is brought to the Desktop is remembered as watched")
rule("reconnect = nil\n            reconnectAtReturn = nil\n" in re.sub(r"\n\s*\n", "\n", begin), "a tap for another Mac ends the reconnect kept for Sill's return too, which would take its dial away")
shown = body(screen, "private func quickOpenShown()")
rule("quickOpenTaps += 1" in begin and ".onChange(of: client.quickOpenTaps) { _, _ in quickOpened() }" in pager and "open: settingsOpen, quickOpened: quickOpenShown)" in screen and "closeSettings(.done)" in shown and "drawerOpen = false" in shown,
     "Settings and the Apps list, left open, make way for what a tap asks of the Mac that streams")
kept = body(wiring, "func rememberForQuickOpen(")
rule("static var memories: [String: QuickOpenPolicy.Memory]?" in wiring and "quickMemories" not in wiring + client, "one memory for all of Sill's windows")
rule("let stored = QuickOpenShelf.savedMacs, favorites = QuickOpenShelf.favorites" in wiring and not re.search(r"(?<![.\w])(savedMacs|favoriteApps|displayName)\b", body(wiring, "func publishQuickOpenShelf()").replace("QuickOpenShelf.savedMacs", "")),
     "the shelf is made of what is stored, not of what one window read as it opened")
rule("guard !QuickOpenPolicy.sameApps(memory, before) else {" in kept and kept.index("sameApps") < kept.index("storeQuickMemory(") and "QuickOpenShelf.unwritten { storeQuickMemory(kept) }" in wiring
     and "publishQuickOpenShelf()" in body(client, "func tearDown("), "a title alone is written down as the session ends, not at every list")
for head in ("func disconnect()", "func select(_ source", "func tapDesktop()", "func bringToDesktop(window", "func launch(bundleID", "func connect(to mac: FoundMac",
             "private func sendInput(_ event: InputEvent, byPerson"):
    rule("endQuickOpen()" in body(client, head), f"the person's own tap ends a quick launch: {head}")
byname = body(client, "func showVirtualDesktop()")
rule("sendAfterInput(.nextDisplay, DesktopDisplays.virtualDesktopAsk)" in byname and client.count("virtualDesktopAsk") == 1 and wiring.count("showVirtualDesktop()") == 1
     and "byName: (hostDesktopByName ?? 0) >= DesktopDisplays.byNameGeneration," in wiring, "the Virtual Desktop's name goes only to a Mac that says it takes it")
rule("startsOnVirtual: Self.startsOnVirtualDesktop && DesktopDisplays.startOffered(host: hostDesktopStart))" in wiring, "Start on the Virtual Desktop counts only with a Mac that takes it")
rule("self.hostDesktopByName = list.desktopByName\n" in client and "        hostDesktopByName = nil\n" in client, "said by the session's own Mac, and forgotten with it")
rule("if starts, virtual { hello.desktopStart = DesktopDisplays.startOutright } else if starts, startsOnVirtualDesktop { hello.desktopStart = DesktopDisplays.startGeneration }" in client,
     "a connection a quick launch makes for it starts there outright")
rule("if QuickOpenPolicy.waitsForStep(pending) { quickOpenList() }" in body(wiring, "func quickOpenHeard("), "a step the Mac did not show is looked at again by its answers, for no list comes")
rule("endQuickOpen()" in body(remote, "func connectRemotely("), "Connect Remotely ends it too")
rule("containerURL(forSecurityApplicationGroupIdentifier: group)?" in shared and "guard QuickOpen.file != nil, !savedMacsSeeded else { return nil }" in body(wiring, "private func quickMemory()") and "guard QuickOpen.file != nil, let id" in body(wiring, "func iconsToSharpen()")
     and "guard let file = QuickOpen.file, let all" in wiring, "asleep without the App Group")
told = body(wiring, "func tellWidgets()")
rule("UserDefaults.standard.data(forKey: QuickOpenShelf.toldKey) != face else { return }" in told and wiring.count("reloadAllTimelines()") == 1
     and told.index("!= face") < told.index("reloadAllTimelines()"), "the widgets are told only when what they draw changed")
rule(client.count("tellWidgets()") == 1 and "self.gamepadActive = false" in client.split("self.tellWidgets()")[0][-120:], "and only as Sill leaves the front")
rule("now: here ? quickIcon(of: app.id) : nil" in wiring, "an icon is the connected Mac's own")
taking = body(wiring, "@MainActor func takeQuickOpens()")
rule("self.quickOpen(request, from: .button)\n            return true" in taking and "dial" not in taking, "the button's action goes the same way as a link")
rule("guard let self, self.windowPlace != .gone else { return false }" in taking, "a window closed since takes no press: the one that opens does")
rule("if old == nil { UserDefaults.standard.removeObject(forKey: QuickOpenShelf.toldKey) }" in body(wiring, "func publishQuickOpenShelf()"), "with a new pass the widgets are told again, whatever they show")
rule("protection: .complete)" in wiring and "to: QuickOpenShelf.memoryFile, protection: .complete)" in wiring, "the windows' titles are unreadable while the device is locked")
rule("isExcludedFromBackup = true" in wiring, "the pass is in no backup")
# Said, so that one which came can be told from one that never did (Noah's iPhone, 2026-12-27).
says = body(wiring, "func quickOpenSays(")
rule("noteForMac(line)\n" in says and "#if DEBUG\n        QuickOpenRecorder.note(line)\n        #endif" in says, "a quick launch's lines go to the Mac's log, and a development build keeps them")
rule(link.count("return") == link.count("quickOpenSays(") == 3, "no link is let be without a line")
rule("quickOpenSays(QuickOpenPolicy.came(door, request.target, begin))" in begin and begin.index("quickOpenSays(") < begin.index("switch begin"), "each that comes has its line, taken or not")
rule("quickOpening = nil\n        quickOpenSays(QuickOpenPolicy.ended(.person))" in body(wiring, "func endQuickOpen()") and "if next == nil { quickOpenSays(QuickOpenPolicy.ended(QuickOpenPolicy.end(pending, action," in body(wiring, "func quickOpenList()"),
     "and each that ends")
rule("absoluteString" not in wiring and wiring.rindex("#if DEBUG") < wiring.index("enum QuickOpenRecorder {"), "no link is written down, and the record is a development build's alone")
print(f"rules: {sum(rules)} passed, {len(rules) - sum(rules)} failed")
sys.exit(0 if all(rules) else 1)
