"""Breaks each rule of check.py once, in a copy of the source and catalogs, and expects that rule to fail. usage: mutants.py ROOT"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

root = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
MAC, IOS = "Packaging/Localizable.xcstrings", "iOSClient/Localizable.xcstrings"
AA = "iOSClient/AaButton.swift"


def text(path, old, new):
    def change(base):
        full = os.path.join(base, path)
        if old is None:         # a file of its own
            os.makedirs(os.path.dirname(full))
            with open(full, "w", encoding="utf-8") as f:
                f.write(new)
            return
        with open(full, encoding="utf-8") as f:
            source = f.read()
        if old not in source:
            raise LookupError(f"{old!r} is not in {path}")
        with open(full, "w", encoding="utf-8") as f:
            f.write(source.replace(old, new, 1))
    return change


def entry(path, key, value):
    """The catalog's entry `key` becomes what `value` makes of it (None: gone)."""
    def change(base):
        full = os.path.join(base, path)
        with open(full, encoding="utf-8") as f:
            data = json.load(f)
        made = value(data["strings"].get(key, {}))
        if made is None:
            del data["strings"][key]
        else:
            data["strings"][key] = made
        with open(full, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False)
    return change


def twice(path, key):
    """The catalog's entry `key` written a second time, as a merge of two branches that both added it leaves it."""
    def change(base):
        full = os.path.join(base, path)
        with open(full, encoding="utf-8") as f:
            source = f.read()
        whole = json.dumps(key, ensure_ascii=False) + " : " + json.dumps(json.loads(source)["strings"][key], ensure_ascii=False) + ","
        with open(full, "w", encoding="utf-8") as f:
            f.write(source.replace('"strings" : {', '"strings" : {' + whole, 1))
    return change


def says(language, words, state="translated"):
    return lambda e: dict(e, localizations=dict(e.get("localizations", {}), **{language: {"stringUnit": {"state": state, "value": words}}}))


def forms(language, **words):
    units = {k: {"stringUnit": {"state": "translated", "value": v}} for k, v in words.items()}
    return lambda e: dict(e, localizations=dict(e.get("localizations", {}), **{language: {"variations": {"plural": units}}}))


MUTANTS = [     # (what is broken, how, a piece of the rule that must fail)
    ("a key gone from the Mac's catalog", entry(MAC, "Devices Can’t Finish Connecting", lambda e: None), "every sentence Sill for Mac localizes"),
    ("a key gone from the device's", entry(IOS, "Hide Aa When It Can’t Be Used", lambda e: None), "every sentence Sill for iPhone and iPad localizes"),
    ("StreamProtocol's gone from the device's alone", entry(IOS, "Minimize window", lambda e: None), "every sentence Sill for iPhone and iPad localizes"),
    ("a piece of the tour gone", entry(IOS, " to move the pointer, ", lambda e: None), "every sentence Sill for iPhone and iPad localizes"),
    ("the English corrected, the catalogs not", text(AA, 'localized: "Hide Aa When It Can’t Be Used"', 'localized: "Hide Aa When It Can’t Work"'), "every sentence Sill for iPhone and iPad localizes"),
    ("an entry a merge doubled", twice(IOS, "Record Sound"), "holds an entry twice"),
    ("a sentence nobody says any more", entry(MAC, "A sentence that went", lambda e: {}), "Packaging/Localizable.xcstrings holds nothing"),
    ("one marked stale", entry(IOS, "Hide Aa When It Can’t Be Used", lambda e: dict(e, extractionState="stale")), "iOSClient/Localizable.xcstrings holds nothing"),
    ("a title as a plain String", text(AA, 'String(localized: "Hide Aa When It Can’t Be Used")', '"Hide Aa When It Can’t Be Used"'), "can be translated"),
    ("a new sentence in a Copy as a plain String", text("Sources/SillHost/StallRun.swift", "package static func subtitle(firewallOff: Bool) -> String {",
                                                       "enum Copy { static let more = \"Turn the firewall off.\" }\n    package static func subtitle(firewallOff: Bool) -> String {"), "can be translated"),
    ("the connection's line as a plain String", text("Sources/StreamProtocol/KeyExchange.swift", 'String(localized: "Quantum-safe connection")', '"Quantum-safe connection"'), "can be translated"),
    ("the connection card's row as a plain String", text("Sources/StreamProtocol/ConnectionDetails.swift", 'String(localized: "Key exchange")', '"Key exchange"'), "can be translated"),
    ("the wire's words for another key localized", text("Sources/StreamProtocol/QuantumIdentity.swift", '"This device has a new key since it paired with \\(mac). "', 'String(localized: "Tap it.")'), "over the wire"),
    ("english.txt keeps a line for what went", text("Tests/checks/localization/english.txt", "\n\n# Sill.log", "\nSources/SillHost/StallRun.swift\t\"Gone\"\n\n# Sill.log"), "english.txt holds nothing"),
    ("the English reworded in the catalog", entry(IOS, "Hide Aa When It Can’t Be Used", says("en", "Hide the Aa Button")), "byte for byte"),
    ("a keyed word's English reworded in the catalog", entry(IOS, "Home (controller button)", says("en", "House")), "byte for byte"),
    ("a keyed word without its English", entry(IOS, "Home (controller button)", lambda e: dict(e, localizations={})), "byte for byte"),
    ("a keyed word corrected in the source, the catalogs not", text("iOSClient/GamepadPolicy.swift", 'defaultValue: "Home"', 'defaultValue: "Guide"'), "byte for byte"),
    ("one key with two Englishes", text("iOSClient/PointerPresence.swift", 'defaultValue: " "', 'defaultValue: "  "'), "byte for byte"),
    ("a keyed sentence's translation without its number", entry(MAC, "Devices Connected (two or more)", says("ja", "デバイスが接続中")), "placeholders"),
    ("a translation without its name", entry(MAC, "Streaming to %@", says("ja", "ストリーミング中")), "placeholders"),
    ("a translation with one name too many", entry(MAC, "Streaming to %@", says("ja", "%1$@から%2$@")), "placeholders"),
    ("a number taken for a name", entry(MAC, "%lld Devices", says("ja", "%@台のデバイス")), "placeholders"),
    ("an empty translation", entry(MAC, "Virtual Display", says("ja", " ")), "no translation is empty"),
    ("a plural without a form its language has", entry(MAC, "%lld Devices", forms("pl", one="%lld urządzenie", other="%lld urządzenia")), "every form its language has"),
    ("a fraction as it is", entry(MAC, "Up to %lf fps", lambda e: {}), "takes a fraction"),
    ("a count as text", entry(MAC, "%@ files", lambda e: {}), "a count goes in as a number"),
    ("an extension without a catalog", text("iOSClient/Widgets/Widgets.swift", None, 'import SwiftUI\nstruct W: View { var body: some View { Text("Open a Mac from here") } }\n'), "a catalog of its own"),
    ("two sentences with a plain space", text("iOSClient/SettingsLook.swift", "joined(separator: sentenceGap)", 'joined(separator: " ")'), "the language's own gap"),
    ("a space before a second sentence", text("iOSClient/GamepadPolicy.swift", "waiting + sentenceGap + what", 'waiting + " " + what'), "the language's own gap"),
    ("a draft over a translated sentence", text("Scripts/strings.py", 'elif state != "translated" and read_by_a_person', 'elif False and read_by_a_person'), "never puts a draft"),
    ("no correction of a translated sentence", text("Scripts/strings.py", 'elif state != "translated" and read_by_a_person', "elif read_by_a_person"), "never puts a draft"),
    ("a log line localized", text("Sources/SillHost/FileHub.swift", "print(FilesCopy.notOfferedLine(reason.rawValue, device: name(p.id)))", 'print(String(localized: "Nothing was chosen."))'), "no log line"),
    ("the wire's words localized", text("Sources/StreamProtocol/VirtualDesktopWords.swift", 'testHost = "Not on a test host."', 'testHost = String(localized: "Not on a test host.")'), "over the wire"),
    ("the wire's sentence localized", text("Sources/StreamProtocol/FilePolicy.swift", 'case .dark: return "', 'case .dark: return String(localized: "x") + "'), "over the wire"),
    ("the display's name on the wire localized", text("Sources/StreamProtocol/DesktopDisplays.swift", 'virtualDesktopName = "Virtual Desktop"', 'virtualDesktopName = String(localized: "Virtual Desktop")'), "over the wire"),
    ("a stored group's name localized", text("iOSClient/ConnectionList.swift", 'presetGroups = ["Home", ', 'presetGroups = [String(localized: "Home"), '), "over the wire"),
    ("a prompt reworded, its translations not", text("iOSClient/Info.plist", "Finds your Mac on the local network.", "Finds your Macs on the local network."), "every permission prompt"),
    ("a new prompt with no entry", text("Packaging/Info.plist", "<key>NSLocalNetworkUsageDescription</key>", "<key>NSMicrophoneUsageDescription</key><string>Sill listens.</string><key>NSLocalNetworkUsageDescription</key>"), "every permission prompt"),
    ("the camera's words reworded, their translations not", text("Scripts/make-app.sh", "Sill passes the camera of your iPhone", "Sill gives the camera of your iPhone"), "every permission prompt"),
    ("Sill Camera's words with no entry", entry("Packaging/CameraExtension-InfoPlist.xcstrings", "NSSystemExtensionUsageDescription", lambda e: None), "every permission prompt"),
    ("a language Sill Camera lacks", entry("Packaging/CameraExtension-InfoPlist.xcstrings", "NSSystemExtensionUsageDescription", lambda e: {**e, "localizations": {l: v for l, v in e["localizations"].items() if l != "ja"}}), "both apps list"),
    ("a language the Mac doesn't list", text("Packaging/Info.plist", "<string>ja</string>", ""), "both apps list"),
    ("a language the iOS project doesn't list", text("iOSClient/Sill.xcodeproj/project.pbxproj", "\t\t\t\tja,\n", ""), "both apps list"),
]
caught = 0
with tempfile.TemporaryDirectory() as temp:
    clean = os.path.join(temp, "clean")
    for folder in ("Sources", "Packaging", "Tests/checks/localization"):
        shutil.copytree(os.path.join(root, folder), os.path.join(clean, folder), ignore=shutil.ignore_patterns("__pycache__"))
    shutil.copytree(os.path.join(root, "iOSClient"), os.path.join(clean, "iOSClient"), ignore=shutil.ignore_patterns("Assets.xcassets", "build", "xcuserdata"))
    os.makedirs(os.path.join(clean, "Scripts"))
    for script in ("strings.py", "make-app.sh"):
        shutil.copy(os.path.join(root, "Scripts", script), os.path.join(clean, "Scripts", script))
    first = subprocess.run([sys.executable, os.path.join(here, "check.py"), clean], capture_output=True, text=True)
    if first.returncode:
        print("the check does not pass unchanged:\n" + first.stdout)
        sys.exit(1)
    for name, change, expected in MUTANTS:
        tree = os.path.join(temp, "tree")
        subprocess.run(["cp", "-Rc", clean, tree], check=True)      # a clone: no bytes are copied
        try:
            change(tree)
            out = subprocess.run([sys.executable, os.path.join(here, "check.py"), tree], capture_output=True, text=True)
            ok = out.returncode != 0 and any(l.startswith("FAIL") and expected in l for l in out.stdout.split("\n"))
            print(("caught  " if ok else "MISSED  ") + name)
        except LookupError as problem:
            ok = False
            print(f"NOT APPLIED  {name}: {problem}")
        caught += ok
        shutil.rmtree(tree)
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
