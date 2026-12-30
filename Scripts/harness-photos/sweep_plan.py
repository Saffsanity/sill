"""What a sweep photographs and what looks wrong in it: the pure half of sweep.py (no simulator, no git, no picture is
touched here). Checked by Tests/checks/harness-sweep. The files it reads say their own form: sweep.devices, sweep.matrix."""
import fnmatch
import re
import shlex


class Wrong(Exception):
    """A line of a file that cannot be meant; its text says which and why."""


def lines(text, path):
    for n, line in enumerate(text.split("\n"), 1):
        line, _, why = line.partition(" : ") if line.startswith("known ") else (line, "", "")     # why is a sentence, as it is
        try:
            words = shlex.split(line, comments=True) + ([why.strip()] if why.strip() else [])
        except ValueError as e:
            raise Wrong(f"{path}:{n}: {e}")
        if words:
            yield f"{path}:{n}", words


def numbers(word, count, where):
    try:
        got = [float(x) for x in re.split("[x,]", word)]
    except ValueError:
        got = []
    if len(got) != count:
        raise Wrong(f"{where}: {count} numbers wanted, not {word!r}")
    return got


# -------------------------------------------------------------------------------------- the devices

def read_devices(text, simulators, path="sweep.devices"):
    """{KEY: device}, each with its poses in the file's order. `simulators`: photos.py's --device words."""
    devices = {}
    for where, (kind, *rest) in lines(text, path):
        fields = dict(w.split("=", 1) for w in rest if re.match(r"(on|own|type|runtime|camera|fold|home)=", w))
        plain = [w for w in rest if not re.match(r"(on|own|type|runtime|camera|fold|home)=", w)]
        if kind == "device" and len(plain) == 2:
            key, name = plain
            if key in devices or "." in key:
                raise Wrong(f"{where}: {key}: there twice, or with a dot")
            if fields.get("on") not in simulators:
                raise Wrong(f"{where}: {key}: on= is one of {', '.join(simulators)}")
            if "own" in fields and not (fields["own"].startswith("Sill agents ") and "type" in fields and "runtime" in fields):
                raise Wrong(f"{where}: {key}: own= is a \"Sill agents …\" name, with type= and runtime=")
            devices[key] = {"key": key, "name": name, "on": fields["on"], "own": fields.get("own"), "type": fields.get("type"),
                            "runtime": fields.get("runtime"), "poses": {}}
        elif kind == "pose" and len(plain) >= 2 and plain[0].count(".") == 1:
            key, pose = plain[0].split(".")
            if key not in devices or pose in devices[key]["poses"]:
                raise Wrong(f"{where}: {plain[0]}: no such device yet, or a pose that is there already")
            size, args = numbers(plain[1], 2, where), plain[2:]
            real = args[:1] == ["real"]
            args = args[1:] if real else args
            duo = [a[7:] for a in args if a.startswith("--pose=")]
            args = [a for a in args if not a.startswith("--pose=")]
            if args[:2] != ["-SillLayout", plain[1]]:
                raise Wrong(f"{where}: {plain[0]}: its arguments begin -SillLayout {plain[1]}")
            devices[key]["poses"][pose] = {
                "pose": pose, "size": size, "real": real, "args": args, "duo": duo[0] if duo else None,
                "camera": numbers(fields["camera"], 4, where) if "camera" in fields else None,
                "fold": numbers(fields["fold"], 4, where) if "fold" in fields else None, "home": fields.get("home") == "1"}
        else:
            raise Wrong(f"{where}: neither a device nor a pose")
    if not devices or any(not d["poses"] for d in devices.values()):
        raise Wrong(f"{path}: no devices, or one without a pose")
    return devices


# --------------------------------------------------------------------------------------- the matrix

RULES = ("not there", "empty", "cut", "off the edge", "under the camera", "under the home bar", "in the fold", "overlap", "small", "English")


def read_matrix(text, path="sweep.matrix"):
    m = {"screens": {}, "sets": {}, "texts": {}, "languages": {}, "sweeps": {}, "known": []}
    for where, (kind, *rest) in lines(text, path):
        if kind == "screen" and len(rest) > 1:
            name, *rest = rest
            s = {"tags": [], "on": ["*"], "wait": 0.0, "needs": [], "moves": False, "args": []}
            for w in rest:
                if w.startswith("@"):
                    s["tags"].append(w)
                elif w.startswith("on="):
                    s["on"] = w[3:].split(",")
                elif w.startswith("wait="):
                    s["wait"] = numbers(w[5:], 1, where)[0]
                elif w == "moves":
                    s["moves"] = True
                elif w.startswith("needs="):
                    s["needs"].append(w[6:])
                else:
                    s["args"].append(w)
            if "-SillLayout" in s["args"] or "-SillHinge" in s["args"]:
                raise Wrong(f"{where}: {name}: the device and its pose are sweep.devices', not a screen's")
            into, value = m["screens"], s
        elif kind == "set" and len(rest) > 1:
            name, *value = rest
            into = m["sets"]
        elif kind == "text" and len(rest) == 2:
            (name, value), into = rest, m["texts"]
        elif kind == "language" and len(rest) == 2:
            (name, value), into = rest, m["languages"]
        elif kind == "sweep" and len(rest) > 1:
            name, fields = rest[0], dict(w.partition("=")[::2] for w in rest[1:])
            if not {"screens", "on"} <= set(fields) <= {"screens", "on", "set", "text", "language"}:
                raise Wrong(f"{where}: a sweep has screens= and on=, and set=, text= or language=")
            m["sweeps"].setdefault(name, []).append({k: v.split(",") for k, v in fields.items()})
            continue
        elif kind == "known" and len(rest) == 4 and rest[0] in RULES:
            m["known"].append(dict(zip(("rule", "photo", "words", "why"), rest)))
            continue
        else:
            raise Wrong(f"{where}: not a line of the matrix")
        if not re.fullmatch(r"[A-Za-z0-9-]+", name):
            raise Wrong(f"{where}: a name is letters, digits and -: {name!r}")
        if any(name in m[k] for k in ("screens", "sets", "texts", "languages")) or name in ("light", "dark"):
            raise Wrong(f"{where}: {name} is there already")
        into[name] = value
    return m


def matches(name, patterns):
    return any(fnmatch.fnmatchcase(name, p) for p in patterns)


def chosen(asked, known, what):
    """The names `asked` for (names, or * for all of them), or Wrong for one that is not there."""
    out = []
    for a in asked:
        got = list(known) if a == "*" else [a] if a in known else None
        if not got:
            raise Wrong(f"{what} {a!r}: there is none")
        out += [g for g in got if g not in out]
    return out


def plan(devices, matrix, sweep, there=lambda word: True, speaks=lambda code: True, made=(), only=()):
    """The photos of a sweep, those of one simulator together and in an order that turns and folds it least, and what was
    left out: {why: [screens]}. `there(word)`: whether the commit has that argument or name; `speaks(code)`: whether it has
    that language; `made`: the names of the simulators that exist; `only`: patterns of photos' names."""
    if sweep not in matrix["sweeps"]:
        raise Wrong(f"no sweep {sweep!r}: {', '.join(matrix['sweeps'])}")
    photos, left = {}, {}
    for line in matrix["sweeps"][sweep]:
        names = []
        for a in line["screens"]:
            found = [n for n, s in matrix["screens"].items() if a in s["tags"]] if a.startswith("@") else chosen([a], matrix["screens"], "screen")
            if not found:
                raise Wrong(f"sweep {sweep}: no screen has {a}")
            names += [n for n in found if n not in names]
        sets = chosen(line["set"], matrix["sets"], "set") if "set" in line else [None]
        texts = chosen(line["text"], matrix["texts"], "text") if "text" in line else [None]
        languages = chosen(line["language"], matrix["languages"], "language") if "language" in line else [None]
        places = [(d, p) for d in devices.values() for p in d["poses"].values() if matches(f"{d['key']}.{p['pose']}", line["on"])]
        if not places:
            raise Wrong(f"sweep {sweep}: no device's pose is {','.join(line['on'])}")
        for name in names:
            screen = matrix["screens"][name]
            for chosen_set in sets:
                args = screen["args"] + (matrix["sets"][chosen_set] if chosen_set else [])
                missing = [w for w in screen["needs"] + [a[1:] for a in args if a.startswith("-Sill")] if not there(w)]
                if missing:
                    left.setdefault(f"this commit has no {missing[0]}", set()).add(name)
                    continue
                for language in languages:
                    if language and not speaks(language):
                        left.setdefault(f"this commit does not speak {language}", set()).add(name)
                        continue
                    for text in texts:
                        for look in ("dark", "light") if any("{look}" in a for a in args) else ("dark",):
                            for device, pose in places:
                                if not matches(f"{device['key']}.{pose['pose']}", screen["on"]):
                                    continue
                                p = photo(name, screen["wait"], args, device, pose, chosen_set, text, language, look, matrix, made)
                                if not only or matches(p["name"], only):
                                    photos[p["name"]] = p
    order = {k: i for i, k in enumerate(devices)}
    poses = [f"{d['key']}.{p}" for d in devices.values() for p in d["poses"]]
    # Per simulator: one look, then the other; the Duo folded once for each pose.
    out = sorted(photos.values(), key=lambda p: (order[p["device"]] if p["own"] else min(order[k] for k in devices if devices[k]["on"] == p["on"]),
                                                 p["on"], p["look"], poses.index(f"{p['device']}.{p['pose']}")))
    return out, {why: sorted(names) for why, names in left.items()}


def photo(name, wait, args, device, pose, chosen_set, text, language, look, matrix, made):
    own = bool(device["own"]) and device["own"] in made
    window = pose["real"] and (own or not device["own"])        # its own size: the window's own screen
    given = ["-SillLayout", "device"] if window else pose["args"]
    given = given + [a.replace("{look}", look) for a in args]
    if text:
        given += ["-UIPreferredContentSizeCategoryName", matrix["texts"][text]]
    if language:
        given += ["-AppleLanguages", f"({language})", "-AppleLocale", matrix["languages"][language]]
    parts = [name, device["key"], pose["pose"], chosen_set, text, language, "light" if look == "light" else None]
    return {"name": ".".join(p for p in parts if p), "screen": name, "device": device["key"], "pose": pose["pose"], "set": chosen_set, "text": text,
            "language": language, "look": look, "args": given, "wait": wait, "moves": matrix["screens"][name]["moves"], "size": pose["size"], "window": window, "duo": pose["duo"],
            "own": own, "on": device["own"] if own else device["on"], "camera": pose["camera"], "fold": pose["fold"], "home": pose["home"]}


# ------------------------------------------------------------------------------------- the geometry

def fit(size, room):
    """How the harness draws a screen on a simulator's (LayoutHarness.Fit): (a quarter turn round, scale)."""
    (w, h), (across, down) = size, room
    if w <= across and h <= down:
        return False, 1.0
    if h <= across and w <= down:
        return True, 1.0
    upright, side = min(across / (w + 2), down / (h + 2)), min(across / (h + 2), down / (w + 2))
    return side > upright, max(0.01, upright, side)


def crop(size, room, pixels):
    """Where the screen is in its photo as it reads, in pixels: x, y, w, h. `pixels`: the photo's as taken, upright."""
    turned, scale = fit(size, room)
    per = pixels[0] / room[0]
    wide, high = (pixels[1], pixels[0]) if turned else (pixels[0], pixels[1])
    w, h = size[0] * scale * per, size[1] * scale * per
    return [round((wide - w) / 2), round((high - h) / 2), round(w), round(h)]


def on_screen(frame, size, room):
    """An element's frame in the window's points, in the drawn screen's own."""
    turned, scale = fit(size, room)
    x, y, w, h = frame
    cx, cy = x + w / 2 - room[0] / 2, y + h / 2 - room[1] / 2
    if turned:      # drawn a quarter turn clockwise: its right is the window's down
        cx, cy, w, h = cy, -cx, h, w
    cx, cy, w, h = cx / scale + size[0] / 2, cy / scale + size[1] / 2, w / scale, h / scale
    return [round(v, 1) for v in (cx - w / 2, cy - h / 2, w, h)]


def ignored(photo, report):
    """What is iOS's own in a photo of the window's own screen, and no change of Sill's: the clock (an iPad's date beside it),
    and the island itself, which a simulator draws one time and not another."""
    if not photo["window"] or not report:
        return []
    x, y, w, h = photo["camera"] or (0, 0, 0, 0)
    return [[0, 0, 0.42 * photo["size"][0] if not w else x - 8, max(20, report["safeArea"][0])]] + ([[x - 2, y - 2, w + 4, h + 4]] if w else [])


def overlap(a, b):
    """How far two frames lie over each other, across and down (0 when they do not)."""
    return (max(0.0, min(a[0] + a[2], b[0] + b[2]) - max(a[0], b[0])), max(0.0, min(a[1] + a[3], b[1] + b[3]) - max(a[1], b[1])))


# ------------------------------------------------------------------------------- what looks wrong
# Each finding: the rule, what it is about, where (points of the screen). What each rule takes for a fault that is none is
# in docs/BUILD-AND-RUN.md ("The sweep's rules").

CONTROLS = ("button", "switch", "link", "adjustable")


def flat(text):
    return " ".join(re.sub(r"[^\w…]+", " ", text.replace("...", "…").lower()).split())


def findings(photo, report, words, commonest, strings=None):
    """What looks wrong in one photo. `report`: the app's ScreenReport with its frames made the screen's own, None when it
    wrote none; `words`: the lines read in the picture; `strings`: {English: this language's} for a photo in another one."""
    out = []
    (w, h), seen = photo["size"], set()

    def found(rule, about, frame=None):
        if (rule, about) not in seen:
            seen.add((rule, about))
            out.append({"rule": rule, "about": about, "frame": frame})

    if commonest >= 0.999 or (commonest >= 0.97 and not words):
        found("empty", f"{100 * commonest:.1f} % of the picture is one colour" + ("" if words else ", and no words"))
    if not report:
        return out
    screen, elements = [0, 0, w, h], []
    for e in report["elements"]:
        shown = e.get("shown", e["frame"])      # the part of it that its scroll view lets show
        across, down = overlap(shown, screen)
        if across > 3 and down > 3:
            elements.append(dict(e, shown=[max(0, shown[0]), max(0, shown[1]), across, down]))
    labels = [t for e in elements for t in (e.get("label"), e.get("value")) if t]

    # A line that ends in … where the app's own words for it go on.
    for line in words:
        said = flat(line["text"])
        start, end = said.split("…")[0].strip(), said.split("…")[-1].strip()
        if "…" not in said or len(start) < 4:
            continue
        for label in labels:
            whole = flat(label)
            at = whole.find(start)
            if at >= 0 and "…" not in whole[at:at + len(start) + 2] and len(whole) > at + len(start) and end in whole[at + len(start):]:
                found("cut", f"“{line['text']}” of “{label}”", line["frame"])
                break

    def scrolls(e, axis):
        """Whether it lies in something that scrolls along that axis (0 across, 1 down)."""
        at = e.get("scroll")
        while at is not None:
            around = report["scrolls"][at]
            if around["content"][axis] > around["frame"][2 + axis] + 1:
                return True
            at = around.get("scroll")       # a row that moves sideways in a page that moves down
        return False

    controls = [e for e in elements if e["kind"] in CONTROLS and e.get("label")]
    for e in elements:
        x, y, ew, eh = e["frame"]
        if e.get("label") and (x < -4 or x + ew > w + 4) and not scrolls(e, 0):
            found("off the edge", e["label"], e["frame"])
    # Not the picture's own surface, which everything lies on; nor what moves, which a finger brings out from under anything.
    fixed = [e for e in controls if not scrolls(e, 0) and not scrolls(e, 1) and e["frame"][2] * e["frame"][3] < 0.4 * w * h]
    keeps = [("under the camera", photo.get("camera"), 2), ("in the fold", photo.get("fold"), 6),
             ("under the home bar", [(w - 134) / 2, h - 13, 134, 5] if photo.get("home") else None, 2)]
    for e in fixed:
        for rule, keep, much in keeps:
            lies = overlap(e["shown"], keep) if keep else (0, 0)
            # A bar right across the fold is not in it: a quarter of a control is, either way.
            share = min(lies[0] / e["shown"][2], lies[1] / e["shown"][3])
            if min(lies) > much and (rule != "in the fold" or share > 0.25):
                found(rule, e["label"], e["frame"])
        # Of a row only its words are measured, in a list or not (over eight times as wide as high); a segment is iOS's own size.
        if e.get("scroll") is None and min(e["frame"][2:]) < 43.5 and e["frame"][2] < 8 * e["frame"][3] and not e.get("dimmed") and not e.get("segment"):
            found("small", e["label"], e["frame"])
    for i, a in enumerate(controls):
        for b in controls[i + 1:]:
            # In one list, or both in none: a list runs under the bars over it.
            if (a.get("scroll") != b.get("scroll")) or (a.get("scroll") is None and (a not in fixed or b not in fixed)):
                continue
            across, down = overlap(a["shown"], b["shown"])
            small = min(a["shown"][2] * a["shown"][3], b["shown"][2] * b["shown"][3])
            # One in the other (a row and its button) is how such rows are made; a corner over a corner is not.
            if min(across, down) > 6 and 0.15 * small < across * down < 0.9 * small:
                found("overlap", f"{a['label']} | {b['label']}", a["frame"])
    if strings:
        for label in labels:
            for part in [label] + label.split(", "):
                if strings.get(part, part) != part:
                    found("English", part)
    return out


def known(finding, name, matrix):
    """Why this finding is meant so, or None."""
    for k in matrix["known"]:
        if k["rule"] == finding["rule"] and fnmatch.fnmatchcase(name, k["photo"]) and fnmatch.fnmatchcase(finding["about"], k["words"]):
            return k["why"]
    return None


def table(xcstrings, language):
    """{English: that language's words} of a string catalogue (parsed JSON), whole sentences without placeholders."""
    out = {}
    for key, entry in xcstrings.get("strings", {}).items():
        unit = entry.get("localizations", {}).get(language, {}).get("stringUnit", {})
        if unit.get("value") and "%" not in key and len(key) > 2:
            out[key] = unit["value"]
    return out


# ---------------------------------------------------------------------------------- the whole run

def summary(photos, results, before):
    """The numbers the report opens with. `results`: {name: …}, `before`: {name: baseline entry}."""
    taken = [p["name"] for p in photos if p["name"] in results]
    had = [n for n in taken if n in before]
    old = lambda n: {(f["rule"], f["about"]) for f in before.get(n, {}).get("findings", [])}
    fresh = {n: [f for f in results[n]["findings"] if not f.get("known") and (f["rule"], f["about"]) not in old(n)] for n in taken}
    return {"asked": len(photos), "taken": len(taken), "compared": len(had), "changed": [n for n in had if results[n].get("changedPixels") or results[n].get("otherSize")],
            "new": [n for n in taken if n not in before], "fresh": {n: f for n, f in fresh.items() if f},
            "standing": sum(len([f for f in results[n]["findings"] if not f.get("known")]) for n in taken) - sum(map(len, fresh.values()))}
