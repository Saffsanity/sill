"""The first-time setup's answer for a Mac in the apps' text (SetupCarry; docs/first-run-setup-plan.md): what carries its rules out.
Prints `ok` or `FAIL` per rule; exits 1 on any FAIL. usage: rules.py ROOT"""
import os
import sys

root = sys.argv[1]
failed = passed = 0


def rule(ok, what, detail=""):
    global failed, passed
    passed, failed = passed + bool(ok), failed + (not ok)
    print(f"ok   {what}" if ok else f"FAIL {what}: {detail}")


def text(path):
    path = os.path.join(root, path)
    return open(path, encoding="utf-8").read() if os.path.exists(path) else ""


settings, model, coordinator, cli = map(text, ["Sources/SillMenuBar/HostSettings.swift", "Sources/SillMenuBar/AppModel.swift",
                                               "Sources/SillHost/StreamCoordinator.swift", "Sources/SillHostCLI/main.swift"])
carry, client, screen, saved = map(text, ["iOSClient/StreamClient+Setup.swift", "iOSClient/StreamClient.swift", "iOSClient/StreamScreen.swift", "iOSClient/SavedMacs.swift"])

# The Mac.
read = settings[settings.find("    private func readUnchosen() {"):settings.find("    /// A new person's answer from their device, taken")]
rule("defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName)" in read and "object(forKey" not in read,
     "nobody chose what the app never saved: no registered default, no launch argument counts", "HostSettings.readUnchosen")
rule("            save(changedFrom: oldValue)\n            readUnchosen()\n            onChange?()\n" in settings, "a choice made at the Mac or from a device's Settings counts at once", "HostSettings.config")
rule("if let v = change.virtualDesktop { defaults.set(v, forKey: Key.virtualDesktop) }\n        readUnchosen()\n" in settings,
     "an answer taken is always written, equal to the default or not", "HostSettings.choose(firstSetup:)")
rule("                    if change.firstSetup == true { settings.choose(firstSetup: change) }\n                    settings.config = " in model, "before the settings take it", "AppModel's onDeviceSettingsChange")
rule("c.unchosenSettings = { [settings] in settings.unchosen }" in model and "unchosenSettings" not in cli and "state.unchosen = unchosenNow()" in coordinator,
     "only the app that saves says what nobody chose", "AppModel, SillHostCLI, StreamCoordinator.settingsState")
rule("testUnchosen = testHostNow ? env[" in coordinator, "the test's word for it is a test host's alone", "StreamCoordinator.init")
handler = coordinator[coordinator.find("        case .changeSettings:"):coordinator.find("        case .fetchMenu:")]
rule(-1 < handler.find("SetupCarry.taken(change, unchosen: unchosenNow())") < handler.find("DeviceSettings.accepted(wanted,") and "accepted(change," not in handler,
     "the Mac judges again as it arrives, then as every change", "StreamCoordinator's .changeSettings")
rule("SetupCarry.shows(firstSetup: first, others: connections.count - 1) { showVirtualDesktopTo = id }" in handler, "the device it came from is shown it, as for its switch in Settings", "StreamCoordinator's .changeSettings")
rule("if first { publishSettings() }" in handler, "every device hears that it is chosen now", "StreamCoordinator's .changeSettings")

# The device.
rule(client.count("carrySetup(state)") == 1 and "        let state = MacTrust.heard(sent, proven: !macUnproven)\n" in client
     and -1 < client.find("let state = MacTrust.heard(sent, proven: !macUnproven)") < client.find("carrySetup(state)"), "looked at with every state, as a Mac this device has proven may say it", "StreamClient.receiveSettings")
rule("provenMacID.flatMap(savedMac).map { $0.setupSettled == true } ?? true" in carry, "a Mac this device has no record of is asked nothing", "StreamClient+Setup.setupSettled")
rule(carry.count("send(.changeSettings") == 1 and "Wire.encode(SetupCarry.change(own: own, token: takeSettingsToken()))" in carry and "            setupSent = true\n" in carry,
     "sent marked, once a connection", "StreamClient+Setup.carrySetup")
rule(client.count("        settings.reset()\n        resetSetupCarry()\n") == 2 and client.count("settings.reset()") == 2, "another connection is asked afresh", "StreamClient")
rule("removeObject" not in carry and ".set(" not in carry, "the answer stays on this device for the next Mac", "StreamClient+Setup")
rule("$0.setupSettled == true }) { mac.setupSettled = true }" in saved, "a new pairing with the same Mac does not ask it again", "SavedMacs.adding")
ask = client[client.find("    private func askForDesktopByItself() {"):client.find("    var choicesMade: Int")]
rule("guard !holdsDesktopForSetup() else { return }\n        requestDesktopHeld()" in ask, "the first picture waits for the answer", "StreamClient.askForDesktopByItself")
release = carry[carry.find("    private func releaseDesktop("):]
rule("guard self.connected, self.active == .none, self.choicesMade == choices else { return }" in release, "and never takes the place of what the person chose meanwhile, nor of a stream", "StreamClient+Setup.releaseDesktop")
kept = screen[screen.find("    @ViewBuilder private var setupKept"):screen.find("    private func setupOver() {")]
rule("client.setupKept, linkLineAllowed" in kept and "client.tourSession.decided || !tourStore.automatic" in kept and "client.settleSetup()" in kept and "sleep" not in kept and "asyncAfter" not in kept,
     "the notice waits for the tour, has no timer, and closed it never comes back", "StreamScreen.setupKept")
print(f"setup-carry rules: {passed} of {passed + failed} hold")
sys.exit(1 if failed else 0)
