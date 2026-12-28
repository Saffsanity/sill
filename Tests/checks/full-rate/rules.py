"""No animation of Sill's on the iPhone and iPad can be added that does not run at the screen's full rate (Noah, 2026-12-23;
docs/full-rate-plan.md, "Adding one"): reads iOSClient/'s text. The usual one, a `withAnimation` or an `.animation(_:value:)`
with a curve FullRateAnimation.swift declares, needs nothing. Anything else fails here and says what it needs. Prints `ok` or
`FAIL` per rule and what it counted; exits 1 on any FAIL. usage: rules.py iOSClient"""
import glob
import os
import re
import sys

folder = sys.argv[1]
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
    """The text without its comments (strings that hold `//`, an address, keep it)."""
    text = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)
    return "\n".join(re.sub(r"(^|[^:\"])//.*$", r"\1", line) for line in text.split("\n"))


files = {os.path.basename(p): code(open(p, encoding="utf-8").read()) for p in sorted(glob.glob(os.path.join(folder, "*.swift")))}
OURS = "FullRateAnimation.swift"
# A test build's own page (Trials, DEBUG alone): one sheet and nothing in it that moves, so nothing below counts it.
trials = files.pop("TrialsPage.swift", "")
rule(len(re.findall(r"\.(?:sheet|popover|fullScreenCover)\(", trials)) <= 1
     and not re.search(r"withAnimation|\.animation\(|\.transition\(|phaseAnimator|eyframeAnimator|TimelineView|CADisplayLink|\bCA[A-Z]\w*Animation|UIHosting|animated: true", trials),
     "the Trials page of a test build animates nothing", "TrialsPage.swift: take the animation out")


def found(pattern, skip=()):
    """Where `pattern` stands: file name to the lines."""
    out = {}
    for name, text in files.items():
        if name in skip:
            continue
        lines = [text.count("\n", 0, m.start()) + 1 for m in re.finditer(pattern, text)]
        if lines:
            out[name] = lines
    return out


def said(places):
    return ", ".join(f"{n}:{'/'.join(map(str, l))}" for n, l in places.items())


def total(places):
    return sum(len(l) for l in places.values())


def only(pattern, allowed, what, needs):
    """`pattern` stands in the files `allowed` names, as often as it says there, and nowhere else."""
    places = found(pattern)
    bad = {n: l for n, l in places.items() if len(l) != allowed.get(n, 0)}
    gone = [n for n, k in allowed.items() if n not in places]
    rule(not bad and not gone, f"{what} ({total(places)})", f"{said(bad)}{'; no longer in ' + ', '.join(gone) if gone else ''}: {needs}")


rule(len(files) > 90 and OURS in files, f"iOSClient's {len(files)} files read", folder)

# 1. SwiftUI's animations: every curve is one declared, and so watched, in FullRateAnimation.swift.
declared = {"linear", "easeIn", "easeOut", "easeInOut", "spring", "snappy", "settling"}
for name in sorted(declared):
    body = re.search(rf"static func {name}\(duration: TimeInterval[^\n]*-> Animation \{{(.*?)\}}\n", files.get(OURS, ""), re.S)
    rule(body and body.group(1).strip().endswith(".watched"), f".{name}(duration:) is declared and watched",
         f"{OURS} must declare it with SwiftUI's own signature and end in .watched")
rule(files.get(OURS, "").count("\nfunc withAnimation<Result>(") == 2 and files.get(OURS, "").count("Moves.begins(animation)") == 2,
     "withAnimation, with a completion and without, is Sill's own", f"{OURS} must declare both")
LEAD = r"(?:(?<=\bAnimation)|(?<![\w)\]!?]))"       # a member of its own: `.easeOut`, `Animation.easeOut`, not `pen.smooth`
others = found(LEAD + r"\.(?:smooth|bouncy|interactiveSpring|interpolatingSpring|timingCurve)\b", skip=(OURS,))
for name, lines in found(LEAD + r"\.(?:" + "|".join(sorted(declared)) + r")\b(?!\(duration:)", skip=(OURS,)).items():
    text = files[name].split("\n")
    lines = [l for l in lines if "CAMediaTimingFunction(name:" not in text[l - 1]]
    if lines:
        others.setdefault(name, []).extend(lines)
rule(not others, "no animation uses a curve of SwiftUI's that is not declared there",
     f"{said(others)}: give the curve its line in {OURS} (and its comparison in Tests/checks/full-rate/main.swift)")
for pattern, what in [(r"SwiftUI(?:Core)?\.withAnimation|SwiftUI(?:Core)?\.Animation\b", "SwiftUI's own withAnimation by its full name"),
                      (r"\bAnimation\(", "an Animation made of a CustomAnimation"),
                      (r"\.animation\(\s*\.default|withAnimation\(\s*\.default|animation = \.default", "SwiftUI's default curve by name"),
                      (r"\.keyframeAnimator\(|\bKeyframeAnimator\(", "a keyframe animator, whose frames nothing hears of")]:
    places = found(pattern, skip=(OURS,))
    rule(not places, f"nowhere {what}", f"{said(places)}: use a declared curve, or tell Moves.moved() at each frame")

# 2. Each SwiftUI graph has its clock kept fast: the window's, and any other's that animates.
rule(re.search(r"ContentView\(\)(?:\s*\.\w+\(\))*\s*\.runsAtFullRate\(\)", files.get("SillApp.swift", "")), "the window's whole content runs at the full rate",
     "SillApp.swift: ContentView() … .runsAtFullRate()")
only(r"\.(?:sheet|popover|fullScreenCover)\(|\bUIHosting(?:Controller|Configuration)\b", {"FilesOverStream.swift": 1, "HostSettingsPanel.swift": 3,
     "KeyRowEditor.swift": 2, "KeyRowOwn.swift": 1, "OwnFieldKeyboard.swift": 1, "TouchPadPane.swift": 1},
     "the sheets and hosting controllers are the ones known, nothing of Sill's animated in them but the trackpad's glass",
     "round what it shows with .runsAtFullRate() if anything in it is animated, then count it here")
# The folder a file arrived in (Open): the sheet holds iOS's own file browser, and nothing of Sill's is animated in it.
rule(not re.search(r"withAnimation|\.animation\(|phaseAnimator", files.get("FilesOverStream.swift", "")), "the folder's sheet animates nothing of Sill's",
     "FilesOverStream.swift: .runsAtFullRate() round what its sheet shows")
# The key row's editor: a key's choices are a popover, setting a key up is a sheet, and Copy Text is a sheet of the row's. Nothing
# of Sill's is animated in the three (the wait in Copy Text is iOS's own spinner), so none needs a clock of its own.
editor = files.get("KeyRowEditor.swift", "")
aside = editor[editor.find("private struct KeyChoices"):editor.find("private struct ZoneDrop")] + files.get("KeyRowCopyText.swift", "")
rule("private struct KeyRowSetUp" in aside and "struct KeyRowCopyText" in aside and not re.search(r"withAnimation|\.animation\(|phaseAnimator|\.transition\(", aside),
     "the key row's choices, its set-up sheet and Copy Text animate nothing of Sill's",
     "KeyRowEditor.swift (KeyChoices, KeyRowSetUp), KeyRowCopyText.swift: .runsAtFullRate() round what the popover or the sheet shows")
rule(not re.search(r"withAnimation|\.animation\(|phaseAnimator", files.get("ThanksPage.swift", "")), "the Thanks sheet animates nothing",
     "ThanksPage.swift: .runsAtFullRate() round its content")
rule(files.get("TipJarPage.swift", "") and not re.search(r"withAnimation|\.animation\(|phaseAnimator|\.transition\(", files["TipJarPage.swift"]), "nor does the Tip Jar's",
     "TipJarPage.swift: .runsAtFullRate() round its content")

# The touch controller's trackpad: a graph of its own, for a pane that comes and goes. Its clock fast for just that long.
pane = files.get("TouchPadPane.swift", "")
rule("FastClock(runs: model.moves > 0)" in pane and "            glass.moves += 1\n            withAnimation(" in pane and "completion: { glass.moves = max(0, glass.moves - 1) }" in pane
     and "if let glass, glass.moves > 0 { glass.moves = 0 }" in pane, "the trackpad's glass comes and goes at the full rate, and its clock rests with it", "TouchPadPane.swift, moves")

# 3. UIKit's own, Core Animation's and display links: each known, and at the full rate by its own hand.
places = found(r"\bUIView\.(?:animate|transition|perform)\b|\bUIViewPropertyAnimator\b|\bUIDynamicAnimator\b|animated:\s*true")
# Laptop Keyboard over a field of Sill's own (OwnFieldKeyboard): its window and an alert's box are UIKit's, and so are the rows it
# scrolls. Two places, each telling Moves.moved() as it begins; the longest is a quarter second, and one word keeps the rate for half.
own = files.get("OwnFieldKeyboard.swift", "")
if len(places.get("OwnFieldKeyboard.swift", [])) == 2 and "        Moves.moved()\n        UIView.animate(withDuration: seconds, animations: change)" in own \
        and "        Moves.moved()\n        rows.setContentOffset(" in own and max(map(float, re.findall(r"\bmove\(([\d.]+)\)", own)), default=9) <= 0.4 and "OwnFieldKeysView(board: self, typing: keys).runsAtFullRate()" in own:
    places.pop("OwnFieldKeyboard.swift")
rule(not places, "nothing is animated by UIKit's hand", f"{said(places)}: animate it with SwiftUI, or tell Moves.moved() as it moves")
only(r"\bCA(?:Basic|Keyframe|Spring)Animation\(|\bCATransition\(|\bCAAnimationGroup\(|\bCAEmitterLayer\(|\bCAReplicatorLayer\(",
     {"CameraCornerView.swift": 11, "MicrophoneMeterView.swift": 2, "TouchPadPane.swift": 1, "SetupPicture.swift": 2},
     "Core Animation's animations are the camera's styles', the microphone's level's, the trackpad's light and the first-time setup's", "give it preferredFrameRateRange = ScreenPace.range(), then count it here")
corner, meter = files.get("CameraCornerView.swift", ""), files.get("MicrophoneMeterView.swift", "")
rule(len(re.findall(r"\.add\(", corner)) == 2 and "animation.preferredFrameRateRange = Self.range(pace)\n        layer.add(animation, forKey: key)" in corner
     and "next.preferredFrameRateRange = Self.range(now)" in corner, "each of the styles' animations runs at the pace, and changes with it",
     "CameraCornerView.swift: add an animation with run(_:duration:offset:on:_:) alone")
rule("animation.beginTime = epoch" in corner and "ScreenPace.changed" in corner, "a style stays where it is as its pace changes", "CameraCornerView.swift: beginTime = epoch")
rule(meter.count("preferredFrameRateRange = ScreenPace.range()") == 2, "the microphone's level goes along with the screen", "MicrophoneMeterView.swift")
rule("        move.preferredFrameRateRange = ScreenPace.full\n        part.add(move, forKey: key)\n" in pane and len(re.findall(r"\.add\(", pane)) == 1,
     "the trackpad's light at the screen's full rate", "TouchPadPane.swift: animate with run(_:on:from:to:_:_:) alone")
setup = files.get("SetupPicture.swift", "")
rule(len(re.findall(r"\.add\(", setup)) == 2 and setup.count("animation.preferredFrameRateRange = ScreenPace.full\n        layer.add(animation, forKey: key)") == 2
     and "animation.repeatCount = Float(max(1, times))" in setup and "infinity" not in setup and "isRemovedOnCompletion" not in setup,
     "the setup's pictures and lights move at the screen's full rate, and come to an end", "SetupPicture.swift: move(_:_:_:_:) and ease(_:_:from:to:_:) alone")
implicit = {}
for name, text in files.items():
    begun, still = len(re.findall(r"CATransaction\.begin\(\)", text)), len(re.findall(r"CATransaction\.setDisableActions\((?:true|seconds <= 0)\)", text))
    if begun > still:
        implicit[name] = [begun]
rule(not implicit, "every transaction but the level's moves its layers at once", f"{said(implicit)}: setDisableActions(true), or ScreenPace.range()")
# KeyboardTrap.swift's: DEBUG alone and only while Debug Mode is on and a keyboard is up (KeyboardTrapRules.Running, Tests/checks/keyboard-trap);
# it looks and draws nothing, and asks the screen for no rate.
only(r"\bCADisplayLink\(|\.displayLink\(", {"FullRate.swift": 2, "FrameClock.swift": 2, "InputOverlay.swift": 2, "FrameTest.swift": 1, "PictureLook.swift": 1,
                                             "SettingsFavoritesView.swift": 1, "KeyboardTrap.swift": 1},
     "the display links are the full rate's, the picture's, a scroll's coast, a favorite's carried to the page's end, the tests' and the keyboard trap's", "move it with SwiftUI, or tell Moves.moved() and use FullRate's")
only(r"\bTimelineView\(", {"CoverTurningKeeper.swift": 1, "ConnectionTestPage.swift": 1}, "the timelines are a DEBUG view's and the Connection Test's seconds, twice a second", "a timeline draws at its own rhythm: animate with a declared curve")

# 4. What moves that nothing animates says so.
rule("if place != cursorLayer.position { Moves.moved() }" in files.get("HEVCDisplayView.swift", ""), "the pointer says when it moves", "HEVCDisplayView.placeCursor")
full = files.get("FullRate.swift", "")
rule("window.addGestureRecognizer(new)" in full and "if scrolled { Moves.moved() }" in full and "cancelsTouchesInView = false" in full
     and "func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }" in full and not re.search(r"state = \.(?:began|recognized|ended|changed)", full),
     "every finger is heard and none taken, and what it scrolled is followed", "FullRate.swift, TouchWatch")
rule("var ask = FramePace.full(screen: fastest)" in full and "        if !asks { stop() }\n" in full,
     "the screen's fastest is asked for, and at rest there is no link", "FullRate.swift")
rule("        #endif\n        keepFast(draws)\n" in full and "        keepFast(Moves.draws)\n" in full and "        keepFast(false)\n" in full
     and "FastClock(runs: clock.runs, turn: clock.turn)" in full and "if clock.runs != runs { clock.runs = runs }" in full,
     "SwiftUI's own clock is kept fast from a move's first frame to its last, and no longer", "FullRate.swift, keepFast")
rule("Moves.begun = { MainActor.assumeIsolated { FullRate.all.allObjects.forEach { if $0.link != nil { $0.keepFast(true) } } } }" in full
     and "        if Thread.isMainThread { begun() }\n" in files.get(OURS, ""), "from the very frame it begins in, a finger's link running already", "FullRate.swift, Moves.begun")
rule("var lost = clockWatch.refreshed(moves: draws && clock.runs, drawn: drawn)" in full and "        if lost, clock.runs { clock.turn += 1 }\n" in full,
     "and started again where SwiftUI fell to half the screen's rate", "FullRate.swift, clockWatch")
ours = files.get(OURS, "")
runner = ours[ours.find("struct FastClock: View {"):ours.find("enum Moves {")]
rule("if runs { Runner().id(turn).transition(.identity) }" in runner and ".padding(.top, there ? FastClock.travel : 0)" in runner and "Color.black" in runner
     and "SwiftUI.withAnimation(FastClock.curve) { there = true }" in runner
     and "let plain = Animation.timingCurve(.linear, duration: seconds).repeatForever(autoreverses: false)\n" in runner
     and "#else\n        return plain\n" in runner and ".watched" not in runner and ".offset(" not in runner, "by a point that goes along in the layout, which is what SwiftUI asks 120 for, itself not watched",
     f"{OURS}, FastClock")
clock = files.get("FrameClock.swift", "")
rule(clock.count("apply()") == 5 and "guard let link else { ScreenPace.runs(self, at: nil); return }" in clock and "ScreenPace.runs(self, at: ask.flatMap { $0.minimum >= FramePace.unasked ? $0 : nil })" in clock,
     "the picture's clock says when the screen runs for it, and at what", "FrameClock.apply at each start, stop, new link and new rate")
rule("let changed = follows.used(at: CACurrentMediaTime())\n" in clock and "        lock.unlock()\n        if changed { apply() }\n" in clock, "a touch asks for the full rate there and then", "FrameClock.used")
rule("let rises = follows.frame(at: t) && hasLink" in clock and "if rises { DispatchQueue.main.async { [weak self] in self?.apply() } }" in clock
     and "let changed = follows.refreshed(at: now), rests = !follows.moves" in clock and "if link.isPaused == runs { link.isPaused = !runs }" in clock,
     "the arriving frames raise it, a refresh lowers it, and at rest the link stands still", "FrameClock")
rule("guard now != fast || (now && full.preferred != before) else { return }" in full and "guard now != pace || hz != paces else { return }" in corner,
     "a style round the camera goes down with the screen, from a finger's 120 to the picture's 80", "ScreenPace.runs, CameraCornerView.paced")

# 5. What leaves takes no touch from the moment it is told to go (Noah, 2026-12-24: "touch takes a second to start working when
# switching panels"): SwiftUI keeps it, touches and all, until its animation is wholly over.
GOES = "end it in .lettingGo (SettingsPager.swift), or count it here if nothing in it can be touched"
only(r"\.transition\((?![^\n]*\.lettingGo\))(?!(?:turning|settingsTransition)\(|chromeTransition\))",
     {"CameraCornerView.swift": 2, OURS: 1, "KeyRowEditor.swift": 3, "StreamScreen.swift": 1}, "what leaves lets go of the touches, but words and what takes none", GOES)
# The key row editor's three: its hint (the key that lifts, and the card under it) and its line of words lie over the page and
# take no touch at any time, so there is none to let go of.
rule(len(re.findall(r"\.allowsHitTesting\(false\)\s*(?:\.accessibilityHidden\(true\)\s*)?\.transition\(\.opacity\)", editor)) == 2
     and editor.count("HintView(entry:") == 1, "the key row editor's hint and its words take no touch, coming or going", f"KeyRowEditor.swift: {GOES}")
pager, stream = files.get("SettingsPager.swift", ""), files.get("StreamScreen.swift", "")
rule("var lettingGo: AnyTransition { combined(with: .modifier(active: TakesTouches(on: false), identity: TakesTouches(on: true))) }" in pager
     and "{ content.allowsHitTesting(on) }" in pager, "letting go is taking no touch while it leaves", "SettingsPager.swift")
rule("if fades { return .opacity.lettingGo }" in pager and "identity: Standing(x: 0))).lettingGo\n" in pager, "a menu's page gone back from, too", f"SettingsPager.turning: {GOES}")
rule("topInset: topInset))).lettingGo\n" in stream, "and Settings closing over the stream", f"StreamScreen.settingsTransition: {GOES}")
rule(".move(edge: .leading).combined(with: .opacity)).lettingGo\n" in stream, "and the bars going into Full Screen", f"StreamScreen.chromeTransition: {GOES}")

# 6. The frames' line at the screen's foot is Debug Mode's, not Stats for Nerds' (Noah, 2026-12-25: "This seems a step above that, more
# like a debug mode"), and Debug Mode is in Debug builds alone: no switch, key or word of it in any other.
def released(text):
    """What a build without DEBUG compiles of `text`: every `#if` that names DEBUG alone taken as false."""
    kept, stack = [], []        # stack: for each open #if, whether its lines are kept now, and whether it is DEBUG's
    for line in text.split("\n"):
        word = line.strip()
        if word.startswith("#if"):
            debug = word in ("#if DEBUG", "#if !DEBUG")
            stack.append([word != "#if DEBUG", debug])
        elif word.startswith("#else") and stack and stack[-1][1]:
            stack[-1][0] = not stack[-1][0]
        elif word.startswith("#endif") and stack:
            stack.pop()
        elif all(on for on, _ in stack):
            kept.append(line)
    return "\n".join(kept)


count, panel = files.get("MoveCount.swift", ""), files.get("HostSettingsPanel.swift", "")
line = count[count.find("struct MoveCountLine: View {"):]
rule("private var shows: Bool { MoveCount.shown || (debugMode && " in line and "@AppStorage(DebugMode.key) private var debugMode = DebugMode.defaultOn" in line
     and "StatsForNerds" not in count, "the frames' line shows with Debug Mode or -SillMoveFrames 1, never with Stats for Nerds", "MoveCount.swift, MoveCountLine")
rule("static let defaultOn = false" in count[count.find("enum DebugMode {"):], "Debug Mode is off unless turned on", "MoveCount.swift, DebugMode")
stats = panel[panel.find("var statsForNerdsRow: some View {"):panel.find("var keepInBackgroundRow: some View {")]
# Its own row there, or since Favorites (branch settings-favorites) the row its getter draws, `one(.statsForNerds)`.
over = max(stats.find("Toggle(isOn: $statsForNerds)"), stats.find("one(.statsForNerds)"))
rule(0 < over < stats.find("Toggle(isOn: $debugMode)") < stats.find("Footnote(text: DebugMode.Copy.footnote)"),
     "its switch is right under Stats for Nerds, its words under it", "HostSettingsPanel.statsForNerdsRow")
places = {n: [0] for n, text in files.items() if re.search(r"debug ?mode", released(text), re.I)}
rule(not places and "statsForNerds" in released(panel), "nothing of Debug Mode in a build that is not a Debug one", f"{', '.join(places)}: inside #if DEBUG alone")

# What there is, for the record.
curves = found(r"\.(?:" + "|".join(sorted(declared)) + r")\(duration:", skip=(OURS,))
counts = [("withAnimation", r"\bwithAnimation(?:\(|\s*\{)"), (".animation(_:value:)", r"\.animation\((?!\s*\.default)[^\n]*"), ("transitions", r"\.transition\("),
          ("phase animators", r"\.phaseAnimator\("), ("scroll views and lists", r"\b(?:ScrollView|List)(?:\(\.|\s*\{)"),
          ("gestures of Sill's", r"\bDragGesture\(|\b(?:UIPan|UIPinch|UILongPress|UIHover)GestureRecognizer\(target")]
print(f"counted: {total(curves)} curves in {len(curves)} files; " + ", ".join(f"{total(found(p, skip=(OURS,)))} {n}" for n, p in counts))
# The choice of a style: a swipe and a tile write it, and once Dots for a Duo that showed them before the start changed (CameraCornerStart),
# read before anything of Sill's is stored.
app, posture = files.get("SillApp.swift", ""), files.get("DuoPostureReader.swift", "")
rule("    private let showedDots = CameraCornerStart.sawDots\n" in app and posture.count("if now != .unknown { CameraCornerStart.settle() }") == 1
     and "if sawDots, defaults.object(forKey: CameraCorner.key) == nil { defaults.set(CameraCorner.Style.dots.rawValue, forKey: CameraCorner.key) }" in corner
     and "guard defaults.object(forKey: CameraCorner.settledKey) == nil else { return }" in corner,
     "a Duo that showed Dots keeps them, settled once, never over a choice", "CameraCornerView.swift, CameraCornerStart; SillApp.swift; DuoPostureReader.swift")
print(f"full-rate rules: {passed} of {passed + failed} hold")
sys.exit(1 if failed else 0)
