"""No sentence of Sill for iPhone and iPad says iOS or iPhone on an iPad, or iPad on an iPhone. Reads the source and, where
there are String Catalogs, their translations; builds nothing. Prints `ok` or `FAIL` per rule.
usage: check.py ROOT"""
import glob
import json
import os
import plistlib
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from swift_strings import literals  # noqa: E402

root = os.path.abspath(sys.argv[1])
here = os.path.dirname(os.path.abspath(__file__))
failed = 0


def rule(bad, what, advice):
    global failed
    print(f"ok   {what}" if not bad else f"FAIL {what}: {len(bad)} ({advice})")
    failed += bool(bad)
    for line in sorted(set(bad)):
        print(f"       {line}")


def read(path):
    with open(os.path.join(root, path), encoding="utf-8") as f:
        return f.read()


# The words of one kind of device. ASCII bounds, so that a Japanese or Chinese letter beside one hides nothing.
WORD = re.compile(r"(?<![A-Za-z0-9])(iPadOS|iOS|iPhone|iPad)(?=s?(?![A-Za-z0-9]))")
# Both kinds named together are for either: "iPhone or iPad", "iPhones and iPads".
BOTH = re.compile(r"iPhones? (?:or|and) iPads?|iPads? (?:or|and) iPhones?")
SAYS = {"iPhone": {"iPhone", "iOS"}, "iPad": {"iPad", "iPadOS"}}


def words(text):
    return set(WORD.findall(BOTH.sub("", text)))


# A line of a log or the console is no sentence for people, nor is a `comment:` for translators.
LOG = re.compile(r"(^|\.)(print|say|log\w*|hwkey|event|endBackgroundGrace)$")
# What decides between the two kinds, on the literal's own line, before it.
PICKS = re.compile(r'(?P<iPad>\biPad\b"?|\.pad\b)|(?P<iPhone>\biPhone\b"?|\.phone\b|\bphoneArrangement\b)')


def picked(before):
    """The kind of device a literal is said on, where the code up to it chooses by the kind: `device == "iPad" ? "…" : "…"`,
    `if device == "iPad" { text += "…"`. "compared" for the word a kind is compared with; None: said on both."""
    if re.search(r'([=!]=\s*|hasPrefix\()"$', before):
        return "compared"
    by = PICKS.search(before)
    if not by or not re.search(r"[?{]", before[by.end():]) or "!=" in before[:by.end()]:
        return None
    after = before[by.end():].replace("localized:", "")
    other = {"iPad": "iPhone", "iPhone": "iPad"}
    return other[by.lastgroup] if re.search(r"\?.*:[^:]*$", after) else by.lastgroup


# 1. every sentence with such a word is chosen by the kind of device, or stands in said.txt with why it is not
listed = {}
for number, line in enumerate(open(os.path.join(here, "said.txt"), encoding="utf-8"), 1):
    if line.strip() and not line.startswith("#"):
        path, text, why = line.rstrip("\n").split("\t")
        assert why.strip(), f"said.txt:{number} says no why"
        listed[(path, text)] = False
bad, seen = [], 0
paths = sorted(glob.glob("Sources/StreamProtocol/**/*.swift", root_dir=root, recursive=True) + glob.glob("iOSClient/*.swift", root_dir=root)
               + ["Sources/SillMenuBar/Thanks.swift", "Sources/SillMenuBar/ColorSegments.swift"])      # the iOS project compiles them too
for path in paths:
    source = read(path)
    lines = source.split("\n")
    for l in literals(source):
        said = words(l["text"])
        if not said or l["debug"] or l["label"] == "comment" or any(LOG.search(c) for c in l["calls"]):
            continue
        seen += 1
        line = lines[l["line"] - 1]
        # A choice written over several lines (the question, then `? "…"`, then `: "…"`) is read from where it begins.
        first = l["line"] - 1
        while first and lines[first].lstrip().startswith(("? ", ": ")):
            first -= 1
        asked = "".join(above.strip() + " " for above in lines[first:l["line"] - 1])
        start = re.split("\u25E6|\n", l["text"])[0]
        # Each place on the line where it may stand: a word twice there ("iPad" compared with, then said) is right if one is.
        places = [picked(asked + line[:m.start() + 1]) for m in re.finditer(re.escape('"' + start), line)] or [None]
        if any(p == "compared" or p and said <= SAYS[p] for p in places):
            continue
        entry = next((e for e in ((path, l["text"]), (path, "*")) if e in listed), None)
        if entry:
            listed[entry] = True
        else:
            wrong = next((p for p in places if p), None)
            bad.append(f"{path}:{l['line']} \"{l['text']}\"" + (f" is said on an {wrong}" if wrong else ""))
with open(os.path.join(root, "iOSClient/Info.plist"), "rb") as f:
    prompts = {k: v for k, v in plistlib.load(f).items() if k.endswith("UsageDescription")}
bad += [f"iOSClient/Info.plist {k}: \"{v}\"" for k, v in prompts.items() if words(v)]
rule([] if seen > 20 and len(prompts) >= 5 else [f"{seen} sentences, {len(prompts)} prompts"], "the source is read", "the reader finds too little")
rule(bad, "no sentence of the iPhone and iPad app names one kind of device, or its system, on the other",
     'say \\(device == "iPad" ? "iPadOS" : "iOS"), or "this \\(device)", on one line; or add it to Tests/checks/device-words/said.txt with why')
rule([f"{p}\t{t}" for (p, t), used in listed.items() if not used], "said.txt lists nothing the source no longer says", "remove the line")

# 2. no translation names a kind or a system its English does not (no catalogs yet: nothing to read)


def values(node):
    """Every translated text in a catalog's entry for one language, its plural and device forms too."""
    if isinstance(node, dict):
        for k, v in node.items():
            if k == "value" and isinstance(v, str):
                yield v
            else:
                yield from values(v)


bad = []
for path in ("iOSClient/Localizable.xcstrings", "iOSClient/InfoPlist.xcstrings"):
    if not os.path.exists(os.path.join(root, path)):
        continue
    for key, entry in json.loads(read(path))["strings"].items():
        languages = entry.get("localizations", {})
        english = set(WORD.findall(" ".join([key, *values(languages.get("en", {}))])))
        bad += [f"{path} {language}: \"{v}\"" for language, node in languages.items() for v in values(node) if set(WORD.findall(v)) - english]
rule(bad, "no translation names a device or a system its English does not", "say what the English says: a %@ stays a %@")
sys.exit(1 if failed else 0)
