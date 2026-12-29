import Foundation
import CoreGraphics

// Sill's own Desktop display: its size and rate by default the device's (VirtualDesktopSize; Noah, 2026-11-18: "should
// default to resolution and refresh of client device, not what we originally proposed"), and the guard for #380
// (DisplayMakeGuard: two runs in a row that ended while making a display, and Sill makes none by itself until Try
// Again). Phase 2b: following the device (VirtualDesktopSize.Follow, followStep, the backing, and InPlace, the probes'
// way of 2026-11-23, driven against TestDisplay, the display as P2b, P2c, P3 and P4 measured it), when the Virtual Desktop exists
// (VirtualDesktopLife, 5,000 random sessions against the plan's invariants) and its windows out and back
// (DesktopWindowLedger, over a stand-in Mac). The main display beside it (MainDisplay; #576 and #535, replayed against
// macOS's side as WindowServer's log shows it). Compiled with Sources/SillHost/VirtualDesktopSize.swift,
// DisplayMakeGuard.swift, VirtualDesktopLife.swift, MainDisplay.swift, DesktopWindowLedger.swift and WindowRestore.swift;
// the guard's Store runs in a folder of its own under .build, never Sill.app's.

var checks = 0
var failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if ok { return }
    failures += 1
    if failures <= 30 { print("FAIL: \(what())") }      // a broken rule fails thousands of random cases: the first say why
}

typealias VDS = VirtualDesktopSize
func size(_ w: Int, _ h: Int) -> VDS.Size { VDS.Size(widthPt: w, heightPt: h, scale: 2) }
func panel(_ w: Double, _ h: Double) -> VDS.Size? { VDS.device(space: CGSize(width: w, height: h)) }
extension VirtualDesktopSize.Size {
    /// The same points at another scale (a turn's pixels at 1x: P2c's 1600×2436 @1×).
    func withScale(_ s: Int) -> VirtualDesktopSize.Size { VirtualDesktopSize.Size(widthPt: widthPt, heightPt: heightPt, scale: s) }
}

// MARK: This device: the plan's table (docs/virtual-desktop-plan.md §4, revised 2026-11-18), held sideways and upright

let table: [(String, Double, Double, Int, Int)] = [
    ("iPad Pro 13-inch (M4)", 1376, 1032, 1376, 1032),
    ("iPad Pro 11-inch (M4)", 1210, 834, 1210, 834),
    ("iPad Pro 12.9-inch", 1366, 1024, 1366, 1024),
    ("iPad Air 11-inch, iPad", 1180, 820, 1180, 820),
    ("iPad mini (A17 Pro), grown evenly to 800", 1133, 744, 1218, 800),
    ("iPhone 15 Pro's room clear of the Dynamic Island", 735, 393, 1496, 800),
    ("iPhone 16 Pro's room", 750, 402, 1493, 800),
    ("iPhone Duo's inner display, flat (the harness's)", 951, 669, 1137, 800),
]
for (name, w, h, ew, eh) in table {
    check(panel(w, h) == size(ew, eh), "\(name) sideways: \(Int(w))×\(Int(h)) → \(ew)×\(eh) (\(String(describing: panel(w, h))))")
    check(panel(h, w) == size(eh, ew), "\(name) upright: \(Int(h))×\(Int(w)) → \(eh)×\(ew) (\(String(describing: panel(h, w))))")
}
// Each side to whole points first (a device's points can be fractions: Stage Manager's windows, the Duo's halves).
check(panel(1133.4, 744.4) == size(1218, 800), "fractions rounded first: 1133.4×744.4 as 1133×744")
check(panel(1209.5, 834.4) == size(1210, 834), "a half point rounds up, less rounds down")
check(panel(800, 800) == size(800, 800) && panel(799.6, 800) == size(800, 800), "exactly 800 a side kept; 799.6 is 800")
check(panel(4096, 1000) == size(4096, 1000), "exactly 4096 kept")
// Larger than the ceiling: both sides shrink by one factor (8192 pixels at 2x, VirtualDisplay's).
check(panel(5000, 3000) == size(4096, 2458), "5000×3000 → 4096×2458 (\(String(describing: panel(5000, 3000))))")
check(panel(3000, 8000) == size(1536, 4096), "3000×8000 upright → 1536×4096")
// Grown then shrunk, and a shape no device has gives way to 800…4096 a side.
check(panel(16384, 1000) == size(4096, 800), "16384×1000 (16:1): 4096×800, held")
check(panel(1, 16384) == size(800, 4096), "1×16384: 800×4096, held")
check(panel(1, 1) == size(800, 800), "a point square: 800×800")
check(panel(4096, 800) == size(4096, 800), "5.12:1, the longest shape kept: as it is")
check(panel(500, 100) == size(4000, 800), "5:1 small: grown to 4000×800, the shape kept")
// Rule A (Noah, 2026-11-24): the space the picture has, the viewport's panel, in each layout, as the devices' consoles
// print it ("viewport: W×H pt …", the harness's iPad mini and iPhone 15 Pro), and Full Screen's room; never bars.
let spaces: [(String, Double, Double, Int, Int)] = [
    ("iPad mini sideways, the controls showing (the pane under the bar)", 1117, 618, 1446, 800),
    ("iPad mini sideways, Full Screen (its whole screen)", 1133, 744, 1218, 800),
    ("iPad mini upright, the controls showing (the upper half's pane)", 728, 535, 1089, 800),
    ("iPad mini upright, Full Screen", 744, 1133, 800, 1218),
    ("iPhone 15 Pro upright, the controls showing (its 16:10 pane)", 377, 235, 1283, 800),
    ("iPhone 15 Pro upright, Full Screen (clear of its Dynamic Island): Noah's 800×1614", 393, 793, 800, 1614),
    ("iPhone 15 Pro on its side, the controls showing", 718, 299, 1921, 800),
    ("iPhone 15 Pro on its side, Full Screen: Noah's 1494×800", 734, 393, 1494, 800),
    ("iPhone 12 to 14 on its side, the controls showing: the widest space of any iPhone", 734, 296, 1984, 800),
]
for (name, w, h, ew, eh) in spaces {
    check(panel(w, h) == size(ew, eh), "\(name): \(Int(w))×\(Int(h)) → \(ew)×\(eh) (\(String(describing: panel(w, h))))")
}
// Its shape is the space's, within the rounding of a point: the picture fills it, no bars (the device draws it aspect-fit).
for (name, w, h, _, _) in spaces {
    guard let s = panel(w, h) else { continue }
    let bars = abs(Double(s.widthPt) / Double(s.heightPt) - w / h) / (w / h)
    check(bars < 0.002, "\(name): the picture's shape kept (\(bars))")
}
check(VDS.device(space: nil) == nil, "no viewport: none (the caller's fallback)")
check(VDS.device(space: CGSize(width: 0, height: 0)) == nil, "a space with no area: none")
check(VDS.device(space: CGSize(width: -5, height: 300)) == nil, "a negative side: none")
check(VDS.device(space: CGSize(width: Double.nan, height: 900)) == nil, "NaN: none")
check(VDS.device(space: CGSize(width: Double.infinity, height: 900)) == nil, "an infinite side: none")
check(VDS.fallback == size(1920, 1080), "the fallback with no viewport: #200's 1920×1080 at Retina")
check(VDS.minSide == 800 && VDS.maxSide == 4096 && VDS.scale == 2, "800 to 4096 points a side, at 2x")

// 20,000 random panels within what a host takes (ViewportBounds: 1 to 16384 points a side): every side 800 to 4096 and
// whole, at 2x; a device whose rounded sides are both within 800…4096 gets them exactly; a shape within 800:4096 is kept
// within two points (the shorter side against the longer's factor); never smaller than the device in both sides.
var rng = SystemRandomNumberGenerator()
var shapeChecked = 0
for i in 0..<20_000 {
    let w = i % 4 == 0 ? Double(Int.random(in: 1...16384, using: &rng)) : Double.random(in: 1...16384, using: &rng)
    let h = i % 3 == 0 ? Double.random(in: 300...2000, using: &rng) : Double.random(in: 1...16384, using: &rng)
    guard let s = panel(w, h) else { check(false, "random \(w)×\(h): none"); continue }
    let wr = max(1, w.rounded()), hr = max(1, h.rounded())
    let ok = (800...4096).contains(s.widthPt) && (800...4096).contains(s.heightPt) && s.scale == 2
    if !ok { check(false, "random \(w)×\(h) → \(s): a side out of 800…4096"); continue }
    if (800...4096).contains(wr) && (800...4096).contains(hr) {
        check(s.widthPt == Int(wr) && s.heightPt == Int(hr), "random \(w)×\(h) within bounds → \(s): not its own points")
    }
    let longR = max(wr, hr), shortR = min(wr, hr)
    if longR / shortR <= 4096.0 / 800.0 {
        shapeChecked += 1
        let long = Double(max(s.widthPt, s.heightPt)), short = Double(min(s.widthPt, s.heightPt))
        let landscapeKept = (wr >= hr) == (s.widthPt >= s.heightPt) || wr == hr || s.widthPt == s.heightPt
        check(abs(short - shortR * long / longR) <= 2 && landscapeKept, "random \(w)×\(h) → \(s): the shape not kept")
    }
}
check(shapeChecked > 5000, "the shape judged on enough random panels (\(shapeChecked))")

// MARK: An iPhone: pixel for pixel (Noah, 2026-11-24: "middle one for iPhones, and leaving iPads as they are")

// The device's picture's space (rule A, its viewport's panel) counted in the iPhone's own pixels (its screen's scale) and
// made as a 2x desktop of that many pixels, the spare pixel of an odd side left over; grown evenly where a side would be
// under 540 points or both under 800 (default 47: the least macOS keeps at 2x, as Noah's probes P3 and P4 found it on
// 2026-11-26). The spaces are the devices' own, as their consoles print them (the step file's fifth part): an iPhone 15
// Pro, 393 × 852 points at 3x, 1179 × 2556 pixels; the others from each iPhone's safe area, as below.
func phone(_ w: Double, _ h: Double, scale: Double = 3) -> VDS.Size? {
    VDS.device(space: CGSize(width: w, height: h), screen: VDS.Screen(pixelWidth: 1179, pixelHeight: 2556, scale: scale, phone: true))
}
let phoneSpaces: [(String, Double, Double, Double, Int, Int, Bool)] = [
    ("iPhone 15 Pro upright, Full Screen (393×793, 1179×2379 px)", 393, 793, 3, 589, 1189, true),
    ("iPhone 15 Pro on its side, Full Screen (734×393, 2202×1179 px)", 734, 393, 3, 1101, 589, true),
    ("iPhone 15 Pro on its side, the controls showing (718×299, 2154×897 px): grown to 540 tall, P4's 1297×540", 718, 299, 3, 1297, 540, false),
    ("iPhone 15 Pro upright, the controls showing (its 16:10 pane, 377×235, 1131×705 px): grown to 540 tall, P4's 866×540", 377, 235, 3, 866, 540, false),
    ("iPhone 12 to 14 on its side, the controls showing (734×296, 2202×888 px): grown to 540 tall", 734, 296, 3, 1339, 540, false),
    ("iPhone 12 mini on its side, the controls showing (696×281, 2088×843 px): grown to 540 tall", 696, 281, 3, 1338, 540, false),
    ("iPhone 16 Pro Max on its side, the controls showing (816×346, 2448×1038 px): grown to 540 tall", 816, 346, 3, 1274, 540, false),
    ("iPhone Duo's inner display flat (951×669, 2853×2007 px)", 951, 669, 3, 1426, 1003, true),
    ("iPhone SE upright, Full Screen (375×667 at 2x): its own points, grown to 540 wide", 375, 667, 2, 540, 960, false),
    ("iPhone SE upright, the controls showing (its 16:10 pane, 359×224 at 2x): grown to 540 tall", 359, 224, 2, 865, 540, false),
    ("a wide short pane (734×250 at 3x, 1101×375): grown to 540 tall", 734, 250, 3, 1585, 540, false),
    ("a small square-ish pane (600×450 at 2x): grown to 800 long", 600, 450, 2, 800, 600, false),
    ("fractions (377.3333×235.6667 at 3x is 1132×707 px)", 377.3333, 235.6667, 3, 865, 540, false),
]
for (name, w, h, sc, ew, eh, own) in phoneSpaces {
    let s = phone(w, h, scale: sc)
    check(s == size(ew, eh), "\(name): \(ew)×\(eh) (\(String(describing: s)))")
    check(s.map { VDS.pixelForPixel($0, space: CGSize(width: w, height: h), scale: sc) } == own,
          "\(name): pixel for pixel \(own)")
    // Its shape is the space's within a point either way: no bars beyond a hairline.
    if let s, !own {
        let bars = abs(Double(s.widthPt) / Double(s.heightPt) - w / h) / (w / h)
        check(bars < 0.003, "\(name): grown, the shape kept (\(bars))")
    }
}
check(VDS.pixels(space: CGSize(width: 377.3333, height: 235.6667), scale: 3).map { [$0.width, $0.height] } == [1132, 707],
      "a side within a thousandth of a pixel of a whole number is that number")
// A pane of fractions of a pixel (377.8667 points at 3x is 1133.6 pixels): the whole pixels it holds, never one past its
// edge, which the device would then draw scaled down by a hair.
check(VDS.pixels(space: CGSize(width: 377.8667, height: 793), scale: 3).map { [$0.width, $0.height] } == [1133, 2379]
      && phone(377.8667, 793) == size(566, 1189), "a pane's pixels rounded down: 1133.6 pixels hold 1133, and 566 points at 2x")
check(VDS.phoneShort == 540 && VDS.phoneLong == 800, "an iPhone's desktop: at least 540 points a side and 800 on its longer (P3 and P4's line)")
// The iPad keeps its rule, as before; so does a device that says nothing of its screen, and a size macOS did not keep.
for (name, w, h, _, _) in spaces {
    let pad = VDS.device(space: CGSize(width: w, height: h), screen: VDS.Screen(pixelWidth: 1488, pixelHeight: 2266, scale: 2, phone: false))
    check(pad == panel(w, h), "an iPad's screen, \(name): as before (\(String(describing: pad)))")
    check(VDS.device(space: CGSize(width: w, height: h), screen: nil) == panel(w, h), "no screen, \(name): as before")
}
let upFS = CGSize(width: 393, height: 793), pro = VDS.Screen(pixelWidth: 1179, pixelHeight: 2556, scale: 3, phone: true)
check(VDS.device(space: upFS, screen: pro, refused: ["589x1189@2"]) == size(800, 1614),
      "an iPhone's size macOS did not keep this run: the size that works, 800×1614 (Noah's run 5 size)")
check(VDS.device(space: upFS, screen: pro, refused: ["1101x589@2"]) == size(589, 1189), "another size refused: pixel for pixel still")
check(VDS.device(space: nil, screen: pro) == nil, "no space: none")
check(VDS.phone(space: CGSize(width: 16384, height: 1000), scale: 3) == size(4096, 250), "past 4096 points: shrunk evenly (16384×1000 at 3x)")
// 20,000 random iPhone spaces at 2x and 3x: at 2x always; pixel for pixel (each side half the space's pixels, at most one
// pixel spare) exactly when that is at least 540 a side and 800 on the longer; else grown evenly to them, the shape kept
// within a point; never a side over 4096; and every one a size the said display keeps at 2x (P3 and P4's line), unless
// a shape no iPhone has was held to 4096.
var phoneWrong = 0, phoneBent = 0, phoneOwn = 0, phoneFirst: [String] = []
func phoneNot(_ why: String) { phoneWrong += 1; if phoneFirst.count < 3 { phoneFirst.append(why) } }
for _ in 0..<20_000 {
    let w = Double.random(in: 120...1600, using: &rng), h = Double.random(in: 120...1600, using: &rng)
    let sc: Double = Bool.random(using: &rng) ? 3 : 2
    guard let s = phone(w, h, scale: sc), let px = VDS.pixels(space: CGSize(width: w, height: h), scale: sc) else { phoneNot("\(w)×\(h) at \(sc): none"); continue }
    let half = (w: px.width / 2, h: px.height / 2)
    let fits = min(half.w, half.h) >= 540 && max(half.w, half.h) >= 800
    if s.scale != 2 || max(s.widthPt, s.heightPt) > 4096 { phoneNot("\(w)×\(h) at \(sc): \(s)"); continue }
    if fits {
        phoneOwn += 1
        if s.widthPt != half.w || s.heightPt != half.h || px.width - 2 * s.widthPt > 1 || px.height - 2 * s.heightPt > 1 {
            phoneNot("\(w)×\(h) at \(sc) (\(px.width)×\(px.height) px): \(s), not its own")
        }
    } else {
        phoneBent += 1
        let short = min(s.widthPt, s.heightPt), long = max(s.widthPt, s.heightPt)
        // Each side within half a point of its exact growth: the shape within that rounding. A shape past 4096 : 540
        // (7.59 : 1, no iPhone's) grown to 540 would pass 4096: the ceiling wins, both sides shrunk again by one factor
        // (two roundings), its shorter side then under 540.
        let r = Double(px.width) / Double(px.height)
        let rel = abs(Double(s.widthPt) / Double(s.heightPt) / r - 1)
        let ceiling = long == 4096 && Double(max(px.width, px.height)) / Double(min(px.width, px.height)) > 4096.0 / 540
        if ceiling {
            if short > 540 || rel > 1 / Double(s.widthPt) + 1 / Double(s.heightPt) + 1e-5 {
                phoneNot("\(w)×\(h) at \(sc) (\(px.width)×\(px.height) px): \(s), held to 4096 wrong (\(rel))")
            }
            continue
        } else if short < 540 || long < 800 || (short > 540 && long > 800) || rel > 0.5 / Double(s.widthPt) + 0.5 / Double(s.heightPt) + 1e-5 {
            phoneNot("\(w)×\(h) at \(sc) (\(px.width)×\(px.height) px): \(s), grown wrong (\(rel))")
        }
    }
    if !VDS.TestDisplay.keeps(s, knobs: VDS.TestKnobs()) { phoneNot("\(w)×\(h) at \(sc): \(s), under the line macOS keeps") }
}
check(phoneWrong == 0 && phoneBent > 2000 && phoneOwn > 2000,
      "20,000 random iPhone spaces: pixel for pixel when 540 by 800 or more, else grown to it, shape kept, each kept at 2x (\(phoneWrong) not; \(phoneOwn) own, \(phoneBent) grown; first \(phoneFirst))")
// Every current iPhone's four layouts: Full Screen's room clear of the housing (FullScreenPolicy.room), the pane under the
// landscape bar (its 78 points and the panel's 8-point margins) and the 16:10 pane upright (PhonePortraitLayout), from each
// one's safe area as Apple ships it (an iPhone 15 Pro's four and an iPhone 12's on its side as their consoles print them). Each the
// said display keeps at 2x, pixel for pixel exactly when its own pixels are kept: none under the line, none bent for nothing.
let iPhones: [(String, Double, Double, Double, Double, Double)] = [   // its points wide and high upright, scale, top and side inset
    ("iPhone SE", 375, 667, 2, 0, 0), ("iPhone 12 mini, 13 mini", 375, 812, 3, 50, 50), ("iPhone 12 to 14, 16e, 17e", 390, 844, 3, 47, 47),
    ("iPhone 14 Plus", 428, 926, 3, 47, 47), ("iPhone 15, 15 Pro, 16", 393, 852, 3, 59, 59), ("iPhone 15 Plus, 15 Pro Max, 16 Plus", 430, 932, 3, 59, 59),
    ("iPhone 16 Pro, 17, 17 Pro, 18 Pro", 402, 874, 3, 62, 62), ("iPhone Air", 420, 912, 3, 62, 62), ("iPhone 16 to 18 Pro Max", 440, 956, 3, 62, 62),
]
var layoutsBent = 0, layoutsOwn = 0
for (name, w, h, sc, top, side) in iPhones {
    let pane = w - 16
    for (layout, sw, sh) in [("upright, Full Screen", w, h - top), ("on its side, Full Screen", h - 2 * side, w),
                             ("on its side, its controls", h - 2 * side - 16, w - 94), ("upright, its controls", pane, (pane / 1.6).rounded(.down))] {
        let space = CGSize(width: sw, height: sh)
        guard let s = VDS.phone(space: space, scale: sc), let px = VDS.pixels(space: space, scale: sc) else { check(false, "\(name) \(layout): none"); continue }
        let own = size(px.width / 2, px.height / 2), mine = VDS.pixelForPixel(s, space: space, scale: sc)
        if mine { layoutsOwn += 1 } else { layoutsBent += 1 }
        check(VDS.TestDisplay.keeps(s, knobs: VDS.TestKnobs()) && mine == VDS.TestDisplay.keeps(own, knobs: VDS.TestKnobs()),
              "\(name) \(layout) (\(Int(sw))×\(Int(sh)) pt): \(s), kept at 2x, pixel for pixel exactly when its own \(own) is kept")
    }
}
check(layoutsOwn == 16 && layoutsBent == 20, "with Full Screen every iPhone but the SE pixel for pixel; with its controls every one bent (\(layoutsOwn), \(layoutsBent))")
// The words its lines carry.
check(VDS.pixelWords(size(589, 1189), space: upFS, screen: pro) == "1179×2379 px; pixel for pixel", "the made line's words, pixel for pixel")
check(VDS.pixelWords(size(866, 540), space: CGSize(width: 377, height: 235), screen: pro)
      == "1131×705 px; scaled to fit: an iPhone's desktop is at least 540 pt a side and 800 pt on its longer", "…grown")
check(VDS.pixelWords(size(800, 1614), space: upFS, screen: pro) == "1179×2379 px; at least 800 pt a side: macOS did not keep it pixel for pixel",
      "…the size that works")
check(VDS.pixelWords(size(1218, 800), space: CGSize(width: 1133, height: 744), screen: VDS.Screen(pixelWidth: 1488, pixelHeight: 2266, scale: 2, phone: false)) == nil
      && VDS.pixelWords(size(800, 1614), space: upFS, screen: nil) == nil, "…none for an iPad's or an older device's")
check(VirtualDesktopLife.madeLine(came: size(589, 1189), asked: size(589, 1189), hz: 120, id: 9, ms: 450, device: "iPhone", space: upFS,
                                  pixels: VDS.pixelWords(size(589, 1189), space: upFS, screen: pro))
      == "Virtual Desktop 589×1189 pt @2× at 120 Hz id 9: made in 450 ms for iPhone (its picture: 393×793 pt, 1179×2379 px; pixel for pixel).",
      "the make's line says the pixel-for-pixel size")
// What a make does with what came up: an iPhone's size macOS did not keep is made again at the size that works (on Noah's
// Mac no iPhone's size needs it since P4; the safety net for a Mac whose line runs elsewhere).
check(VDS.afterMake(asked: size(589, 1189), came: size(589, 1189), works: size(800, 1614)) == .kept, "came as asked: kept")
check(VDS.afterMake(asked: size(1077, 448), came: VDS.Size(widthPt: 2154, heightPt: 896, scale: 1), works: size(1921, 800)) == .again(size(1921, 800)),
      "an iPhone's size at 1x (P3's 1077×448 made: its pixels at 1x): made again at the size that works")
check(VDS.afterMake(asked: size(800, 499), came: VDS.Size(widthPt: 800, heightPt: 499, scale: 1), works: size(1283, 800)) == .again(size(1283, 800)),
      "…at its points at 1x (P3's 800×499)")
check(VDS.afterMake(asked: size(589, 1189), came: size(600, 1189), works: size(800, 1614)) == .again(size(800, 1614)), "…or at another size")
check(VDS.afterMake(asked: size(1218, 800), came: VDS.Size(widthPt: 1218, heightPt: 800, scale: 1), works: size(1218, 800)) == .kept,
      "an iPad's (the size that works asked already): kept as it came, as before")
check(VDS.afterMake(asked: size(1920, 1080), came: VDS.Size(widthPt: 1920, heightPt: 1080, scale: 1), works: nil) == .kept, "a chosen size: kept")
check(VDS.refusedLine(asked: size(800, 499), came: VDS.Size(widthPt: 800, heightPt: 499, scale: 1), works: size(1283, 800), inPlace: false)
      == "Virtual Desktop: macOS did not keep 800×499 pt @2× (it came up at 800×499 pt @1×); made it at 1283×800 pt @2×, the size that works, the picture scaled.",
      "the fall back's one line, at a make (Noah's log of run 6's bend, 2026-11-26)")
check(VDS.refusedLine(asked: size(589, 1189), came: nil, works: size(800, 1614), inPlace: false).contains("@2× (it would not make it); made it at 800×1614"),
      "…a make that threw")
check(VDS.refusedLine(asked: size(1101, 589), came: VDS.Size(widthPt: 1495, heightPt: 800, scale: 1), works: size(1494, 800), inPlace: true)
      == "Virtual Desktop: macOS did not keep 1101×589 pt @2× in place (it went to 1495×800 pt @1× instead); following at 1494×800 pt @2×, the size that works, the picture scaled.",
      "…in place")
check(VDS.refusedLine(asked: size(1077, 448), came: nil, works: size(1921, 800), inPlace: true)
      == "Virtual Desktop: macOS did not keep 1077×448 pt @2× in place; following at 1921×800 pt @2×, the size that works, the picture scaled.",
      "…in place, its 2x mode never listed (Noah's log, 2026-11-26)")
// TEST ONLY: the said display keeps what P3 and P4 saw kept (macOS 27.2.1, 2026-11-26), and does with the rest what they
// saw: made, at 1x (its pixels, or its points at a longer side of 800) or at no mode; in place, at its pixels at 1x, its
// 2x mode never listed (the follows below).
let p4Kept = [size(589, 1189), size(1101, 589), size(1383, 576), size(1345, 560), size(1297, 540), size(945, 589), size(924, 576),
              size(898, 560), size(866, 540), size(800, 540), size(800, 800)]
let p4NotKept = [size(1229, 512), size(1153, 480), size(821, 512), size(1077, 448), size(800, 499), size(499, 1189), size(448, 1077),
                 size(1600, 448), size(754, 784), size(565, 352)]
check(p4Kept.allSatisfy { VDS.TestDisplay.keeps($0, knobs: VDS.TestKnobs()) } && !p4NotKept.contains { VDS.TestDisplay.keeps($0, knobs: VDS.TestKnobs()) },
      "the said display keeps at 2x exactly the sizes P3 and P4 saw kept, of the 21 they tried")
check(VDS.TestDisplay.keeps(VDS.Size(widthPt: 1077, heightPt: 448, scale: 1), knobs: VDS.TestKnobs()) && VDS.TestDisplay.keptShort == VDS.phoneShort
      && VDS.TestDisplay.keptLong == VDS.phoneLong, "…a 1x size always; the bend takes its line")
check(VDS.TestDisplay.madeAt(size(1077, 448), knobs: VDS.TestKnobs()) == VDS.Size(widthPt: 2154, heightPt: 896, scale: 1)
      && VDS.TestDisplay.madeAt(size(800, 499), knobs: VDS.TestKnobs()) == VDS.Size(widthPt: 800, heightPt: 499, scale: 1)
      && VDS.TestDisplay.madeAt(size(565, 352), knobs: VDS.TestKnobs()) == nil,
      "made, as P3 and P4 saw: 1077×448 at its pixels at 1x, 800×499 at its points at 1x, 565×352 at no mode")
check(VDS.TestDisplay.madeAt(size(1297, 540), knobs: VDS.TestKnobs()) == size(1297, 540) && VDS.TestDisplay.madeAt(size(866, 540), knobs: VDS.TestKnobs()) == size(866, 540),
      "…P4's 1297×540 and 866×540 made as they are, at 2x")
var noMode = VDS.TestDisplay(made: size(565, 352), backing: bk(4096, 4096))
check(noMode.read(at: 0) == nil && noMode.read(at: 5) == nil, "…a display made at no mode reads none")
// TEST ONLY: short-1x, the line at 744 (P1's least kept): a Mac where macOS draws it elsewhere, the fall back's case.
let shortK = VDS.TestKnobs(shortOneX: true)
check(!VDS.TestDisplay.keeps(size(589, 1189), knobs: shortK) && !VDS.TestDisplay.keeps(size(1297, 540), knobs: shortK)
      && VDS.TestDisplay.keeps(size(1133, 744), knobs: shortK) && VDS.TestDisplay.keeps(size(800, 1614), knobs: shortK),
      "short-1x: an iPhone's sizes not kept, P1's 1133×744 and the size that works kept")
check(VDS.TestDisplay.madeAt(size(589, 1189), knobs: shortK) == VDS.Size(widthPt: 1178, heightPt: 2378, scale: 1)
      && VDS.TestDisplay.madeAt(size(800, 600), knobs: shortK) == VDS.Size(widthPt: 800, heightPt: 600, scale: 1),
      "…made: at its pixels at 1x (as P3's 1077×448), at its points with a longer side of 800 (as P3's 800×499)")
var shortD = VDS.TestDisplay(made: size(589, 1189), backing: bk(4096, 4096), knobs: shortK)
check(shortD.read(at: 0) == VDS.Size(widthPt: 1178, heightPt: 2378, scale: 1), "…a display made so reads it at once")
var shortF = VDS.TestDisplay(made: size(800, 1614), backing: bk(4096, 4096), knobs: shortK)
_ = shortF.apply(size(1101, 589), at: 0)
check(shortF.read(at: 1) == VDS.Size(widthPt: 2202, heightPt: 1178, scale: 1) && !shortF.lists(size(1101, 589), at: 3),
      "…and a follow to one lands at its pixels at 1x, its 2x mode never listed")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "short-1x"], on: true).knobs == shortK, "short-1x read from SILL_TEST_VD_STEPS")
// The follow's line says an iPhone's desktop is pixel for pixel; an iPad's line as before.
check(VDS.followLine(device: "iPhone", why: .room(turned: true), from: size(589, 1189), to: size(1101, 589), step: .inPlace,
                     outcome: .done(ms: 650), hz: 120, pixelForPixel: true)
      == "Virtual Desktop: iPhone turned; followed in place in 650 ms: 1101×589 pt @2× at 120 Hz, pixel for pixel.", "the follow's line, pixel for pixel")
check(VDS.followLine(device: "iPad mini", why: .room(turned: true), from: size(1218, 800), to: size(800, 1218), step: .inPlace,
                     outcome: .done(ms: 650), hz: 60)?.hasSuffix(" at 60 Hz.") == true, "…an iPad's as before")

// MARK: The rate: the fastest connected screen's own, whatever the devices ask and the Mac's Frame Rate limit (Noah, 2026-12-22:
// an app on a display made at 30 Hz and raised to 120 goes on drawing at 30; 2026-12-23, of a 60 Hz device: "I'd rather it drop to
// 60 for such a device"), but for a stream's rate that does not divide it

for limit in [30, 60, 120] {
    for ask in [120, 60, 30, nil] as [Int?] {
        let words = "asked \(ask.map(String.init) ?? "nothing yet"), the limit \(limit)"
        check(VDS.rate(screens: [120], asked: ask, limit: limit) == 120, "a 120 Hz screen (Low Power Mode and away ask 60), \(words): 120 Hz")
        check(VDS.rate(screens: [60], asked: ask, limit: limit) == 60, "a 60 Hz screen, \(words): 60 Hz")
        check(VDS.rate(screens: [nil], asked: ask, limit: limit) == 120, "a device that does not say its screen, \(words): 120 Hz, as before")
        check(VDS.rate(screens: [], asked: ask, limit: limit) == 120, "no device yet, \(words): 120 Hz")
    }
}
// A limit of 80 (2026-12-24) does not divide 120: the display of a 120 Hz screen refreshes at 80 with it, never at 120 for a stream
// of 80 ("Let's not waste power unnecessarily"), and every other stays as it was.
check(VDS.rate(screens: [120], asked: 120, limit: 80) == 80 && VDS.rate(screens: [nil], asked: 120, limit: 80) == 80 && VDS.rate(screens: [60, 120], asked: 120, limit: 80) == 80,
      "a limit of 80, a 120 Hz screen: 80 Hz")
check(VDS.rate(screens: [60], asked: 60, limit: 80) == 60, "…a 60 Hz screen: 60, which it asks")
// Noah, 2026-12-27: "I would prefer that we lower the virtual desktop to 90 Hertz and send all the frames that will send out".
check(VDS.rate(screens: [120], asked: 60, limit: 80) == 60, "…a 120 Hz screen in Low Power Mode or away, asking 60: 60, never over the limit, every frame sent")
check(VDS.rate(screens: [120], asked: 30, limit: 80) == 60 && VDS.rate(screens: [120], asked: 40, limit: 80) == 80 && VDS.rate(screens: [], asked: nil, limit: 80) == 80 && VDS.rate(screens: [100], asked: 100, limit: 80) == 80,
      "…asking 30, which does not divide 80: 60; asking 40, or no device yet: 80; an external display of 100 Hz: 80")
// Several devices: the highest any asks (Noah, 2026-12-27: "With both connected, the display stays at 120 and the 90 device is set at 90. With only a 90
// device, the display is 90.", and the same morning 80 in 90's place), whichever stepped onto it last.
check(VDS.rate(screens: [120, 120], asked: 120, limit: 120) == 120 && VDS.rate(screens: [120], asked: 80, limit: 120) == 80 && VDS.rate(screens: [60, 120], asked: 80, limit: 120) == 80,
      "a 120 and a 80: 120; a 80 alone, or beside a 60: 80")
// 40 (Noah, 2026-12-27: "80 and 40 should both come around"): every third refresh of 120, every second of an 80 that is there; a display is never made at 40.
check(VDS.rate(screens: [120], asked: 40, limit: 120) == 120 && VDS.rate(screens: [120], asked: 40, limit: 40) == 120 && VDS.rate(screens: [120], asked: 40, limit: 120, has: 80) == 80 && VDS.rate(screens: [120, 120], asked: 80, limit: 120) == 80,
      "a 40 alone: 120, or the 80 it finds; beside an 80: 80")
check(VDS.rate(screens: [60], asked: 30, limit: 40) == 60 && make([60], asked: 30, limit: 40) == 60 && make([120], asked: 40, limit: 40) == 120 && make([120], asked: 40, limit: 120) == 120 && VDS.rate(screens: [60], asked: 30, limit: 40, has: 60) == 60,
      "an iPad mini under a Mac at 40, which it asks 30 of: its 60, every second refresh")
// `has`: one that shows the highest asked evenly is not raised for a slower one.
check(VDS.rate(screens: [120], asked: 60, limit: 120, has: 80) == 60 && VDS.rate(screens: [120], asked: 60, limit: 120, has: 60) == 60 && VDS.rate(screens: [120], asked: 30, limit: 120, has: 80) == 60
      && VDS.rate(screens: [120], asked: 30, limit: 120, has: 60) == 60, "at 80 and asked 60: 60, not 120; at 60 it stays; asked 30, every second of 60")
check(VDS.rate(screens: [120], asked: 60, limit: 120, has: 120) == 120 && VDS.rate(screens: [60], asked: 60, limit: 120, has: 120) == 60 && VDS.rate(screens: [120], asked: 80, limit: 120, has: 60) == 80
      && VDS.rate(screens: [120], asked: 80, limit: 120, has: 120) == 80 && VDS.rate(screens: [120], asked: 120, limit: 80, has: 120) == 80, "at 120 and asked 60: 120, evenly; a faster ask, a slower screen or limit: its rate")
check(VDS.headlessRate(screens: [120], asked: 60, limit: 80) == 120 && VDS.headlessRate(screens: [120], asked: 120, limit: 80) == 80
      && VDS.headlessRate(screens: [100], asked: 60, limit: 120) == 60 && VDS.headlessRate(screens: [60], asked: 60, limit: 30) == 60
      && VDS.headlessRate(screens: [120], asked: 0, limit: 0) == 120 && VDS.headlessRate(screens: [100], asked: 0, limit: 100) == 96
      && VDS.headlessRate(screens: [100], asked: 100, limit: 0) == 96,
      "a Mac with no screen's: as before, not held to a slower device that came first, for it is only ever raised")
// Made at the most they may ask, so that every later change is under it and can be taken in place; where apps keep a display's rate, at the one wanted now.
func make(_ screens: [Int?], asked: Int?, choice: Int = 0, limit: Int, keeps: Bool = false) -> Int {
    VDS.makeRate(choice: choice, screens: screens, asked: asked, limit: limit, keeps: keeps)
}
check(make([120], asked: 60, limit: 80) == 80 && make([120], asked: 60, limit: 80, keeps: true) == 60 && make([120], asked: 120, limit: 80) == 80,
      "made in Low Power Mode with the limit at 80: at 80, lowered in place next; at 60 where its apps would stay at 80")
check(make([120], asked: 60, limit: 120) == 120 && make([60], asked: 60, limit: 120) == 60 && make([60], asked: 60, limit: 80) == 60 && make([], asked: nil, limit: 80) == 80
      && make([120], asked: 120, choice: 30, limit: 80) == 30 && make([60, 120], asked: 120, limit: 80) == 80 && make([120], asked: 80, limit: 120) == 80 && make([120], asked: 60, choice: 80, limit: 120) == 80 && make([120], asked: 60, choice: 80, limit: 120, keeps: true) == 60 && make([120], asked: 60, choice: 80, limit: 0) == 72
      && make([nil], asked: 100, limit: 120) == 100 && make([100], asked: 60, limit: 120) == 60 && make([120], asked: 60, choice: 7, limit: 80) == 80 && make([100], asked: 60, limit: 10) == 96,
      "…any other as before: its screen's, what a device that does not say its screen asks, or the one chosen")
check(VDS.fastest([60, 120]) == 120 && VDS.fastest([120, 60]) == 120 && VDS.fastest([60, 60]) == 60 && VDS.fastest([60, nil]) == 120
      && VDS.fastest([75, 60]) == 75, "several devices: the fastest screen's, one that does not say as 120")
check(VDS.fastest([240]) == 120 && VDS.fastest([10]) == 24 && VDS.fastest([]) == 120 && VDS.fastest([nil]) == 120, "…held to 24 to 120")
// A rate or a limit under 24 (0 in a file written by hand, a device that says less) counts as 24, the lowest a stream is sent at: of a
// 100 Hz screen that is 96, the highest rate 24 divides, where 10 or 0 taken as they are would give 100.
check(VDS.rate(screens: [100], asked: 10, limit: 120) == 96 && VDS.rate(screens: [100], asked: 0, limit: 120) == 96,
      "a device asking fewer than 24 a second: as 24 (96 Hz of a 100 Hz screen)")
check(VDS.rate(screens: [100], asked: 120, limit: 10) == 96 && VDS.rate(screens: [100], asked: 120, limit: 0) == 96,
      "a limit under 24: as 24 (96 Hz of a 100 Hz screen)")
check(VDS.rate(screens: [120], asked: 10, limit: 120) == 120 && VDS.rate(screens: [120], asked: nil, limit: 10) == 120, "a rate, or a limit, under 24 counts as 24, which divides 120")
check(VDS.rate(screens: [120], asked: 500, limit: 120) == 120 && VDS.rate(screens: [240], asked: 500, limit: 500) == 120, "a rate past 120: 120")
check(VDS.rate(screens: [100], asked: 100, limit: 120) == 100 && VDS.rate(screens: [75], asked: 75, limit: 120) == 75 && VDS.rate(screens: [50], asked: 50, limit: 120) == 50,
      "an iPad's external display at 100, 75 or 50 Hz: its own")
check(VDS.rate(screens: [nil], asked: 100, limit: 120) == 100 && VDS.rate(screens: [nil], asked: 75, limit: 120) == 75,
      "…from a device that does not say its screen, by what it asks, as before")
check(VDS.rate(screens: [100], asked: 100, limit: 60) == 60 && VDS.rate(screens: [120], asked: 120, limit: 45) == 90 && VDS.rate(screens: [60], asked: 60, limit: 24) == 48,
      "…the stream's own rate counts: 60 of a 100 Hz screen on the limit, 45 and 24 on one set by hand")
do {
    var wrong = 0
    for most in 24...120 { for stream in 1...240 {
        let r = VDS.evenRate(stream, upTo: most)
        // Even, never over `most`, and the highest that is.
        if r > most || (stream < most && (r % stream != 0 || r + stream <= most)) || (stream >= most && r != most) { wrong += 1 }
    } }
    check(wrong == 0 && VDS.evenRate(0, upTo: 120) == 120, "every rate under every ceiling: a whole number of the stream's, the highest (\(wrong) not)")
}

check(!VDS.raisesHeadlessRate(Double(VDS.headlessRate(screens: [], asked: nil, limit: 30)), wantedFPS: 120), "a headless display made before any device, with a limit of 30, is at 120 already")
check(VDS.raisesHeadlessRate(60, wantedFPS: 120), "a headless display made for a 60 Hz device, or brought up at 60, qualifies when a stream wants 120")
check(!VDS.raisesHeadlessRate(60, wantedFPS: 60) && !VDS.raisesHeadlessRate(120, wantedFPS: 120) && !VDS.raisesHeadlessRate(120, wantedFPS: 60)
      && !VDS.raisesHeadlessRate(nil, wantedFPS: 120) && !VDS.raisesHeadlessRate(0, wantedFPS: 120),
      "no change at the rate it has, down, or while its rate is not known")
check(VDS.raisesHeadlessRate(30, wantedFPS: 60) && VDS.raisesHeadlessRate(30, wantedFPS: 120) && !VDS.raisesHeadlessRate(59.94, wantedFPS: 60),
      "a headless display made at 30 goes up to 60 and to 120 too; one that reads 59.94 is at 60")
check(!VDS.raisesHeadlessRate(60, wantedFPS: 120, refused: 120) && VDS.raisesHeadlessRate(30, wantedFPS: 60, refused: 120)
      && VDS.raisesHeadlessRate(60, wantedFPS: 120, refused: nil), "a rate it would not take is not asked for again, another is, and that one once a new session asks")
do {
    let s = VDS.Size(widthPt: 1218, heightPt: 800, scale: 2)
    var m = VDS.RateInPlace(size: s, from: 60, to: 120, at: 0)
    check(m.first == .apply(s, hz: 120) && m.applied(true, reading: s, hz: 60, at: 0) == .wait && m.saw(s, hz: 60, at: 0.3) == .wait, "the headless display's change: its own size alone at 120")
    let done = m.saw(s, hz: 120, at: 0.318)
    check(done == .done(ms: 318) && VDS.headlessRateLine(m, outcome: done, now: 120)
          == "Headless display: 120 Hz now (was 60 Hz), in place in 318 ms: 1218×800 pt @2×.", "its line once done: \(VDS.headlessRateLine(m, outcome: done, now: 120) ?? "none")")
    var no = VDS.RateInPlace(size: s, from: 60, to: 120, at: 0)
    let refused = no.applied(false, reading: s, hz: 60, at: 0.002)
    check(VDS.headlessRateLine(no, outcome: refused, now: 60)
          == "Headless display: did not take 120 Hz in place (applySettings: answered NO, after 2 ms); it stays at 60 Hz until a device connects again.",
          "its line when macOS will not: the display stays, at the rate it is at: \(VDS.headlessRateLine(no, outcome: refused, now: 60) ?? "none")")
    check(VDS.headlessRateLine(m, outcome: .wait, now: 60) == nil && VDS.headlessRateLine(m, outcome: .apply(s, hz: 120), now: 60) == nil, "no line before the end")
}

// MARK: Whose viewport sizes it: the asking device's, else the newest, else none

check(VDS.matched(asker: "ipad", newest: "iphone", sent: ["ipad", "iphone"]) == "ipad", "the asker's when it sent one")
check(VDS.matched(asker: "ipad", newest: "iphone", sent: ["iphone"]) == "iphone", "the asker without one: the newest")
check(VDS.matched(asker: nil, newest: "iphone", sent: ["iphone"]) == "iphone", "no asker known: the newest")
check(VDS.matched(asker: "ipad", newest: nil, sent: []) == nil, "nobody sent one: none")
check(VDS.matched(asker: "ipad", newest: "gone", sent: ["ipad"]) == "ipad", "the newest gone: the asker's")
check(VDS.matched(asker: "gone", newest: "gone", sent: ["ipad"]) == nil, "both gone: none")

// MARK: The refresh rate the Desktop's stream is held to (defect 4 of the assessment)

check(VDS.refreshHeld(stop: 75, sills: 60, onSills: false) == 75, "a stop's rate first")
check(VDS.refreshHeld(stop: 75, sills: 60, onSills: true) == 75, "a stop's rate first, always")
check(VDS.refreshHeld(stop: nil, sills: 60, onSills: true) == 60, "on Sill's own display: its rate (60 Hz, chosen by the person, beside a 120 Hz device)")
check(VDS.refreshHeld(stop: nil, sills: 60, onSills: false) == nil, "no stop and not on Sill's display (the stand-in): none")
check(VDS.refreshHeld(stop: nil, sills: nil, onSills: true) == nil, "Sill's display with no rate read: none")

// MARK: The creation line: the mode it came up at, what was asked when it differs, whose screen

check(VDS.createdLine(came: size(1218, 800), asked: size(1218, 800), hz: 60, id: 66, device: "iPad mini")
      == "Headless display: created 1218×800 pt @2× at 60 Hz (id 66) for iPad mini, its screen.", "the line as the plan words it")
check(VDS.createdLine(came: VDS.Size(widthPt: 1218, heightPt: 800, scale: 1), asked: size(1218, 800), hz: 60, id: 66, device: "iPad mini")
      == "Headless display: created 1218×800 pt @1× at 60 Hz (asked 1218×800 @2×) (id 66) for iPad mini, its screen.",
      "a mode other than the one asked: both said (#200's line claimed @2× whatever it got)")
check(VDS.createdLine(came: size(1218, 800), asked: size(1218, 800), hz: 60, id: nil, device: "iPad")
      == "Headless display: created 1218×800 pt @2× at 60 Hz (TEST ONLY: none made, SILL_TEST_HEADLESS) for iPad, its screen.",
      "a test host's said display")
check(VDS.createdLine(came: VDS.fallback, asked: VDS.fallback, hz: 60, id: 7, device: nil)
      == "Headless display: created 1920×1080 pt @2× at 60 Hz (id 7) at 1920×1080: no device's screen known yet.",
      "no viewport from any device")

// MARK: The guard for #380 (DisplayMakeGuard)

typealias G = DisplayMakeGuard
check(G.tripAt == 2, "two runs in a row")
check(G.atLaunch(markerFound: true, stops: 0) == 1, "a marker at launch: one stop")
check(G.atLaunch(markerFound: true, stops: 1) == 2, "a second in a row: two")
check(G.atLaunch(markerFound: false, stops: 1) == 1, "no marker: the count as kept")
check(G.atLaunch(markerFound: false, stops: 0) == 0, "no marker, none kept: none")
check(G.atLaunch(markerFound: true, stops: -3) == 1, "a count under 0 kept: taken as 0")
check(!G.holds(stops: 0) && !G.holds(stops: 1) && G.holds(stops: 2) && G.holds(stops: 5), "holds from two")
check(G.settle == 5, "five seconds with a display")
check(G.afterMake(cameUp: true, lived: G.settle, stops: 1) == 0 && G.afterMake(cameUp: true, lived: 60, stops: 2) == 0, "a display Sill has lived with: 0")
check(G.afterMake(cameUp: true, lived: 0, stops: 1) == 1 && G.afterMake(cameUp: true, lived: 4.9, stops: 1) == 1, "one that is only just up: unchanged (#380)")
check(G.afterMake(cameUp: false, lived: 60, stops: 1) == 1 && G.afterMake(cameUp: true, stops: 1) == 0, "none came up: unchanged, however long ago")
let when = Date(timeIntervalSince1970: 1_795_000_000)
check(G.marker(role: "stage", at: when) == "stage 2026-11-18T11:06:40Z\n", "the marker: its role and the time, UTC (\(G.marker(role: "stage", at: when)))")
check(G.parse(G.marker(role: "desktop", at: when)).map { $0.role == "desktop" && $0.at == when } == true, "a marker read back")
check(G.parse("") == nil && G.parse("stage") == nil && G.parse("window 2026-11-18T11:06:40Z") == nil && G.parse("stage tomorrow") == nil,
      "anything else is no marker's words")
check(G.launchLine(marker: nil, stops: 1) == nil, "no marker: no line")
check(G.launchLine(marker: G.marker(role: "stage", at: when), stops: 1)
      == "Sill stopped while making a display last time (its window display, 2026-11-18T11:06:40Z); after 2 runs in a row it makes none by itself.",
      "one stop: its line (\(G.launchLine(marker: G.marker(role: "stage", at: when), stops: 1) ?? "nil"))")
check(G.launchLine(marker: G.marker(role: "desktop", at: when), stops: 2)
      == "Sill stopped while making a display last time (2 runs in a row: its Desktop display, 2026-11-18T11:06:40Z); it makes none by itself until you choose Try Again in Settings › Virtual Display.",
      "two in a row: it holds, and where Try Again is")
check(G.launchLine(marker: "", stops: 2)
      == "Sill stopped while making a display last time (2 runs in a row); it makes none by itself until you choose Try Again in Settings › Virtual Display.",
      "a marker half written still counts, without its words")

// The Store, in a folder of its own: a run that ends while making (a crash), the next one, Try Again, a clean quit.
let base = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : NSTemporaryDirectory())
    .appendingPathComponent("guard-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
try? FileManager.default.removeItem(at: base)
var kept = 0
func store(_ name: String) -> G.Store {
    G.Store(folder: base.appendingPathComponent(name), readStops: { kept }, writeStops: { kept = $0 })
}
try? FileManager.default.createDirectory(at: base.appendingPathComponent("a"), withIntermediateDirectories: true)
var s = store("a")
check(s.stops == 0 && !s.holds && s.launchLine == nil && !s.markerPresent, "a first launch: nothing")
var make = s.willMake("stage", at: when)
check(s.markerPresent && make == 1, "the marker written before the private calls, for the run's first make")
check((try? String(contentsOf: base.appendingPathComponent("a/making-display"), encoding: .utf8)) == "stage 2026-11-18T11:06:40Z\n",
      "…saying what and when")
s.lived(make, seconds: 4.9)
check(s.markerPresent && s.stops == 0, "up, but not for long: the marker stays, nothing counted")
s.lived(make, seconds: G.settle)
check(!s.markerPresent && s.stops == 0, "lived with: the marker gone, nothing counted")
// The marker is the newest make's alone: whatever the display before it does, a make under way keeps its own.
make = s.willMake("stage", at: when)
var next = s.willMake("stage", at: when)
check(next == make + 1, "each make has a number of its own")
s.over(make)
s.lived(make, seconds: G.settle)
check(s.markerPresent, "the old display gone, or lived with, as the next is made: the next one's marker stays")
s.over(next)
check(!s.markerPresent && s.stops == 0, "…and goes with that one: Sill removed it")
s.willMake("stage", at: when)                    // and the run ends here: a crash
s = store("a")
check(s.stops == 1 && kept == 1 && !s.holds && s.launchLine?.hasPrefix("Sill stopped while making a display last time (its window display") == true,
      "the next launch: one stop, its line, still making displays")
check(!s.markerPresent, "…and the marker taken")
s.willMake("desktop", at: when)                  // ends again
s = store("a")
check(s.stops == 2 && kept == 2 && s.holds, "two runs in a row: it holds")
check(s.launchLine?.contains("until you choose Try Again") == true, "…and says where Try Again is")
s = store("a")
check(s.stops == 2 && s.holds && s.launchLine == nil, "a launch with no marker keeps holding, with no line")
s.tryAgain()
check(s.stops == 0 && kept == 0 && !s.holds, "Try Again: 0, kept")
make = s.willMake("desktop", at: when)
s.over(make)
check(!s.markerPresent && s.stops == 0, "a make that failed is no stop")
s.willMake("stage", at: when)
s = store("a")
check(s.stops == 1, "one stop")
make = s.willMake("stage", at: when)
s.lived(make, seconds: 1)
check(s.stops == 1 && kept == 1, "a display that is only just up puts nothing back")
s.lived(make, seconds: G.settle)
check(s.stops == 0 && kept == 0 && !s.markerPresent, "one Sill has lived with puts the count back")
s.willMake("stage", at: when)
s = store("a")
make = s.willMake("stage", at: when)
next = s.willMake("desktop", at: when)
s.lived(make, seconds: G.settle)
check(s.stops == 0 && s.markerPresent, "lived with as the other display is made: the count back all the same, that one's marker kept")
s.over(next)
s.willMake("stage", at: when)
s.quitting()
s = store("a")
check(s.stops == 0 && s.launchLine == nil, "a clean quit while making is no stop")
// A marker left empty (the run ended mid-write) still counts, and so does one that is no text at all.
FileManager.default.createFile(atPath: base.appendingPathComponent("a/making-display").path, contents: Data())
s = store("a")
check(s.stops == 1 && s.launchLine?.contains("last time;") == true, "an empty marker counts (\(s.launchLine ?? "nil"))")
FileManager.default.createFile(atPath: base.appendingPathComponent("a/making-display").path, contents: Data([0xFF, 0xFE, 0x00, 0xD8]))
s = store("a")
check(s.stops == 2 && s.holds && !s.markerPresent, "a marker that is no text counts too, and is taken (\(s.stops))")
s.tryAgain()

// #380 as it was reported (2026-11-12): five picks, each in a run of its own. In four the run's first display came up, the
// menu bar was measured, and Sill stopped as it made the display again; the third stopped in its first make. Replayed
// against the rule of 0.7.0, where a display that came up took the marker and the count back at once, and this one.
enum Stop { case firstMake, remake }
let reported: [Stop] = [.remake, .remake, .firstMake, .remake, .remake], alike = Array(repeating: Stop.remake, count: 5)
/// Whether the guard holds as each run starts: one that holds makes none, the window streams where it is, and Sill goes on.
func as070(_ stops: [Stop]) -> [Bool] {
    var count = 0
    return stops.map { stop in
        if count >= G.tripAt { return true }
        if stop == .remake { count = 0 }         // up: the count back
        count += 1                               // the marker of the make it stopped in, at the next launch
        return false
    }
}
try? FileManager.default.createDirectory(at: base.appendingPathComponent("b"), withIntermediateDirectories: true)
func asNow(_ stops: [Stop]) -> [Bool] {
    kept = 0
    return stops.map { stop in
        s = store("b")
        if s.holds { return true }
        let first = s.willMake("stage", at: when)
        guard stop == .remake else { return false }
        s.lived(first, seconds: 0.8)             // up for a moment
        s.willMake("stage", at: when)            // the marker before the old display goes…
        s.over(first)                            // …whose going leaves it, and the run ends here
        return false
    }
}
check(as070(alike) == [false, false, false, false, false], "0.7.0: five stops like the four, and it never holds (\(as070(alike)))")
check(as070(reported) == [false, false, false, true, true], "…as reported, from the fourth pick on, for the odd third one alone (\(as070(reported)))")
check(asNow(alike) == [false, false, true, true, true], "now: from the third on (\(asNow(alike)))")
check(asNow(reported) == [false, false, true, true, true], "…and as reported (\(asNow(reported)))")
s = store("b")
check(s.launchLine == nil && s.holds, "a run that made none leaves no marker, and it goes on holding")
s.tryAgain()
// A run that ends after its display was up and before Sill lived with it (ScreenCaptureKit's look, the first capture) counts.
make = s.willMake("stage", at: when)
s.lived(make, seconds: 2)
s = store("b")
check(s.stops == 1, "a stop right after a display came up counts")
s.tryAgain()
// The TEST ONLY store: the count in a file beside the marker.
let testFolder = base.appendingPathComponent("test")
var t = G.Store.test(folder: testFolder)
check(t.stops == 0 && !t.holds, "a test folder: nothing")
t.willMake("desktop", at: when)
t = G.Store.test(folder: testFolder)
t.willMake("desktop", at: when)
t = G.Store.test(folder: testFolder)
check(t.stops == 2 && t.holds && (try? String(contentsOf: testFolder.appendingPathComponent("display-make-stops"), encoding: .utf8)) == "2\n",
      "the test store's count in its file")
t.tryAgain()
check(G.Store.test(folder: testFolder).stops == 0, "Try Again written to it")

// 2,000 random lives of Sill.app against a model: each run makes displays that come up, fail, or end the run mid-way
// (a crash), quits cleanly or not, and the person may choose Try Again; never a display by itself while it holds.
for life in 0..<2_000 {
    let folder = "life\(life % 4)"
    try? FileManager.default.removeItem(at: base.appendingPathComponent(folder))
    try? FileManager.default.createDirectory(at: base.appendingPathComponent(folder), withIntermediateDirectories: true)
    kept = 0
    var model = 0
    var markerLeft = false
    for _ in 0..<Int.random(in: 1...8, using: &rng) {
        let run = store(folder)
        if markerLeft { model += 1 }                // the model: one more stop for a run that ended while making
        markerLeft = false
        check(run.stops == model && run.holds == (model >= 2), "life \(life): the count \(run.stops), the model \(model)")
        if Bool.random(using: &rng), model >= 2 { run.tryAgain(); model = 0 }
        var crashed = false
        for _ in 0..<Int.random(in: 0...3, using: &rng) {
            if run.holds { check(model >= 2, "life \(life): holds only from two"); break }   // makes none by itself
            let make = run.willMake(Bool.random(using: &rng) ? "stage" : "desktop", at: when)
            switch Int.random(in: 0...5, using: &rng) {
            case 0: run.lived(make, seconds: G.settle); model = 0                       // lived with
            case 1: run.over(make)                                                      // failed, or removed
            case 2: run.lived(make, seconds: 1); crashed = true; markerLeft = true      // up, and the run ends
            case 3:                                                                     // made again, and the run ends in that
                run.willMake("stage", at: when); run.over(make); crashed = true; markerLeft = true
            case 4:                                                                     // made again, and lived with
                let again = run.willMake("stage", at: when)
                run.over(make); run.lived(make, seconds: 9); run.lived(again, seconds: G.settle); model = 0
            default: crashed = true; markerLeft = true
            }
            if crashed { break }
        }
        if !crashed, Bool.random(using: &rng) { run.quitting() }
        check(run.markerPresent == markerLeft, "life \(life): the marker left only by a run that ended while making")
    }
}
try? FileManager.default.removeItem(at: base)

// MARK: Following the device (VirtualDesktopSize.Follow, followStep, the backing, InPlace, the lines; plan §5)

let mini = size(1218, 800), miniUp = size(800, 1218)
check(mini.turned == miniUp && size(900, 900).turned == size(900, 900) && VDS.Size(widthPt: 3, heightPt: 4, scale: 1).turned.scale == 1,
      "a size turned a quarter, its scale kept")
check(VDS.followWay == .newModes,
      "the probes' verdict (P2b and P2c, 2026-11-23): in place, by applySettings: with the size alone and a switch for a turn")
check(VDS.FollowWay.allCases == [.nextMake, .newModes, .remake], "no way by the modes listed at creation (P2b: refused, complete 1001)")

// The backing: its own pixels; following a device, a square of 4096 pixels (the encoder's widest picture, #295), never
// less than its own, which holds every iPhone's and iPad's space both ways (rule B, Noah's first try of 2026-11-24).
func bk(_ w: Int, _ h: Int) -> VDS.Backing { VDS.Backing(wide: w, high: h) }
check(VDS.backingCap == 4096, "the cap 4096 px")
check(VDS.backing(made: mini, follows: true) == bk(4096, 4096), "an iPad mini's: the cap's square")
check(VDS.backing(made: size(1376, 1032), follows: true) == bk(4096, 4096), "an iPad Pro 13-inch's: the cap's square")
check(VDS.backing(made: size(2600, 800), follows: true) == bk(5200, 4096),
      "a display made past the cap: its own pixels that way, the cap the other (\(VDS.backing(made: size(2600, 800), follows: true)))")
check(VDS.backing(made: size(1920, 1080), follows: false) == bk(3840, 2160), "a chosen size never follows: its own pixels, as every display Sill made")
check(VDS.backing(made: VDS.Size(widthPt: 1920, heightPt: 1080, scale: 1), follows: false) == bk(1920, 1080), "at 1x: its points")
check(VDS.fits(miniUp, bk(3072, 3072)) && VDS.fits(size(1536, 800), bk(3072, 3072)) && !VDS.fits(size(1537, 800), bk(3072, 3072))
      && !VDS.fits(size(800, 1537), bk(3072, 3072)) && VDS.fits(size(1536, 1536), bk(3072, 3072)),
      "fits: its pixels each way inside, to the pixel")
check(VDS.fits(size(1218, 800), bk(2436, 1600)) && !VDS.fits(miniUp, bk(2436, 1600)), "the made size's own backing holds it and not its turn")
// Every space of the table above, and every iPhone's and iPad's in a layout of its own, made for one and followed to by
// any other, either way round: inside the backing made for any of them. Noah's first try: an iPad's display (3072 px)
// and the iPhone upright with Full Screen (800×1614, 3228 px): now inside.
let anyDevice = spaces.compactMap { panel($0.1, $0.2) } + [panel(393, 793)!, size(1376, 1032), size(1032, 1376)]
for made in anyDevice {
    let b = VDS.backing(made: made, follows: true)
    for other in anyDevice {
        check(VDS.fits(other, b) && VDS.fits(other.turned, b), "\(other) both ways inside the backing made for \(made) (\(b))")
    }
}
check(VDS.fits(size(2048, 800), bk(4096, 4096)) && !VDS.fits(size(2049, 800), bk(4096, 4096)) && !VDS.fits(size(800, 2049), bk(4096, 4096)),
      "a shape past 2.56 : 1 (a Stage Manager window wider than any screen) does not fit: the next make")
for _ in 0..<2_000 {
    let made = size(Int.random(in: 800...2600, using: &rng), Int.random(in: 800...2600, using: &rng))
    let other = size(Int.random(in: 800...2048, using: &rng), Int.random(in: 800...2048, using: &rng))
    let b = VDS.backing(made: made, follows: true)
    var ok = b.wide >= made.widthPt * 2 && b.high >= made.heightPt * 2
    ok = ok && b.wide == max(VDS.backingCap, made.widthPt * 2) && b.high == max(VDS.backingCap, made.heightPt * 2)
    ok = ok && VDS.fits(made, b) && VDS.fits(other, b) && VDS.fits(other.turned, b)
    check(ok, "random backing for \(made), another device's \(other): \(b)")
}

// The step: nothing for the size it has, nothing locked; in place for every device (its panel is its space), inside the
// backing.
func step(_ way: VDS.FollowWay, to: VDS.Size = miniUp, backing: VDS.Backing = bk(4096, 4096), headless: Bool = false,
          locked: Bool = false) -> VDS.FollowStep {
    VDS.followStep(to: to, display: mini, backing: backing, way: way, headless: headless, locked: locked)
}
for way in VDS.FollowWay.allCases {
    check(step(way, to: mini) == .nothing && step(way, to: mini, headless: true, locked: true) == .nothing, "\(way): the size it has: nothing")
    check(step(way, locked: true) == .later && step(way, headless: true, locked: true) == .later, "\(way): locked: at the unlock")
}
check(step(.nextMake) == .nextMake && step(.nextMake, headless: true) == .nextMake, "no way in place: the next make")
check(step(.newModes) == .inPlace && step(.newModes, to: size(1496, 800)) == .inPlace && step(.newModes, to: size(800, 1614)) == .inPlace,
      "a turn, another device, the iPhone upright after the iPad: in place inside the backing")
check(step(.newModes, to: size(2100, 800)) == .beyondBacking && step(.newModes, backing: bk(2436, 1600)) == .beyondBacking,
      "beyond the backing: the next make (P2b: never taken)")
check(step(.remake) == .remake, "the remake (phase 3)")
check(step(.remake, headless: true) == .nextMake, "never the headless display: the Mac's only screen is never removed and made again")

// What changed the space: its room (a turn, a fold) or its controls (Full Screen), from two viewports; none known
// without a room.
func cs(_ w: Double, _ h: Double) -> CGSize { CGSize(width: w, height: h) }
let roomL = cs(1133, 744), roomU = cs(744, 1133)
check(VDS.cause(roomBefore: roomL, room: roomL, panelBefore: cs(1117, 618), panel: roomL) == .controls(hidden: true), "Full Screen on: hid")
check(VDS.cause(roomBefore: roomL, room: roomL, panelBefore: roomL, panel: cs(1117, 618)) == .controls(hidden: false), "Full Screen off: showed")
check(VDS.cause(roomBefore: roomL, room: roomL, panelBefore: cs(653, 439), panel: cs(653, 420)) == .controls(hidden: nil),
      "the pane changed under the same room, neither hidden: the pane's own change")
check(VDS.cause(roomBefore: roomL, room: roomL, panelBefore: nil, panel: roomL) == .controls(hidden: nil), "no panel before: not said which")
check(VDS.cause(roomBefore: roomL, room: cs(1133.6, 744.4), panelBefore: cs(1117, 618), panel: cs(1133.6, 744.4)) == .controls(hidden: true),
      "within a point: the same room")
check(VDS.cause(roomBefore: roomL, room: roomU, panelBefore: cs(1117, 618), panel: cs(728, 535)) == .room(turned: true), "a turn, the controls showing")
check(VDS.cause(roomBefore: roomL, room: roomU, panelBefore: roomL, panel: roomU) == .room(turned: true), "a turn, Full Screen on")
check(VDS.cause(roomBefore: cs(393, 793), room: cs(734, 393), panelBefore: cs(377, 235), panel: cs(718, 299)) == .room(turned: true),
      "an iPhone turned (its Dynamic Island's inset moves)")
check(VDS.cause(roomBefore: cs(669, 951), room: cs(669, 496), panelBefore: cs(653, 439), panel: cs(653, 480)) == .room(turned: false),
      "the Duo half folded: its room, not a turn (wider than tall now, its shorter side not the one it had)")
check(VDS.cause(roomBefore: cs(1000, 700), room: cs(1000, 1200), panelBefore: cs(984, 600), panel: cs(984, 1100)) == .room(turned: false),
      "a window resized taller than wide: not a turn")
check(VDS.cause(roomBefore: nil, room: roomL, panelBefore: nil, panel: roomL) == .unknown
      && VDS.cause(roomBefore: roomL, room: nil, panelBefore: roomL, panel: cs(1117, 618)) == .unknown, "no room from it: not known")
check(VDS.Cause.controls(hidden: true).settle == 0 && VDS.Cause.controls(hidden: nil).settle == 0 && VDS.Cause.device.settle == 0,
      "a tap, another device: at once")
check(VDS.Cause.room(turned: true).settle == 1 && VDS.Cause.room(turned: false).settle == 1 && VDS.Cause.unknown.settle == 1
      && VDS.Cause.shown.settle == 1 && VDS.Follow.settle == 1, "a turn of the hand, not known, shown again: 1 s steady")

// The follow over time: at once for a tap, 1 s steady for a turn, never within 1 s of the make or the last follow's end,
// never during a follow, a space back at the size it has or is going to nothing, the newest size winning.
let turnCause = VDS.Cause.room(turned: true), hideCause = VDS.Cause.controls(hidden: true), showCause = VDS.Cause.controls(hidden: false)
check(VDS.Follow.spacing == 1, "1 s from the make or a follow's end")
var follow = VDS.Follow(made: mini, at: 0)
check(follow.due(now: 0) == .nothing && follow.taken == mini && follow.lastChange == 0 && follow.going == nil, "made: nothing due")
follow.saw(mini, cause: turnCause, at: 0.5)
check(follow.due(now: 0.6) == .nothing, "the space it was made for: nothing")
follow.saw(miniUp, cause: turnCause, at: 4)
check(follow.due(now: 4.5) == .wait(until: 5), "turned at 4: 1 s steady (\(follow.due(now: 4.5)))")
follow.saw(miniUp, cause: hideCause, at: 4.6)
check(follow.due(now: 4.7) == .wait(until: 5) && follow.cause == turnCause, "the same space again: the settle and the cause from its first viewport")
check(follow.due(now: 5) == .follow(miniUp, turnCause), "steady 1 s: followed")
follow.started(miniUp)
check(follow.going == miniUp && follow.due(now: 5.1) == .nothing, "under way: nothing more is due")
follow.saw(mini, cause: showCause, at: 5.2)                // back while the turn is under way
check(follow.pending == mini && follow.due(now: 5.3) == .nothing, "a space back at the size it has, during a follow: pending, not due yet")
follow.took(miniUp, at: 5.6)
check(follow.taken == miniUp && follow.going == nil && follow.lastChange == 5.6 && follow.due(now: 5.7) == .wait(until: 6.6),
      "the follow ended: the one back waits 1 s from its end (\(follow.due(now: 5.7)))")
check(follow.due(now: 6.6) == .follow(mini, showCause), "…then followed back: the device's last word stands")
follow.took(mini, at: 7)
follow.saw(miniUp, cause: hideCause, at: 9)
check(follow.due(now: 9) == .follow(miniUp, hideCause), "a tap 2 s after the last follow: at once")
follow.saw(mini, cause: showCause, at: 9.1)
check(follow.due(now: 9.2) == .nothing && follow.pending == nil, "back to the size taken before it was taken: nothing changes")
var fresh = VDS.Follow(made: mini, at: 100)
fresh.saw(miniUp, cause: hideCause, at: 100.2)
check(fresh.due(now: 100.3) == .wait(until: 101) && fresh.due(now: 101) == .follow(miniUp, hideCause), "a tap within 1 s of the make: 1 s from it")
var newest = VDS.Follow(made: mini, at: 0)
newest.saw(miniUp, cause: turnCause, at: 10)
newest.saw(size(1000, 800), cause: turnCause, at: 10.5)
check(newest.due(now: 11) == .wait(until: 11.5) && newest.due(now: 11.5) == .follow(size(1000, 800), turnCause), "the newest size wins, after its own settle")
var closeBy = VDS.Follow(made: size(1446, 800), at: 0)     // made with the controls showing; Full Screen on, then a turn while it is followed
closeBy.saw(size(1218, 800), cause: hideCause, at: 10)
check(closeBy.due(now: 10) == .follow(size(1218, 800), hideCause), "Full Screen on: at once")
closeBy.started(size(1218, 800))
closeBy.saw(miniUp, cause: turnCause, at: 10.2)
closeBy.took(size(1218, 800), at: 10.5)
check(closeBy.pending == miniUp && closeBy.due(now: 11) == .wait(until: 11.5) && closeBy.due(now: 11.5) == .follow(miniUp, turnCause),
      "two changes close together: the turn after the first follow's end, 1 s steady and 1 s after it")
var takeover = VDS.Follow(made: mini, at: 0)
takeover.saw(size(1494, 800), cause: .device, at: 5)
check(takeover.due(now: 5) == .follow(size(1494, 800), .device), "another device: at once")
var shownAgain = VDS.Follow(made: mini, at: 0)
shownAgain.saw(miniUp, cause: .shown, at: 5)
check(shownAgain.due(now: 5.5) == .wait(until: 6) && shownAgain.due(now: 6) == .follow(miniUp, .shown), "shown again: 1 s steady")

// InPlace against the display the probes measured (TestDisplay: P2b, P2c, P3, P4), driven as the coordinator drives it.
typealias IP = VDS.InPlace
struct Drive { var actions: [IP.Action] = []; var end: IP.Action = .wait; var display: VDS.TestDisplay; var machine: IP; var t: Double }
func drive(from: VDS.Size, to: VDS.Size, made: VDS.Size? = nil, at start: VDS.Size? = nil, backing: VDS.Backing = bk(3072, 3072),
           knobs: VDS.TestKnobs = VDS.TestKnobs(), poll: Double = 0.02, blank: Double = 0) -> Drive {
    var d = VDS.TestDisplay(made: made ?? from, backing: backing)
    if let start, start != d.now {        // the display somewhere else first (made lying down, turned since: P2c's way)
        _ = d.apply(start, at: -10)
        var t = -10.0, asked = false
        while d.read(at: t) != start, t < -5 {
            t += 0.02
            if !asked, d.lists(start, at: t) { _ = d.switchTo(start, at: t); asked = true }
        }
    }
    d.knobs = knobs                       // its steps fail from here on, as the test asks
    var m = IP(from: from, to: to, at: 0)
    var r = Drive(display: d, machine: m, t: 0)
    var action = m.first
    var t = 0.0
    var steps = 0
    func reading(_ t: Double) -> VDS.Size? { (blank > 0 && Double.random(in: 0..<1, using: &rng) < blank) ? nil : d.read(at: t) }
    while steps < 2_000 {
        steps += 1
        r.actions.append(action)
        switch action {
        case .apply(let s):
            let answered = d.apply(s, at: t)
            action = m.applied(answered, reading: reading(t), at: t)
        case .switchTo(let s):
            let code = d.switchTo(s, at: t)
            action = m.switched(code, reading: reading(t), at: t)
        case .wait:
            t += poll
            let now = reading(t)
            action = m.saw(now, listed: now == m.goalAtOneX && d.lists(m.goal, at: t), at: t)
        case .done, .fellBack, .remove:
            r.end = action; r.display = d; r.machine = m; r.t = t
            return r
        }
    }
    r.end = .wait; r.display = d; r.machine = m; r.t = t
    return r
}
func applies(_ r: Drive) -> [VDS.Size] { r.actions.compactMap { if case .apply(let s) = $0 { return s } else { return nil } } }
func switches(_ r: Drive) -> [VDS.Size] { r.actions.compactMap { if case .switchTo(let s) = $0 { return s } else { return nil } } }

let iphone = size(1496, 800)
let same = drive(from: iphone, to: mini)
check(applies(same) == [mini] && switches(same).isEmpty, "the same orientation, smaller (P2b step e): applySettings: alone, no switch: \(same.actions.filter { $0 != .wait })")
if case .done(let ms) = same.end { check(ms >= 320 && ms <= 360, "…done when it lands, about 320 ms: \(ms)") } else { check(false, "…done: \(same.end)") }
check(same.display.now == mini, "…the display at it, at 2x")
let bigger = drive(from: mini, to: iphone)
check(applies(bigger) == [iphone] && switches(bigger).isEmpty && bigger.display.now == iphone, "larger inside the backing, the same orientation: one step")
let turn = drive(from: mini, to: miniUp)
check(applies(turn) == [miniUp] && switches(turn) == [miniUp], "a turn (P2c): applySettings: with the turn alone, then the switch: \(turn.actions.filter { $0 != .wait })")
if case .done(let ms) = turn.end { check(ms >= 640 && ms <= 700, "…done in about 650 ms, the two landings: \(ms)") } else { check(false, "…done: \(turn.end)") }
check(turn.display.now == miniUp && turn.display.now?.scale == 2, "…the display at the turn, at 2x")
// The detail line, at P2c's own times (iPad mini, case 1).
var tr = IP(from: mini, to: miniUp, at: 0)
_ = tr.applied(true, reading: mini, at: 0.285)
_ = tr.saw(size(1600, 2436).withScale(1), listed: true, at: 0.318)
_ = tr.switched(0, reading: size(1600, 2436).withScale(1), at: 0.639)
check(tr.saw(miniUp, listed: true, at: 0.650) == .done(ms: 650), "P2c's turn: done at 650 ms")
check(tr.traceLine(said: false) == "Virtual Desktop: in place: applySettings: with 800×1218 alone answered YES at +285 ms; at 1600×2436 @1× at +318 ms; "
      + "800×1218 @2× listed usable at +318 ms; switch to 800×1218 @2×: complete 0 at +639 ms; at 800×1218 @2× at +650 ms.",
      "the turn's detail line: \(tr.traceLine(said: false))")
check(tr.traceLine(said: true).hasPrefix("Virtual Desktop: in place (TEST ONLY: said, the display as the probes measured it): "),
      "a test host's says TEST ONLY")
let back = drive(from: miniUp, to: mini, made: mini, at: miniUp)
check(back.display.made == mini && applies(back) == [mini] && switches(back).isEmpty && back.display.now == mini,
      "back to the made orientation from the turn (P2c's way back): one step, at 2x")
let upUp = drive(from: miniUp, to: size(800, 1496), made: mini, at: miniUp)
check(switches(upUp) == [size(800, 1496)] && upUp.display.now == size(800, 1496), "upright to another upright size: 1x first, then the switch")
let madeUp = drive(from: miniUp, to: mini, made: miniUp)
check(switches(madeUp).isEmpty && applies(madeUp) == [mini] && madeUp.display.now == mini,
      "a display made upright turned to lie down: one step at 2x (P3 and P4: 589×1189 made, then 1101×589 at once)")
let refused = drive(from: mini, to: miniUp, knobs: VDS.TestKnobs(switchRefused: true))
check(refused.end == .fellBack(.switchRefused(1001), ms: refused.machine.ms(refused.t)) && applies(refused) == [miniUp, mini] && refused.display.now == mini,
      "the switch refused: back to the room by applySettings: alone, at 2x, the next make: \(refused.end), \(String(describing: refused.display.now))")
let stuck = drive(from: mini, to: miniUp, knobs: VDS.TestKnobs(switchRefused: true, stuck: true))
check(stuck.end == .remove(.switchRefused(1001)) && stuck.display.now == size(1600, 2436).withScale(1),
      "…and the way back never lands: removed, never left at 1x: \(stuck.end), \(String(describing: stuck.display.now))")
let late = drive(from: mini, to: miniUp, knobs: VDS.TestKnobs(late: true))
if case .fellBack(.late, let ms) = late.end {
    check(applies(late) == [miniUp] && ms >= 2000 && ms <= 2100, "nothing lands: back where it is after 2 s, nothing more asked: \(ms)")
} else { check(false, "nothing lands: fell back late: \(late.end)") }
let beyond = drive(from: mini, to: size(1900, 800))
check(beyond.end == .fellBack(.late, ms: beyond.machine.ms(beyond.t)) && beyond.display.now == mini, "a size beyond the backing asked anyway: never taken, falls back")
let blanks = drive(from: mini, to: miniUp, blank: 0.3)
check(blanks.end == .done(ms: blanks.machine.ms(blanks.t)) && blanks.display.now == miniUp, "a display that reads nothing now and then: still done")
// An iPhone 15 Pro's four layouts followed in place on a display made at 589×1189 in a 4096-pixel backing, as P3 and P4
// did on Noah's Mac: on its side with Full Screen in one step (P3: 324 ms); on its side with its controls, 1297×540, in one
// step; upright with its controls, 866×540, its pixels at 1x first and then the switch (P4: 664 ms, from 898×560); and
// back upright with Full Screen in one step. Then a size under the line (P3's 1077×448): its 2x mode never listed, back.
let upPro = size(589, 1189), sidePro = size(1101, 589), sideBar = size(1297, 540), upBar = size(866, 540)
func doneMs(_ r: Drive) -> Int { if case .done(let ms) = r.end { return ms } else { return -1 } }
let proSide = drive(from: upPro, to: sidePro, made: upPro, backing: bk(4096, 4096))
check(switches(proSide).isEmpty && applies(proSide) == [sidePro] && proSide.display.now == sidePro && (320...360).contains(doneMs(proSide)),
      "iPhone on its side with Full Screen: one step at 2x, about 320 ms (\(doneMs(proSide)))")
let proBar = drive(from: sidePro, to: sideBar, made: upPro, at: sidePro, backing: bk(4096, 4096))
check(switches(proBar).isEmpty && proBar.display.now == sideBar && doneMs(proBar) > 0, "…its controls on its side: 1297×540 in one step (\(proBar.end))")
let proPane = drive(from: sideBar, to: upBar, made: upPro, at: sideBar, backing: bk(4096, 4096))
check(applies(proPane) == [upBar] && switches(proPane) == [upBar] && proPane.display.now == upBar && (640...700).contains(doneMs(proPane)),
      "…upright with its controls: 866×540 at 1732×1080 @1× first, then the switch, about 650 ms (\(proPane.actions.filter { $0 != .wait }), \(doneMs(proPane)))")
let proPaneP4 = drive(from: size(898, 560), to: upBar, made: upPro, at: size(898, 560), backing: bk(4096, 4096))
let p4Steps = drive(from: upPro, to: size(800, 540), made: upPro, backing: bk(4096, 4096))
check(switches(proPaneP4) == [upBar] && switches(p4Steps) == [size(800, 540)] && p4Steps.display.now == size(800, 540),
      "…as P4 did it from 898×560, and 800×540 the same way (P4: 639 ms)")
check(VDS.TestDisplay.oneXFirst(upBar, made: sideBar) && !VDS.TestDisplay.oneXFirst(size(898, 560), made: upPro)
      && !VDS.TestDisplay.oneXFirst(sideBar, made: upPro) && !VDS.TestDisplay.oneXFirst(size(800, 800), made: upPro),
      "…whatever the display was made at; 898×560, 1297×540 and 800×800 at 2x at once (P4)")
let proBack = drive(from: upBar, to: upPro, made: upPro, at: upBar, backing: bk(4096, 4096))
check(switches(proBack).isEmpty && proBack.display.now == upPro && doneMs(proBack) > 0, "…back upright with Full Screen: one step (P3)")
let notKept = drive(from: upPro, to: size(1077, 448), made: upPro, backing: bk(4096, 4096))
if case .fellBack(.notListed, let ms) = notKept.end {
    check(applies(notKept) == [size(1077, 448), upPro] && switches(notKept).isEmpty && notKept.display.now == upPro && (1640...1720).contains(ms),
          "a size under the line (P3's 1077×448): at 2154×896 @1×, its 2x never listed, back at 589×1189 @2× in about 1.7 s (\(ms))")
} else { check(false, "a size under the line: fell back, not listed: \(notKept.end)") }
let notKeptShort = drive(from: size(800, 1614), to: sidePro, made: size(800, 1614), backing: bk(4096, 4096), knobs: VDS.TestKnobs(shortOneX: true))
check(notKeptShort.end == .fellBack(.notListed, ms: notKeptShort.machine.ms(notKeptShort.t)) && notKeptShort.display.now == size(800, 1614),
      "short-1x: an iPhone's size in place falls back the same way (\(notKeptShort.end))")

// What a follow that did not land teaches (saysNotKept): of a display back at its size, that macOS does not keep the new one, but
// for one it has kept in this run; of a display that took neither, nothing.
check(VDS.saysNotKept(size(1077, 448), outcome: notKept.end, had: [VDS.id(upPro)]), "a size under the line, the display back at its own: not kept, never asked again this run")
check(!VDS.saysNotKept(size(1077, 448), outcome: notKept.end, had: [VDS.id(upPro), VDS.id(size(1077, 448))]), "…not of a size this Mac has had in this run")
check(VDS.saysNotKept(miniUp, outcome: late.end, had: []) && !VDS.saysNotKept(miniUp, outcome: late.end, had: [VDS.id(miniUp)]), "…the same of one that nothing landed on")
// A make that did not come up at an iPhone's size (afterMake) teaches it the same way: never the first time of one this Mac has had.
check(VDS.saysNotKept(size(589, 1189), had: []) && VDS.saysNotKept(size(589, 1189), had: [VDS.id(size(1189, 589))]) && !VDS.saysNotKept(size(589, 1189), had: [VDS.id(size(589, 1189))]),
      "a make at a size never had: learnt; at one this Mac has had, asked once more")
check(!VDS.saysNotKept(miniUp, outcome: stuck.end, had: []) && !VDS.saysNotKept(miniUp, outcome: turn.end, had: []) && !VDS.saysNotKept(miniUp, outcome: .wait, had: []),
      "a display that took neither says nothing of the size, nor does one that landed")
// The night of 2026-12-26 on Noah's Mac, 02:36:39: the Duo turned to its side, and macOS read no mode of the display any more.
let duoUp = size(979, 612), duoSide = size(1402, 850)
var unread = IP(from: duoUp, to: duoSide, at: 0)
check(unread.applied(true, reading: nil, at: 0.31) == .wait && unread.saw(nil, listed: false, at: 2.30) == .wait
      && unread.saw(nil, listed: false, at: 2.331) == .apply(duoUp) && unread.applied(true, reading: nil, at: 2.643) == .wait, "no mode read: waited for, then back")
let night = unread.saw(nil, listed: false, at: 4.644)
check(night == .remove(.late) && !VDS.saysNotKept(duoSide, outcome: night, had: []) && !VDS.saysNotKept(duoSide, outcome: night, had: [VDS.id(duoSide)]),
      "…neither landed: it goes, and 1402×850 is made at the next (\(night))")
check(VDS.device(space: CGSize(width: 935, height: 567), screen: VDS.Screen(pixelWidth: 2853, pixelHeight: 2007, scale: 3, phone: true)) == duoSide,
      "…pixel for pixel, as before")
check(unread.traceLine(said: false) == "Virtual Desktop: in place: applySettings: with 1402×850 alone answered YES at +310 ms; the display did not change in time at +2331 ms, at no mode macOS reads; "
      + "applySettings: with 979×612 alone answered YES at +2643 ms; the display did not change in time at +4644 ms, at no mode macOS reads.", "its line says what macOS read: \(unread.traceLine(said: false))")
check(late.machine.traceLine(said: false).hasSuffix(", at 1218×800."), "…or where it still is: \(late.machine.traceLine(said: false))")

// By hand: each step refused or late on the way, and the way back that needs the switch too.
var h = IP(from: mini, to: miniUp, at: 0)
check(h.first == .apply(miniUp) && h.goal == miniUp && h.before == mini, "the first step: the size asked, alone")
check(h.applied(false, reading: mini, at: 0.3) == .fellBack(.refused, ms: 300) && h.phase == .ended, "applySettings: NO, the display where it was: fell back, nothing more")
h = IP(from: mini, to: miniUp, at: 0)
check(h.applied(true, reading: mini, at: 0.3) == .wait && h.phase == .land && abs(h.deadline - 2.3) < 1e-9, "YES: it waits for the display, 2 s")
check(h.saw(nil, listed: false, at: 0.5) == .wait && h.saw(mini, listed: false, at: 2.29) == .wait, "nothing read, or unchanged: it waits")
check(h.saw(size(1000, 700), listed: false, at: 0.6) == .apply(mini) && h.goal == mini && h.before == size(1000, 700) && h.failure == .elsewhere(size(1000, 700)),
      "elsewhere: back to where it was")
check(h.applied(true, reading: size(1000, 700), at: 0.9) == .wait && h.saw(mini, listed: false, at: 1.2) == .fellBack(.elsewhere(size(1000, 700)), ms: 1200),
      "…landed back at 2x: fell back, saying why")
h = IP(from: mini, to: miniUp, at: 0)
_ = h.applied(true, reading: mini, at: 0.3)
check(h.saw(mini, listed: false, at: 2.31) == .fellBack(.late, ms: 2310) && h.failure == .late, "late, where it was: fell back, nothing asked")
h = IP(from: mini, to: miniUp, at: 0)
_ = h.applied(true, reading: mini, at: 0.3)
check(h.saw(size(1600, 2436).withScale(1), listed: false, at: 0.35) == .wait && h.phase == .listing && abs(h.deadline - 1.35) < 1e-9,
      "its 1x: wait for the listing, 1 s")
check(h.saw(size(1600, 2436).withScale(1), listed: false, at: 1.34) == .wait, "…not listed yet: waits")
check(h.saw(size(1600, 2436).withScale(1), listed: false, at: 1.36) == .apply(mini) && h.failure == .notListed, "…never listed: back")
h = IP(from: mini, to: miniUp, at: 0)
_ = h.applied(true, reading: mini, at: 0.3)
_ = h.saw(size(1600, 2436).withScale(1), listed: false, at: 0.35)
check(h.saw(size(1600, 2436).withScale(1), listed: true, at: 0.5) == .switchTo(miniUp), "…listed a little later: the switch then")
check(h.saw(miniUp, listed: true, at: 0.6) == .wait, "…and nothing more until the switch answers")
h = IP(from: mini, to: miniUp, at: 0)
_ = h.applied(true, reading: mini, at: 0.3)
_ = h.saw(size(1600, 2436).withScale(1), listed: false, at: 0.35)
check(h.saw(miniUp, listed: false, at: 0.5) == .done(ms: 500), "…2x taken by macOS itself while it waits for the listing: done")
h = IP(from: mini, to: miniUp, at: 0)
_ = h.applied(true, reading: mini, at: 0.3)
_ = h.saw(size(1600, 2436).withScale(1), listed: false, at: 0.35)
check(h.saw(size(1000, 700), listed: false, at: 0.5) == .apply(mini) && h.failure == .elsewhere(size(1000, 700)), "…elsewhere while it waits: back")
h = IP(from: mini, to: miniUp, at: 0)
_ = h.applied(true, reading: mini, at: 0.3)
check(h.saw(size(1600, 2436).withScale(1), listed: true, at: 0.35) == .switchTo(miniUp) && h.phase == .switchAsked, "listed as it lands: the switch")
check(h.saw(miniUp, listed: true, at: 0.4) == .wait, "nothing read while the switch is asked")
check(h.switched(nil, reading: size(1600, 2436).withScale(1), at: 0.4) == .apply(mini) && h.failure == .notListed, "the mode not found: back")
h = IP(from: mini, to: miniUp, at: 0)
_ = h.applied(true, reading: mini, at: 0.3)
_ = h.saw(size(1600, 2436).withScale(1), listed: true, at: 0.35)
check(h.switched(0, reading: size(1600, 2436).withScale(1), at: 0.7) == .wait && h.phase == .switching && abs(h.deadline - 2.2) < 1e-9,
      "complete 0: waits 1.5 s for 2x")
check(h.saw(size(1600, 2436).withScale(1), listed: true, at: 2.19) == .wait, "…not yet")
check(h.saw(size(1600, 2436).withScale(1), listed: true, at: 2.21) == .apply(mini) && h.failure == .switchLate, "…never 2x: back")
check(h.applied(true, reading: size(1600, 2436).withScale(1), at: 2.5) == .wait && h.saw(mini, listed: false, at: 2.8) == .fellBack(.switchLate, ms: 2800),
      "…back at the room: fell back")
h = IP(from: mini, to: miniUp, at: 0)
_ = h.applied(true, reading: mini, at: 0.3)
_ = h.saw(size(1600, 2436).withScale(1), listed: true, at: 0.35)
check(h.switched(1001, reading: size(1600, 2436).withScale(1), at: 0.7) == .apply(mini) && h.failure == .switchRefused(1001), "refused: back")
check(h.applied(false, reading: size(1600, 2436).withScale(1), at: 1.0) == .remove(.switchRefused(1001)), "the way back refused too: removed, saying the first why")
// The way back to an upright size needs the switch as well: from 800×1218 (made lying down), a follow that went elsewhere.
h = IP(from: miniUp, to: mini, at: 0)
_ = h.applied(true, reading: miniUp, at: 0.3)
check(h.saw(size(1000, 700), listed: false, at: 0.6) == .apply(miniUp), "an upright display's follow gone elsewhere: back to upright")
_ = h.applied(true, reading: size(1000, 700), at: 0.9)
check(h.saw(size(1600, 2436).withScale(1), listed: true, at: 1.2) == .switchTo(miniUp), "…its 1x, then its switch")
check(h.switched(0, reading: size(1600, 2436).withScale(1), at: 1.5) == .wait && h.saw(miniUp, listed: true, at: 1.6) == .fellBack(.elsewhere(size(1000, 700)), ms: 1600),
      "…back upright at 2x: fell back")
h = IP(from: miniUp, to: mini, at: 0)
_ = h.applied(true, reading: miniUp, at: 0.3)
_ = h.saw(size(1000, 700), listed: false, at: 0.6)
_ = h.applied(true, reading: size(1000, 700), at: 0.9)
check(h.saw(size(1000, 700), listed: false, at: 2.9) == .remove(.elsewhere(size(1000, 700))), "the way back late: removed")
check(h.saw(mini, listed: false, at: 3) == .wait && h.applied(true, reading: mini, at: 3) == .wait, "ended: nothing more")

// 2,000 random follows against the display as measured, its steps refused, late or stuck now and then: it ends in
// bounded time, done only at `to` at 2x, fallen back only at `from` at 2x, never at 1x unless removed, each switch to a
// size macOS listed as it read that size's 1x, each size asked at most once.
let shapes = [mini, miniUp, iphone, iphone.turned, size(1376, 1032), size(1032, 1376), size(1137, 800), size(1900, 800), size(800, 1900)]
for run in 0..<2_000 {
    let made = [mini, miniUp, iphone][run % 3]
    let from = Bool.random(using: &rng) ? made : made.turned
    var to = shapes.randomElement(using: &rng)!
    if to == from { to = from.turned == from ? mini : from.turned }
    let knobs = VDS.TestKnobs(switchRefused: Int.random(in: 0..<5, using: &rng) == 0, stuck: Int.random(in: 0..<3, using: &rng) == 0,
                              late: Int.random(in: 0..<8, using: &rng) == 0)
    let r = drive(from: from, to: to, made: made, at: from, knobs: knobs, poll: Double.random(in: 0.005...0.06, using: &rng),
                  blank: run % 4 == 0 ? 0.2 : 0)
    var bad: String?
    let atOneX = r.display.now?.scale == 1
    switch r.end {
    case .done:
        if r.display.now != to { bad = "done at \(String(describing: r.display.now))" }
    case .fellBack:
        if r.display.now != from { bad = "fell back at \(String(describing: r.display.now))" }
    case .remove:
        if r.display.now == from || r.display.now == to { bad = "removed at \(String(describing: r.display.now))" }
    default:
        bad = "never ended: \(r.end)"
    }
    if bad == nil, atOneX { if case .remove = r.end {} else { bad = "left at 1x: \(String(describing: r.display.now)), \(r.end)" } }
    if bad == nil, r.t > 2 * (IP.landWait + IP.listWait + IP.switchWait) + 0.5 { bad = "took \(r.t) s" }
    let asked = applies(r)
    if bad == nil, asked.filter({ $0 == to }).count > 1 || asked.filter({ $0 == from }).count > 1 || asked.first != to { bad = "asked \(asked)" }
    if bad == nil, switches(r).contains(where: { $0 != to && $0 != from }) { bad = "switched to \(switches(r))" }
    let fitsTo = VDS.fits(to, bk(3072, 3072))
    if bad == nil, !knobs.late, !knobs.switchRefused, fitsTo, r.end != .done(ms: r.machine.ms(r.t)) { bad = "a clean follow inside the backing not done: \(r.end)" }
    if bad == nil, knobs.late, r.end != .fellBack(.late, ms: r.machine.ms(r.t)) { bad = "nothing lands, not fallen back late: \(r.end)" }
    if bad == nil, !fitsTo, case .done = r.end { bad = "beyond the backing, done" }
    check(bad == nil, "random follow \(run) \(from)→\(to) on \(made) \(knobs): \(bad ?? "") \(r.actions.filter { $0 != .wait })")
}

// The lines (the plan's words, Noah's "… turned; followed in place in N ms").
func line(_ why: VDS.Cause, _ step: VDS.FollowStep, _ outcome: IP.Action? = nil, device: String = "iPad mini", to: VDS.Size = miniUp) -> String? {
    VDS.followLine(device: device, why: why, from: mini, to: to, step: step, outcome: outcome, hz: 60, backing: bk(4096, 4096))
}
check(line(turnCause, .inPlace, .done(ms: 650)) == "Virtual Desktop: iPad mini turned; followed in place in 650 ms: 800×1218 pt @2× at 60 Hz.",
      "in place: \(line(turnCause, .inPlace, .done(ms: 650)) ?? "nil")")
check(line(hideCause, .inPlace, .done(ms: 320), to: size(1218, 800)) == "Virtual Desktop: iPad mini hid its controls; followed in place in 320 ms: 1218×800 pt @2× at 60 Hz.",
      "Full Screen on: \(line(hideCause, .inPlace, .done(ms: 320), to: size(1218, 800)) ?? "nil")")
check(line(showCause, .inPlace, .done(ms: 330), to: size(1446, 800)) == "Virtual Desktop: iPad mini showed its controls; followed in place in 330 ms: 1446×800 pt @2× at 60 Hz.",
      "Full Screen off: \(line(showCause, .inPlace, .done(ms: 330), to: size(1446, 800)) ?? "nil")")
for why in [VDS.Cause.room(turned: false), .controls(hidden: nil), .unknown] {
    check(line(why, .inPlace, .done(ms: 300), to: size(1000, 800)) == "Virtual Desktop: iPad mini's picture changed size; followed in place in 300 ms: 1000×800 pt @2× at 60 Hz.",
          "\(why): \(line(why, .inPlace, .done(ms: 300), to: size(1000, 800)) ?? "nil")")
}
check(line(.device, .inPlace, .done(ms: 300), device: "iPhone", to: iphone) == "Virtual Desktop: iPhone shows it now; followed in place in 300 ms: 1496×800 pt @2× at 60 Hz.",
      "another device: \(line(.device, .inPlace, .done(ms: 300), device: "iPhone", to: iphone) ?? "nil")")
check(line(.shown, .inPlace, .done(ms: 640)) == "Virtual Desktop: iPad mini shows it again; followed in place in 640 ms: 800×1218 pt @2× at 60 Hz.",
      "shown again: \(line(.shown, .inPlace, .done(ms: 640)) ?? "nil")")
check(line(turnCause, .inPlace, .fellBack(.switchRefused(1001), ms: 980))
      == "Virtual Desktop: iPad mini turned; not followed in place: macOS refused the switch to its 2x mode (complete 1001); back at 1218×800 pt @2× in 980 ms; the next one is made at 800×1218 pt.",
      "fallen back: \(line(turnCause, .inPlace, .fellBack(.switchRefused(1001), ms: 980)) ?? "nil")")
check(line(turnCause, .inPlace, .remove(.switchRefused(1001)))
      == "Virtual Desktop: iPad mini turned; not followed in place: macOS refused the switch to its 2x mode (complete 1001), and it did not come back to 1218×800 pt @2×; removed it: the next one is made at 800×1218 pt.",
      "removed: \(line(turnCause, .inPlace, .remove(.switchRefused(1001))) ?? "nil")")
check(line(.device, .beyondBacking, device: "iPad", to: size(2200, 800))
      == "Virtual Desktop: iPad shows it now; 2200×800 pt @2× is beyond the backing it was made with (4096×4096 px); the next one is made at 2200×800 pt.",
      "beyond: \(line(.device, .beyondBacking, device: "iPad", to: size(2200, 800)) ?? "nil")")
check(line(turnCause, .nextMake) == "Virtual Desktop: iPad mini turned; the next one is made at 800×1218 pt.", "the next make, as before")
check(line(.room(turned: false), .remake, device: "iPad", to: size(1000, 800)) == "Virtual Desktop: iPad's picture changed size; made again at 1000×800 pt.",
      "a space that is no turn, remade")
check(VDS.followLine("Headless display", device: "iPhone", why: turnCause, from: mini, to: miniUp, step: .inPlace, outcome: .done(ms: 700))
      == "Headless display: iPhone turned; followed in place in 700 ms: 800×1218 pt @2×.", "the headless display's, no rate known")
check(line(turnCause, .nothing) == nil && line(turnCause, .later) == nil && line(turnCause, .inPlace) == nil && line(turnCause, .inPlace, .wait) == nil,
      "nothing done, or not yet: no line")
for (f, w) in [(IP.Failure.refused, "applySettings: answered NO"), (.late, "the display did not change in time"),
               (.elsewhere(size(1000, 700)), "the display went to 1000×700 instead"), (.elsewhere(nil), "the display went to no mode instead"),
               (.notListed, "macOS did not list its 2x mode as usable"), (.switchLate, "the switch did not land in time")] {
    check(IP.failureWords(f) == w, "\(f): \(IP.failureWords(f))")
}

// TEST ONLY: SILL_TEST_VD_STEPS, the said display's steps made to fail.
check(VDS.testSteps(environment: [:], on: true) == (VDS.TestKnobs(), nil), "no variable: as measured, no line")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "switch-refused"], on: true).knobs == VDS.TestKnobs(switchRefused: true), "switch-refused")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "switch-refused, Stuck,late"], on: true).knobs == VDS.TestKnobs(switchRefused: true, stuck: true, late: true),
      "all three, spaced and in capitals")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "switch-refused"], on: true).line
      == "Test Virtual Desktop: its said display's steps: switch-refused (SILL_TEST_VD_STEPS), not as the probes measured them.", "its line")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "switch-refused,sideways"], on: true).knobs == VDS.TestKnobs()
      && VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "sideways"], on: true).line?.contains("ignored: it takes switch-refused, stuck, late, short-1x, rate-refused, main, main-kept, main-follow, make-refused, color-refused, color-untold, color-told, apps-keep and made-30 (24 to 120), separated") == true,
      "an unknown word: ignored whole, said")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "late"], on: false).knobs == VDS.TestKnobs()
      && VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "late"], on: false).line?.contains("ignored: it needs a test host's Virtual Desktop") == true,
      "without the test host's Virtual Desktop: ignored, said")

// 2,000 random spaces, each change a tap or a turn, the follows in place taking a random while: a follow only to a size
// the space has kept for its cause's settle (none for a tap, 1 s for a turn), 1 s after the make or the last follow's end,
// never while one is under way, never to the size the display has; always once those have passed; and the display ends
// at the space's last size once the device keeps still.
let rooms = [mini, miniUp, size(1446, 800), size(1089, 800), size(1000, 800), size(1494, 800), size(800, 1614)]
for run in 0..<2_000 {
    var tracker = VDS.Follow(made: mini, at: 0)
    var room = mini, roomSince = 0.0, cause = VDS.Cause.device, last = 0.0, taken = mini, t = 0.0
    var going: (size: VDS.Size, until: Double)?
    var bad: String?
    while t < 40, bad == nil {
        t += Double.random(in: 0.05...0.7, using: &rng)
        if let g = going, t >= g.until { tracker.took(g.size, at: t); taken = g.size; last = t; going = nil }
        if t < 30, Double.random(in: 0..<1, using: &rng) < (run % 3 == 0 ? 0.5 : 0.15) {
            let next = rooms.randomElement(using: &rng)!
            let c: VDS.Cause = Bool.random(using: &rng) ? .controls(hidden: Bool.random(using: &rng)) : .room(turned: Bool.random(using: &rng))
            if next != room { room = next; roomSince = t; cause = c }
        }
        tracker.saw(room, cause: cause, at: t)
        switch tracker.due(now: t) {
        case .follow(let s, let c):
            if going != nil { bad = "followed \(s) at \(t) while one is under way" }
            if s != room || s == taken || t - roomSince < c.settle - 1e-9 || t - last < 1 - 1e-9 || c != cause {
                bad = "followed \(s) (\(c)) at \(t): the space \(room) (\(cause)) since \(roomSince), the last change \(last)"
            }
            tracker.started(s)
            going = (s, t + Double.random(in: 0.3...0.8, using: &rng))
        case .wait(let until):
            if going != nil || room == taken || until <= t { bad = "a wait at \(t) until \(until) for \(room), \(taken) taken" }
            if until > max(roomSince + cause.settle, last + 1) + 1e-9 { bad = "waits past its time at \(t): \(until)" }
        case .nothing:
            if going == nil, room != taken { bad = "nothing at \(t) with \(room) since \(roomSince), \(taken) taken" }
        }
    }
    if bad == nil, going == nil, taken != room { bad = "ended at \(taken), the space \(room)" }
    check(bad == nil, "random spaces \(run): \(bad ?? "")")
}

// MARK: Following the rate (Noah, 2026-12-20: made at 30, it stayed at 30 once he chose 120)

// The screens of devices that left: they count for the hold and no longer, and say when the next stops.
var gone = VDS.ScreensLeft()
check(gone.counting(at: 0, hold: 5).isEmpty && gone.next(after: 0, hold: 5) == nil, "left: none")
func hz(_ l: [VDS.ScreensLeft.Left]) -> [Int?] { l.map(\.hz) }
gone.left(120, asks: 80, at: 10, hold: 5); gone.left(nil, asks: 60, at: 12, hold: 5)
check(hz(gone.counting(at: 14.9, hold: 5)) == [120, nil] && gone.counting(at: 14.9, hold: 5).map(\.asks) == [80, 60] && hz(gone.counting(at: 15, hold: 5)) == [nil] && gone.counting(at: 17, hold: 5).isEmpty, "left: each counts 5 s")
check(gone.next(after: 12, hold: 5) == 15 && gone.next(after: 15, hold: 5) == 17 && gone.next(after: 17, hold: 5) == nil, "left: the next to stop counting")
check(hz(gone.counting(at: 30, hold: 30)) == [120, nil], "left: a longer wait chosen meanwhile holds them longer")
gone.left(60, asks: 60, at: 16, hold: 5)
check(gone.left.count == 2 && gone.left.last == VDS.ScreensLeft.Left(hz: 60, asks: 60, at: 16), "left: one past the hold forgotten as another leaves")

// The step: nothing for the rate last asked, later while locked or busy, else in place up to the rate it was made at and made again for a
// higher one (its apps would draw at the old rate), shown or not.
check(VDS.rateStep(wanted: 30, asked: 30, locked: false, busy: false) == .nothing, "rate step: the same: nothing")
check(VDS.rateStep(wanted: 120, asked: 30, locked: false, busy: false) == .remake && VDS.rateStep(wanted: 61, asked: 60, locked: false, busy: false) == .remake,
      "rate step: 30 to 120 made again, never raised in place")
func step(_ to: Int, at asked: Int, made: Int, keeps: Bool = false) -> VDS.RateStep { VDS.rateStep(wanted: to, asked: asked, made: made, keeps: keeps, locked: false, busy: false) }
check(step(60, at: 80, made: 80) == .inPlace && step(80, at: 60, made: 80) == .inPlace, "rate step: made at 80, Low Power Mode on (60) and off (80): both in place")
check(step(80, at: 120, made: 120) == .inPlace && step(120, at: 80, made: 120) == .inPlace && step(120, at: 60, made: 120) == .inPlace, "rate step: made at 120: to 80 and back, in place")
check(step(120, at: 80, made: 80) == .remake && step(120, at: 60, made: 80) == .remake && step(91, at: 60, made: 80) == .remake, "rate step: over the rate it was made at: made again")
check(step(100, at: 60, made: 30) == .remake && step(30, at: 60, made: 30) == .inPlace, "rate step: one macOS had raised: only down")
// Where its apps were seen to stay at the rate a display was made at.
check(step(60, at: 80, made: 80, keeps: true) == .remake && step(80, at: 120, made: 120, keeps: true) == .remake, "rate step: apps keep the made rate: 80 on 60, 120 on 80 are uneven: made again at once")
check(step(60, at: 120, made: 120, keeps: true) == .inPlace && step(120, at: 60, made: 120, keeps: true) == .inPlace && step(40, at: 80, made: 80, keeps: true) == .inPlace,
      "…120 on 60, back at 120, 80 on 40 are even: in place all the same")
check(VDS.rateWithSize(wanted: 60, asked: 120) == 60 && VDS.rateWithSize(wanted: 120, asked: 60) == 60 && VDS.rateWithSize(wanted: nil, asked: 80) == 80
      && VDS.rateWithSize(wanted: 80, asked: 120) == 120 && VDS.rateWithSize(wanted: 60, asked: 80) == 80 && VDS.rateWithSize(wanted: 0, asked: 80) == 0,
      "a size followed in place takes a lower rate with it where the old one is even on it, any other after it")
check(VDS.remadeRateLine(made: 60, to: 120)
      == "Virtual Desktop: 120 Hz from now on (it was made at 60 Hz, which its apps would keep drawing at); removed it: the next one is made at 120 Hz.", "the line of one made again")
check(VDS.remadeRateLine(made: 80, to: 60, next: 120).hasSuffix("removed it: the next one is made at 120 Hz.")
      && VDS.rateLine(VDS.RateInPlace(size: mini, from: 80, to: 60, at: 0), outcome: .remake(.refused, ms: 2), next: 120)?.hasSuffix("removed it: the next one is made at 120 Hz.") == true,
      "…and the rate the next one is made at, where that is another")
// What a display link says: the middle gap of its last ticks.
let steady = (0..<20).map { 5 + Double($0) / 80 }
check(abs((VDS.appsRate(steady, now: 5.22) ?? 0) - 80) < 0.01, "a link at 80")
check(abs((VDS.appsRate((0..<12).filter { $0 != 8 && $0 != 9 }.map { Double($0) / 120 }, now: 0.1) ?? 0) - 120) < 0.01, "…two ticks missed while the main thread was busy change nothing")
check(VDS.appsRate(Array(steady.prefix(6)), now: 5.06) == nil && VDS.appsRate([], now: 0) == nil && VDS.appsRate(steady, now: 5.5) == nil && VDS.appsRate(steady, now: 5.45) != nil
      && VDS.appsRate([Double](repeating: 1, count: 9), now: 1) == nil, "…too few, none, none since a quarter of a second, no time between them: not known")
let turnedRate = (0..<9).map { Double($0) / 60 } + (1...6).map { 8.0 / 60 + Double($0) / 80 }
check(abs((VDS.appsRate(turnedRate, now: 0.21) ?? 0) - 80) < 0.01, "…the last ticks alone count once it turned")
check(VDS.evenOn(80, hz: 80) && VDS.evenOn(119.88, hz: 60) && VDS.evenOn(78.5, hz: 80) && VDS.evenOn(120, hz: 30) && !VDS.evenOn(120, hz: 80) && !VDS.evenOn(60, hz: 80)
      && !VDS.evenOn(80, hz: 60) && !VDS.evenOn(30, hz: 120) && !VDS.evenOn(60, hz: 120) && !VDS.evenOn(100, hz: 80) && !VDS.evenOn(0, hz: 0), "even on a display: its rate or a multiple, and never fewer")
check(VDS.rateStep(wanted: 30, asked: 120, locked: false, busy: false) == .inPlace, "rate step: 120 to 30 in place")
check(VDS.rateStep(wanted: 60, asked: 30, locked: true, busy: false) == .later, "rate step: locked: later")
check(VDS.rateStep(wanted: 60, asked: 30, locked: false, busy: true) == .later, "rate step: busy: later")
check(VDS.rateStep(wanted: 60, asked: 60, locked: true, busy: true) == .nothing, "rate step: the same, locked and busy: nothing")
// One that stays though no device shows it (Noah, 2026-12-24): never removed for a higher rate, which nothing would make again.
check(VDS.rateStep(wanted: 120, asked: 60, locked: false, busy: false, waits: true) == .later, "rate step: higher, and no device shows it: when one does")
check(VDS.rateStep(wanted: 60, asked: 120, locked: false, busy: false, waits: true) == .inPlace, "rate step: …lower: in place all the same")
check(VDS.rateStep(wanted: 60, asked: 60, locked: false, busy: false, waits: true) == .nothing, "rate step: …the same: nothing")
check(VDS.rateStep(wanted: 90, asked: 60, made: 90, locked: false, busy: false, waits: true) == .later, "rate step: …up to the rate it was made at: when a device shows it")
check(VDS.rateStep(wanted: 60, asked: 90, made: 90, locked: false, busy: false, waits: true) == .later
      && VDS.rateStep(wanted: 60, asked: 90, made: 90, locked: false, busy: false) == .inPlace, "rate step: …lower, uneven for apps that would not follow, so it might have to be made again: when a device shows it")
check(VDS.rateStep(wanted: 60, asked: 120, made: 120, keeps: true, locked: false, busy: false, waits: true) == .inPlace, "rate step: …lower and even whatever they do: in place")
check(VDS.rateStep(wanted: nil, asked: 60, locked: false, busy: false) == .nothing, "rate step: none known: nothing")
// The rate it should have: the chosen one, else the fastest connected screen's, whatever the limit; none with no device and no
// choice (the last device gone changes nothing), a chosen one with no device all the same.
func want(_ screens: [Int?], left: [Int?] = [], choice: Int = 0, asked: Int? = 60, limit: Int = 120, has: Int = 120) -> Int? {
    VDS.rateWanted(choice: choice, screens: screens, left: left.map { .init(hz: $0, asks: $0 ?? 60, at: 0) }, asked: asked, limit: limit, has: has)
}
check(want([120], limit: 60) == 120 && want([nil]) == 120 && want([60]) == 60 && want([60, 120]) == 120 && want([100], asked: 100) == 100
      && want([120], choice: 30) == 30, "rate wanted: the fastest screen's whatever the limit, a chosen one")
check(want([]) == nil && want([], left: [120], has: 60) == nil, "rate wanted: no device, no choice: none (it keeps its rate)")
check(want([], choice: 120, limit: 60) == 120, "rate wanted: no device, a chosen rate: taken, whatever the limit")
check(want([], choice: 7) == nil, "rate wanted: no device, a choice not allowed: none")
// A 120 Hz iPhone beside an iPad mini, that just left: the display keeps its 120 until it has been away for the wait, and one
// that left never raises it.
check(want([60], left: [120]) == 120 && want([60], left: [nil]) == 120 && want([60], left: [60]) == 60, "a faster screen that just left: not lowered yet")
check(want([60], left: [120], has: 60) == 60 && want([60], left: [120], has: 100) == 100, "…and never raised for it")
check(want([60], left: [120], choice: 30) == 30 && want([75], left: [120], asked: 75) == 120, "…a chosen rate at once; one the frames need to be even once it has been away as long, for the stream stays as it is too")
check(want([120], left: [60], asked: 120, has: 60) == 120, "a faster screen come: its rate at once, whoever left")

// Noah's evening (the log of 2026-12-20): an iPhone Duo with its 120 Hz screen, the limit 30: made at 120 all the same; the limit
// 60, then 120, Low Power Mode (the Duo asks 60) on and off: nothing done to the display.
let duoLife = [(120, 30), (120, 60), (120, 120), (60, 120), (60, 30), (120, 120)].map { VDS.rate(choice: 0, screens: [120], asked: $0.0, limit: $0.1) }
check(duoLife.allSatisfy { VDS.rateStep(wanted: $0, asked: duoLife[0], locked: false, busy: false) == .nothing } && duoLife[0] == 120,
      "Noah's evening: made at 120 with the limit at 30, and never touched by a limit or Low Power Mode (\(duoLife))")
// The limit at 80 on it: 80 in place, the stream one frame a refresh, and back in place, for it was made at 120.
check(want([120], asked: 120, limit: 80) == 80 && VDS.rateStep(wanted: want([120], asked: 120, limit: 80), asked: 120, locked: false, busy: false) == .inPlace,
      "the limit from 120 to 80: the Virtual Desktop to 80 in place")
for back in [120, 60, 30] {
    let to = want([120], asked: 120, limit: back, has: 80)
    check(to == (back == 30 ? 60 : back) && VDS.rateStep(wanted: to, asked: 80, made: 120, locked: false, busy: false) == .inPlace,
          "…from 80 to \(back): \(back == 30 ? "60, every second refresh" : "\(back)"), in place")
}
// Made at 80: Low Power Mode on and off, away and home, and any slower limit in place or not at all; 120 alone makes it again.
check(want([120], asked: 60, limit: 80, has: 80) == 60 && want([120], asked: 120, limit: 80, has: 60) == 80, "made at 80: Low Power Mode: 60, and 80 after it")
check(want([120], asked: 60, limit: 120, has: 80) == 60 && want([120], asked: 80, limit: 120, has: 60) == 80, "…so with 80 the device's own and the Mac's at 120")
check(want([120], asked: 120, limit: 120, has: 80) == 120 && step(120, at: 80, made: 80) == .remake, "…at 120: made again")
check(want([60, 120], asked: 60, limit: 120, has: 60) == 60 && want([60, 120], asked: 120, limit: 120, has: 60) == 120 && want([120], choice: 120, asked: 120, limit: 60, has: 80) == 120,
      "made at 60 for an iPad mini, a 120 Hz iPhone in Low Power Mode beside it: 60, and 120 once it asks for more; a rate the person chose at once")
check(want([60], left: [120], asked: 60, limit: 60, has: 80) == 60 && want([60], left: [120], asked: 60, limit: 80, has: 80) == 80, "…a faster device that left holds it for the wait, at what the limit lets it ask")
check(want([120], choice: 80, asked: 60, has: 80) == 60 && want([120], choice: 120, asked: 80) == 80 && want([120], choice: 120, asked: 60, limit: 80, has: 80) == 60, "a rate chosen by hand that a device's own does not divide: the highest under it that it does")
check(want([120], choice: 80, asked: 120) == 80 && want([120], choice: 80, asked: 120, limit: 80) == 80 && want([120], choice: 120, asked: 120, limit: 80) == 80
      && want([120], choice: 80, asked: 120, limit: 30) == 60, "a Refresh Rate of 80, or of 120 with the limit at 80: 80; and 60 with it at 30")
// An iPad mini on the Virtual Desktop, a limit changed, the Duo beside it, gone, back within the wait, gone for good.
check(VDS.rate(choice: 0, screens: [60], asked: 60, limit: 120) == 60 && want([60], limit: 30, has: 60) == 60, "an iPad mini: made at 60, a limit touches nothing")
check(VDS.rateStep(wanted: want([60, 120], asked: 120, has: 60), asked: 60, locked: false, busy: false) == .remake, "…the Duo joins: made again at 120")
check(VDS.rateStep(wanted: want([60], left: [120]), asked: 120, locked: false, busy: false) == .nothing, "…the Duo steps out for a moment: nothing")
check(VDS.rateStep(wanted: want([60]), asked: 120, locked: false, busy: false) == .inPlace, "…and gone for its wait: 60, in place")
check(want([120, 60], choice: 60) == 60 && want([120, 60], choice: 60, limit: 30) == 60, "a chosen rate over the devices', whatever the limit")

// Noah's rule played out, 2026-12-27: every pair and triple of devices at 60 (a 60 Hz screen, or a 120 Hz one set to 60), 80 and 120, coming in every
// order, leaving in every order, and Low Power Mode on and off on each. After each step the display is at the highest rate asked, or at an even multiple it
// already had (120 for 60); a device that leaves changes nothing until the wait is over; every device is sent its own rate of it.
do {
    struct D: Hashable { let n: Int, screen: Int, own: Int }
    func orders<T>(_ a: [T]) -> [[T]] { a.isEmpty ? [[]] : a.indices.flatMap { i in orders(Array(a[..<i] + a[(i + 1)...])).map { [a[i]] + $0 } } }
    let kinds = [(60, 60), (120, 60), (120, 80), (120, 120)]
    var sets: [[D]] = []
    for a in kinds { for b in kinds { sets.append([D(n: 0, screen: a.0, own: a.1), D(n: 1, screen: b.0, own: b.1)])
        for c in kinds { sets.append([D(n: 0, screen: a.0, own: a.1), D(n: 1, screen: b.0, own: b.1), D(n: 2, screen: c.0, own: c.1)]) } } }
    var wrong: [String] = [], looks = 0, inPlace = 0, again = 0, mixed = 0
    for set in sets { for coming in orders(set) { for leaving in orders(set) {
        var here: [D] = [], low: Set<Int> = [], left = VDS.ScreensLeft(), t = 0.0, has = 0, made = 0
        let who = coming.map { "\($0.own)" }.joined(separator: "+")
        func ask(_ d: D) -> Int { min(d.own, low.contains(d.n) ? 60 : d.screen) }
        func look(_ what: String, waits: Bool = false) {
            looks += 1
            let high = here.map(ask).max()!, before = has
            let to = VDS.rateWanted(choice: 0, screens: here.map(\.screen), left: left.counting(at: t, hold: 5), asked: high, limit: 120, has: has)!
            switch VDS.rateStep(wanted: to, asked: has, made: made, locked: false, busy: false) {
            case .nothing: break
            case .inPlace: has = to; inPlace += 1
            case .remake:
                again += 1
                if to <= made { wrong.append("\(who), \(what): made again for \(to), made at \(made)") }
                has = VDS.makeRate(choice: 0, screens: here.map(\.screen), asked: high, limit: 120, keeps: false); made = has
            case .later: wrong.append("\(who): later")
            }
            if waits { if has != before { wrong.append("\(who), \(what): \(before) to \(has) within the wait") }; return }
            // The highest asked; 120 stays under 60 where a 120 Hz screen is there, and nothing else is over it.
            let fine = has == high || (high == 60 && has == 120 && here.contains { $0.screen == 120 })
            if !fine { wrong.append("\(who), \(what): at \(has) with \(high) the highest asked") }
            // The stream is the highest asked, one refresh or two apart, and each device gets its own rate of it.
            if has % high != 0 { wrong.append("\(who), \(what): \(high) of \(has) Hz is uneven") }
            for d in here where DevicePace.sent(asks: ask(d), stream: high, layers: true) != ask(d) { wrong.append("\(who), \(what): \(ask(d)) not sent its own") }
            if Set(here.map(ask)).count > 1 { mixed += 1 }
        }
        here = [coming[0]]
        has = VDS.makeRate(choice: 0, screens: here.map(\.screen), asked: ask(coming[0]), limit: 120, keeps: false); made = has
        look("the first")
        if coming[0].own == 80, has != 80 { wrong.append("\(who): a 80 alone at \(has)") }
        for d in coming.dropFirst() { t += 10; here.append(d); look("\(d.own) came") }
        let settled = has
        for d in set { t += 10; low.insert(d.n); look("Low Power Mode on \(d.own)"); t += 10; low.remove(d.n); look("... off"); if has != settled && !(settled == 60 || has == 60) { wrong.append("\(who): \(settled) before Low Power Mode, \(has) after") } }
        // One steps out for a moment and is back: nothing.
        for d in set where set.count > 1 {
            t += 10; here.removeAll { $0 == d }; left.left(d.screen, asks: ask(d), at: t, hold: 5); t += 2
            look("\(d.own) out for a moment", waits: true); here.append(d); look("\(d.own) back")
        }
        for d in leaving.dropLast() {
            t += 10; here.removeAll { $0 == d }; left.left(d.screen, asks: ask(d), at: t, hold: 5); t += 1
            look("\(d.own) left", waits: true); t += 4.1; look("\(d.own) gone for the wait")
        }
    } } }
    check(wrong.isEmpty, "every pair and triple of 60, 80 and 120, coming and leaving in every order, Low Power Mode on each: \(wrong.count) wrong \(wrong.prefix(3))")
    check(sets.count == 80 && looks > 20_000 && inPlace > 500 && again > 500 && mixed > 5000, "…\(sets.count) sets, \(looks) looks: \(inPlace) changes in place, \(again) made again, \(mixed) with rates that differ")
}

// RateInPlace against the said display: applySettings: with its size alone at the new rate lands 0.32 s later.
typealias RIP = VDS.RateInPlace
struct RateDrive { var end: RIP.Action = .wait; var line: String?; var applies: [(VDS.Size, Int)] = []; var display: VDS.TestDisplay; var t = 0.0 }
func driveRate(from: Int, to: Int, at sz: VDS.Size = mini, made: VDS.Size? = nil, madeHz: Int? = nil, knobs: VDS.TestKnobs = VDS.TestKnobs(),
               poll: Double = 0.02, apps: ((Double) -> Double?)? = nil) -> RateDrive {
    var r = RateDrive(display: VDS.TestDisplay(made: made ?? sz, backing: bk(4096, 4096), hz: madeHz ?? from, knobs: knobs))
    if madeHz != nil { _ = r.display.applyRate(sz, hz: from, at: -1); _ = r.display.readHz(at: 0) }
    var m = RIP(size: sz, from: from, to: to, asksApps: madeHz != nil, at: 0)
    func told() -> Double? { apps.map { $0(r.t) } ?? r.display.appsHz(at: r.t) }
    var a = m.first
    for _ in 0..<5000 {
        switch a {
        case .apply(let s, let hz):
            r.applies.append((s, hz))
            let ok = r.display.applyRate(s, hz: hz, at: r.t)
            a = m.applied(ok, reading: r.display.read(at: r.t), hz: r.display.readHz(at: r.t), apps: told(), at: r.t)
        case .wait:
            r.t += poll
            a = m.saw(r.display.read(at: r.t), hz: r.display.readHz(at: r.t), apps: told(), at: r.t)
        case .done, .remake:
            r.end = a
            r.line = VDS.rateLine(m, outcome: a)
            return r
        }
    }
    return r
}
func rateMs(_ r: RateDrive) -> Int { if case .done(let ms) = r.end { return ms } else { return -1 } }
let up = driveRate(from: 30, to: 120)
check(rateMs(up) >= 300 && rateMs(up) <= 400 && up.applies.count == 1 && up.applies[0].0 == mini && up.applies[0].1 == 120
      && up.display.hz == 120 && up.display.now == mini, "30 to 120 in place: one applySettings: with its size at 120, about 320 ms (\(up.end))")
let down = driveRate(from: 120, to: 30)
check(rateMs(down) >= 300 && rateMs(down) <= 400 && down.display.hz == 30, "120 to 30 in place, the same way (\(down.end))")
check(RIP(size: mini, from: 30, to: 120, at: 0).first == .apply(mini, hz: 120), "the first action: its size alone at the new rate")
let rRefused = driveRate(from: 30, to: 120, knobs: VDS.TestKnobs(rateRefused: true))
check(rRefused.end == .remake(.refused, ms: 0) && rRefused.display.hz == 30, "refused: remade at once (\(rRefused.end))")
let rLate = driveRate(from: 30, to: 120, knobs: VDS.TestKnobs(late: true))
if case .remake(.late, let ms) = rLate.end { check(ms >= 2000 && ms <= 2100, "late: remade after 2 s (\(ms) ms)") } else { check(false, "late: remade (\(rLate.end))") }
let rOther = driveRate(from: 30, to: 120, at: miniUp, made: mini)
check(rOther.end == .remake(.elsewhere(mini), ms: 0) && rOther.display.hz == 30, "asked at a size it does not have: elsewhere, remade (\(rOther.end))")
var tdOther = VDS.TestDisplay(made: mini, backing: bk(4096, 4096), hz: 30)
var tdSize = VDS.TestDisplay(made: mini, backing: bk(4096, 4096), hz: 60)
check(tdSize.apply(size(1446, 800), hz: 120, at: 0) && tdSize.readHz(at: 0.3) == 60 && tdSize.readHz(at: 0.33) == 120
      && tdSize.apply(mini, at: 1) && tdSize.readHz(at: 2) == 120, "the said display: a size's applySettings: carries its rate, or keeps the one it has")
check(tdOther.applyRate(miniUp, hz: 120, at: 0) && tdOther.readHz(at: 1) == 30 && tdOther.applyRate(mini, hz: 120, at: 1)
      && tdOther.readHz(at: 1.3) == 30 && tdOther.readHz(at: 1.33) == 120, "the said display: a rate lands at its own size alone, 0.32 s later")
// By hand: elsewhere, no mode, no rate read, a rate other than asked, and nothing out of turn.
var h1 = RIP(size: mini, from: 30, to: 120, at: 0)
check(h1.saw(miniUp, hz: 120, at: 0) == .wait, "rate by hand: nothing seen before applySettings:")
check(h1.applied(true, reading: mini, hz: 30, at: 0) == .wait, "rate by hand: answered YES, still at 30: waits")
check(h1.applied(true, reading: mini, hz: 30, at: 1.9) == .wait, "rate by hand: a second answer changes nothing")
check(h1.saw(nil, hz: 120, at: 1.0) == .wait, "rate by hand: no mode read, the rate read: waits")
check(h1.saw(mini, hz: 60, at: 1.5) == .wait, "rate by hand: another rate: waits")
check(h1.saw(mini, hz: nil, at: 2.05) == .remake(.late, ms: 2050), "rate by hand: no rate by 2 s after the answer: late, from the first answer")
check(h1.saw(mini, hz: 120, at: 2.1) == .wait, "rate by hand: nothing after the end")
var h2 = RIP(size: mini, from: 30, to: 120, at: 0)
_ = h2.applied(true, reading: mini, hz: 30, at: 0)
check(h2.saw(miniUp, hz: 120, at: 0.3) == .remake(.elsewhere(miniUp), ms: 300), "rate by hand: another size: elsewhere at once")
var h3 = RIP(size: mini, from: 30, to: 120, at: 0)
_ = h3.applied(true, reading: nil, hz: nil, at: 0)
check(h3.saw(nil, hz: nil, at: 2.0) == .remake(.elsewhere(nil), ms: 2000), "rate by hand: no mode at all by 2 s: elsewhere (none)")
var h4 = RIP(size: mini, from: 30, to: 120, at: 0)
check(h4.applied(true, reading: mini, hz: 120, at: 0) == .done(ms: 0), "rate by hand: at the rate as it answers: done")
var h5 = RIP(size: mini, from: 30, to: 120, at: 0)
check(h5.applied(false, reading: mini, hz: 30, at: 0.01) == .remake(.refused, ms: 10), "rate by hand: NO: refused")
check(h5.applied(true, reading: mini, hz: 120, at: 0.5) == .wait, "rate by hand: nothing after a refusal")
// What the apps open on it are told, asked of the Virtual Desktop alone (`asksApps`).
let staying = VDS.TestKnobs(appsKeep: true)
let lpOn = driveRate(from: 80, to: 60, madeHz: 80), lpOff = driveRate(from: 60, to: 80, madeHz: 80)
check(rateMs(lpOn) <= 400 && rateMs(lpOff) >= 300 && rateMs(lpOff) <= 400 && lpOff.display.hz == 80
      && lpOff.line?.hasPrefix("Virtual Desktop: 80 Hz now (was 60 Hz), in place in ") == true && lpOff.line?.hasSuffix(" pt @2×; the apps on it are told 80 Hz.") == true,
      "Low Power Mode on and off at 80, its apps told: in place both ways (\(lpOn.end), \(lpOff.line ?? "none"))")
if case .remake(.appsKeep(80), let ms) = driveRate(from: 80, to: 60, madeHz: 80, knobs: staying).end { check(ms >= 900 && ms <= 1000, "its apps stay at 80 on 60 Hz: made again after 0.6 s of it (\(ms) ms)") }
else { check(false, "apps at 80 on 60 Hz: made again") }
if case .remake(.appsKeep(120), _) = driveRate(from: 120, to: 80, madeHz: 120, knobs: staying).end {} else { check(false, "apps at 120 on 80 Hz: made again") }
let keptEven = driveRate(from: 120, to: 60, madeHz: 120, knobs: staying)
check(rateMs(keptEven) <= 400 && rateMs(keptEven) > 0 && keptEven.line?.hasSuffix("; the apps on it are told 120 Hz.") == true, "apps at 120 on 60 Hz draw evenly: done at once, and said")
check(rateMs(driveRate(from: 60, to: 80, madeHz: 80, knobs: staying)) <= 400 && rateMs(driveRate(from: 60, to: 80, madeHz: 80, knobs: staying)) > 0, "apps that kept 80 all along: back at 80, done")
let slowTold = driveRate(from: 60, to: 80, madeHz: 80) { $0 < 0.7 ? 60 : 80 }
check(rateMs(slowTold) >= 690 && rateMs(slowTold) <= 760, "told a little late: waited for (\(slowTold.end))")
let unreadDown = driveRate(from: 120, to: 80, madeHz: 120) { _ in nil }, unreadUp = driveRate(from: 60, to: 80, madeHz: 80) { _ in nil }
check(rateMs(unreadDown) >= 900 && rateMs(unreadDown) <= 1000 && unreadDown.line?.hasSuffix(" pt @2×; what the apps on it are told could not be read.") == true, "nothing read, a lower rate: it stands, as before (\(unreadDown.end))")
if case .remake(.appsKeep(nil), _) = unreadUp.end {} else { check(false, "nothing read, a higher rate: made again (\(unreadUp.end))") }
check(unreadUp.line?.hasPrefix("Virtual Desktop: did not take 80 Hz in place (what the apps open on it draw at could not be read, after ") == true
      && VDS.InPlace.failureWords(.appsKeep(120)) == "the apps open on it would go on drawing at 120 Hz", "the words of both (\(unreadUp.line ?? "none"))")
var h6 = RIP(size: mini, from: 60, to: 120, at: 0)
check(h6.applied(true, reading: mini, hz: 120, apps: 60, at: 0) == .done(ms: 0) && VDS.rateLine(h6, outcome: .done(ms: 0))?.hasSuffix(" pt @2×.") == true,
      "a Mac with no screen's display: not asked, for there is no other to go to")
var tdKept = VDS.TestDisplay(made: mini, backing: bk(4096, 4096), hz: 80, knobs: staying), tdTold = VDS.TestDisplay(made: mini, backing: bk(4096, 4096), hz: 80)
_ = tdKept.applyRate(mini, hz: 60, at: 0); _ = tdTold.applyRate(mini, hz: 60, at: 0)
check(tdKept.appsHz(at: 1) == 80 && tdKept.readHz(at: 1) == 60 && tdTold.appsHz(at: 0.1) == 80 && tdTold.appsHz(at: 1) == 60, "the said display's apps: the rate it was made at under apps-keep, else the one it has")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "apps-keep"], on: true).knobs == staying, "apps-keep read")
// Its lines.
check(VDS.rateLine(RIP(size: size(1402, 850), from: 30, to: 120, at: 0), outcome: .done(ms: 318))
      == "Virtual Desktop: 120 Hz now (was 30 Hz), in place in 318 ms: 1402×850 pt @2×.", "the rate's line, in place")
check(VDS.rateLine(RIP(size: mini, from: 120, to: 30, at: 0), outcome: .remake(.refused, ms: 2))
      == "Virtual Desktop: did not take 30 Hz in place (applySettings: answered NO, after 2 ms); removed it: the next one is made at 30 Hz.",
      "the rate's line, remade")
check(VDS.rateLine(RIP(size: mini, from: 30, to: 60, at: 0), outcome: .wait) == nil, "no line on the way")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "rate-refused"], on: true).knobs == VDS.TestKnobs(rateRefused: true), "rate-refused read")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "main"], on: true).knobs == VDS.TestKnobs(main: true)
      && VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "main-kept"], on: true).knobs == VDS.TestKnobs(main: true, mainKept: true)
      && VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "main-follow"], on: true).knobs == VDS.TestKnobs(main: true, mainFollow: true),
      "main, main-kept and main-follow read (macOS makes it the main display; it takes no hand-back; only at a follow in place)")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "made-30,rate-refused"], on: true).knobs == VDS.TestKnobs(rateRefused: true, madeHz: 30)
      && VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "made-9"], on: true).line?.contains("ignored") == true
      && VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "made-"], on: true).line?.contains("ignored") == true, "made-30 read, a rate that is none ignored")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "make-refused"], on: true).knobs == VDS.TestKnobs(makeRefused: true)
      && VDS.TestDisplay.madeAt(VDS.Size(widthPt: 1218, heightPt: 800, scale: 2), knobs: VDS.TestKnobs(makeRefused: true)) == nil
      && VDS.TestDisplay.madeAt(VDS.Size(widthPt: 1218, heightPt: 800, scale: 2), knobs: VDS.TestKnobs()) != nil, "make-refused read: no size comes up")

// 2,000 random lives of a Virtual Desktop whose rate changes (the limit from the Mac or a device, a chosen rate, screens
// and what they ask, a device coming and going, the Mac locked and unlocked, a change under way), each lower rate in place against the said display, some
// refusing (remade) or never landing (late, remade), each higher one made again: once nothing is locked or under way, the
// display is at the rate it should have, never raised in place, each change asked once, never at a size other than its own.
struct RateMix: RandomNumberGenerator {           // seeded, so a failure is the same at each run
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
var rateRng = RateMix(state: 20261220)
var rateUp = 0, rateNotTold = 0, rateLooks = 0
var rateLives = 0, rateWrong = 0, rateInPlace = 0, rateRemade = 0, rateLater = 0, rateRaised = 0
var rateFirst: [String] = []
for _ in 0..<2000 {
    let rates = [30, 60, 80, 120]
    let knobs = VDS.TestKnobs(late: Int.random(in: 0..<8, using: &rateRng) == 0, rateRefused: Int.random(in: 0..<8, using: &rateRng) == 0, appsKeep: Int.random(in: 0..<3, using: &rateRng) == 0)
    var keeps = false, made = 0        // what was seen of its apps, the rate it was made at
    var limit = rates.randomElement(using: &rateRng)!, choice = [0, 0, 30, 60, 80, 120].randomElement(using: &rateRng)!
    var sent: Set<Int> = [1, 2]
    // Each device's screen (nil: an older device, which only asks), and whether Low Power Mode has it ask 60.
    let shows = [60, 60, 120, 120, nil, 100, 75] as [Int?]
    var screens = [1: shows.randomElement(using: &rateRng)!, 2: shows.randomElement(using: &rateRng)!]
    var low = [1: false, 2: false], own = [1: 120, 2: 120]
    var left = VDS.ScreensLeft()
    var locked = false
    var t = 0.0, asked = 0
    func connected() -> [Int?] { sent.sorted().map { screens[$0]! } }
    func askOf(_ d: Int) -> Int { min(own[d]!, low[d]! ? 60 : screens[d]! ?? 120) }
    func asks() -> Int? { sent.map(askOf).max() }
    func wanted() -> Int {
        VDS.rateWanted(choice: choice, screens: connected(), left: left.counting(at: t, hold: 5), asked: asks(), limit: limit, has: asked) ?? asked
    }
    func remade(_ hz: Int) -> VDS.TestDisplay {
        asked = hz; made = hz
        return VDS.TestDisplay(made: mini, backing: bk(4096, 4096), hz: hz, knobs: knobs)
    }
    func next() -> Int { VDS.makeRate(choice: choice, screens: connected(), asked: asks(), limit: limit, keeps: keeps) }
    var display = remade(next())
    for _ in 0..<Int.random(in: 3...12, using: &rateRng) {
        switch Int.random(in: 0..<7, using: &rateRng) {
        case 6: own[Int.random(in: 1...2, using: &rateRng)] = [60, 80, 120].randomElement(using: &rateRng)!
        case 0: limit = rates.randomElement(using: &rateRng)!
        case 1: choice = [0, 30, 60, 80, 120].randomElement(using: &rateRng)!
        case 2:
            let d = Int.random(in: 1...2, using: &rateRng)
            if Bool.random(using: &rateRng) { screens[d] = shows.randomElement(using: &rateRng)! } else { low[d]!.toggle() }
        case 3:
            if sent.contains(1) {
                let before = wanted()
                sent.remove(1); left.left(screens[1]!, asks: askOf(1), at: t, hold: 5)
                if !sent.isEmpty, before == asked, wanted() < asked {
                    rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("lowered the moment a faster screen left") }
                }
            } else { sent.insert(1) }
        case 4: locked.toggle()
        default: break
        }
        t += Double.random(in: 0.05...3, using: &rateRng)
        let busy = Int.random(in: 0..<6, using: &rateRng) == 0
        let to = wanted()
        switch VDS.rateStep(wanted: to, asked: asked, made: made, keeps: keeps, locked: locked, busy: busy) {
        case .nothing: continue
        case .later: rateLater += 1; continue
        case .remake:
            if to <= made, !(keeps && made % to != 0) { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("made again for \(to), made at \(made)") } }
            rateRaised += 1
            display = remade(next())
            continue
        case .inPlace:
            if to > made { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("raised in place to \(to), made at \(made)") } }
            if to > asked { rateUp += 1 }
        }
        // The change in place, as the coordinator drives it.
        var m = RIP(size: mini, from: asked, to: to, asksApps: true, at: t)
        var a = m.first, applies = 0, steps = 0
        loop: while steps < 1000 {
            steps += 1
            switch a {
            case .apply(let s, let hz):
                applies += 1
                if s != mini { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("asked at another size: \(s)") } }
                a = m.applied(display.applyRate(s, hz: hz, at: t), reading: display.read(at: t), hz: display.readHz(at: t), apps: display.appsHz(at: t), at: t)
            case .wait:
                t += 0.02
                a = m.saw(display.read(at: t), hz: display.readHz(at: t), apps: display.appsHz(at: t), at: t)
            case .done, .remake: break loop
            }
        }
        if applies != 1 { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("\(applies) applySettings: for one change") } }
        switch a {
        case .done:
            rateInPlace += 1
            if knobs.rateRefused || knobs.late { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("done on a display that takes no rate") } }
        case .remake(let why, _):
            rateRemade += 1
            keeps = true
            if case .appsKeep(.some) = why { rateNotTold += 1 }
            if !(knobs.rateRefused || knobs.late || (knobs.appsKeep && made % to != 0)) { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("remade on a display that takes it: \(a)") } }
            display = remade(next())        // made again at it
        default:
            rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("never ended: \(a)") }
        }
        if case .done = a { asked = to }
        if !VDS.evenOn(display.appsHz(at: t + 1), hz: asked) { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("its apps at \(display.appsHz(at: t + 1)) on \(asked) Hz") } }
        if display.readHz(at: t + 1) != asked { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("at \(display.hz), asked \(asked)") } }
    }
    // The last look, unlocked, nothing under way and whoever left gone for its wait: at the rate it should have.
    t += 6
    var looks = 0
    while wanted() != asked, looks < 4 {
        looks += 1
        let to = wanted()
        let last = VDS.rateStep(wanted: to, asked: asked, made: made, keeps: keeps, locked: false, busy: false)
        if last == .remake {
            display = remade(next())
        } else if last == .inPlace {
            var m = RIP(size: mini, from: asked, to: to, asksApps: true, at: t)
            var a = m.first
            for _ in 0..<1000 {                 // bounded: a machine that never ends fails, never hangs the check
                if case .apply(let s, let hz) = a { a = m.applied(display.applyRate(s, hz: hz, at: t), reading: display.read(at: t), hz: display.readHz(at: t), apps: display.appsHz(at: t), at: t); continue }
                if case .wait = a { t += 0.02; a = m.saw(display.read(at: t), hz: display.readHz(at: t), apps: display.appsHz(at: t), at: t); continue }
                break
            }
            switch a {
            case .remake: keeps = true; display = remade(next())
            case .done: asked = to
            default: rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("the last change never ended: \(a)") }
            }
        }
        if display.readHz(at: t + 1) == asked, !VDS.evenOn(display.appsHz(at: t + 1), hz: asked) { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("ended with its apps uneven") } }
    }
    rateLives += 1
    rateLooks = max(rateLooks, looks)
    // Said again without the rule's own code: at the highest rate asked under the limit, or a whole number of times it, never over the fastest screen
    // connected (an older device's 120) nor over a limit of 80.
    let plain = connected().map { $0 ?? 120 }
    if choice == 0, !plain.isEmpty, plain.allSatisfy({ [60, 120].contains($0) }), left.counting(at: t, hold: 5).isEmpty,
       case let w = wanted(), case let high = min(limit, asks()!), high <= plain.max()!, w % high != 0 || w > plain.max()! || (limit == 80 && w > 80) {
        rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("\(wanted()) for screens \(plain)") }
    }
    if display.readHz(at: t + 1) != wanted() { rateWrong += 1; if rateFirst.count < 3 { rateFirst.append("ended at \(display.hz), wanted \(wanted())") } }
}
check(rateWrong == 0, "2,000 random rate lives: \(rateWrong) wrong; first: \(rateFirst)")
check(rateLooks <= 2, "…never round and round: at most two changes to the rate it should have (\(rateLooks))")
check(rateLives == 2000 && rateInPlace > 500 && rateUp > 60 && rateNotTold > 50 && rateRemade > 150 && rateLater > 500 && rateRaised > 500,
      "the random rate lives exercised each way: \(rateInPlace) in place (\(rateUp) higher), \(rateRemade) refused and remade (\(rateNotTold) for its apps), \(rateRaised) made again at once, \(rateLater) later")

// MARK: The person's choice of its size and rate (Noah, 2026-11-18: "allow the user to select resolution")

typealias VS = VirtualDesktopSize
check(VS.choice("device") == .device && VS.choice("main") == .main, "This device and Same as main display by their ids")
check(VS.choiceIDs.first == "device" && VS.choiceIDs.dropFirst().first == "main" && VS.choiceIDs.count == VS.offered.count + 2,
      "the pickers' order: This device, Same as main display, then the list")
check(Set(VS.choiceIDs).count == VS.choiceIDs.count, "no id twice")
for s in VS.offered {
    check(VS.choice(VS.id(s)) == .fixed(s), "\(VS.id(s)) chosen by its id")
    check([1, 2].contains(s.scale) && (s.scale == 1 || min(s.widthPt, s.heightPt) >= VS.minSide) && max(s.widthPt, s.heightPt) <= VS.maxSide
          && s.widthPt * s.scale <= 8192 && s.heightPt * s.scale <= 8192, "\(VS.id(s)) within Sill's own bounds")
}
check(VS.offered.contains(VS.Size(widthPt: 1920, heightPt: 1080, scale: 2)) && VS.offered.contains(VS.Size(widthPt: 3440, heightPt: 1440, scale: 1)),
      "4K at Retina and the 34-inch ultrawide at 1x among them")
for bad in ["", "Device", "1920x1080", "1920x1080@3", " main", "8192x8192@2", "300x300@2", "700x700@2", "639x800@1", "8193x800@1",
            "01920x1080@1", "+1920x1080@1", "1920x1080@01", "1920x-1080@1", "1920×1080@1"] {
    check(VS.choice(bad) == nil, "\(bad.debugDescription): neither offered nor a size that can be a display")
}
check(VS.id(VS.Size(widthPt: 1920, heightPt: 1080, scale: 2)) == "1920x1080@2", "an id, as VirtualDesktopState.size writes a size")
check(VS.words("device") == "Match the device" && VS.words("main") == "Same as main display" && VS.words("1920x1080@2") == "1920 × 1080 (Retina)"
      && VS.words("3440x1440@1") == "3440 × 1440" && VS.words("nonsense") == "Match the device", "the choices' words")
check(VS.rateChoices == [0, 30, 60, 80, 120] && VS.rateWords(80) == "80 Hz" && VS.rateWords(0) == "Automatic" && VS.rateWords(120) == "120 Hz" && VS.rateWords(75) == "75 Hz"
      && VS.rateWords(23) == "Automatic" && VS.rateWords(121) == "Automatic", "the rates and their words (a typed one too)")
check(VS.rate(choice: 0, screens: [120], asked: 120, limit: 120) == 120 && VS.rate(choice: 0, screens: [60], asked: 60, limit: 120) == 60
      && VS.rate(choice: 0, screens: [], asked: nil, limit: 30) == 120, "the rate: the device's screen's by default, 120 before any")
check(VS.rate(choice: 30, screens: [120], asked: 120, limit: 120) == 30 && VS.rate(choice: 120, screens: [60], asked: 60, limit: 120) == 120,
      "…a chosen rate, whatever the device's")
check(VS.rate(choice: 120, screens: [60], asked: 60, limit: 60) == 120 && VS.rate(choice: 60, screens: [120], asked: 120, limit: 30) == 60
      && VS.rate(choice: 30, screens: [120], asked: 120, limit: 60) == 30, "…whatever the Frame Rate limit, which holds what is sent")
check(VS.rate(choice: 80, screens: [120], asked: 120, limit: 60) == 60 && VS.rate(choice: 100, screens: [120], asked: 120, limit: 30) == 90,
      "…but one the limit does not divide: the highest under it that it does")
check(VS.rate(choice: 75, screens: [120], asked: 120, limit: 120) == 75 && VS.rate(choice: 24, screens: [120], asked: 120, limit: 120) == 24,
      "…one typed, 24 to 120 Hz, as it is")
check(VS.rate(choice: 23, screens: [120], asked: 120, limit: 120) == 120 && VS.rate(choice: 121, screens: [100], asked: 100, limit: 120) == 100,
      "…one outside them is Automatic")
check(VS.rateAllowed(0) && VS.rateAllowed(24) && VS.rateAllowed(80) && VS.rateAllowed(120) && !VS.rateAllowed(23) && !VS.rateAllowed(121)
      && !VS.rateAllowed(-60), "the rates allowed: Automatic, or 24 to 120 Hz")
// The CLI's --virtual-desktop=VALUE.
check(VS.flag("device")! == ("device", 0) && VS.flag("main")! == ("main", 0) && VS.flag("1920x1080@2")! == ("1920x1080@2", 0),
      "the CLI's flag: a size choice alone, the rate Automatic")
check(VS.flag("device:120")! == ("device", 120) && VS.flag("3440x1440@1:60")! == ("3440x1440@1", 60) && VS.flag("main:30")! == ("main", 30),
      "…with a rate after a colon")
for bad in ["", "Device", "1920x1080", "device:", "device:0", "device:121", "device:23", "device:060", "device:60:60", "8K", ":60", "1920x1080@2:x"] {
    check(VS.flag(bad) == nil, "the CLI's flag refuses \(bad.debugDescription)")
}
check(VS.flag("device:75")! == ("device", 75) && VS.flag("2752x2064@2:120")! == ("2752x2064@2", 120) && VS.flag("7680x2160@1")! == ("7680x2160@1", 0),
      "…a typed rate, and a typed size (part B)")
// Same as main display, the 11-12 plan's §2 table.
let mainRows: [(String, CGSize, Int, VS.Size)] = [
    ("14-inch MacBook Pro", CGSize(width: 1512, height: 982), 2, VS.Size(widthPt: 1512, heightPt: 982, scale: 2)),
    ("16-inch MacBook Pro", CGSize(width: 1728, height: 1117), 2, VS.Size(widthPt: 1670, heightPt: 1080, scale: 2)),
    ("Studio Display (5K)", CGSize(width: 2560, height: 1440), 2, VS.Size(widthPt: 1920, heightPt: 1080, scale: 2)),
    ("Pro Display XDR (6K)", CGSize(width: 3008, height: 1692), 2, VS.Size(widthPt: 1920, heightPt: 1080, scale: 2)),
    ("24-inch iMac (4.5K)", CGSize(width: 2240, height: 1260), 2, VS.Size(widthPt: 1920, heightPt: 1080, scale: 2)),
    ("a 34-inch ultrawide", CGSize(width: 3440, height: 1440), 1, VS.Size(widthPt: 3440, heightPt: 1440, scale: 1)),
    ("a 49-inch ultrawide", CGSize(width: 5120, height: 1440), 1, VS.Size(widthPt: 3840, heightPt: 1080, scale: 1)),
    ("a 1080p monitor", CGSize(width: 1920, height: 1080), 1, VS.Size(widthPt: 1920, heightPt: 1080, scale: 1)),
    ("a 4K monitor upright", CGSize(width: 1080, height: 1920), 2, VS.Size(widthPt: 1080, heightPt: 1920, scale: 2)),
    ("a small Retina mode", CGSize(width: 1024, height: 640), 2, VS.Size(widthPt: 1280, heightPt: 800, scale: 2)),
]
for (name, points, scale, want) in mainRows {
    let got = VS.main(points: points, scale: scale)
    check(got == want, "Same as main display on \(name): \(String(describing: got)), want \(want)")
}
check(VS.main(points: .zero, scale: 2) == nil && VS.main(points: CGSize(width: Double.nan, height: 900), scale: 2) == nil, "no size: none")
for _ in 0..<2_000 {
    let w = Double.random(in: 320...7000, using: &rng).rounded(), h = Double.random(in: 320...7000, using: &rng).rounded()
    let scale = Bool.random(using: &rng) ? 2 : 1
    guard let m = VS.main(points: CGSize(width: w, height: h), scale: scale) else { check(false, "main of \(w)×\(h): none"); continue }
    let wide = w >= h
    var ok = m.scale == scale
    if scale == 2 {
        ok = ok && min(m.widthPt, m.heightPt) >= VS.minSide && max(m.widthPt, m.heightPt) <= VS.maxSide
    } else {
        ok = ok && m.widthPt * 1 <= (wide ? 3840 : 2160) && m.heightPt * 1 <= (wide ? 2160 : 3840)
    }
    // Inside the box at its scale whenever no floor grew it; the shape kept within the rounding.
    let grown = scale == 2 && min(w, h) * min(1, (wide ? 3840 : 2160) / (w * 2), (wide ? 2160 : 3840) / (h * 2)) < Double(VS.minSide)
    if !grown { ok = ok && m.widthPt * m.scale <= (wide ? 3840 : 2160) && m.heightPt * m.scale <= (wide ? 2160 : 3840) }
    // Each side its own share of the box, whole points, rounded down: the shape kept within a point a side.
    let fit = min(1, (wide ? 3840 : 2160) / (w * Double(scale)), (wide ? 2160 : 3840) / (h * Double(scale)))
    if !grown { ok = ok && abs(Double(m.widthPt) - w * fit) < 1.0001 && abs(Double(m.heightPt) - h * fit) < 1.0001 }
    check(ok, "main \(w)×\(h)@\(scale): \(m)")
}

// MARK: Custom sizes and each device's budget (part B, 2026-11-25; Noah, 2026-11-24: "up to 2x native resolution of device
// panel and 120Hz ... any resolution/refresh rate that is less than 2726461440 pixels per second")

typealias VB = VirtualDesktopBudget
// A size typed in pixels, as its id: what can be a display (each side 640 to 8192 pixels; at 2x at least 1600 one way and
// 1080 the other: the least macOS keeps at 2x, 800 × 540 points, P3 and P4's line).
for (id, want) in [("2752x2064@2", VS.Size(widthPt: 2752, heightPt: 2064, scale: 2)), ("7680x2160@1", VS.Size(widthPt: 7680, heightPt: 2160, scale: 1)),
                   ("640x640@1", VS.Size(widthPt: 640, heightPt: 640, scale: 1)), ("8192x640@1", VS.Size(widthPt: 8192, heightPt: 640, scale: 1)),
                   ("4096x4096@2", VS.Size(widthPt: 4096, heightPt: 4096, scale: 2)), ("800x540@2", VS.Size(widthPt: 800, heightPt: 540, scale: 2)),
                   ("540x800@2", VS.Size(widthPt: 540, heightPt: 800, scale: 2)),
                   ("1280x720@2", VS.Size(widthPt: 1280, heightPt: 720, scale: 2)), ("999x999@2", VS.Size(widthPt: 999, heightPt: 999, scale: 2))] {
    check(VS.custom(id) == want && VS.choice(id) == .fixed(want), "\(id): a size typed, \(want)")
}
check(VS.custom("4097x800@2") == nil && VS.custom("799x799@2") == nil && VS.custom("320x319@2") == nil && VS.custom("8192x639@1") == nil
      && VS.custom("800x539@2") == nil && VS.custom("539x800@2") == nil && VS.custom("1600x448@2") == nil && VS.custom("800x320@2") == nil,
      "past 8192 pixels, a Retina desktop under 1600 on both sides or under 1080 on one (P4's 1600×448 points), under 640 pixels: none")
check(VS.words("2752x2064@2") == "Custom: 5504 × 4128 pixels, Retina" && VS.words("7680x2160@1") == "Custom: 7680 × 2160 pixels"
      && VS.words("1920x1080@2") == "1920 × 1080 (Retina)", "a typed size's words: its pixels; the list's as before")
// What an older Sill for Mac does with a saved typed size: its `choice` knew the list alone, so validated took This device.
func olderChoice(_ id: String) -> VS.Choice? {
    if id == "device" { return .device }
    if id == "main" { return .main }
    return VS.offered.first { VS.id($0) == id }.map { .fixed($0) }
}
check(olderChoice("2752x2064@2") == nil && olderChoice("1920x1080@2") != nil && VS.choice("2752x2064@2") != nil,
      "an older Sill for Mac reads a typed size as none of its choices: Match the device, never a crash (HostConfig.validated)")
check(VS.rateAllowed(75) && ![0, 30, 60, 120].contains(75), "…and a typed rate as none of its rates: the device's")

// The budget: twice each way at 120 Hz, for every current iPhone's and iPad's screen (Xcode 27.1's simulator profiles).
let budgets: [(String, Int)] = [
    ("iPhone 15 Pro", 1_446_491_520), ("iPhone 16", 1_446_491_520), ("iPhone 16 Plus", 1_731_283_200), ("iPhone 16e", 1_421_971_200),
    ("iPhone 17e", 1_421_971_200), ("iPhone 17", 1_517_823_360), ("iPhone Air", 1_654_732_800), ("iPhone 17 Pro", 1_517_823_360),
    ("iPhone 17 Pro Max", 1_817_164_800), ("iPhone 18 Pro", 1_517_823_360), ("iPhone 18 Pro Max", 1_817_164_800), ("iPhone SE", 480_240_000),
    ("iPhone Duo, outer screen", 1_364_895_360), ("iPhone Duo, inner screen", 2_748_466_080), ("iPad mini", 1_618_467_840),
    ("iPad", 1_857_792_000), ("iPad Air 11-inch", 1_857_792_000), ("iPad Air 13-inch", 2_685_665_280), ("iPad Pro 11-inch", 1_937_548_800),
    ("iPad Pro 13-inch", 2_726_461_440),
]
check(VB.current.count == budgets.count, "every current iPhone and iPad listed (\(VB.current.count))")
for (name, want) in budgets {
    let d = VB.current.first { $0.name == name }
    check(d.map(VB.budget) == want, "\(name)'s budget: \(want) pixels a second (\(d.map(VB.budget).map(String.init) ?? "missing"))")
}
check(VB.budget(VB.largestIPad) == 2_726_461_440 && VB.budget(pixelWidth: 2064, pixelHeight: 2752) == 5504 * 4128 * 120,
      "an iPad Pro 13-inch: 5504 × 4128 at 120 Hz, 2,726,461,440 pixels a second (Noah's number)")
check(VB.current.allSatisfy { $0.phone == $0.name.hasPrefix("iPhone") } && VB.current.allSatisfy { [60, 120].contains($0.fps) },
      "each an iPhone's or an iPad's, at 60 or 120 Hz")
// The ceiling: the largest budget this Mac knows, else the largest current iPad's (the Duo's inner screen is larger).
let iPhone15 = VB.current.first { $0.name == "iPhone 15 Pro" }!, miniDevice = VB.current.first { $0.name == "iPad mini" }!
let duoIn = VB.current.first { $0.name == "iPhone Duo, inner screen" }!
check(VB.ceiling(known: []) == VB.largestIPad && VB.ceiling(known: [iPhone15, miniDevice]) == miniDevice && VB.ceiling(known: [iPhone15]) == iPhone15
      && VB.ceiling(known: [miniDevice, duoIn, iPhone15]) == duoIn, "the ceiling: the largest budget known, else the largest current iPad's")
// The entry: what may be typed, and its one sentence.
func typed(_ w: Int?, _ h: Int?, _ retina: Bool = false, _ hz: Int? = 0, _ ceiling: VB.Device = VB.largestIPad) -> String {
    switch VB.entry(width: w, height: h, retina: retina, hz: hz, ceiling: ceiling) {
    case .success(let e): return "\(VS.id(e.size)):\(e.hz)"
    case .failure(let r): return VB.sentence(r)
    }
}
check(typed(5504, 4128, true, 120) == "2752x2064@2:120", "Noah's 5504 × 4128 at 120 Hz, Retina: taken (at the ceiling, which it includes)")
check(typed(5504, 4128, false, 120) == "5504x4128@1:120" && typed(4128, 5504, false, 120) == "4128x5504@1:120", "…at 1x, and upright")
check(typed(5504, 4130, false, 120).hasPrefix("That’s more than Sill sends to iPad Pro 13-inch: up to 5504 × 4128 at 120 Hz"),
      "two pixels past the ceiling at 120 Hz: refused, the ceiling named in its device's terms")
check(typed(3840, 2160, true, 120) == "1920x1080@2:120" && typed(7680, 2160, false, 120) == "7680x2160@1:120" && typed(7680, 4320, false, 60) == "7680x4320@1:60",
      "4K at 120, a 32:9 ultrawide at 120, 8K at 60: within (Noah's examples)")
check(typed(7680, 4320, false, 120).hasPrefix("That’s more than Sill sends to iPad Pro 13-inch"), "8K at 120: over")
check(typed(7680, 4320, false, 0).hasPrefix("That’s more"), "the device's rate counts as 120 Hz, the most it may be")
check(typed(3840, 2160, false, 120, iPhone15) == "3840x2160@1:120" && typed(5504, 4128, true, 120, iPhone15).hasPrefix("That’s more than Sill sends to iPhone 15 Pro: up to 5112 × 2358 at 120 Hz"),
      "known an iPhone 15 Pro alone: its budget the ceiling (5112 × 2358 at 120 Hz)")
check(typed(nil, 1080) == "Type a width and a height in pixels." && typed(1920, nil) == "Type a width and a height in pixels.", "a side not typed")
check(typed(639, 1080) == "Each side needs at least 640 pixels." && typed(8193, 1080) == "Each side can be at most 8192 pixels."
      && typed(1080, 639) == "Each side needs at least 640 pixels." && typed(1080, 8193) == "Each side can be at most 8192 pixels.",
      "the floor and the ceiling of each side")
check(typed(1600, 639, true) == "Each side needs at least 640 pixels." && typed(639, 1600, true) == "Each side needs at least 640 pixels."
      && typed(1600, 8193, true) == "Each side can be at most 8192 pixels.", "a side out of bounds said before a Retina side's evenness")
check(typed(1921, 1080, true) == "A Retina desktop needs an even number of pixels each way."
      && typed(1920, 1081, true) == "A Retina desktop needs an even number of pixels each way." && typed(1921, 1081, false) == "1921x1081@1:0",
      "an odd Retina side, either; at 1x any count")
check(typed(1598, 1598, true) == "A Retina desktop needs at least 1600 pixels on one side and 1080 on the other: macOS shows a smaller one at standard resolution."
      && typed(1600, 1078, true) == "A Retina desktop needs at least 1600 pixels on one side and 1080 on the other: macOS shows a smaller one at standard resolution."
      && typed(3200, 896, true) == "A Retina desktop needs at least 1600 pixels on one side and 1080 on the other: macOS shows a smaller one at standard resolution."
      && typed(1600, 1080, true) == "800x540@2:0" && typed(1080, 1600, true) == "540x800@2:0" && typed(1600, 640, false) == "1600x640@1:0",
      "a Retina desktop under 1600 pixels on both sides, or under 1080 on one (P4's 1600×448 points): refused; 1600 × 1080 either way: taken; at 1x any")
check(typed(1920, 1080, false, 23) == "The refresh rate can be 24 to 120 Hz." && typed(1920, 1080, false, 121) == "The refresh rate can be 24 to 120 Hz."
      && typed(1920, 1080, false, nil) == "The refresh rate can be 24 to 120 Hz." && typed(1920, 1080, false, 24) == "1920x1080@1:24",
      "a rate out of 24 to 120 Hz, or not a number")
check(typed(1920, 1080, false, 80) == "1920x1080@1:80", "80 Hz: taken")
check(typed(1920, 1080, false, 75) == "1920x1080@1:75", "75 Hz, which no picker offers: taken")
// The list's sizes: each one a person could type too, at 120 Hz within the largest current iPad's ceiling (so an iPad Pro
// 13-inch takes every one of them as it is), and the nine of the plan.
for s in VS.offered {
    check(typed(s.widthPt * s.scale, s.heightPt * s.scale, s.scale == 2, 120) == "\(VS.id(s)):120", "\(VS.id(s)) of the list: within the ceiling at 120 Hz")
}
check(VS.offered.map(VS.id) == ["1440x900@2", "1512x982@2", "1728x1117@2", "1920x1080@2", "1920x1200@2", "2560x1440@2", "1920x1080@1", "2560x1440@1", "3440x1440@1"],
      "the list: the nine sizes of the plan, in its order")
// Every typed size the entry takes is a size VirtualDesktopSize takes as saved, and the other way round within the ceiling.
var entryWrong = 0
for _ in 0..<20_000 {
    let w = Int.random(in: 500...8400, using: &rng), h = Int.random(in: 500...8400, using: &rng), r = Bool.random(using: &rng)
    let hz = [0, 24, 30, 60, 80, 120, 23, 121][Int.random(in: 0...7, using: &rng)]
    let result = VB.entry(width: w, height: h, retina: r, hz: hz, ceiling: VB.largestIPad)
    let displayable = (640...8192).contains(w) && (640...8192).contains(h) && (!r || (w % 2 == 0 && h % 2 == 0 && max(w, h) >= 1600 && min(w, h) >= 1080))
    let rateOK = hz == 0 || (24...120).contains(hz)
    let within = w * h * (hz == 0 ? 120 : hz) <= 2_726_461_440
    switch result {
    case .success(let e):
        if !(displayable && rateOK && within) || VS.custom(VS.id(e.size)) != e.size || e.size.widthPt * e.size.scale != w || e.hz != hz { entryWrong += 1 }
    case .failure:
        if displayable && rateOK && within { entryWrong += 1 }
    }
}
check(entryWrong == 0, "20,000 random entries: taken exactly when they can be a display at a rate of 24 to 120 Hz within the ceiling, as saved (\(entryWrong) not)")
check(VB.fields("2752x2064@2").map { [$0.width, $0.height, $0.retina ? 1 : 0] } == [5504, 4128, 1] && VB.fields("device") == nil
      && VB.fields("1920x1080@1").map { [$0.width, $0.height, $0.retina ? 1 : 0] } == [1920, 1080, 0], "the entry's fields from a size in use")
check(VB.upTo(VB.largestIPad, known: []) == "No device has connected yet: up to 5504 × 4128 at 120 Hz, the largest current iPad’s, or as many pixels a second at a lower rate."
      && VB.upTo(iPhone15, known: [iPhone15]) == "Up to 5112 × 2358 at 120 Hz for iPhone 15 Pro, or as many pixels a second at a lower rate.", "what may be typed, said")
// A device as Settings names it: a device of Sill's calls itself "iPad (iPad16,6)" (its kind and model identifier), which
// is "your iPad", whole while another of its kind is known.
let ownPro = VB.Device(name: "iPad (iPad16,6)", pixelWidth: 2064, pixelHeight: 2752, phone: false, fps: 120)
let ownMini = VB.Device(name: "iPad (iPad14,1)", pixelWidth: 1488, pixelHeight: 2266, phone: false, fps: 60)
let ownPhone = VB.Device(name: "iPhone (iPhone16,1)", pixelWidth: 1179, pixelHeight: 2556, phone: true, fps: 120)
check(VB.shownName(ownPro, among: [ownPro, ownPhone]) == "your iPad" && VB.shownName(ownPhone, among: [ownPro, ownPhone], start: true) == "Your iPhone"
      && VB.shownName(ownPro, among: []) == "your iPad", "a device of Sill's: \"your iPad\", \"Your iPhone\" at a line's start")
check(VB.shownName(ownPro, among: [ownPro, ownMini, ownPhone]) == "your iPad (iPad16,6)" && VB.shownName(ownMini, among: [ownPro, ownMini], start: true) == "Your iPad (iPad14,1)"
      && VB.shownName(ownPhone, among: [ownPro, ownMini, ownPhone]) == "your iPhone", "two iPads known: each whole, so they read apart; the iPhone alone of its kind")
check(VB.shownName(VB.largestIPad, among: [ownPro]) == "iPad Pro 13-inch" && VB.shownName(VB.largestIPad, among: [], start: true) == "iPad Pro 13-inch"
      && VB.shownName(VB.Device(name: "(iPad16,6)", pixelWidth: 1, pixelHeight: 1, phone: false, fps: 60), among: []) == "(iPad16,6)"
      && VB.shownName(VB.Device(name: " (iPad16,6)", pixelWidth: 1, pixelHeight: 1, phone: false, fps: 60), among: []) == " (iPad16,6)"
      && VB.shownName(VB.Device(name: "iPad (mine", pixelWidth: 1, pixelHeight: 1, phone: false, fps: 60), among: []) == "iPad (mine",
      "a name with no identifier as it is: the table's, one with nothing before it, one never closed")
check(VB.upTo(ownPro, known: [ownPro, ownPhone]) == "Up to 5504 × 4128 at 120 Hz for your iPad, or as many pixels a second at a lower rate."
      && VB.sentence(.ceiling(ownPro), known: [ownPro, ownMini]) == "That’s more than Sill sends to your iPad (iPad16,6): up to 5504 × 4128 at 120 Hz, or as many pixels a second at a lower rate."
      && VB.sentence(.ceiling(ownPro)) == "That’s more than Sill sends to your iPad: up to 5504 × 4128 at 120 Hz, or as many pixels a second at a lower rate.",
      "what may be typed and the ceiling's sentence, of a device this Mac knows")
// The CLI: no device known, so the largest current iPad's ceiling.
check(VB.flagRefusal("2752x2064@2:120") == nil && VB.flagRefusal("device") == nil && VB.flagRefusal("1920x1080@2:60") == nil, "the CLI takes them")
check(VB.flagRefusal("3840x2160@2:120")?.hasPrefix("That’s more than Sill sends to iPad Pro 13-inch") == true, "…refuses 7680 × 4320 at 120 Hz with the ceiling's sentence")
check(VB.flagRefusal("8K")?.hasPrefix("--virtual-desktop=… takes device, main, a size of Sill for Mac's list (") == true
      && VB.flagRefusal("device:150")?.hasPrefix("--virtual-desktop=… takes") == true, "…and says its forms for anything else")
check(VB.flagRefusal("1920x1080@2:150") == "The refresh rate can be 24 to 120 Hz."
      && VB.flagRefusal("700x700@2") == "A Retina desktop needs at least 1600 pixels on one side and 1080 on the other: macOS shows a smaller one at standard resolution."
      && VB.flagRefusal("1600x448@2") == "A Retina desktop needs at least 1600 pixels on one side and 1080 on the other: macOS shows a smaller one at standard resolution."
      && VB.flagRefusal("9000x800@1") == "Each side can be at most 8192 pixels.", "…and a size of its own written right that cannot be, its own sentence")
// What a device gets: its own rate, the picture as it is within its budget, else scaled down evenly to it.
check(VB.view(width: 5504, height: 4128, hz: 120, device: VB.largestIPad) == VB.View(width: 5504, height: 4128, hz: 120, scaled: false),
      "an iPad Pro 13-inch: 5504 × 4128 at 120 Hz as it is")
let phoneView = VB.view(width: 5504, height: 4128, hz: 120, device: iPhone15)
check(phoneView.scaled && phoneView.hz == 120 && phoneView.width * phoneView.height * 120 <= 1_446_491_520 && phoneView.width % 2 == 0
      && phoneView.height % 2 == 0 && abs(Double(phoneView.width) / Double(phoneView.height) - 5504.0 / 4128) < 0.002 && phoneView.width >= 3990,
      "an iPhone 15 Pro: scaled down evenly to its budget at 120 Hz (\(phoneView))")
check(VB.view(width: 5504, height: 4128, hz: 120, device: miniDevice) == VB.View(width: 5504, height: 4128, hz: 60, scaled: false),
      "an iPad mini: at its own 60 Hz, the same picture is within its budget")
check(VB.deviceLine(width: 5504, height: 4128, hz: 120, device: VB.largestIPad) == "iPad Pro 13-inch shows it at full size, 120 Hz."
      && VB.deviceLine(width: 5504, height: 4128, hz: 120, device: iPhone15) == "iPhone 15 Pro shows it scaled down to \(phoneView.width) × \(phoneView.height), 120 Hz."
      && VB.deviceLine(width: 1920, height: 1080, hz: 0, device: miniDevice) == "iPad mini shows it at full size, 60 Hz.", "Settings' lines beside it")
check(VB.deviceLine(width: 5504, height: 4128, hz: 120, device: ownPro, among: [ownPro, ownPhone]) == "Your iPad shows it at full size, 120 Hz."
      && VB.deviceLine(width: 5504, height: 4128, hz: 120, device: ownPhone, among: [ownPro, ownPhone]) == "Your iPhone shows it scaled down to \(phoneView.width) × \(phoneView.height), 120 Hz."
      && VB.deviceLine(width: 1920, height: 1080, hz: 0, device: ownMini, among: [ownPro, ownMini]) == "Your iPad (iPad14,1) shows it at full size, 60 Hz.",
      "…named as a device of Sill's names itself")
var fitWrong = 0
for _ in 0..<20_000 {
    let w = Int.random(in: 640...8192, using: &rng), h = Int.random(in: 640...8192, using: &rng), fps = [24, 30, 60, 80, 120][Int.random(in: 0...4, using: &rng)]
    let budget = VB.budget(VB.current[Int.random(in: 0..<VB.current.count, using: &rng)])
    guard let f = VB.fitted(width: w, height: h, fps: fps, budget: budget) else {
        if w * h * fps > budget { fitWrong += 1 }
        continue
    }
    let shape = abs(Double(f.width) / Double(f.height) / (Double(w) / Double(h)) - 1)
    if w * h * fps <= budget || f.width * f.height * fps > budget || f.width % 2 != 0 || f.height % 2 != 0 || f.width > w || f.height > h
        || shape > 2.0 / Double(f.width) + 2.0 / Double(f.height) + 1e-6 || (f.width + 4) * (f.height + 4) * fps <= budget { fitWrong += 1 }
}
check(fitWrong == 0, "20,000 random sizes and budgets: scaled only past the budget, then within it, even, the shape kept, the largest such (\(fitWrong) not)")
// What this Mac's encoder carries, beside a chosen size (Noah's agreed point 2), from what Sill measured at run time.
check(VB.encoderNote(width: 5504, height: 4128, hz: 120, encoder: VB.Encoder()) == nil, "nothing known: no note")
check(VB.encoderNote(width: 3840, height: 2160, hz: 60, encoder: VB.Encoder(fps: 80)) == nil, "it carries it: no note")
check(VB.encoderNote(width: 3840, height: 2160, hz: 120, encoder: VB.Encoder(fps: 61.7)) == "This Mac streams this at about 61 frames a second.",
      "slower than asked: about how fast")
check(VB.encoderNote(width: 5120, height: 2880, hz: 60, encoder: VB.Encoder(widest: 4096)) == "This Mac’s video encoder takes at most 4096 pixels a side: Sill streams this scaled down to 4096 × 2304.",
      "wider than its hardware takes: scaled down (#295's 5K)")
check(VB.encoderNote(width: 7680, height: 4320, hz: 60, encoder: VB.Encoder(widest: 4096, fps: 38))
      == "This Mac’s video encoder takes at most 4096 pixels a side: Sill streams this scaled down to 4096 × 2304, at about 38 frames a second.", "both")
check(VB.encoderNote(width: 4000, height: 2000, hz: 60, encoder: VB.Encoder(widest: 4096)) == nil, "within its widest: no note")
check(VB.encoderNote(width: 2880, height: 5120, hz: 60, encoder: VB.Encoder(widest: 4096)) == "This Mac’s video encoder takes at most 4096 pixels a side: Sill streams this scaled down to 2304 × 4096.",
      "upright too: its longer side held")
check(VB.encoderNote(width: 1920, height: 1080, hz: 60, encoder: VB.Encoder(software: true))?.hasPrefix("This Mac streams on its software encoder") == true,
      "on the software encoder: that")
check(VB.encoderNote(width: 1920, height: 1080, hz: 60, encoder: VB.Encoder(fps: 58.5)) == nil, "within two frames of the rate: no note")
// TEST ONLY: SILL_TEST_ENCODER, a test host's encoder said.
check(VB.testEncoder(environment: [:], testHost: true) == (nil, nil), "no variable: none")
check(VB.testEncoder(environment: ["SILL_TEST_ENCODER": "widest=4096,fps=31"], testHost: true).encoder == VB.Encoder(widest: 4096, fps: 31),
      "widest and fps")
check(VB.testEncoder(environment: ["SILL_TEST_ENCODER": "widest=4096"], testHost: false).encoder == nil
      && VB.testEncoder(environment: ["SILL_TEST_ENCODER": "widest=4096"], testHost: false).line?.contains("ignored: only a --synthetic test host") == true,
      "never Sill.app's")
check(VB.testEncoder(environment: ["SILL_TEST_ENCODER": "wide=4096"], testHost: true).encoder == nil
      && VB.testEncoder(environment: ["SILL_TEST_ENCODER": "fps=-1"], testHost: true).encoder == nil, "a word it does not know, or a rate that is none: ignored")

// MARK: VirtualDesktopLife: when the Virtual Desktop exists (plan §6 and §10)

typealias Life = VirtualDesktopLife
var asked = Life.Seen()
asked.switchOn = true
asked.shown = true
check(Life.spacing == 3 && Life.perMinute == 10 && Life.minute == 60 && Life.mainAfter == 2,
      "one change every 3 s and ten a minute, 2 s of a real screen (its grace is Settings' choice, below)")
// Made, kept while shown, 30 s after the last show, removed.
var life = Life(grace: 30)
check(life.look(Life.Seen(), at: 0) == .idle, "off: nothing")
var seen = asked
check(life.look(seen, at: 1) == .make, "shown, on, a real screen, unlocked, on the console: made")
life.made(.virtualDesktop, at: 1)
seen.exists = true
check(life.look(seen, at: 2) == .keep(until: nil) && life.role == .virtualDesktop, "shown: kept, nothing to look at later")
seen.shown = false
check(life.look(seen, at: 10) == .keep(until: 40), "stepped away at 10: kept until 40, 30 s from the look that found it no longer shown")
check(life.look(seen, at: 39.9) == .keep(until: 40), "…still at 39.9")
check(life.look(seen, at: 40) == .remove(.grace), "…removed at 40")
life.removed(at: 40)
seen.exists = false
check(life.look(seen, at: 41) == .idle && life.role == nil, "gone: nothing until shown again")
// Never made but when asked, with everything it needs.
let blocks: [(String, (inout Life.Seen) -> Void)] = [
    ("switched off", { $0.switchOn = false }), ("not shown", { $0.shown = false }), ("unavailable", { $0.available = false }),
    ("the guard holds", { $0.guardHolds = true }), ("no real screen (the headless role's)", { $0.realScreens = 0 }),
    ("locked", { $0.locked = true }), ("off console", { $0.offConsole = true }),
]
for (name, block) in blocks {
    var l = Life(grace: 30)
    var s = asked
    block(&s)
    check(l.look(s, at: 0) == .idle, "never made: \(name)")
}
// Locked: kept past its 30 s until the unlock, then 30 s from it; a switch changed meanwhile waits too.
var locked = Life(grace: 30)
var ls = asked
_ = locked.look(ls, at: 0)
locked.made(.virtualDesktop, at: 0)
ls.exists = true
ls.shown = false
check(locked.look(ls, at: 5) == .keep(until: 35), "stepped away at 5")
ls.locked = true
check(locked.look(ls, at: 20) == .keep(until: nil), "locked: kept, with no time to look again")
check(locked.look(ls, at: 50) == .keep(until: nil), "locked past its 30 s: kept until the unlock")
ls.switchOn = false
check(locked.look(ls, at: 55) == .keep(until: nil), "switched off while locked: waits for the unlock")
ls.switchOn = true
ls.locked = false
check(locked.look(ls, at: 60) == .keep(until: 90) && locked.unlockedAt == 60, "unlocked at 60: 30 s from the unlock")
check(locked.look(ls, at: 90) == .remove(.grace), "…then it goes")
var lockedOff = Life(grace: 30)
var lo = asked
_ = lockedOff.look(lo, at: 0)
lockedOff.made(.virtualDesktop, at: 0)
lo.exists = true
lo.locked = true
lo.shown = false
lo.switchOn = false
check(lockedOff.look(lo, at: 10) == .keep(until: nil), "off while locked: kept")
lo.locked = false
check(lockedOff.look(lo, at: 20) == .remove(.switchedOff), "…removed at the unlock")
// Switched off: removed, but never sooner than 3 s after the last change; the newest request wins.
var off = Life(grace: 30)
var os = asked
_ = off.look(os, at: 0)
off.made(.virtualDesktop, at: 0)
os.exists = true
os.switchOn = false
check(off.look(os, at: 1) == .spaced(.remove(.switchedOff), until: 3), "off 1 s after its make: waits for the spacing")
os.switchOn = true
check(off.look(os, at: 2) == .keep(until: nil), "on again before then: kept (the newest wins)")
check(off.look(os, at: 3) == .keep(until: nil), "…and nothing is removed at 3")
os.switchOn = false
check(off.look(os, at: 4) == .remove(.switchedOff), "off past the spacing: removed at once")
off.removed(at: 4)
os.exists = false
os.switchOn = true
check(off.look(os, at: 5) == .spaced(.make, until: 7), "on again 1 s after the removal: made 3 s after it")
check(off.look(os, at: 7) == .make, "…then")
// Off console: removed at once, the spacing or not.
var console = Life(grace: 30)
var cs = asked
_ = console.look(cs, at: 0)
console.made(.virtualDesktop, at: 0)
cs.exists = true
cs.offConsole = true
cs.shown = false
check(console.look(cs, at: 0.5) == .remove(.offConsole), "off console half a second after its make: removed at once")
// The main display beside a real screen, and no device shows it: it goes, as the headless release does.
var main = Life(grace: 30)
var ms = asked
_ = main.look(ms, at: 0)
main.made(.virtualDesktop, at: 0)
ms.exists = true
ms.isMain = true
ms.shown = false
check(main.look(ms, at: 1) == .keep(until: 2), "main and shown by none, a real screen working since 0: 2 s of it first")
check(main.look(ms, at: 2) == .spaced(.remove(.main), until: 3), "…then removed, after the spacing")
ms.locked = true
check(main.look(ms, at: 3) == .remove(.main), "…locked or not")
// …and a device shows it (#576, #535): never removed for that. Sill gives the main place back: at once at its make, else
// once it has been the main display 2 s beside a screen that has worked 2 s; three times in one display's life at most,
// and never again after one macOS did not take. Then it stays as it is.
var given = Life(grace: 30)
var gs = asked
check(given.look(gs, at: 100) == .make && !given.handsBackAtMake(gs), "made; before macOS has it up there is nothing to give back")
given.made(.virtualDesktop, at: 100)
gs.exists = true
check(!given.handsBackAtMake(gs), "it came up beside the screen: nothing to give back")
gs.isMain = true
check(given.handsBackAtMake(gs), "it came up as the main display: the main place given back at once")
gs.realScreens = 0
check(!given.handsBackAtMake(gs), "…but not with no real screen to give it to")
gs.realScreens = 1
given.handedBack(took: true)
gs.isMain = false
check(given.look(gs, at: 101) == .keep(until: nil) && given.handBacks == 1 && !given.handBackRefused, "taken: it stays, shown, an extra display")
check(given.look(gs, at: 500) == .keep(until: nil) && given.role == .virtualDesktop, "…for as long as the device shows it")
gs.isMain = true
check(given.look(gs, at: 600) == .keep(until: 602) && given.mainSince == 600, "the main display later (a monitor came, the person): 2 s of it first")
check(given.look(gs, at: 601.9) == .keep(until: 602), "…from the first look that found it")
check(given.look(gs, at: 602) == .handBack, "…then the main place given back")
check(given.look(gs, at: 602.5) == .handBack, "…asked until it is done")
given.handedBack(took: true)
check(given.look(gs, at: 603) == .keep(until: 605) && given.handBacks == 2, "main again at once: 2 s of it again, from this look")
gs.isMain = false
check(given.look(gs, at: 604) == .keep(until: nil) && given.mainSince == nil, "no longer: nothing to give back")
gs.isMain = true
check(given.look(gs, at: 610) == .keep(until: 612) && given.look(gs, at: 612) == .handBack, "a third time")
given.handedBack(took: true)
check(given.look(gs, at: 700) == .keep(until: nil) && !given.handsBackAtMake(gs) && Life.handBacksMax == 3,
      "a fourth: something else wants it the main display; left as it is, and kept while shown")
gs.shown = false
check(given.look(gs, at: 701) == .remove(.main), "…until no device shows it: gone at once, not its grace after")
given.removed(at: 701)
gs.exists = false
gs.isMain = false
gs.shown = true
check(given.look(gs, at: 710) == .make, "shown again: made")
given.made(.virtualDesktop, at: 710)
gs.exists = true
gs.isMain = true
check(given.handsBackAtMake(gs) && given.handBacks == 0, "another display: its own three")
given.handedBack(took: false)
check(given.handBackRefused && !given.handsBackAtMake(gs) && given.look(gs, at: 720) == .keep(until: nil),
      "macOS did not take it: never asked again in this display's life, and kept while shown")
gs.switchOn = false
check(given.look(gs, at: 730) == .remove(.switchedOff), "…switched off: gone, the main display or not")
var soon = Life(grace: 30)
var ss = asked
ss.realScreens = 0
_ = soon.look(ss, at: 0)
soon.made(.virtualDesktop, at: 0)
ss.exists = true
ss.isMain = true
ss.realScreens = 1
var offMain = soon
_ = offMain.look(ss, at: 10)
var sw = ss
sw.switchOn = false
check(offMain.look(sw, at: 14) != .handBack, "switched off while it is the main display: never the main place first")
// The headless release's 2 s (HeadlessDesktopPolicy.Watch.hysteresis, VirtualDisplay.swift, which this check does not
// compile), read as text from the repository this file is in.
let watchSource = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Sources/SillHost/VirtualDisplay.swift")
let hysteresis = ((try? String(contentsOf: watchSource, encoding: .utf8)) ?? "").split(separator: "\n")
    .first { $0.contains("static let hysteresis: Double = ") }
    .flatMap { Double($0.components(separatedBy: "= ").last!.trimmingCharacters(in: .whitespaces)) }
check(hysteresis != nil && Life.mainAfter == hysteresis, "the same 2 s as the headless release, Watch.hysteresis (\(String(describing: hysteresis)))")
// The roles change hands with no second display.
var roles = Life(grace: 30)
var rs = asked
_ = roles.look(rs, at: 0)
roles.made(.virtualDesktop, at: 0)
rs.exists = true
rs.realScreens = 0
rs.isMain = true
check(roles.look(rs, at: 10) == .headless && roles.role == .headless, "the last real screen gone: it is the headless display (Watch's)")
rs.switchOn = false
rs.shown = false
check(roles.look(rs, at: 11) == .headless, "…kept by Watch, whatever the Virtual Desktop's switch")
rs.switchOn = true
rs.shown = true
rs.realScreens = 1
check(roles.look(rs, at: 20) == .headless, "a real screen back while it is the main display: the headless release's, once due")
// …which asks first: a device shows it, so it stays, the main place given back (a closed lid's monitor that went and came).
check(roles.staysInstead(rs), "shown, the switch on, unlocked, on the console, the main display: it stays instead")
for (name, change) in [("shown by none", { $0.shown = false }), ("switched off", { $0.switchOn = false }), ("locked", { $0.locked = true }),
                       ("off console", { $0.offConsole = true }), ("an extra display already", { $0.isMain = false }),
                       ("no real screen", { $0.realScreens = 0 }), ("gone", { $0.exists = false })] as [(String, (inout Life.Seen) -> Void)] {
    var other = rs
    change(&other)
    check(!roles.staysInstead(other), "\(name): the headless release")
}
var notTaken = roles
notTaken.handedBack(took: false)
check(!notTaken.staysInstead(rs) && notTaken.look(rs, at: 22) == .keep(until: nil) && notTaken.role == .virtualDesktop,
      "macOS did not take the main place back: the Virtual Desktop all the same, kept while shown")
var gaveBack = roles
gaveBack.handedBack(took: true)
rs.isMain = false
check(gaveBack.look(rs, at: 22) == .keep(until: nil) && gaveBack.role == .virtualDesktop && !gaveBack.staysInstead(rs),
      "…taken: the Virtual Desktop, an extra display")
check(roles.look(rs, at: 20.5) == .keep(until: nil) && roles.role == .virtualDesktop,
      "an extra display again, shown, the switch on: the Virtual Desktop again")
var release = Life(grace: 30)
var hs = asked
hs.exists = true
hs.realScreens = 0
hs.isMain = true
release.made(.headless, at: 0)
check(release.look(hs, at: 1) == .headless, "the headless display: Watch's")
hs.realScreens = 1
hs.isMain = false
hs.shown = false
check(release.look(hs, at: 5) == .headless, "a real screen back, nobody shows it: the headless release")
hs.shown = true
hs.switchOn = false
check(release.look(hs, at: 6) == .headless, "…shown, but the switch off: the headless release")
hs.switchOn = true
hs.locked = true
check(release.look(hs, at: 7) == .headless, "…locked: the headless release")
var untold = Life(grace: 30)
var us = asked
us.exists = true
check(untold.look(us, at: 0) == .headless && untold.role == .headless, "a display Sill was not told it made: Watch's, never removed here")
check(untold.look(us, at: 1) == .keep(until: nil) && untold.role == .virtualDesktop, "…shown, the switch on, an extra display: the Virtual Desktop")
// Made and never shown (a takeover's display, a coordinator's make): 30 s from the make.
var never = Life(grace: 30)
var ns = Life.Seen()
ns.switchOn = true
ns.exists = true
never.made(.virtualDesktop, at: 0)
check(never.look(ns, at: 1) == .keep(until: 30) && never.madeAt == 0, "made and never shown: 30 s from its make")
// Another display has its number (DisplayNumbers, #357: a dock's monitors back beside it), which every stream of either then
// shows as one: gone, though a device shows it, and made again for that device; the spacing holds, and a lock.
var shared = Life(grace: 30)
var sn = asked
_ = shared.look(sn, at: 0)
shared.made(.virtualDesktop, at: 0)
sn.exists = true
check(shared.look(sn, at: 50) == .keep(until: nil), "a number of its own: kept while shown")
sn.shares = true
check(shared.look(sn, at: 100) == .remove(.shares), "another display's: gone, though a device shows it")
sn.locked = true
check(shared.look(sn, at: 101) == .keep(until: nil), "…not under a locked screen")
sn.locked = false
shared.removed(at: 102)
sn.exists = false
sn.shares = false
check(shared.look(sn, at: 103) == .spaced(.make, until: 105) && shared.look(sn, at: 105) == .make, "made again for the device, 3 s after")
shared.made(.virtualDesktop, at: 105)
sn.exists = true
check(shared.look(sn, at: 106) == .keep(until: nil), "…with a number of its own: kept")
sn.shares = true
check(shared.look(sn, at: 107) == .spaced(.remove(.shares), until: 108), "a second dock at once: the spacing holds")
sn.shown = false
check(shared.look(sn, at: 120) == .remove(.shares), "shown by none: gone too, sooner than its grace (a stream of that monitor would show it)")
sn.realScreens = 0
check(shared.look(sn, at: 130) == .headless, "the Mac's only display: Watch's, kept")
check(Life.removedLine(.shares, moved: 2, of: 2, to: "DELL P2219H", grace: 5)
      == "Virtual Desktop: another display came with its number, and a stream of either may show the other; moved 2 windows to DELL P2219H and removed it.",
      "its line")
// Noah, 2026-12-24: it stays for as long as a device that showed it is connected, whatever that device shows now; its grace
// counts from the last one's disconnect. Remove it when no device shows it (off by default) is the rule before.
check(Life(grace: 5).stays && !Life(grace: 5, stays: false).stays, "it stays for a connected device unless told otherwise")
var held = Life(grace: 5)
var hl = asked
check(held.look(hl, at: 0) == .make, "made when shown, as ever")
held.made(.virtualDesktop, at: 0)
hl.exists = true
hl.held = true
hl.shown = false
check(held.look(hl, at: 10) == .keep(until: nil) && held.look(hl, at: 5_000) == .keep(until: nil), "stepped away, its device connected: it stays, with nothing to look at later")
hl.locked = true
check(held.look(hl, at: 5_010) == .keep(until: nil), "…locked too")
hl.locked = false
check(held.look(hl, at: 5_100) == .keep(until: nil), "…and after the unlock, no grace from it")
hl.held = false
check(held.look(hl, at: 6_000) == .keep(until: 6_005), "its device gone: its grace from then")
hl.held = true
check(held.look(hl, at: 6_004) == .keep(until: nil), "…back within it: held again")
hl.held = false
check(held.look(hl, at: 7_000) == .keep(until: 7_005) && held.look(hl, at: 7_005) == .remove(.grace), "…gone for good: removed its grace after")
held.removed(at: 7_005)
hl.exists = false
hl.held = true
check(held.look(hl, at: 7_100) == .idle, "never made for a device that only holds one: shown alone")
// Everything else as it is: off console, switched off, another display with its number.
for (name, change, why) in [("off console", { $0.offConsole = true }, .offConsole), ("switched off", { $0.switchOn = false }, .switchedOff),
                            ("another display's number", { $0.shares = true }, .shares)] as [(String, (inout Life.Seen) -> Void, Life.Why)] {
    var other = Life(grace: 5)
    var os = asked
    _ = other.look(os, at: 0)
    other.made(.virtualDesktop, at: 0)
    os.exists = true; os.held = true; os.shown = false
    change(&os)
    check(other.look(os, at: 50) == .remove(why), "held, \(name): gone at once, as ever")
}
// The main display beside a real screen: held, it gives the main place back, as shown; where macOS does not take it, it goes.
var heldMain = Life(grace: 5)
var hm = asked
_ = heldMain.look(hm, at: 0)
heldMain.made(.virtualDesktop, at: 0)
hm.exists = true; hm.held = true; hm.shown = false; hm.isMain = true
check(heldMain.look(hm, at: 100) == .keep(until: 102) && heldMain.look(hm, at: 102) == .handBack, "held, the main display: its place given back after 2 s")
var heldRefused = heldMain
heldRefused.handedBack(took: false)
check(heldRefused.look(hm, at: 103) == .remove(.main), "…not taken: gone (no device would see this Mac's menu bar)")
heldMain.handedBack(took: true)
hm.isMain = false
check(heldMain.look(hm, at: 103) == .keep(until: nil), "…taken: it stays")
hm.isMain = true; hm.locked = true
check(heldMain.look(hm, at: 200) == .keep(until: 202) && heldMain.look(hm, at: 202) == .handBack, "…locked too")
hm.locked = false; hm.switchOn = false
check(heldMain.look(hm, at: 210) == .remove(.main), "…switched off: gone, not given back")
// The Mac's last screen goes and comes back while a device holds it: the Virtual Desktop again.
var heldRole = Life(grace: 5)
var hr = asked
_ = heldRole.look(hr, at: 0)
heldRole.made(.virtualDesktop, at: 0)
hr.exists = true; hr.held = true; hr.shown = false; hr.realScreens = 0; hr.isMain = true
check(heldRole.look(hr, at: 10) == .headless, "held, the last real screen gone: the headless display")
hr.realScreens = 1
check(heldRole.look(hr, at: 20) == .headless && heldRole.staysInstead(hr), "…back, the main display still: it stays instead of the headless release")
hr.isMain = false
check(heldRole.look(hr, at: 21) == .keep(until: nil) && heldRole.role == .virtualDesktop, "…an extra display: the Virtual Desktop again, held")
// The switch on: the rule before, and what a change of it does to one that is there.
var only = Life(grace: 5, stays: false)
var ol = asked
_ = only.look(ol, at: 0)
only.made(.virtualDesktop, at: 0)
ol.exists = true; ol.held = true; ol.shown = false
check(only.look(ol, at: 10) == .keep(until: 15) && only.look(ol, at: 15) == .remove(.grace), "the switch on: gone 5 s after no device shows it, its device connected or not")
only.stays = true
check(only.look(ol, at: 16) == .keep(until: nil), "…turned off before it went: held")
only.stays = false
check(only.look(ol, at: 100) == .keep(until: 105) && only.look(ol, at: 105) == .remove(.grace), "…turned on while it only stays for its device: its grace from then")
// Who holds it.
do {
    typealias H = Life.Holders
    let ipad = H.Device.key(Data([1])), phone = H.Device.key(Data([2]))
    let object = NSObject(), guest = H.Device.session(ObjectIdentifier(object))
    var h = H()
    h.look(exists: false, shown: true, connected: [ipad])
    check(!h.hold([ipad]), "asked for and not made yet: held by none")
    h.look(exists: true, shown: true, connected: [ipad, guest])
    check(h.hold([ipad]) && h.hold([guest]) && h.hold([ipad, phone]), "each device connected while it is shown holds it: they all see the one picture")
    h.look(exists: true, shown: false, connected: [ipad, guest, phone])
    check(!h.hold([phone]) && h.hold([guest, phone]) && !h.hold([]), "one that came while something else showed never holds it")
    h.look(exists: true, shown: false, connected: [phone])
    check(!h.hold([phone]) && !h.hold([guest]) && h.hold([ipad]), "gone: a session without a key is forgotten (its identifier may be another's), a device with one is known again")
    h.look(exists: true, shown: true, connected: [phone])
    check(h.hold([phone]) && h.hold([ipad]), "…the other shows it now: it holds it too")
    h.look(exists: false, shown: false, connected: [ipad, phone])
    h.look(exists: true, shown: false, connected: [ipad, phone])
    check(!h.hold([ipad, phone]) && h.showed.isEmpty, "removed: the next one is held by who shows that")
}
// A new size waits until a device shows it anew.
do {
    var r = Life.Refit()
    check(!r.look(due: false, shown: true) && !r.look(due: false, shown: false) && !r.look(due: false, shown: true), "the size it was made for: nothing")
    check(!r.look(due: true, shown: true) && !r.look(due: true, shown: true), "another chosen while a device looks at it: not under its eyes")
    check(!r.look(due: true, shown: false) && !r.look(due: true, shown: false), "…nor while none does")
    check(r.look(due: true, shown: true), "…shown anew: now")
    check(!r.look(due: false, shown: true) && !r.look(due: true, shown: true), "made again: another after that waits again")
    _ = r.look(due: true, shown: false)
    check(!r.look(due: false, shown: false) && !r.look(due: true, shown: true) , "the choice taken back meanwhile: nothing")
}
check(Life.refitLine == "Virtual Desktop: it should have another size since it was made; removed it: the next one is made at that size.", "its line")
// HDR turned on or off (HDRPolicy.remakes): another takes its place while a device shows it, so the main display never shows
// (Noah, 2026-12-25); shown by none it goes; not under a locked screen, nor while it is the Mac's only display; switched off meanwhile, that is why it goes.
// macOS reads no mode of it since another of Sill's displays had its number for a moment (SillDisplays.unread; Noah's Mac,
// 2026-12-26): gone and made again by the same rules, shown or not, but under a locked screen.
var blind = Life(grace: 30)
var bn = asked
_ = blind.look(bn, at: 0)
blind.made(.virtualDesktop, at: 0)
bn.exists = true
bn.unread = true
check(blind.look(bn, at: 2) == .spaced(.remove(.unread), until: 3), "no mode read: gone, once the spacing allows")
bn.locked = true
check(blind.look(bn, at: 5) == .keep(until: nil), "…not under a locked screen")
bn.locked = false; bn.shown = false
check(blind.look(bn, at: 6) == .remove(.unread), "…a window of a device's streaming beside it: gone at once, not after its grace")
blind.removed(at: 6)
bn.exists = false; bn.unread = false
check(blind.look(bn, at: 7) == .idle, "…and not made again while no device shows it")
bn.shown = true
check(blind.look(bn, at: 7.5) == .spaced(.make, until: 9), "a device back on it within 3 s has the main display until then")
check(blind.look(bn, at: 9) == .make, "…and made again for the device that comes back to it")
check(Life.removedLine(.unread, moved: 1, of: 1, to: "Built-in Retina Display", grace: 5)
      == "Virtual Desktop: macOS reads no size of it any more, since another display had its number for a moment; moved 1 window to Built-in Retina Display and removed it.", "its line")
// HDR turned on or off (HDRPolicy.remakes): made anew, though a device shows it, 3 s after its removal; not
// under a locked screen, nor while it is the Mac's only display; switched off meanwhile, that is why it goes.
var light = Life(grace: 30)
var hn = asked
_ = light.look(hn, at: 0)
light.made(.virtualDesktop, at: 0)
hn.exists = true
hn.remakes = true
check(light.look(hn, at: 2) == .spaced(.swap(.hdr), until: 3), "HDR turned on 2 s after its make: the spacing holds")
check(light.look(hn, at: 50) == .swap(.hdr), "HDR turned on while a device shows it: another in its place, never gone from under it")
var turned = light
turned.made(.virtualDesktop, at: 50)
turned.swapped(at: 51)
check(turned.role == .virtualDesktop && turned.madeAt == 50 && Array(turned.changes.suffix(2)) == [50, 51], "a swap: the Virtual Desktop throughout, two changes in the minute")
check(turned.look(hn, at: 53) == .spaced(.swap(.hdr), until: 54) && turned.look(hn, at: 54) == .swap(.hdr), "Color changed back at once: 3 s after the old one went")
hn.remakes = false
check(turned.look(hn, at: 55) == .keep(until: nil), "…and kept once it is as it should be")
hn.remakes = true
hn.guardHolds = true
check(light.look(hn, at: 50) == .remove(.hdr), "the guard for #380 holds: no display is made, so none takes its place")
hn.guardHolds = false
hn.available = false
check(light.look(hn, at: 50) == .remove(.hdr), "nor where Sill can make none")
hn.available = true
hn.shown = false
check(light.look(hn, at: 50) == .remove(.hdr), "shown by none: it goes, and the next make has it right")
hn.shown = true
hn.locked = true
check(light.look(hn, at: 51) == .keep(until: nil), "…not under a locked screen")
hn.locked = false
hn.switchOn = false
check(light.look(hn, at: 52) == .remove(.switchedOff), "…switched off meanwhile: for that")
hn.switchOn = true
light.removed(at: 53)
hn.exists = false
hn.remakes = false
check(light.look(hn, at: 54) == .spaced(.make, until: 56) && light.look(hn, at: 56) == .make, "made again for the device, 3 s after")
hn.exists = true
hn.remakes = true
hn.realScreens = 0
check(light.look(hn, at: 90) == .headless, "the Mac's only display, no device there: Watch's, kept as it is")
hn.watched = true
check(light.look(hn, at: 90) == .swap(.hdr), "…a device there: another in its place, never removed")
hn.shown = false
check(light.look(hn, at: 90) == .swap(.hdr), "…whatever the device shows")
hn.shown = true
for (what, set) in [("locked", { $0.locked = true }), ("off console", { $0.offConsole = true }), ("the guard holds", { $0.guardHolds = true }), ("HDR as it should be", { $0.remakes = false })]
    as [(String, (inout Life.Seen) -> Void)] {
    var h = hn
    set(&h)
    var l = light
    check(l.look(h, at: 90) == .headless, "…not while \(what)")
}
check(Life.swappedLine(hdr: true, ids: (old: 7, new: 8), ms: 700, moved: 1, of: 1, held: true, headless: true)
      .hasPrefix("Headless display: Color changed, so an HDR display took its place (id 7, then 8) in 700 ms; 1 window went over."), "its line")
// In place (VirtualDesktopColor), where it can: the same display, whoever shows it, and nothing made.
var still = Life(grace: 30)
var ip = asked
_ = still.look(ip, at: 0)
still.made(.virtualDesktop, at: 0)
ip.exists = true; ip.remakes = true; ip.inPlace = true
check(still.look(ip, at: 2) == .spaced(.inPlace(.hdr), until: 3), "Color changed 2 s after its make: the spacing holds")
check(still.look(ip, at: 50) == .inPlace(.hdr), "Color changed while a device shows it: in place, no other display")
ip.guardHolds = true
check(still.look(ip, at: 50) == .inPlace(.hdr), "...the guard for #380 has no say: nothing is made")
ip.guardHolds = false
ip.available = false
check(still.look(ip, at: 50) == .remove(.hdr), "...not where Sill can do nothing with displays")
ip.available = true
ip.shown = false
check(still.look(ip, at: 51) == .inPlace(.hdr), "...shown by none, too: its windows stay on it")
ip.shown = true
ip.locked = true
check(still.look(ip, at: 52) == .keep(until: nil), "...not under a locked screen")
ip.locked = false
ip.switchOn = false
check(still.look(ip, at: 53) == .remove(.switchedOff), "...switched off meanwhile: gone, for that")
ip.switchOn = true
let madeThen = still.madeAt
still.changedInPlace(at: 54)
check(still.role == .virtualDesktop && still.madeAt == madeThen && still.changes == [0, 54], "changed: the display it was, one change for the spacing")
check(still.look(ip, at: 55) == .spaced(.inPlace(.hdr), until: 57) && still.look(ip, at: 57) == .inPlace(.hdr), "changed back at once: 3 s after")
ip.inPlace = false
check(still.look(ip, at: 60) == .swap(.hdr), "it failed to once: another takes its place")
ip.realScreens = 0; ip.inPlace = true
check(still.look(ip, at: 70) == .headless, "the Mac's only display, no device there: Watch's, kept as it is")
ip.watched = true
check(still.look(ip, at: 71) == .inPlace(.hdr), "...a device there: in place, no other display")
ip.guardHolds = true
check(still.look(ip, at: 72) == .inPlace(.hdr), "...the guard has no say")
ip.locked = true
check(still.look(ip, at: 73) == .headless, "...not while locked")
check(Life.waitedLine(.inPlace(.hdr), waited: 1.2, fullMinute: false) == "Virtual Desktop: waited 1.2 s before changing it (3 s since the last change).", "one that waited")
check(Life.swapFailedLine(hdr: true, why: "x", changed: true)
      == "Virtual Desktop: another HDR display could not take its place (x); it stays, and apps that were open may show HDR wrong until they are opened again.", "a swap that came to nothing after it had changed")
check(Life.removedLine(.hdr, moved: 1, of: 1, to: "DELL P2219H", grace: 5)
      == "Virtual Desktop: HDR was turned on or off, and it is made anew for that; moved 1 window to DELL P2219H and removed it.", "its line")
// …and while a device that showed it only holds it: when a device shows it again, as for a new size.
var lit = Life(grace: 5)
var hw = asked
_ = lit.look(hw, at: 0)
lit.made(.virtualDesktop, at: 0)
hw.exists = true; hw.held = true; hw.shown = false; hw.remakes = true
check(lit.look(hw, at: 50) == .keep(until: nil) && lit.waitsForHDR(hw), "HDR turned on while its device shows something else: it stays, its windows with it")
hw.shown = true
check(!lit.waitsForHDR(hw) && lit.look(hw, at: 60) == .swap(.hdr), "…shown again: another takes its place then")
hw.shown = false; lit.stays = false
check(!lit.waitsForHDR(hw) && lit.look(hw, at: 61) == .remove(.hdr), "…with Remove it when no device shows it: at once, as before")
lit.stays = true; hw.inPlace = true
check(!lit.waitsForHDR(hw) && lit.look(hw, at: 70) == .inPlace(.hdr), "…held, where it can change in place: at once, its windows where they are")
hw.available = false
check(lit.waitsForHDR(hw) && lit.look(hw, at: 71) == .keep(until: nil), "…not where Sill can do nothing with displays: it waits")
// What becomes of a swap.
let likeDuo = VDS.Size(widthPt: 979, heightPt: 612, scale: 2)
func swapEnd(_ came: VDS.Size?, shares: String? = nil, listed: Bool = true, locked: Bool = false) -> Life.SwapEnd {
    Life.swapEnd(like: likeDuo, came: came, shares: shares, listed: listed, locked: locked)
}
check(swapEnd(likeDuo) == .turnOver, "up as the old one was: the windows go over and the old one goes")
check(swapEnd(nil, listed: false) == .back(why: "the new display never came up"), "never up: the old one stays")
check(swapEnd(VDS.Size(widthPt: 1958, heightPt: 1224, scale: 1)) == .back(why: "the new display came up at 1958×1224 @1×, not 979×612 @2×"), "at another mode: the old one stays")
check(swapEnd(likeDuo, shares: "mixed up") == .back(why: "mixed up"), "with another display's number: nothing may stream it")
check(swapEnd(likeDuo, listed: false) == .back(why: "macOS does not offer the new display to stream"), "not to be streamed: the old one stays, never the main display")
check(swapEnd(likeDuo, locked: true) == .back(why: nil) && swapEnd(nil, locked: true) == .back(why: nil), "locked meanwhile: nothing refused, asked again")
check(Life.swappedLine(hdr: true, ids: (old: 184, new: 185), ms: 840, moved: 2, of: 2, held: true)
      == "Virtual Desktop: Color changed, so an HDR display took its place (id 184, then 185) in 840 ms; 2 windows went over. The devices kept the last picture meanwhile.", "a swap's line")
check(Life.swappedLine(hdr: false, ids: (old: 185, new: 186), ms: 900, moved: 1, of: 1, held: true)
      == "Virtual Desktop: Color changed, so an SDR display took its place (id 185, then 186) in 900 ms; 1 window went over. The devices kept the last picture meanwhile.", "…back to SDR, one window")
check(Life.swappedLine(hdr: true, ids: (old: 1, new: 2), ms: 5, moved: 1, of: 3, held: false)
      == "Virtual Desktop: Color changed, so an HDR display took its place (id 1, then 2) in 5 ms; 1 of 3 windows went over (the rest go where macOS puts them).", "…not all of them, and no picture held")
check(Life.swappedLine(hdr: true, ids: nil, ms: 12, moved: 0, of: 0, held: true)
      == "Virtual Desktop: Color changed, so an HDR display took its place in 12 ms. The devices kept the last picture meanwhile. (TEST ONLY: none was made.)", "…a test host's")
check(Life.swapFailedLine(hdr: true, why: "it never came up")
      == "Virtual Desktop: could not be made anew for HDR (it never came up); it stays as it was, sent in SDR, until Color is chosen again."
      && Life.swapFailedLine(hdr: false, why: "x").contains("anew for SDR (x)"), "a swap that came to nothing")
check(Life.waitedLine(.swap(.hdr), waited: 1.2, fullMinute: false) == "Virtual Desktop: waited 1.2 s before making it anew (3 s since the last change).", "one that waited")
// The spacing's minute: ten changes, then a minute after the first of them; ten kept.
var minute = Life(grace: 30)
for i in 0..<10 { minute.removed(at: Double(i) * 3) }
check(minute.nextAllowed == 60 && minute.changes.count == 10, "ten changes in 27 s: the next a minute after the first (\(minute.nextAllowed))")
minute.removed(at: 60)
check(minute.nextAllowed == 63 && minute.changes.first == 3, "then 3 s after the last, and a minute after the tenth last")
for i in 0..<5 { minute.removed(at: 70 + Double(i)) }
check(minute.changes.count == 10 && minute.changes.last == 74, "only the last ten kept")
check(Life(grace: 5).nextAllowed == -Double.infinity, "no change yet: any time")
// A device that starts on it (DesktopDisplays.startsOnVirtual) waits what is left of the spacing with nothing streaming.
var start = Life(grace: 5)
check(start.startWait(at: 0) == 0, "no change yet: no wait")
start.made(.virtualDesktop, at: 0); start.removed(at: 10)
check(start.startWait(at: 10) == 3 && start.startWait(at: 11) == 2 && start.startWait(at: 13) == 0 && start.startWait(at: 60) == 0,
      "just after it went: the spacing's rest, 3 s at most, then none")
check(minute.startWait(at: 74) == 0 && minute.nextAllowed > 77, "a minute's changes full: no wait (the main display shows meanwhile), \(minute.nextAllowed)")
// The lines.
check(Life.removedLine(.grace, moved: 3, of: 3, to: "Built-in Retina Display", grace: 30)
      == "Virtual Desktop: no device has shown it for 30 s; moved 3 windows to Built-in Retina Display and removed it.", "the grace's line, as the plan words it")
check(Life.removedLine(.grace, moved: 0, of: 0, to: "Built-in Retina Display", grace: 5)
      == "Virtual Desktop: no device has shown it for 5 s; removed it.", "…with Settings' 5 s, the default (the line Noah's first test reads)")
check(Life.removedLine(.grace, moved: 2, of: 2, to: "LEN P24q-20", grace: 5, stays: true)
      == "Virtual Desktop: the devices that showed it have been gone for 5 s; moved 2 windows to LEN P24q-20 and removed it.", "…while it stays for connected devices: what its grace counted from")
check(Life.words(.switchedOff, grace: 5, stays: true) == "turned off" && Life.words(.main, grace: 5, stays: true) == Life.words(.main, grace: 5), "…the other reasons as they are")
check(Life.removedLine(.main, moved: 0, of: 0, to: "DELL U2723QE", grace: 5)
      == "Virtual Desktop: no device shows it, and it was the main display beside a real screen; removed it.", "the main display's")
check(Life.removedLine(.switchedOff, moved: 1, of: 1, to: "DELL U2723QE", grace: 5) == "Virtual Desktop: turned off; moved 1 window to DELL U2723QE and removed it.",
      "switched off, one window")
check(Life.removedLine(.offConsole, moved: 1, of: 2, to: "Built-in Retina Display", grace: 30)
      == "Virtual Desktop: this session is off the console; moved 1 of 2 windows to Built-in Retina Display (the rest go where macOS puts them) and removed it.",
      "off console, a window not moved")
check(Life.lockedLine(grace: 30) == "Virtual Desktop: kept while this Mac is locked; it goes 30 s after the unlock unless a device shows it.", "kept locked")
check(Life.lockedLine(grace: 5) == "Virtual Desktop: kept while this Mac is locked; it goes 5 s after the unlock unless a device shows it.",
      "kept locked, with Settings' 5 s")
check(Life.waitedLine(.make, waited: 2.1, fullMinute: false) == "Virtual Desktop: waited 2.1 s before making it (3 s since the last change).",
      "a make that waited")
check(Life.waitedLine(.remove(.grace), waited: 12.04, fullMinute: true) == "Virtual Desktop: waited 12.0 s before removing it (10 changes in a minute).",
      "a removal held by the minute")
check(Life.lockedLine(grace: 3).contains("it goes 3 s after the unlock"), "the kept-locked line with a test host's grace")
check(Life.removedLine(.grace, moved: 0, of: 0, to: "x", grace: 4) == "Virtual Desktop: no device has shown it for 4 s; removed it.",
      "the grace's line with a test host's grace")
check(Life.words(.grace, grace: 30) == "no device has shown it for 30 s" && Life.words(.grace, grace: 5) == "no device has shown it for 5 s"
      && Life.words(.switchedOff, grace: 4) == "turned off", "the words, the grace's own")
// The make's line (the coordinator's), from the mode it came up at.
let made = VirtualDesktopSize.Size(widthPt: 1218, heightPt: 800, scale: 2)
check(Life.madeLine(came: made, asked: made, hz: 60, id: 7, ms: 412, device: "iPad mini", space: CGSize(width: 1133, height: 744))
      == "Virtual Desktop 1218×800 pt @2× at 60 Hz id 7: made in 412 ms for iPad mini (its picture: 1133×744 pt).", "the make's line, with the space it is sized to")
check(Life.madeLine(came: made, asked: made, hz: 60, id: 7, ms: 412, device: "iPad mini")
      == "Virtual Desktop 1218×800 pt @2× at 60 Hz id 7: made in 412 ms for iPad mini.", "…a size the person chose: no space")
check(Life.madeLine(came: made, asked: made, hz: 60, id: 7, ms: 412, device: "iPad mini", space: CGSize(width: 1116.6, height: Double.nan))
      == "Virtual Desktop 1218×800 pt @2× at 60 Hz id 7: made in 412 ms for iPad mini.", "…a side that is no number: none said, no trap")
check(Life.madeLine(came: VirtualDesktopSize.Size(widthPt: 1218, heightPt: 800, scale: 1), asked: made, hz: 60, id: 7, ms: 9, device: nil)
      == "Virtual Desktop 1218×800 pt @1× at 60 Hz (asked 1218×800 @2×) id 7: made in 9 ms at 1920×1080: no device's screen known yet.",
      "…the mode it came up at, the one asked too, and no device known")
check(Life.madeLine(came: made, asked: made, hz: 120, id: nil, ms: 0, device: "sillclient", space: CGSize(width: 1133.4, height: 743.6))
      == "Virtual Desktop 1218×800 pt @2× at 120 Hz: said, never made (TEST ONLY, SILL_TEST_VIRTUAL_DESKTOP), for sillclient (its picture: 1133×744 pt).",
      "…a test host's, said and never made")
// A test host's grace (SILL_TEST_VD_GRACE): the same rules, its seconds.
var quick = Life(grace: 3)
check(quick.graceSeconds == 3 && Life(grace: 5).graceSeconds == 5 && Life(grace: 30).graceSeconds == 30,
      "the grace it is given: a test host's, or Settings' 5 or 30 s")
var qs = asked
_ = quick.look(qs, at: 0)
quick.made(.virtualDesktop, at: 0)
qs.exists = true
qs.shown = false
check(quick.look(qs, at: 5) == .keep(until: 8) && quick.look(qs, at: 8) == .remove(.grace), "a 3 s grace: kept 3 s, then removed")
// Settings' wait (HostConfig.virtualDesktopWait; Noah, 2026-11-29: "a choice in Settings of 5 or 30 seconds, with 5 as the
// default"; 30 in Sill.app since 2026-12-26): a device that steps away and back around the 5 seconds, the spacing that now matters more, and the wait
// changed while the Virtual Desktop lingers (it counts from the same last show).
var five = Life(grace: 5)
var fs = asked
check(five.look(fs, at: 0) == .make, "5 s: made when shown")
five.made(.virtualDesktop, at: 0)
fs.exists = true
fs.shown = false
check(five.look(fs, at: 10) == .keep(until: 15), "5 s: stepped away at 10, kept until 15")
fs.shown = true
check(five.look(fs, at: 14.9) == .keep(until: nil), "…back at 14.9, inside its 5 s: kept, nothing made or removed")
fs.shown = false
check(five.look(fs, at: 20) == .keep(until: 25) && five.look(fs, at: 24.9) == .keep(until: 25), "away again at 20: kept until 25")
check(five.look(fs, at: 25) == .remove(.grace), "…removed at 25, 5 s after")
five.removed(at: 25)
fs.exists = false
fs.shown = true
check(five.look(fs, at: 25.5) == .spaced(.make, until: 28), "back half a second after the removal: made again 3 s after it (the spacing)")
check(five.look(fs, at: 28) == .make, "…then")
five.made(.virtualDesktop, at: 28)
fs.exists = true
fs.shown = false
check(five.look(fs, at: 29) == .keep(until: 34), "away a second after the make: 5 s from then")
check(five.look(fs, at: 34) == .remove(.grace), "…gone at 34, the spacing long over")
var shorter = Life(grace: 30)
var shs = asked
_ = shorter.look(shs, at: 0)
shorter.made(.virtualDesktop, at: 0)
shs.exists = true
shs.shown = false
check(shorter.look(shs, at: 10) == .keep(until: 40), "30 s: away at 10, kept until 40")
shorter.graceSeconds = 5
check(shorter.look(shs, at: 12) == .keep(until: 15), "5 s chosen at 12: kept until 15, 5 s from the last show")
check(shorter.look(shs, at: 15) == .remove(.grace), "…removed then")
var past = Life(grace: 30)
var pss = asked
_ = past.look(pss, at: 0)
past.made(.virtualDesktop, at: 0)
pss.exists = true
pss.shown = false
check(past.look(pss, at: 10) == .keep(until: 40), "30 s: away at 10")
past.graceSeconds = 5
check(past.look(pss, at: 20) == .remove(.grace), "5 s chosen 10 s after the last show: removed at the look that takes it")
var longer = Life(grace: 5)
var lgs = asked
_ = longer.look(lgs, at: 0)
longer.made(.virtualDesktop, at: 0)
lgs.exists = true
lgs.shown = false
check(longer.look(lgs, at: 10) == .keep(until: 15), "5 s: away at 10, kept until 15")
longer.graceSeconds = 30
check(longer.look(lgs, at: 14) == .keep(until: 40) && longer.look(lgs, at: 39) == .keep(until: 40), "30 s chosen at 14: kept until 40")
// A device that steps onto it and away every 6 s for two minutes with the 5 s grace: made and removed again and again, never
// sooner than 3 s apart and never more than ten times a minute; shown, it is there unless the spacing holds its make.
do {
    var l = Life(grace: 5)
    var s = asked
    var changes: [Double] = [], spacedLooks = 0, bad = ""
    var t = 0.0
    while t < 120 {
        s.shown = Int(t / 6) % 2 == 0
        switch l.look(s, at: t) {
        case .make: l.made(.virtualDesktop, at: t); s.exists = true; changes.append(t)
        case .remove: l.removed(at: t); s.exists = false; changes.append(t)
        case .spaced: spacedLooks += 1
        case .keep, .idle, .headless, .handBack, .swap, .inPlace: break
        }
        if let last = changes.last, changes.count > 1, last - changes[changes.count - 2] < 3 - 1e-9, bad.isEmpty { bad = "two changes \(last - changes[changes.count - 2]) s apart at \(t)" }
        if changes.count > 10, changes[changes.count - 1] - changes[changes.count - 11] < 60 - 1e-9, bad.isEmpty { bad = "eleven changes in a minute at \(t)" }
        t += 0.25
    }
    check(bad.isEmpty && changes.count >= 15, "on and away every 6 s, 5 s grace: \(changes.count) changes, never 3 s apart or 11 a minute \(bad)")
    check(spacedLooks > 0, "and the spacing held some makes back (\(spacedLooks) looks spaced)")
}
// The TEST ONLY hook: honoured only by a test host with SILL_TEST_DISPLAYS' stops.
let hookOn = Life.testHook(environment: ["SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3"], testHost: true, stops: true, wait: 5)
check(hookOn.on && hookOn.grace == 3 && hookOn.lines == ["Test Virtual Desktop: this host can have it and only says it makes it, never makes one (SILL_TEST_VIRTUAL_DESKTOP); its grace 3 s."],
      "the hook on a test host with stops: on, its grace, one line: \(hookOn.lines)")
let none = Life.testHook(environment: [:], testHost: true, stops: true, wait: 5)
check(!none.on && none.grace == nil && none.lines.isEmpty, "no variable: off, no line (the CLI's output as before)")
let app = Life.testHook(environment: ["SILL_TEST_VIRTUAL_DESKTOP": "1"], testHost: false, stops: true, wait: 5)
check(!app.on && app.grace == nil && app.lines.count == 1 && app.lines[0].contains("ignored: only a --synthetic test host"), "Sill.app, or a host that advertises: ignored, said once")
let noStops = Life.testHook(environment: ["SILL_TEST_VIRTUAL_DESKTOP": "1"], testHost: true, stops: false, wait: 5)
check(!noStops.on && noStops.lines.count == 1 && noStops.lines[0].contains("they need SILL_TEST_DISPLAYS"), "no test stops: ignored, said")
let graceAlone = Life.testHook(environment: ["SILL_TEST_VD_GRACE": "3"], testHost: true, stops: true, wait: 5)
check(!graceAlone.on && graceAlone.grace == nil && graceAlone.lines.count == 1, "the grace alone: ignored, said")
for bad in ["0", "0.5", "121", "nan", "inf", "-3", "x", "3s"] {
    let h = Life.testHook(environment: ["SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": bad], testHost: true, stops: true, wait: 5)
    check(h.on && h.grace == nil && h.lines.count == 2 && h.lines[0] == "SILL_TEST_VD_GRACE=\(bad) ignored: seconds from 1 to 120."
          && h.lines[1].hasSuffix("its grace 5 s."), "a grace of \(bad): ignored, Settings' 5 s kept")
}
for good in ["1", "120", "2.5"] {
    let h = Life.testHook(environment: ["SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": good], testHost: true, stops: true, wait: 5)
    check(h.on && h.grace == Double(good) && h.lines.count == 1, "a grace of \(good) s: taken")
}
check(Life.testHook(environment: ["SILL_TEST_VIRTUAL_DESKTOP": "1"], testHost: true, stops: true, wait: 30).lines.last?.hasSuffix("its grace 30 s.") == true
      && Life.testHook(environment: ["SILL_TEST_VIRTUAL_DESKTOP": "1"], testHost: true, stops: true, wait: 5).lines.last?.hasSuffix("its grace 5 s.") == true,
      "without its own grace, the hook says Settings' (the CLI's --virtual-desktop-wait)")
check(!Life.testHook(environment: ["SILL_TEST_VIRTUAL_DESKTOP": "0"], testHost: true, stops: true, wait: 5).on
      && !Life.testHook(environment: ["SILL_TEST_VIRTUAL_DESKTOP": ""], testHost: true, stops: true, wait: 5).on, "0 or empty: off")

// MARK: VirtualDesktopWords: why this Mac cannot make it now (kind 16's note, Sill for Mac's Settings › Displays)

typealias Words = VirtualDesktopWords
check(Words.name == "Virtual Desktop" && Words.name == DesktopDisplays.virtualDesktopName, "its name, one word for both apps and the stop's")
func note(test: Bool = false, loop: Bool = true, api: String? = nil, sr: Bool = true, failure: String? = nil, held: Bool = false,
          off: Bool = false) -> String? {
    Words.note(testHost: test, appKitLoop: loop, apiProblem: api, screenRecording: sr, failure: failure, guardHolds: held, offConsole: off)
}
check(note() == nil, "everything it needs: no note, it can be made")
check(note(test: true, loop: false, api: "x", sr: false, failure: "y", held: true, off: true) == "Not on a test host.", "a test host first")
check(note(loop: false, api: "x", sr: false, failure: "y", held: true, off: true) == "Start SillHost with --virtual-desktop to use it.",
      "then the CLI without its AppKit loop")
check(note(api: "private class CGVirtualDisplay not found", sr: false, failure: "y", held: true, off: true)
      == "Not available on this version of macOS: private class CGVirtualDisplay not found", "then the private API")
check(note(sr: false, failure: "y", held: true, off: true) == "Needs Screen Recording.", "then Screen Recording")
check(note(failure: "it never came up", held: true, off: true) == "Off for this session: it never came up. Turn it off and on to try again.",
      "then a make that failed this run")
check(note(held: true, off: true) == "Off for now: Sill stopped while making a display, twice in a row.", "then the guard for #380")
check(note(off: true) == "Not while another user is on this Mac’s screen.", "then the console")
// A device's Settings panel (the Mac's group, after Virtual Display).
check(Words.panelFootnote(on: false, mac: "Mac mini", size: (1218, 800), hz: 60)
      == "A desktop of its own for your devices, after Mac mini’s screens. Turning it on shows it.", "the panel, off: what it is, no size")
check(Words.panelFootnote(on: true, mac: "Mac mini", size: (1218, 800), hz: 60)
      == "Tap Desktop to step to it. It goes away once your devices no longer need it. Its size: 1218 × 800 at 60 Hz.", "on: how to reach it, its size and rate")
check(Words.panelFootnote(on: true, mac: "Mac mini", size: nil, hz: 60) == "Tap Desktop to step to it. It goes away once your devices no longer need it.",
      "on with no size said: no size")
check(Words.sizeLine(widthPt: 800, heightPt: 1218, hz: nil) == "Its size: 800 × 1218.", "a size with no rate")
check(Words.startRow == "Start on the Virtual Desktop", "Start on the Virtual Desktop's row (Noah, 2026-12-22)")
check(Words.startFootnote(virtualDesktopOn: true, mac: "Mac mini")
      == "Connecting goes straight to the Virtual Desktop instead of Mac mini’s main screen. If it can’t be made, the main screen shows.", "…its footnote")
check(Words.startFootnote(virtualDesktopOn: false, mac: "Studio")
      == "With Virtual Desktop on, connecting can go straight to it instead of Studio’s main screen.", "…dimmed, what it needs, with the Mac's name")
check(Words.unpaired(mac: "Mac mini") == "Only a device paired with Mac mini can change this.", "unpaired: why the switch is disabled")
// Sill for Mac: Settings › Displays' status, the menu's subtitle, the card.
check(Words.status(widthPt: 1218, heightPt: 800, hz: 60, device: "iPad mini", shown: true, seconds: 5, onlyShown: false) == "Showing on iPad mini: 1218 × 800, 60 Hz",
      "the status while a device shows it, as the plan words it")
check(Words.status(widthPt: 1218, heightPt: 800, hz: 60, device: "iPad mini", shown: false, seconds: 30, onlyShown: true)
      == "1218 × 800, 60 Hz, for iPad mini, until no device has shown it for 30 seconds", "…made and kept, no device showing it, with Remove it when no device shows it")
check(Words.status(widthPt: 1218, heightPt: 800, hz: 60, device: "iPad mini", shown: false, seconds: 30, onlyShown: false)
      == "1218 × 800, 60 Hz, for iPad mini, until its devices have been gone for 30 seconds", "…and as it is by default (Noah, 2026-12-24 and 2026-12-26)")
check(Words.status(widthPt: 1218, heightPt: 800, hz: 60, device: "iPad mini", shown: false, seconds: 5, onlyShown: false)
      == "1218 × 800, 60 Hz, for iPad mini, until its devices have been gone for 5 seconds", "…and with 5 seconds chosen")
check(Words.status(widthPt: 1218, heightPt: 800, hz: 60, device: nil, shown: false, seconds: 5, onlyShown: true)
      == "1218 × 800, 60 Hz, until no device has shown it for 5 seconds", "…with Settings' 5 s: the wait in force")
check(Words.status(widthPt: 1920, heightPt: 1080, hz: 60, device: nil, shown: true, seconds: 30, onlyShown: true) == "Showing: 1920 × 1080, 60 Hz", "…no device known")
check(Words.menuSubtitle(on: false, note: "x", shownOn: "iPad mini", size: (1218, 800), hz: 60) == "A desktop for your devices, after your screens",
      "the menu, off: what it is, whatever else")
check(Words.menuSubtitle(on: true, note: "Needs Screen Recording.", shownOn: nil, size: nil, hz: nil) == "Needs Screen Recording.",
      "…on where it cannot be made: why")
check(Words.menuSubtitle(on: true, note: nil, shownOn: "iPad mini", size: (1218, 800), hz: 60) == "On iPad mini: 1218 × 800, 60 Hz",
      "…shown: on which device, its size and rate")
check(Words.menuSubtitle(on: true, note: nil, shownOn: nil, size: nil, hz: nil) == "Tap Desktop on your device to step to it", "…on, not made")
check(Words.menuSubtitle(on: true, note: nil, shownOn: nil, size: (1218, 800), hz: 60) == "Not shown now: tap Desktop on your device to go back to it",
      "…made, and no device shows it now")
check(Words.cardTitle(widthPt: 1218, heightPt: 800) == "Virtual Desktop · 1218×800", "the card's source row")
check(Words.macSwitch == "Add a desktop for your devices" && Words.macFootnote(seconds: 30, onlyShown: true).contains("and is here only while a device shows it. Windows you leave on it move to your main screen 30 seconds after no device shows it, and go back")
      && Words.pickersFootnote.contains("A new size applies the next time a device steps to the Virtual Desktop.")
      && Words.pickersFootnote.contains("Automatic is your device’s own: 120 Hz with a ProMotion iPhone or iPad, 60 Hz with any other, and the faster when two are connected. Your frame rate limit holds what Sill sends, not the Virtual Desktop, except at 80 fps: there it refreshes at 80 Hz too, so the frames stay even, unless a faster device is connected.")
      && Words.pickersFootnote.hasSuffix("80 fps needs a ProMotion iPhone, 120 fps a ProMotion iPhone or iPad."), "Settings › Displays' switch and footnotes")
check(Words.macFootnote(seconds: 5, onlyShown: false).contains("and stays until that device disconnects. Windows you leave on it move to your main screen 5 seconds after that, and go back")
      && !Words.macFootnote(seconds: 5, onlyShown: false).contains("30") && !Words.macFootnote(seconds: 5, onlyShown: false).contains("only while")
      && Words.macFootnote(seconds: 5, onlyShown: true).contains("5 seconds after no device shows it")
      && Words.macFootnote(seconds: 30, onlyShown: false).contains("stays until that device disconnects. Windows you leave on it move to your main screen 30 seconds after that"),
      "the footnote says the wait in force (30 s by default, 5 chosen) and what it counts from")
check(Words.waitMacPicker(onlyShown: true) == "Keep it after no device shows it" && Words.waitMacPicker(onlyShown: false) == "Keep it after your device disconnects",
      "Settings › Displays' wait, in the form of Stay dark after the last device leaves")
check(Words.onlyShownMacSwitch == "Remove it when no device shows it"
      && Words.onlyShownMacNote == "Off, it stays while your device is connected, so windows on it don’t move to this Mac’s screens when you look at something else.",
      "the switch back to the rule before 2026-12-24, and its note")
check(Words.waitChoice(seconds: 5) == "5 seconds" && Words.waitChoice(seconds: 30) == "30 seconds" && Words.waitChoice(seconds: 1) == "1 second",
      "its two choices, as the dark's")

// 5,000 random sessions: devices showing it and stepping away, the switch flipped (a fifth of them as fast as a device
// can, a fifth with the switch on and a device stepping onto it now and then), locks, user switches, monitors coming and going, macOS or the person making it the main display, the guard and
// the private API; the headless role played by a model of Watch (made 2 s after the last real screen went while a device
// wants the Desktop, locked or not; released 2 s after one works, or at once off console). Judged against the plan's
// sentences, kept by the check's own records (never Life's): never two; made only when shown, on, unlocked, on the
// console, available, the guard clear and a real screen working, and always then once the spacing allows; at most one
// change every 3 s and ten a minute, but off console's; the headless role Watch's alone; gone at once off console; never
// the main display beside a real screen, shown by none, past its 2 s and the spacing; none for nobody past the grace (from
// the unlock, after a lock) and none switched off, but while locked; nothing removed while locked but the main display.
// And #576 and #535's: nothing takes it from under a device that shows it with the switch on (neither role's removal);
// macOS brings a third of the makes up as the main display, and the main place is given back at once there, else after 2
// s, three times in one display's life at most and never after one macOS did not take (a fifth).
// And #357's: in a third of them a dock's monitors come back with its number now and then; it goes at once then, shown or
// not (the one thing that takes it from under a device), but not under a locked screen nor before the spacing.
var tally: [String: Int] = [:]
/// The frozen rule's answer in the new one's words.
func now(_ d: LifeBefore.Decision) -> Life.Decision {
    func why(_ w: LifeBefore.Why) -> Life.Why {
        switch w {
        case .grace: return .grace
        case .switchedOff: return .switchedOff
        case .offConsole: return .offConsole
        case .main: return .main
        case .shares: return .shares
        case .hdr: return .hdr
        }
    }
    switch d {
    case .idle: return .idle
    case .headless: return .headless
    case .keep(let until): return .keep(until: until)
    case .make: return .make
    case .handBack: return .handBack
    case .remove(let w): return .remove(why(w))
    case .swap(let w): return .swap(why(w))
    case .inPlace(let w): return .inPlace(why(w))
    case .spaced(.make, let until): return .spaced(.make, until: until)
    case .spaced(.remove(let w), let until): return .spaced(.remove(why(w)), until: until)
    case .spaced(.swap(let w), let until): return .spaced(.swap(why(w)), until: until)
    case .spaced(.inPlace(let w), let until): return .spaced(.inPlace(why(w)), until: until)
    }
}
func before(_ s: Life.Seen) -> LifeBefore.Seen {
    LifeBefore.Seen(switchOn: s.switchOn, shown: s.shown, locked: s.locked, offConsole: s.offConsole, available: s.available,
                    guardHolds: s.guardHolds, exists: s.exists, isMain: s.isMain, realScreens: s.realScreens, shares: s.shares, remakes: s.remakes,
                    inPlace: s.inPlace)
}
let invariants = ["as before 2026-12-24", "stays while held", "never two", "made only when asked", "made when asked", "spacing", "headless is Watch's", "off console at once",
                  "never main", "none for nobody", "switched off goes", "locked keeps", "removal reasons", "answers",
                  "never from under a device", "given back when due", "given back only when due", "given back at the make", "shared goes", "swapped under a device"]
for session in 0..<5_000 {
    // Settings' two waits, half the sessions each (2026-11-29: 5 s by default), and in a seventh of them the person
    // changing it now and then while the session runs (the coordinator sets it at once).
    var grace = session % 2 == 0 ? 5.0 : 30.0
    let flips = session % 7 == 3
    // Noah, 2026-12-24: a third of them with no device that holds it, a third held by the devices that showed it (and in
    // some the switch flipped now and then), and a third held too with Remove it when no device shows it on. The first and
    // the last run beside the rule as it was (LifeBefore), whose every answer is the same.
    let mode = (session / 3) % 3
    var stays = mode != 2
    let asBefore = mode != 1
    var holding = false                             // a device that showed this display is connected
    var l = Life(grace: grace, stays: stays)
    var old = LifeBefore(grace: grace)
    var s = Life.Seen()
    s.realScreens = Int.random(in: 0...2, using: &rng)
    let churn = session % 5 == 0                    // a device flipping the switch and stepping as fast as it can
    let quiet = session % 5 == 1                    // the switch on, a device stepping on and off it now and then
    let docked = session % 3 == 1                   // a dock's monitors coming back with its number
    var canInPlace = session % 2 == 0               // Color changes in place, until it fails to
    s.switchOn = quiet || Bool.random(using: &rng)
    let showRate = churn ? 1.5 : quiet ? 0.03 : [0.05, 0.2, 0.5].randomElement(using: &rng)!
    let switchRate = churn ? 0.8 : quiet ? 0 : [0.0, 0.02, 0.1].randomElement(using: &rng)!
    let realRate = churn ? 0.05 : quiet ? 0.004 : 0.02
    let lockRate = quiet ? 0.005 : 0.02, consoleRate = quiet ? 0.002 : 0.01, mainRate = quiet ? 0.002 : 0.01
    var wants = Bool.random(using: &rng)            // a device on the Desktop (the headless role's ask)
    var exists = false, role: Life.Role?
    var changes: [Double] = []
    var lastShown: Double?, wasShown = false, lastUnlock: Double?, wasLocked = false, madeAt = 0.0
    var realSince: Double?, realGone: Double?            // set by the first look, as Life's are
    var mainSeen: Double?, given = 0, refused = false     // this display's: since when the main one, the main places given back
    var offSince: Double? = s.switchOn ? nil : 0
    var prevReal = s.realScreens
    var t = 0.0
    let end = quiet ? Double.random(in: 150...400, using: &rng) : Double.random(in: 40...240, using: &rng)
    var bad: [String: String] = [:]
    func v(_ name: String, _ detail: @autoclosure () -> String) { if bad[name] == nil { bad[name] = "t=\(String(format: "%.2f", t)) \(detail())" } }
    func allowed() -> Double {
        var a = -Double.infinity
        if let last = changes.last { a = last + 3 }
        if changes.count >= 10 { a = max(a, changes[changes.count - 10] + 60) }
        return a
    }
    while t < end {
        let dt = Double.random(in: 0.05...0.6, using: &rng)
        t += dt
        func happens(_ rate: Double) -> Bool { Double.random(in: 0..<1, using: &rng) < rate * dt }
        if mode != 0, exists, role == .virtualDesktop, s.shown { holding = true }     // as the last look found it
        if happens(lockRate), !s.offConsole { s.locked.toggle() }
        if happens(consoleRate) { s.offConsole.toggle(); if s.offConsole { s.locked = false } }
        if happens(showRate) { s.shown.toggle() }
        if holding, happens(0.03) { holding = false; s.shown = false }                // its devices disconnect
        if !exists { holding = false }
        s.held = holding
        if mode == 1, flips, happens(0.02) { stays.toggle(); l.stays = stays; tally["the switch flipped", default: 0] += 1 }
        if happens(0.2) { wants.toggle() }
        if s.locked || s.offConsole { s.shown = false }          // locked or off console, only the main display streams
        if happens(switchRate) { s.switchOn.toggle() }
        if happens(realRate) { s.realScreens = Int.random(in: 0...2, using: &rng) }
        if happens(0.004) { s.available.toggle() }
        if happens(0.004) { s.guardHolds.toggle() }
        if flips, happens(0.02) { grace = grace == 5 ? 30 : 5; l.graceSeconds = grace; old.graceSeconds = grace; tally["grace changed", default: 0] += 1 }
        if exists {
            if s.realScreens == 0 { s.isMain = true }
            else if prevReal == 0 { s.isMain = Bool.random(using: &rng) }   // macOS may leave it the main display, or not
            else if happens(mainRate) { s.isMain.toggle() }                 // the person in System Settings › Displays
        } else { s.isMain = false }
        if !exists || s.realScreens == 0 { s.shares = false } else if docked, happens(0.03) { s.shares = true }
        if !exists || s.realScreens == 0 { s.unread = false } else if docked, happens(0.01) { s.unread = true }        // its number was another's for a moment
        if !exists || s.realScreens == 0 { s.remakes = false } else if docked, happens(0.01) { s.remakes = true }      // HDR turned on or off
        s.inPlace = s.remakes && canInPlace
        prevReal = s.realScreens
        // The check's own records, in the plan's words.
        let kept = s.shown || (stays && s.held)
        if kept || wasShown { lastShown = t }
        wasShown = kept
        if wasLocked, !s.locked { lastUnlock = t }
        wasLocked = s.locked
        if s.realScreens > 0 { if realSince == nil { realSince = t }; realGone = nil } else { realSince = nil; if realGone == nil { realGone = t } }
        if s.switchOn { offSince = nil } else if offSince == nil { offSince = t }
        if exists, s.isMain, s.realScreens > 0 { if mainSeen == nil { mainSeen = t } } else { mainSeen = nil }
        let mayGive = given < 3 && !refused
        let onIt = kept && s.switchOn && !s.locked && !s.offConsole           // a device shows it, asks to, or holds it
        let gives = kept && s.switchOn && !s.offConsole                       // (held, the main place goes back locked too)
        if exists, s.realScreens == 0 { role = .headless }
        if exists, role == .headless, s.realScreens > 0, onIt, !s.isMain || !mayGive {
            role = .virtualDesktop
            tally["taken over", default: 0] += 1
        }
        /// The main place given back, as the coordinator does: macOS takes four of five.
        func give() {
            given += 1
            let took = Double.random(in: 0..<1, using: &rng) < 0.8
            l.handedBack(took: took)
            old.handedBack(took: took)
            if took { s.isMain = false } else { refused = true }
            mainSeen = nil
        }
        let canMake = s.shown && s.switchOn && s.available && !s.guardHolds && !s.locked && !s.offConsole && s.realScreens > 0
        let free = allowed()
        s.exists = exists
        let d = l.look(s, at: t)
        if asBefore {
            let was = now(old.look(before(s), at: t))
            if d != was, !s.unread { v("as before 2026-12-24", "\(d), it was \(was): \(s)") }
            if s.held, !s.shown, exists, role == .virtualDesktop { tally["held for nothing", default: 0] += 1 }
        }
        // The answer, against the records.
        if !exists, canMake, t >= free, d != .make { v("made when asked", "\(d) for \(s)") }
        if s.realScreens == 0, d != .idle, d != .headless { v("headless is Watch's", "\(d) with no real screen") }
        let can = s.inPlace && s.available
        let waits = kept && !s.shown && !can                                  // only held: HDR waits until it is shown, but in place
        if waits, exists, role == .virtualDesktop, s.remakes { tally["held, HDR waiting", default: 0] += 1 }
        if exists, role == .virtualDesktop, s.remakes, !waits, s.switchOn, !s.locked, !s.offConsole, !s.isMain {
            switch d {
            case .inPlace(.hdr), .spaced(.inPlace(.hdr), _): if !s.inPlace || !s.available { v("swapped under a device", "in place where it cannot: \(s)") }
            case .swap(.hdr), .spaced(.swap(.hdr), _), .remove(.hdr), .spaced(.remove(.hdr), _): if s.inPlace, s.available { v("swapped under a device", "\(d), though it can in place: \(s)") }
            default: break
            }
            switch d {
            case .inPlace, .spaced(.inPlace, _): break
            case .swap(.hdr), .spaced(.swap(.hdr), _): if !onIt || !canMake { v("swapped under a device", "\(s)") }
            case .remove(.hdr), .spaced(.remove(.hdr), _): if canMake { v("swapped under a device", "\(d) though a device shows it: \(s)") }
            default: v("shared goes", "HDR turned on or off: \(d) for \(s)")
            }
        }
        if exists, role == .virtualDesktop, s.unread, !s.remakes || waits, s.switchOn, !s.locked, !s.offConsole, !s.isMain {
            switch d {
            case .remove(.unread), .spaced(.remove(.unread), _): break
            default: v("shared goes", "no mode read of it: \(d) for \(s)")
            }
        }
        if exists, role == .virtualDesktop, s.shares, !s.unread, !s.remakes || waits, s.switchOn, !s.locked, !s.offConsole, !s.isMain {
            switch d {
            case .remove(.shares), .spaced(.remove(.shares), _): break
            default: v("shared goes", "\(d) for \(s)")
            }
        }
        switch d {
        case .make:
            tally["made", default: 0] += 1
            if exists { v("never two", "a make while one exists") }
            if !canMake { v("made only when asked", "\(s)") }
            if t < free - 1e-9 { v("spacing", "a make at \(t), the next allowed at \(free)") }
            exists = true; role = .virtualDesktop; madeAt = t; holding = mode != 0
            s.isMain = Double.random(in: 0..<1, using: &rng) < 0.33      // as macOS had saved these screens, or not
            given = 0; refused = false; mainSeen = nil
            l.made(.virtualDesktop, at: t)
            old.made(.virtualDesktop, at: t)
            changes.append(t)
            s.exists = true
            if asBefore, l.handsBackAtMake(s) != old.handsBackAtMake(before(s)) { v("as before 2026-12-24", "at the make: \(s)") }
            if l.handsBackAtMake(s) != s.isMain { v("given back at the make", "\(s)") }
            if s.isMain { tally["given back at the make", default: 0] += 1; give() }
        case .handBack:
            tally["given back later", default: 0] += 1
            if !s.shown { tally["given back for a holder", default: 0] += 1 }
            if !exists || role != .virtualDesktop || !gives { v("answers", "given back by \(String(describing: role)): \(s)") }
            if !mayGive || !s.isMain || (realSince.map { t - $0 < 2 - 1e-9 } ?? true) || (mainSeen.map { t - $0 < 2 - 1e-9 } ?? true) {
                v("given back only when due", "\(s), given \(given), refused \(refused), main since \(String(describing: mainSeen))")
            }
            give()
        case .remove(let why):
            tally["removed \(why)", default: 0] += 1
            if why == .grace { tally["removed grace at \(Int(grace)) s", default: 0] += 1 }
            if !exists || role != .virtualDesktop { v("answers", "a removal of \(String(describing: role))") }
            if why != .offConsole, t < free - 1e-9 { v("spacing", "a removal (\(why)) at \(t), the next allowed at \(free)") }
            if s.locked, why != .main { v("locked keeps", "removed (\(why)) while locked") }
            if s.shown, onIt, why != .shares, why != .unread, why != .hdr || canMake { v("never from under a device", "removed (\(why)): \(s)") }
            // Held, it goes for another display's number, and as the main display macOS leaves it, alone: not for HDR, which
            // waits for a device to show it.
            if !s.shown, onIt, why != .shares, why != .unread, why != .main || mayGive { v("stays while held", "removed (\(why)): \(s)") }
            if !s.shown, onIt, why == .main { tally["held, the main place not given back", default: 0] += 1 }
            switch why {
            case .grace:
                if kept || (lastShown.map { t - $0 < grace - 1e-9 } ?? false) || (lastUnlock.map { t - $0 < grace - 1e-9 } ?? false) || t - madeAt < grace - 1e-9 {
                    v("removal reasons", "the grace's removal, last shown \(String(describing: lastShown)), unlocked \(String(describing: lastUnlock))")
                }
            case .switchedOff: if s.switchOn { v("removal reasons", "removed as off while on") }
            case .offConsole: if !s.offConsole { v("removal reasons", "removed as off console while on it") }
            case .hdr: if !s.remakes { v("removal reasons", "made anew for HDR, HDR as it was: \(s)") }
            case .unread: if !s.unread { v("removal reasons", "removed as unread, its mode read: \(s)") }
            case .shares: if !s.shares { v("removal reasons", "removed for its number, its own: \(s)") }
            case .main:
                if !s.isMain || s.realScreens == 0 || (realSince.map { t - $0 < 2 - 1e-9 } ?? true) { v("removal reasons", "removed as main: \(s), real since \(String(describing: realSince))") }
            }
            exists = false; role = nil; s.isMain = false; mainSeen = nil; given = 0; refused = false
            l.removed(at: t)
            old.removed(at: t)
            changes.append(t)
        case .swap(let why):
            tally["swapped", default: 0] += 1
            if why != .hdr || !s.remakes || !exists || role != .virtualDesktop { v("answers", "swapped (\(why)): \(s)") }
            if t < free - 1e-9 { v("spacing", "a swap at \(t), the next allowed at \(free)") }
            if s.locked { v("locked keeps", "swapped while locked") }
            madeAt = t; s.isMain = false; mainSeen = nil; given = 0; refused = false; s.remakes = false
            l.made(.virtualDesktop, at: t)
            l.swapped(at: t)
            old.made(.virtualDesktop, at: t)
            old.swapped(at: t)
            changes += [t, t]
        case .inPlace(let why):
            tally["in place", default: 0] += 1
            if !s.shown, onIt { tally["held, in place", default: 0] += 1 }
            if why != .hdr || !s.remakes || !exists || role != .virtualDesktop { v("answers", "in place (\(why)): \(s)") }
            if t < free - 1e-9 { v("spacing", "in place at \(t), the next allowed at \(free)") }
            if s.locked { v("locked keeps", "changed while locked") }
            if Double.random(in: 0..<1, using: &rng) < 0.2 { canInPlace = false; continue }     // macOS refused: nothing changed, asked again another way
            s.remakes = false
            l.changedInPlace(at: t)
            old.changedInPlace(at: t)
            changes.append(t)
        case .spaced(let c, let until):
            tally[free > (changes.last ?? -Double.infinity) + 3 + 1e-9 ? "spaced by the minute" : "spaced", default: 0] += 1
            if abs(until - free) > 1e-9 || until <= t { v("answers", "spaced \(c) until \(until), allowed \(free)") }
            if case .remove(.offConsole) = c { v("off console at once", "off console waits") }
            if case .remove(.grace) = c, kept { v("stays while held", "its grace over, for the spacing: \(s)") }
        case .keep(let until):
            tally[s.locked ? "kept locked" : "kept", default: 0] += 1
            if kept, !s.shown, !s.locked, until == nil { tally["kept for a holder", default: 0] += 1 }
            if !exists || role != .virtualDesktop { v("answers", "kept \(String(describing: role))") }
            if let until, until <= t { v("answers", "a keep until \(until)") }
        case .headless:
            if !exists || role != .headless { v("answers", "headless for \(String(describing: role)), exists \(exists)") }
            // The model of Watch: released 2 s after a real screen works, at once off console; it asks first whether a
            // device shows it as its Virtual Desktop, which then keeps it (the coordinator's headlessStaysAsVirtualDesktop).
            if l.staysInstead(s) != (exists && role == .headless && s.realScreens > 0 && onIt && s.isMain && mayGive) {
                v("answers", "stays instead: \(l.staysInstead(s)) for \(s)")
            }
            if asBefore, l.staysInstead(s) != old.staysInstead(before(s)) { v("as before 2026-12-24", "stays instead: \(s)") }
            if s.offConsole || (realSince.map { t - $0 >= 2 } ?? false) {
                if l.staysInstead(s) {
                    tally["stayed instead", default: 0] += 1
                    give()
                    continue
                }
                if onIt { v("never from under a device", "released: \(s)") }
                tally["headless released", default: 0] += 1
                exists = false; role = nil; s.isMain = false; mainSeen = nil; given = 0; refused = false
                l.removed(at: t)
                old.removed(at: t)
                changes.append(t)
            }
        case .idle:
            if exists { v("answers", "idle with one") }
            // The model of Watch: made 2 s after the last real screen went, for a device on the Desktop, locked or not.
            if s.realScreens == 0, wants, !s.offConsole, s.available, !s.guardHolds, let gone = realGone, t - gone >= 2 {
                tally["headless made", default: 0] += 1
                exists = true; role = .headless; s.isMain = true; madeAt = t; given = 0; refused = false; mainSeen = nil
                l.made(.headless, at: t)
                old.made(.headless, at: t)
                changes.append(t)
            }
        }
        // After the look (and what it changed): the spacing as it stands now.
        let freeAfter = allowed()
        if exists, s.offConsole { v("off console at once", "still there off console") }
        if exists, s.isMain, s.realScreens > 0, let r = realSince, t - r >= 2, t >= freeAfter, !s.switchOn || !(s.shown || (kept && mayGive)) {
            v("never main", "the main display beside a real screen since \(r), shown by none: \(s)")
        }
        if exists, role == .virtualDesktop, s.isMain, gives, s.realScreens > 0, given < 3, !refused, let r = realSince, let m = mainSeen,
           t - max(r, m) >= 2 {
            v("given back when due", "the main display since \(m), a real screen since \(r), given \(given)")
        }
        if exists, role == .virtualDesktop, !s.locked, !s.offConsole, !s.isMain, t >= freeAfter {
            let from = max(lastShown ?? madeAt, lastUnlock ?? -Double.infinity, madeAt)
            if !kept, t - from >= grace { v("none for nobody", "not shown or held since \(from) (grace \(grace) s)") }
            if let o = offSince, o < t { v("switched off goes", "off since \(o)") }
        }
    }
    for name in invariants { check(bad[name] == nil, "session \(session) (\(churn ? "churn" : quiet ? "quiet" : "calm"), \(Int(grace)) s\(flips ? ", changed" : "")): \(name): \(bad[name] ?? "")") }
}
// Each rule was exercised, so a broken one shows.
// (Each floor is about a third of what a run does: 2026-11-19, three runs, 6,200–6,600 made, 250–300 by the grace, 3,600–3,900
// switched off, 730–800 off console, 800–910 main, 21,000–23,000 spaced, 2,800–3,500 by the minute, 99,000–102,000 kept
// locked, 2,600–2,700 headless made, 2,300–2,400 released, 290–310 taken over.)
for (what, least) in [("made", 2_000), ("removed grace", 80), ("removed switchedOff", 1_200), ("removed offConsole", 200), ("removed main", 250),
                      ("spaced", 7_000), ("spaced by the minute", 800), ("kept locked", 30_000), ("headless made", 800),
                      ("headless released", 700), ("taken over", 90),
                      // The main place (2026-12-21, three runs: 2,100–2,200 given back at the make, 140–150 later, 110–150
                      // kept in place of a release, 750–860 removed as the main display shown by none).
                      ("given back at the make", 700), ("given back later", 45), ("stayed instead", 35),
                      // Both of Settings' waits, and the wait changed while sessions ran (2026-11-29).
                      ("removed grace at 5 s", 60), ("removed grace at 30 s", 30), ("grace changed", 100),
                      // Another display with its number (2026-12-21).
                      ("removed shares", 300),
                      // The devices that hold it (2026-12-24).
                      // Two runs: 29,800–32,500 held for nothing with the switch on, 20,500–22,300 kept for a holder, 54–69
                      // given back for one, 52 gone as macOS did not take that, 790–810 flips.
                      ("held for nothing", 9_000), ("kept for a holder", 6_000), ("given back for a holder", 15),
                      ("held, the main place not given back", 12), ("the switch flipped", 250),
                      // HDR turned on or off (2026-12-23).
                      // Four runs of 2026-12-26: 49-70 removed for it, 51-73 swapped, 66-92 in place, 358-544 waiting, 3-15 held and in place.
                      ("removed hdr", 20), ("swapped", 20), ("in place", 25), ("held, HDR waiting", 60), ("held, in place", 1)] {
    check((tally[what] ?? 0) >= least, "the random sessions did \(what) \(tally[what] ?? 0) times, under \(least)")
}

// MARK: Color changed in place (VirtualDesktopColor), against a display that does what the five measured ways did

typealias Color = VirtualDesktopColor
let duoWide = VDS.Size(widthPt: 1402, heightPt: 850, scale: 2)
let roomy = VDS.Backing(wide: 4096, high: 4096), tight = VDS.Backing(wide: 2804, high: 1700)
check(Color.other(than: duoWide, made: duoWide, backing: roomy) == VDS.Size(widthPt: 1434, heightPt: 882, scale: 2), "the other size: larger where the backing holds it, so no window moves")
check(Color.other(than: duoWide, made: duoWide, backing: tight) == VDS.Size(widthPt: 1370, heightPt: 818, scale: 2), "...else a little smaller")
check(Color.other(than: VDS.Size(widthPt: 1100, heightPt: 560, scale: 2), made: duoWide, backing: .init(wide: 2200, high: 1120)) == nil, "...none under the line macOS keeps at 2x")
check(Color.landsAtOnce(duoWide, made: duoWide) && Color.landsAtOnce(VDS.Size(widthPt: 979, heightPt: 612, scale: 2), made: duoWide), "a size of the made one's shape lands at once")
check(!Color.landsAtOnce(VDS.Size(widthPt: 850, heightPt: 1402, scale: 2), made: duoWide), "upright on a display made lying down: at 1x first, so not in place")
check(Color.landsAtOnce(VDS.Size(widthPt: 589, heightPt: 1189, scale: 2), made: VDS.Size(widthPt: 589, heightPt: 1189, scale: 2)), "upright on one made upright: at once")
check(Color.landsAtOnce(VDS.Size(widthPt: 1920, heightPt: 1080, scale: 1), made: duoWide), "at 1x: at once")
// The said display's own rule, which the probes gave, and Sill's agree.
for w in stride(from: 540, through: 2048, by: 37) {
    for h in stride(from: 540, through: 2048, by: 41) {
        let s = VDS.Size(widthPt: w, heightPt: h, scale: 2)
        for made in [duoWide, VDS.Size(widthPt: 589, heightPt: 1189, scale: 2)] {
            check(Color.landsAtOnce(s, made: made) == (VDS.TestDisplay.keeps(s, knobs: .init()) && !VDS.TestDisplay.oneXFirst(s, made: made)), "\(w)×\(h) on \(made)")
        }
    }
}

/// One change driven as the coordinator does, looking every 20 ms, each applySettings: holding it 0.31 s; `toldAfter`: how long after a landing the
/// apps are told. What it asked for, how it ended, and the machine.
func colored(_ hdr: Bool = true, size: VDS.Size = duoWide, backing: VDS.Backing = roomy, knobs: VDS.TestKnobs = .init(), toldAfter: Double = 0,
             noAt: Int? = nil, astrayAt: Int? = nil) -> (asked: [VDS.Size], end: Color.Action, m: Color) {
    var t = 100.0, d = VDS.TestDisplay(made: size, backing: backing, knobs: knobs)
    var told = Color.TestTold(hdr: !hdr, size: size, knobs: knobs)
    var m = Color(size: size, other: Color.other(than: size, made: size, backing: backing), hdr: hdr, at: t)
    var asked: [VDS.Size] = [], turnedAt: Double?, last = VDS.Size(widthPt: 1000, heightPt: 700, scale: 2)
    func look() -> (VDS.Size?, Bool) {
        let r = asked.count == astrayAt ? last : d.read(at: t)
        told.reads(r)
        if told.told == hdr, turnedAt == nil { turnedAt = t }
        return (r, turnedAt.map { t - $0 >= toldAfter } ?? false)
    }
    var a = m.first
    for _ in 0..<2_000 {
        switch a {
        case .apply(let s):
            asked.append(s)
            let yes = asked.count != noAt && told.apply(hdr: hdr) && d.apply(s, at: t)
            t += yes ? 0.31 : 0.003
            let (r, now) = look()
            a = m.applied(yes, reading: r, told: now, at: t)
        case .wait:
            t += 0.02
            let (r, now) = look()
            a = m.saw(r, told: now, at: t)
        case .done, .swap: return (asked, a, m)
        }
    }
    return (asked, a, m)
}
func isDone(_ a: Color.Action) -> Bool { if case .done = a { return true } else { return false } }
func whyNot(_ a: Color.Action) -> Color.Failure? { if case .swap(let w, _) = a { return w } else { return nil } }
let otherDuo = VDS.Size(widthPt: 1434, heightPt: 882, scale: 2)
let wayB = colored()
check(wayB.asked == [duoWide, otherDuo, duoWide] && isDone(wayB.end), "ways C, D and E: the apps not told of the plain change: another size and back, then done (\(wayB))")
if case .done(let ms) = wayB.end { check(ms > 900 && ms < 1_600, "...in about a second and a quarter (\(ms) ms)") }
check(colored(false).asked == [duoWide, otherDuo, duoWide] && isDone(colored(false).end), "HDR to SDR the same")
var toldK = VDS.TestKnobs(); toldK.colorTold = true
let wayA = colored(knobs: toldK)
check(wayA.asked == [duoWide] && isDone(wayA.end), "way A: told of the plain change: nothing more is done (\(wayA))")
if case .done(let ms) = wayA.end { check(ms < 350, "...in one step (\(ms) ms)") }
check(colored(knobs: toldK, toldAfter: 0.1).asked == [duoWide], "...told a tenth of a second later: still nothing more")
check(colored(knobs: toldK, toldAfter: 0.3).asked.count == 3, "...no longer waited for than that")
var noK = VDS.TestKnobs(); noK.colorRefused = true
let no = colored(knobs: noK)
check(no.asked == [duoWide] && whyNot(no.end) == .refused, "macOS answers NO: nothing changed, and another display's turn (\(no))")
var untoldK = VDS.TestKnobs(); untoldK.colorUntold = true
let neverTold = colored(knobs: untoldK)
check(neverTold.asked == [duoWide, otherDuo, duoWide] && whyNot(neverTold.end) == .notTold, "the apps never told: back at its size, then another display's turn (\(neverTold))")
check(isDone(colored(toldAfter: 0.8).end), "told as late as the measurement read it: done")
check(isDone(colored(toldAfter: 1.3).end) && whyNot(colored(toldAfter: 2.5).end) == .notTold, "told half a second after it is back at its size: done; a second later still not: another display's turn")
check(whyNot(colored(size: duoWide, knobs: noK).end) == .refused, "refused is refused")
check(colored(noAt: 2).asked == [duoWide, otherDuo] && whyNot(colored(noAt: 2).end) == .notTold, "the other size refused: it is at its own still")
check(whyNot(colored(noAt: 3).end) == .astray(otherDuo), "the way back refused: said, with where it is")
let lost = colored(astrayAt: 2)
check(lost.asked == [duoWide, otherDuo, duoWide] && whyNot(lost.end) != .refused, "it went elsewhere: home (\(lost.asked))")
check(whyNot(colored(astrayAt: 3).end) == .astray(VDS.Size(widthPt: 1000, heightPt: 700, scale: 2)), "never home: said, with where it is")
check(whyNot(colored(astrayAt: 1).end) == .astray(VDS.Size(widthPt: 1000, heightPt: 700, scale: 2)), "elsewhere after the plain change: another display's turn")
let smallDuo = VDS.Size(widthPt: 1100, heightPt: 560, scale: 2)
let nowhere = colored(size: smallDuo, backing: .init(wide: 2200, high: 1120))
check(nowhere.asked == [smallDuo] && whyNot(nowhere.end) == .notTold, "no other size to go to: the plain change alone, then another display's turn")
// An app slower than Sill sees the other size too: it stays at least `stay` there.
var dwell = Color(size: duoWide, other: otherDuo, hdr: true, at: 0)
_ = dwell.applied(true, reading: duoWide, told: false, at: 0.3)
check(dwell.saw(duoWide, told: false, at: 0.44) == .wait && dwell.saw(duoWide, told: false, at: 0.46) == .apply(otherDuo), "not told by 0.15 s: the other size")
check(dwell.applied(true, reading: duoWide, told: false, at: 0.77) == .wait && dwell.saw(otherDuo, told: true, at: 0.8) == .wait
      && dwell.saw(otherDuo, told: true, at: 0.94) == .wait && dwell.saw(otherDuo, told: true, at: 0.96) == .apply(duoWide), "told at the other size: 0.15 s there all the same")
check(dwell.applied(true, reading: duoWide, told: true, at: 1.27) == .done(ms: 1270) && dwell.saw(duoWide, told: true, at: 2) == .wait
      && dwell.applied(true, reading: duoWide, told: true, at: 2) == .wait, "back, and told: done, and nothing after")
check(dwell.doneLine(id: 184, ms: 1390, held: true)
      == "Virtual Desktop: Color changed, so it is an HDR display now, in place (id 184) in 1390 ms. The devices kept the last picture meanwhile. "
      + "(1402×850 YES at +300 ms; its apps not told at +460 ms; 1434×882 YES at +770 ms; 1402×850 YES at +1270 ms; told at +1270 ms)", "its line: \(dwell.doneLine(id: 184, ms: 1390, held: true))")
check(wayA.m.doneLine(id: nil, ms: 5, held: false).hasSuffix("(TEST ONLY: said.)") && !wayA.m.doneLine(id: nil, ms: 5, held: false).contains("kept the last picture")
      && colored(false).m.doneLine(id: nil, ms: 5, held: false).contains("it is an SDR display now, in place in 5 ms."), "...a test host's, no picture held, and to SDR")
check(no.m.failedLine(.refused, ms: 3) == "Virtual Desktop: Color could not be changed in place (applySettings: answered NO, after 3 ms): from now on another display takes its place. (1402×850 NO at +3 ms)", "refused: its line")
check(no.m.failedLine(.astray(nil), ms: 3).contains("(the display did not come back to its size, but reads none, after 3 ms)")
      && no.m.failedLine(.astray(otherDuo), ms: 3).contains("but reads 1434×882, after") && no.m.failedLine(.notTold, ms: 3).contains("(it changed, but macOS did not tell the apps that were open, after 3 ms)"), "the others'")
check(VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "color-refused"], on: true).knobs.colorRefused
      && VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "color-untold"], on: true).knobs.colorUntold
      && VDS.testSteps(environment: ["SILL_TEST_VD_STEPS": "color-told"], on: true).knobs.colorTold, "the test host's words for it")
// 3,000 random ones: whatever is refused, late or elsewhere, it ends within the waits, asks for no size but its own and the other, goes nowhere twice,
// is done only at its size and told, and is left at another size only when it says so.
for n in 0..<3_000 {
    var k = VDS.TestKnobs()
    switch Int.random(in: 0..<8, using: &rng) { case 0: k.colorRefused = true; case 1: k.colorUntold = true; case 2: k.colorTold = true; case 3: k.late = true; default: break }
    let size = VDS.Size(widthPt: Int.random(in: 970...1500, using: &rng), heightPt: Int.random(in: 560...900, using: &rng), scale: 2)
    let back = Bool.random(using: &rng) ? roomy : VDS.Backing(wide: size.widthPt * 2, high: size.heightPt * 2)
    let r = colored(Bool.random(using: &rng), size: size, backing: back, knobs: k, toldAfter: Double.random(in: 0...1.4, using: &rng),
                    noAt: Bool.random(using: &rng) ? nil : Int.random(in: 1...4, using: &rng), astrayAt: Int.random(in: 0..<5, using: &rng) == 0 ? Int.random(in: 1...3, using: &rng) : nil)
    let other = Color.other(than: size, made: size, backing: back)
    check(r.asked.count <= 3 && r.asked.first == size && (r.asked.count < 2 || r.asked[1] == other) && (r.asked.count < 3 || r.asked[2] == size), "random \(n): \(r.asked)")
    switch r.end {
    case .done(let ms): check(r.asked.last == size && ms < 5_500, "random \(n): done at \(r)")
    case .swap(.notTold, let ms), .swap(.refused, let ms), .swap(.astray, let ms): check(ms < 7_500, "random \(n): \(r)")
    default: check(false, "random \(n) never ended: \(r)")
    }
    if case .swap(.notTold, _) = r.end { check(r.asked.last == size || r.asked.count == 2, "random \(n): left at another size and not said: \(r)") }
}

// MARK: MainDisplay: the Mac's own screen the main display beside the Virtual Desktop (#576, #535)

typealias MD = MainDisplay
func screenAt(_ id: UInt32, _ x: Double, _ y: Double, _ w: Double, _ h: Double, uuid: String? = nil, screen: Bool = true, builtIn: Bool = false,
              mirrors: Bool = false) -> MD.Place {
    MD.Place(id: id, uuid: uuid ?? "uuid \(id)", frame: CGRect(x: x, y: y, width: w, height: h), screen: screen, builtIn: builtIn, mirrors: mirrors)
}
func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
let sillsNow = screenAt(99, 0, 0, 867, 540, screen: false)
// #576's Mac: its lid closed, an LG at 1920×1080 its one screen, which macOS put right of Sill's display, the main one.
let lgAlone = [screenAt(1, 0, 0, 1920, 1080)]
check(MD.plan(now: [sillsNow, screenAt(1, 867, 0, 1920, 1080)], sills: 99, before: lgAlone)
      == MD.Plan(origins: [1: .zero, 99: at(1920, 0)], main: 1, remember: true),
      "one monitor: the main display again, Sill's to its right, and macOS may keep it")
check(MD.plan(now: [sillsNow, screenAt(1, 867, 0, 1920, 1080)], sills: 99, before: [])?.remember == true
      && MD.plan(now: [sillsNow, screenAt(1, -2560, 300, 2560, 1440)], sills: 99, before: lgAlone)
      == MD.Plan(origins: [1: .zero, 99: at(2560, 0)], main: 1, remember: true),
      "…with nothing known from before (it came back beside Sill's display), or at another size than before: nothing to guess")
// Three screens as saved on Noah's Mac on 2026-11-12, Sill's display the main one among them, and as he has them without it.
let noahs = [screenAt(1, 0, 0, 1512, 982, builtIn: true), screenAt(2, 1512, 0, 2560, 1440), screenAt(3, 4072, 0, 1920, 1080)]
let savedMain = [screenAt(1, -1512, 0, 1512, 982, builtIn: true), screenAt(99, 0, 0, 1920, 1080, screen: false),
                 screenAt(3, 4480, 0, 1920, 1080), screenAt(2, 1920, 0, 2560, 1440)]
check(MD.plan(now: savedMain, sills: 99, before: noahs)
      == MD.Plan(origins: [1: .zero, 2: at(1512, 0), 3: at(4072, 0), 99: at(5992, 0)], main: 1, remember: true),
      "the same three screens as before: each where it was, Sill's right of them all")
let lidShut = [screenAt(2, 0, 0, 2560, 1440), screenAt(3, -1920, 156, 1920, 1080)]
check(MD.plan(now: [sillsNow, screenAt(3, 867, 0, 1920, 1080), screenAt(2, 2787, 0, 2560, 1440)], sills: 99, before: lidShut)
      == MD.Plan(origins: [2: .zero, 3: at(-1920, 156), 99: at(2560, 0)], main: 2, remember: true),
      "a screen left of the main one, lower: there again, Sill's level with the rightmost's top")
check(MD.plan(now: [sillsNow, screenAt(7, 867, 0, 1920, 1080, uuid: "uuid 3"), screenAt(8, 2787, 0, 2560, 1440, uuid: "uuid 2")], sills: 99, before: lidShut)
      == MD.Plan(origins: [8: .zero, 7: at(-1920, 156), 99: at(2560, 0)], main: 8, remember: true),
      "the same screens after a sleep, their IDs new: known by their UUIDs")
let stacked = [screenAt(4, 0, 0, 1920, 1080), screenAt(5, 0, -1080, 1920, 1080)]
check(MD.plan(now: [sillsNow, screenAt(4, 867, 0, 1920, 1080), screenAt(5, 867, -1080, 1920, 1080)], sills: 99, before: stacked)?.origins[99] == at(1920, -1080),
      "two screens one over the other: level with the upper one's top")
// Another set of screens than before the make: moved alike, nothing for macOS to keep.
let came4 = [sillsNow, screenAt(2, 867, 0, 2560, 1440), screenAt(6, 3427, 100, 1920, 1080), screenAt(98, -1457, 0, 1457, 1487, screen: false)]
check(MD.plan(now: came4, sills: 99, before: [screenAt(2, 0, 0, 2560, 1440)])
      == MD.Plan(origins: [2: .zero, 99: at(-867, 0), 6: at(2560, 100), 98: at(-2324, 0)], main: 2, remember: false),
      "a monitor that came since: the screen that was the main one is, everything moved alike, the stage's display too")
check(MD.plan(now: savedMain, sills: 99, before: [screenAt(9, 0, 0, 3440, 1440)])?.main == 1
      && MD.plan(now: [sillsNow, screenAt(2, -2560, 0, 2560, 1440), screenAt(1, 867, 0, 1512, 982, builtIn: true)], sills: 99, before: [])?.main == 1,
      "the main one gone since, or nothing known: the Mac's own screen, the leftmost or not")
check(MD.plan(now: [sillsNow, screenAt(6, 867, 0, 1920, 1080), screenAt(5, -1920, 0, 1920, 1080)], sills: 99, before: [])
      == MD.Plan(origins: [5: .zero, 99: at(1920, 0), 6: at(2787, 0)], main: 5, remember: false), "nothing known, no screen of its own: the leftmost")
check(MD.plan(now: [sillsNow, screenAt(6, 867, 0, 1920, 1080), screenAt(5, 867, -1080, 1920, 1080)], sills: 99, before: [])?.main == 5, "…the uppermost of two")
check(MD.plan(now: savedMain, sills: 99, before: [noahs[0], noahs[1], screenAt(3, 4072, 0, 2560, 1440)])?.remember == false,
      "one of them at another size than before: moved alike")
check(MD.plan(now: savedMain, sills: 99, before: Array(noahs.prefix(2)))?.remember == false
      && MD.plan(now: Array(savedMain.prefix(3)), sills: 99, before: noahs)?.remember == false, "one more, or one fewer: moved alike")
// Twins (two monitors of one model that read alike): by their IDs, never one taken for the other.
let twins = [screenAt(4, 0, 0, 1920, 1080, uuid: "twin"), screenAt(5, 1920, 0, 1920, 1080, uuid: "twin")]
check(MD.plan(now: [sillsNow, screenAt(5, 867, 0, 1920, 1080, uuid: "twin"), screenAt(4, 2787, 0, 1920, 1080, uuid: "twin")], sills: 99, before: twins)
      == MD.Plan(origins: [4: .zero, 5: at(1920, 0), 99: at(3840, 0)], main: 4, remember: true), "twins at their IDs: each where it was")
let twinsBack = MD.plan(now: [sillsNow, screenAt(15, 867, 0, 1920, 1080, uuid: "twin"), screenAt(14, 2787, 0, 1920, 1080, uuid: "twin")], sills: 99, before: twins)
check(twinsBack == MD.Plan(origins: [15: .zero, 99: at(-867, 0), 14: at(1920, 0)], main: 15, remember: false), "…their IDs new: which is which is not known")
// A mirror stays in its set; a closed lid's own screen and macOS's stand-in are no screens to go back to.
check(MD.plan(now: [sillsNow, screenAt(1, 867, 0, 1920, 1080), screenAt(6, 867, 0, 1920, 1080, mirrors: true)], sills: 99, before: lgAlone)
      == MD.Plan(origins: [1: .zero, 99: at(1920, 0)], main: 1, remember: true), "a display that mirrors the monitor is given no origin")
check(MD.plan(now: came4 + [screenAt(7, 3427, 100, 1920, 1080, mirrors: true)], sills: 99, before: [])?.origins.keys.sorted() == [2, 6, 98, 99], "…nor in a move alike")
check(MD.plan(now: [sillsNow, screenAt(1, 867, 0, 1920, 1080), screenAt(10, -1512, 0, 1512, 982, screen: false, builtIn: true)], sills: 99, before: lgAlone)
      == MD.Plan(origins: [1: .zero, 99: at(1920, 0)], main: 1, remember: true), "a closed lid's own screen, still online: not the main one")
check(MD.plan(now: [sillsNow, screenAt(10, -1512, 0, 1512, 982, screen: false, builtIn: true)], sills: 99, before: []) == nil, "no screen that works: nothing to do")
check(MD.plan(now: lgAlone, sills: 99, before: lgAlone) == nil, "Sill's display gone: nothing to do")
// Where they were: read before a make, while one of the Mac's screens is the main display.
check(MD.before(now: noahs, kept: lgAlone) == noahs, "a screen of the Mac's is the main one: as they are now")
check(MD.before(now: savedMain, kept: noahs) == noahs, "Sill's last display read as the main one still (a size macOS did not keep, made again at once): what was known")
check(MD.before(now: [screenAt(10, 0, 0, 1512, 982, screen: false, builtIn: true), screenAt(1, 1512, 0, 1920, 1080)], kept: lgAlone) == lgAlone
      && MD.before(now: [screenAt(1, 0, 0, 0, 0)], kept: lgAlone) == lgAlone && MD.before(now: [], kept: []) == [],
      "…a closed lid's screen, a display with no size yet, or none: the same")
// 3,000 random arrangements: rows of one to four screens, some lower or higher, the main one anywhere, then as macOS has
// them with Sill's display the main one: the Mac's screen the main one again, nothing over anything, Sill's display
// touching a screen, each screen where it was when they are the same ones, else the shape kept.
var mdWrong = 0, mdFirst: [String] = [], mdRemembered = 0
for _ in 0..<3_000 {
    func overlap(_ a: CGRect, _ b: CGRect) -> Bool { let i = a.intersection(b); return !i.isNull && i.width > 0.5 && i.height > 0.5 }
    let sizes = [(1512.0, 982.0), (1920.0, 1080.0), (2560.0, 1440.0), (3440.0, 1440.0)]
    var x = 0.0
    var row: [MD.Place] = []
    for id in 1...UInt32.random(in: 1...4, using: &rng) {
        let (w, h) = sizes.randomElement(using: &rng)!
        row.append(screenAt(id, x, Double(Int.random(in: -400...400, using: &rng)), w, h, builtIn: id == 1 && w == 1512))
        x += w
    }
    let chosen = row.randomElement(using: &rng)!
    let before = row.map { p -> MD.Place in var q = p; q.frame = p.frame.offsetBy(dx: -chosen.frame.minX, dy: -chosen.frame.minY); return q }.shuffled(using: &rng)
    // macOS's: Sill's display somewhere in the row, at the origin; now and then a screen went or came, or their IDs are new.
    let same = Int.random(in: 0..<4, using: &rng) > 0
    let newIDs: UInt32 = Bool.random(using: &rng) ? 0 : 20
    var now = before.shuffled(using: &rng)
    if !same { if now.count > 1, Bool.random(using: &rng) { now.removeLast() } else { now.append(screenAt(8, 0, 0, 1920, 1080)) } }
    now.insert(screenAt(99, 0, 0, 867, 540, screen: false), at: Int.random(in: 0...now.count, using: &rng))
    x = 0
    now = now.map { p -> MD.Place in
        var q = p
        q.frame.origin = at(x, 0); x += p.frame.width
        if p.id != 99 { q.id += newIDs }
        return q
    }
    let o = now.first { $0.id == 99 }!.frame.minX
    now = now.map { p -> MD.Place in var q = p; q.frame.origin.x -= o; return q }
    guard let plan = MD.plan(now: now, sills: 99, before: before) else { mdWrong += 1; continue }
    let placed = now.map { p -> (MD.Place, CGRect) in (p, CGRect(origin: plan.origins[p.id] ?? at(.nan, .nan), size: p.frame.size)) }
    let own = placed.first { $0.0.id == 99 }!.1
    let screens = placed.filter { $0.0.screen }
    var why: String?
    if plan.origins.count != now.count { why = "\(plan.origins.count) origins for \(now.count) displays" }
    if plan.origins[plan.main] != .zero || !screens.contains(where: { $0.0.id == plan.main }) { why = "the main one is no screen at the origin" }
    for (i, a) in placed.enumerated() { for b in placed.dropFirst(i + 1) where overlap(a.1, b.1) { why = "\(a.0.id) over \(b.0.id)" } }
    if !screens.contains(where: { $0.1.insetBy(dx: -1, dy: -1).intersects(own) }) { why = "Sill's display apart from every screen" }
    let theSame = Set(now.filter(\.screen).map(\.uuid)) == Set(before.map(\.uuid))
    if theSame || screens.count == 1 {
        mdRemembered += 1
        if !plan.remember { why = "the same screens, not to be kept" }
        if screens.count > 1, screens.contains(where: { s in before.first { $0.uuid == s.0.uuid }!.frame.origin != s.1.origin }) { why = "a screen moved" }
        if screens.contains(where: { $0.1.maxX > own.minX + 0.5 }) { why = "Sill's display not right of them" }
    } else {
        if plan.remember { why = "a guess to be kept" }
        let d = now[0].frame.minX - placed[0].1.minX
        if placed.contains(where: { abs($0.0.frame.minX - $0.1.minX - d) > 0.5 }) { why = "the shape lost" }
        if let was = before.first(where: { $0.frame.origin == .zero }), let still = now.first(where: { $0.uuid == was.uuid }), still.id != plan.main { why = "another main one" }
    }
    if let why { mdWrong += 1; if mdFirst.count < 3 { mdFirst.append("\(why): \(now) before \(before) → \(plan)") } }
}
check(mdWrong == 0, "3,000 random arrangements, \(mdWrong) wrong: \(mdFirst)")
check(mdRemembered > 1_500, "…of them \(mdRemembered) the same screens as before")
// The lines.
check(MD.line(screen: "LG FULL HD", remember: true, took: true, code: 0)
      == "Virtual Desktop: macOS made it the main display; LG FULL HD is the main display again, where it was.", "the line, the screens where they were")
check(MD.line(screen: "LG FULL HD", remember: false, took: true, code: 0)
      == "Virtual Desktop: macOS made it the main display; LG FULL HD is the main display again, until Sill quits or the Virtual Desktop goes.", "…for this run")
check(MD.line(screen: "LG FULL HD", remember: true, took: false, code: 1001)
      == "Virtual Desktop: macOS made it the main display, and did not take LG FULL HD as the main one again (CoreGraphics error 1001); it stays as it is while a device shows it.",
      "…not taken")
check(MD.line(screen: "LG FULL HD", remember: true, took: false, code: 0).contains("(it answered yes and changed nothing)"), "…not taken, with no error")
// TEST ONLY: macOS's side on a test host.
var tm = MD.TestMac(kept: false)
check(!tm.look(exists: false, screens: 1), "no display yet: not the main one")
tm.made(screens: 1)
check(tm.look(exists: true, screens: 1), "made: the main display, as macOS had saved it")
check(tm.handBack(remember: false) && !tm.look(exists: true, screens: 1), "given back for this run: taken")
_ = tm.look(exists: false, screens: 1)
tm.made(screens: 1)
check(tm.look(exists: true, screens: 1), "…the next make the main one again: macOS kept nothing")
check(tm.handBack(remember: true) && !tm.look(exists: true, screens: 1), "given back to be kept: taken")
_ = tm.look(exists: false, screens: 1)
tm.made(screens: 1)
check(!tm.look(exists: true, screens: 1), "…the next make beside the screen")
check(tm.look(exists: true, screens: 0) && tm.look(exists: true, screens: 1), "no screen: the main one, and still as one comes back beside it")
var tn = MD.TestMac()
tn.made(screens: 1)
_ = tn.handBack(remember: false)
tn.followed()
check(!tn.look(exists: true, screens: 1), "a follow in place makes it the main one for main-follow alone")
var tf = MD.TestMac(atFollow: true)
tf.made(screens: 1)
check(!tf.look(exists: true, screens: 1), "main-follow: made beside the screen")
tf.followed()
check(tf.look(exists: true, screens: 1) && tf.handBack(remember: true) && !tf.look(exists: true, screens: 1), "…the main display at its follow in place, and given back")
tf.followed()
check(!tf.look(exists: true, screens: 1), "…the next follow beside it: macOS kept that")
var tk = MD.TestMac(kept: true)
tk.made(screens: 1)
check(tk.look(exists: true, screens: 1) && !tk.handBack(remember: true) && tk.look(exists: true, screens: 1), "main-kept: macOS takes none")

// MARK: ScreenMirror: the Virtual Desktop on this Mac's screens too (#212)

typealias SM = ScreenMirror
check(SM.wanted(on: true, virtualDesktop: true, darkens: false), "mirrored: wanted with both switches on")
check(!SM.wanted(on: false, virtualDesktop: true, darkens: false) && !SM.wanted(on: true, virtualDesktop: false, darkens: false), "…not with either off")
check(!SM.wanted(on: true, virtualDesktop: true, darkens: true), "…nor while this Mac's screen is darkened: a mirror has nothing of its own to cover")
let lap = SM.Screen(id: 1, mirrors: nil), monitor = SM.Screen(id: 2, mirrors: nil)
var sm = SM()
check(sm.step(wanted: false, screens: [lap], sills: 66) == .none, "off, and never asked: nothing")
check(sm.step(wanted: true, screens: [lap], sills: 0) == .none, "no Virtual Desktop yet: nothing")
check(sm.step(wanted: true, screens: [lap, monitor], sills: 66) == .mirror([1, 2]), "every screen of the Mac's")
check(sm.step(wanted: true, screens: [lap, SM.Screen(id: 66, mirrors: nil)], sills: 66) == .mirror([1]), "never Sill's display itself")
sm.asked()
let onIt = [SM.Screen(id: 1, mirrors: 66), SM.Screen(id: 2, mirrors: 66)]
check(sm.step(wanted: true, screens: onIt, sills: 66) == .none, "all of them on it: nothing more")
check(sm.step(wanted: true, screens: onIt + [SM.Screen(id: 3, mirrors: nil)], sills: 66) == .mirror([3]), "a monitor that comes joins them")
check(sm.step(wanted: true, screens: [SM.Screen(id: 1, mirrors: 2), monitor], sills: 66) == .mirror([1, 2]), "one that mirrors another screen: it too")
check(sm.step(wanted: false, screens: onIt, sills: 66) == .end, "switched off: it ends")
check(sm.step(wanted: true, screens: onIt, sills: 0) == .end, "Sill's display gone: it ends, each screen as it was")
sm.ended()
check(sm.step(wanted: false, screens: [lap], sills: 66) == .none, "…once")
check(SM.holds(onIt, sills: 66) && !SM.holds([lap, monitor], sills: 66) && !SM.holds([lap], sills: 0), "whether a screen shows it")
var insisted = SM()
for _ in 0..<SM.triesMax { insisted.asked() }
check(insisted.step(wanted: true, screens: [lap], sills: 66) == .none, "taken away \(SM.triesMax) times: Sill does not fight it")
check(insisted.step(wanted: false, screens: [lap], sills: 66) == .end, "…and still ends it")
insisted.made()
check(insisted.step(wanted: true, screens: [lap], sills: 66) == .mirror([1]), "another display: asked anew")
var turnedDown = SM()
turnedDown.asked(); turnedDown.refused()
check(turnedDown.step(wanted: true, screens: [lap], sills: 66) == .none, "refused once: not asked again for this display")
check(turnedDown.step(wanted: false, screens: [lap], sills: 66) == .end, "…and what macOS did of it still ended")
let lapFrame = CGRect(x: 0, y: 0, width: 1728, height: 1117)
check(SM.origins(was: [1: lapFrame], sills: 66) == [1: .zero, 66: CGPoint(x: 1728, y: 0)], "it ends: the screen the main one again, Sill's display beside it")
check(SM.origins(was: [1: lapFrame, 2: CGRect(x: 1728, y: -200, width: 2560, height: 1440)], sills: 66)
      == [1: .zero, 2: CGPoint(x: 1728, y: -200), 66: CGPoint(x: 4288, y: -200)], "…two screens where they were, Sill's to the right of both")
check(SM.origins(was: [1: lapFrame], sills: nil) == [1: .zero], "…with Sill's display gone already")
check(SM.origins(was: [2: CGRect(x: 1728, y: 0, width: 2560, height: 1440)], sills: 66).isEmpty, "the main screen gone meanwhile: macOS arranges them")
check(SM.line(screens: 1, took: true, code: 0) == "Virtual Desktop: this Mac's screen shows it too.", "its line")
check(SM.line(screens: 2, took: true, code: 0) == "Virtual Desktop: this Mac's 2 screens show it too.", "…for two")
check(SM.line(screens: 1, took: false, code: 0) == "Virtual Desktop: macOS did not show it on this Mac's screen too (it answered yes and changed nothing); it stays beside them.", "…not taken")
check(SM.line(screens: 1, took: false, code: 1001) == "Virtual Desktop: macOS did not show it on this Mac's screen too (CoreGraphics error 1001); it stays beside them.", "…refused")
check(SM.endedLine(code: 0) == "Virtual Desktop: this Mac's screens show their own desktop again.", "…ended")
check(SM.endedLine(code: 1001) == "Virtual Desktop: this Mac's screens show their own desktop again, as macOS arranges them (CoreGraphics error 1001).", "…ended with an error")
check(Words.mirroredMacSwitch == "Show it on this Mac’s screens too"
      && Words.mirroredMacNote(darkens: false) == "This Mac and your device show one desktop, at your device’s shape, with everything you have open. A screen of another shape has black bars."
      && Words.mirroredMacNote(darkens: true) == "Not while Darken this Mac’s screen is on, in Devices.", "its switch and what it says")

// #576 and #535, replayed: the two issues' Macs, with macOS's side as WindowServer's own log shows it on Noah's Mac
// (MainDisplay.swift's header): one arrangement saved for each set of displays, with each one's size and rate; a set
// never seen arranged by default (the main one stays, the new one to the right) and saved; a set saved whose sizes and
// rates are all on offer arranged as saved; else by default, what was saved kept.
struct Arranger {
    struct Shown: Equatable { var name: String; var size: CGSize; var hz: Int; var origin: CGPoint }
    private(set) var online: [Shown] = []
    private(set) var saved: [Set<String>: [String: Shown]] = [:]
    private(set) var asSaved = 0
    var main: String? { online.first { $0.origin == .zero }?.name }
    /// Takes no new arrangement from an app (the hand-back answered yes, and nothing changed).
    var stubborn = false

    mutating func comes(_ name: String, _ size: CGSize, hz: Int) {
        online.append(Shown(name: name, size: size, hz: hz, origin: CGPoint(x: online.map { $0.origin.x + $0.size.width }.max() ?? 0, y: 0)))
        arrange()
    }
    mutating func goes(_ name: String) {
        online.removeAll { $0.name == name }
        arrange()
    }
    /// An app's configuration (`.permanently` when `remember`): the origins asked for.
    mutating func configured(_ origins: [String: CGPoint], remember: Bool) {
        guard !stubborn else { return }
        for i in online.indices { online[i].origin = origins[online[i].name] ?? online[i].origin }
        if remember { save() }
    }
    private mutating func save() { saved[Set(online.map(\.name))] = Dictionary(uniqueKeysWithValues: online.map { ($0.name, $0) }) }
    private mutating func arrange() {
        guard !online.isEmpty else { return }
        let entry = saved[Set(online.map(\.name))]
        if let entry, online.allSatisfy({ entry[$0.name]!.size == $0.size && entry[$0.name]!.hz == $0.hz }) {
            for i in online.indices { online[i].origin = entry[online[i].name]!.origin }
            asSaved += 1
            return
        }
        if main == nil { let o = online[0].origin; for i in online.indices { online[i].origin.x -= o.x; online[i].origin.y -= o.y } }
        if entry == nil { save() }
    }
}
/// What happens on the Mac and the device, at its second: the monitor goes or comes; the device steps onto the Virtual
/// Desktop at a size (Match the device's, or a fixed one), or away.
enum Act { case monitor(Bool), onto(CGSize), away }
struct Played {
    /// `shown`: a device showed it as it went (neither rule ever takes it from under one).
    var makes: [Double] = [], removals: [(at: Double, why: String, shown: Bool)] = [], given: [Double] = []
    var main: String?, role: Life.Role?, exists = false
    func made(_ a: Double, _ b: Double) -> Int { makes.filter { a <= $0 && $0 < b }.count }
    func removed(_ a: Double, _ b: Double) -> [String] { removals.filter { a <= $0.at && $0.at < b }.map(\.why) }
}
/// One Mac with its lid closed and one monitor, one device connected all along (`device`: its size, a headless display's),
/// every 0.1 s: the rules asked as the coordinator asks them, the headless role by a model of Watch.
func played(_ mac: inout Arranger, monitor: (name: String, size: CGSize, hz: Int), device: CGSize, acts: [(Double, Act)], until end: Double) -> Played {
    var p = Played(), l = Life(grace: 5), s = Life.Seen(), wanted: CGSize?, before: [MD.Place] = []
    var realSince: Double? = 0, gone: Double?, left = acts
    s.switchOn = true
    let ids: [String: UInt32] = [monitor.name: 1, "Sill": 99]
    func places() -> [MD.Place] {
        mac.online.map { MD.Place(id: ids[$0.name]!, uuid: $0.name, frame: CGRect(origin: $0.origin, size: $0.size), screen: $0.name != "Sill") }
    }
    func give(_ t: Double) {
        p.given.append(t)
        guard let plan = MD.plan(now: places(), sills: 99, before: before) else { l.handedBack(took: false); return }
        mac.configured(Dictionary(uniqueKeysWithValues: ids.compactMap { name, id in plan.origins[id].map { (name, $0) } }), remember: plan.remember)
        l.handedBack(took: mac.main != "Sill")
    }
    func went(_ t: Double, _ why: String) {
        mac.goes("Sill"); p.exists = false; l.removed(at: t); p.removals.append((t, why, wanted != nil))
    }
    func look() {
        s.exists = p.exists; s.shown = wanted != nil; s.isMain = p.exists && mac.main == "Sill"
        s.realScreens = mac.online.contains { $0.name == monitor.name } ? 1 : 0
    }
    if !mac.online.contains(where: { $0.name == monitor.name }) { mac.comes(monitor.name, monitor.size, hz: monitor.hz) }
    for tick in 0..<Int(end * 10) {
        let t = Double(tick) / 10
        while let (when, act) = left.first, when <= t {
            left.removeFirst()
            switch act {
            case .monitor(true): mac.comes(monitor.name, monitor.size, hz: monitor.hz); realSince = t; gone = nil
            case .monitor(false): mac.goes(monitor.name); realSince = nil; gone = t
            case .onto(let size): wanted = size
            case .away: wanted = nil
            }
        }
        look()
        switch l.look(s, at: t) {
        case .make:
            before = MD.before(now: places(), kept: before)
            mac.comes("Sill", wanted!, hz: 60); p.exists = true; l.made(.virtualDesktop, at: t); p.makes.append(t)
            look()
            if l.handsBackAtMake(s) { give(t) }
        case .handBack: give(t)
        case .remove(let why): went(t, "\(why)")
        case .headless:
            guard let r = realSince, t - r >= 2 else { break }
            if l.staysInstead(s) { give(t) } else { went(t, "headless") }
        case .idle:
            if let g = gone, t - g >= 2, !p.exists { mac.comes("Sill", device, hz: 60); p.exists = true; l.made(.headless, at: t); p.makes.append(t) }
        case .keep, .spaced, .swap, .inPlace: break
        }
    }
    p.main = mac.main; p.role = l.role
    return p
}
let iPhone11 = CGSize(width: 867, height: 540), iPadPro = CGSize(width: 1346, height: 800), fixedSize = CGSize(width: 1920, height: 1080)
let lgMonitor = (name: "LG FULL HD", size: CGSize(width: 1920, height: 1080), hz: 60)
let benq = (name: "BenQ PD3420Q", size: CGSize(width: 3440, height: 1440), hz: 60)
// #576: the monitor slept off for twenty seconds while the iPhone was connected (Sill's display, the Mac's only one, at
// the iPhone's size), and came back beside it: macOS saved the pair with Sill's as the main one. A minute later the
// iPhone steps onto the Virtual Desktop, for a minute; then away, and back on it.
var mac576 = Arranger()
let p576 = played(&mac576, monitor: lgMonitor, device: iPhone11, acts: [(10, .monitor(false)), (30, .monitor(true)), (60, .onto(iPhone11)), (120, .away), (130, .onto(iPhone11))],
                  until: 160)
check(p576.removed(30, 60) == ["headless"], "#576: the monitor back, no device on the Virtual Desktop: the headless display released (\(p576.removals))")
check(p576.made(60, 120) == 1 && p576.removed(60, 120).isEmpty,
      "#576: made once for the iPhone and never removed while it shows it (made \(p576.made(60, 120)) times, removed for \(p576.removed(60, 120)))")
check(p576.given.filter { $0 < 121 } == [60], "#576: macOS made it the main display (as saved), and the LG is again, at the make (\(p576.given))")
check(p576.removed(120, 130) == ["grace"], "#576: stepped away: gone its 5 s after (\(p576.removals))")
check(p576.made(130, 160) == 1 && p576.given.count == 1 && p576.main == lgMonitor.name && mac576.asSaved > 0,
      "#576: back on it: beside the LG at once, as macOS saved it since; no second hand-back (\(p576.given))")
// #535: the same with an iPad and a BenQ. Its iPhone's size and a fixed one were never the main display: what was saved
// has another size, so macOS arranged them by default (the reporter's comparison tests).
for (name, size, back) in [("the iPad, Match the device", iPadPro, 1), ("the iPhone", iPhone11, 0), ("a fixed size", fixedSize, 0)] {
    var mac535 = Arranger()
    _ = played(&mac535, monitor: benq, device: iPadPro, acts: [(10, .monitor(false)), (30, .monitor(true))], until: 40)
    check(mac535.saved[[benq.name, "Sill"]]?["Sill"]?.origin == .zero, "#535: the pair saved with Sill's display the main one, at the iPad's size")
    let p = played(&mac535, monitor: benq, device: iPadPro, acts: [(5, .onto(size))], until: 65)
    check(p.makes == [5] && p.removals.isEmpty && p.given.count == back && p.main == benq.name,
          "#535: \(name): made once, never removed, the BenQ the main display (made \(p.makes), removed \(p.removals), given back \(p.given))")
}
// macOS takes no hand-back: it stays the main display, and it stays, for as long as the device shows it; then it goes at once.
var macKept = Arranger()
_ = played(&macKept, monitor: lgMonitor, device: iPhone11, acts: [(10, .monitor(false)), (30, .monitor(true))], until: 40)
macKept.stubborn = true
let pKept = played(&macKept, monitor: lgMonitor, device: iPhone11, acts: [(5, .onto(iPhone11)), (65, .away)], until: 80)
check(pKept.makes == [5] && pKept.given == [5] && pKept.removals.map(\.why) == ["main"] && pKept.removals[0].at < 66,
      "a Mac that takes no hand-back: asked once, no loop, gone as the device steps away (\(pKept.makes), \(pKept.given), \(pKept.removals))")
// The monitor sleeps off and comes back while the iPhone shows the Virtual Desktop: the same display all along, whether
// macOS had the pair saved with the monitor as the main one (made beside it) or not (made with the monitor away).
for (name, acts, makes, back) in [("made beside it", [(5, .onto(iPhone11)), (20, .monitor(false)), (40, .monitor(true))], [5.0], [Double]()),
                                  ("made while it was away", [(10, .monitor(false)), (15, .onto(iPhone11)), (40, .monitor(true))], [12], [42])]
    as [(String, [(Double, Act)], [Double], [Double])] {
    var macBack = Arranger()
    let p = played(&macBack, monitor: lgMonitor, device: iPhone11, acts: acts, until: 80)
    check(p.makes == makes && p.removals.isEmpty && p.given == back && p.role == .virtualDesktop && p.main == lgMonitor.name,
          "the monitor went and came back while it was shown, \(name): never removed, the monitor the main display (\(p.makes), \(p.removals), \(p.given), \(String(describing: p.main)))")
}
// 400 random runs of the same: steps on and off at three sizes, the monitor going and coming. It is never removed while a
// device shows it, and once all keeps still nothing more is made or removed, with the monitor the main display.
var loops = 0, loopFirst: [String] = [], loopGiven = 0
for _ in 0..<400 {
    var mac = Arranger(), acts: [(Double, Act)] = [], t = 5.0, monitorOn = true
    while t < 280 {
        let r = Int.random(in: 0..<10, using: &rng)
        if r < 3 { monitorOn.toggle(); acts.append((t, .monitor(monitorOn))) }
        else if r < 5 { acts.append((t, .away)) }
        else { acts.append((t, .onto([iPhone11, iPadPro, fixedSize].randomElement(using: &rng)!))) }
        t += Double(Int.random(in: 1...400, using: &rng)) / 10
    }
    if !monitorOn { acts.append((285, .monitor(true))) }
    acts.append((290, .onto(iPhone11)))
    let p = played(&mac, monitor: lgMonitor, device: iPhone11, acts: acts, until: 390)
    loopGiven += p.given.count
    // From a minute after the last act (the spacing's minute over) to the end.
    let quiet = p.made(355, 390) + p.removed(355, 390).count
    if quiet > 0 || p.main != lgMonitor.name || p.role != .virtualDesktop || p.removals.contains(where: \.shown) {
        loops += 1
        if loopFirst.count < 2 { loopFirst.append("\(acts) → \(p)") }
    }
}
check(loops == 0, "400 random runs with a monitor that comes and goes: \(loops) where it loops or goes while shown: \(loopFirst)")
check(loopGiven > 100, "…the main place given back in them \(loopGiven) times")

// MARK: DesktopWindowLedger: windows off the Virtual Desktop and back (plan §7)

typealias DWL = DesktopWindowLedger
func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
let vdArea = r(1512, 25, 1376, 1007)               // the Virtual Desktop right of a 1512-point main display, under its menu bar
let mainArea = r(0, 38, 1512, 944)                 // the main display's visible area (a notched MacBook's menu bar)
check(DWL.place(r(1600.3, 100.7, 800, 600), from: vdArea, to: vdArea) == r(1600.3, 100.7, 800, 600), "the same area: as it was, exactly")
check(DWL.place(r(1512, 25, 800, 600), from: vdArea, to: mainArea) == r(0, 38, 800, 600), "top-left stays top-left")
check(DWL.place(r(2088, 432, 800, 600), from: vdArea, to: mainArea) == r(712, 382, 800, 600), "flush right and bottom stay so")
check(DWL.place(r(1800, 228.5, 800, 600), from: vdArea, to: mainArea) == r(356, 210, 800, 600),
      "the middle stays the middle (\(DWL.place(r(1800, 228.5, 800, 600), from: vdArea, to: mainArea)))")
check(DWL.place(r(1700, 100, 1600, 1000), from: vdArea, to: mainArea) == r(0, 38, 1600, 1000), "larger than the area: its size kept, its corner at the area's")
check(DWL.place(r(1400, -50, 800, 600), from: vdArea, to: mainArea) == r(0, 38, 800, 600), "partly off the area: held at its edge")
check(DWL.place(r(2700, 1200, 800, 600), from: vdArea, to: mainArea) == r(712, 382, 800, 600), "past the far edges: held at them")
check(DWL.place(r(1600.4, 100.6, 800, 600), from: vdArea, to: mainArea) == r(109, 102, 800, 600), "whole points (\(DWL.place(r(1600.4, 100.6, 800, 600), from: vdArea, to: mainArea)))")
check(DWL.place(r(1600, 100, 1376, 1007), from: vdArea, to: mainArea) == r(0, 38, 1376, 1007), "exactly the area's size: at its corner")
let mainD = r(0, 0, 1512, 982), vdD = r(1512, 0, 1376, 1032), both = [mainD, vdD]
check(DWL.isOn(r(1600, 100, 800, 600), vdD, among: both) && !DWL.isOn(r(1600, 100, 800, 600), mainD, among: both), "wholly on it")
check(!DWL.isOn(r(100, 100, 800, 600), vdD, among: both), "on the main display")
check(DWL.isOn(r(1400, 100, 800, 600), vdD, among: both) && !DWL.isOn(r(1000, 100, 800, 600), vdD, among: both), "mostly on one: that one")
check(DWL.isOn(r(1112, 100, 800, 600), vdD, among: both) && DWL.isOn(r(1112, 100, 800, 600), mainD, among: both), "half and half: on both")
check(!DWL.isOn(r(5000, 5000, 100, 100), vdD, among: both) && !DWL.isOn(r(5000, 5000, 100, 100), vdD, among: [vdD]), "on no display: on none")
// Back: where Sill put it, within 2 points, or the person's.
let entry = DWL.Entry(was: r(1600, 100, 800, 600), area: vdArea, put: r(88, 113, 800, 600))
check(DWL.back(entry, current: nil, fullScreen: false, area: vdArea) == .gone, "closed: forgotten")
check(DWL.back(entry, current: r(88, 113, 800, 600), fullScreen: true, area: vdArea) == .fullScreen, "in full screen now: left")
check(DWL.back(entry, current: r(90, 111, 802, 598), fullScreen: false, area: vdArea) == .put(r(1600, 100, 800, 600)),
      "within 2 points of where Sill put it: back to its place, exactly")
check(DWL.back(entry, current: r(88, 113, 803, 600), fullScreen: false, area: vdArea) == .resized, "3 points wider: resized on the Mac")
check(DWL.back(entry, current: r(88, 113, 800, 597), fullScreen: false, area: vdArea) == .resized, "3 points shorter: resized")
check(DWL.back(entry, current: r(91, 113, 800, 600), fullScreen: false, area: vdArea) == .moved, "3 points along: moved on the Mac")
check(DWL.back(entry, current: r(88, 110, 800, 600), fullScreen: false, area: vdArea) == .moved, "3 points up: moved")
check(DWL.back(entry, current: r(300, 300, 900, 700), fullScreen: false, area: vdArea) == .resized, "moved and resized: resized")
let upArea = r(1512, 25, 1032, 1351)               // the Virtual Desktop made again turned
check(DWL.back(entry, current: r(88, 113, 800, 600), fullScreen: false, area: upArea) == .put(r(1547, 163, 800, 600)),
      "scaled into the area it has now (\(DWL.back(entry, current: r(88, 113, 800, 600), fullScreen: false, area: upArea)))")

// The moves over a stand-in Mac: what Accessibility would read and write.
struct StandIn: DesktopWindowLedger.Access {
    struct Win {
        var own: CGRect?                // its frame out of full screen; nil: closed
        var fullScreen = false
        var screen = r(1512, 0, 1376, 1032)   // its full-screen frame
        var listed = true               // the window server lists it
        var answers = true              // its app answers Accessibility
        var leaves = true               // it leaves full screen when asked
        var refuses = false             // it refuses to be moved
        var goes = true                 // it goes into full screen when asked
        var snap: CGFloat = 0           // the app moves itself this far right of where it was put (keeping itself on screen)
    }
    var wins: [Int: Win] = [:]
    var log: [String] = []
    mutating func frame(_ w: Int) -> CGRect? {
        log.append("frame \(w)")
        guard let x = wins[w], x.answers, let own = x.own else { return nil }
        return x.fullScreen ? x.screen : own
    }
    mutating func isFullScreen(_ w: Int) -> Bool { wins[w]?.fullScreen ?? false }
    mutating func isListed(_ w: Int) -> Bool { (wins[w]?.listed ?? false) && wins[w]?.own != nil }
    mutating func visibleArea(around r: CGRect) -> CGRect? { nil }
    mutating func setPosition(_ w: Int, _ p: CGPoint) -> WindowRestore.Write { .done }
    mutating func setSize(_ w: Int, _ s: CGSize) -> WindowRestore.Write { .done }
    mutating func put(_ w: Int, at frame: CGRect) -> Bool {
        log.append("put \(w)")
        guard var x = wins[w], x.own != nil, x.answers, !x.refuses, !x.fullScreen else { return false }
        x.own = frame.offsetBy(dx: x.snap, dy: 0)
        wins[w] = x
        return true
    }
    func name(_ w: Int) -> String { "window \(w)" }
    mutating func leaveFullScreen(_ w: Int) -> Bool {
        log.append("leave \(w)")
        guard var x = wins[w], x.leaves else { return false }
        x.fullScreen = false
        wins[w] = x
        return true
    }
    mutating func goFullScreen(_ w: Int) -> Bool {
        log.append("full \(w)")
        guard var x = wins[w], x.own != nil, x.goes else { return false }
        x.fullScreen = true
        wins[w] = x
        return true
    }
}
var mac = StandIn()
mac.wins[1] = StandIn.Win(own: r(1600, 100, 800, 600))
mac.wins[2] = StandIn.Win(own: r(1700, 200, 600, 400), fullScreen: true)
mac.wins[3] = StandIn.Win(own: r(1700, 200, 600, 400), fullScreen: true, leaves: false)
mac.wins[4] = StandIn.Win(own: r(2088, 432, 800, 600), snap: 5)
mac.wins[5] = StandIn.Win(own: r(1600, 300, 500, 500), refuses: true)
mac.wins[6] = StandIn.Win(own: nil, listed: false)
var book = DWL.Book<Int>()
let out = DWL.moveAllOut((1...6).map { (id: CGWindowID($0), w: $0) }, area: vdArea, mainArea: mainArea, on: &mac, into: &book)
check(out.moved == 3 && out.of == 6, "out: three moved of six (\(out))")
check(book.count == 3 && Set(book.items.keys) == [1, 2, 4], "the book keeps the three moved")
check(book.items[1]?.entry == DWL.Entry(was: r(1600, 100, 800, 600), area: vdArea, put: r(109, 101, 800, 600)), "a window out: what it was and where it went")
check(mac.wins[2]?.own == r(221, 195, 600, 400), "out of full screen, then moved by its own frame (\(String(describing: mac.wins[2]?.own)))")
check(mac.log.firstIndex(of: "leave 2") ?? 99 < mac.log.firstIndex(of: "frame 2") ?? -1, "full screen left before its frame is read")
check(book.items[2]?.entry.was == r(1700, 200, 600, 400), "its own frame kept, not the full screen's")
check(mac.wins[3]?.fullScreen == true && mac.wins[3]?.own == r(1700, 200, 600, 400), "one that will not leave full screen: left to macOS")
check(book.items[4]?.entry.put == r(717, 382, 800, 600) && mac.wins[4]?.own == r(717, 382, 800, 600), "where the app took it, read back")
check(mac.wins[5]?.own == r(1600, 300, 500, 500), "one that refuses: left")
// Window 1 left alone, window 2 moved on the Mac, window 4 where its app keeps it, a window closed, one not answering.
mac.wins[2]?.own = r(400, 400, 600, 400)
var later = book
mac.wins[7] = StandIn.Win(own: r(10, 10, 300, 300))
later.movedOut(7, handle: 7, entry: DWL.Entry(was: r(1600, 500, 300, 300), area: vdArea, put: r(10, 10, 300, 300)))
mac.wins[7]?.own = nil
mac.wins[7]?.listed = false
mac.wins[8] = StandIn.Win(own: r(20, 20, 300, 300), answers: false)
later.movedOut(8, handle: 8, entry: DWL.Entry(was: r(1600, 600, 300, 300), area: vdArea, put: r(20, 20, 300, 300)))
mac.wins[9] = StandIn.Win(own: r(30, 30, 300, 300), refuses: true)
later.movedOut(9, handle: 9, entry: DWL.Entry(was: r(1600, 700, 300, 300), area: vdArea, put: r(30, 30, 300, 300)))
let came = DWL.bringBack(&later, area: vdArea, on: &mac)
check(came == DWL.BackCount(of: 6, back: 2, moved: 1, resized: 0, closed: 1, fullScreen: 0, failed: 2), "back: two of six (\(came))")
check(mac.wins[9]?.own == r(30, 30, 300, 300), "one whose app refuses the move back: left")
check(mac.wins[1]?.own == r(1600, 100, 800, 600), "window 1 at its place on the Virtual Desktop, as it was")
check(mac.wins[4]?.own == r(2093, 432, 800, 600), "window 4 back (its app's 5 points with it)")
check(mac.wins[2]?.own == r(400, 400, 600, 400), "window 2, moved on the Mac, stays")
check(later.isEmpty, "the book emptied")
check(DWL.backLine(came) == "Virtual Desktop: 2 of 6 windows back in their places (1 was moved on the Mac, 1 was closed, 2 could not be moved).",
      "the line (\(DWL.backLine(came) ?? "nil"))")
check(DWL.backLine(DWL.BackCount(of: 3, back: 2, moved: 1)) == "Virtual Desktop: 2 of 3 windows back in their places (1 was moved on the Mac).",
      "the plan's line")
check(DWL.backLine(DWL.BackCount(of: 3, back: 3)) == "Virtual Desktop: 3 windows back in their places." &&
      DWL.backLine(DWL.BackCount(of: 1, back: 1)) == "Virtual Desktop: 1 window back in its place.", "all back")
check(DWL.backLine(DWL.BackCount(of: 4, back: 0, moved: 1, resized: 2, fullScreen: 1))
      == "Virtual Desktop: 0 of 4 windows back in their places (3 were moved or resized on the Mac, 1 is in full screen).", "none back")
check(DWL.backLine(DWL.BackCount(of: 1, resized: 1)) == "Virtual Desktop: 0 of 1 windows back in their places (1 was resized on the Mac)." &&
      DWL.backLine(DWL.BackCount()) == nil, "resized; nothing kept: no line")
var full = StandIn()
full.wins[1] = StandIn.Win(own: r(1600, 100, 800, 600))
var fullBook = DWL.Book<Int>()
_ = DWL.moveOut(1, 1, area: vdArea, mainArea: mainArea, on: &full, into: &fullBook)
full.wins[1]?.fullScreen = true
check(DWL.bringBack(&fullBook, area: vdArea, on: &full) == DWL.BackCount(of: 1, fullScreen: 1), "in full screen on the Mac now: left")

// Noah's log of 2026-12-25: a game in full screen on the Virtual Desktop (window 5, showing: 3 and 4 are on the desktop it
// covers) and his iPhone gone 5 s, so the Virtual Desktop went; back a minute later. It was put back as an ordinary
// window; it goes back into full screen, last, so the others are in their places before its Space covers them.
var game = StandIn()
game.wins[2] = StandIn.Win(own: r(1600, 300, 700, 500), fullScreen: true)
game.wins[3] = StandIn.Win(own: r(1600, 100, 800, 600))
game.wins[4] = StandIn.Win(own: r(1700, 200, 600, 400))
var gameBook = DWL.Book<Int>()
let gameOut = DWL.moveAllOut([2, 3, 4].map { (id: CGWindowID($0), w: $0) }, area: vdArea, mainArea: mainArea, on: &game, into: &gameBook)
check(gameOut.moved == 3 && game.wins[2]?.fullScreen == false && gameBook.items[2]?.entry.fullScreen == true
      && gameBook.items[3]?.entry.fullScreen == false, "a game in full screen: out of it as the Virtual Desktop goes, and that kept")
var book1 = gameBook, book2 = gameBook, book3 = gameBook, book4 = gameBook
var game2 = game, game3 = game, game4 = game
game.log = []
let gameBack = DWL.bringBack(&book1, area: vdArea, on: &game)
check(gameBack == DWL.BackCount(of: 3, back: 3, again: 1) && game.wins[2]?.fullScreen == true && game.wins[2]?.own == r(1600, 300, 700, 500),
      "back: in its place and in full screen again (\(gameBack))")
check(game.wins[3]?.fullScreen == false && game.wins[4]?.fullScreen == false, "back: the others ordinary windows, as they were")
check(game.log.filter { $0.hasPrefix("put") || $0.hasPrefix("full") } == ["put 3", "put 4", "put 2", "full 2"],
      "back: the one in full screen last, moved first and then asked (\(game.log))")
check(DWL.backLine(gameBack) == "Virtual Desktop: 3 windows back in their places, 1 in full screen again.", "the line (\(DWL.backLine(gameBack) ?? "nil"))")
check(DWL.backLine(DWL.BackCount(of: 3, back: 2, moved: 1, again: 1))
      == "Virtual Desktop: 2 of 3 windows back in their places, 1 in full screen again (1 was moved on the Mac).", "the line with one moved")
// Moved on the Mac meanwhile: the person's, not put into full screen. One that says no to it: an ordinary window in its place.
game2.wins[2]?.own = r(400, 400, 700, 500)
check(DWL.bringBack(&book2, area: vdArea, on: &game2) == DWL.BackCount(of: 3, back: 2, moved: 1) && game2.wins[2]?.fullScreen == false,
      "moved on the Mac meanwhile: left, and not in full screen")
game3.wins[2]?.goes = false
check(DWL.bringBack(&book3, area: vdArea, on: &game3) == DWL.BackCount(of: 3, back: 3) && game3.wins[2]?.own == r(1600, 300, 700, 500),
      "one that says no to full screen: in its place all the same, and not said to be in it")
game4.wins[2]?.refuses = true
check(DWL.bringBack(&book4, area: vdArea, on: &game4) == DWL.BackCount(of: 3, back: 2, failed: 1) && game4.wins[2]?.fullScreen == false,
      "one that does not go back: not put into full screen on the Mac's own screen")
// Taken out of full screen before the moves, so the desktop it covers can be read (`full`): kept all the same.
var early = StandIn()
early.wins[2] = StandIn.Win(own: r(1600, 300, 700, 500))
early.wins[3] = StandIn.Win(own: r(1600, 100, 800, 600))
var earlyBook = DWL.Book<Int>()
_ = DWL.moveAllOut([2, 3].map { (id: CGWindowID($0), w: $0) }, area: vdArea, mainArea: mainArea, on: &early, into: &earlyBook, full: [2])
check(earlyBook.items[2]?.entry.fullScreen == true && earlyBook.items[3]?.entry.fullScreen == false, "out of full screen before the moves: that kept, of it alone")

// 2,000 random windows out and back: out, inside the main display's area when it fits, its size kept, in whole points,
// flush edges kept flush; back to the same area, exactly where it was (Noah: "the display, size and position they were
// in"); back to a new area, inside it when it fits, its size kept; moved or resized on the Mac, left.
for run in 0..<2_000 {
    func area() -> CGRect {
        r(CGFloat(Int.random(in: -3000...3000, using: &rng)), CGFloat(Int.random(in: -1500...1500, using: &rng)),
          CGFloat(Int.random(in: 800...4096, using: &rng)), CGFloat(Int.random(in: 600...2400, using: &rng)))
    }
    let a = area(), m = area(), b = area()
    let w = CGFloat(Int.random(in: 200...2600, using: &rng)), h = CGFloat(Int.random(in: 150...1800, using: &rng))
    var x = a.minX + CGFloat.random(in: -100...max(-100, a.width + 100 - w), using: &rng)
    if run % 7 == 0 { x = a.maxX - w }                                     // flush right
    if run % 11 == 0 { x = a.minX }                                        // flush left
    let wasFrame = r(x.rounded(), (a.minY + CGFloat.random(in: 0...max(0, a.height - h), using: &rng)).rounded(), w, h)
    var m2 = StandIn()
    m2.wins[1] = StandIn.Win(own: wasFrame, snap: run % 13 == 0 ? 3 : 0)
    var b2 = DWL.Book<Int>()
    guard case .moved(let took) = DWL.moveOut(1, 1, area: a, mainArea: m, on: &m2, into: &b2) else { check(false, "random \(run): not moved"); continue }
    let put = m2.wins[1]!.own!.offsetBy(dx: -(m2.wins[1]!.snap), dy: 0)
    var ok = put.size == wasFrame.size && put.minX == put.minX.rounded() && put.minY == put.minY.rounded() && took == m2.wins[1]!.own!
    if w <= m.width { ok = ok && put.minX >= m.minX && put.maxX <= m.maxX } else { ok = ok && put.minX == m.minX }
    if h <= m.height { ok = ok && put.minY >= m.minY && put.maxY <= m.maxY } else { ok = ok && put.minY == m.minY }
    if w < a.width, w < m.width, wasFrame.maxX == a.maxX { ok = ok && put.maxX == m.maxX }
    if wasFrame.minX <= a.minX { ok = ok && put.minX == m.minX }
    check(ok, "random \(run): out \(wasFrame) in \(a) to \(put) in \(m)")
    var again = b2
    let same = DWL.bringBack(&again, area: a, on: &m2)
    check(same.back == 1 && m2.wins[1]!.own! == wasFrame.offsetBy(dx: m2.wins[1]!.snap, dy: 0), "random \(run): back to \(wasFrame), at \(m2.wins[1]!.own!)")
    m2.wins[1]!.own = took
    var turned = b2
    _ = DWL.bringBack(&turned, area: b, on: &m2)
    let at = m2.wins[1]!.own!.offsetBy(dx: -(m2.wins[1]!.snap), dy: 0)
    var inB = at.size == wasFrame.size
    if w <= b.width { inB = inB && at.minX >= b.minX && at.maxX <= b.maxX }
    if h <= b.height { inB = inB && at.minY >= b.minY && at.maxY <= b.maxY }
    check(inB, "random \(run): back into a new area \(b): \(at)")
    m2.wins[1]!.own = took.offsetBy(dx: CGFloat(Int.random(in: 3...50, using: &rng)), dy: 0)
    var moved = b2
    check(DWL.bringBack(&moved, area: a, on: &m2) == DWL.BackCount(of: 1, moved: 1), "random \(run): moved on the Mac: left")
}

print("virtual-desktop: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
