"""Mutants of Sill's Live Activities: each changes one of the files in one place and must make the check (main.swift, or for a name
that begins "R:" rules.py) fail. usage: mutants.py [--text]   (--text: only that each pattern is there once)"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
L, T, A, F, C, H = "LiveActivityPolicy.swift", "ContinuedTransfer.swift", "StreamClient+LiveActivities.swift", "StreamClient+Files.swift", "StreamClient.swift", "HostSettingsPanel.swift"
I, D = "Info.plist", "Info-Debug.plist"
Y = "SillActivity.swift"
W, K, M, S, V, X = "LiveFace.swift", "LiveActivityKeeper.swift", "StreamClient+Microphone.swift", "AudioOutput.swift", "LiveActivityViews.swift", "SillWidgets/SillLiveActivity.swift"
PURE = [L, W, "MacIcon.swift"]
MUTANTS = [
    ("off by default", L, "static let defaultOn = true", "static let defaultOn = false"),
    ("a tick outlives the switch", L, "{ on && !unticked.contains(kind) }", "{ !unticked.contains(kind) }"),
    ("a tick does nothing", L, "{ on && !unticked.contains(kind) }", "{ on }"),
    ("the ticks lost with the switch", L, "unticked: Set(Kind.allCases.filter { !flag(tickKey($0)) }))", "unticked: flag(key) ? Set(Kind.allCases.filter { !flag(tickKey($0)) }) : [])"),
    ("the ticks under another name", L, '"Sill.liveActivity.microphone"', '"Sill.liveActivity.mic"'),
    ("a launch argument ignored", L, "            case let text as String: return NSString(string: text).boolValue\n", ""),
    ("files before iOS 26", L, "system >= 26", "system >= 25"),
    ("on a Mac too", L, "        guard !onMac else { return [] }\n", ""),
    ("unticked files go on", L, "        wanted && !inBackground && transfers", "        !inBackground && transfers"),
    ("asked for in the background", L, "        wanted && !inBackground && transfers", "        wanted && transfers"),
    ("files nobody asked for go on", L, "transfers.contains { $0.byPerson }", "!transfers.isEmpty"),
    ("30 seconds whatever carries it", L, "{ !carried }", "{ true }"),
    ("no end at 30 seconds", L, "{ !carried }", "{ false }"),
    ("iOS's own end of its task stops a transfer on screen", L, "{ place != .front }", "{ true }"),
    ("the person's stop on the card is not heard", L, "{ place != .front }", "{ place == .away }"),
    ("the ways mixed up", L, "first.out ? String(localized: \"Sending", "!first.out ? String(localized: \"Sending"),
    ("two ways told as one", L, "let both = transfers.contains { $0.out != first.out }", "let both = false"),
    ("a name known, and only a count", L, "guard let name else { return files", "guard let name, files < 0 else { return files"),
    ("a name that is empty", L, ".first { !$0.isEmpty }", ".first"),
    ("only the first transfer's name", L, "transfers.lazy.compactMap(\\.name).first { !$0.isEmpty }", "first.name.flatMap { $0.isEmpty ? nil : $0 }"),
    ("the others not told", L, "return files == 1 ? short(name) :", "return files >= 1 ? short(name) :"),
    ("the first counted among the others", L, "and \\(files - 1) more", "and \\(files) more"),
    ("a long name whole", L, "guard name.count > nameFits else", "guard name.count > 1000 else"),
    ("a name that fits cut", L, "guard name.count > nameFits else", "guard name.count >= nameFits else"),
    ("a name cut at its end", L, "…\\(name.suffix(end))", "…"),
    ("a name cut one short", L, "name.prefix(nameFits - 1 - end)", "name.prefix(nameFits - 2 - end)"),
    ("rounded up to 100%", L, "* 100).rounded(.down))", "* 100).rounded())"),
    ("past the end", L, "$0 &+ min($1.moved, $1.total)", "$0 &+ $1.moved"),
    ("waiting for ever", L, "let waits = moved == 0 ? transfers", "let waits = moved >= 0 ? transfers"),
    ("a bar of nothing", L, "max(1, Int64(clamping: total))", "Int64(clamping: total)"),
    ("told as fast as the bytes go", L, "static let tellEvery = 1.0", "static let tellEvery = 0.1"),
    ("the same told again", L, "new != last && now - at", "now - at"),
    ("a new title waits", L, "guard let last, new.title == last.title else", "guard let last else"),
    ("binary sizes", L, "(1e9, \"GB\")", "(1_073_741_824, \"GB\")"),
    ("the island promised to an iPad", L, 'return device == "iPhone"\n', 'return device != ""\n'),
    ("heard with Share Microphone off", L, "guard shared, listens else", "guard listens else"),
    ("heard though no app listens", L, "guard shared, listens else", "guard shared else"),
    ("a call not told", L, "runs ? .heard : call ? .paused : .none", "runs || call ? .heard : .none"),
    ("a card with it unticked", L, "            guard now.wanted.contains(.microphone) else { return nil }\n", ""),
    ("a card iOS does not allow", L, "            guard now.allowed else { return ends() }\n", ""),
    ("begun out of sight", L, "!spent.contains($0.id) }), now.place != .away else", "!spent.contains($0.id) }) else"),
    ("begun for a call", L, "$0.microphone == .heard && !spent", "$0.microphone != .none && !spent"),
    ("the clock starts over at each change", L, "since: card.face.since, now)", "since: now.at, now)"),
    ("longer than eight hours", L, "addingTimeInterval(LiveFace.longest) else", "addingTimeInterval(LiveFace.longest * 2) else"),
    ("begun again after eight hours", L, "                    spent.insert(card.window)\n                    return nil\n", "                    place = .away\n                    return nil\n"),
    ("the card outlives the microphone", L, "w.microphone != .none {\n                guard", "w.id > 0 {\n                guard"),
    ("the microphone outlives the card", L, "func goesOn(_ window: Int) -> Bool { card.map { $0.window == window && !$0.face.held } ?? false }", "func goesOn(_ window: Int) -> Bool { card.map { $0.window == window && !$0.face.held } ?? false || spent.contains(window) }"),
    ("another window's microphone goes on", L, "func goesOn(_ window: Int) -> Bool { card.map { $0.window == window && !$0.face.held } ?? false }", "func goesOn(_ window: Int) -> Bool { card.map { !$0.face.held } ?? false }"),
    ("asked at every look", L, "else { spent.insert(card.window) } }", "}"),
    ("never asked again", L, "            if now.place == .front, place == .away { spent = [] }\n            place", "            place"),
    ("never again after a swipe", L, "            spent.formIntersection(now.windows.filter { $0.microphone != .none }.map(\\.id))\n", ""),
    ("swiped away, it is heard", L, "let stops = card.map { !$0.face.held } ?? false", "let stops = false"),
    ("a card ends twice", L, "guard card != nil else { return .none }\n            card = nil", "card = nil"),
    ("told at every look", L, "guard new != card else { return .none }\n", ""),
    ("paused shown as heard", L, "what: w.microphone == .paused ? .paused : .hears", "what: .hears"),
    ("the session kept for nothing", L, "{ goesOn && microphone == .heard }", "{ goesOn }"),
    ("the session kept with no card", L, "{ goesOn && microphone == .heard }", "{ microphone == .heard }"),
    ("the microphone does not keep it", L, "filesCarried || hearsMac(microphone: microphone, goesOn: goesOn)", "filesCarried"),
    ("the Mac's sound not named", L, "’s microphone and the sound from \\(mac) go on", "’s microphone goes on"),
    ("old before it is said again", L, "static let trueFor: Double = 120", "static let trueFor: Double = 60"),
    ("the microphone goes on under the way back's card", L, "$0.window == window && !$0.face.held", "$0.window == window"),
    ("the way back swiped away stops the microphone", L, "let stops = card.map { !$0.face.held } ?? false", "let stops = card != nil"),
    ("the way back though unticked", L, "guard now.wanted.contains(.wayBack), now.place", "guard now.place"),
    ("the way back in front", L, "now.place != .front, !backSpent else", "!backSpent else"),
    ("the way back again and again", L, "now.place != .front, !backSpent else", "now.place != .front else"),
    ("the way back beside a transfer", L, "$0.connected && $0.waits", "$0.connected"),
    ("the way back begun out of sight", L, "            guard now.place == .leaving else { return .none }\n", ""),
    ("no last word", L, "                return .finish(over)\n", "                return .end\n"),
    ("a last word that still counts", L, "                over.face.until = nil\n", ""),
    ("ended, though something keeps it", L, "?.connected != true else { return ends() }", "?.id != nil else { return ends() }"),
    ("the wrong window's session", L, "($0.used ?? -.infinity) < ($1.used", "($0.used ?? -.infinity) > ($1.used"),
    ("a time without end counted down", L, "remaining > 1 && remaining <= 180 ?", "remaining > 1 ?"),
    ("the way back waits for two minutes to grow old", L, "face.until.map { $0.addingTimeInterval(5) } ?? now", "now"),
    ("the way back does not say what it needs", L, "return stays ?", "return true ?"),
    ("the ring of an ended session", W, "guard !stale, what == .held, let until", "guard !stale, let until"),
    ("connected, says a card Sill left behind", W, "stale ? (held ? .ended : nil) : Optional(what)", "stale && !held ? nil : Optional(what)"),
    ("R: the last word lost as Sill sleeps", C, "            LiveActivityKeeper.shared.afterWords { [weak self] in\n", "            DispatchQueue.main.async { [weak self] in\n"),
    ("R: the way back beside Picture in Picture", A, " && !pictureInPictureState.active }", " }"),
    ("Share Microphone not named", L, " Your microphone is only heard if you turn on Share Microphone.", ""),
    ("a stale card claims", W, "switch stale ? (held ? .ended : nil) : Optional(what) {", "switch stale ? (held ? .ended : what == .paused ? nil : what) : Optional(what) {"),
    ("a stale card counts on", W, "!stale && what == .hears ? since", "what == .hears ? since"),
    ("Stop on a paused card", W, "{ !stale && what == .hears }", "{ !stale }"),
    ("R: the microphone goes on with no card", M, "d.foreground = sceneInFront || LiveActivityKeeper.shared.goesOn(self)", "d.foreground = true"),
    ("R: swiped away, it goes on", K, "if self.board.swiped() { MicrophoneSwitch.shared.set(false) }", "_ = self.board.swiped()"),
    ("R: an old card left standing", K, "        for old in Activity<SillActivity>.activities { tell { await old.end(nil, dismissalPolicy: .immediate) } }\n", ""),
    ("R: a card that never grows old", K, "staleDate: LiveActivities.stale(face, now: Date())", "staleDate: nil"),
    ("R: the engine stops as Sill leaves", S, "        if !heard, micTap != nil { apply(model.reset(.playback)); kept = [:]; return }\n", ""),
    ("R: a word of the card English in every language", W, 'String(localized: "Tap to go back")', '"Tap to go back"'),
    ("R: a word of the files' card too", L, 'String(localized: "\\(what) on their way")', '"\\(what) on their way"'),
    ("R: the Mac with no name yet too", W, '? String(localized: "your Mac") :', '? "your Mac" :'),
    ("R: something moves", V, "        .accessibilityLabel(face.words(stale: stale).title)", "        .symbolEffect(.pulse)\n        .accessibilityLabel(face.words(stale: stale).title)"),
    ("R: a clock that does not fit the Duo", X, "        @Environment(\\.isDynamicIslandLimitedInWidth) private var tight\n", "        private let tight = false\n"),
    ("R: the Mac's sound not looked at with the card", K, "            client.liveSoundChanged()\n", ""),
    ("R: the Mac's sound never played on", A, "        sound.setInCall(on)\n", ""),
    ("R: the Mac never asked for it", A, "        sound.setInCall(on)\n        updateTakes()\n", "        sound.setInCall(on)\n"),
    ("R: the Mac told that nobody hears it", C, "left: leftSill, inCall: liveSound)", "left: leftSill)"),
    ("R: the Mac's sound silent in the call", S, "pip: pictureInPicture, inCall: inCall)", "pip: pictureInPicture)"),
    ("R: the Mac's sound goes on with no microphone", A, "LiveActivities.hearsMac(microphone: liveMicrophone, goesOn: LiveActivityKeeper.shared.goesOn(self))", "connected"),
    ("R: iOS's own switch not told", H, "                if !liveKeeper.allowed {\n", "                if false {\n"),
    ("R: iOS may run nothing", I, "<string>$(PRODUCT_BUNDLE_IDENTIFIER).files.*</string>", "<string>files</string>"),
    ("R: nor in Debug", D, "<string>$(PRODUCT_BUNDLE_IDENTIFIER).files.*</string>", "<string>files</string>"),
    ("R: a task that waits its turn", T, "request.strategy = .fail", "request.strategy = .queue"),
    ("R: the way back left to another feature's look", K, "                DispatchQueue.main.async { self?.look() }\n", ""),
    ("R: a transfer on screen ends with iOS's task", A, "        guard LiveActivities.stopsWithTask(LiveActivityKeeper.place) else {", "        guard true else {"),
    ("R: no card for the rest of it", A, "            continuedAskedFor = nil         // asked again with its next word: the Mac answered, the photos are out\n", ""),
    ("R: the card's button turns the microphone over", K, "    private func stopMicrophone() {\n        MicrophoneSwitch.shared.set(false)\n", "    private func stopMicrophone() {\n        MicrophoneSwitch.shared.set(!MicrophoneSwitch.shared.on)\n"),
    ("R: the card's button does more than stop", Y, "        LiveActivityDoor.stopMicrophone?()\n", "        LiveActivityDoor.stopMicrophone?()\n        QuickOpenDoor.taker = nil\n"),
    ("R: a late task never ended", T, "                task.setTaskCompleted(success: true)        // over before iOS came to it\n", ""),
    ("R: stopped on the card, it goes on", T, "                self.onStopped?()\n", ""),
    ("R: files from the Mac with no name", A, "files: s.names.count, name: s.names.first, moved: s.written", "files: s.names.count, moved: s.written"),
    ("R: the library's word for a photo as its name", A, "name: s.serial == OutgoingFiles.localSerial ? nil : s.names.first", "name: s.names.first"),
    ("R: the card stops following one way", F, "            if was?.acked != s.acked || newPhase { DeviceIdleTimer.shared.used() }\n        }\n        carryFiles()\n", "            if was?.acked != s.acked || newPhase { DeviceIdleTimer.shared.used() }\n        }\n"),
    ("R: iOS's 30 seconds end what a card carries", F, "if LiveActivities.stopsAtLimit(carried: self.continuedFiles.carries) { self", "if true { self"),
    ("R: the session ends under it", C, "if !self.appInForeground, !self.liveKeeps { self", "if !self.appInForeground { self"),
    ("R: a session nothing keeps goes on", C, "        if Self.keepInBackgroundOn || forCall { beginBackgroundGrace(forCall: forCall); return }\n", "        beginBackgroundGrace(); return\n"),
    ("R: the end gone before Sill is seen", A, "guard let self, !self.appInBackground, self.fileOut?", "guard let self, self.fileOut?"),
    ("R: the ticks shown with the switch off", H, "            if liveActivities {\n", "            if !kinds.isEmpty {\n"),
]
KEEP = list(dict.fromkeys([m[1] for m in MUTANTS] + PURE + ["SillApp.swift", "StreamClient+Window.swift", "SillActivity.swift", "SillWidgets/SillWidgets.swift"]))
sources = {f: open(os.path.join(ROOT, "iOSClient", f), encoding="utf-8").read() for f in KEEP}
for name, f, old, new in MUTANTS:
    if sources[f].count(old) != 1 or old == new:
        sys.exit(f"error: {name}: its pattern is in {f} {sources[f].count(old)} times")
print(f"{len(MUTANTS)} patterns match")
if "--text" in sys.argv: sys.exit(0)

def fails(name, f, old, new):
    with tempfile.TemporaryDirectory() as t:
        for g, text in sources.items():
            os.makedirs(os.path.dirname(os.path.join(t, "iOSClient", g)), exist_ok=True)
            open(os.path.join(t, "iOSClient", g), "w", encoding="utf-8").write(text.replace(old, new) if g == f else text)
        if name.startswith("R:"):
            return subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True).returncode == 1
        built = subprocess.run(["swiftc", "-Onone"] + [f"iOSClient/{p}" for p in PURE] + [os.path.join(HERE, "main.swift"), "-o", "check"], cwd=t, capture_output=True, text=True)
        if built.returncode != 0:
            print(built.stderr[:600]); return None
        return subprocess.run(["./check"], cwd=t, capture_output=True, timeout=60).returncode != 0
only = sys.argv[1:]
run = [m for m in MUTANTS if not only or any(o in m[0] for o in only)]
caught = 0
for m in run:
    r = fails(*m)
    caught += r is True
    print(f"{m[0]}: " + ("caught" if r else "DOES NOT COMPILE" if r is None else "SURVIVED"), flush=True)
print(f"{caught} of {len(run)} mutants caught")
sys.exit(0 if caught == len(run) else 1)
