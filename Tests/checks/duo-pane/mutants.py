"""Mutants of DuoPane.swift (iOSClient, 2026-12-22): each changes it in one place and must make the check (main.swift,
compiled with DuoPosture.swift and PhonePortraitLayout.swift as they are) fail. usage: mutants.py [NAME-PREFIX ...]"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "duo-pane")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/DuoPane.swift")
WITH = [os.path.join(ROOT, "iOSClient/DuoPosture.swift"), os.path.join(ROOT, "iOSClient/PhonePortraitLayout.swift")]
orig = open(SRC).read()
MUTANTS = [
    # Whose shape the pane takes.
    ("P1 the Virtual Desktop's own shape (as it was)", "return virtual && matchesDevice != false", "return false"),
    ("P2 a Mac that does not say: its own shape", "return virtual && matchesDevice != false", "return virtual && matchesDevice == true"),
    ("P3 a size chosen on the Mac fitted all the same", "return virtual && matchesDevice != false", "return virtual"),
    ("P4 every desktop fitted", "return virtual && matchesDevice != false", "return matchesDevice != false"),
    ("P5 a window with Aa keeps its own shape", "return scaled || onVirtualDisplay", "return onVirtualDisplay"),
    ("P6 a window on Sill's display keeps its own shape", "return scaled || onVirtualDisplay", "return scaled"),
    ("P7 Aa and the display both", "return scaled || onVirtualDisplay", "return scaled && onVirtualDisplay"),
    ("P8 nothing counts as fitted", "case .nothing: return false", "case .nothing: return true"),
    # The flat pad.
    ("T1 every pad flat", "static let flatPad: CGFloat = 2.5", "static let flatPad: CGFloat = 1.5"),
    ("T2 the pad below the fold flat too", "static let flatPad: CGFloat = 2.5", "static let flatPad: CGFloat = 2.3"),
    ("T3 no pad flat", "static let flatPad: CGFloat = 2.5", "static let flatPad: CGFloat = 3.5"),
    ("T4 exactly two and a half times flat", "pad.width > pad.height * flatPad else", "pad.width >= pad.height * flatPad else"),
    ("T5 an iPad's pad too", "guard fold != .inferred, pad.width > 0", "guard pad.width > 0"),
    ("T6 the span across the picture's shape", "return pad.width * video.height / video.width\n    }\n\n    // MARK: The software", "return pad.width * video.width / video.height\n    }\n\n    // MARK: The software"),
    ("T7 the span from the pad's height", "return pad.width * video.height / video.width\n    }\n\n    // MARK: The software", "return pad.height * video.height / video.width\n    }\n\n    // MARK: The software"),
    ("T8 a pad of no height", "pad.width > 0, pad.height > 0, video.width > 0", "pad.width > 0, video.width > 0"),
    ("T9 a picture of no height", "video.width > 0, video.height > 0,\n", "video.width > 0,\n"),
    # The keyboard UIKit reports here.
    ("K1 the other way's keyboard counts", "abs(frame.width - size.width) <= 1, abs(frame.maxY - size.height) <= 1 else", "abs(frame.maxY - size.height) <= 1 || frame.width > size.width else"),
    ("K2 a keyboard off the foot counts", "abs(frame.width - size.width) <= 1, abs(frame.maxY - size.height) <= 1 else", "abs(frame.width - size.width) <= 1 else"),
    ("K3 exactly this wide", "abs(frame.width - size.width) <= 1, abs", "abs(frame.width - size.width) <= 0.5, abs"),
    ("K4 a keyboard of no height counts", "guard let frame, frame.height > 0, abs", "guard let frame, abs"),
    ("K5 the bottom for the top", "        return frame.minY\n", "        return frame.maxY\n"),
    # The page.
    ("K6 no page open flat (the flat rule alone)", "return abs(reportedTop - band.minY) <= 1", "return false"),
    ("K7 the page to the point", "return abs(reportedTop - band.minY) <= 1", "return abs(reportedTop - band.minY) <= 0.25"),
    ("K8 the page from the fold's foot", "return abs(reportedTop - band.minY) <= 1", "return abs(reportedTop - band.maxY) <= 1"),
    ("K9 any keyboard is the page", "return abs(reportedTop - band.minY) <= 1", "return true"),
    ("K10 the page in the laptop pose too", "guard case .known(nil) = fold, let band, band.width > band.height, let reportedTop", "guard fold != .inferred, let band, band.width > band.height, let reportedTop"),
    ("K11 a fold down the screen has one", "let band, band.width > band.height, let reportedTop", "let band, let reportedTop"),
    # What the last keyboard open flat was.
    ("K12 the page teaches a height", "top < size.height,\n              !reportsLaptopPage(top, fold: fold, band: band) else", "top < size.height else"),
    ("K13 the laptop pose's teach one", "guard case .known(nil) = fold, size.height > size.width, let top", "guard fold != .inferred, size.height > size.width, let top"),
    ("K14 one sideways teaches it", "guard case .known(nil) = fold, size.height > size.width, let top", "guard case .known(nil) = fold, let top"),
    ("K15 the top for the height", "        return size.height - top\n    }\n\n    /// What `glass`", "        return top\n    }\n\n    /// What `glass`"),
    # The glass.
    ("K16 his keyboard another height", "static let flatKeyboard: CGFloat = 327", "static let flatKeyboard: CGFloat = 396"),
    ("K17 the page counts as the laptop pose (as it was)", "        guard reportsLaptopPage(top, fold: fold, band: band) else {\n            return DuoPosture.keyboardGlass(reported: top, read: read, size: size, controlsTop: controlsTop,\n                                            laptop: fold.horizontalBand != nil)",
        "        guard false else {\n            return DuoPosture.keyboardGlass(reported: top, read: read, size: size, controlsTop: controlsTop,\n                                            laptop: fold.horizontalBand != nil || reportsLaptopPage(top, fold: fold, band: band))"),
    ("K18 the page's own top is the glass", "laptop: fold.horizontalBand != nil)\n        }\n", "laptop: fold.horizontalBand != nil)\n        }\n        if read == nil { return DuoPosture.KeyboardGlass(top: top) }\n"),
    ("K19 a reading of the page is one", "controlsTop: 0), !reportsLaptopPage(now, fold: fold, band: band) {", "controlsTop: 0) {"),
    ("K20 no reading open flat", "if let now = DuoPosture.plausibleGlass(read, size: size, controlsTop: 0), !", "if let now = DuoPosture.plausibleGlass(nil, size: size, controlsTop: 0), !"),
    ("K21 a reading over the pane's foot refused", "DuoPosture.plausibleGlass(read, size: size, controlsTop: 0)", "DuoPosture.plausibleGlass(read, size: size, controlsTop: 560)"),
    ("K30 one height for both", "if let known = last[height] { return known }", "if let known = last[height] ?? last[\"\"] { return known }"),
    ("K31 the suggestions without a height", "(last[\"\"] ?? flatKeyboard) + suggestionsBar", "(last[\"\"] ?? flatKeyboard)"),
    ("K32 a password's keyboard as the suggestions'", 'return height == "+bar" ?', 'return height != "" ?'),
    ("K22 the last keyboard forgotten", "(lastFlat ?? flatKeyboard)", "flatKeyboard"),
    ("K23 the other way's reported as it is", "        let top = reportedTop(reported, size: size)\n        guard reports", "        let top = reported?.minY\n        guard reports"),
    ("K24 the laptop pose read flat", "laptop: fold.horizontalBand != nil)", "laptop: false)"),
    # A keyboard iOS gives no place.
    ("U1 no keyboard, as it was (Noah, 2026-12-25)", "        return standIn\n    }", "        return nil\n    }"),
    ("U2 a hide's report counts", "guard !hiding, personsUp, let end", "guard personsUp, let end"),
    ("U3 with nothing drawn too", "guard !hiding, personsUp, let end", "guard !hiding, let end"),
    ("U4 a report with a height replaced", "let end, end.height == 0, end.width > 0,", "let end, end.width > 0,"),
    ("U5 an empty report counts", "end.height == 0, end.width > 0,", "end.height == 0,"),
    ("U6 iOS's own way to say none counts", "              abs(end.width - screen.width) > 1 || abs(end.maxY - screen.height) > 1,\n", ""),
    ("U7 off both the foot and the width alone", "> 1 || abs(end.maxY - screen.height) > 1", "> 1 && abs(end.maxY - screen.height) > 1"),
    ("U8 another screen's stand-in", "              reportedTop(standIn, size: screen) != nil else { return nil }\n        return standIn", "              standIn != nil else { return nil }\n        return standIn"),
    ("U9 the laptop pose's as open flat", "let height = fold.horizontalBand != nil ? size.height - band.minY : lastFlat ?? flatKeyboard", "let height = lastFlat ?? flatKeyboard"),
    ("U10 the page from the fold's foot", "? size.height - band.minY : lastFlat", "? size.height - band.maxY : lastFlat"),
    ("U11 the last keyboard forgotten", ": lastFlat ?? flatKeyboard\n", ": flatKeyboard\n"),
    ("U12 an iPad's too", "guard case .known = fold, size.height > size.width, let band, band.width > band.height else { return nil }\n        let height", "guard size.height > size.width, let band, band.width > band.height else { return nil }\n        let height"),
    ("U13 on its side too", "guard case .known = fold, size.height > size.width, let band, band.width > band.height else { return nil }\n        let height", "guard case .known = fold, let band else { return nil }\n        let height"),
    # The same under a phone's rows.
    ("P1 the cover's not known before one", "        if height == nil, case .known = fold { height = coverKeyboard }\n", ""),
    ("P2 an iPhone's taken for the cover's", "if height == nil, case .known = fold { height", "if height == nil { height"),
    ("P3 the last keyboard there forgotten", "        var height = last\n", "        var height: CGFloat? = nil\n"),
    ("P4 a phone on its side too", "        guard size.height > size.width else { return nil }\n        var height", "        var height"),
    ("P5 as tall as the screen", "guard let height, height < size.height else", "guard let height else"),
    ("P6 a height on its side too", "guard size.height > size.width, let top = reportedTop(frame, size: size) else { return nil }\n        return size.height - top", "guard let top = reportedTop(frame, size: size) else { return nil }\n        return size.height - top"),
    ("P7 a phone's height from any report", "guard size.height > size.width, let top = reportedTop(frame, size: size) else { return nil }\n        return size.height - top", "guard size.height > size.width, let top = frame?.minY else { return nil }\n        return size.height - top"),
    # The toggle's foot.
    ("G1 the toggle at the pane's foot always", "{ min(paneBottom, glass ?? paneBottom) }", "{ paneBottom }"),
    ("G2 the toggle at the glass always", "{ min(paneBottom, glass ?? paneBottom) }", "{ glass ?? paneBottom }"),
    ("G3 the lower of the two", "{ min(paneBottom, glass ?? paneBottom) }", "{ max(paneBottom, glass ?? paneBottom) }"),
]
wanted = [m for m in MUTANTS if not sys.argv[1:] or any(m[0].split()[0] == a for a in sys.argv[1:])]
def build(src, exe):
    return subprocess.run(["swiftc", "-O", src, *WITH, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
# The check must pass on the rule as it is first: a check that fails anyway catches every mutant for nothing.
base = os.path.join(OUT, "unmutated")
c = build(SRC, base)
if c.returncode != 0 or subprocess.run([base], capture_output=True, text=True, timeout=600).returncode != 0:
    print("the check fails on the rule as it is: no mutant can be judged"); print(f"0 of {len(wanted)} mutants caught"); sys.exit(1)
caught = 0
for name, old, new in wanted:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "DuoPane.swift")
    open(src, "w").write(orig.replace(old, new, 1))
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = build(src, exe)
    if c.returncode != 0:
        err = [l for l in c.stderr.splitlines() if "error:" in l]
        print(f"{name}: did not compile: {err[0] if err else ''}"); continue
    r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:160] if failed else ''})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(wanted)} mutants caught")
sys.exit(0 if caught == len(wanted) else 1)
