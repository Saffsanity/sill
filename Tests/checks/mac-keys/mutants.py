"""Mutants of the keys the Mac does itself (kind 67): the wire, the Mac's rules and hub, the command's runner and the device's side.
Each changes one place, is compiled with the check as one module (../module.py) and must make it fail. One that never ends is stopped at
module.LIMIT and counts as caught. usage: mutants.py ROOT"""
import os, signal, subprocess, sys, threading, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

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
C, L = "Sources/SillHost/CommandRun.swift", "iOSClient/MacKeyLink.swift"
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
    ("the picker offered without the app", P, "case .pickColor, .stageManager, .quickNote, .notificationCenter, .controlCenter: return appKit", "case .pickColor, .stageManager, .quickNote, .notificationCenter, .controlCenter: return true"),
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
    ("awake though macOS said no", H, "if doer.stayAwake(on) { awake(on ? name : nil); changed(key, on, except: id) } else { failed = No(.failed) }", "_ = doer.stayAwake(on); awake(on ? name : nil); changed(key, on, except: id)"),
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
sys.exit(0 if module.mutate("mac-keys", M, sys.argv[1]) else 1)
