"""The sweep's rules (README.md). usage: check.py ROOT FOLDER-OF-THE-SCRIPTS SWEEPPIC"""
import contextlib
import glob
import io
import json
import os
import re
import struct
import subprocess
import sys
import tempfile
import zlib

sys.dont_write_bytecode = True
root, scripts, tool = sys.argv[1:4]
baseline = tempfile.TemporaryDirectory()
os.environ["SILL_SWEEP_BASELINE"] = baseline.name
sys.path.insert(0, scripts)
import photos as p          # noqa: E402
import sweep                # noqa: E402
import sweep_plan as s      # noqa: E402
import sweep_report         # noqa: E402

failed = passed = 0


def ok(what, holds, detail=""):
    global failed, passed
    if holds:
        passed += 1
        print(f"ok   {what}")
    else:
        failed += 1
        print(f"FAIL {what}" + (f": {detail}" if detail else ""))


def wrong(act):
    try:
        act()
    except s.Wrong as e:
        return str(e)
    return ""


def text(name):
    return open(os.path.join(scripts, name), encoding="utf-8").read()


# ---- The files it reads: the repository's own.
SIMULATORS = list(p.DEVICES)
devices, matrix = s.read_devices(text("sweep.devices"), SIMULATORS), s.read_matrix(text("sweep.matrix"))
source = "".join(open(f, encoding="utf-8").read() for f in glob.glob(os.path.join(root, "iOSClient/*.swift"))
                 + glob.glob(os.path.join(root, "Sources/**/*.swift"), recursive=True))
unknown = [f"{n}: {a}" for n, x in matrix["screens"].items() if all(re.search(rf"\b{w}\b", source) for w in x["needs"])
           for a in x["args"] if re.match(r"-[A-Za-z]", a) and f'"{a[1:]}"' not in source]
ok("every argument of a screen is the app's, or its line says needs=", not unknown, "; ".join(unknown))
ok("a set's too", not [a for v in matrix["sets"].values() for a in v if a.startswith("-Sill") and f'"{a[1:]}"' not in source])
ok("no argument of a screen dials or sends", not [a for x in matrix["screens"].values() for a in x["args"] if a in p.NETWORK_ARGS])
for name in matrix["sweeps"]:
    ok(f"the sweep {name} can be planned", not wrong(lambda: s.plan(devices, matrix, name)), wrong(lambda: s.plan(devices, matrix, name)))
ok("the quick sweep is quick: under 90 photos on every kind of device",
   len(s.plan(devices, matrix, "quick")[0]) < 90 and {x["on"] for x in s.plan(devices, matrix, "quick")[0]} == {"duo", "iphone", "ipad-mini"})
ok("the full sweep has every screen and every device",
   {x["screen"] for x in s.plan(devices, matrix, "full")[0]} == set(matrix["screens"]) and {x["device"] for x in s.plan(devices, matrix, "full")[0]} == set(devices))
for key, d in devices.items():
    for x in d["poses"].values():
        if d["on"] == "duo":
            ok(f"{key}.{x['pose']}: a pose of the Duo's, at its size", x["duo"] in p.DUO_POSES and "x".join(f"{v:.0f}" for v in x["size"]) in p.DUO_SIZES)
        else:
            args = ["-SillLayout", x["args"][1]]
            ok(f"{key}.{x['pose']}: turned as photos.py turns it", s.fit(x["size"], p.SCREENS[d["on"]])[0] == p.turned(args, d["on"]))

# ---- Lines that cannot be meant.
D = "device a 'A' on=iphone\npose a.up 402x874 real -SillLayout 402x874 home=1 camera=10,0,20,20\npose a.side 874x402 -SillLayout 874x402\n"
OWN = D + "device b 'B' on=iphone own='Sill agents B' type=T runtime=iOS-1\npose b.up 300x600 real -SillLayout 300x600\n"
for what, line, word in [("a pose of no device", "pose z.up 1x1 -SillLayout 1x1", "no such device"), ("a pose twice", "pose a.up 402x874 -SillLayout 402x874", "there already"),
                         ("another size than its layout's", "pose a.half 100x200 -SillLayout 402x874", "begin -SillLayout"),
                         ("a simulator that is not the agents'", "device c 'C' on=mine", "on= is one of"), ("an own simulator of another name", "device c 'C' on=iphone own='Mine' type=T runtime=R", "Sill agents"),
                         ("half a camera", "pose a.half 100x200 -SillLayout 100x200 camera=1,2", "4 numbers"), ("a device with no pose", "device c 'C' on=iphone", "without a pose"), ("another word", "phone a", "neither")]:
    said = wrong(lambda: s.read_devices(D + line, SIMULATORS))
    ok(f"devices: refused: {what}", word in said, said)
M = "screen one @t moves -SillOne 1\nscreen two on=a.up wait=2 -SillTwo {look}\nset more -SillMore 1\ntext big CAT\nlanguage de de_DE\n"
for what, line, word in [("a screen twice", "screen one -SillX 1", "there already"), ("a set of a screen's name", "set one -SillX 1", "there already"), ("a device in a screen", "screen x -SillLayout 1x1", "sweep.devices'"),
                         ("a sweep without on=", "sweep q screens=one", "screens= and on="), ("a rule there is not", "known nothing * * : why", "not a line"), ("a known without its why", "known small * *", "not a line"),
                         ("a name with a dot", "screen a.b -SillX 1", "letters, digits"), ("a quote left open", "screen x '", "No closing"), ("another word", "photo x y", "not a line")]:
    said = wrong(lambda: s.read_matrix(M + line))
    ok(f"matrix: refused: {what}", word in said and "sweep.matrix:6" in said, said)
for what, line, word in [("a screen there is not", "sweep q screens=three on=*", "there is none"), ("a tag nothing has", "sweep q screens=@x on=*", "no screen has"), ("a pose there is not", "sweep q screens=one on=b.*", "no device's pose"),
                         ("a set there is not", "sweep q screens=one on=* set=less", "there is none")]:
    said = wrong(lambda: s.plan(s.read_devices(D, SIMULATORS), s.read_matrix(M + line), "q"))
    ok(f"plan: refused: {what}", word in said, said)

# ---- The plan.
dev, mat = s.read_devices(OWN, SIMULATORS), s.read_matrix(M + "sweep q screens=* on=*\nsweep q screens=one on=a.up set=more text=big language=de\nsweep q screens=@t on=a.up\n")
names = lambda **kw: [x["name"] for x in s.plan(dev, mat, "q", **kw)[0]]
ok("each photo once, light only where the screen has a light look, and only where on= lets it",
   sorted(names()) == sorted(["one.a.up", "one.a.side", "one.b.up", "one.a.up.more.big.de", "two.a.up", "two.a.up.light"]), repr(names()))
by = {x["name"]: x for x in s.plan(dev, mat, "q")[0]}
ok("its arguments: the window's own screen upright on its own simulator, {look}, the size and the language", by["two.a.up.light"]["args"] == ["-SillLayout", "device", "-SillTwo", "light"]
   and by["one.a.up.more.big.de"]["args"][2:] == ["-SillOne", "1", "-SillMore", "1", "-UIPreferredContentSizeCategoryName", "CAT", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
   and by["one.a.side"]["args"][:2] == ["-SillLayout", "874x402"], repr(by["one.a.up.more.big.de"]["args"]))
ok("a device whose simulator is not made is drawn on another", (by["one.b.up"]["on"], by["one.b.up"]["window"], by["one.b.up"]["args"][1]) == ("iphone", False, "300x600"))
own = {x["name"]: x for x in s.plan(dev, mat, "q", made=["Sill agents B"])[0]}["one.b.up"]
ok("the day it is made, on it", (own["on"], own["window"], own["args"][1]) == ("Sill agents B", True, "device"))
photos, left = s.plan(dev, mat, "q", there=lambda w: w != "SillTwo", speaks=lambda c: False)
ok("what the commit lacks is left out, and said", [x["name"] for x in photos if x["screen"] == "two" or x["language"]] == [] and left == {"this commit has no SillTwo": ["two"], "this commit does not speak de": ["one"]}, repr(left))
ok("a screen on which a clock runs says so", by["one.a.up"]["moves"] is True and by["two.a.up"]["moves"] is False)
ok("--only", names(only=["two*", "*.side"]) == ["two.a.up", "one.a.side", "two.a.up.light"], repr(names(only=["two*", "*.side"])))
order = [x["on"] for x in s.plan(devices, matrix, "full")[0]]
ok("one simulator's photos are together", len([1 for a, b in zip(order, order[1:]) if a != b]) == len(set(order)) - 1)
folds = [(x["look"], x["duo"]) for x in s.plan(devices, matrix, "full")[0] if x["on"] == "duo"]
ok("the Duo is folded once for each pose in each look", len([1 for a, b in zip(folds, folds[1:]) if a != b]) == len(set(folds)) - 1)

# ---- The geometry.
ok("a screen that fits is in the middle", s.crop([300, 600], [402, 874], [1206, 2622]) == [153, 411, 900, 1800], repr(s.crop([300, 600], [402, 874], [1206, 2622])))
ok("one on its side is in the photo as it reads", s.crop([874, 402], [402, 874], [1206, 2622]) == [0, 0, 2622, 1206])
x, y, w, h = s.crop([440, 956], [402, 874], [1206, 2622])
ok("a larger one is drawn smaller", w < 1206 and h < 2622 and abs(w / h - 440 / 956) < 0.002 and x > 0)
ok("a frame in the middle of the window", s.on_screen([151, 387, 100, 100], [300, 600], [402, 874]) == [100, 250, 100, 100], repr(s.on_screen([151, 387, 100, 100], [300, 600], [402, 874])))
# A quarter turn clockwise: the drawn screen's top left is the window's top right.
ok("a frame of a turned screen", s.on_screen([392, 0, 10, 30], [874, 402], [402, 874]) == [0, 0, 30, 10], repr(s.on_screen([392, 0, 10, 30], [874, 402], [402, 874])))
back = s.on_screen([0, 0, 402, 874], [440, 956], [402, 874])
ok("a frame of a smaller drawn one", back[2] > 440 and abs(back[0] + back[2] / 2 - 220) < 0.2, repr(back))
left_edge = (402 - 440 * s.fit([440, 956], [402, 874])[1]) / 2
ok("and one at its edge, away from the middle", abs(s.on_screen([left_edge, 100, 20, 20], [440, 956], [402, 874])[0]) < 0.2, repr(s.on_screen([left_edge, 100, 20, 20], [440, 956], [402, 874])))

seen = {"safeArea": [62, 0, 34, 0]}
ok("iOS's own: the clock and the island on a phone's window, the clock and the date on an iPad's, nothing on a drawn screen",
   s.ignored({"window": True, "size": [402, 874], "camera": [138, 14, 126, 37]}, seen) == [[0, 0, 130, 62], [136, 12, 130, 41]]
   and s.ignored({"window": True, "size": [800, 1000], "camera": None}, {"safeArea": [24, 0, 20, 0]}) == [[0, 0, 336, 24]]
   and s.ignored({"window": False, "size": [402, 874], "camera": [138, 14, 126, 37]}, seen) == [])

# ---- What looks wrong: each rule on a screen with the fault and on one that only looks like it.
SCREEN = {"size": [400, 800], "camera": [140, 14, 120, 37], "fold": [0, 380, 400, 40], "home": True}


def rules(*elements, scrolls=(), words=(), commonest=0.5, strings=None, screen=SCREEN):
    """The rules that find something. An element that ends in a number is in that scroll view, and shows what that lets show."""
    made = {"elements": [], "scrolls": [{"frame": f, "content": c} for f, c in scrolls]}
    for e in elements:
        e, around = (e[:-1], e[-1]) if isinstance(e[-1], int) else (e, None)
        one = dict(zip(("kind", "label", "frame", "value"), e))
        if around is not None:
            (x, y, w, h), (u, v, a, b) = one["frame"], scrolls[around][0]
            one.update(scroll=around, shown=[max(x, u), max(y, v), max(0, min(x + w, u + a) - max(x, u)), max(0, min(y + h, v + b) - max(y, v))])
        made["elements"].append(one)
    return [f["rule"] for f in s.findings(screen, made, [{"text": t, "frame": [0, 0, 10, 10]} for t in words], commonest, strings)]


fine = ("button", "Fine", [10, 100, 100, 44])
ok("nothing wrong", rules(fine, words=["Fine"]) == [], repr(rules(fine, words=["Fine"])))
ok("empty: one colour", rules(commonest=1.0) == ["empty"])
ok("empty: nearly one colour and no words", rules(commonest=0.98) == ["empty"] and rules(commonest=0.98, words=["Settings"]) == [])
ok("empty is said without the app's report too", [f["rule"] for f in s.findings(SCREEN, None, [], 1.0)] == ["empty"])
long = ("text", "Connection Test", [10, 200, 100, 20])
ok("cut: the words go on", rules(long, words=["Connection T…"]) == ["cut"] and rules(long, words=["Connection T..."]) == ["cut"])
middle = ("button", "MacBook Air, Direct", [10, 200, 100, 44]), ("button", "MacBook Pro in the Studio (2), Wired", [10, 300, 100, 44])
got = s.findings(SCREEN, {"elements": [dict(zip(("kind", "label", "frame"), e)) for e in middle], "scrolls": []}, [{"text": "MacBook...e Studio (2)", "frame": [0, 0, 10, 10]}], 0.5)
ok("cut in the middle: of the words that end so", [f["about"] for f in got] == ["“MacBook...e Studio (2)” of “MacBook Pro in the Studio (2), Wired”"], repr(got))
ok("cut: not a sentence that ends in …", rules(("button", "Pair This iPad…", [10, 200, 200, 44]), words=["Pair This iPad…"]) == [])
ok("cut: not words that are nobody's (a window's own title in the picture)", rules(long, words=["Untitled docu…"]) == [])
wide = ("text", "Wide", [350, 200, 80, 20])
ok("off the edge", rules(wide) == ["off the edge"])
ok("off the edge: not in a row that moves sideways", rules((*wide, 0), scrolls=[([0, 190, 400, 40], [900, 40])]) == [])
row_in_page = {"elements": [{"kind": "button", "label": "Low", "frame": [150, 756, 60, 44], "shown": [150, 756, 60, 44], "scroll": 1}],
               "scrolls": [{"frame": [0, 100, 400, 700], "content": [400, 2000]}, {"frame": [0, 750, 400, 50], "content": [400, 50], "scroll": 0}]}
ok("a row in a page that moves moves with it", s.findings(SCREEN, row_in_page, [], 0.5) == [], repr(s.findings(SCREEN, row_in_page, [], 0.5)))
ok("off the edge: in a list that only moves down it is", rules((*wide, 0), scrolls=[([0, 100, 400, 600], [400, 1600])]) == ["off the edge"])
ok("what is off the screen altogether is not on it", rules(("button", "Gone", [500, 0, 50, 50])) == [])
under = ("button", "Under", [120, 20, 60, 44])
ok("under the camera", rules(under) == ["under the camera"])
ok("under the camera: not a list that moves under it", rules((*under, 0), scrolls=[([0, 0, 400, 800], [400, 2000])]) == []
   and rules((*under, 0), scrolls=[([0, 0, 400, 800], [400, 700])]) == ["under the camera"])
ok("under the camera: not on a screen without one", rules(under, screen=dict(SCREEN, camera=None)) == [])
ok("under the camera: not words, which nobody taps", rules(("text", "Under", [120, 20, 60, 44])) == [])
ok("in the fold", rules(("button", "Folded", [10, 370, 60, 44])) == ["in the fold"])
ok("in the fold: not a bar that goes across it", rules(("button", "Bar", [0, 200, 400, 60]), screen=dict(SCREEN, fold=[180, 0, 40, 800])) == [])
ok("in the fold: not one that ends at it", rules(("button", "Above", [10, 338, 60, 44])) == [])
ok("under the home bar", rules(("button", "Low", [150, 756, 60, 44])) == ["under the home bar"] and rules(("button", "Low", [10, 756, 60, 44])) == [])
ok("the picture's own surface is no control under anything", rules(("button", "Picture", [0, 0, 400, 700])) == [])
ok("overlap", rules(fine, ("button", "Other", [90, 110, 100, 60])) == ["overlap"])
ok("overlap: not a button in its row, nor two that touch", rules(("button", "Row", [0, 100, 400, 60]), ("button", "In it", [340, 105, 50, 50]), ("button", "Next", [0, 158, 400, 60])) == [])
LIST = [([0, 100, 400, 500], [400, 2000])]
rows = ("button", "Row", [10, 560, 380, 60], 0), ("button", "Next", [10, 600, 380, 60], 0), ("button", "Bar", [10, 590, 380, 50])
ok("overlap: two rows of one list, by what shows of them; never a row and the bar it runs under", rules(rows[0], rows[2], scrolls=LIST) == [] and rules(*rows[:2], scrolls=LIST) == []
   and rules(("button", "Row", [10, 500, 380, 60], 0), ("button", "Next", [10, 530, 380, 60], 0), scrolls=LIST) == ["overlap"], repr(rules(("button", "Row", [10, 500, 380, 60], 0), ("button", "Next", [10, 530, 380, 60], 0), scrolls=LIST)))
ok("what its list has scrolled away is not on the screen", rules(("button", "Gone", [10, 620, 380, 20], 0), scrolls=LIST) == [])
ok("small", rules(("switch", "Low switch", [10, 100, 60, 31])) == ["small"] and rules(("button", "Thin", [10, 100, 30, 60])) == ["small"])
ok("small: not a row of a list, whose words alone are measured", rules(("switch", "Row", [10, 200, 380, 28], 0), scrolls=LIST) == []
   and rules(("button", "Choice", [250, 200, 110, 34], 0), scrolls=[([0, 100, 400, 500], [400, 400])]) == [])
ok("small: nor a row in no list", rules(("button", "Row", [10, 200, 380, 20])) == [])
made = {"elements": [{"kind": "button", "label": "60 fps", "frame": [10, 200, 64, 32], "segment": True}], "scrolls": []}
ok("small: nor iOS's own segments", s.findings(SCREEN, made, [], 0.5) == [])
ok("small: not 44, nor words", rules(("button", "Just", [10, 100, 44, 43.8]), ("text", "Words", [10, 200, 60, 17])) == [])
STRINGS = {"Settings": "Einstellungen", "Mac": "Mac", "On": "Ein"}
ok("English left in German", rules(("header", "Settings", [10, 100, 100, 44]), strings=STRINGS) == ["English"])
ok("English: as a part of a row's words too", rules(("switch", "Ton", [10, 100, 100, 44], "Settings, 3"), strings=STRINGS) == ["English"])
ok("English: not a word that is the same, nor one that is nobody's", rules(("header", "Mac", [10, 100, 100, 44]), ("text", "MacBook Pro", [10, 200, 100, 44]), strings=STRINGS) == [])
catalogue = {"strings": {"Settings": {"localizations": {"de": {"stringUnit": {"value": "Einstellungen"}}}}, "%d files": {"localizations": {"de": {"stringUnit": {"value": "%d Dateien"}}}}, "Only": {}}}
ok("a language's words from the catalogue", s.table(catalogue, "de") == {"Settings": "Einstellungen"} and s.table(catalogue, "fr") == {})
meant = s.read_matrix(M + "known small '*.duo.*' 'F[1-9]*' : the F keys are Apple's size")
found = lambda rule, about: {"rule": rule, "about": about}
ok("known: by the rule, the photo and the words", s.known(found("small", "F1"), "keys.duo.closed", meant) == "the F keys are Apple's size"
   and not any(s.known(f, n, meant) for f, n in [(found("small", "F1"), "keys.iphone.up"), (found("small", "Esc"), "keys.duo.closed"), (found("overlap", "F1"), "keys.duo.closed")]))


# ---- The difference, on pictures drawn here.
def png(path, w, h, colour):
    rows = b"".join(b"\0" + b"".join(bytes(colour(x, y)) for x in range(w)) for y in range(h))
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"sRGB", b"\0") + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def colour_of(path, x, y):
    """One pixel of a picture the tool wrote, through its own reading: the commonest colour is not enough, so a crop of it."""
    r = ask({"photo": path, "small": os.path.join(t, "one.png"), "points": [1, 1], "perPoint": 1, "crop": [x, y, 1, 1]})
    data = open(os.path.join(t, "one.png"), "rb").read()
    at = data.index(b"IDAT")
    raw = zlib.decompress(data[at + 4:at + 4 + struct.unpack(">I", data[at - 4:at])[0]])
    return tuple(raw[1:4]) if "error" not in r else r


def ask(*jobs):
    r = subprocess.run([tool], input="".join(json.dumps(j) + "\n" for j in jobs), capture_output=True, text=True, timeout=60)
    got = [json.loads(l) for l in r.stdout.splitlines()]
    return got[0] if len(jobs) == 1 else got


with tempfile.TemporaryDirectory() as t:
    grey, W, H = (40, 40, 40), 120, 200
    at = lambda name: os.path.join(t, name + ".png")
    inside = lambda x, y, r: r[0] <= x < r[0] + r[2] and r[1] <= y < r[1] + r[3]
    boxed = lambda r, c=(230, 230, 230): lambda x, y: c if inside(x, y, r) else grey
    base = [20, 40, 60, 30]
    png(at("old"), W, H, boxed(base))
    for name, colour in {
            "same": boxed(base), "moved": boxed([21, 41, 60, 30]), "shade": boxed(base, (215, 215, 215)), "colour": boxed(base, (230, 120, 230)), "far": boxed([26, 40, 60, 30]),
            "gone": lambda x, y: grey, "stray": lambda x, y: (255, 0, 0) if (x, y) in ((3, 3), (3, 4), (90, 150)) else boxed(base)(x, y),
            "line": lambda x, y: (230, 230, 230) if y == 150 or inside(x, y, base) else grey, "clock": lambda x, y: (255, 255, 255) if inside(x, y, [2, 2, 30, 12]) else boxed(base)(x, y)}.items():
        png(at(name), W, H, colour)

    def against(name, **more):
        return ask(dict({"photo": at(name), "small": at("small"), "points": [W, H], "perPoint": 1, "before": at("old"), "difference": at("difference")}, **more))

    changed = lambda name, **more: against(name, **more).get("changedPixels")
    ok("the same picture", changed("same") == 0)
    ok("an edge moved by one pixel is no change", changed("moved") == 0, repr(changed("moved")))
    ok("nor a shade within the tolerance", changed("shade") == 0 and changed("shade", tolerance=4) > 1000)
    ok("nor a few stray pixels", changed("stray") == 0, repr(changed("stray")))
    ok("another colour on one channel is", changed("colour") == 1800, repr(against("colour")))
    ok("so is something moved by six", changed("far") > 200)
    ok("something gone, and a thin line come, whichever side has it", changed("gone") == 1800 and changed("line") >= 100, repr((changed("gone"), changed("line"))))
    ok("where it changed", against("gone").get("box") == [20, 40, 60, 30], repr(against("gone")))
    against("gone")
    ok("what changed is red in the difference, the rest dimmed", colour_of(at("difference"), 50, 55) == (255, 40, 40) and colour_of(at("difference"), 100, 180) == (16, 16, 16),
       repr((colour_of(at("difference"), 50, 55), colour_of(at("difference"), 100, 180))))
    ok("under iOS's clock nothing is a change", changed("clock") > 100 and changed("clock", ignore=[[0, 0, 40, 20]]) == 0)
    png(at("larger"), W * 2, H * 2, lambda x, y: grey)
    ok("a picture of another size cannot be compared, and says so", ask({"photo": at("larger"), "small": at("small"), "points": [W * 2, H * 2], "perPoint": 1, "before": at("old")}).get("otherSize") == [W, H])
    # A screen drawn a quarter turn clockwise: its top left, red, is at the photo's top right.
    png(at("side"), 100, 200, lambda x, y: (255, 0, 0) if x >= 80 and y < 20 else (0, 0, 255) if x >= 80 and y >= 180 else grey)
    ask({"photo": at("side"), "small": at("back"), "points": [200, 100], "perPoint": 1, "turned": True})
    ok("a photo of a turned screen reads upright", (colour_of(at("back"), 5, 5), colour_of(at("back"), 195, 5)) == ((255, 0, 0), (0, 0, 255)), repr((colour_of(at("back"), 5, 5), colour_of(at("back"), 195, 5))))
    ok("the share of the commonest colour", ask({"photo": at("gone"), "small": at("small"), "points": [W, H]})["commonest"] == 1 and 0.9 < against("same")["commonest"] < 0.95)
    two = ask({"photo": at("none"), "small": at("small"), "points": [W, H]}, {"photo": at("same"), "small": at("small"), "points": [W, H]})
    ok("a photo that cannot be read is that photo's error, not the next one's", "error" in two[0] and "error" not in two[1], repr(two))

# ---- The report and the baseline.
with tempfile.TemporaryDirectory() as t:
    fault = {"rule": "small", "about": "Esc", "frame": [10, 20, 30, 30]}
    listed = s.plan(dev, mat, "q")[0]
    run = {"sweep": "q", "commit": "0123456789ab", "subject": "a <b>", "repo": t, "when": "now", "photos": listed, "left": {"it has no X": ["two"]}, "devices": dev, "matrix": mat}
    results = {x["name"]: {"name": x["name"], "findings": [], "changedPixels": 0, "pixels": 100} for x in listed if x["name"] != "one.a.side"}
    results["one.a.up"].update(changedPixels=5, findings=[fault, dict(fault, about="Tab"), dict(fault, about="F1", known="why")])
    results["two.a.up"].update(findings=[fault])
    before = {"one.a.up": {"findings": [fault]}, "one.b.up": {"findings": []}, "never": {"findings": []}}
    total = s.summary(listed, results, before)
    ok("the counts: asked, taken, compared, changed, nothing before", (total["asked"], total["taken"], total["compared"], total["changed"], len(total["new"])) == (6, 5, 2, ["one.a.up"], 3), repr(total))
    ok("what is wrong: new, there before, and the known left out", {n: [f["about"] for f in v] for n, v in total["fresh"].items()} == {"one.a.up": ["Tab"], "two.a.up": ["Esc"]} and total["standing"] == 1, repr(total["fresh"]))
    sweep_report.write(run, results, total, t)
    page = open(os.path.join(t, "index.html"), encoding="utf-8").read()
    ok("the page opens with the count, then what changed, then what is wrong, then every screen",
       0 < page.index("1 of 2</b>changed") < page.index("id=changed") < page.index("id=wrong") < page.index("id=screens"))
    ok("every photo taken is in it, once", all(page.count(f'<figure id="{n}"') == 1 for n in results) and 'id="one.a.side"' not in page)
    ok("a changed one: before, now and the difference", all(f'src="{f}/one.a.up.png"' in page for f in ("before", "pictures", "differences")))
    ok("it says what was left out, and a name's own marks are no page", "it has no X: two" in page and "a &lt;b&gt;" in page)
    ok("every rule has its words", set(sweep_report.MEANS) == set(s.RULES))
    os.makedirs(os.path.join(t, "pictures"))
    for n in results:
        open(os.path.join(t, "pictures", f"{n}.png"), "w").write(n)
    json.dump(run, open(os.path.join(t, "run.json"), "w"))
    results["one.b.up"]["error"] = "not read"
    open(os.path.join(t, "results.jsonl"), "w").write(json.dumps(dict(results["one.a.up"], findings=[])) + "\n" + "".join(json.dumps(r) + "\n" for r in results.values()))
    ok("a photo's last result is the one that counts", len(sweep.results_of(t)["one.a.up"]["findings"]) == 3)
    with contextlib.redirect_stdout(io.StringIO()):
        sweep.accept(t, ["two*", "one.b.*"])
    ok("--accept takes those named, never one that failed", sorted(sweep.baseline()) == ["two.a.up", "two.a.up.light"], repr(sorted(sweep.baseline())))
    with contextlib.redirect_stdout(io.StringIO()):
        sweep.accept(t, ["one.a.up"])
    ok("and leaves the others there, with what was found", sorted(sweep.baseline()) == ["one.a.up", "two.a.up", "two.a.up.light"] and sweep.baseline()["two.a.up"]["findings"] == [fault]
       and os.path.exists(os.path.join(baseline.name, "pictures/one.a.up.png")))

# ---- A photo at rest: two in a row the same.
with tempfile.TemporaryDirectory() as t:
    sweep.time.sleep = lambda s: None
    def camera(frames):
        left = iter(frames)
        return lambda path: open(path, "w").write(str(next(left)))
    at = os.path.join(t, "photo")
    ok("a fade is waited for", sweep.settled(camera([1, 2, 3, 3, 4]), at) is True and open(at).read() == "3")
    ok("a screen that always moves is taken as it is, and said so", sweep.settled(camera(range(9)), at) is False and open(at).read() == "5")

# ---- What a sweep leaves in its simulator.
with tempfile.TemporaryDirectory() as t:
    store = "Library/Application Support/PRBPosterExtensionDataStore/61/Extensions/one"
    for path in (f"{store}/SnapshotCache.cachedb/a.png", f"{store}/kept.plist", "Library/Caches/SnapshotCache.cachedb/b"):
        os.makedirs(os.path.dirname(os.path.join(t, path)), exist_ok=True)
        open(os.path.join(t, path), "w").close()
    ok("iOS's cache of wallpapers goes, and nothing beside it", sweep.tidy(t) == 1 and not os.path.exists(os.path.join(t, store, "SnapshotCache.cachedb"))
       and os.path.exists(os.path.join(t, store, "kept.plist")) and os.path.exists(os.path.join(t, "Library/Caches/SnapshotCache.cachedb/b")))

# ---- When it may run.
AC, BATTERY = "Now drawing from 'AC Power'", "Now drawing from 'Battery Power'"
ok("not while a device streams", "streams" in (sweep.in_use("x · 0 clients\ny · 1 client\nz", AC) or "") and "streams" in (sweep.in_use("· 12 clients", AC) or ""))
ok("once it has gone", sweep.in_use("x · 1 client\ny · 0 clients\n", AC) is None and sweep.in_use("", AC) is None)
ok("not on battery", "battery" in (sweep.in_use("", BATTERY) or ""))

print(f"{passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
