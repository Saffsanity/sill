"""Mutants of the first-time setup's answer for a Mac. RULES change one file as text, and rules.py must refuse it; CODE changes a rule,
is compiled with the check as one module (../module.py) and must make it fail.
usage: mutants.py [rules]   with `rules`, the text ones alone (seconds, nothing compiled)"""
import contextlib, io, os, re, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import module
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
HS, AM, CO = "Sources/SillMenuBar/HostSettings.swift", "Sources/SillMenuBar/AppModel.swift", "Sources/SillHost/StreamCoordinator.swift"
CA, CL, SS, SM = "iOSClient/StreamClient+Setup.swift", "iOSClient/StreamClient.swift", "iOSClient/StreamScreen.swift", "iOSClient/SavedMacs.swift"
FILES = [HS, AM, CO, "Sources/SillHostCLI/main.swift", CA, CL, SS, SM]
RULES = [
    ("a registered default is a choice", HS, "defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName) ?? [:]", "defaults.dictionaryRepresentation()"),
    ("a click at the Mac counts from the next launch", HS, "            readUnchosen()\n            onChange?()", "            onChange?()"),
    ("a first off leaves no mark", HS, "if let v = change.virtualDesktop { defaults.set(v, forKey: Key.virtualDesktop) }", "if change.virtualDesktop == true { defaults.set(true, forKey: Key.virtualDesktop) }"),
    ("the answer not written down", AM, "                    if change.firstSetup == true { settings.choose(firstSetup: change) }\n", ""),
    ("no Mac says what nobody chose", AM, "                c.unchosenSettings = { [settings] in settings.unchosen }\n", ""),
    ("the test's word on any host", CO, "testUnchosen = testHostNow ? env[", "testUnchosen = true ? env["),
    ("the Mac takes the device's word that nobody chose", CO, "DeviceSettings.accepted(wanted,", "DeviceSettings.accepted(change,"),
    ("the Mac's main screen first", CO, "SetupCarry.shows(firstSetup: first, others: connections.count - 1) { showVirtualDesktopTo = id }", "!first { showVirtualDesktopTo = id }"),
    ("the other devices not told", CO, "                if first { publishSettings() }      // chosen now, on or off: every device hears it\n", ""),
    ("any Mac asked", CA, "provenMacID.flatMap(savedMac).map { $0.setupSettled == true } ?? true", "provenMacID.flatMap(savedMac).map { $0.setupSettled == true } ?? false"),
    ("sent with every state", CA, "            setupSent = true\n", ""),
    ("sent unmarked", CA, "SetupCarry.change(own: own, token: takeSettingsToken())", "HostSettingsChange(token: takeSettingsToken(), virtualDesktop: own)"),
    ("the answer gone after the first Mac", CA, "        savedMacs[i].setupSettled = true\n", "        savedMacs[i].setupSettled = true\n        UserDefaults.standard.removeObject(forKey: SetupPolicy.desktopKey)\n"),
    ("a move to the cable never asks again", CL, "        resetSetupCarry()\n        hdrNotice = HDRNotice()\n        soundAcrossMove = nil", "        hdrNotice = HDRNotice()\n        soundAcrossMove = nil"),
    ("an unproven Mac's word taken", CL, "        carrySetup(state)\n", "        carrySetup(sent)\n"),
    ("a new pairing asks again", SM, "        if list.contains(where: { $0.macID == mac.macID && $0.setupSettled == true }) { mac.setupSettled = true }\n", ""),
    ("a glimpse of the main screen first", CL, "        guard !holdsDesktopForSetup() else { return }\n", ""),
    ("the held ask over the person's pick", CA, "self.active == .none, self.choicesMade == choices else", "self.active == .none else"),
    ("the notice over the tour", SS, "client.tourSession.decided || !tourStore.automatic,\n           let place = tourTargets[.trackpad] ?? tourTargets[.stream] {\n            let onPad = tourTargets[.trackpad] != nil\n            AnyView(SetupKeptCard", "true,\n           let place = tourTargets[.trackpad] ?? tourTargets[.stream] {\n            let onPad = tourTargets[.trackpad] != nil\n            AnyView(SetupKeptCard"),
    ("the notice comes back", SS, "client.settleSetup()", "client.setupKept = false"),
]
C, D = "Sources/StreamProtocol/SetupCarry.swift", "Sources/SillHost/DeviceSettings.swift"
CODE = [
    ("a settled Mac asked again", C, "guard let own, !settled, state", "guard let own, state"),
    ("an unpaired session sends", C, "state.sessionPaired == true, let unchosen", "state.sessionPaired != false, let unchosen"),
    ("an older Mac is sent it", C, "let unchosen = state.unchosen, let on", "let unchosen = Optional(state.unchosen ?? carried), let on"),
    ("an older Mac is settled", C, "let on = state.settings.virtualDesktop else { return .wait }", "let on = state.settings.virtualDesktop else { return .settle }"),
    ("sent over a choice", C, "guard unchosen.contains(virtualDesktop) else { return own && !on ? .notice : .settle }", "guard unchosen.contains(virtualDesktop) else { return own && !on ? .send : .settle }"),
    ("the notice for the Mac's screens too", C, "own && !on ? .notice : .settle", "!on ? .notice : .settle"),
    ("the notice though the Mac has one", C, "own && !on ? .notice : .settle", "own ? .notice : .settle"),
    ("no notice", C, "own && !on ? .notice : .settle", ".settle"),
    ("sent again and again", C, "if sent || own &&", "if own &&"),
    ("sent to a Mac that cannot make it", C, "if sent || own && state.virtualDesktopState?.available != true { return .wait }", "if sent { return .wait }"),
    ("the Mac's screens wait for Screen Recording", C, "if sent || own && state.virtualDesktopState", "if sent || state.virtualDesktopState"),
    ("unmarked", C, "        c.firstSetup = true\n        return c", "        return c"),
    ("the wrong way round", C, "HostSettingsChange(token: token, virtualDesktop: own)", "HostSettingsChange(token: token, virtualDesktop: !own)"),
    ("every first ask held", C, "{ own == true && !settled }", "{ !settled }"),
    ("held at a Mac asked before", C, "{ own == true && !settled }", "{ own == true }"),
    ("a control's change held to the unchosen", C, "guard c.firstSetup == true else { return (c, []) }", ""),
    ("the Mac takes it over a choice", C, "guard unchosen?.contains(virtualDesktop) == true else { return (ok, [virtualDesktop]) }", ""),
    ("the Mac takes it where it said nothing", C, "unchosen?.contains(virtualDesktop) == true", "unchosen?.contains(virtualDesktop) != false"),
    ("everything else comes along", C, "        var ok = HostSettingsChange(token: c.token)\n        ok.firstSetup = true", "        var ok = c\n        ok.virtualDesktop = nil"),
    ("Direct Wireless travels so", C, "        ok.virtualDesktop = v\n", "        ok.virtualDesktop = v\n        ok.directWireless = c.directWireless\n"),
    ("over another device's stream", C, "!firstSetup || others == 0", "true"),
    ("a switch in Settings no longer shows it", C, "!firstSetup || others == 0", "others == 0"),
    ("chosen counts as not", C, "carried.filter { !saved.contains($0) }", "carried"),
    ("the mark lost on the way to the app", D, "        ok.firstSetup = c.firstSetup\n", ""),
]


def rules():
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        for f in FILES:
            os.makedirs(os.path.dirname(os.path.join(t, f)), exist_ok=True)
            shutil.copy(os.path.join(ROOT, f), os.path.join(t, f))
        for name, file, old, new in RULES:
            source = open(os.path.join(ROOT, file), encoding="utf-8").read()
            if old not in source:
                print(f"NOT APPLIED {name}: pattern not found in {file}")
                continue
            with open(os.path.join(t, file), "w", encoding="utf-8") as f:
                f.write(source.replace(old, new, 1))
            r = subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True, text=True)
            shutil.copy(os.path.join(ROOT, file), os.path.join(t, file))
            failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
            hit = r.returncode == 1 and bool(failed)
            caught += hit
            print(f"{'caught' if hit else 'MISSED'} {name}{': ' + failed[0][:140] if failed else ''}", flush=True)
    print(f"text: {caught} of {len(RULES)}")
    return caught


def code():
    """module.mutate, its count added to the text ones' (one last line for run_mutants)."""
    class Tee(io.StringIO):
        def write(self, s):
            if "mutants caught" not in s: sys.__stdout__.write(s); sys.__stdout__.flush()
            return super().write(s)
    out = Tee()
    with contextlib.redirect_stdout(out):
        module.mutate("setup-carry", CODE, ROOT)
    return int(re.search(r"(\d+) of \d+ mutants caught", out.getvalue()).group(1))


text_only = sys.argv[1:] == ["rules"]
caught, all_of_them = rules(), len(RULES)
if not text_only:
    caught, all_of_them = caught + code(), all_of_them + len(CODE)
print(f"\n{caught} of {all_of_them} mutants caught")
sys.exit(0 if caught == all_of_them else 1)
