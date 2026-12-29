"""Mutants of quick launch: each changes one file in one place, in a copy, and must make the check (main.swift, or rules.py
for the sources around it) fail. A pattern that is not in its file exactly once is an error. usage: mutants.py [--text]
--text: only that every pattern still matches."""
import os, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
Q, P, W = "QuickOpen.swift", "QuickOpenPolicy.swift", "StreamClient+QuickOpen.swift"
C, R, S, G = "StreamClient.swift", "StreamClient+Remote.swift", "StreamScreen.swift", "SettingsPager.swift"
MUTANTS = [
    ("the pass not compared", Q, ", same(given, pass) else", " else"),
    ("the pass not asked for", Q, 'let given = values.removeValue(forKey: "pass"), same(given, pass) else', 'same(values.removeValue(forKey: "pass") ?? pass, pass) else'),
    ("a short pass is one", Q, "guard let pass, isPass(pass), let given", "guard let pass, let given"),
    ("same looks at the length alone", Q, "$0 | ($1.0 ^ $1.1) } == 0", "$0 | ($1.0 ^ $1.0) } == 0"),
    ("same keeps the last byte alone", Q, "$0 | ($1.0 ^ $1.1) }", "0 & $0 | ($1.0 ^ $1.1) }"),
    ("lengths not compared", Q, "        guard x.count == y.count else { return false }\n", ""),
    ("a part may stand twice", Q, "guard let value = item.value, values.updateValue(value, forKey: item.name) == nil else", "guard let value = item.value, values.updateValue(value, forKey: item.name) != \"\" else"),
    ("anything more is let be", Q, "return values.isEmpty ? Request(", "return true ? Request("),
    ("any Mac ID read", Q, 'let mac = values.removeValue(forKey: "mac"), isMacID(mac)', 'let mac = values.removeValue(forKey: "mac")'),
    ("any app ID read", Q, 'values.removeValue(forKey: "app"), isAppID(id) else', 'values.removeValue(forKey: "app") else'),
    ("a path let be", Q, "parts.fragment == nil, parts.path.isEmpty,", "parts.fragment == nil,"),
    ("a fragment let be", Q, "parts.fragment == nil, ", ""),
    ("a user let be", Q, "parts.user == nil, ", ""),
    ("a port let be", Q, "parts.port == nil, ", ""),
    ("an unknown target is the Desktop", Q, "        default: return nil\n        }\n        return values", "        default: target = .desktop\n        }\n        return values"),
    ("a link for any Mac ID", Q, "guard isMacID(request.macID), isPass(pass) else", "guard isPass(pass) else"),
    ("a Mac twice on the shelf", Q, " && seen.insert(mac.id).inserted", ""),
    ("an app twice on the shelf", Q, " && ids.insert(app.id).inserted", ""),
    ("no cap on apps", Q, "out.count < appCap && ", ""),
    ("any icon's name", Q, "app.icon.flatMap { isIcon($0) ? $0 : nil }", "app.icon"),
    ("an icon's name of any length", Q, "name.utf8.count == 32 && ", ""),
    ("any kind", Q, "mac.kind.flatMap { isKind($0) ? $0 : nil }", "mac.kind"),
    ("a kind of any length", Q, "(1...24).contains(word.utf8.count) && ", ""),
    ("told for another pass", Q, '        shown.pass = ""\n', ""),
    ("no cap on Macs", Q, "out.count < macCap && ", ""),
    ("a last Mac not on the shelf", Q, "last.flatMap { id in out.contains { $0.id == id } ? id : nil }", "last"),
    ("what is read is trusted", Q, "return shelf(pass: read.pass, macs: read.macs, last: read.last)", "return read"),
    ("an unusable Mac dialled", P, "guard usable, !pairing else", "guard !pairing else"),
    ("a pairing taken away", P, "guard usable, !pairing else", "guard usable else"),
    ("another Mac's session taken for this one's", P, "return session == macID ? .here : .leaveFirst", "return session != nil ? .here : .leaveFirst"),
    ("the Remote row first", P, "rows.firstIndex { $0.macID == macID && !$0.remote && $0.pinned } ?? ", "rows.firstIndex { $0.macID == macID && $0.remote } ?? "),
    ("a row dialled before its Mac's record", P, "!$0.remote && $0.pinned }", "!$0.remote }"),
    ("never over", P, "guard !expired(pending, now: now) else { return (.none, nil) }", ""),
    ("acts before anything streams", P, "guard pending.answers, list.showing != .nothing, !list.locked else", "guard pending.answers, !list.locked else"),
    ("asks a session that may be gone", P, "guard pending.answers, list.showing", "guard list.showing"),
    ("a session already there dialled again", P, "since: since, dialled: true, answers: false,", "since: since, dialled: false, answers: false,"),
    ("a ping from before the tap believed", P, "if sent >= p.since { p.answers = true }", "p.answers = true"),
    ("no answer believed", P, "if sent >= p.since { p.answers = true }", "if sent < p.since { p.answers = true }"),
    ("the reconnect's session waited for too", P, "dialled: p.dialled, there: p.there)", "dialled: p.dialled, answers: p.answers, there: p.there)"),
    ("a session's end is a dial", P, "since: p.since, dialled: p.dialled,", "since: p.since, dialled: true,"),
    ("the time begins again with the next session", P, "since: p.since, dialled: p.dialled,", "since: p.since + 60, dialled: p.dialled,"),
    ("a finger on the black screen ends it", P, "{ streaming && !locked }", "{ !locked }"),
    ("typing the Mac's password ends it", P, "{ streaming && !locked }", "{ streaming }"),
    ("acts on a locked Mac", P, "guard pending.answers, list.showing != .nothing, !list.locked else", "guard pending.answers, list.showing != .nothing else"),
    ("a window picked again", P, "guard let last, let id = window(of: last.app, title: last.title, in: list.windows) else { return (toDesktop, nil) }\n            return (list.showing == .window(id) ? .none : .pick(id), nil)",
     "guard let last, let id = window(of: last.app, title: last.title, in: list.windows) else { return (toDesktop, nil) }\n            return (.pick(id), nil)"),
    ("another app's title used", P, "title: last?.app == app ? last?.title : nil", "title: last?.title"),
    ("any app's window", P, "windows.filter { $0.app == app }", "windows.filter { $0.app == app || $0.title == title }"),
    ("the Dock's window before an open one", P, "let open = its.filter { !$0.minimized }", "let open = its"),
    ("no window from the Dock", P, " ?? its.first { $0.title == title } ?? its.first)?.id", ")?.id"),
    ("a stop out of range trusted", P, "let virtual = list.virtual, (1...stops).contains(virtual) else", "let virtual = list.virtual else"),
    ("past the Virtual Desktop", P, "        if there(stop) { return (.none, nil) }\n", ""),
    ("no wait for a step", P, "            guard now - p.stepAt > (expects == virtual ? virtualAgain : stepAgain) else { return (.none, p) }\n", ""),
    ("a lost step never sent again", P, "            guard p.again < stepTries else { return (.none, nil) }\n", "            guard p.again < 0 else { return (.none, nil) }\n"),
    ("sent again without end", P, "            guard p.again < stepTries else { return (.none, nil) }\n", ""),
    ("stepped past a display being made", P, "(expects == virtual ? virtualAgain : stepAgain)", "stepAgain"),
    ("the tries of one step taken from the next", P, "        p.again = 0\n", ""),
    ("sent again as a new step", P, "            return (.stepAgain, p)\n", "            return (.step, p)\n"),
    ("never looked at again", P, "{ p.answers && p.expects != nil }", "{ false }"),
    ("looked at again on a session that may be gone", P, "{ p.answers && p.expects != nil }", "{ p.expects != nil }"),
    ("the name never used", P, "        if list.byName { return", "        if false { return"),
    ("the name sent to an older Mac", P, "        if list.byName { return", "        if true { return"),
    ("asked by name where it shows", P, "(list.showing == .desktop && list.stop == virtual ? .none : .virtualDesktop, nil)", "(.virtualDesktop, nil)"),
    ("not asked from a window", P, "(list.showing == .desktop && list.stop == virtual ? .none", "(list.showing == .desktop || list.stop == virtual ? .none"),
    ("Sill in capitals another app", Q, "app.lowercased() == sillItself", "app == sillItself"),
    ("Sill opened by a link", Q, "target = opening(.app(id))", "target = .app(id)"),
    ("Sill in a new link", Q, "switch opening(request.target) {", "switch request.target {"),
    ("Sill opened by what asks without a link", P, "switch QuickOpen.opening(pending.target) {", "switch pending.target {"),
    ("Sill on the shelf", Q, " && !isSill(app.id)", ""),
    ("Sill remembered", P, ", !QuickOpen.isSill(window.app) else", " else"),
    ("Sill takes a favorite's place", P, "ids.filter { !QuickOpen.isSill($0) }.compactMap", "ids.compactMap"),
    ("Sill takes a watched app's place", P, "memory.recent.filter { !QuickOpen.isSill($0.app) }.prefix", "memory.recent.prefix"),
    ("the Desktop never leaves the Virtual Desktop", P, "            return offVirtual(pending, list: list, now: now)\n", "            return (toDesktop, nil)\n"),
    ("the Desktop steps from any screen", P, "        if list.showing == .desktop, let stop = list.stop, stop != virtual { return (.none, nil) }\n", ""),
    ("the Desktop goes on past the main display", P, "now: now) { $0 != virtual }", "now: now) { $0 == 2 }"),
    ("Start on the Virtual Desktop undone by a widget's Desktop", P, "pending.there || !list.startsOnVirtual else", "true else"),
    ("Start on the Virtual Desktop holds a tap back too", P, "pending.there || !list.startsOnVirtual else", "!list.startsOnVirtual else"),
    ("a session there at the tap not remembered", P, "answers: false, there: true)", "answers: false)"),
    ("forgotten with that session's end", P, "dialled: p.dialled, there: p.there)", "dialled: p.dialled)"),
    ("R: the switch read of a Mac that does not take it", W, "Self.startsOnVirtualDesktop && DesktopDisplays.startOffered(host: hostDesktopStart))", "Self.startsOnVirtualDesktop)"),
    ("R: the name asked of a Mac that did not say it", W, "byName: (hostDesktopByName ?? 0) >= DesktopDisplays.byNameGeneration,", "byName: true,"),
    ("R: a step owed never looked at", W, "            if QuickOpenPolicy.waitsForStep(pending) { quickOpenList() }\n", ""),
    ("R: the name as an empty step", C, "sendAfterInput(.nextDisplay, DesktopDisplays.virtualDesktopAsk)", "sendAfterInput(.nextDisplay, Data())"),
    ("R: started as the switch does", C, "if starts, virtual { hello.desktopStart = DesktopDisplays.startOutright }", "if starts, virtual { hello.desktopStart = DesktopDisplays.startGeneration }"),
    ("R: another Mac's word kept", C, "        hostDesktopByName = nil\n", ""),
    ("a refused step waited for longer", P, "static let stepLasts = 6.0", "static let stepLasts = 9.0"),
    ("steps without end", P, "        guard p.steps < stops else { return (.none, nil) }\n", ""),
    ("back from full screen again and again", P, "            guard !p.cameBack else { return (.none, now - p.stepAt > stepLasts ? nil : p) }\n", ""),
    ("the Desktop asked for at every list", P, "            if p.expects != nil { return (.none, now - p.stepAt > stepLasts ? nil : p) }\n", ""),
    ("an app twice in the memory", P, "memory.recent.filter { $0.app != window.app }", "memory.recent"),
    ("a favorite's name forgotten", P, "listed[$1] ?? memory.names[$1]", "listed[$1]"),
    ("a favorite without a name shown by its ID", P, ".compactMap { id in memory.names[id].map { QuickOpen.App(id: id, name: $0) } }", ".map { id in QuickOpen.App(id: id, name: memory.names[id] ?? id) }"),
    ("brought: any window for one that is gone", P, "guard window == nil, let app, let name = names[app] else { return nil }", "let app = app ?? windows[0].app, name = names[app] ?? app"),
    ("brought: an app's window without its title", P, "name: names[w.app] ?? w.app, title: w.title)", 'name: names[w.app] ?? w.app, title: "")'),
    ("brought: an app that has a window, by its name alone", P, "let id = window ?? app.flatMap { self.window(of: $0, title: nil, in: windows) }", "let id = window"),
    ("a title on the shelf", P, "QuickOpen.App(id: $0.app, name: $0.name)", "QuickOpen.App(id: $0.app, name: $0.title)"),
    ("another Mac's icon", P, "before?.macs.first(where: { $0.id == macID })", "before?.macs.first(where: { $0.id == macID || macID != \"\" })"),
    ("an icon in one list alone", P, "(mac.favorites + mac.recent).first { $0.id == app && $0.icon != nil }", "mac.favorites.first { $0.id == app && $0.icon != nil }"),
    ("an app's first entry decides", P, "$0.id == app && $0.icon != nil", "$0.id == app"),
    ("the old icon stays", P, "        if let now { return now }\n", ""),
    ("a changed name is no change", P, "b.recent.map { [$0.app, $0.name] }", "b.recent.map { [$0.app, a.recent.first?.name ?? $0.name] }"),
    ("a change of the favorites' names is none", P, "a.names == b.names && a.recent", "a.recent"),
    ("a title counts as a change", P, "a.recent.map { [$0.app, $0.name] } == b.recent.map { [$0.app, $0.name] }", "a.recent == b.recent"),
    ("R: the reconnect kept for the return goes on", W, "            reconnectAtReturn = nil\n", ""),
    ("R: Settings stays over what a tap asked for", W, "            quickOpenTaps += 1\n", ""),
    ("R: the stream screen does not hear of a tap", G, "            .onChange(of: client.quickOpenTaps) { _, _ in quickOpened() }\n", ""),
    ("R: the shelf from one window's own list", W, "let stored = QuickOpenShelf.savedMacs,", "let stored = savedMacs,"),
    ("R: every title written", W, "guard !QuickOpenPolicy.sameApps(memory, before) else {", "guard memory != before else {"),
    ("R: a title never written", C, "        publishQuickOpenShelf()     // what was watched, its titles too\n", ""),
    ("R: a link without the pass counts", W, "        case .data(let data): pass = QuickOpen.decode(data)?.pass\n", "        case .data: pass = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == \"pass\" }?.value\n"),
    ("R: an unpaired row dialled", W, "homeDecision(row, macID: pending.macID, tap: true) == .pinned", "homeDecision(row, macID: pending.macID, tap: true) != .waitForTap"),
    ("R: given up at a row that cannot be dialled yet", W, "            #endif\n            return\n        }\n        let row = macs[at]", "            #endif\n            quickOpening = nil\n            return\n        }\n        let row = macs[at]"),
    ("R: a refused Mac usable", W, "$0.revoked != true && ", ""),
    ("R: titles readable while locked", W, "to: QuickOpenShelf.memoryFile, protection: .complete)", "to: QuickOpenShelf.memoryFile, protection: .none)"),
    ("R: the pass in backups", W, "isExcludedFromBackup = true", "isExcludedFromBackup = false"),
    ("R: remembers without the App Group", W, "guard QuickOpen.file != nil, !savedMacsSeeded", "guard !savedMacsSeeded"),
    ("R: the widgets told each time", W, "UserDefaults.standard.data(forKey: QuickOpenShelf.toldKey) != face else", "true else"),
    ("R: a Mac's icons from another's session", W, "now: here ? quickIcon(of: app.id) : nil", "now: quickIcon(of: app.id)"),
    ("R: the button's action goes round the rule", W, "            self.quickOpen(request, from: .button)\n", "            self.dialSaved(request.macID, why: .tap)\n"),
    ("R: a closed window takes the button's press", W, "guard let self, self.windowPlace != .gone else", "guard let self else"),
    ("R: a link let be without a word", W, "            quickOpenSays(QuickOpenPolicy.letBe(QuickOpenPolicy.refused(url, pass: pass)))\n", ""),
    ("R: one that comes without a word", W, "        quickOpenSays(QuickOpenPolicy.came(door, request.target, begin))\n", ""),
    ("R: one ended by the person without a word", W, "        quickOpenSays(QuickOpenPolicy.ended(.person))\n", ""),
    ("R: one done with without a word", W, "        if next == nil { quickOpenSays(", "        if false { quickOpenSays("),
    ("R: the Mac's log hears nothing", W, "        noteForMac(line)\n", ""),
    ("R: the record in every build", W, "        #if DEBUG\n        QuickOpenRecorder.note(line)\n        #endif\n", "        QuickOpenRecorder.note(line)\n"),
    ("another pass read as a link not Sill's", P, "== true ? .notOurs : .otherPass", "!= true ? .notOurs : .otherPass"),
    ("no shelf read as another pass", P, "guard let pass else { return .noShelf }", "guard let pass else { return .otherPass }"),
    ("a step counts for nothing", P, "|| pending.steps > 0 ", ""),
    ("the Desktop asked for on the way counts for nothing", P, "|| pending.expects != nil ", ""),
    ("back from full screen counts for nothing", P, " || pending.cameBack { return .asked }", " { return .asked }"),
    ("too late read as shown already", P, "return expired(pending, now: now) ? .late : .already", "return .already"),
    ("an app read as the last window", P, 'case .app: what = "an app"', 'case .app: what = "the last window"'),
    ("Start on the Last Window over another device's stream", P, "guard on, nothingStreams, let memory else", "guard on, let memory else"),
    ("Start on the Last Window whatever the switch", P, "guard on, nothingStreams, let memory else", "guard nothingStreams, let memory else"),
    ("Start on the Last Window after the Desktop", P, "return memory.onDesktop != true && !memory.recent.isEmpty", "return !memory.recent.isEmpty"),
    ("an older memory starts on the Desktop", P, "return memory.onDesktop != true &&", "return memory.onDesktop == false &&"),
    ("a session's end reads as the Desktop", P, "        case .nothing: break\n        case .desktop: next.onDesktop = true\n", "        case .nothing, .desktop: next.onDesktop = true\n"),
    ("Start on the Last Window on by default", P, "static let startDefaultOn = false", "static let startDefaultOn = true"),
    ("R: at every list", C, "                if firstList { self.startOnLastWindow() }\n", "                self.startOnLastWindow()\n"),
    ("R: over what the person asked for", W, "guard quickOpening == nil, let id = session?.macID, savedMac(id) != nil,", "guard let id = session?.macID, savedMac(id) != nil,"),
    ("the button read as a link", P, "\\(door.rawValue) asks for", "\\(Door.link.rawValue) asks for"),
    ("R: a new pass the widgets never hear of", W, "        if old == nil { UserDefaults.standard.removeObject(forKey: QuickOpenShelf.toldKey) }\n", ""),
    ("R: a quick launch's link read as a pairing link", R, "        if QuickOpen.isLink(url) { quickOpen(link: url); return }\n", ""),
    ("R: lost with its session", C, "        quickOpening = quickOpening.map(QuickOpenPolicy.sessionEnded)", "        quickOpening = nil"),
    ("R: the Mac's answers do not reach it", C, "                self.quickOpenHeard(sent: sent)\n", ""),
    ("R: a session from before asked at once", W, "since: pending.since)\n", "since: pending.since)\n            quickOpenList()\n"),
    ("R: the device's own pointer move ends it", C, "if byPerson, QuickOpenPolicy.inputEnds", "if QuickOpenPolicy.inputEnds"),
    ("R: what is brought is not remembered", C, "        rememberBrought(window: window, app: app)\n", ""),
    ("R: Disconnect does not end it", C, "    func disconnect() {\n        endQuickOpen()\n", "    func disconnect() {\n"),
    ("R: a pick does not end it", C, "    func select(_ source: StreamSource) {\n        endQuickOpen()\n", "    func select(_ source: StreamSource) {\n"),
]
sources = {f: open(os.path.join(ROOT, "iOSClient", f), encoding="utf-8").read() for f in (Q, P, W, C, R, S, G)}
for name, f, old, new in MUTANTS:
    if sources[f].count(old) != 1 or old == new:
        sys.exit(f"error: {name}: its pattern is in {f} {sources[f].count(old)} times")
print(f"{len(MUTANTS)} patterns match")
if "--text" in sys.argv: sys.exit(0)

def fails(name, f, old, new):
    with tempfile.TemporaryDirectory() as t:
        os.mkdir(os.path.join(t, "iOSClient"))
        for g, text in sources.items():
            open(os.path.join(t, "iOSClient", g), "w", encoding="utf-8").write(text.replace(old, new) if g == f else text)
        if f not in (Q, P):
            return subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True).returncode != 0
        shutil.copy(os.path.join(HERE, "main.swift"), t)
        built = subprocess.run(["swiftc", "-Onone", f"iOSClient/{Q}", f"iOSClient/{P}", "main.swift", "-o", "check"], cwd=t, capture_output=True, text=True)
        if built.returncode != 0:
            print(built.stderr[:600]); return None
        try: return subprocess.run(["./check"], cwd=t, capture_output=True, timeout=60).returncode != 0
        except subprocess.TimeoutExpired: return True
caught = 0
for m in MUTANTS:
    r = fails(*m)
    caught += r is True
    print(f"{m[0]}: " + ("caught" if r else "DOES NOT COMPILE" if r is None else "SURVIVED"))
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
