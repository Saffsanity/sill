#!/usr/bin/env python3
"""A language's translations as one table, for a translator without Xcode, and back into the String Catalogs.

    Scripts/strings.py missing ja              how much each catalog lacks, and the sentences
    Scripts/strings.py export de > de.csv      every sentence: the English, the translation, its state, which app, a comment
    Scripts/strings.py import de de.csv        the table's translations into the catalogs, once each is sound
    Scripts/strings.py add de                  a new language into the two apps' lists

The table opens in any spreadsheet and can be attached to an issue. The same English word can stand in it more than once,
each time with its own Key and a Comment on where it shows: a language may need another word, or another form, at each. States: "translated", read by a person who speaks the
language; "needs review", a draft; empty, not translated yet. A name or number in a sentence is a placeholder (%@ a name,
%lld a number): the translation has each of them once, and where it puts them in another order it numbers them as they come
in the English (%2$@ … %1$@). `import` changes nothing when a row fails that, or when a draft would take a translated sentence's place, and says which. Both apps' files change
together; Tests/checks/localization holds them to the source.
"""
import csv
import json
import os
import re
import sys

sys.dont_write_bytecode = True
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(root, "Tests/checks/localization"))
from swift_strings import placeholders  # noqa: E402

CATALOGS = [("Sill for Mac", "Packaging/Localizable.xcstrings"), ("iPhone and iPad", "iOSClient/Localizable.xcstrings"),
            ("Sill for Mac, macOS’s prompts", "Packaging/InfoPlist.xcstrings"), ("iPhone and iPad, iOS’s prompts", "iOSClient/InfoPlist.xcstrings"),
            ("Sill Camera, macOS’s prompt", "Packaging/CameraExtension-InfoPlist.xcstrings")]
STATES = {"translated": "translated", "needs_review": "needs review", "new": ""}
COLUMNS = ["English", "Translation", "State", "Where", "Comment", "Key"]


def load():
    found = []
    for name, path in CATALOGS:
        with open(os.path.join(root, path), encoding="utf-8") as f:
            found.append((name, path, json.load(f)))
    return found


def save(path, catalog):
    text = json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True, separators=(",", " : "))
    with open(os.path.join(root, path), "w", encoding="utf-8") as f:
        f.write(text + "\n")


def english(path, key, entry):
    """A key's English: the key itself, or the English the catalog has for it: Info.plist's keys, and a word with a key of its
    own at one place ("Home (controller button)" says "Home"). Xcode's numbers in a sentence with several names are no change."""
    own = entry.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value")
    return key if own is None or re.sub(r"%\d+\$", "%", own) == key else own


def rows(language):
    """One row for each (Key, English): a sentence both apps say is one row, and a permission prompt that the two apps
    word differently (Local Network) is two. Plural forms are left to the catalog."""
    table = {}
    for name, path, catalog in load():
        for key, entry in sorted(catalog["strings"].items()):
            if not re.search(r"[A-Za-z]{2}", key):
                continue
            unit = entry.get("localizations", {}).get(language, {})
            if unit and "stringUnit" not in unit:
                continue
            said = unit.get("stringUnit", {})
            row = table.setdefault((key, english(path, key, entry)), [english(path, key, entry), "", "", [], entry.get("comment", ""), key])
            row[3].append(name)
            if said.get("value"):
                row[1], row[2] = said["value"], STATES.get(said.get("state"), "")
    return [r[:3] + [", ".join(r[3])] + r[4:] for r in table.values()]


def missing(language):
    lacking = [r for r in rows(language) if not r[1]]
    for r in lacking:
        print(f"{r[3]}: {r[0]}")
    print(f"{language}: {len(lacking)} of {len(rows(language))} sentences show the English")


def export(language):
    out = csv.writer(sys.stdout)
    out.writerow(COLUMNS)
    out.writerows(rows(language))


def take(language, path):
    with open(path, encoding="utf-8-sig", newline="") as f:
        table = list(csv.DictReader(f))
    known = {(r[5], r[0]) for r in rows(language)}
    read_by_a_person = {(r[5], r[0]): r[1] for r in rows(language) if r[2] == "translated"}
    bad, new = [], {}
    for number, row in enumerate(table, 2):
        key, said, state = row["Key"], row["Translation"], row["State"].strip().lower()
        if not said.strip():
            continue
        if (key, row["English"]) not in known:
            bad.append(f"row {number}: the apps no longer say {row['English']!r}")
        elif placeholders(said) != placeholders(row["English"]):
            bad.append(f"row {number}: {row['English']!r} and {said!r} differ in their placeholders")
        elif state not in ("translated", "needs review", ""):
            bad.append(f"row {number}: the state is {state!r}, not \"translated\" or \"needs review\"")
        elif state != "translated" and read_by_a_person.get((key, row["English"]), said) != said:
            bad.append(f"row {number}: {row['English']!r} is translated by a person who speaks the language, and this row is a draft. Leave it out, or say \"translated\" once you have read it")
        else:
            new[(key, row["English"])] = {"stringUnit": {"state": "translated" if state == "translated" else "needs_review", "value": said}}
    if bad:
        print("Nothing was changed:\n" + "\n".join(bad), file=sys.stderr)
        return 1
    for _, path, catalog in load():
        for (key, said_in_english), unit in new.items():
            if key in catalog["strings"] and english(path, key, catalog["strings"][key]) == said_in_english:
                catalog["strings"][key].setdefault("localizations", {})[language] = unit
        save(path, catalog)
    print(f"{language}: {len(new)} sentences. Now: Scripts/strings.py add {language} (a new language), Tests/checks/localization/run.sh")
    return 0


def add(language):
    plist, project = os.path.join(root, "Packaging/Info.plist"), os.path.join(root, "iOSClient/Sill.xcodeproj/project.pbxproj")
    for path, inside, line in ((plist, r"<key>CFBundleLocalizations</key>\s*<array>(.*?)\t</array>", f"\t\t<string>{language}</string>\n"),
                               (project, r"knownRegions = \((.*?)\t\t\t\);", f'\t\t\t\t{language if language.isalnum() else chr(34) + language + chr(34)},\n')):
        with open(path, encoding="utf-8") as f:
            text = f.read()
        found = re.search(inside, text, re.S)
        if line not in found.group(1):
            text = text[:found.end(1)] + line + text[found.end(1):]
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
    print(f"{language} is in Packaging/Info.plist and the iOS project")
    return 0


if __name__ == "__main__":
    words = sys.argv[1:]
    if len(words) == 2 and words[0] in ("missing", "export", "add"):
        sys.exit({"missing": missing, "export": export, "add": add}[words[0]](words[1]))
    if len(words) == 3 and words[0] == "import":
        sys.exit(take(words[1], words[2]))
    print(__doc__.strip(), file=sys.stderr)
    sys.exit(2)
