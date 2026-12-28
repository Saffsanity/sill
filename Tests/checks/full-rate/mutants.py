"""Mutants of what gives Sill's animations the screen's full rate (docs/full-rate-plan.md). RULES change one file of iOSClient/
as text, and rules.py must refuse it: most are an animation, a layer or a sheet added without it, as someone would write it.
CODE changes a rule or a curve, is compiled with the check as one module (../module.py) and must make it fail.
usage: mutants.py [rules]   with `rules`, the text ones alone (seconds, nothing compiled)"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import module
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
APP = os.path.join(ROOT, "iOSClient")
ACTION = "        withAnimation(.easeOut(duration: 0.2)) { tour = nil }"
RULES = [
    ("a curve of SwiftUI's nobody declared", "StreamScreen.swift", ACTION, ACTION.replace(".easeOut(duration: 0.2)", ".smooth(duration: 0.2)")),
    ("one by its type's name", "StreamScreen.swift", ACTION, ACTION.replace(".easeOut(duration: 0.2)", "Animation.bouncy")),
    ("a declared one's namesake without a length", "StreamScreen.swift", ACTION, ACTION.replace(".easeOut(duration: 0.2)", ".easeOut")),
    ("the older spring", "StreamScreen.swift", ACTION, ACTION.replace(".easeOut(duration: 0.2)", ".spring(response: 0.3)")),
    ("SwiftUI's own withAnimation", "StreamScreen.swift", ACTION, ACTION.replace("withAnimation", "SwiftUI.withAnimation")),
    ("the default curve by name", "UnlockChip.swift", ".animation(.easeOut(duration: 0.2), value: offer)", ".animation(.default, value: offer)"),
    ("a keyframe animator", "UnlockChip.swift", ".animation(.easeOut(duration: 0.2), value: offer)", ".keyframeAnimator(initialValue: 0, trigger: offer) { v, _ in v } keyframes: { _ in LinearKeyframe(1, duration: 1) }"),
    ("an animation by UIKit", "StreamScreen.swift", ACTION, "        UIView.animate(withDuration: 0.2) { tour = nil }"),
    ("rows scrolled by UIKit", "StreamScreen.swift", ACTION, "        rows.setContentOffset(.zero, animated: true)"),
    ("the keys of a field of Sill's own come at iOS's 60", "OwnFieldKeyboard.swift", "        Moves.moved()\n        UIView.animate(", "        UIView.animate("),
    ("the rows above them scrolled at it", "OwnFieldKeyboard.swift", "        Moves.moved()\n        rows.setContentOffset(", "        rows.setContentOffset("),
    ("a move longer than one word lasts", "OwnFieldKeyboard.swift", "move(0.25)", "move(0.6)"),
    ("their caps with no clock", "OwnFieldKeyboard.swift", ".runsAtFullRate())", ")"),
    ("a layer animated at iOS's 60", "UnlockChip.swift", "import SwiftUI\n", "import SwiftUI\nlet pulse = CABasicAnimation(keyPath: \"opacity\")\n"),
    ("a style's animation outside its pace", "CameraCornerView.swift", 'run(turn, duration: CameraCorner.rayTurn, offset: 0, on: wheel, "turn")', 'wheel.add(turn, forKey: "turn")'),
    ("a style's pace never changed", "CameraCornerView.swift", "            next.preferredFrameRateRange = Self.range(now)\n", ""),
    ("a style that starts again as its pace changes", "CameraCornerView.swift", "        animation.beginTime = epoch\n", ""),
    ("the setup's pictures at iOS's 60", "SetupPicture.swift", "        animation.preferredFrameRateRange = ScreenPace.full\n        layer.add(animation, forKey: key)", "        layer.add(animation, forKey: key)"),
    ("the setup's pictures without end", "SetupPicture.swift", "animation.repeatCount = Float(max(1, times))", "animation.repeatCount = .infinity"),
    ("the wave at iOS's 60", "MicrophoneMeterView.swift", "                slide.preferredFrameRateRange = ScreenPace.range()\n", ""),
    ("a layer moved by Core Animation of itself", "TouchPadView.swift", "        CATransaction.setDisableActions(true)\n", ""),
    ("the trackpad's light at iOS's 60", "TouchPadPane.swift", "        move.preferredFrameRateRange = ScreenPace.full\n", ""),
    ("the trackpad's glass at 60", "TouchPadPane.swift", "FastClock(runs: model.moves > 0)", "Color.clear"),
    ("the trackpad's clock never at rest", "TouchPadPane.swift", "        if let glass, glass.moves > 0 { glass.moves = 0 }\n", ""),
    ("a display link of its own", "UnlockChip.swift", "import SwiftUI\n", "import SwiftUI\nlet link = CADisplayLink(target: Ticker(), selector: #selector(Ticker.tick))\n"),
    ("Dots written over a choice", "CameraCornerView.swift", "if sawDots, defaults.object(forKey: CameraCorner.key) == nil {", "if sawDots {"),
    ("the Duo's start read after things are stored", "SillApp.swift", "    private let showedDots = CameraCornerStart.sawDots\n", ""),
    ("an iPhone's start settled as the Duo's", "DuoPostureReader.swift", "if now != .unknown { CameraCornerStart.settle() }", "CameraCornerStart.settle()"),
    ("a timeline", "UnlockChip.swift", "import SwiftUI\n", "import SwiftUI\nlet clock = TimelineView(.animation) { _ in Text(\"\") }\n"),
    ("a sheet nobody looked at", "UnlockChip.swift", ".animation(.easeOut(duration: 0.2), value: offer)", ".animation(.easeOut(duration: 0.2), value: offer).sheet(isPresented: $more) { More() }"),
    ("the window's content outside it", "SillApp.swift", "                .runsAtFullRate()", "                "),
    ("a curve declared and not watched", "FullRateAnimation.swift", "Animation.timingCurve(.easeOut, duration: duration).watched", "Animation.timingCurve(.easeOut, duration: duration)"),
    ("a curve's line gone, SwiftUI's own in its place", "FullRateAnimation.swift", "    static func easeIn(duration: TimeInterval) -> Animation { Animation.timingCurve(.easeIn, duration: duration).watched }\n", ""),
    ("the pointer at the stream's rate", "HEVCDisplayView.swift", "        if place != cursorLayer.position { Moves.moved() }", "        "),
    ("a glide after a finger not followed", "FullRate.swift", "        if scrolled { Moves.moved() }\n", ""),
    ("the watch of the touches in others' way", "FullRate.swift", "func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }", "func canPrevent(_ other: UIGestureRecognizer) -> Bool { true }"),
    ("only the stream's rate asked for", "FullRate.swift", "var ask = FramePace.full(screen: fastest)", "var ask = FramePace.ask(stream: 60, screen: fastest, phone: true)"),
    ("the screen at 120 and SwiftUI still at 60", "FullRate.swift", "        #endif\n        keepFast(draws)\n", "        #endif\n"),
    ("SwiftUI fast only from a move's second frame", "FullRate.swift", "        keepFast(Moves.draws)\n", ""),
    ("SwiftUI's clock never at rest again", "FullRate.swift", "        keepFast(false)\n", ""),
    ("the link never let go", "FullRate.swift", "        if !asks { stop() }\n", ""),
    ("the clock read by nothing", "FullRate.swift", "FastClock(runs: clock.runs, turn: clock.turn)", "FastClock(runs: false, turn: clock.turn)"),
    ("a clock that begins a frame or more after the move", "FullRateAnimation.swift", "        if Thread.isMainThread { begun() }\n", ""),
    ("a lost clock left lost", "FullRate.swift", "        if lost, clock.runs { clock.turn += 1 }\n", ""),
    ("the same lost point again", "FullRateAnimation.swift", "Runner().id(turn).transition", "Runner().transition"),
    ("the watch of the clock deaf to the frames", "FullRate.swift", "drawn: drawn)", "drawn: 0)"),
    ("a clock moved by an effect, for which SwiftUI asks nothing", "FullRateAnimation.swift", ".padding(.top, there ? FastClock.travel : 0)", ".offset(y: there ? FastClock.travel : 0)"),
    ("a clock that keeps itself going", "FullRateAnimation.swift", ".repeatForever(autoreverses: false)\n", ".repeatForever(autoreverses: false).watched\n"),
    ("a page gone back from keeping the touches", "SettingsPager.swift", "identity: Standing(x: 0))).lettingGo", "identity: Standing(x: 0)))"),
    ("and one that fades", "SettingsPager.swift", "if fades { return .opacity.lettingGo }", "if fades { return .opacity }"),
    ("Settings keeping them as it closes", "StreamScreen.swift", "topInset: topInset))).lettingGo", "topInset: topInset)))"),
    ("the bars keeping them into Full Screen", "StreamScreen.swift", ".move(edge: .leading).combined(with: .opacity)).lettingGo", ".move(edge: .leading).combined(with: .opacity))"),
    ("a chip that fades keeping them", "UnlockChip.swift", ".combined(with: .scale(scale: 0.96)).lettingGo)", ".combined(with: .scale(scale: 0.96)))"),
    ("letting go of nothing", "SettingsPager.swift", "TakesTouches(on: false), identity", "TakesTouches(on: true), identity"),
    ("the frames' line with Stats for Nerds again", "MoveCount.swift", "@AppStorage(DebugMode.key) private var debugMode = DebugMode.defaultOn", "@AppStorage(StatsForNerds.key) private var debugMode = StatsForNerds.defaultOn"),
    ("the frames' line in every Debug build", "MoveCount.swift", "MoveCount.shown || (debugMode && ", "MoveCount.shown || (true && "),
    ("Debug Mode on by itself", "MoveCount.swift", "static let defaultOn = false", "static let defaultOn = true"),
    ("Debug Mode's switch in every build", "HostSettingsPanel.swift", "        #if DEBUG\n        // DEBUG ONLY (DebugMode)", "        #if !RELEASE\n        // DEBUG ONLY (DebugMode)"),
    ("Debug Mode's key in every build", "HostSettingsPanel.swift", "    #if DEBUG\n    /// DEBUG ONLY: this device's Debug Mode", "    #if !RELEASE\n    /// DEBUG ONLY: this device's Debug Mode"),
    ("Debug Mode's words in every build", "SettingsMenus.swift", "        case statsForNerds\n", "        case statsForNerds\n        case debugMode\n"),
    ("Debug Mode with no switch", "HostSettingsPanel.swift", "Toggle(isOn: $debugMode)", "Toggle(isOn: $statsForNerds)"),
    ("the key row's set-up sheet animated", "KeyRowEditor.swift", "private struct KeyRowSetUp: View {\n", "private struct KeyRowSetUp: View {\n    func lit() { withAnimation(.snappy(duration: 0.2)) {} }\n"),
    ("the key row editor's hint taking touches as it goes", "KeyRowEditor.swift", "                    .allowsHitTesting(false)\n                    .accessibilityHidden(true)\n                    .transition(.opacity)", "                    .accessibilityHidden(true)\n                    .transition(.opacity)"),
    ("one more sheet in the key row", "KeyRowOwn.swift", ".sheet(isPresented: $copyingText)", ".sheet(isPresented: $copyingText) { EmptyView() }.sheet(isPresented: $copyingText)"),
    ("the style at rest beside a moving picture", "FrameClock.swift", "        ScreenPace.runs(self, at: ask.flatMap { $0.minimum >= FramePace.unasked ? $0 : nil })\n", ""),
    ("a film's 24 for all that moves along", "FrameClock.swift", "ask.flatMap { $0.minimum >= FramePace.unasked ? $0 : nil }", "ask"),
    ("the style left at a finger's 120", "FullRate.swift", "guard now != fast || (now && full.preferred != before) else { return }", "guard now != fast else { return }"),
    ("a touch heard at the next refresh", "FrameClock.swift", "        lock.unlock()\n        if changed { apply() }\n", "        lock.unlock()\n"),
    ("the link never still", "FrameClock.swift", "if link.isPaused == runs { link.isPaused = !runs }", "link.isPaused = false"),
]
P, A, C = "iOSClient/FullRatePolicy.swift", "iOSClient/FullRateAnimation.swift", "iOSClient/CameraCorner.swift"
CODE = [
    ("the screen never at rest again", P, "static let linger = 0.5", "static let linger = 5.0"),
    ("let go between two steps of a flick", P, "static let linger = 0.5", "static let linger = 0.2"),
    ("SwiftUI drawing for nothing long after", P, "static let still = 0.1", "static let still = 0.6"),
    ("a finger at rest let go", P, "{ fingers > 0 || now - max(drawnAt, usedAt) < Self.linger }", "{ now - max(drawnAt, usedAt) < Self.linger }"),
    ("nothing asked for an animation", P, "{ fingers > 0 || now - max(drawnAt, usedAt) < Self.linger }", "{ fingers > 0 || now - usedAt < Self.linger }"),
    ("nothing asked for rows that glide", P, "{ fingers > 0 || now - max(drawnAt, usedAt) < Self.linger }", "{ fingers > 0 || now - drawnAt < Self.linger }"),
    ("fewer fingers than none", P, "fingers = max(0, fingers + change)", "fingers += change"),
    ("a lost clock never seen", P, "static let looks = 12, misses = 5", "static let looks = 12, misses = 8"),
    ("every move's first frames taken for a lost clock", P, "static let looks = 12, misses = 5", "static let looks = 6, misses = 3"),
    ("the clock started again for as long as the move goes", P, "static let most = 2", "static let most = 200"),
    ("started again at each refresh once it was lost", P, "        missed = []\n        again += 1\n", "        again += 1\n"),
    ("the last move's lost frames counted in the next", P, "guard moves else { self = ClockWatch(); return false }", "guard moves else { return false }"),
    ("a clock started again for nothing that moves", P, "guard moves else { self = ClockWatch(); return false }", ""),
    ("a frame taken for none", P, "missed.append(drawn == last)", "missed.append(drawn != last)"),
    ("an older time ending it sooner", P, "{ drawnAt = max(drawnAt, now) }", "{ drawnAt = now }"),
    ("another curve", A, "Animation.timingCurve(.easeOut, duration: duration)", "Animation.timingCurve(.easeIn, duration: duration)"),
    ("another spring", A, "Spring(duration: duration, bounce: bounce)", "Spring(duration: duration, bounce: 0)"),
    ("a settling move not all the way", A, "return way(min(max(part, 0), 1) * turns) / way(turns)", "return way(min(max(part, 0), 1) * turns)"),
    ("one that stops with a jolt", A, "static let turns = 8.0", "static let turns = 4.0"),
    ("one that starts with a jolt", A, "static let turns = 8.0", "static let turns = 30.0"),
    ("one that creeps on after it is there", A, "time < duration ? value", "time < duration * 3 ? value"),
    ("SwiftUI's clock slower than it asks 120 for", A, "static let travel = 4_000.0, seconds = 4.0", "static let travel = 1_000.0, seconds = 4.0"),
    ("another snappy one", A, ".snappy(duration: duration, extraBounce: extraBounce)", ".bouncy(duration: duration, extraBounce: extraBounce)"),
    ("a withAnimation that wakes nothing", A, "    let animation = animation?.watched\n    Moves.begins(animation)\n    return try SwiftUI.withAnimation(animation, body)",
     "    let animation = animation?.watched\n    return try SwiftUI.withAnimation(animation, body)"),
    ("the default curve not watched", A, "    let animation = animation?.watched\n    Moves.begins(animation)\n    return try SwiftUI.withAnimation(animation, body)",
     "    Moves.begins(animation)\n    return try SwiftUI.withAnimation(animation, body)"),
    ("a change with no animation waking it", A, "        guard let animation else { return }\n        #if DEBUG", "        #if DEBUG"),
    ("a frame that says nothing", A, "        Moves.drew()\n        #endif\n        return animation.animate", "        #endif\n        return animation.animate"),
    ("woken at each of a finger's moves", A, "guard !s.asking || now - s.tickedAt > 0.5 else { return false }", ""),
    ("a link that stopped by itself never made again", A, "guard !s.asking || now - s.tickedAt > 0.5 else { return false }", "guard !s.asking else { return false }"),
    ("a style that holds the screen at 120 for good", C, "static let alwaysFull = false", "static let alwaysFull = true"),
    ("a style at its resting rate beside a moving picture", C, "alwaysFull || fast || since < paceHolds ? .full : .rest", "alwaysFull || since < paceHolds ? .full : .rest"),
    ("a style changing its rate at each word typed", C, "static let paceHolds = 1.0", "static let paceHolds = 0.0"),
    ("a style alone at 60", C, "static let rest = (minimum: Float(20), maximum: Float(30), preferred: Float(30))", "static let rest = (minimum: Float(20), maximum: Float(60), preferred: Float(60))"),
    ("a style alone at 15 again", C, "static let rest = (minimum: Float(20), maximum: Float(30), preferred: Float(30))", "static let rest = (minimum: Float(10), maximum: Float(20), preferred: Float(15))"),
]


def rules():
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        for name in os.listdir(APP):
            if name.endswith(".swift"):
                os.symlink(os.path.join(APP, name), os.path.join(t, name))
        for name, file, old, new in RULES:
            text = open(os.path.join(APP, file), encoding="utf-8").read()
            # The first of them: an example of its kind.
            if old not in text:
                print(f"NOT APPLIED {name}: pattern not found in {file}")
                continue
            path = os.path.join(t, file)
            os.remove(path)
            with open(path, "w", encoding="utf-8") as f:
                f.write(text.replace(old, new, 1))
            r = subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True, text=True)
            os.remove(path)
            os.symlink(os.path.join(APP, file), path)
            failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
            hit = r.returncode == 1 and bool(failed)
            caught += hit
            print(f"{'caught' if hit else 'MISSED'} {name}{': ' + failed[0][:140] if failed else ''}", flush=True)
    print(f"text: {caught} of {len(RULES)}")
    return caught


def code():
    """module.mutate, its count added to the text ones' (one last line for run_mutants)."""
    import contextlib, io, re
    class Tee(io.StringIO):
        def write(self, s):
            if "mutants caught" not in s: sys.__stdout__.write(s); sys.__stdout__.flush()
            return super().write(s)
    out = Tee()
    with contextlib.redirect_stdout(out):
        module.mutate("full-rate", CODE, ROOT)
    return int(re.search(r"(\d+) of \d+ mutants caught", out.getvalue()).group(1))


text_only = sys.argv[1:] == ["rules"]
caught, all_of_them = rules(), len(RULES)
if not text_only:
    caught, all_of_them = caught + code(), all_of_them + len(CODE)
print(f"\n{caught} of {all_of_them} mutants caught")
sys.exit(0 if caught == all_of_them else 1)
