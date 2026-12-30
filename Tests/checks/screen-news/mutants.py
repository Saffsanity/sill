"""Mutants of screen-news: the app's text (rules.py reads each) and ScreenNews and Follows (compiled with main.swift by ../module.py).
Each changes one place and must make the check fail. usage: mutants.py ROOT"""
import contextlib, io, os, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import module

ROOT = sys.argv[1]
APP = os.path.join(ROOT, "iOSClient")
TEXT = [
    ("a file's progress published again", "StreamClient.swift", "@Told var fileOut", "@Published var fileOut"),
    ("a file from the Mac's too", "StreamClient.swift", "@Told var fileIn", "@Published var fileIn"),
    ("a recording's clock published again", "StreamClient.swift", "@Told var recording", "@Published var recording"),
    ("each window's picture published again", "StreamClient.swift", "    var thumbnails: [UInt32: UIImage] {", "    @Published var thumbnails: [UInt32: UIImage] = [:]; var other: [UInt32: UIImage] {"),
    ("Stats for Nerds watched by the screen again", "StreamScreen.swift", "@State private var statsSampler", "@StateObject private var statsSampler"),
    ("the light's clock read once", "RecordingLight.swift", "Follows(client.$recording) { light($0) }", "light(client.recording)"),
    ("the chip's percentage read once", "FileChip.swift", "Follows(client.$fileOut) { out in Follows(client.$fileIn) { chip(out: out, incoming: $0) } }", "chip(out: client.fileOut, incoming: client.fileIn)"),
    ("the strip's pictures read once", "StreamScreen.swift", "image: pictures[window.id]", "image: client.thumbnails[window.id]"),
]
N, F = "iOSClient/ScreenNews.swift", "iOSClient/Follows.swift"
CODE = [
    ("the screen told of every change", N, "if !Value.sameOnScreen(news.value, newValue) { owner", "do { owner"),
    ("the screen told of none", N, "if !Value.sameOnScreen(news.value, newValue) { owner", "if false { owner"),
    ("told only of what changes nothing", N, "if !Value.sameOnScreen", "if Value.sameOnScreen"),
    ("the value never set", N, "            news.value = newValue\n", ""),
    ("one that comes taken for none", N, "        default: return false\n", "        default: return true\n"),
    ("a recording's phase not the screen's", N, "{ a.phase == b.phase }", "{ true }"),
    ("a recording's clock the screen's", N, "{ a.phase == b.phase }", "{ a == b }"),
    ("a file's progress the screen's", N, "        a.acked = b.acked\n", ""),
    ("a file from the Mac's too", N, "        a.written = b.written\n", ""),
    ("a transfer's phase not the screen's", N, "        a.acked = b.acked\n", "        a.acked = b.acked\n        a.phase = b.phase\n"),
    ("a chip that never hears", F, "@ObservedObject private var news", "private var news"),
    ("every icon a look of its own", N, "return waiting.isEmpty", "return true"),
    ("no look for the icons", N, "return waiting.isEmpty", "return false"),
    ("the first icon kept, not the larger", N, "defer { waiting[key] = value }", "defer { if waiting[key] == nil { waiting[key] = value } }"),
    ("icons told twice", N, "        defer { waiting = [:] }\n", ""),
]


def text():
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        for name in os.listdir(APP):
            if name.endswith(".swift"):
                os.symlink(os.path.join(APP, name), os.path.join(t, name))
        for name, file, old, new in TEXT:
            source = open(os.path.join(APP, file), encoding="utf-8").read()
            if source.count(old) != 1:
                print(f"NOT APPLIED {name}: pattern found {source.count(old)} times")
                continue
            path = os.path.join(t, file)
            os.remove(path)
            with open(path, "w", encoding="utf-8") as f:
                f.write(source.replace(old, new))
            r = subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True, text=True)
            os.remove(path)
            os.symlink(os.path.join(APP, file), path)
            said = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
            caught += bool(r.returncode == 1 and said)
            print(f"{'caught' if r.returncode == 1 and said else 'MISSED'} {name}{': ' + said[0][:140] if said else ''}", flush=True)
    return caught


def code():
    class Tee(io.StringIO):
        def write(self, s):
            if "mutants caught" not in s: sys.__stdout__.write(s); sys.__stdout__.flush()
            return super().write(s)
    out = Tee()
    with contextlib.redirect_stdout(out):
        module.mutate("screen-news", CODE, ROOT)
    return int(re.search(r"(\d+) of \d+ mutants caught", out.getvalue()).group(1))


caught = text() + code()
print(f"\n{caught} of {len(TEXT) + len(CODE)} mutants caught")
sys.exit(0 if caught == len(TEXT) + len(CODE) else 1)
