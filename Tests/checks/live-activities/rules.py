"""What the app's sources keep to of Sill's Live Activities, which no compiled check sees. usage: rules.py [ROOT]"""
import os, plistlib, re, sys
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
base = os.path.join(root, "iOSClient")
def read(p): return open(os.path.join(base, p), encoding="utf-8").read()
def code(p): return "\n".join(re.sub(r"(^|\s)//.*", "", l) for l in read(p).split("\n"))
def body(t, head):
    t = t[t.index(head):]; return t[:t.index("\n    }\n")]
rules = []
def rule(ok, name): rules.append(bool(ok)); print(("ok   " if ok else "FAIL ") + name)
live, carried, files, client = code("StreamClient+LiveActivities.swift"), code("ContinuedTransfer.swift"), code("StreamClient+Files.swift"), code("StreamClient.swift")
panel = code("HostSettingsPanel.swift")
keeper, mic, views, own = code("LiveActivityKeeper.swift"), code("StreamClient+Microphone.swift"), code("LiveActivityViews.swift"), code("SillWidgets/SillLiveActivity.swift")
shared = {f: code(f) for f in ("LiveFace.swift", "SillActivity.swift", "LiveActivityViews.swift")}
drawn = views[:views.index("#if DEBUG")] + own

for name in ("Info.plist", "Info-Debug.plist"):
    info = plistlib.load(open(os.path.join(base, name), "rb"))
    rule(info.get("BGTaskSchedulerPermittedIdentifiers") == ["$(PRODUCT_BUNDLE_IDENTIFIER).files.*"], f"iOS may run the files' task and no other: {name}")
    rule(info.get("NSSupportsLiveActivities") is True and "NSSupportsLiveActivitiesFrequentUpdates" not in info, f"Sill shows Live Activities, and none that change all the time: {name}")
    rule(info.get("UIBackgroundModes") == ["audio"], f"no other background mode: {name}")
rule('+ ".files."' in carried and "UUID().uuidString" in carried, "each task a name of its own under it")
rule(carried.count("BGTaskScheduler.shared.submit(") == 1 and "request.strategy = .fail" in carried, "one place asks iOS, for now or not at all")
rule("task.setTaskCompleted(success: true)" in body(carried, "    func ask(") and "task.setTaskCompleted(success: success)" in body(carried, "    func end("), "every task is ended")
rule("self.onStopped?()" in body(carried, "    private func begin("), "stopped on the card, the transfer hears of it")
rule(live.count("files: s.names.count, name: s.names.first, moved: s.written") == 1
     and re.search(r"files: s\.names\.count, name: s\.serial == OutgoingFiles\.localSerial \? nil : s\.names\.first,\s+moved: s\.acked", live), "iOS's card has the first file's name, once it is the file's own")
rule(files.count("        carryFiles()\n") == 3, "the card follows both directions and a pick that came to nothing")
rule("LiveActivities.asks(wanted: Self.wantsLiveActivity(.files), transfers: transfers, inBackground: appInBackground)" in live, "asked as the rule says")
rule("guard filesBackgroundTask == .invalid, !continuedFiles.carries else { return }" in files
     and "if LiveActivities.stopsAtLimit(carried: self.continuedFiles.carries) { self.deviceFiles.stop(.background, tellPeer: true) }" in files, "iOS's 30 seconds end only what no card carries")
rule("runsAnyway: appInForeground || liveKeeps," in client and "if !self.appInForeground, !self.liveKeeps { self.endSessionInBackground() }" in client, "the session stays under it")
rule(client.count("!liveKeeps,") == 1 and client.count("!self.liveKeeps,") == 1, "and past Picture in Picture's end")
keep = body(client, "    func liveKeepChanged()")
rule("if Self.keepInBackgroundOn || forCall { beginBackgroundGrace(forCall: forCall); return }" in keep and "self.endSessionInBackground()" in keep, "and ends as it would have, once nothing keeps it")
stopped = body(live, "    func continuedFilesStopped()")
rule("self.deviceFiles" not in live and "deviceFiles.stop(.cancelled, tellPeer: true)" in stopped, "stopped on the card is the person's Cancel")
rule(-1 < stopped.find("guard LiveActivities.stopsWithTask(LiveActivityKeeper.place) else {") < stopped.find("continuedAskedFor = nil") < stopped.find("deviceFiles.stop("), "but iOS's end of its task with Sill in front stops no transfer")
rule(live.count("!self.appInBackground,") == 2 and "self?.filesSeenAgain()" in client, "a transfer's end waits on the chip until Sill is seen")
# The microphone and Sill's one card.
rule("d.foreground = sceneInFront || LiveActivityKeeper.shared.goesOn(self)" in mic, "away, the microphone records only under its card")
rule(keeper.count("Activity.request(") == 1 and "carryOut(board.look(now))" in keeper, "one card, started where the rule says")
rule(re.search(r"willResignActiveNotification, .*?\[weak self\] _ in\n\s+self\?\.look\(\)\n\s+DispatchQueue\.main\.async \{ self\?\.look\(\) \}\n", keeper, re.S), "Sill's own leaving is looked at again once its state has changed, or no way back ever starts")
rule(keeper.count("pushType: nil") == 1 and "pushToken" not in keeper, "no server")
rule("if self.board.swiped() { MicrophoneSwitch.shared.set(false) }" in keeper and "MicrophoneSwitch.shared.set(false)" in body(keeper, "    private func stopMicrophone()"), "swiped away or stopped on the card: Share Microphone is off")
rule("for old in Activity<SillActivity>.activities { tell { await old.end(nil, dismissalPolicy: .immediate) } }" in keeper and "_ = LiveActivityKeeper.shared" in code("SillApp.swift"), "what an earlier run left goes at launch")
rule("staleDate: LiveActivities.stale(face, now: Date())" in keeper and ".now() + LiveActivities.saidEvery" in keeper, "said again before it is old")
rule(body(mic, "    func microphoneUpdate()").rstrip().endswith("LiveActivityKeeper.shared.look()") and "LiveActivityKeeper.shared.look()" in body(mic, "    private func microphoneRunning()")
     and "LiveActivityKeeper.shared.look()" in body(mic, "    func microphoneSessionEnded()"), "it hears of every change of the microphone")
rule("LiveActivityKeeper.shared.afterWords {" in body(client, "    private func beginBackgroundGrace(") and "LiveActivityKeeper.shared.look()" in body(client, "    private func beginBackgroundGrace("), "the way back hears how long, and has its last word before Sill sleeps")
rule("dismissalPolicy: .after(Date(timeIntervalSinceNow: LiveActivities.lastWordFor))" in keeper and "where old.id != activity?.id" in keeper, "which goes after a while, or as the person is back")
rule("Self.keepInBackgroundOn && !liveKeeps && !pictureInPictureState.active" in live, "it stands only for a session that nothing else keeps")
rule("stays: keepInBackground)" in panel, "and its row says what it needs")
told = body(live, "    func liveSoundChanged()")
rule("LiveActivities.hearsMac(microphone: liveMicrophone, goesOn: LiveActivityKeeper.shared.goesOn(self))" in told and "sound.setInCall(on)" in told and "updateTakes()" in told
     and "client.liveSoundChanged()" in body(keeper, "    private func settle()"), "in a call the Mac's sound goes on with the microphone, played here and asked of the Mac")
rule("left: leftSill, inCall: liveSound)" in client and "pip: pictureInPicture, inCall: inCall)" in code("AudioOutput.swift") and client.count("liveSound") == 2, "and in nothing else that is away")
rule("if !heard, micTap != nil {" in code("AudioOutput.swift"), "the voice engine runs on in the background")
rule("microphone: LiveActivityKeeper.shared.goesOn(self))" in code("StreamClient+Window.swift"), "and a window out of sight keeps its session for it")
rule("SillLiveActivity()" in code("SillWidgets/SillWidgets.swift"), "the extension has the card")
rule(set(re.findall(r"^import (\w+)", "\n".join(list(shared.values()) + [own]), re.M)) <= {"ActivityKit", "AppIntents", "Foundation", "SwiftUI", "WidgetKit"}, "Apple's drawing and intents alone in it")
rule(not re.search(r"SecItem|URLSession|NWConnection|UserDefaults|fileName|\bfiles\b", drawn + shared["LiveFace.swift"] + shared["SillActivity.swift"]), "no settings, network, Keychain or file on Sill's own card")
rule(not re.search(r"TimelineView|withAnimation|\.animation\(|repeatForever|symbolEffect", drawn), "nothing on it moves but iOS's clock")
# The cards' words: each literal with a word in it is a key (String(localized:)), or it is English in every language, whatever a catalog holds.
card = shared["LiveFace.swift"][shared["LiveFace.swift"].index("    private var macWord"):shared["LiveFace.swift"].index("    func stops(")]
policy = code("LiveActivityPolicy.swift")
card += policy[policy.index("    static func words("):policy.index("    static let tellEvery")]
names = r'\\\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)'
bare = [t for key, t in re.findall(r'(localized: )?"([^"\n]*)"', re.sub(names, "", card)) if not key and re.search(r"[A-Za-z][a-z]", t)]
rule(not bare and '? "your Mac"' not in card and card.count("String(localized:") == 23, "every word of the two cards can be translated")
rule("Text(timerInterval:" in drawn and "isDynamicIslandLimitedInWidth" in own and "Button(intent: StopMicrophoneIntent())" in drawn, "the clock is iOS's, the narrow island has its own signs, and the button stops")
rule("static let isDiscoverable = false" in shared["SillActivity.swift"] and "LiveActivityIntent" in shared["SillActivity.swift"], "the button is the card's alone")
rule(re.search(r"func perform\(\) async throws -> some IntentResult \{\s+LiveActivityDoor\.stopMicrophone\?\(\)\s+return \.result\(\)\s+\}", shared["SillActivity.swift"])
     and shared["SillActivity.swift"].count("static var ") == 1
     and body(keeper, "    private func stopMicrophone()").split("\n")[1:] == ["        MicrophoneSwitch.shared.set(false)", "        look()"]
     and "LiveActivityDoor.stopMicrophone = { [weak self] in self?.stopMicrophone() }" in keeper, "and it does nothing else: it can run without an unlock")
rows, switch = body(panel, "    @ViewBuilder private var liveActivityRows"), body(panel, "    @ViewBuilder private var liveActivitiesControl")
rule("one(.liveActivities)" in rows and "Toggle(isOn: $liveActivities)" in switch and "client.liveActivitiesChosen()" in switch and "ForEach(kinds, id: \\.self)" in rows and "if liveActivities {" in rows and "TickRow(" in rows, "one switch, and under it a tick for each kind while it is on")
rule("if !liveKeeper.allowed {" in rows and "openSettingsURLString" in rows and "liveActivitiesNote" in rows and "LiveActivities.Copy.blocked(device: device)" in body(panel, "    private var liveActivitiesNote"), "iOS's own switch off: a line and a way there")
rule("@AppStorage(LiveActivities.key) private var liveActivities = LiveActivities.defaultOn" in panel, "the switch's default is the rule's")
print(f"rules: {sum(rules)} passed, {len(rules) - sum(rules)} failed")
sys.exit(0 if all(rules) else 1)
