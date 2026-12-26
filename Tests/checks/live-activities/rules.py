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

for name in ("Info.plist", "Info-Debug.plist"):
    info = plistlib.load(open(os.path.join(base, name), "rb"))
    rule(info.get("BGTaskSchedulerPermittedIdentifiers") == ["$(PRODUCT_BUNDLE_IDENTIFIER).files.*"], f"iOS may run the files' task and no other: {name}")
    rule(info.get("UIBackgroundModes") == ["audio"], f"no other background mode: {name}")
rule('+ ".files."' in carried and "UUID().uuidString" in carried, "each task a name of its own under it")
rule(carried.count("BGTaskScheduler.shared.submit(") == 1 and "request.strategy = .fail" in carried, "one place asks iOS, for now or not at all")
rule("task.setTaskCompleted(success: true)" in body(carried, "    func ask(") and "task.setTaskCompleted(success: success)" in body(carried, "    func end("), "every task is ended")
rule("self.onStopped?()" in body(carried, "    private func begin("), "stopped on the card, the transfer hears of it")
rule(not re.search(r"names\b", re.sub(r"names\.count", "", live)), "no file's name reaches the card")
rule(files.count("        carryFiles()\n") == 3, "the card follows both directions and a pick that came to nothing")
rule("LiveActivities.asks(wanted: Self.wantsLiveActivity(.files), transfers: transfers, inBackground: appInBackground)" in live, "asked as the rule says")
rule("guard filesBackgroundTask == .invalid, !continuedFiles.carries else { return }" in files
     and "if LiveActivities.stopsAtLimit(carried: self.continuedFiles.carries) { self.deviceFiles.stop(.background, tellPeer: true) }" in files, "iOS's 30 seconds end only what no card carries")
rule("runsAnyway: appInForeground || liveKeeps," in client and "if !self.appInForeground, !self.liveKeeps { self.endSessionInBackground() }" in client, "the session stays under it")
rule(client.count("!liveKeeps,") == 1 and client.count("!self.liveKeeps,") == 1, "and past Picture in Picture's end")
keep = body(client, "    func liveKeepChanged()")
rule("if Self.keepInBackgroundOn { beginBackgroundGrace(); return }" in keep and "self.endSessionInBackground()" in keep, "and ends as it would have, once nothing keeps it")
rule("self.deviceFiles" not in live and "deviceFiles.stop(.cancelled, tellPeer: true)" in body(live + "\n    }\n", "    func continuedFilesStopped()"), "stopped on the card is the person's Cancel")
rule(live.count("!self.appInBackground,") == 2 and "self?.filesSeenAgain()" in client, "a transfer's end waits on the chip until Sill is seen")
rows = body(panel, "    @ViewBuilder private var liveActivityRows")
rule("Toggle(isOn: $liveActivities)" in rows and "ForEach(kinds, id: \\.self)" in rows and "if liveActivities {" in rows and "TickRow(" in rows, "one switch, and under it a tick for each kind while it is on")
rule("@AppStorage(LiveActivities.key) private var liveActivities = LiveActivities.defaultOn" in panel, "the switch's default is the rule's")
print(f"rules: {sum(rules)} passed, {len(rules) - sum(rules)} failed")
sys.exit(0 if all(rules) else 1)
