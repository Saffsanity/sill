"""Nothing a person reads is left out of the String Catalogs, and no translation breaks its sentence
(docs/localization-plan.md, section 5). Reads the source and the catalogs; builds nothing. Prints `ok` or `FAIL` per rule,
then what each language still lacks, which fails nothing: a missing translation shows the English.
usage: check.py ROOT [--missing LANGUAGE]"""
import csv
import glob
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from swift_strings import GAP, literals, placeholders, shape  # noqa: E402

root = os.path.abspath(sys.argv[1])
here = os.path.dirname(os.path.abspath(__file__))
failed = passed = 0
SHOWN = int(os.environ.get("SHOWN", "12"))     # of a rule's failures


def rule(bad, what, advice=""):
    global failed, passed
    bad = sorted(set(bad))
    if not bad:
        passed += 1
        print(f"ok   {what}")
        return
    failed += 1
    print(f"FAIL {what}: {len(bad)}" + (f" ({advice})" if advice else ""))
    for line in bad[:SHOWN]:
        print(f"       {line}")
    if len(bad) > SHOWN:
        print(f"       … and {len(bad) - SHOWN} more")


def read(path):
    with open(os.path.join(root, path), encoding="utf-8") as f:
        return f.read()


doubled = set()


def catalog(path):
    def once(pairs):
        """A dict as json makes it, and the names that stand in it twice, of which json keeps the last."""
        made = dict(pairs)
        if len(made) != len(pairs):
            names = [k for k, _ in pairs]
            doubled.update(f"{path}: {k!r}" for k in made if names.count(k) > 1)
        return made
    return json.loads(read(path), object_pairs_hook=once)["strings"]


# --- what there is: the two apps' sources, their catalogs, their prompts

shared = sorted(glob.glob("Sources/StreamProtocol/**/*.swift", root_dir=root, recursive=True))
mac = sorted(glob.glob("Sources/SillHost/**/*.swift", root_dir=root, recursive=True)
             + glob.glob("Sources/SillMenuBar/**/*.swift", root_dir=root, recursive=True))
device = sorted(glob.glob("iOSClient/*.swift", root_dir=root))
both = ["Sources/SillMenuBar/Thanks.swift", "Sources/SillMenuBar/ColorSegments.swift", "Sources/SillMenuBar/ConnectionCard.swift"]      # the iOS project compiles them too
SIDES = {"Sill for Mac": ("Packaging/Localizable.xcstrings", shared + mac),
         "Sill for iPhone and iPad": ("iOSClient/Localizable.xcstrings", shared + device + both)}
PROMPTS = {"Packaging/InfoPlist.xcstrings": "Packaging/Info.plist", "iOSClient/InfoPlist.xcstrings": "iOSClient/Info.plist",
           "Packaging/CameraExtension-InfoPlist.xcstrings": "Packaging/CameraExtension-Info.plist"}
# An extension of the device's app (its widgets) is a program of its own, with a bundle of its own: it finds its words only in a
# catalog of its own. Its sources are its folder's and those of the app's that the project compiles into it too.
project = read("iOSClient/Sill.xcodeproj/project.pbxproj")
extensions, wordless = {}, []
for folder in sorted({p.split("/")[1] for p in glob.glob("iOSClient/*/**/*.swift", root_dir=root, recursive=True) if ".xcodeproj/" not in p}):
    own = sorted(glob.glob(f"iOSClient/{folder}/**/*.swift", root_dir=root, recursive=True))
    target = re.search(r"/\* " + re.escape(folder) + r" \*/ = \{\s*isa = PBXNativeTarget;.*?buildPhases = \((.*?)\);", project, re.S)
    phase = target and re.search(r"(\w+) /\* Sources \*/", target.group(1))
    names = re.findall(r"/\* (\S+\.swift) in Sources \*/", project[project.index(phase.group(1) + " /* Sources */ = {"):].split("};", 1)[0]) if phase else []
    extensions[folder] = own + [p for p in device if os.path.basename(p) in names]
    if os.path.exists(os.path.join(root, f"iOSClient/{folder}/Localizable.xcstrings")):
        SIDES[f"{folder}, inside it"] = (f"iOSClient/{folder}/Localizable.xcstrings", extensions[folder])
    else:
        wordless.append(folder)
inside = sorted({p for own in extensions.values() for p in own} - set(device))
found = {path: literals(read(path)) for path in shared + mac + device + inside}
catalogs = {path: catalog(path) for path, _ in SIDES.values()}

# The keys Xcode's own reader finds, by file: {path: [(line, key)]}. A word that needs a translation of its own at one place
# ("Home", a controller's button) has a key of its own there and its English beside it (defaultValue): {key: {English}}.
keys = {path: [] for path in found}
keyed = {}
with tempfile.TemporaryDirectory() as out:
    run = subprocess.run(["xcrun", "xcstringstool", "extract", "--modern-localizable-strings", "--SwiftUI", "--output-directory", out]
                         + [os.path.join(root, p) for p in found], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    data = glob.glob(out + "/*.stringsdata")
    if run.returncode or not data:
        print("FAIL xcstringstool, Xcode's, reads the source: " + (run.stderr.strip()[-300:] or "nothing came out"))
        sys.exit(1)
    for path in data:
        with open(path, encoding="utf-8") as f:
            one = json.load(f)
        source = os.path.relpath(one["source"], root)
        for e in [e for table in one["tables"].values() for e in table]:
            keys[source].append((e["location"]["startingLine"], e["key"]))
            if "value" in e:
                keyed.setdefault(e["key"], set()).add(e["value"])
rule([] if sum(map(len, keys.values())) > 1000 else ["fewer than 1,000 keys"], "the source's keys are read")

# Literals the compiler takes for keys by their type alone, which Xcode's reader does not see: the tour's spans and rows, and
# a call whose argument is a LocalizedStringKey or a LocalizationValue.
BY_TYPE = {"iOSClient/TourPolicy.swift": r"^(plain|strong|row)$", "iOSClient/ContentView.swift": r"^footerLink$"}


# What App Intents takes for keys by type: a widget's form (@Parameter(title:)) and the names of its choices.
INTENTS = re.compile(r"^@?(Parameter|DisplayRepresentation|TypeDisplayRepresentation|IntentDescription)$")


def by_type(path, l):
    if l["calls"] and INTENTS.search(l["calls"][-1].split(".")[-1]):
        return words(l["text"])
    return path in BY_TYPE and any(re.search(BY_TYPE[path], c.split(".")[-1]) for c in l["calls"][-1:]) and words(l["text"]) \
        and not (l["callee"] == "row" and l["label"] != "spoken")


def says(key, e):
    """The English of a key: its own words, or, for one with its English beside it, what the catalog has (rule 4 holds that)."""
    return e.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value", key) if key in keyed else key


def words(text):
    return re.search(r"[A-Za-z]{2}", text) is not None


localized = {path: {(line, shape(key)) for line, key in keys[path]} for path in found}

# 1. every sentence the source localizes is in its app's catalog
for app, (path, sources) in SIDES.items():
    have = {shape(k) for k in catalogs[path]}
    bad = [f"{s}:{line} {key!r}" for s in sources for line, key in keys[s] if shape(key) not in have and words(key)]
    bad += [f"{s}:{l['line']} {l['text']!r}" for s in sources for l in found[s] if by_type(s, l) and l["text"] not in have]
    rule(bad, f"every sentence {app} localizes is in {path}", "run Scripts/sync-strings.sh")

# 2. nothing in a catalog that the source no longer says
for app, (path, sources) in SIDES.items():
    said = {shape(key) for s in sources for _, key in keys[s]} | {l["text"] for s in sources for l in found[s]}
    bad = [repr(k) for k, e in catalogs[path].items() if shape(k) not in said or e.get("extractionState") == "stale"]
    rule(bad, f"{path} holds nothing the source no longer says", "Scripts/sync-strings.sh --drop-stale, once its translations are moved")

# 2b. an extension without a catalog shows the English in every language, whatever the app's own catalog holds
rule([f"iOSClient/{folder}: {sum(1 for s in extensions[folder] for _, key in keys[s] if words(key))} sentences or more" for folder in wordless],
     "every extension of Sill for iPhone and iPad has a catalog of its own",
     "iOSClient/<the extension>/Localizable.xcstrings, in its target, and its words in String(localized:); Scripts/sync-strings.sh")

# 3. every sentence for people can be translated: a literal in a type of words, or in a title or a line the screen shows, is a
# key, or stands in english.txt with why it is not
WORDS = re.compile(r"(Copy|Words|Notices)$")
SHOWN_BY = {"title", "subtitle", "hint", "messageText", "informativeText", "text", "spoken", "accessibilityLabel", "accessibilityHint"}
ASSIGNED = re.compile(r"\b(status|toolTip|messageText|informativeText|stringValue|nameProblem)\s*\+?=\s*(.*\?.*:?)?\s*$")
LOG = re.compile(r"(^|\.)(print|log\w*|say|bump|fatalError|preconditionFailure|assert\w*|precondition|hasPrefix|hasSuffix|contains|range|split|"
                 r"components|joined|appendingPathComponent|string|bool|integer|object|Selector|tourLog|replacingOccurrences|firstIndex|Image|Sample|\w*Sample|Person|Work)$")
LOG_LINE = re.compile(r"^[A-Z][\w ’]{2,30}( \((dry run|TEST ONLY)\))?: ")
NOT_WORDS = {"systemName", "systemImage", "forKey", "id", "identifier", "symbol", "named", "category", "comment", "table"}
IDENTIFIER = re.compile(r"^[\w\-\.:/" + GAP + r"]+$")
# Words outside such a type: a constant named for the switch or the line it is (macSwitch, macNote), and the functions of a file
# of rules that say what Settings shows, by name.
NAMED = re.compile(r"\bstatic (let|var) \w*([sS]witch|[tT]oggle|[nN]ote|[fF]ootnote|[tT]itle)\s*(:\s*String\s*)?=\s*$")
SAID = {"Sources/SillHost/VirtualDesktopBudget.swift": {"shownName", "sentence", "upTo", "deviceLine", "encoderLine"}}


def for_people(path, l):
    text = l["text"].strip()
    if l["debug"] or path.endswith("/DebugHooks.swift") or not words(text.replace(GAP, "")):
        return False
    if any(LOG.search(c) for c in l["calls"]) or l["label"] in NOT_WORDS or LOG_LINE.match(text):
        return False
    if re.search(r"\bcase\b[^:]*$|[=!]=\s*$|\bcase\b[^:]*=\s*$|defaultValue:\s*$", l["stmt"]):
        return False
    if " " not in text and (not re.match(r"[A-Z]", text) or IDENTIFIER.match(text) and not re.match(r"^[A-Z][a-z]+$", text)):
        return False
    return any(WORDS.search(d.split(".")[-1]) for d in l["decls"]) or WORDS.search(os.path.basename(path)[:-6]) is not None \
        or l["label"] in SHOWN_BY or ASSIGNED.search(l["stmt"]) is not None or NAMED.search(l["stmt"]) is not None \
        or not SAID.get(path, set()).isdisjoint(l["decls"])


english, why = {}, None
for number, line in enumerate(read("Tests/checks/localization/english.txt").split("\n"), 1):
    if line.startswith("#") or not line.strip():
        why = line[2:] if line.startswith("# ") else why
    else:
        path, text = line.split("\t", 1)
        english[(path, json.loads(text))] = why
bad, used = [], set()
for path in found:
    for l in found[path]:
        entry = (path, l["text"])
        if (l["line"], l["text"]) in localized[path] or by_type(path, l):
            continue
        if entry in english:
            used.add(entry)
        elif for_people(path, l):
            bad.append(f"{path}:{l['line']} {l['text']!r}")
rule(bad, "every sentence for people can be translated",
     "String(localized: \"…\"), a whole sentence; one that stays English goes in Tests/checks/localization/english.txt with why")
rule([f"{p}: {t!r}" for p, t in english if (p, t) not in used], "english.txt holds nothing that is gone or can be translated by now", "take its line out")

# 4. the English is the source's: no catalog changes an English sentence, but for the order's numbers Xcode writes, and a key
# with its English beside it says the same everywhere
bad = [f"{key!r} is said two ways: {', '.join(sorted(map(repr, said)))}" for key, said in keyed.items() if len(said) > 1]
for path, strings in catalogs.items():
    for key, e in strings.items():
        own = e.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value")
        if own is None and key in keyed:
            bad.append(f"{path}: {key!r} has no English")
        elif own is not None and (shape(own) != shape(min(keyed[key])) if key in keyed else
                                  shape(own) != shape(key) or placeholders(own) != placeholders(key)):
            bad.append(f"{path}: {key!r} is {own!r}")
rule(bad, "the English stays the source's, byte for byte")

# 5. each translation has its sentence's names and numbers, all of them and no other, and every plural form its language has
FORMS = {"ja": "other", "ko": "other", "zh-Hans": "other", "zh-Hant": "other", "vi": "other", "th": "other", "id": "other",
         "ru": "one few many other", "uk": "one few many other", "pl": "one few many other", "cs": "one few many other",
         "ar": "zero one two few many other", "he": "one two other", "fr": "one many other", "es": "one many other",
         "it": "one many other", "pt-BR": "one many other"}


def values(unit, language):
    """Each text of a translation, and the plural forms it lacks."""
    texts, lacks = [], []
    if "stringUnit" in unit:
        texts.append(unit["stringUnit"]["value"])
    for kind, forms in unit.get("variations", {}).items():
        if kind == "plural":
            lacks += [f for f in FORMS.get(language, "one other").split() if f not in forms]
        for form in forms.values():
            more = values(form, language)
            texts, lacks = texts + more[0], lacks + more[1]
    return texts, lacks


broken, empty, plural = [], [], []
for path, strings in catalogs.items():
    for key, e in strings.items():
        for language, unit in e.get("localizations", {}).items():
            texts, lacks = values(unit, language)
            if lacks:
                plural.append(f"{path}: {language}: {key!r} lacks {', '.join(lacks)}")
            if "substitutions" in unit:
                continue        # its arguments are named, not numbered
            for text in texts:
                if not text.strip() and key != "SentenceGap":
                    empty.append(f"{path}: {language}: {key!r}")
                elif placeholders(text) != placeholders(says(key, e)) and not ("variations" in unit and set(placeholders(text)) < set(placeholders(says(key, e)))):
                    broken.append(f"{path}: {language}: {key!r} is {text!r}")
rule(broken, "every translation has its sentence's placeholders, no fewer and no more")
rule(empty, "no translation is empty")
rule(plural, "a count's translation has every form its language has")

# 6. a number that is no amount is not grouped, a fraction not written to six places, and a count is a number, not text
rule([f"{path}: {key!r}" for path, strings in catalogs.items() for key, e in strings.items() if re.search(r"%(\d+\$)?(l?f)", says(key, e))],
     "no sentence takes a fraction as it is", "\\(1.5) in a localized string shows 1.500000: write it first")
FRACTIONS = {"%@ seconds"}          # "0.5 seconds" too, written first (PrivacyPolicy, ThumbnailHold)
UNITS = r"(seconds|minutes|hours|days|files|items|devices|windows|frames)\b"
rule([f"{path}: {key!r}" for path, strings in catalogs.items() for key, e in strings.items() if re.search(r"(?<![\w’] )%(\d+\$)?@ " + UNITS, says(key, e))
      and key not in FRACTIONS], "a count goes in as a number, so a language can choose its form", "\\(n), not \\(String(n))")

# 7. Sill's log and the wire stay English
bad = []
for path in shared + mac:
    source = read(path)
    for m in re.finditer(r"^[^\n/]*\bprint\([^\n]*String\(localized:[^\n]*$", source, re.M):
        bad.append(f"{path}:{source.count(chr(10), 0, m.start()) + 1} {m.group(0).strip()[:90]}")
rule(bad, "no log line is localized", "Sill.log is English, for support")
WIRE = {"Sources/StreamProtocol/VirtualDesktopWords.swift": "needsLoop testHost needsScreenRecording guardHolds offConsole apiMissing failed note",
        "Sources/StreamProtocol/FilePolicy.swift": "wireLine", "Sources/StreamProtocol/DesktopDisplays.swift": "virtualDesktopName",
        "iOSClient/ConnectionList.swift": "presetGroups",       # stored, and compared with what was stored
        "Sources/SillHost/MenuPolicy.swift": "changedNote disabledNote busyNote permissionNote notRespondingNote goneNote"}
bad = []
for path, names in WIRE.items():
    source = read(path)
    for name in names.split():
        for m in re.finditer(r"static (?:let|var|func) " + name + r"\b", source):
            block = source[m.start():]
            end = re.search(r"\n    \}\n", block) if "{" in block.split("\n", 1)[0] and not block.split("\n", 1)[0].rstrip().endswith("}") else re.search(r"\n", block)
            if "String(localized:" in block[:end.end() if end else len(block)]:
                bad.append(f"{path}: {name}")
rule(bad, "what a Mac says over the wire, and a name the device stores, stays English", "a device in another language, or of another version, shows it as it comes")

# 8. macOS's and iOS's prompts, and the languages each app says it has
bad = []
# What make-app.sh writes into Sill for Mac's Info.plist as it makes the app: the camera's words, in a build with Sill Camera.
later = dict(re.findall(r'-c "Add :(NS\w+UsageDescription) string ([^"]*)"', read("Scripts/make-app.sh")))
bad += [] if later else ["Scripts/make-app.sh writes no prompt: the reader is out of date"]
for path, plist in PROMPTS.items():
    with open(os.path.join(root, plist), "rb") as f:
        info = plistlib.load(f)
    if plist == "Packaging/Info.plist":
        info |= later
    prompts = catalog(path)
    bad += [f"{path} has no {k}" for k in info if k.endswith("UsageDescription") and k not in prompts]
    for k, e in prompts.items():
        if e["localizations"]["en"]["stringUnit"]["value"] != info.get(k):
            bad.append(f"{path}: {k} is no longer {plist}'s sentence: its translations say the old one")
rule(bad, "every permission prompt is in its catalog, as Info.plist says it", "copy the English over and take the old translations out")


def languages(path):
    return {l for e in catalog(path).values() for l in e.get("localizations", {})} | {"en"}


with open(os.path.join(root, "Packaging/Info.plist"), "rb") as f:
    listed = {"Packaging": set(plistlib.load(f)["CFBundleLocalizations"])}
regions = re.search(r"knownRegions = \((.*?)\);", project, re.S).group(1)
listed["iOSClient"] = {r.strip(' "\n\t') for r in regions.split(",")} - {"", "Base"}
bad = [f"{side}: lists {' '.join(sorted(has))}, {name}.xcstrings holds {' '.join(sorted(languages(f'{side}/{name}.xcstrings')))}"
       for side, has in listed.items() for name in ("Localizable", "InfoPlist") + (("CameraExtension-InfoPlist",) if side == "Packaging" else ()) if languages(f"{side}/{name}.xcstrings") != has]
rule(bad + ([] if listed["Packaging"] == listed["iOSClient"] else ["the two apps list different languages"]),
     "both apps list the languages their catalogs hold", "CFBundleLocalizations in Packaging/Info.plist, the iOS project's knownRegions")

# 2c. two sentences joined into one are joined as the language joins them
JOINED = re.compile(r'\+=? " " \+|[?:] " " \+ |(notes|applies\]\))\.joined\(separator: " "\)')
NO_SENTENCES = re.compile(r'\b(print|log\w*|say)\(|^\s*//|String\(format|Date\(|\b(unit|command)\b')
bad = [f"{path}:{n} {line.strip()[:110]}" for path in found for n, line in enumerate(read(path).split("\n"), 1)
       if "DebugHooks" not in path and "Mock" not in path and JOINED.search(line) and not NO_SENTENCES.search(line)]
rule(bad, "two sentences are joined by the language's own gap", "sentenceGap (\"SentenceGap\"), a space in English and nothing in Chinese and Japanese")

# 9. each entry stands once: git puts a second one in when two branches add the same (seen 2026-12-26)
rule(doubled, "no catalog holds an entry twice", "a merge did it: take one of the two out")

# 10. a translator's table never puts a draft in the place of a sentence a person has translated (Scripts/strings.py)
with tempfile.TemporaryDirectory() as copy:
    for path in ["Scripts/strings.py", "Tests/checks/localization/swift_strings.py"] + list(catalogs)[:2] + list(PROMPTS):
        os.makedirs(os.path.dirname(os.path.join(copy, path)), exist_ok=True)
        shutil.copy(os.path.join(root, path), os.path.join(copy, path))
    key, said = next((k, e["localizations"]["ja"]["stringUnit"]["value"]) for k, e in catalogs["Packaging/Localizable.xcstrings"].items()
                     if e.get("localizations", {}).get("ja", {}).get("stringUnit", {}).get("state") == "translated" and k not in keyed and "%" not in k and words(k))

    def table(translation, state):
        """Whether the import takes a table of this one row, and what the Mac's catalog says then."""
        with open(os.path.join(copy, "one.csv"), "w", encoding="utf-8", newline="") as f:
            csv.writer(f).writerows([["English", "Translation", "State", "Where", "Comment", "Key"], [key, translation, state, "", "", key]])
        run = subprocess.run([sys.executable, os.path.join(copy, "Scripts/strings.py"), "import", "ja", os.path.join(copy, "one.csv")], capture_output=True)
        with open(os.path.join(copy, "Packaging/Localizable.xcstrings"), encoding="utf-8") as f:
            return run.returncode == 0, json.load(f)["strings"][key]["localizations"]["ja"]["stringUnit"]

    rule([what for what, ok in (("a draft took a translated sentence's place", table("下書き", "needs review") == (False, {"state": "translated", "value": said})),
                                ("a row without a state did", table("下書き", "") == (False, {"state": "translated", "value": said})),
                                ("the table as it was exported is refused", table(said, "translated")[0]),
                                ("a translator's own correction is refused", table("直した文", "translated") == (True, {"state": "translated", "value": "直した文"}))) if not ok],
         "a table never puts a draft in the place of a translated sentence")

# --- what is still to translate: told, never a failure
for language in sorted(listed["Packaging"] - {"en"}):
    for path, strings in list(catalogs.items()) + [(p, catalog(p)) for p in PROMPTS]:
        lacks = [k for k, e in strings.items() if language not in e.get("localizations", {}) and words(k)]
        print(f"note {path}: {language} has {len(strings) - len(lacks)} of {len(strings)}; {len(lacks)} show the English")
        if sys.argv[2:] == ["--missing", language]:
            print("\n".join(f"       {k!r}" for k in lacks))
print(f"{passed} of {passed + failed} rules hold")
sys.exit(1 if failed else 0)
