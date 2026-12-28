"""Mutants of the keys the Mac does itself (kind 67): the wire, the Mac's rules and hub, the command's runner and the device's side.
Each changes one place, is compiled with the check as one module (../module.py) and must make it fail. One that never ends is stopped at
module.LIMIT and counts as caught. usage: mutants.py ROOT"""
import os, signal, subprocess, sys, threading, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import calls, module

module.LIMIT = 60       # the check itself takes about five seconds


def watch_memory(most_kb=2_000_000):
    """macOS holds no process to a memory limit, so this does: a compiler or a mutant of this script past 2 GB is stopped."""
    while True:
        for line in subprocess.run(["ps", "-axo", "pid=,ppid=,rss="], capture_output=True, text=True).stdout.splitlines():
            pid, parent, kb = map(int, line.split())
            if parent == os.getpid() and kb > most_kb:
                print(f"stopped {pid}: {kb // 1024} MB", flush=True)
                try: os.kill(pid, signal.SIGKILL)
                except ProcessLookupError: pass
        time.sleep(0.5)


threading.Thread(target=watch_memory, daemon=True).start()
W, P, H = "Sources/StreamProtocol/MacKeys.swift", "Sources/SillHost/MacKeyPolicy.swift", "Sources/SillHost/MacKeyHub.swift"
C, L, A = "Sources/SillHost/CommandRun.swift", "iOSClient/MacKeyLink.swift", "Sources/SillHost/MacKeyAway.swift"
F = "Sources/SillHost/MacFolders.swift"
N, Q = "Sources/SillHost/MacPanel.swift", "Sources/SillHost/MacAppearance.swift"
M = [
    # The wire
    ("kind 67 as 251", "Sources/StreamProtocol/StreamMessage.swift", "    case macKey = 67", "    case macKey = 251"),
    ("the list's macKeys not on the wire", "Sources/StreamProtocol/Switcher.swift", "    public var macKeys: [String]?\n", "    public var macKeys: [String]? { get { nil } set {} }\n"),
    ("a key renamed", W, "    case soundOutput\n", '    case soundOutput = "output"\n'),
    ("a reason renamed", W, "        case notThat\n", '        case notThat = "bad"\n'),
    ("a third toggle", W, "self == .muteMic || self == .stayAwake", "self == .muteMic || self == .stayAwake || self == .fill"),
    ("offered by a Mac that says nothing", W, "said?.contains(rawValue) == true", "said?.contains(rawValue) != false"),
    ("an ask past its most read", W, "guard payload.count <= maxPayload, let ask", "guard let ask"),
    ("an ask without a key", W, "!ask.key.isEmpty, ask.key.utf8.count <= 64", "ask.key.utf8.count <= 64"),
    ("a key of any length", W, "ask.key.utf8.count <= 64", "true"),
    ("an address of any length", W, "(ask.with?.utf8.count ?? 0) <= maxWith", "true"),
    ("an answer past its most read", W, "guard payload.count <= maxPayload, var answer", "guard var answer"),
    ("words not cleaned", W, "SafeText.label($0, limit: maxSay)", "$0"),
    ("names not cleaned", W, "SafeText.label(item.name, limit: maxName)", "item.name"),
    ("an item without an identifier", W, "return item.id.isEmpty || ", "return "),
    ("any number of items", W, "Array(named.prefix(maxItems))", "named"),
    ("more is never said", W, "named.count > maxItems)", "false)"),
    ("any scheme opened", W, '["http", "https"].contains(text[..<colon.lowerBound].lowercased())', "true"),
    ("a password in an address", W, "parts.user == nil, parts.password == nil, ", ""),
    ("a word is an address", W, 'host.contains(".") || host == "localhost"', "!host.isEmpty"),
    ("a line break in an address", W, "              !text.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else", "              true else"),
    # Whose press counts
    ("an unpaired device's press", P, "guard paired else { return .notPaired }", ""),
    ("a press at a locked Mac", P, "guard !locked else { return .locked }", ""),
    ("any number a second", P, "guard recent < perSecond else { return .busy }", ""),
    ("the shortcuts' switch ignored", P, "if key == .shortcut, !shortcuts { return .off }", ""),
    ("one that is not offered", P, "guard key.offered(by: offered) else { return .unknown }", ""),
    ("a color picked in the dark", P, "if key == .pickColor, dark { return .dark }", ""),
    ("a speaker that plays aloud in the dark", P, "if key == .soundOutput, dark, silenced { return .dark }", ""),
    ("Shortcut offered with its switch off", P, "case .shortcut: return shortcuts\n", "case .shortcut: return true\n"),
    ("the picker offered without the app", P, "case .pickColor, .stageManager, .quickNote, .notificationCenter, .controlCenter, .forceQuit: return appKit", "case .pickColor, .stageManager, .quickNote, .notificationCenter, .controlCenter, .forceQuit: return true"),
    ("offered where no device can pair", P, "guard identity else { return nil }", ""),
    ("a toggle always flipped", P, "ask.on ?? !now", "!now"),
    # Windows
    ("the halves overlap", P, "x: area.minX + half, y: area.minY, width: area.width - half", "x: area.minX + half - 1, y: area.minY, width: area.width - half + 1"),
    ("the right half is the left", P, "case .rightHalf: return CGRect(x: area.minX + half,", "case .rightHalf: return CGRect(x: area.minX,"),
    ("the display that holds least", P, "let most = shares.max()", "let most = shares.min()"),
    ("the display before", P, "to = areas[(at + 1) % areas.count]", "to = areas[(at + areas.count - 1) % areas.count]"),
    ("a half is no half there", P, "for shape in [MacKey.fill, .leftHalf, .rightHalf] {", "for shape in [MacKey.fill] {"),
    ("larger than the display", P, "width: min(window.width, to.width), height", "width: window.width, height"),
    ("always in the corner", P, "start + (room > 0 ? min(max(near / room, 0), 1) * left : 0)", "start"),
    ("off the display's edge", P, "min(max(near / room, 0), 1)", "(near / room)"),
    ("a wide right half hangs off", P, "let x = max(area.minX, min(got.minX, area.maxX - got.width))", "let x = max(area.minX, got.minX)"),
    ("the title bar out of reach", P, "let x = max(area.minX, min(got.minX, area.maxX - got.width))", "let x = min(got.minX, area.maxX - got.width)"),
    ("a window that stood still went", P, "near(got, asked) || !near(got, before) || near(before, asked)", "true"),
    # Sound and microphones
    ("Sill's own speaker chosen", P, "$0.plays && !$0.hidden && !$0.uid.hasPrefix(ours)", "$0.plays && !$0.hidden"),
    ("a hidden one chosen", P, "$0.plays && !$0.hidden", "$0.plays"),
    ("a microphone chosen to play on", P, "ports.filter { $0.plays && ", "ports.filter { "),
    ("the same one again", P, "all[(at + 1) % all.count]", "all[at]"),
    ("Sill Microphone muted", P, "mics.filter { !$0.uid.hasPrefix(Sound.ours) && !$0.uid.isEmpty }", "mics.filter { !$0.uid.isEmpty }"),
    ("one muted is all muted", P, "all.allSatisfy(\\.silent)", "all.contains(where: \\.silent)"),
    ("the level forgotten", P, "steps.append(.level(mic.uid, 0)); kept[mic.uid] = level", "steps.append(.level(mic.uid, 0))"),
    ("what was silent already is kept", P, "guard !mic.silent else { continue }", "if mic.silent { kept[mic.uid] = byMute; continue }"),
    ("turned up at the Mac, set back", P, "guard mic.silent else { continue }      // turned up at the Mac meanwhile", ""),
    ("a level of any size", P, "min(max(was, 0.01), 1)", "was"),
    ("silenced at the Mac stays so", P, "if !mute, steps.isEmpty, muted(mics) == true {", "if false {"),
    ("one that hears is not said", P, "real(mics).filter { !$0.canBeSilenced }", "real(mics).filter { $0.canBeSilenced }"),
    # The keys that are a shortcut of macOS's own
    ("Quick Note opens Notification Center", P, "case .quickNote: return [190]", "case .quickNote: return [212]"),
    ("the person's own shortcut for Notification Center left out", P, "return [163, 212]", "return [212]"),
    ("a shortcut that is off pressed", P, "first { $0.enabled && $0.keyCode != HotKey.unbound }", "first { $0.keyCode != HotKey.unbound }"),
    ("one with no key pressed", P, "first { $0.enabled && $0.keyCode != HotKey.unbound }", "first { $0.enabled }"),
    ("a Mac that does not say has none", P, "(table ?? defaults)[$0]", "(table ?? [:])[$0]"),
    ("what macOS comes with in place of what is set", P, "(table ?? defaults)[$0]", "defaults[$0]"),
    ("fn left out", P, "190: HotKey(enabled: true, keyCode: 12, modifiers: 0x80_0000)", "190: HotKey(enabled: true, keyCode: 12, modifiers: 0)"),
    ("Quick Note told to be Stage Manager", P, 'case (.noKeys, .quickNote): return "The shortcut for Quick Note is off.', 'case (.noKeys, .open): return "The shortcut for Quick Note is off.'),
    # What macOS shows for a key
    ("Ask Siri on a macOS without it", P, "case .askSiri: return appKit && macOS >= 27", "case .askSiri: return appKit"),
    ("Game Overlay on a macOS without it", P, "case .gameOverlay: return appKit && macOS >= 26", "case .gameOverlay: return appKit"),
    ("Siri's shortcut is the game's", P, "case .askSiri: return [261]", "case .askSiri: return [260]"),
    ("Force Quit by a shortcut macOS drops", P, "            default: return []\n", "            case .forceQuit: return [0]\n            default: return []\n"),
    ("a game not asked for", P, "Game Overlay only opens while you’re playing a game on your Mac.", "Game Overlay didn’t open on your Mac."),
    ("a time too short for the looks", P, ".askSiri: return 9", ".askSiri: return 4"),
    ("any program's window", N, "guard let owner = owner(key), window.owner == owner else { return false }", "guard owner(key) != nil else { return false }"),
    ("a notification is Notification Center", N, "&& displays.contains { MacKeyPolicy.Windows.near($0, window.frame) }", ""),
    ("a volume's picture is Control Center", N, "return window.frame.height >= 300", "return true"),
    ("one under the windows is Notification Center", N, "window.layer > 0 && displays.contains", "displays.contains"),
    ("one that came is not seen", N, "return .opened(new) }", "return nil }"),
    ("one that went is not seen", N, "return .closed(gone) }", "return nil }"),
    ("closed though it is there", N, "was.first(where: { one in !isThere.contains { $0.id == one.id } })", "was.first"),
    ("closed only as all of that program's go", N, "was.first(where: { one in !isThere.contains { $0.id == one.id } })", "isThere.isEmpty ? was.first : nil"),
    ("macOS's no not heard", N, "return .refused(said) }", "return nil }"),
    ("an old notice heard", N, "one.owner == notices && !before.contains { $0.id == one.id }", "one.owner == notices"),
    ("a notice for any key", N, "if key == .askSiri, let said", "if let said"),
    ("there at once is open", N, "over || key == .forceQuit {", "true {"),
    ("Force Quit's window waited for though there", N, "over || key == .forceQuit {", "over {"),
    ("never said that nothing came", N, "return over ? .nothing : nil", "return nil"),
    ("nothing said at the first look", N, "return over ? .nothing : nil", "return .nothing"),
    ("on any display it touches", N, "displays[home] == display { return true }", "!displays[home].isNull { return true }"),
    ("one over every display is on one", N, "return !shared.isNull && shared.width", "return false && shared.width"),
    ("one in the picture told", N, "case .inPicture: return .success(nil)", 'case .inPicture: return .success("\\(name) is open.")'),
    ("closed out of sight not told", N, "place == .inPicture ? nil :", "true ? nil :"),
    ("macOS's no is done", N, "case .refused: return .failure(No(.failed, \"Your Mac says Siri isn’t available right now. It might still be getting ready, so try again in a few minutes.\"))", "case .refused: return .success(nil)"),
    ("nothing seen is done", N, "case .nothing: return .failure(key == .gameOverlay ? No(.nothing) : No(.failed))", "case .nothing: return .success(nil)"),
    ("the game's own words left out", N, "key == .gameOverlay ? No(.nothing) : No(.failed)", "No(.failed)"),
    ("the app in front quit at once", N, "item.modifiers == 2 &&", "(item.modifiers ?? 0) & 2 != 0 &&"),
    ("no modifiers asked", N, "item.modifiers == 2 &&", ""),
    ("a grey item pressed", N, " && item.enabled != false }", " }"),
    ("esc by its key alone", N, " || item.glyph == 27 || item.char == \"\\u{1b}\" }", " }"),
    ("any item with option", N, "isEscape(item) && item.modifiers", "item.modifiers"),
    ("no look before the press", N, "let before = await look().windows\n", "let before: [MacPanel.Window] = []\n"),
    ("looked for though not pressed", N, "if let no = await press() { return .failure(no) }", "_ = await press()"),
    ("looks without a pause", N, "            await pause(Self.every)\n", ""),
    ("looks half as long", N, "static let looks = 25", "static let looks = 12"),
    ("another app's window in the log", N, "!one.owner.isEmpty && !before", "!before"),
    ("a key macOS does itself done at once", H, "case .stageManager, .quickNote: failed = pressHotKey(key)", "case .stageManager, .quickNote, .controlCenter: failed = pressHotKey(key)"),
    ("two of macOS's own at once", H, "inTime(key, \"open something of macOS's\", for: name", "inTime(key, for: name"),
    ("what there is to say left out", H, "case .success(let words): a.say = words", "case .success: break"),
    ("macOS's own wait their turn", H, ".open, .forceQuit, .notificationCenter, .controlCenter, .gameOverlay, .askSiri:\n            Task {", ".open:\n            Task {"),
    # Dark Mode
    ("Dark Mode without the call for it", P, "case .darkMode: return appKit && darkMode", "case .darkMode: return appKit"),
    ("Dark Mode without the app", P, "case .darkMode: return appKit && darkMode", "case .darkMode: return darkMode"),
    ("a macOS that no longer does it, said as any failure", P, "        case (.failed, .darkMode): return \"This version of macOS doesn’t let Sill switch between light and dark anymore.\"\n", ""),
    ("always dark", Q, "let dark = await !isDark()", "let dark = true"),
    ("the look it has asked for", Q, "let dark = await !isDark()", "let dark = await isDark()"),
    ("the call taken at its word", Q, "if await isDark() == dark {", "if true {"),
    ("not asked at all", Q, "        await set(dark)\n", ""),
    ("one look and no more", Q, "for n in 0...Self.looks {", "for n in 0...0 {"),
    ("still light said as done", Q, "return (No(.failed), \"Dark Mode", "return (nil, \"Dark Mode"),
    ("no pause between the looks", Q, "if n > 0 { await pause(Self.every) }", ""),
    ("looks past the key's time", Q, "looks = 30", "looks = 60"),
    ("Dark Mode not done", H, "case .darkMode: failed = await inTime(key, for: name) { await self.doer.switchAppearance() }", "case .darkMode: break"),
    # Disks, apps, shortcuts, colors
    ("a server ejected", P, "&& $0.local && (", "&& ("),
    ("a disk inside the Mac ejected", P, "$0.internal == false)", "$0.internal != nil)"),
    ("the Mac's own disk ejected", P, '$0.path != "/" && $0.path.hasPrefix("/Volumes/") && ', ""),
    ("the same app again", P, "$0 != now && running.contains($0)", "running.contains($0)"),
    ("an app that quit", P, "$0 != now && running.contains($0)", "$0 != now"),
    ("the screen before the use", P, "(order + front)", "(front + order)"),
    ("an app twice", P, "            order.removeAll { $0 == pid }\n            order.insert", "            order.insert"),
    ("anything given to the command", P, "guard let text, text.utf8.count == 36, let id = UUID(uuidString: text) else { return nil }\n            return id.uuidString", "return text"),
    ("the first bracket", P, 'line.lastIndex(of: "(")', 'line.firstIndex(of: "(")'),
    ("a color past its range", P, "min(max(part.isFinite ? part : 0, 0), 1)", "max(part.isFinite ? part : 0, 0)"),
    ("red last", P, "[red, green, blue]", "[blue, green, red]"),
    ("the log names what was given", P, 'else { how = "done" }', 'else { how = "done \\(ask.with ?? "")" }'),
    ("a device's own word in the log", P, '?? "a key this Sill doesn\'t know"', "?? ask.key"),
    ("words for a no of the person's own", P, "case (.cancelled, _): return nil", 'case (.cancelled, _): return "No color picked."'),
    # The hub
    ("not judged again at its turn", H, "        if let why = refusal(ask, s) { finish(ask, no(ask, No(why)), by: id, name: name); return }\n", ""),
    ("sent after a lock", H, "send(s.locked ? no(ask, No(.locked)) : answer, id)", "send(answer, id)"),
    ("a look does it", H, "ask.look == true ? await looked(ask, key) : await pressed", "false ? await looked(ask, key) : await pressed"),
    ("a refused ask is not answered", H, "            send(no(ask, No(why)), id)\n            return\n", "            return\n"),
    ("a toggle nobody else hears of", H, "for other in watching[key] ?? [] where other != id {", "for other in [ObjectIdentifier]() where other != id {"),
    ("the one that pressed hears twice", H, "where other != id {", "{"),
    ("a device that left hears on", H, "for key in watching.keys { watching[key]?.remove(id) }", ""),
    ("awake though macOS said no", H, "await self.doer.stayAwake(on) ? .success(()) : .failure(No(.failed))", "_ = await self.doer.stayAwake(on); return .success(())"),
    ("the menu not told", H, "        awakeBy = by\n        onStayAwake(by)", "        awakeBy = by"),
    ("anything opened", H, "guard let place = MacPlace.read(ask.with) else { failed = No(.notThat); break }", 'let place = MacPlace.read(ask.with) ?? .folder(ask.with ?? "/")'),
    ("a page not followed", H, "case .success(let pid): await opened(pid, name)", "case .success: break"),
    ("the list read for each who asks", H, "let reading = listing ?? Task {", "let reading = Task {"),
    ("an old list for good", H, "if listing == reading { listing = nil }", ""),
    ("a shortcut twice at once", H, "guard !runs.contains(shortcut), runs.count", "guard runs.count"),
    ("any number of shortcuts at once", H, "guard !runs.contains(shortcut), runs.count < MacKeyPolicy.Shortcuts.atOnce else", "guard !runs.contains(shortcut) else"),
    ("a shortcut that ended still runs", H, "            self.runs.remove(shortcut)\n", ""),
    ("a long shortcut answered twice", H, "            if !answered {\n                answered = true\n                self.finish(ask, failed", "            if true {\n                answered = true\n                self.finish(ask, failed"),
    ("two pickers", H, "guard !picking else { failed = No(.busy); break }", ""),
    ("a disk in use is done", H, "else if !e.busy.isEmpty { failed = No(.failed, a.say) }", ""),
    ("no disk is done", H, "if e.gone.isEmpty, e.busy.isEmpty { failed = No(.nothing) } else if", "if"),
    ("sleeps for a device removed", H, "guard !quitting, let s = standing(id), s.paired, !s.locked else { return }\n        doer.sleep()", "doer.sleep()"),
    ("quits and goes on", H, "guard !quitting, let s = standing(id) else { return }\n        let last", "guard let s = standing(id) else { return }\n        let last"),
    # What macOS does not answer
    ("a press not in the log as it begins", H, "        if ask.look != true { say(MacKeyPolicy.taken(key, device: name)) }\n", ""),
    ("a late end not said", H, "            self.say(MacKeyPolicy.late(key, why, after: seconds, device: device))\n", ""),
    ("a late end said as Sill quits", H, "guard let self, !self.quitting else { return }", "guard let self else { return }"),
    ("not in time is failed", H, "case .waiting: return .failure(No(.waiting))", "case .waiting: return .failure(No(.failed))"),
    ("still out is waited for", H, "case .out: return .failure(No(.busy))", "case .out: return .failure(No(.waiting))"),
    # Documents, Desktop and Downloads, as Sill saw them last
    ("a folder beside it is it", F, 'path.hasPrefix(own + "/")', "path.hasPrefix(own)"),
    ("a folder in it is not it", F, ' || path.hasPrefix(own + "/")', ""),
    ("the disk's reading of names", F, "let path = path.lowercased()", "let path = path"),
    ("one nobody answered did not open", F, "guard case .exited(let code) = end, let", "let code: Int32 = if case .exited(let c) = end { c } else { 1 }\n        guard let"),
    ("any end is a good one", F, "code == 0 ? .opened : .failed", ".opened"),
    ("one that opened stays so", F, "        last[folder] = code == 0 ?", "        last[folder] = code == 0 || last[folder] == .opened ?"),
    ("nothing is kept", F, "        keep(next.kept)\n", ""),
    ("nobody is told", F, "        changed(next)\n", ""),
    ("kept again and again", F, "        guard next != now else { return }\n", ""),
    ("what was kept is not read", F, "        now = MacFolders(kept: kept)\n", "        now = MacFolders()\n"),
    ("a new folder says it opened", F, 'case nil: return Line(words: String(localized: "Not opened yet"), mark: .none', 'case nil: return Line(words: String(localized: "Opened last time"), mark: .good'),
    ("no way to try again", F, 'button: String(localized: "Try Again")', "button: nil"),
    ("the place not said", F, "last.values.contains(.failed) ?", "last.values.contains(.opened) && false ?"),
    ("another place than the device's words", F, '"Privacy & Security › Files & Folders"', '"Privacy & Security › Full Disk Access"'),
    ("a line's button opens another", F, '.folder("~/\\(name)")', '.folder("~/Documents")'),
    ("an address seen as a folder", A, "        if case .folder(let typed) = place { await saw(Self.full(typed), end) }\n", '        await saw("/usr", end)\n'),
    ("a folder's end not told", A, "        if case .folder(let typed) = place { await saw(Self.full(typed), end) }\n", ""),
    ("told as it was typed", A, "await saw(Self.full(typed), end)", "await saw(typed, end)"),
    ("the row never hears one is out", H, "            self.onFolderOut(self.folderOut)\n", ""),
    ("an address counts as a folder out", H, "self.errands.out.contains(MacOpening.folderErrand)", "!self.errands.out.isEmpty"),
    ("Allow… without an end to its wait", H, "let end = await inTime(.open, MacOpening.folderErrand, for: me) { await self.doer.open(folder.place) }", "let end = await doer.open(folder.place)"),
    ("Allow… beside a key's folder", H, "inTime(.open, MacOpening.folderErrand, for: me)", 'inTime(.open, "from Settings", for: me)'),
    ("Allow… as Sill quits", H, "    func openHere(_ folder: MacFolders.Folder) async {\n        guard !quitting else { return }\n", "    func openHere(_ folder: MacFolders.Folder) async {\n"),
    ("Open without an end to its wait", H, "switch await inTime(key, MacOpening.errand(place), for: name, { await self.doer.open(place) }) {", "switch await doer.open(place) {"),
    ("the disks without an end to theirs", H, "switch await inTime(key, for: name, { await self.doer.eject() }) {", "switch await doer.eject() {"),
    ("a window key without one", H, 'failed = await inTime(key, "move a window", for: name) { await self.moveWindow(key) }', "failed = await moveWindow(key)"),
    ("two window keys at once", H, 'inTime(key, "move a window", for: name)', "inTime(key, for: name)"),
    ("on in the end and nobody told", H, "after: { self.awake(on ? name : nil); self.changed(key, on, except: nil) }", "after: { _ in }"),
    ("on in the end, its own device not told", H, "self.changed(key, on, except: nil) }", "self.changed(key, on, except: id) }"),
    ("a time past the device's own", P, "case .ejectDisks: return 150", "case .ejectDisks: return 200"),
    ("Open's time past the device's", P, "        default: return 5\n", "        default: return 12\n"),
    ("a question not pointed to", P, "case (.waiting, .open): return \"Your Mac hasn’t opened that yet. It might be asking you something, so take a look at its screen.\"", "case (.waiting, .open): return \"Your Mac hasn’t opened that yet.\""),
    ("a no in the end said as done", P, 'why.map { "not done (\\($0)) in the end" } ?? "done in the end"', '"done in the end"'),
    ("begun twice", A, "guard out.insert(name).inserted else { return .out }", "out.insert(name)"),
    ("out for good", A, "                self.out.remove(name)\n", ""),
    ("no end to the wait for the Mac", A, "try? await Task.sleep(for: .seconds(seconds))", "try? await Task.sleep(for: .seconds(seconds * 1000))"),
    ("told late though in time", A, "                limit.cancel()\n                c.resume(returning: .back(got))", "                limit.cancel()\n                late(got, 0)\n                c.resume(returning: .back(got))"),
    ("late and never told", A, "guard !settled else { return late(got, (ContinuousClock.now - began) / .seconds(1)) }", "guard !settled else { return }"),
    ("on the caller's thread", A, "Thread.detachNewThread { c.resume(returning: body()) }", "c.resume(returning: body())"),
    ("on Swift's own threads", A, "Thread.detachNewThread { c.resume(returning: body()) }", "Task.detached { c.resume(returning: body()) }"),
    ("a folder looked at where it stands", A, "guard await MacKeyAway.run({ isFolder(path) }) else", "guard isFolder(path) else"),
    ("an app opened", A, "            guard await !MacKeyAway.run({ isPackage(path) }) else { return .failure(No(.notThat)) }\n", "            _ = isPackage\n"),
    ("opened by whatever opens folders", A, 'return ["-b", finder, full(typed)]', "return [full(typed)]"),
    ("an address without its beginning", A, "return [url.absoluteString]", "return [url.path]"),
    ("a path as it was typed", A, "URL(fileURLWithPath: (typed as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL.path", "typed"),
    ("a folder not let have, not said", A, "if case .folder = place { return .failure(No(.failed, MacKeyPolicy.folderNotOpened)) }", ""),
    ("not opened is opened", A, "== .exited(0) else {", "!= .noStart else {"),
    ("an address waits for a folder", A, 'return "open an address" } else', 'return "open a folder" } else'),
    # The command's runner
    ("no end to a run", C, "timer.resume()\n", "timer.resume(); timer.suspend(); defer { timer.resume() }\n"),
    ("one that will not end is left", C, "if p.isRunning { kill(p.processIdentifier, SIGKILL) }", ""),
    ("a print kept whole", C, "if kept.count < most { kept.append(part.prefix(most - kept.count)) }", "kept.append(part)"),
    ("runs left as Sill quits", C, "for p in all where p.isRunning { p.terminate() }", ""),
    ("one starts after Sill quit", C, "        closed = true\n", ""),
    ("a stop said as an end", C, "end: wasStopped ? .stopped : ", "end: "),
    # The device's side
    ("asked of a Mac that does not offer it", L, "guard offers(key), let send else", "guard let send else"),
    ("a toggle flipped, not said", L, "on: wanted ?? (key.isToggle ? on[key].map { !$0 } : nil), then)", "on: wanted, then)"),
    ("no end to the wait", L, "after(patience) { [weak self] in self?.waiting.removeValue(forKey: n)?.then(nil) }", ""),
    ("an answer to nobody is somebody's", L, "        waiting[n] = nil\n        asked.then(answer)", "        asked.then(answer)"),
    ("a toggle's state not kept", L, "on[key] != now { on[key] = now }", "on[key] != now { }"),
    ("any key has a state", L, "MacKey(rawValue: answer.key), key.isToggle, let now", "MacKey(rawValue: answer.key), let now"),
    ("a Mac's keys kept after it", L, "if offered != nil { offered = nil }", ""),
    ("a Mac's toggles kept after it", L, "if !on.isEmpty { on = [:] }", ""),
    ("those who wait are left waiting", L, "for (_, ask) in left { ask.then(nil) }", ""),
    ("a color given twelve seconds", L, "case .pickColor: return nil", "case .pickColor: return 12"),
]
# The sources calls.py reads: each change must be a fault to it (nothing is compiled).
D, S, R, Z, K = calls.DOER, calls.COORDINATOR, calls.ROW, calls.PANES, calls.PANELS
T = [
    ("a folder opened by NSWorkspace", D, "{ await opening.open(place) { folders.saw($0, $1) } }", "{ .success(NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: \"/\") ? 1 : nil) }"),
    ("the folders forgotten at the end", D, "{ defaults?.set($0, forKey: Self.foldersKey) }", "{ _ in }"),
    ("a key's folder not seen", D, "{ await opening.open(place) { folders.saw($0, $1) } }", "{ await opening.open(place) }"),
    ("a look at the folder for its line", F, "        switch last[folder] {", "        _ = try? FileManager.default.contentsOfDirectory(atPath: folder.name)\n        switch last[folder] {"),
    ("opened as the row shows", R, "        VStack(alignment: .leading, spacing: 8) {", "        VStack(alignment: .leading, spacing: 8) { let _ = allow(.documents)"),
    ("opened as the pane shows", Z, "                let host = model.coordinator?.status.snapshot\n                OpenFoldersRow(", "                let host = model.coordinator?.status.snapshot\n                let _ = model.coordinator?.openFolder(.documents)\n                OpenFoldersRow("),
    ("awake on the main thread", D, "assertion = await MacKeyAway.run { Calls.keepAwake() }", "assertion = Calls.keepAwake()"),
    ("a disk on the main thread", D, "let disks = await MacKeyAway.run { MacKeyPolicy.Disks.toEject(Calls.mounted()) }", "let disks = MacKeyPolicy.Disks.toEject(Calls.mounted())"),
    ("the clipboard on the main thread", D, "guard await MacKeyAway.run({ Calls.copy(code) }) else", "guard NSPasteboard.general.setString(code, forType: .string) else"),
    ("Open's look on its own", D, "MacOpening(isFolder: { Calls.isFolder($0) }", "MacOpening(isFolder: { FileManager.default.fileExists(atPath: $0) }"),
    ("sleep on the main thread", D, "func sleep() { Task { await MacKeyAway.run { Calls.sleep() } } }", "func sleep() { Calls.sleep() }"),
    ("a window moved on the main thread", S, ": await MacKeyAway.run { MacKeyWindows.move(which, key, areas: areas) }", ": MacKeyWindows.move(which, key, areas: areas)"),
    ("Sill's own window moved off it", S, "let why = which.pid == getpid() ? MacKeyWindows.move(which, key, areas: areas) : await", "let why = await"),
    ("Switch App on the main thread", S, "guard pid == getpid() ? Self.bringForward(pid: pid) : await MacKeyAway.run({ Self.bringForward(pid: pid) }) else", "guard activate(pid: pid) else"),
    ("Dark Mode's call on the main thread", D, "set: { dark in await MacKeyAway.run { Calls.appearance(call, dark) } })", "set: { dark in Calls.appearance(call, dark) })"),
    ("the window list on the main thread", S, "look: { await MacKeyAway.run { MacPanelCalls.look() } }", "look: { MacPanelCalls.look() }"),
    ("the Apple menu on the main thread", S, "let menu = await MacKeyAway.run { MacPanelCalls.forceQuit(", "let menu = ({ $0() }) { MacPanelCalls.forceQuit("),
    ("an item pressed without its rule", K, "guard MacPanel.isForceQuit(raw) else { continue }", "guard MacPanel.isEscape(raw) else { continue }"),
    ("a second item pressed", K, "return (true, \"Force Quit in \\(who)\") }", "AXUIElementPerformAction(items[0], kAXPressAction as CFString); return (true, \"Force Quit in \\(who)\") }"),
    ("a window's title read", K, "info[kCGWindowLayer as String] as? Int ?? 0", "info[kCGWindowName as String] as? Int ?? 0"),
]


def read_mutants(root):
    text = {f: open(os.path.join(root, f)).read() for f in calls.FILES}
    caught = 0
    for name, f, old, new in T:
        if text[f].count(old) != 1: print(f"NOT APPLIED {name}: pattern found {text[f].count(old)} times"); continue
        hit = calls.faults(*({**text, f: text[f].replace(old, new)}[x] for x in calls.FILES))
        caught += bool(hit)
        print(f"{'caught' if hit else 'MISSED'} {name}{': ' + hit[0][:110] if hit else ''}", flush=True)
    return caught


# "--only TEXT…": the mutants whose names have one of these.
only = sys.argv[3:] if sys.argv[2:3] == ["--only"] else None
if only: M = [m for m in M if any(o in m[0] for o in only)]
read = read_mutants(sys.argv[1])
fine = module.mutate("mac-keys", M, sys.argv[1])
print(f"calls.py: {read} of {len(T)}")
sys.exit(0 if fine and read == len(T) else 1)
