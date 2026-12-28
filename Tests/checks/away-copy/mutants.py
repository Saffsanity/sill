"""Mutants of iOSClient/AwayCopy.swift: each must compile and fail the away-copy check (main.swift).
usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "away-copy")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/AwayCopy.swift")
orig = open(SRC).read()
MUTANTS = {
    "AC1 the header line at home too": [("guard let a = away, a.thisConnectionAway else { return nil }\n        if a.awayRunning {", "guard let a = away else { return nil }\n        if a.awayRunning {")],
    "AC2 running and not swapped": [("        if a.awayRunning {\n            return (String(localized: \"Away: ", "        if !a.awayRunning {\n            return (String(localized: \"Away: ")],
    "AC3 the at-home footnote whatever Remote Access says": [("        guard remoteAccessOn else { return nil }\n", "")],
    "AC4 the suggestion before the home quality's callout": [("        if let a = away, a.thisConnectionAway, !a.awayRunning {\n            return Callout(", "        if let a = away, a.thisConnectionAway, !a.awayRunning, link.suggestedBitrate == nil {\n            return Callout(")],
    "AC5 stalled shown": [("        guard let link, link.isBehind else { return nil }", "        guard let link else { return nil }")],
    "AC6 the button drops the resolution": [("let change = HostSettingsChange(bitrate: bitrate, captureScale: link.suggestedCaptureScale)", "let change = HostSettingsChange(bitrate: bitrate)")],
    "AC7 the round-trip callout beside the Mac's own judgement": [("away == nil && remote && slowLink", "remote && slowLink")],
    "AC8 the line offers Settings whenever there is a suggestion": [("        if let button = c.button {\n", "        if link.suggestedBitrate != nil, let button = (c.button ?? Callout.Button(title: \"\", spoken: \"\", change: HostSettingsChange())) as Callout.Button? {\n")],
    "AC9 no linger": [("    static let linger = 2.0", "    static let linger = 0.0")],
    "AC10 announced on every update": [("guard visible, !announced, let t = text else { return nil }", "guard visible, let t = text else { return nil }")],
    "AC11 a flip back does not restart the linger": [("            text = report\n            clearedAt = nil\n", "            text = report\n")],
    "AC12 shown and announced while something is open": [("visible = text != nil && allowed", "visible = text != nil")],
    "AC13 the reason left out of the spoken home line": [(", because a device at home is connected\")", "\")")],
    "AC14 the running footnote names the away quality as home": [("let home = whole(title(a.homeBitrate, a.homeCaptureScale))", "let home = whole(title(a.awayBitrate, a.awayCaptureScale))")],
    "AC16 the footnote's qualities that may wrap": [("let home = whole(title(a.homeBitrate, a.homeCaptureScale))", "let home = title(a.homeBitrate, a.homeCaptureScale)")],
    "AC15 titles that may wrap": [('text.replacingOccurrences(of: " ", with: "\\u{00A0}")', "text")],
    # High Frame Rate Away (#561): 60 fps offered first where this device's own switch made the stream fast.
    "AC18 a lower quality offered although the switch made it fast": [("        if let fps = rateFromSwitch {\n", "        if let fps = rateFromSwitch, link.suggestedBitrate == nil {\n")],
    "AC19 60 fps offered while a device at home is connected": [("        if let a = away, a.thisConnectionAway, !a.awayRunning {\n            return Callout(", "        if let a = away, a.thisConnectionAway, !a.awayRunning, rateFromSwitch == nil {\n            return Callout(")],
    "AC20 the button changes the Mac's Frame Rate": [('spoken: String(localized: "Use 60 frames per second"), change: nil)', 'spoken: String(localized: "Use 60 frames per second"), change: HostSettingsChange(maxFPS: 60))')],
    "AC21 the stream's line names the quality": [("            let what = button.change == nil ? rateFromSwitch.map { String(localized: \"\\($0) fps\") } : nil\n", "            let what: String? = nil\n")],
    "AC22 the stream's line names the rate whatever the button does": [("button.change == nil ? rateFromSwitch.map { String(localized: \"\\($0) fps\") } : nil", "Optional(\"120 fps\")")],
    "AC23 always 120": [("can’t carry \\(whole(String(localized: \"\\(fps) fps\")))", "can’t carry \\(whole(\"120 fps\"))")],
    # One picture that takes long to arrive (docs/steps/2026-12-28-weak-home.md).
    "AC24 the Mac's own report passed over": [("guard let host, pictureLate, host.link?.isBehind != true else", "guard let host, pictureLate else")],
    "AC25 a late picture never said": [("guard let host, pictureLate, host.link?.isBehind != true else", "guard let host, pictureLate, host.link?.isBehind == true else")],
    "AC26 said whether late or not": [("guard let host, pictureLate, host.link?.isBehind != true else", "guard let host, host.link?.isBehind != true else")],
    "AC27 the home quality named while the away one runs": [("bitrate = a.awayRunning ? a.awayBitrate : a.homeBitrate", "bitrate = a.homeBitrate")],
    "AC28 Low offered at Low": [("suggestedBitrate: bitrate > low ? low : retina ? bitrate : nil", "suggestedBitrate: low")],
    "AC29 Retina kept": [("suggestedCaptureScale: retina ? 1 : nil)", "suggestedCaptureScale: nil)")],
    "AC30 late after 1 s": [("    static let after = 3.0", "    static let after = 1.0")],
    "AC31 gone with the picture": [("    static let kept = 10.0", "    static let kept = 0.0")],
    "AC32 any message is a picture": [("beganAt = frame ? now : nil", "beganAt = now")],
    "AC33 every frame late once whole": [("if let b = beganAt, now - b >= Self.after { lateUntil", "if beganAt != nil { lateUntil")],
    "AC34 a whole frame still on its way": [("lateUntil = now + Self.kept }\n        beganAt = nil\n", "lateUntil = now + Self.kept }\n")],
    # The review of 2026-09-27: the linger is for a line on screen only.
    "AC17 a line off screen lingers (Done after the callout's button brings the cleared line up)": [("if now >= since + Self.linger || !allowed {", "if now >= since + Self.linger {")],
}
caught = 0
for name, edits in MUTANTS.items():
    src = orig
    for old, new in edits:
        n = src.count(old)
        if n != 1:
            print(f"{name}: NOT APPLIED (pattern found {n} times)"); src = None; break
        src = src.replace(old, new)
    if src is None: continue
    path = os.path.join(OUT, "AwayCopy.swift")
    open(path, "w").write(src)
    b = subprocess.run(["swiftc", "-O", path, os.path.join(ROOT, "Sources/StreamProtocol/HostSettings.swift"), os.path.join(SP, "main.swift"),
                        "-o", os.path.join(OUT, "mutant")], capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    r = subprocess.run([os.path.join(OUT, "mutant")], capture_output=True, text=True, timeout=120)
    failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    ok = r.returncode != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {failed[:1]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
