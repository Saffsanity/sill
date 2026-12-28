import Foundation
import CoreGraphics
// DuoPane (iOSClient/DuoPane.swift): the iPhone Duo open flat and held upright, after what Noah's Duo showed on
// 2026-12-22 (docs/steps/2026-12-22-duo-layout-state.md). The pane's shape beside a Mac whose Virtual Desktop follows it,
// the flat pad's travel, and the software keyboard's glass while UIKit reports the laptop pose's page. Compiled with
// DuoPosture and PhonePortraitLayout as they are.
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func size(_ w: CGFloat, _ h: CGFloat) -> CGSize { CGSize(width: w, height: h) }
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
func near(_ a: CGFloat, _ b: CGFloat, _ by: CGFloat = 0.01) -> Bool { abs(a - b) <= by }

let upright = size(669, 951)
let laptopFold = rect(0, 455.5, 669, 40)
let flat = FoldInfo.known(nil), bent = FoldInfo.known(laptopFold)
/// PortraitMetrics.regular's controls but the trackpad: 12 + 78 + 10 + 48 + 10 + 22; its rows over the trackpad, 148.
let controls: CGFloat = 180, rows: CGFloat = 148

// MARK: - Who gives the picture its shape

typealias Streaming = DuoPane.Streaming
check(!DuoPane.macFitsPicture(.nothing), "nothing streams: no")
check(!DuoPane.macFitsPicture(.window(scaled: false, onVirtualDisplay: false)), "a window as it is on the Mac: its own shape")
check(DuoPane.macFitsPicture(.window(scaled: true, onVirtualDisplay: false)) && DuoPane.macFitsPicture(.window(scaled: false, onVirtualDisplay: true))
      && DuoPane.macFitsPicture(.window(scaled: true, onVirtualDisplay: true)), "Aa set, or on Sill's display: the pane's")
check(!DuoPane.macFitsPicture(.desktop(virtual: false, matchesDevice: nil)) && !DuoPane.macFitsPicture(.desktop(virtual: false, matchesDevice: true)),
      "a screen of the Mac's: its own shape, whatever is said of the Virtual Desktop")
check(DuoPane.macFitsPicture(.desktop(virtual: true, matchesDevice: true)), "the Virtual Desktop at this device's size: the pane's")
check(DuoPane.macFitsPicture(.desktop(virtual: true, matchesDevice: nil)), "…and from a Mac that does not say (before 0.7.1): the default, the same")
check(!DuoPane.macFitsPicture(.desktop(virtual: true, matchesDevice: false)), "a size the person chose on the Mac: its own shape")

// MARK: - The pane beside a Mac that follows it

/// What the device shows, and the space the picture then has.
enum Shown: CaseIterable { case flatUpright, laptop, fullUpright, flatSide, bookSide, fullSide, coverUpright, coverSide, coverFull }
/// The pane open flat upright for a picture of `video`, the Mac fitting it or not.
func pane(_ video: CGSize, _ fits: Bool) -> CGFloat {
    DuoPosture.portraitSplit(upright, flat, aspect: DuoPosture.paneAspect(video: video, fitsWindowToPane: fits), controls: controls).picture
}
func space(_ shown: Shown, video: CGSize, fits: Bool) -> CGSize {
    switch shown {
    case .flatUpright: return size(653, pane(video, fits) - 16)
    case .laptop: return size(653, DuoPosture.portraitSplit(upright, bent, aspect: 1.6, controls: controls).picture - 16)
    case .fullUpright: return upright
    case .flatSide, .bookSide: return size(935, 567)
    case .fullSide: return size(951, 669)
    case .coverUpright: return size(368, 230)
    case .coverSide: return size(678, 388)
    case .coverFull: return size(466, 603.7)
    }
}
/// The Virtual Desktop a Mac makes for that space (VirtualDesktopSize: an iPhone's own pixels as a 2x desktop, grown evenly
/// to 540 points and one side of 800), in pixels.
func made(_ s: CGSize) -> CGSize {
    var w = s.width * 1.5, h = s.height * 1.5
    let grow = max(1, 540 / min(w, h), 800 / max(w, h))
    w = (w * grow).rounded(.down); h = (h * grow).rounded(.down)
    return size(w * 2, h * 2)
}
/// A session: what is shown in turn, the Mac following each space until nothing changes; the pane each time it is the flat
/// upright one.
func session(_ steps: [Shown], follows: Bool = true, desktop: CGSize? = nil, fits: Bool) -> [CGFloat] {
    var video = desktop ?? .zero, panes: [CGFloat] = []
    for shown in steps {
        for _ in 0..<4 { if follows { video = made(space(shown, video: video, fits: fits)) } }
        if shown == .flatUpright { panes.append(pane(video, fits)) }
    }
    return panes
}
let virtual = DuoPane.macFitsPicture(.desktop(virtual: true, matchesDevice: true))
check(session([.flatUpright], fits: virtual) == [424], "a new session: the picture 653×408, the pane 424: \(session([.flatUpright], fits: virtual))")
check(session([.flatUpright, .fullUpright, .flatUpright], fits: virtual) == [424, 424], "Full Screen and back: as it was")
check(session([.flatUpright, .fullUpright, .laptop, .flatUpright], fits: virtual) == [424, 424], "Full Screen, the controls brought in bent, then flat")
check(session([.laptop, .flatUpright], fits: virtual) == [424] && session([.flatSide, .flatUpright], fits: virtual) == [424], "after a bend, after a turn")
// What it was before: the desktop's own shape, so whatever shape came last stayed (his small trackpad: 571 and 200).
check(session([.flatUpright, .fullUpright, .flatUpright], fits: false) == [424, 571], "the witness: without the rule Full Screen leaves the tallest pane")
check(951 - 571 - controls == DuoPosture.minimumTrackpad, "…and the trackpad its least, 200")
check(session([.laptop, .flatUpright], fits: false) == [455] || session([.laptop, .flatUpright], fits: false) == [454] || session([.laptop, .flatUpright], fits: false) == [456],
      "…and a bend the laptop pose's: \(session([.laptop, .flatUpright], fits: false))")
var seed: UInt64 = 20261222
func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
for _ in 0..<4000 {
    let steps = (0..<(1 + random(12))).map { _ in Shown.allCases[random(Shown.allCases.count)] } + [.flatUpright]
    let panes = session(steps, fits: virtual)
    check(panes.allSatisfy { $0 == 424 }, "whatever came before, the same pane: \(steps) gave \(panes)")
}
// A desktop of the person's own size, a screen of the Mac's and a window as it is keep the picture's shape, which nothing
// here changes: the same pane each time, the picture without bars unless it is too tall for the screen.
for (desktop, expected) in [(size(3840, 2160), CGFloat(383)), (size(3024, 1964), 440), (size(1200, 900), 506), (size(1400, 2000), 571)] {
    let fits = DuoPane.macFitsPicture(.desktop(virtual: true, matchesDevice: false))
    check(session([.flatUpright, .fullUpright, .flatUpright, .laptop, .flatSide, .flatUpright], follows: false, desktop: desktop, fits: fits)
          == [expected, expected, expected], "its own shape, \(desktop): \(session([.flatUpright], follows: false, desktop: desktop, fits: fits))")
}

// MARK: - The flat pad's travel

let small = size(641, 200)
let desktopThere = size(1958, 1664)          // the Virtual Desktop as the 571 pane had it: 979×832
func ratio(_ pad: CGSize, _ video: CGSize) -> CGFloat {
    let span = DuoPane.padSpan(pad: pad, video: video, fold: flat) ?? pad.height
    return (video.height / span) / (video.width / pad.width)        // the picture's pixels a point down, over across
}
check(near(ratio(small, desktopThere), 1), "the 200 pt pad: as far down as across")
check((desktopThere.height / small.height) / (desktopThere.width / small.width) > 2.7, "by its own height it was 2.7 times as fast down")
check(DuoPane.padSpan(pad: size(641, 347), video: size(3200, 2000), fold: flat) == nil, "the pad under a 16:10 picture: its own height, as ever")
check(DuoPane.padSpan(pad: size(641, 331), video: size(3024, 1964), fold: flat) == nil, "…and under a MacBook's desktop")
check(DuoPane.padSpan(pad: size(641, 275), video: desktopThere, fold: bent) == nil, "…and below the fold")
check(DuoPane.padSpan(pad: size(500, 200), video: desktopThere, fold: flat) == nil && DuoPane.padSpan(pad: size(500.5, 200), video: desktopThere, fold: flat) != nil,
      "flat: more than two and a half times as wide as tall")
check(DuoPane.padSpan(pad: small, video: desktopThere, fold: .inferred) == nil, "no fold known (an iPad's halves): as ever")
check(DuoPane.padSpan(pad: small, video: .zero, fold: flat) == nil && DuoPane.padSpan(pad: small, video: size(100, 0), fold: flat) == nil
      && DuoPane.padSpan(pad: size(641, 0), video: desktopThere, fold: flat) == nil && DuoPane.padSpan(pad: .zero, video: desktopThere, fold: flat) == nil,
      "no picture or no pad yet: its own")
for w in stride(from: CGFloat(400), through: 4000, by: 97) {
    for h in stride(from: CGFloat(400), through: 4000, by: 103) {
        let video = size(w, h)
        check(near(ratio(small, video), 1, 0.0001), "every shape: \(w)×\(h)")
        // A picture taller than wide has the same from PhonePortraitLayout's rule, which the screen asks first.
        if let tall = PhonePortraitLayout.tallPictureSpan(padWidth: small.width, video: video) {
            check(near(tall, DuoPane.padSpan(pad: small, video: video, fold: flat) ?? 0), "…as a tall picture's")
        }
    }
}

// MARK: - The keyboard

let page = rect(0, 455.5, 669, 495.5)
func keyboard(_ height: CGFloat) -> CGRect { rect(0, 951 - height, 669, height) }
check(DuoPane.reportedTop(keyboard(327), size: upright) == 624 && DuoPane.reportedTop(page, size: upright) == 455.5, "a keyboard of this screen's")
check(DuoPane.reportedTop(nil, size: upright) == nil && DuoPane.reportedTop(rect(0, 951, 669, 0), size: upright) == nil, "none")
check(DuoPane.reportedTop(rect(0, 951, 669, 327), size: upright) == nil, "going, below the foot: none")
check(DuoPane.reportedTop(rect(0, 428, 951, 241), size: upright) == nil, "the keyboard of the other way up, before the turn's own report: none here")
check(DuoPane.reportedTop(rect(0, 428, 951, 241), size: size(951, 669)) == 428, "…and one there")
check(DuoPane.reportedTop(rect(0, 623, 668, 327), size: upright) == 623 && DuoPane.reportedTop(rect(0, 625, 670, 327), size: upright) == 625
      && DuoPane.reportedTop(rect(0, 622.5, 669, 327), size: upright) == nil && DuoPane.reportedTop(rect(0, 624, 667.5, 327), size: upright) == nil, "within a point")

func isPage(_ top: CGFloat?, _ fold: FoldInfo = flat, band: CGRect? = laptopFold) -> Bool { DuoPane.reportsLaptopPage(top, fold: fold, band: band) }
check(isPage(455.5) && isPage(456.4) && isPage(454.6), "the page, open flat: from the fold's top edge, within a point")
check(!isPage(457) && !isPage(454) && !isPage(624) && !isPage(nil), "any other keyboard, or none")
check(!isPage(455.5, bent) && !isPage(455.5, .inferred) && !isPage(455.5, band: nil), "in the laptop pose it is what UIKit says; off the Duo nothing is")
check(!isPage(0, band: rect(455.5, 0, 40, 669)), "a fold down the screen has no page")

func flatHeight(_ f: CGRect?, _ fold: FoldInfo = flat, _ s: CGSize = upright) -> CGFloat? { DuoPane.flatHeight(f, size: s, fold: fold, band: laptopFold) }
check(flatHeight(keyboard(327)) == 327 && flatHeight(keyboard(398)) == 398, "open flat, reported as itself: its height")
check(flatHeight(page) == nil && flatHeight(nil) == nil && flatHeight(keyboard(396), bent) == nil && flatHeight(keyboard(327), .inferred) == nil,
      "the page, none, the laptop pose's and an iPad's teach nothing")
check(DuoPane.flatHeight(rect(0, 428, 951, 241), size: size(951, 669), fold: flat, band: nil) == nil, "nor one sideways")

func glass(_ reported: CGRect?, read: CGRect? = nil, last: CGFloat? = nil, _ fold: FoldInfo = flat, foot: CGFloat = 424) -> DuoPosture.KeyboardGlass? {
    DuoPane.glass(reported: reported, read: read, lastFlat: last, size: upright, fold: fold, band: laptopFold, controlsTop: foot)
}
func at(_ top: CGFloat) -> DuoPosture.KeyboardGlass { DuoPosture.KeyboardGlass(top: top) }
check(glass(keyboard(327)) == at(624) && glass(keyboard(327), read: keyboard(396), last: 398) == at(624), "open flat, reported as itself: as reported")
check(glass(nil, read: keyboard(327), last: 327) == nil && glass(rect(0, 951, 669, 327)) == nil && glass(rect(0, 428, 951, 241)) == nil, "none up here: none")
check(glass(page, read: keyboard(396)) == at(555), "the page, and a reading since: the reading")
check(glass(page, read: keyboard(398), last: 327) == at(553), "…over what was reported before")
check(glass(page, last: 366) == at(585) && glass(page) == at(624), "the page and nothing read: the last keyboard open flat, else his English one")
check(glass(page, read: page) == at(624) && glass(page, read: rect(0, 455.7, 669, 495.3), last: 366) == at(585), "a reading of the page itself is none")
check(glass(page, read: rect(0, 624, 951, 327), last: 311) == at(640) && glass(page, read: keyboard(500), last: 311) == at(451),
      "a frame of the other way up is no reading; one a few points off the fold is")
check(glass(page, read: keyboard(396), bent, foot: 496) == at(555) && glass(page, bent, foot: 496) == DuoPosture.KeyboardGlass(top: nil),
      "the laptop pose: as before, the reading or not known")
check(glass(keyboard(311), read: keyboard(396), bent, foot: 496) == at(555), "folded with the keyboard up: as read")

// Autocorrect and Suggestions: the last keyboard of each height asked for.
check(DuoPane.assumedFlat([:], height: "") == nil && DuoPane.assumedFlat(["": 327], height: "") == 327 && DuoPane.assumedFlat(["+bar": 371], height: "") == nil, "without the suggestions: its own last one, never one with them")
check(DuoPane.assumedFlat(["": 311, "+bar": 360], height: "+bar") == 360 && DuoPane.assumedFlat(["": 311], height: "+bar") == 355 && DuoPane.assumedFlat([:], height: "+bar") == 371, "with them: its own, else as much taller as they are")
check(DuoPane.assumedFlat(["": 311], height: "+secure") == nil, "a password's: its own or none")

/// What the screen makes of it (PortraitStreamScreen.keyboardStandIn).
func standIn(_ g: DuoPosture.KeyboardGlass?, foot: CGFloat, fold: FoldInfo = flat) -> DuoPosture.KeyboardStandIn? {
    DuoPosture.keyboardStandIn(size: upright, fold: fold, controlsTop: foot, glass: g, standardRows: rows, sides: 14)
}
check(standIn(glass(page), foot: 424) == nil, "his Duo after a bend, nothing read: the window bar and the key row stay (the toggle came, over 200 pt of black)")
check(standIn(glass(page, last: 327, foot: 412), foot: 412) == nil && standIn(glass(page, last: 366, foot: 424), foot: 424) == nil, "…with his keyboards")
check(standIn(glass(page, read: keyboard(396)), foot: 424) == .init(row: rect(14, 500, 641, 51), toggle: false),
      "bent before the layouts read it, the keyboard read at 555: the key row where the laptop pose has it")
check(standIn(glass(page, read: keyboard(398)), foot: 424)?.row?.minY == 498, "the emoji keyboard read: the key row over it")
check(standIn(glass(keyboard(398), foot: 571), foot: 571) == .init(row: nil, toggle: true), "a tall pane under a tall keyboard: the toggle")
// Open flat the controls never go for a keyboard Sill cannot place, whatever is read or not.
for foot in stride(from: CGFloat(300), through: 455, by: 1) {
    for last in [nil, CGFloat(311), 327, 351, 366] as [CGFloat?] {
        for read in [nil, page, rect(0, 455.7, 669, 495.3)] as [CGRect?] {
            let s = standIn(glass(page, read: read, last: last, foot: foot), foot: foot)
            check(s?.toggle != true && glass(page, read: read, last: last, foot: foot)?.top != nil, "no toggle: the pane's foot \(foot), \(String(describing: last))")
        }
    }
}
// Nothing of a row ever over the picture.
for foot in stride(from: CGFloat(300), through: 571, by: 1) {
    for height in stride(from: CGFloat(20), through: 640, by: 5) {
        if let row = standIn(glass(page, read: keyboard(height), foot: foot), foot: foot)?.row { check(row.minY >= foot, "the row at \(row.minY) over the pane's foot \(foot)") }
        if let row = standIn(glass(keyboard(height), foot: foot), foot: foot)?.row { check(row.minY >= foot, "reported: the row at \(row.minY), the foot \(foot)") }
    }
}

// MARK: - A keyboard iOS gives no place

// Noah's Duo once Picture in Picture has run (his consoles of 2026-12-24): the keyboard he typed on, as iOS reported it.
let noPlace = [rect(0, 408, 653, 0), rect(0, 567, 935, 0), rect(0, 171, 274, 0), rect(528, 798, 467, 0), rect(765, 562, 664, 0)]
func inPlace(_ fold: FoldInfo, last: CGFloat? = nil, _ s: CGSize = upright, band: CGRect? = laptopFold) -> CGRect? {
    DuoPane.unplacedFrame(size: s, fold: fold, band: band, lastFlat: last)
}
func taken(_ end: CGRect?, _ standIn: CGRect? = page, hiding: Bool = false, up: Bool = true, _ s: CGSize = upright) -> CGRect? {
    DuoPane.unplaced(end, hiding: hiding, personsUp: up, screen: s, standIn: standIn)
}
check(inPlace(bent) == page && inPlace(bent, last: 366) == page, "the laptop pose: the page iOS reports there for every keyboard")
check(inPlace(flat) == keyboard(327) && inPlace(flat, last: 366) == keyboard(366), "open flat: the last keyboard there, else his English one")
check(inPlace(.inferred) == nil && inPlace(flat, size(466, 678), band: nil) == nil
      && inPlace(flat, size(951, 669), band: rect(455.5, 0, 40, 669)) == nil && inPlace(.known(rect(455.5, 0, 40, 669)), size(951, 669), band: rect(455.5, 0, 40, 669)) == nil,
      "an iPad, the cover and the inner display on its side: none")
for end in noPlace {
    check(taken(end) == page && taken(end, keyboard(327)) == keyboard(327), "the person's keyboard with no place: taken for the stand-in, \(end)")
    check(taken(end, hiding: true) == nil && taken(end, up: false) == nil, "a hide's report, and nothing drawn (Sill's own hold, a hardware keyboard): none, \(end)")
    check(taken(end, nil) == nil && taken(end, up: true, size(466, 678)) == nil && taken(end, up: true, size(951, 669)) == nil,
          "no stand-in, or another screen's: none, \(end)")
}
check(taken(rect(0, 951, 669, 0)) == nil && taken(rect(0, 950.5, 668.5, 0)) == nil, "at the screen's foot and as wide: how iOS says no keyboard")
check(taken(rect(0, 951, 654, 0)) == page && taken(rect(0, 949, 669, 0)) == page, "…as wide or at the foot alone is another window's")
check(taken(.zero) == nil && taken(nil) == nil, "an empty report (a floating keyboard's) and none")
check(taken(keyboard(327)) == nil && taken(page) == nil && taken(keyboard(1)) == nil, "a report with a height counts as it is")
check(taken(rect(180, 300, 320, 260)) == nil && taken(rect(0, 408, 653, 300)) == nil, "…wherever it is: off the foot and narrower than the screen too")

/// The laptop pose and open flat as the screen shows them for a report with no place: what stands in, and the glass drawn.
func shown(_ end: CGRect, _ fold: FoldInfo, foot: CGFloat, read: CGRect?, last: CGFloat? = nil) -> DuoPosture.KeyboardStandIn? {
    standIn(glass(taken(end, inPlace(fold, last: last)), read: read, last: last, fold, foot: foot), foot: foot, fold: fold)
}
check(standIn(glass(nil, read: nil, bent, foot: 496), foot: 496, fold: bent) == nil,
      "the witness: taken for no keyboard, nothing stands in and every control stays under it (Noah, 2026-12-25)")
for end in noPlace {
    check(shown(end, bent, foot: 496, read: nil) == .init(row: nil, toggle: true), "the laptop pose, no keyboard ever read there: the toggle on the picture")
    check(shown(end, bent, foot: 496, read: keyboard(396)) == .init(row: rect(14, 500, 641, 51), toggle: false), "…as last read: the key row over it, its Keyboard cap with it")
    check(shown(end, bent, foot: 496, read: keyboard(445)) == .init(row: nil, toggle: true), "…the emoji keyboard: the toggle")
    check(shown(end, flat, foot: 424, read: nil) == nil && 424 + rows <= 951 - 327, "open flat under a 16:10 picture: the rows clear of it as they are")
    check(shown(end, flat, foot: 500, read: nil) == .init(row: rect(14, 569, 641, 51), toggle: false), "…under a taller picture: the key row over it")
}
// A phone's rows, on the cover and on an iPhone: the last keyboard there, so that none covers the key row.
let cover = size(466, 678), phone = size(402, 874)
func phoneKeyboard(_ height: CGFloat, _ s: CGSize) -> CGRect { rect(0, s.height - height, s.width, height) }
func phonePlace(_ s: CGSize, _ fold: FoldInfo, last: CGFloat? = nil) -> CGRect? { DuoPane.unplacedPhoneFrame(size: s, fold: fold, last: last) }
check(phonePlace(cover, flat) == phoneKeyboard(258, cover) && phonePlace(cover, flat, last: 301) == phoneKeyboard(301, cover), "the cover: the last keyboard there, else its English one")
check(phonePlace(phone, .inferred) == nil && phonePlace(phone, .inferred, last: 336) == phoneKeyboard(336, phone), "an iPhone: the last keyboard there, none before one")
check(phonePlace(size(678, 466), flat) == nil && phonePlace(size(874, 402), .inferred, last: 336) == nil && phonePlace(cover, flat, last: 678) == nil, "on its side, or as tall as the screen: none")
check(DuoPane.phoneHeight(phoneKeyboard(258, cover), size: cover) == 258 && DuoPane.phoneHeight(phoneKeyboard(336, phone), size: phone) == 336, "reported as itself: its height")
check(DuoPane.phoneHeight(nil, size: cover) == nil && DuoPane.phoneHeight(noPlace[0], size: cover) == nil && DuoPane.phoneHeight(rect(0, 0, 678, 466), size: cover) == nil
      && DuoPane.phoneHeight(phoneKeyboard(200, size(678, 466)), size: size(678, 466)) == nil, "none, one with no place, and the other way up's: no height")
for end in noPlace {
    check(taken(end, phonePlace(cover, flat), cover) == phoneKeyboard(258, cover) && taken(end, phonePlace(phone, .inferred, last: 336), phone) == phoneKeyboard(336, phone),
          "with no place on the cover and an iPhone: taken for it, \(end)")
}
check(taken(rect(0, 678, 466, 0), phonePlace(cover, flat), cover) == nil && taken(rect(0, 874, 402, 0), phonePlace(phone, .inferred, last: 336), phone) == nil, "iOS's own way to say none there: none")

// Whatever Sill has read, in the laptop pose something that puts the keyboard away is always in reach, clear of the glass.
for height in stride(from: CGFloat(20), through: 495, by: 1) {
    let s = shown(noPlace[0], bent, foot: 496, read: keyboard(height))
    let glassTop = 951 - height
    check(s?.toggle == true || (s?.row).map { $0.minY >= 496 && $0.maxY <= glassTop } == true || (s == nil && 496 + rows <= glassTop), "a way to put it away: a keyboard of \(height)")
}

// The toggle over a tall keyboard.
func toggle(_ paneFoot: CGFloat, _ g: CGFloat?) -> CGRect { DuoPosture.keyboardToggle(paneBottom: DuoPane.toggleFoot(paneBottom: paneFoot, glass: g), sides: 14) }
check(toggle(447, 506) == rect(14, 395, 44, 44) && toggle(447, nil) == rect(14, 395, 44, 44), "the glass under the pane, or not known: the picture's corner")
check(toggle(563, 537) == rect(14, 485, 44, 44), "the glass over the tall pane's foot: 8 pt above the glass")
for g in stride(from: CGFloat(300), through: 700, by: 7) { check(toggle(563, g).maxY <= g - 8 && toggle(563, g).maxY <= 555, "never under the keyboard: \(g)") }

print(failures == 0 ? "\(checks) checks, ok" : "\(failures) of \(checks) FAILED")
exit(failures == 0 ? 0 : 1)
