"""Every switch, choice, stepper, slider and field that Settings draws is one the search and Favorites know (Noah, 2026-12-25: "a
search bar that actually surfaces the toggle"; docs/settings-pane-plan.md, "Favorites"): reads iOSClient/HostSettingsPanel.swift as
text. A row is found by a search and can be a favorite only as a `SettingsMenus.Setting`, drawn by `control(_:)`. A control
written straight into its menu's group, as every row was until 2026-12-25, shows in its menu and nowhere else, and nothing else
says so: this does. What a Debug build alone has (`#if DEBUG`) is no setting of anybody's and is left out. A row that only does
something (a button) is not seen here.

Prints `ok` or `FAIL` per rule; exits 1 on any FAIL. usage: rules.py [HostSettingsPanel.swift]"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PANEL = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", "..", "iOSClient", "HostSettingsPanel.swift")
failed = passed = 0


def rule(ok, what, detail=""):
    global failed, passed
    if ok:
        passed += 1
        print(f"ok   {what}")
    else:
        failed += 1
        print(f"FAIL {what}: {detail}")


def code(text):
    """The text without its comments, line for line (a string that holds `//`, an address, keeps it)."""
    text = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)
    return [re.sub(r"(^|[^:\"])//.*$", r"\1", line) for line in text.split("\n")]


def released(lines):
    """What a build without DEBUG compiles, line for line: the lines of an `#if DEBUG` emptied, an `#else`'s kept."""
    kept, stack = [], []        # for each open #if: whether its lines are kept now, and whether it is DEBUG's
    for line in lines:
        word = line.strip()
        if word.startswith("#if"):
            stack.append([word != "#if DEBUG", word in ("#if DEBUG", "#if !DEBUG")])
            kept.append("")
        elif word.startswith("#else") and stack:
            if stack[-1][1]:
                stack[-1][0] = not stack[-1][0]
            kept.append("")
        elif word.startswith("#endif") and stack:
            stack.pop()
            kept.append("")
        else:
            kept.append(line if all(on for on, _ in stack) else "")
    return kept


lines = released(code(open(PANEL, encoding="utf-8").read()))
TYPE = re.compile(r"^(?:(?:private|fileprivate|final)\s+)*(?:struct|class|enum|extension)\s+(\w+)")
MEMBER = re.compile(r"^    (?:@\w+(?:\([^)]*\))?\s+)*(?:(?:private|fileprivate|static|nonisolated|mutating)\s+)*(?:var|let|func|struct|enum|class)\s+(\w+)")
CONTROL = re.compile(r"\b(Toggle|Picker|Stepper|Slider|TextField|SecureField|DatePicker|ColorPicker)\(")
ROWS = "HostSettingsPanel"

# Whose each line is: one of the panel's own getters and functions, or another type of the file, whole.
owner, bodies, types, top, member = [], {}, set(), None, None
for line in lines:
    if (m := TYPE.match(line)):
        top, member = m.group(1), None
        types.add(top)
    elif top == ROWS and (m := MEMBER.match(line)):
        member = m.group(1)
    who = member if top == ROWS else top
    owner.append(who)
    if who:
        bodies.setdefault(who, []).append(line)

# What `control(_:)` draws (`AnyView(…)`), and what that makes in turn: a getter or a view it calls by name (`qualityPicker(`,
# `ThumbnailHoldRow(`), or names alone on a line of a builder. Not every word that is also a name here: `let rows = …` in a
# getter is not the panel's `rows(_:)`, which draws every group; and another type's own `title` is not the panel's.
MADE = re.compile(r"(?<![.\w])([A-Za-z_]\w*)\(|^\s*([A-Za-z_]\w*)\s*$", re.M)
drawn = set()
new = [n for n in re.findall(r"AnyView\((\w+)", "\n".join(bodies.get("control", [])))]
while new:
    name = new.pop()
    if name in drawn or name not in bodies:
        continue
    drawn.add(name)
    new += [n for n in (a or b for a, b in MADE.findall("\n".join(bodies[name]))) if name not in types or n in types]

controls = [(i + 1, m.group(1), owner[i]) for i, line in enumerate(lines) for m in CONTROL.finditer(line)]
rule("control" in bodies and len(controls) >= 60, f"the panel read: {len(controls)} switches, choices, steppers, sliders and fields",
     f"{len(controls)} found in {os.path.basename(PANEL)}, and {'a' if 'control' in bodies else 'no'} control(_:)")
stray = [(n, kind, who) for n, kind, who in controls if who not in drawn]
rule(not stray, "every one of them is a setting's own row, which a search finds and Favorites can hold",
     "; ".join(f"line {n}, a {kind} in `{who}`" for n, kind, who in stray[:6])
     + ": its menu shows it and nothing else knows it. Give it a SettingsMenus.Setting (its name is for good), a getter of its own"
     + " named …Control, and its case in control(_:), title, state, notes and choices; the group then draws it with one(_:)")
getters = sorted(n for n in bodies if n.endswith("Control"))
idle = [n for n in getters if n not in drawn]
rule(len(getters) >= 60 and not idle, f"every row's getter is drawn by control(_:) ({len(getters)})",
     f"{', '.join(idle) or 'too few getters'}: a getter no setting draws")

# Touch Mode's choices and what it is set to are the connected Mac's (Native Touch only with one that has it): asked without the
# Mac, the row offers it everywhere and says Direct Touch beside a picture that takes touches natively.
panel = "\n".join(lines)
unasked = [w for w in ("TouchMode.allCases", "TouchMode.stored(touchModeRaw)", "TouchMode.footnote(mac: mac, device: device)") if w in panel]
rule(not unasked and "TouchMode.choices(mac: client.hostNativeTouch)" in panel, "Touch Mode's row, its value, its choices and its note are this Mac's",
     f"{', '.join(unasked) or 'no choices(mac:)'}: use touchMode, TouchMode.choices(mac:) and footnote(…, native:)")

print(f"{passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
