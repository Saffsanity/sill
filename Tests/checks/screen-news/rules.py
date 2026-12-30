"""What only a chip, a light or the window strip shows is never news to the whole stream screen: reads iOSClient/'s text (main.swift
draws the rest with SwiftUI). Prints `ok` or `FAIL` per rule; exits 1 on any FAIL. usage: rules.py iOSClient"""
import glob
import os
import re
import sys

folder = sys.argv[1]
failed = 0


def rule(ok, what, detail=""):
    global failed
    failed += not ok
    print(f"ok   {what}" if ok else f"FAIL {what}: {detail}")


def code(text):
    text = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)
    return "\n".join(re.sub(r"(^|[^:\"])//.*$", r"\1", line) for line in text.split("\n"))


files = {os.path.basename(p): code(open(p, encoding="utf-8").read()) for p in sorted(glob.glob(os.path.join(folder, "*.swift")))}
client, screen = files["StreamClient.swift"], files["StreamScreen.swift"]

for name in ("fileOut", "fileIn", "recording"):
    rule(re.search(rf"@Told var {name}\b", client) and not re.search(rf"@Published[^\n]*var {name}\b", client),
         f"{name}: the client publishes only what the screen goes by", f"StreamClient.{name} is @Told (ScreenNews.swift)")
rule(re.search(r"let windowPictures = News<", client) and not re.search(r"@Published[^\n]*var thumbnails\b", client),
     "a window's new picture is the strip's news", "StreamClient.thumbnails is windowPictures', a News")
rule("@State private var statsSampler = StatsSampler()" in screen and not re.search(r"@(StateObject|ObservedObject)[^\n]*StatsSampler", screen),
     "Stats for Nerds' second is the overlay's news", "StreamScreen holds the sampler with @State: watched, each second makes the whole screen again")

# What reads them from the client itself, where a change makes nothing again.
OWN = {"MockCatalog.swift", "SettingsPager.swift"} | {f for f in files if f.startswith("StreamClient")}
SHAPE = [
    ("a transfer's progress", r"client\.(?:fileOut|fileIn)\b", r"holdsMoves\(client\.\w+\)|DeviceFilesCopy\.chip\(out: client\.fileOut, incoming: client\.fileIn\)|client\.\w+ = nil|client\.\w+\?\.(?:serial|isOver|phase)\b"),
    ("a recording's clock", r"client\.recording\b", r"client\.recording\.(?:phase|lit)\b"),
    ("a window's picture", r"client\.thumbnails\b", r"(?!)"),
]
for what, read, allowed in SHAPE:
    stray = [f"{f}:{n}" for f, text in files.items() if f not in OWN for n, line in enumerate(text.split("\n"), 1)
             if re.search(read, re.sub(allowed, "", line))]
    rule(not stray, f"no view reads {what} but in a Follows", ", ".join(stray) + ": drawn once and never again; use Follows(client.$…)")
sys.exit(1 if failed else 0)
