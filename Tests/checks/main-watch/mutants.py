"""Mutants of the watch on Sill's main queue (MainWatchPolicy.swift, and MainWatch.swift's reading of the main thread) and
of the wiring this check reads as text (the 2026-12-21 fix), and of when Sill opens itself again (ReopenPolicy.swift). Each changes one file in one place and must make the check
fail. The first three files' mutants are compiled from a copy; every mutant is also read from a copy of the files the check
reads, so no source is ever changed. A mutant that does not compile is NOT counted.
usage: mutants.py ROOT"""
import os, shutil, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
P = "Sources/SillHost/MainWatchPolicy.swift"
R = "Sources/SillHost/MainWatch.swift"
SINK = "Sources/SillMenuBar/CameraSink.swift"
LOCK = "Sources/SillHost/SessionLock.swift"
MODEL = "Sources/SillMenuBar/AppModel.swift"
COORD = "Sources/SillHost/StreamCoordinator.swift"
HOOKS = "Sources/SillHost/TestHooks.swift"
DOG = "Sources/SillHost/PrivacyWatchdog.swift"
A = "Sources/SillHost/ReopenPolicy.swift"
OPEN = "Sources/SillHost/Reopener.swift"
COUNT = "Sources/SillHost/ReopenCount.swift"
INPUT = "Sources/SillHost/InputInjector.swift"
PLOCK = "Sources/SillHost/PrivacyLock.swift"
KEYS = "Sources/SillHost/KeychainIdentityStore.swift"
PERMS = "Sources/SillMenuBar/Permissions.swift"
PADS = "Sources/SillHost/PadHub.swift"
FEED = "Sources/SillHost/SillMicrophoneFeed.swift"
DEVICE = "Sources/SillHost/SillMicrophoneDevice.swift"
AGENT = "Sources/SillMenuBar/AgentHost.swift"
READ = [P, R, A, SINK, LOCK, MODEL, COORD, HOOKS, DOG, OPEN, COUNT, INPUT, PLOCK, KEYS, PERMS, PADS, FEED, DEVICE, AGENT]
M = [
    # No wait of the main thread's without a bound (2026-12-25), read as text.
    ("an unlock waits for good", LOCK, "        guard done.wait(timeout: .now() + Self.upNowWait) == .success, let up", "        done.wait()\n        guard let up"),
    ("an unlock waits half a minute", LOCK, "private static let upNowWait = 0.5\n", "private static let upNowWait = 30.0\n"),
    ("no answer taken for a lock screen", LOCK, "so nothing is typed.\")\n            return false\n", "so nothing is typed.\")\n            return true\n"),
    ("the follow-up holds the main thread", COORD, "                let up = await SessionLock.shared.lockScreenUp()        //", "                let up = SessionLock.shared.lockScreenUpNow()        //"),
    ("Quit waits for the controllers for good", PADS, "        _ = done.wait(timeout: .now() + 1)\n", "        done.wait()\n"),
    ("the sound service asked at launch", FEED, "        state = SillMicrophoneDevice.stateByFiles(app: app)\n", "        state = SillMicrophoneDevice.read(app: app).state\n"),
    ("the microphone's first reading never made", FEED, "        reread()        // the first reading", "        // the first reading"),
    ("the files' state asks the sound service", DEVICE, "feedFound: false)\n    }", "feedFound: device(uid: MicrophoneSetup.feedUID) != nil)\n    }"),
    ("every permission read at each change of the status", MODEL, "                self?.permissions.refreshStatus()\n", "                self?.permissions.refresh()\n"),
    ("the camera's read with the status", PERMS, "    private func readStatus() {\n", "    private func readStatus() {\n        camera = Self.cameraAccess()\n"),
    ("a whole look without the two", PERMS, "began(\"a look at Sill's permissions\")\n        readStatus()\n", "began(\"a look at Sill's permissions\")\n"),
    # The asks.
    ("said at 30 s", P, "    static let limit: Double = 60\n", "    static let limit: Double = 30\n"),
    ("asked every minute", P, "    static let tick: Double = 20\n", "    static let tick: Double = 60\n"),
    ("one tick over an ask is enough", P, "    static let ticks = 2\n", "    static let ticks = 1\n"),
    ("the ticks not counted", P, "guard !said, passed >= MainWatchPolicy.ticks, now - last >= limit else { return .wait }", "guard !said, now - last >= limit else { return .wait }"),
    ("the time not looked at", P, "guard !said, passed >= MainWatchPolicy.ticks, now - last >= limit else { return .wait }", "guard !said, passed >= MainWatchPolicy.ticks else { return .wait }"),
    ("said at every tick", P, "guard !said, passed >= MainWatchPolicy.ticks, now - last >= limit else { return .wait }", "guard passed >= MainWatchPolicy.ticks, now - last >= limit else { return .wait }"),
    ("a second past the limit", P, "now - last >= limit else { return .wait }", "now - last > limit else { return .wait }"),
    ("a test's limit ignored", P, "now - last >= limit else { return .wait }", "now - last >= MainWatchPolicy.limit else { return .wait }"),
    ("asked again before it answered", P, "            guard asked else {\n                asked = true\n", "            guard asked, passed < 5 else {\n                asked = true\n"),
    ("an answer forgets nothing said", P, "defer { asked = false; passed = 0; said = false; last = now }", "defer { asked = false; passed = 0; last = now }"),
    ("an answer not kept", P, "defer { asked = false; passed = 0; said = false; last = now }", "defer { asked = false; passed = 0; said = false }"),
    ("the ticks over an old ask counted for the next", P, "                asked = true\n                passed = 0\n                return .ask\n            }\n            passed += 1\n", "                asked = true\n                passed = 1\n                return .ask\n            }\n            passed += 1\n"),
    ("every answer says it is back", P, "            guard said, let last else { return nil }\n", "            guard let last else { return nil }\n"),
    # Close, around a change of Sill's displays (#380).
    ("close, and said at 30 s all the same", P, "    static let closeLimit: Double = 5\n", "    static let closeLimit: Double = 30\n"),
    ("close, and asked every 5 s", P, "    static let closeTick: Double = 1\n", "    static let closeTick: Double = 5\n"),
    ("close for a second", P, "    static let closeFor: Double = 10\n", "    static let closeFor: Double = 1\n"),
    ("a change is no answer: the hang counted from the last ask", P, "            closeUntil = now + MainWatchPolicy.closeFor\n            return answered(at: now)\n",
     "            closeUntil = now + MainWatchPolicy.closeFor\n            return nil\n"),
    ("a hang that began at its end waits a minute", P, "            return now < closeUntil || (asked && !said)\n", "            return now < closeUntil\n"),
    ("close for as long as a said hang lasts", P, "            return now < closeUntil || (asked && !said)\n", "            return now < closeUntil || asked\n"),
    ("close, by the slow limit", R, "limit: isClose ? closeLimit : limit)", "limit: limit)"),
    ("a change does not hurry the asks", R, "            close = true\n            schedule()\n", "            close = true\n"),
    ("asked every second for good", R, "        if close, !stillClose {\n            close = false\n            schedule()\n        }\n", ""),
    # What Sill was doing.
    ("the outer call named", P, "if let c = inside.last {", "if let c = inside.first {"),
    ("a call left still named", P, "if inside.popLast()?.mayAsk == true { askedUntil = now }", "if inside.last?.mayAsk == true { askedUntil = now }"),
    ("a call entered not the last thing", P, "            inside.append(c)\n            last = c\n", "            inside.append(c)\n"),
    ("a handler's start not kept", P, "{ last = Crumb(what: what, at: now) }", "{ if last == nil { last = Crumb(what: what, at: now) } }"),
    # The calls.
    ("where it is left out", P, "        var out = [pc]\n", "        var out: [UInt] = []\n"),
    ("the register's address left out", P, "        if lr != 0, lr != pc { out.append(lr) }\n", ""),
    ("an address twice", P, "            if out.last != back { out.append(back) }\n", "            out.append(back)\n"),
    ("a read below the stack", P, "frame >= low, frame % 8 == 0,", "frame % 8 == 0,"),
    ("a read past the stack", P, "high >= 16, frame <= high - 16 {", "high >= 16, frame <= high - 8 {"),
    ("a frame not aligned read", P, "frame >= low, frame % 8 == 0,", "frame >= low,"),
    ("a loop in the frames followed", P, "            guard next > frame else { break }\n", "            guard next != 0 else { break }\n"),
    ("no address: walked on", P, "            guard back != 0 else { break }\n", ""),
    ("long names whole", P, "s.count > nameCap ? String(s.prefix(nameCap)) + \"…\" : s", "s"),
    ("no limit to the calls", P, "    static let frames = 24\n", "    static let frames = 100\n"),
    # TEST ONLY's words.
    ("three words read as two", P, "guard words.count == 2,", "guard words.count >= 2,"),
    ("a test's hold without an end", P, "              a <= longest, b <= longest else { return nil }", "              a <= longest else { return nil }"),
    # The reading of the main thread, live.
    ("its own thread read as the main one", R, "        guard pthread_main_np() == 0, let main = Self.main.withLock({ $0 }) else { return [] }\n", "        guard let main = Self.main.withLock({ $0 }) else { return [] }\n"),
    ("any thread noted as the main one", R, "        guard pthread_main_np() != 0 else { return }\n", ""),
    ("the main thread never noted at the start", R, "        MainStack.note()\n        queue.async { [self] in\n", "        queue.async { [self] in\n"),
    ("the frames never walked", R, "fp: fp, low: sp, high: high)", "fp: 0, low: sp, high: high)"),
    ("the calls never printed", R, "            if readsStack { Self.printCalls() }\n", ""),
    ("its answer never said", R, "                if let after { print(MainWatchPolicy.backLine(after)) }\n", "                _ = after\n"),
    ("started twice", R, "            guard timer == nil else { return }\n", ""),
    ("what Sill is in never noted", R, "        crumbs.withLock { $0.enter(what, at: now, mayAsk: mayAsk) }\n        defer {\n            let now = uptime()\n            crumbs.withLock { $0.leave(at: now) }\n        }\n", ""),
    # The wiring.
    ("W1 a call of the sink's without its bound", SINK, "        call(.devices) { [self] in\n", "        cmio.async { [self] in\n"),
    ("W2 a call queued behind a stuck one", SINK, "        guard calls.withLock({ $0.takes(what) }) else { return false }\n", ""),
    ("W3 nobody looks whether a call came back", SINK, "[weak self] in self?.lookAtCalls() } }\n", "[weak self] in _ = self } }\n"),
    ("W3b a read with no feed running never looked at", SINK, "        if what != .read || connection == nil { q.asyncAfter", "        if what != .read { q.asyncAfter"),
    ("W3c the feed's timer never looks at a late read", SINK, "            if calls.withLock({ $0.dueIn(at: Self.now) }) == 0 { lookAtCalls() }     // the read before it is late\n", ""),
    ("W4 the feed runs on while the account is away", SINK, "            round += 1\n            asking = nil\n            stopFeeding()\n            guard let device = lastDevice", "            round += 1\n            asking = nil\n            guard let device = lastDevice"),
    ("W5 looked for while away", SINK, "        case .whenBack:\n            lookWhenBack = true\n            return\n", "        case .whenBack:\n            break\n"),
    ("W6 started while CoreMediaIO is suspended", SINK, "                q.async { self.suspended(n) }\n                return\n", "                q.async { self.suspended(n) }\n"),
    ("W7 no check after a leaving", SINK, "                self.call(.check) {", "                self.call(.read) {"),
    ("W8 the camera told last", LOCK, "        if let screenNow { onScreen?(screenNow) }          // first: the cameras' suspension is a second away at most\n        if let line { print(line) }\n",
     "        if let line { print(line) }\n        if let screenNow { onScreen?(screenNow) }\n"),
    ("W9 the change read after it is stored", LOCK, "            let screenNow = gate.consoleTaken == taken ? nil : !taken\n            let after = gate.setConsoleTaken(taken).now\n",
     "            let after = gate.setConsoleTaken(taken).now\n            let screenNow = gate.consoleTaken == taken ? nil : !taken\n"),
    ("W10 the unlock's own name not heard", LOCK, "        _ = notify_register_dispatch(names[1], &unlockToken, queue) { [weak self] _ in self?.look(cause: \"the screen's unlock\") }\n", ""),
    ("W11 Sill.app's sink never told", MODEL, "        SessionLock.shared.onScreen = { [cameraSink] here in cameraSink.accountOnScreen(here) }\n", ""),
    ("W12 the watch never started", COORD, "        MainWatch.shared.start(appKitLoop: appKitLoop, testHost: server.isTestHost,\n                               reopening: Reopener.start(real: isSillApp, testHost: server.isTestHost))\n", ""),
    ("W13 a lock's change not noted", COORD, "        MainWork.began(\"a change of this Mac's lock\")\n", ""),
    ("W14 the displays' change not noted", COORD, "            MainWork.began(\"a change of this Mac's displays\")\n", ""),
    ("W14b a wake not noted", COORD, "                MainWork.began(\"a wake, or the screens' sleep\")\n", ""),
    ("W14c a switch of what streams not noted", COORD, "        MainWork.began(\"a switch of what streams\")\n", ""),
    ("W15 the variables not said ignored", HOOKS, "        \"SILL_TEST_MAIN_WATCH\", \"SILL_TEST_MAIN_STALL\", \"SILL_TEST_REOPEN\",\n", ""),
    ("W16 the calls read before the end is bounded", DOG, "        MainWatch.printCalls()          // what it hangs in, for the log (MainWatch)\n        LastRun.Store.quitting()        // Sill ends itself here, and has just said why\n        HostLog.shared.flush()\n",
     "        LastRun.Store.quitting()\n        HostLog.shared.flush()\n        MainWatch.printCalls()\n"),
    # Opening itself again: the time.
    ("R1 a sleep counts as stuck", A, "            guard asleep - self.asleep < ReopenPolicy.sleepSign else { self.from = now; lost = 0; return }\n", ""),
    ("R2 a wake keeps what was lost before it", A, "else { self.from = now; lost = 0; return }", "else { self.from = now; return }"),
    ("R3 a process that did not run counts as stuck", A, "            lost += max(0, now - max(lastTick, from) - every)\n", ""),
    ("R4 the gap before an answer counted for the next hang", A, "now - max(lastTick, from) - every", "now - lastTick - every"),
    ("R5 an answer keeps what was lost", A, "    mutating func answered(at now: Double) { from = now; lost = 0 }", "    mutating func answered(at now: Double) { from = now }"),
    ("R6 an answer starts nothing afresh", A, "    mutating func answered(at now: Double) { from = now; lost = 0 }", "    mutating func answered(at now: Double) { lost = 0 }"),
    ("R7 the loop asked twice at once", A, "            let ask = !asked || answered\n", "            let ask = true\n"),
    ("R8 the loop asked once and never again", A, "            let ask = !asked || answered\n", "            let ask = !asked\n"),
    ("R9 an old ask's answer counts", A, "    mutating func turned() { if asked { answered = true } }", "    mutating func turned() { asked = true; answered = true }"),
    # The decision.
    ("R10 never a bound", A, "        guard before < most else { return .stay(.bound) }\n", ""),
    ("R11 one more than the bound", A, "guard before < most else", "guard before <= most else"),
    ("R12 five in an hour", A, "    static let most = 3\n", "    static let most = 5\n"),
    ("R13 the bound over ten minutes", A, "    static let within: Double = 3600\n", "    static let within: Double = 600\n"),
    ("R14 a panel's loop ignored", A, "if f.loopRuns || f.asks {", "if f.asks {"),
    ("R15 macOS's question ignored", A, "if f.loopRuns || f.asks {", "if f.loopRuns {"),
    ("R16 an update's watcher ignored", A, "        if f.updating { return .hold(.update) }\n", ""),
    ("R17 the time not looked at", A, "        guard f.stuck >= f.limit else { return .wait }\n", ""),
    ("R18 turned off, and opened all the same", A, "        guard f.on else { return .stay(.off) }\n", ""),
    ("R19 no Sill.app, and opened all the same", A, "        guard f.opens else { return .stay(.notApp) }\n", ""),
    ("R20 a clock set back holds it for years", A, "{ $0 <= now && now - $0 < within }.count", "{ now - $0 < within }.count"),
    ("R21 a hold before the bound", A, "        guard before < most else { return .stay(.bound) }\n        if f.loopRuns || f.asks { return .hold(.question) }\n",
     "        if f.loopRuns || f.asks { return .hold(.question) }\n        guard before < most else { return .stay(.bound) }\n"),
    # The record.
    ("R22 the file keeps only the last", A, "        (past.filter { $0.at <= r.at && r.at - $0.at < within } + [r])", "        ([r])"),
    ("R23 the file keeps all", A, "past.filter { $0.at <= r.at && r.at - $0.at < within } + [r]", "past + [r]"),
    ("R24 a launch an hour later is Sill's own", A, "$0.why != .crash && now >= $0.at && now - $0.at <= launchedWithin ? $0 : nil", "$0.why != .crash && now >= $0.at ? $0 : nil"),
    ("R63 a crash's reopening told as a stuck Sill's", A, "$0.why != .crash && ", ""),
    ("R25 away read as at home", A, 'words[2] == "none" ? nil : words[2] == "away"', 'words[2] == "none" ? nil : false'),
    ("R26 a call that may ask forgotten inside another", P, "inside.contains { $0.mayAsk }", "inside.last?.mayAsk == true"),
    # The watch asking, live.
    ("R27 never opened again", R, "            let why = reopening.go { [self] in state.withLock { $0.watch.said } }\n", "            let why = ReopenPolicy.Stay.notStarted(\"the check\")\n"),
    ("R28 opened again at every tick", R, "            settled = true\n            print(ReopenPolicy.goLine(n))\n", "            print(ReopenPolicy.goLine(n))\n"),
    ("R29 the loop never asked", R, "        if ask {\n            CFRunLoopPerformBlock", "        if ask, limit < 0 {\n            CFRunLoopPerformBlock"),
    ("R30 a hang's hold never said for the next", R, "        if fresh { held = nil; settled = false }\n", "        if fresh { settled = false }\n"),
    ("R31 settled for good after one hang", R, "        if fresh { held = nil; settled = false }\n", "        if fresh { held = nil }\n"),
    ("R32 a hold said at every tick", R, "            if held != h { print(ReopenPolicy.holdLine(h)) }\n", "            print(ReopenPolicy.holdLine(h))\n"),
    ("R33 looked at before it is said", R, "        guard said, !settled, let reopening else { return }", "        guard !settled, let reopening else { return }"),
    ("R34 the answer not told to the time", R, "                    s.seen.answered(at: now)\n", ""),
    ("R35 what macOS may ask lost", R, "$0.enter(what, at: now, mayAsk: mayAsk)", "$0.enter(what, at: now)"),
    # A question that is over: what comes after it has its own 60 s.
    ("R57 stuck since before the question", A, "            self.from = t\n            lost = 0\n", ""),
    ("R58 a question before the last answer counts", A, "guard let from, t > from else { return }", "guard from != nil else { return }"),
    ("R59 what was lost before the question kept", A, "            self.from = t\n            lost = 0\n", "            self.from = t\n"),
    ("R60 the end of macOS's question not told to the time", R, "            if let end = question.until { s.seen.question(until: end) }\n", ""),
    ("R61 the end of a panel's not told to the time", R, "            if l.runs { s.seen.question(until: now) }\n", ""),
    ("R62 any call's end is a question's", P, "if inside.popLast()?.mayAsk == true {", "if inside.popLast() != nil {"),
    # Its wiring.
    ("R36 any host opened again", COORD, "        isSillApp = PrivacyPolicy.locksForReal(synthetic: synthetic, bundled: !testHooks)\n", "        isSillApp = true\n"),
    ("R37 the lock owed never taken over", COORD, "        if let away = reopened.owed { privacy.takeOver(away: away) }\n", ""),
    ("R38 the sized windows not noted", COORD, "        didSet { LeftBehind.windows(fits.entries.values.map { ($0.handle.element, $0.record) }) }\n", ""),
    ("R39 the variable not said ignored", HOOKS, ", \"SILL_TEST_REOPEN\"", ""),
    ("R40 the black's end not counted", DOG, "            Reopener.remember(.dark)", "            // Reopener.remember"),
    ("R41 ended before the log is on the disk", OPEN, "        within(2) { fflush(stdout); HostLog.shared.flush() }\n        guard still()", "        guard still()"),
    ("R42 ended although it answers again", OPEN, "        guard still() else { return .recovered }\n", ""),
    ("R43 ended uncounted", OPEN, "        guard remember(.stuck) else { return .unremembered }\n", "        remember(.stuck)\n"),
    ("R44 the count not read back", COUNT, "        return records(in: folder).last?.text == r.text\n", "        return true\n"),
    ("R45 ended although macOS started nothing", OPEN, "                if !p.isRunning, p.terminationStatus != 0 { return .notStarted(\"open ended with \\(p.terminationStatus)\") }\n", ""),
    ("R46 the wait to put things right without an end", OPEN, "        within(3) { LeftBehind.putRight(dry: dry) }\n", "        LeftBehind.putRight(dry: dry)\n"),
    ("R47 a dry run posts", OPEN, "        if !dry {\n            // The modifiers last", "        if true {\n            // The modifiers last"),
    ("R48 the window on Sill's display left there", OPEN, "            VirtualStage.emergencyRestore()\n", ""),
    ("R49 keys not noted", INPUT, "            LeftBehind.key(stroke.virtualKey, down: stroke.down)\n", ""),
    ("R50 buttons not noted", INPUT, "        LeftBehind.posted(event.type)\n", ""),
    ("R51 the lock owed not noted", PLOCK, "{ didSet { LeftBehind.owes(state.owed) } }", ""),
    ("R52 a question of the keychain's ends Sill", KEYS, "let added = MainWork.run(\"the keychain\", mayAsk: !dataProtection)", "let added = MainWork.run(\"the keychain\")"),
    ("R53 macOS's alert ends Sill", PERMS, "MainWork.run(\"asking macOS for Screen Recording\", mayAsk: true)", "MainWork.run(\"asking macOS for Screen Recording\")"),
    ("R54 the update's watcher never asked", MODEL, "        Reopener.whileUpdating { UpdateInstaller.readNote(AppUpdater.pendingNote) != nil }\n", ""),
    ("R55 any host takes the test's variable", OPEN, "} else if testHost, let path = env[", "} else if let path = env["),
    ("R56 a modal loop in Sill.app", PERMS, "        relaunchSuggested = true\n", "        relaunchSuggested = true\n        NSAlert().runModal()\n"),
]
caught = 0
with tempfile.TemporaryDirectory() as t:
    good = os.path.join(t, "good")
    subprocess.run([os.path.join(HERE, "build.sh"), WT, good], capture_output=True, text=True)
    if not os.path.exists(good):
        print("the check itself does not compile"); print(f"mutants caught: 0 of {len(M)}"); sys.exit(1)
    # The copy without a fault must pass, or a file missing from READ would catch every mutant (2026-12-27: AgentHost.swift was).
    clean = os.path.join(t, "clean")
    for f in READ:
        to = os.path.join(clean, f); os.makedirs(os.path.dirname(to), exist_ok=True); shutil.copy(os.path.join(WT, f), to)
    r = subprocess.run([good, clean, "wiring"], capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        print("the copy without a fault fails: " + next((l for l in r.stdout.split("\n") if l.startswith("FAIL")), "")); print(f"mutants caught: 0 of {len(M)}"); sys.exit(1)
    for name, path, old, new in M:
        text = open(os.path.join(WT, path)).read()
        if text.count(old) != 1:
            print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)", flush=True); continue
        changed = text.replace(old, new, 1)
        exe, extra = good, []
        where = os.path.join(t, "root"); shutil.rmtree(where, ignore_errors=True)
        for f in READ:
            to = os.path.join(where, f); os.makedirs(os.path.dirname(to), exist_ok=True)
            open(to, "w").write(changed if f == path else open(os.path.join(WT, f)).read())
        if path in (P, R, A):
            exe = os.path.join(t, "m")
            if os.path.exists(exe): os.remove(exe)
            files = {}
            for f in (P, R, A):
                files[f] = os.path.join(t, os.path.basename(f)); open(files[f], "w").write(changed if f == path else open(os.path.join(WT, f)).read())
            r = subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, files[P], files[R], files[A]], capture_output=True, text=True)
            if not os.path.exists(exe):
                print(f"{name}: DOES NOT COMPILE {r.stdout[:300]}", flush=True); continue
        else:
            extra = ["wiring"]
        try:
            r = subprocess.run([exe, where, *extra], capture_output=True, text=True, timeout=60)
            code, out = r.returncode, r.stdout
        except subprocess.TimeoutExpired as e:
            code, out = -9, "FAIL: stopped after 60 s"
        first = next((l for l in out.split("\n") if l.startswith("FAIL")), "")
        if code != 0: caught += 1
        print(f"{name}: {'caught' if code != 0 else 'MISSED'} {first[:130]}", flush=True)
print(f"mutants caught: {caught} of {len(M)}")
sys.exit(0 if caught == len(M) else 1)
