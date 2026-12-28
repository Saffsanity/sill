"""Breaks each rule of check.py in a copy of what it reads, and expects it to fail there. usage: mutants.py ROOT"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

root = os.path.abspath(sys.argv[1])
here = os.path.dirname(os.path.abspath(__file__))
PIP, PANEL, CATALOG = "iOSClient/PictureInPicturePolicy.swift", "iOSClient/HostSettingsPanel.swift", "iOSClient/Localizable.xcstrings"
SYSTEM, CHOSEN = "\\(system) starts", 'let system = device == "iPad" ? "iPadOS" : "iOS"'


def text(path, old, new):
    def change(base):
        full = os.path.join(base, path)
        with open(full, encoding="utf-8") as f:
            source = f.read()
        if source.count(old) != 1:
            raise LookupError(f"{old!r} is {source.count(old)} times in {path}")
        with open(full, "w", encoding="utf-8") as f:
            f.write(source.replace(old, new))
    return change


def catalog(english, language, translated):
    """A catalog of one sentence: `translated` is its text, or its plural forms."""
    def change(base):
        unit = {"stringUnit": {"state": "translated", "value": translated}} if isinstance(translated, str) else \
            {"variations": {"plural": {k: {"stringUnit": {"state": "translated", "value": v}} for k, v in translated.items()}}}
        with open(os.path.join(base, CATALOG), "w", encoding="utf-8") as f:
            json.dump({"sourceLanguage": "en", "strings": {english: {"localizations": {language: unit}}}, "version": "1.0"}, f)
    return change


# A sentence for an iPad alone, and its choice written over three lines.
PAD = 'sentenceGap + String(localized: "A trackpad or mouse connected to the iPad follows its own Natural Scrolling setting.")'
CHOICE, LINES = f'(device == "iPad" ? {PAD} : "")', '(device == "%s"\n                ? ' + PAD + '\n                : "")'
SENTENCE, LISTED, TRANSLATED = "names one kind of device", "no longer says", "no translation names"
# (name, change, words of the rule that must fail; None: every rule must still pass)
MUTANTS = [
    ("before 2026-12-26: iOS in Picture in Picture's footnote", text(PIP, SYSTEM, "iOS starts"), SENTENCE),
    ("iPadOS for both", text(PIP, SYSTEM, "iPadOS starts"), SENTENCE),
    ("the two systems the wrong way round", text(PIP, CHOSEN, 'let system = device == "iPad" ? "iOS" : "iPadOS"'), SENTENCE),
    ("before: iOS in Stats for Nerds on an iPad", text("iOSClient/StatsForNerds.swift", '(f.deviceKind == "iPad" ? "iPadOS" : "iOS") + " \\(s)"', '"iOS \\(s)"'), SENTENCE),
    ("a sentence for an iPad said on both", text(PANEL, CHOICE, PAD), SENTENCE),
    ("one chosen for the iPhone, over three lines", text(PANEL, CHOICE, LINES % "iPhone"), SENTENCE),
    ("a sentence for an iPad that says iPhone", text(PANEL, "trackpad’s gestures stay with iPadOS.", "trackpad’s gestures stay with the iPhone."), SENTENCE),
    ("the device's word the wrong way round", text(PANEL, 'phoneArrangement ? "iPhone" : "iPad"', 'phoneArrangement ? "iPad" : "iPhone"'), SENTENCE),
    ("a prompt that says iPhone", text("iOSClient/Info.plist", "Unlocks your Mac from this device by", "Unlocks your Mac from this iPhone by"), SENTENCE),
    ("a listed sentence that is gone", text("iOSClient/AppIconChoice.swift", '"iPad Desktop"', '"Tablet Desktop"'), LISTED),
    ("a translation that says iOS for the system's name", catalog("%@ starts it only then.", "de", "iOS startet es nur dann."), TRANSLATED),
    ("a Japanese one, no space round it", catalog("Turn it on in Settings.", "ja", "このiPhoneの設定でオンにします。"), TRANSLATED),
    ("one plural form of a translation", catalog("%lld files", "de", {"one": "%lld Datei", "other": "%lld Dateien auf dem iPad"}), TRANSLATED),
    ("fine: a translation that keeps its English's words", catalog("Pair iPhone or iPad…", "ja", "iPhoneまたはiPadをペアリング…"), None),
    ("fine: the choice written over three lines", text(PANEL, CHOICE, LINES % "iPad"), None),
    ("fine: a new sentence for either", text(PIP, "tap it to come back to Sill. ", "tap it on your iPhone or iPad to come back to Sill. "), None),
    ("fine: a note for translators", text(PIP, 'static var title: String { String(localized: "Picture in Picture") }',
                                          'static var title: String { String(localized: "Picture in Picture", comment: "On an iPad and an iPhone") }'), None),
    ("fine: a new line of the console", text("iOSClient/StreamClient+Gamepad.swift", 'PadLog.say("iOS lists', 'PadLog.say("iPad: iOS lists'), None),
]

caught = 0
for name, change, expected in MUTANTS:
    with tempfile.TemporaryDirectory() as base:
        for folder in ("iOSClient", "Sources/StreamProtocol", "Sources/SillMenuBar"):
            shutil.copytree(os.path.join(root, folder), os.path.join(base, folder), ignore=lambda d, names: [
                n for n in names if not os.path.isdir(os.path.join(d, n)) and not n.endswith((".swift", ".plist", ".xcstrings"))])
        try:
            change(base)
        except LookupError as e:
            print(f"NOT APPLIED {name}: {e}")
            continue
        run = subprocess.run([sys.executable, os.path.join(here, "check.py"), base], capture_output=True, text=True)
        failures = [l for l in run.stdout.splitlines() if l.startswith("FAIL")]
        hit = run.returncode == 0 if expected is None else len(failures) == 1 and expected in failures[0]
        caught += hit
        print(f"{'caught' if hit else 'MISSED'} {name}: {failures or 'passes'}{run.stderr[-300:]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
