"""Mutants of opening Sill again after a crash (CrashReopenPolicy.swift, CrashCatch.swift, CrashReopen.swift) and of its wiring,
which the check reads as text. Each changes one file in one place and must make the check fail. Sources and mutants are copies in
a temporary folder; the repository is never changed. None may make a process of the check crash for macOS (a report, perhaps a
window): what would (the handler's stack, the signals' own ends, a signal not caught) is read as text, and the check stops before
its real parts when a rule fails.
usage: mutants.py ROOT"""
import os, shutil, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import module
P = "Sources/SillHost/CrashReopenPolicy.swift"
C = "Sources/SillHost/CrashCatch.swift"
R = "Sources/SillHost/CrashReopen.swift"
OPEN = "Sources/SillHost/Reopener.swift"
LAST = "Sources/SillHost/LastRunStore.swift"
AFTER = "Sources/SillMenuBar/AfterCrash.swift"
APP = "Sources/SillMenuBar/AppDelegate.swift"
MAIN = "Sources/SillMenuBar/main.swift"
K = "Sources/SillHost/ReopenPolicy.swift"
N = "Sources/SillHost/ReopenCount.swift"
READ = [P, C, R, K, N, OPEN, LAST, AFTER, APP, MAIN]
M = [
    # The decision.
    ("D1 opened again at every crash", P, "        if f.opened, !(f.ran >= minute) { return .stay(.again(f.ran.isFinite ? max(0, f.ran) : 0)) }\n", ""),
    ("D2 half a minute is enough", P, "    static let minute: Double = 60\n", "    static let minute: Double = 30\n"),
    ("D3 never again once it did", P, "if f.opened, !(f.ran >= minute) {", "if f.opened {"),
    ("D4 the first crash soon after a launch counts as the second", P, "if f.opened, !(f.ran >= minute) {", "if !(f.ran >= minute) {"),
    ("D5 a time that can't be opens it", P, "if f.opened, !(f.ran >= minute) {", "if f.opened, f.ran < minute {"),
    ("D6 the minute itself too soon", P, "!(f.ran >= minute)", "!(f.ran > minute)"),
    ("D7 beside a Sill still there", P, "        guard f.gone else { return .stay(.stillThere) }\n", ""),
    ("D8 beside another Sill", P, "        if f.open { return .stay(.open) }\n", ""),
    ("D9 beside the update's watcher", P, "        if f.updating { return .stay(.update) }\n", ""),
    ("D10 opened after any signal", P, "        guard name(f.signal) != nil else { return .stay(.notACrash) }\n", ""),
    ("D11 a quit from outside is a crash", P, "(SIGFPE, \"SIGFPE\"), (SIGSYS, \"SIGSYS\"),", "(SIGFPE, \"SIGFPE\"), (SIGSYS, \"SIGSYS\"), (SIGTERM, \"SIGTERM\"),"),
    ("D12 a force quit is a crash", P, "(SIGFPE, \"SIGFPE\"), (SIGSYS, \"SIGSYS\"),", "(SIGFPE, \"SIGFPE\"), (SIGSYS, \"SIGSYS\"), (SIGKILL, \"SIGKILL\"),"),
    ("D13 a trap is none", P, "(SIGTRAP, \"SIGTRAP\"), ", ""),
    # The bound.
    ("B1 no bound", P, "        guard before < ReopenPolicy.most else { return .stay(.bound) }\n", ""),
    ("B2 a fourth", P, "guard before < ReopenPolicy.most else", "guard before <= ReopenPolicy.most else"),
    ("B3 not even a third", P, "guard before < ReopenPolicy.most else", "guard before < ReopenPolicy.most - 1 else"),
    ("B4 for good, not for an hour", P, "let before = ReopenPolicy.counted(f.past, now: f.wall)", "let before = f.past.count"),
    ("B5 a day in place of an hour", K, "    static let within: Double = 3600\n", "    static let within: Double = 86_400\n"),
    ("B6 only crashes counted", R, "past: ReopenCount.records(in: folder).map(\\.at)", "past: ReopenCount.records(in: folder).filter { $0.why == .crash }.map(\\.at)"),
    ("B7 nothing counted", R, "past: ReopenCount.records(in: folder).map(\\.at)", "past: []"),
    ("B8 a crash's reopening not written in the count", R, "        ReopenCount.remember(.init(at: r.at, why: .crash, owed: r.owed), in: folder)\n            && ReopenCount.write(", "        ReopenCount.write("),
    ("B9 written there as a stuck Sill's", R, "why: .crash", "why: .stuck"),
    ("B10 a count of its own", N, "        guard write(ReopenPolicy.text(records(in: folder), adding: r), to: file(in: folder)) else { return false }\n", "        guard write(ReopenPolicy.text(records(in: folder).filter { $0.why == r.why }, adding: r), to: file(in: folder)) else { return false }\n"),
    ("B11 the bound said before the crash at once", P, "        if f.opened, !(f.ran >= minute) { return .stay(.again(f.ran.isFinite ? max(0, f.ran) : 0)) }\n        let before = ReopenPolicy.counted(f.past, now: f.wall)\n        guard before < ReopenPolicy.most else { return .stay(.bound) }\n",
     "        let before = ReopenPolicy.counted(f.past, now: f.wall)\n        guard before < ReopenPolicy.most else { return .stay(.bound) }\n        if f.opened, !(f.ran >= minute) { return .stay(.again(f.ran.isFinite ? max(0, f.ran) : 0)) }\n"),
    ("B12 which one it is not said", P, "opens itself again now (\\(n) of \\(ReopenPolicy.bound)).", "opens itself again now."),
    ("B13 why it stays closed not said", P, " It has opened itself again \\(ReopenPolicy.most) times in the last hour, after a crash or because it was stuck. That's the most it does, so", " So"),
    ("B14 a stuck Sill counts in a file of its own", OPEN, "folder.withLock { $0 }.map { ReopenCount.records(in: $0) } ?? []", "[]"),
    # What it hands over.
    ("A1 a word too many read", P, "guard a.count == 7, a[0] == Self.word,", "guard a.count >= 7, a[0] == Self.word,"),
    ("A2 any first word", P, "guard a.count == 7, a[0] == Self.word,", "guard a.count == 7,"),
    ("A3 process 1 waited for", P, "pid > 1, let started", "pid > 0, let started"),
    ("A4 a start before the clock's", P, "started.isFinite, started >= 0,", "started.isFinite,"),
    ("A5 the signal in one digit", P, "String(format: \"%02d\", signal)", "String(format: \"%d\", signal)"),
    ("A6 the lock lost", P, "owed: a[6] == \"n\" ? nil : a[6] == \"a\")", "owed: nil)"),
    ("A7 a log anywhere", P, "a[4].isEmpty || a[4].hasPrefix(\"/\"), ", ""),
    # The record.
    ("E1 a record for ever", P, "now >= $0.at && now - $0.at <= launchedWithin ? $0 : nil", "now >= $0.at ? $0 : nil"),
    ("E2 a record later than now", P, "now >= $0.at && now - $0.at <= launchedWithin ? $0 : nil", "now - $0.at <= launchedWithin ? $0 : nil"),
    ("E3 a record of no crash", P, "let signal = Int32(words[2]), CrashReopenPolicy.name(signal) != nil,", "let signal = Int32(words[2]),"),
    ("E4 a word too many in it", P, "guard words.count == 4, let at", "guard words.count >= 4, let at"),
    # The lines.
    ("L1 the time after the reopening left out", P, "return \"\\(crashed), \\(Int(ran)) s after it had opened itself again.", "return \"\\(crashed) after it had opened itself again."),
    ("L2 the next Sill does not say it is once", P, "If it crashes again within a minute, \\(byHand).", ""),
    ("L3 the signal not named", P, "\"\\(name(signal) ?? \"signal \\(signal)\") at \\(time)\"", "\"at \\(time)\""),
    # The handler.
    ("H1 a crash on the way out opens one", C, "if m.on.pointee != 0, stat(m.arguments[0]!", "if stat(m.arguments[0]!"),
    ("H2 a hold for good", C, "pointee = held ? 0 : 1 }", "pointee = 0 }"),
    ("H3 one for each thread that crashes", C, "guard os_unfair_lock_trylock(m.first) else { while true { pause() } }", "_ = os_unfair_lock_trylock(m.first)"),
    ("H4 a program changed in place started", C, "           m.now.pointee.st_dev == m.program.pointee.st_dev, m.now.pointee.st_size == m.program.pointee.st_size,\n           m.now.pointee.st_mtimespec.tv_sec == m.program.pointee.st_mtimespec.tv_sec,\n           m.now.pointee.st_mtimespec.tv_nsec == m.program.pointee.st_mtimespec.tv_nsec {",
     "           m.now.pointee.st_dev == m.program.pointee.st_dev {"),
    ("H5 a program replaced started", C, ", m.now.pointee.st_ino == m.program.pointee.st_ino,\n           m.now.pointee.st_dev == m.program.pointee.st_dev, m.now.pointee.st_size == m.program.pointee.st_size,\n           m.now.pointee.st_mtimespec.tv_sec == m.program.pointee.st_mtimespec.tv_sec,\n           m.now.pointee.st_mtimespec.tv_nsec == m.program.pointee.st_mtimespec.tv_nsec {", " {"),
    ("H6 the signal not told", C, "            m.signal[1] = CChar(truncatingIfNeeded: 48 &+ sig % 10)\n", ""),
    ("H7 the lock not told", C, "{ memory.pointee?.owed.pointee = CChar(bitPattern: CrashReopenPolicy.Asked.letter(owed)) }", "{}"),
    ("H8 in the crashed one's session", C, "Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT", "Int16(POSIX_SPAWN_CLOEXEC_DEFAULT"),
    ("H9 with its files", C, "POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | ", "POSIX_SPAWN_SETSID | "),
    ("H10 with every signal blocked", C, "POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | ", "POSIX_SPAWN_CLOEXEC_DEFAULT | "),
    ("H11 with its ignored signals", C, " | POSIX_SPAWN_SETSIGDEF))", "))"),
    ("H12 armed twice", C, "guard memory.pointee == nil, stat(program, &file) == 0", "guard stat(program, &file) == 0"),
    # The run after it.
    ("W1 not waited for", R, "        let gone = wait(asked)\n", "        let gone = true\n"),
    ("W2 the signal never sent again", R, "        kill(pid, signal)\n", ""),
    ("W3 sent again at once", R, "        if gone.wait(timeout: .now() + again) == .success { return true }\n", ""),
    ("W4 one still there taken for gone", R, "        return gone.wait(timeout: .now() + max(0, within - again)) == .success || getppid() != pid\n", "        _ = gone.wait(timeout: .now() + max(0, within - again))\n        return true\n"),
    ("W5 a process that is not its parent waited for", R, "        guard getppid() == pid else { return true }\n        if gone.wait", "        if gone.wait"),
    ("W6 opened although nothing was written", R, "                act = .stay(.unremembered)\n            } else {\n", "                act = .stay(.unremembered)\n                _ = start(command)\n            } else {\n"),
    ("W7 the record not written", R, "ReopenCount.write(r.text, to: file(in: folder)) && record(in: folder)?.text == r.text", "true"),
    ("W8 the record left when it stays closed", R, "            forget(in: folder)      // the next launch is a person's\n", ""),
    ("W9 a Sill that did not open not said", R, "        return p.terminationStatus == 0 ? nil : \"open ended with \\(p.terminationStatus)\"\n", "        return nil\n"),
    ("W10 the lock owed not written", R, "signal: asked.signal, owed: asked.owed), in: folder)", "signal: asked.signal, owed: nil), in: folder)"),
    ("W11 the update never asked", R, "updating: gone && updating(), ", ""),
    ("W12 the other Sill never asked", R, ", open: gone && open()", ""),
    # The wiring, and what would crash a process for macOS: read as text.
    ("T1 no stack for the main thread's overflow", C, "        sigaltstack(&stack, nil)\n", ""),
    ("T2 the handler on the full stack", C, "SA_SIGINFO | SA_ONSTACK", "SA_SIGINFO"),
    ("T3 one signal's own end not put back", C, "signal(SIGABRT, SIG_DFL); ", ""),
    ("T4 a sent signal not sent again", C, "        if let info, info.pointee.si_pid != 0 { pthread_kill(pthread_self(), sig) }\n", ""),
    ("T5 the handler allocates", C, "            m.signal[0] = CChar(truncatingIfNeeded: 48 &+ sig / 10)\n", "            print(\"crash\")\n            m.signal[0] = CChar(truncatingIfNeeded: 48 &+ sig / 10)\n"),
    ("T6 the run after a crash starts the app", MAIN, "AfterCrash.runIfAsked()\n", ""),
    ("T23 the arguments' table refuses the run after a crash", MAIN, "AfterCrash.runIfAsked()\n", "_ = AppArgument.read(CommandLine.arguments).orExit()\nAfterCrash.runIfAsked()\n"),
    ("T7 never armed", MAIN, "AfterCrash.arm()\n", ""),
    ("T8 the bare binary armed too", AFTER, "        if AppModel.bundled { Reopener.armForCrash() }\n", "        Reopener.armForCrash()\n"),
    ("T9 the bare binary opens a Sill", AFTER, "        guard AppModel.bundled else { exit(2) }\n", ""),
    ("T10 the update's note not read", AFTER, "UpdateInstaller.readNote(AppUpdater.pendingNote) != nil", "false"),
    ("T11 a pairing in Terminal taken for a Sill", AFTER, " && ProcessLife.parent(of: $0.pid) == 1", ""),
    ("T12 a crash while quitting opens one", LAST, "            Reopener.quits()\n", ""),
    ("T13 a crash just after Quit opens one", APP, "        Reopener.quits()        // a crash on the way out opens nothing\n", ""),
    ("T14 a stuck Sill and its crash open one each", OPEN, "        CrashCatch.hold()       // the next Sill is this one's to open: a crash from here on opens none\n", ""),
    ("T15 a stuck Sill that stays has no reopening left", OPEN, "        defer { CrashCatch.hold(false) }        // this one stays after all\n", ""),
    ("T16 the lock owed not kept for a crash", OPEN, "        CrashCatch.owes(away)\n", ""),
    ("T17 the record read by every launch of the minute", OPEN, "        CrashReopen.forget(in: folder)      // it was for this launch alone: the next one may be a person's\n", ""),
    ("T18 the next Sill does not know it", OPEN, "opened: r != nil, log:", "opened: false, log:"),
    ("T19 the hidden default not asked", OPEN, "        guard defaults.object(forKey: ReopenPolicy.key) == nil || defaults.bool(forKey: ReopenPolicy.key) else { return }\n", ""),
    ("T20 the next Sill says nothing", OPEN, "        if let r = crash.withLock({ $0 }) { return (CrashReopenPolicy.openedLine(r.signal, time: CrashReopen.time(r.crashed)), r.owed) }\n", ""),
    ("T21 macOS may ask about its windows", OPEN, "        command.insert(\"-F\", at: 1)\n", ""),
    ("T22 its lines lost at its end", OPEN, "folder: folder, updating: updating, open: open)\n        HostLog.shared.flush()\n", "folder: folder, updating: updating, open: open)\n"),
]
TEXT_ALONE = (OPEN, LAST, AFTER, APP, MAIN)
caught = 0
only = sys.argv[2:]          # names to run alone, by their first word
if only:
    M = [m for m in M if m[0].split()[0] in only]
with tempfile.TemporaryDirectory() as t:
    good = os.path.join(t, "good")
    ok, log = module.build("crash-reopen", WT, good)
    if not ok:
        print("the check itself does not compile\n" + log); print(f"mutants caught: 0 of {len(M)}"); sys.exit(1)
    for name, path, old, new in M:
        text = open(os.path.join(WT, path)).read()
        if text.count(old) != 1:
            print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)", flush=True); continue
        where = os.path.join(t, "root"); shutil.rmtree(where, ignore_errors=True)
        for f in READ:
            to = os.path.join(where, f); os.makedirs(os.path.dirname(to), exist_ok=True)
            open(to, "w").write(text.replace(old, new, 1) if f == path else open(os.path.join(WT, f)).read())
        wiring = path in TEXT_ALONE or name.startswith("T")
        exe = good
        if not wiring:
            exe = os.path.join(t, "m")
            if os.path.exists(exe): os.remove(exe)
            ok, log = module.build("crash-reopen", where, exe)
            if not ok:
                print(f"{name}: DOES NOT COMPILE {log[:300]}", flush=True); continue
        scratch = os.path.join(t, "scratch"); shutil.rmtree(scratch, ignore_errors=True)
        env = dict(os.environ, SILL_CHECK_ROOT=where, SILL_CHECK_SCRATCH=scratch, **({"SILL_CHECK_ONLY": "wiring"} if wiring else {}))
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=240, env=env)
            code, out = r.returncode, r.stdout
        except subprocess.TimeoutExpired:
            code, out = -9, "FAIL: stopped after 240 s"
        first = next((l for l in out.split("\n") if l.startswith("FAIL")), "")
        if code != 0: caught += 1
        print(f"{name}: {'caught' if code != 0 else 'MISSED'} {first[:130]}", flush=True)
print(f"mutants caught: {caught} of {len(M)}")
sys.exit(0 if caught == len(M) else 1)
