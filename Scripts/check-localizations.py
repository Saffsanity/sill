#!/usr/bin/env python3
"""Check Sill's English and Simplified Chinese bundle resources."""

from collections import Counter
from pathlib import Path
import json
import plistlib
import re

ROOT = Path(__file__).resolve().parents[1]
QUOTED = r'"(?:[^"\\]|\\.)*"'
ENTRY = re.compile(rf'(?P<key>{QUOTED}|\w+)\s*=\s*(?P<value>{QUOTED});')
PLACEHOLDER = re.compile(r'%([1-9]\d*)\$@')
LOOKUP = re.compile(rf'NSLocalizedString\(({QUOTED}), comment: ""\)')
SWIFT_UNICODE = re.compile(r'\\u\{([\da-fA-F]+)\}')


def read_table(path):
    table = {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        match = ENTRY.fullmatch(line.strip())
        assert match, f"{path}:{number}: invalid strings entry"
        raw_key, raw_value = match.groups()
        key = json.loads(raw_key) if raw_key.startswith('"') else raw_key
        assert key not in table, f"{path}:{number}: duplicate key {key!r}"
        table[key] = json.loads(raw_value)
    return table


def placeholders(text):
    return Counter(PLACEHOLDER.findall(text.replace("%%", "")))


def check(root, source_root, info_plists):
    root = ROOT / root
    sources = ROOT / source_root
    for table in ("Localizable.strings", "InfoPlist.strings"):
        en, zh = [read_table(root / f"{lang}.lproj" / table) for lang in ("en", "zh-Hans")]
        assert en.keys() == zh.keys(), f"{root.name}/{table}: locale keys differ"
        assert en, f"{root.name}/{table}: table is empty"
        for key, chinese in zh.items():
            assert chinese.strip(), f"{root.name}/{table}: empty translation for {key!r}"
            assert placeholders(en[key]) == placeholders(chinese), f"{root.name}/{table}: placeholder mismatch for {key!r}"
        if table == "Localizable.strings":
            shared = ROOT / "Sources/StreamProtocol"
            shared_sources = (shared / "ClipboardPolicy.swift", shared / "VirtualDesktopWords.swift")
            host = ROOT / "Sources/SillHost"
            host_sources = tuple(host / name for name in (
                "DarkenPolicy.swift", "PrivacyPolicy.swift", "VirtualDesktopBudget.swift", "VirtualDesktopSize.swift",
            )) if source_root == "Sources/SillMenuBar" else ()
            for swift in (*sources.glob("*.swift"), *shared_sources, *host_sources):
                for literal in LOOKUP.findall(swift.read_text(encoding="utf-8")):
                    decoded = SWIFT_UNICODE.sub(lambda m: chr(int(m[1], 16)), literal)
                    key = json.loads(decoded)
                    assert key in en, f"{swift.name}: missing {key!r}"
            assert all(key == value for key, value in en.items()), f"{root.name}: English fallback differs from key"
        else:
            for path in info_plists:
                with (root / path).open("rb") as stream:
                    info = plistlib.load(stream)
                usage = {key: value for key, value in info.items() if key.endswith("UsageDescription")}
                assert en == usage, f"{root.name}/{path}: permission strings differ from the plist"
        print(f"{root.name}/{table}: {len(en)} matching keys")


if __name__ == "__main__":
    check("Packaging", "Sources/SillMenuBar", ["Info.plist"])
    check("iOSClient", "iOSClient", ["Info.plist", "Info-Debug.plist"])
