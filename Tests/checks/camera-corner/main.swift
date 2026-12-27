import Foundation
import CoreGraphics
import IOKit.ps

// Tests/checks/camera-corner: see run.sh.
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: String) {
    checks += 1
    if !ok { failures += 1; print("FAIL: \(what)") }
}
typealias C = CameraCorner
let none: MacBattery? = nil                      // a Mac that says nothing (before 2026-12-20)
let noBattery: MacBattery? = MacBattery.noBattery     // a Mac without a battery
let some: MacBattery? = MacBattery(percent: 57)
let charging: MacBattery? = MacBattery(percent: 57, charging: true)
let batteries: [MacBattery?] = [none, noBattery, some, charging]

// MARK: The styles
check(C.order == [.none, .ripples, .dots, .sunRays, .macBattery], "the menu's order: None, Ripples, Dots, Sun Rays, Mac Battery")
check(C.order.map(\.name) == ["None", "Ripples", "Dots", "Sun Rays", "Mac Battery"], "the names")
check(Set(C.order) == Set(C.Style.allCases), "every style in the order")
check(C.defaultStyle == .macBattery && C.fallback == .dots, "the start: the Mac Battery; Dots with a Mac that has none (Noah, 2026-12-26)")
check(C.key == "SillCameraCorner", "kept under SillCameraCorner")
check(C.stored(nil) == .macBattery && C.stored("") == .macBattery && C.stored("connection") == .macBattery && C.stored("Dots") == .macBattery,
      "nothing kept, or a value this build does not know: the default")
for style in C.Style.allCases { check(C.stored(style.rawValue) == style, "kept and read back: \(style)") }
for b in batteries {
    check(C.shown(C.stored(nil), battery: b) == (C.batteryShown(b) ? .macBattery : .dots), "nothing chosen: the Mac Battery while the Mac says one, else Dots")
    for style in [C.Style.none, .ripples, .dots, .sunRays] { check(C.shown(C.stored(style.rawValue), battery: b) == style, "a choice already made is kept: \(style)") }
}
check(C.Style.ripples.moves && C.Style.dots.moves && C.Style.sunRays.moves && !C.Style.macBattery.moves && !C.Style.none.moves,
      "the three decorations move; the Mac Battery and None never")

// Offered: the Mac Battery only while the Mac says a battery.
check(C.offered(battery: none) == [.none, .ripples, .dots, .sunRays], "an older Mac: no Mac Battery")
check(C.offered(battery: noBattery) == [.none, .ripples, .dots, .sunRays], "a Mac without a battery: no Mac Battery")
check(C.offered(battery: some) == C.order && C.offered(battery: charging) == C.order, "a Mac with a battery: all of them")
check(!C.batteryShown(none) && !C.batteryShown(noBattery) && C.batteryShown(some), "a battery to show")
for b in batteries { check(!C.swipeOrder(battery: b).contains(.none) && C.swipeOrder(battery: b).count == C.offered(battery: b).count - 1,
                           "a swipe never steps to None") }

// What shows.
check(C.shown(.macBattery, battery: none) == .dots && C.shown(.macBattery, battery: noBattery) == .dots,
      "the Mac Battery chosen, the Mac saying no battery or nothing: Dots shows")
check(C.shown(.macBattery, battery: some) == .macBattery, "…and the Mac Battery once it says one")
for b in batteries { for s in [C.Style.none, .ripples, .dots, .sunRays] { check(C.shown(s, battery: b) == s, "\(s) shows as chosen") } }

// A swipe.
check(C.step(.dots, by: 1, battery: some) == .sunRays && C.step(.sunRays, by: 1, battery: some) == .macBattery
      && C.step(.macBattery, by: 1, battery: some) == .ripples && C.step(.ripples, by: 1, battery: some) == .dots,
      "next, wrapping round, with a battery")
check(C.step(.sunRays, by: 1, battery: none) == .ripples && C.step(.ripples, by: -1, battery: noBattery) == .sunRays,
      "without a battery the Mac Battery is skipped, both ways")
check(C.step(.ripples, by: -1, battery: charging) == .macBattery && C.step(.dots, by: -1, battery: some) == .ripples, "the one before")
check(C.step(.macBattery, by: 1, battery: none) == .sunRays && C.step(.macBattery, by: -1, battery: none) == .ripples,
      "the Mac Battery chosen but not offered: a swipe steps from Dots, which shows")
for b in batteries {
    check(C.step(.none, by: 1, battery: b) == .none && C.step(.none, by: -1, battery: b) == .none, "None stays None")
    let order = C.swipeOrder(battery: b)
    for s in order {
        check(C.step(C.step(s, by: 1, battery: b), by: -1, battery: b) == s, "next then back: \(s)")
        check(C.step(s, by: order.count, battery: b) == s && C.step(s, by: -order.count, battery: b) == s, "a whole round: \(s)")
        check(C.step(s, by: 2 * order.count + 1, battery: b) == C.step(s, by: 1, battery: b), "many rounds: \(s)")
    }
}
check(C.swipeStep(dx: -30, dy: 0) == 1 && C.swipeStep(dx: 30, dy: 0) == -1, "left the next, right the one before")
check(C.swipeStep(dx: -24, dy: 0) == 1 && C.swipeStep(dx: -23.9, dy: 0) == nil, "at least 24 pt")
check(C.swipeStep(dx: -30, dy: 19.9) == 1 && C.swipeStep(dx: -30, dy: 20) == nil && C.swipeStep(dx: 0, dy: 60) == nil,
      "mostly sideways, never up or down")
check(C.nameSeconds > 0.5 && C.nameSeconds <= 2, "the name shows a moment")

// MARK: When it moves
for s in C.Style.allCases {
    for front in [false, true] { for reduce in [false, true] { for low in [false, true] {
        check(C.animates(s, front: front, reduceMotion: reduce, lowPower: low) == (s.moves && front && !reduce && !low),
              "moves: \(s) front \(front) reduce \(reduce) low power \(low)")
    } } }
}
check(C.rest.maximum <= 30 && C.rest.minimum <= C.rest.preferred && C.rest.preferred <= C.rest.maximum && C.rest.minimum >= 10,
      "alone, at 30 a second at most (its pace beside what else moves: Tests/checks/full-rate)")

// MARK: Where
func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
let upright = CGSize(width: 466, height: 678), side = CGSize(width: 678, height: 466)
func near(_ a: CGRect?, _ b: CGRect, _ e: CGFloat = 0.01) -> Bool {
    guard let a else { return false }
    return abs(a.minX - b.minX) < e && abs(a.minY - b.minY) < e && abs(a.width - b.width) < e && abs(a.height - b.height) < e
}
let screenUp = CGRect(origin: .zero, size: upright), screenSide = CGRect(origin: .zero, size: side)
let lensUp = r(399.7, 29.3, 37, 37), lensSide = r(29.3, 29.3, 37, 37)
// What the real Duo reported on iOS 27.3 (2026-12-20): upright the lens and an 82×84 box round it, nothing of the pill.
let devicePill = r(391.2, 20.8, 54, 142.625)
let deviceCam = C.camera([lensUp, r(384, 0, 82, 84)], screen: screenUp)
check(deviceCam?.upright == true && deviceCam?.lens == lensUp && deviceCam?.box == r(384, 0, 82, 84),
      "the device upright: the lens in its box, upright")
check(near(deviceCam?.pill, devicePill), "the device upright: the pill iOS draws, 54 wide round the lens, 20.8 to 163.4 (\(String(describing: deviceCam?.pill)))")
check(near(deviceCam?.halo, r(384, 0, 82, 170.425)) && near(deviceCam?.kept, r(384, 0, 82, 170.425)),
      "the device upright: the halo's area and what is kept, to 7 under the pill")
let up = C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright)
check(near(up?.area, r(384, 0, 82, 170.425)) && up?.lens == lensUp && near(up?.pill, devicePill) && up?.words == nil,
      "upright: the halo round the pill, words only with room \(String(describing: up))")
check(near(up?.pillInArea, devicePill.offsetBy(dx: -384, dy: 0)), "the pill in the area's own space")
check(near(C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, freeTo: 260)?.words, r(384, 170.425, 82, 56)),
      "upright: the words under the pill inside the area, 56 deep at most")
check(C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, freeTo: 190)?.words == nil
      && near(C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, freeTo: 192.5)?.words, r(384, 170.425, 82, 22.075)),
      "upright: no words without 22 pt of room, all of it when less than 56")
// Filled to the bottom of what is beside the column (Noah, 2026-12-20: "there's still some empty space below the
// animation. Can you also make sure to fill that?"): the picture's bottom edge, Full Screen's room's.
let filled = C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, freeTo: 236)
check(near(filled?.area, r(384, 0, 82, 236)) && filled?.lens == lensUp && near(filled?.pill, devicePill) && filled?.corner == .bottomLeading,
      "upright: the area down to the picture's bottom, the pill as before \(String(describing: filled))")
check(near(filled?.words, r(384, 170.425, 82, 56)) && filled!.words!.maxY <= filled!.area.maxY && filled!.words!.minY >= deviceCam!.kept.maxY,
      "upright: the words inside the area, under all that is kept")
check(near(C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, freeTo: 664)?.area, r(384, 0, 82, 664))
      && near(C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, freeTo: 664)?.words, r(384, 170.425, 82, 56)),
      "Full Screen: the whole column to the room's foot, the words still just under the pill")
check(near(C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, freeTo: 900)?.area, r(384, 0, 82, 678)),
      "never past the screen's foot")
check(near(C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, freeTo: 120)?.area, r(384, 0, 82, 170.425)),
      "never shorter than the halo")
check(near(C.placement(closed: true, occlusions: [r(382, 0, 84, 170), lensUp], screen: upright, freeTo: 236)?.area, r(382, 0, 84, 236))
      && near(C.placement(closed: true, occlusions: [r(382, 0, 84, 170), lensUp], screen: upright, freeTo: 236)?.words, r(382, 170, 84, 56)),
      "the simulator's reading filled too, the words under its box")
check(near(C.placement(closed: true, occlusions: [lensUp, r(382, 0, 84, 678)], screen: upright, freeTo: 236)?.area, r(382, 0, 84, 236))
      && C.placement(closed: true, occlusions: [lensUp, r(382, 0, 84, 678)], screen: upright, freeTo: 236)?.words == nil,
      "the whole column kept: the style beside the picture, no words")
check(near(C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, bottom: 78)?.area, r(384, 0, 82, 170.425)),
      "upright: the bar's bottom is not its end")
// The simulator's box upright (iOS 27.1): it runs on under the lens for the clock; the pill to 7 above its bottom.
let simCam = C.camera([r(382, 0, 84, 170), lensUp], screen: screenUp)
check(near(simCam?.pill, r(391.2, 20.8, 54, 142.2)) && near(simCam?.halo, r(382, 0, 84, 170)) && near(simCam?.kept, r(382, 0, 84, 170)),
      "the simulator upright: the pill to its box's bottom less 7")
check(C.placement(closed: true, occlusions: [r(382, 0, 84, 170), lensUp], screen: upright)?.area == simCam?.halo, "in any order")
// The whole column reported: kept all of it, the halo only round the pill as measured, no words in the column.
let colCam = C.camera([lensUp, r(382, 0, 84, 678)], screen: screenUp)
check(near(colCam?.pill, r(391.2, 20.8, 54, 142.625)) && near(colCam?.halo, r(382, 0, 84, 170.425)) && colCam?.kept == r(382, 0, 84, 678),
      "the whole column: kept, the halo round the measured pill")
check(C.placement(closed: true, occlusions: [lensUp, r(382, 0, 84, 678)], screen: upright, freeTo: 260)?.words == nil,
      "the whole column kept: no words in it")
// What the rules take: the camera's box and lens as what is kept; anything else across its column left out.
check(C.kept([lensUp, r(384, 0, 82, 84)], screen: screenUp).map { $0.count == 1 && near($0[0], r(384, 0, 82, 170.425)) } == true,
      "kept upright: the box and the pill")
check(C.kept([lensUp, r(384, 0, 82, 84), r(0, 644, 466, 34), r(0, 0, 40, 40)], screen: screenUp).map { $0.count == 2 && $0[1] == r(0, 0, 40, 40) } == true,
      "kept: something across the column's foot left out, something beside it kept")
check(C.kept(nil, screen: screenUp) == nil && C.kept([], screen: screenUp) == [] && C.kept([r(0, 644, 466, 34)], screen: screenUp) == [r(0, 644, 466, 34)],
      "kept: nothing read stays nil; without a camera, as reported")
// On its side (the device and the simulator alike): the lens and 8 round it kept, whatever the box.
let sideKept = r(21.3, 21.3, 53, 53)
check(C.camera([lensSide, r(0, 0, 84, 82)], screen: screenSide).map { !$0.upright && $0.pill == nil && $0.halo == nil && near($0.kept, sideKept) } == true,
      "on its side: no pill; the lens and 8 round it kept (to 74.3, above the bar's bottom)")
check(C.camera([lensSide, r(0, 0, 84, 90)], screen: screenSide).map { near($0.kept, sideKept) } == true
      && C.camera([lensSide, r(0, 0, 84, 466)], screen: screenSide).map { near($0.kept, sideKept) && !$0.upright } == true,
      "on its side: a taller box, or the whole column, keeps no more")
let sd = C.placement(closed: true, occlusions: [lensSide, r(0, 0, 84, 82)], screen: side)
check(sd?.area == r(0, 0, 84, 82) && sd?.corner == .topTrailing && sd?.pill == nil, "on its side: the whole box; words at its top-right, not the screen's corner")
check(C.placement(closed: true, occlusions: [lensSide, r(0, 0, 84, 82)], screen: side, bottom: 78)?.area == r(0, 0, 84, 78),
      "on its side: the area ends on the bar's bottom edge")
check(near(C.placement(closed: true, occlusions: [lensSide, r(0, 0, 84, 82)], screen: side, bottom: 74.3)?.area, r(0, 0, 84, 74.3)),
      "on its side, Full Screen: on the picture's top")
check(C.placement(closed: true, occlusions: [lensSide, r(0, 0, 84, 82)], screen: side, bottom: 60)?.area == r(0, 0, 84, 82),
      "on its side: an end over the lens ignored")
check(C.placement(closed: true, occlusions: [lensSide, r(0, 0, 84, 466)], screen: side, bottom: 78)?.area == r(0, 0, 84, 78),
      "on its side, the whole column: its top, to the bar's bottom")
check(C.placement(closed: true, occlusions: [lensSide, r(0, 0, 84, 466)], screen: side)?.area == r(0, 0, 84, 84),
      "on its side, the whole column, no bar's bottom given: its square at the lens")
check(C.placement(closed: true, occlusions: [r(29.3, 120, 37, 37), r(0, 0, 84, 300)], screen: side) == nil,
      "on its side, a lens in a long box's middle, past the area: nothing")
check(C.placement(closed: true, occlusions: [r(611.7, 399.7, 37, 37), r(594, 0, 84, 466)], screen: side)?.area == r(594, 382, 84, 84),
      "on its other side, the whole column: its end at the lens")
let turned = C.placement(closed: true, occlusions: [r(611.7, 399.7, 37, 37), r(594, 384, 84, 82)], screen: side)
check(turned?.area == r(594, 384, 84, 82) && turned?.corner == .bottomLeading, "on its other side: the box at the bottom right")
check(C.placement(closed: true, occlusions: [r(611.7, 399.7, 37, 37), r(594, 384, 84, 82)], screen: side, bottom: 78) == turned
      && C.placement(closed: true, occlusions: [r(611.7, 399.7, 37, 37), r(594, 384, 84, 82)], screen: side, bottom: 450) == turned,
      "on its other side: the bar's bottom is not its end, wherever it is")
check(C.corner(r(100, 100, 80, 80), lens: r(130, 130, 20, 20), screen: screenSide) == .topLeading,
      "words: four corners as far from the lens, the upper leading first")
check(C.placement(closed: false, occlusions: [lensSide, r(0, 0, 84, 82)], screen: side) == nil, "open: nothing")
check(C.placement(closed: true, occlusions: nil, screen: side) == nil, "nothing read: nothing")
check(C.placement(closed: true, occlusions: [], screen: side) == nil, "nothing occluded: nothing")
check(C.placement(closed: true, occlusions: [lensSide], screen: side) == nil, "a lens without its box: nothing")
check(C.placement(closed: true, occlusions: [r(0, 0, 84, 82)], screen: side) == nil, "a box without its lens: nothing")
check(C.placement(closed: true, occlusions: [r(129.3, 129.3, 37, 37), r(100, 100, 84, 82)], screen: side) == nil, "a box off the edges: nothing")
check(C.placement(closed: true, occlusions: [lensSide, r(0, 0, 84, 82)], screen: .zero) == nil, "no screen: nothing")
check(C.placement(closed: true, occlusions: [r(70, 29.3, 37, 37), r(0, 0, 84, 82)], screen: side) == nil, "a lens across the box's edge: nothing")
check(C.placement(closed: true, occlusions: [r(382, 0, 84, 170), r(390, 10, 70, 70), lensUp], screen: upright)?.lens == lensUp,
      "two inside the box: the smaller is the lens")
for p in [up, sd, turned].compactMap({ $0 }) {
    check(p.lensRadius == 18.5 && abs(p.centre.x - (p.lens.midX - p.area.minX)) < 0.001, "the lens in the area's own space")
}

// MARK: Full Screen on the cover (Noah, 2026-12-21: "use all available area as long as you're not cutting it away with the
// camera hole"; next/duo-full/BRIEF.md's table; duo/mock/fullscreen-cover-upright-shapes.png, -side-shapes.png)
check(C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, freeTo: 664, fullScreen: true) == nil
      && C.placement(closed: true, occlusions: [lensSide, r(0, 0, 84, 82)], screen: side, bottom: 74.3, fullScreen: true) == nil
      && C.placement(closed: true, occlusions: [lensUp, r(384, 0, 82, 84)], screen: upright, fullScreen: false) != nil,
      "Full Screen: nothing round the camera, either way up; with the controls as before")
let roomsUp = C.fullScreenRooms([lensUp, r(384, 0, 82, 84)], screen: screenUp)!
let roomsSide = C.fullScreenRooms([lensSide, r(0, 0, 84, 82)], screen: screenSide)!
check(near(roomsUp.hole, r(391.7, 21.3, 53, 53)) && near(roomsUp.under, r(0, 74.3, 466, 603.7)) && near(roomsUp.beside, r(0, 0, 391.7, 678))
      && roomsUp.upright, "upright: the hole the lens and 8 round it; under it the full width, beside it the full height \(roomsUp)")
check(near(roomsSide.hole, r(21.3, 21.3, 53, 53)) && near(roomsSide.under, r(0, 74.3, 678, 391.7)) && near(roomsSide.beside, r(74.3, 0, 603.7, 466))
      && !roomsSide.upright, "on its side: the same from the lens at the top left \(roomsSide)")
check(C.fullScreenRooms([lensUp, r(382, 0, 84, 170)], screen: screenUp) == roomsUp && C.fullScreenRooms([lensUp, r(382, 0, 84, 678)], screen: screenUp) == roomsUp
      && C.fullScreenRooms([lensSide, r(0, 0, 84, 466)], screen: screenSide) == roomsSide,
      "only the lens counts: never the simulator's box, the whole column or the pill")
check(C.fullScreenRooms(nil, screen: screenUp) == nil && C.fullScreenRooms([], screen: screenUp) == nil
      && C.fullScreenRooms([lensUp], screen: screenUp) == nil, "no camera read: no rooms (Full Screen as before)")
let shapes: [(String, CGSize)] = [("16:9", CGSize(width: 1920, height: 1080)), ("21:9", CGSize(width: 2100, height: 900)),
                                  ("4:3", CGSize(width: 1600, height: 1200)), ("3:4", CGSize(width: 1200, height: 1600))]
let tableUp = [r(0, 207.94, 466, 262.125), r(0, 239.14, 466, 199.71), r(0, 164.25, 466, 349.5), r(6.61, 74.3, 452.78, 603.7)]
let tableSide = [r(0, 74.3, 678, 381.375), r(0, 87.71, 678, 290.57), r(74.3, 6.61, 603.7, 452.78), r(164.25, 0, 349.5, 466)]
for (i, (name, shape)) in shapes.enumerated() {
    let u = C.fullScreenPicture(roomsUp, video: shape), s = C.fullScreenPicture(roomsSide, video: shape)
    check(near(u, tableUp[i], 0.02), "Full Screen upright, \(name): \(tableUp[i]) (\(u))")
    check(near(s, tableSide[i], 0.02), "Full Screen on its side, \(name): \(tableSide[i]) (\(s))")
}
check(near(C.fullScreenSpace(roomsUp), r(0, 74.3, 466, 603.7)) && near(C.fullScreenSpace(roomsSide), r(0, 74.3, 678, 391.7)),
      "the Virtual Desktop's space: upright the larger room, under the hole; on its side under the hole, never beside it")
check(near(C.fullScreenPicture(roomsUp, video: .zero), C.fullScreenSpace(roomsUp)) && near(C.fullScreenPicture(roomsSide, video: .zero), C.fullScreenSpace(roomsSide)),
      "no picture yet: the space")
// A Virtual Desktop made to the space, pixel for pixel at 3x with even sides: it fills it under the hole.
check(near(C.fullScreenPicture(roomsUp, video: CGSize(width: 1398, height: 1810)), r(0, 74.3, 466, 603.333), 0.01)
      && near(C.fullScreenPicture(roomsSide, video: CGSize(width: 2034, height: 1174)), r(0, 74.3, 678, 391.333), 0.01),
      "a Virtual Desktop sized to the space fills it, under the hole, both ways up")
// A room wider than tall upright picks beside when that is larger (a lens far down the side): the rule, not the pose.
let roomsTurned = C.fullScreenRooms([r(611.7, 399.7, 37, 37), r(594, 384, 84, 82)], screen: screenSide)!
check(near(roomsTurned.under, r(0, 0, 678, 391.7)) && near(roomsTurned.beside, r(0, 0, 603.7, 466))
      && near(C.fullScreenPicture(roomsTurned, video: CGSize(width: 1920, height: 1080)), r(0, 10.325, 678, 381.375), 0.02)
      && near(C.fullScreenSpace(roomsTurned), r(0, 0, 678, 391.7)),
      "on its other side (the camera at the bottom right): the rooms above and before it, the picture above the hole")
// The sweep: shapes from 1:5 to 5:1, the lens anywhere in its column's corner, both ways up and both turns: the picture
// never on the hole, never off the screen, its shape kept, at the middle when that clears, else moved no further than
// it must, and never smaller than the old rule's (the room beside the 84 pt column upright, under the 82 pt box on its
// side: Full Screen before 2026-12-21).
var sweepFailures = 0
func area(_ s: CGSize) -> CGFloat { s.width * s.height }
// The check's own fit and overlap, so a fault in the rule's cannot hide itself.
func fitIn(_ shape: CGSize, _ room: CGRect) -> CGSize {
    let k = min(room.width / shape.width, room.height / shape.height)
    return CGSize(width: shape.width * k, height: shape.height * k)
}
func onHole(_ a: CGRect, _ b: CGRect) -> Bool {
    min(a.maxX, b.maxX) - max(a.minX, b.minX) > 0.001 && min(a.maxY, b.maxY) - max(a.minY, b.minY) > 0.001
}
check(!onHole(r(0, 74.3, 10, 10), r(0, 21.3, 53, 53)) && onHole(r(0, 74, 10, 10), r(0, 21.3, 53, 53))
      && C.overlaps(r(0, 74, 10, 10), r(0, 21.3, 53, 53)) && !C.overlaps(r(0, 74.3, 10, 10), r(0, 21.3, 53, 53))
      && !C.overlaps(r(60, 0, 10, 10), r(0, 0, 53, 53)), "overlapping: a shared edge is not, a point across is")
check(C.fit(CGSize(width: 16, height: 9), in: r(0, 0, 678, 391.7)) == CGSize(width: 678, height: 381.375)
      && C.fit(.zero, in: r(0, 0, 10, 10)) == .zero && C.fit(CGSize(width: 1, height: 1), in: .zero) == .zero, "the largest of a shape in a room")
for ratio in stride(from: 0.2, through: 5.0, by: 0.05) {
    let shape = CGSize(width: 1000 * ratio, height: 1000)
    for cx in stride(from: 27.0, through: 54.0, by: 3.0) { for cy in stride(from: 27.0, through: 54.0, by: 3.0) {
        for (screenSize, corner) in [(upright, 0), (side, 1), (side, 2)] {
            let sc = CGRect(origin: .zero, size: screenSize)
            // 0: upright, top right; 1: on its side, top left; 2: on its other side, bottom right.
            let centre = corner == 0 ? CGPoint(x: sc.maxX - cx, y: cy) : corner == 1 ? CGPoint(x: cx, y: cy) : CGPoint(x: sc.maxX - cx, y: sc.maxY - cy)
            let lens = r(centre.x - 18.5, centre.y - 18.5, 37, 37)
            let box = corner == 0 ? r(sc.maxX - 84, 0, 84, 84) : corner == 1 ? r(0, 0, 84, 84) : r(sc.maxX - 84, sc.maxY - 84, 84, 84)
            guard let rooms = C.fullScreenRooms([lens, box], screen: sc) else { sweepFailures += 1; continue }
            let p = C.fullScreenPicture(rooms, video: shape)
            let middle = CGRect(x: sc.midX - p.width / 2, y: sc.midY - p.height / 2, width: p.width, height: p.height)
            let old: CGSize = corner == 0 ? fitIn(shape, r(0, 0, sc.width - 84, sc.height))
                : corner == 1 ? fitIn(shape, r(0, 82, sc.width, sc.height - 82)) : fitIn(shape, r(0, 0, sc.width, sc.height - 82))
            let hole = r(lens.minX - 8, lens.minY - 8, 53, 53).intersection(sc)
            var ok = rooms.hole == hole && !onHole(p, hole) && p.minX >= -0.001 && p.minY >= -0.001 && p.maxX <= sc.maxX + 0.001 && p.maxY <= sc.maxY + 0.001
            ok = ok && abs(p.width / p.height - shape.width / shape.height) < 0.001 && area(p.size) >= area(old) - 0.01
            ok = ok && area(p.size) >= max(area(fitIn(shape, rooms.under)), area(fitIn(shape, rooms.beside))) - 0.01
            if onHole(middle, hole) {
                // Moved: half a point back towards the middle would be on the hole.
                let dx = middle.minX - p.minX, dy = middle.minY - p.minY, d = max(hypot(dx, dy), 0.001)
                ok = ok && onHole(p.offsetBy(dx: dx / d * 0.5, dy: dy / d * 0.5), hole)
            } else {
                ok = ok && near(p, middle, 0.001)
            }
            if !ok { sweepFailures += 1; if sweepFailures < 5 { print("  sweep: \(ratio) lens \(lens) screen \(screenSize): \(p)") } }
        }
    } }
}
check(sweepFailures == 0, "the sweep: shapes 1:5 to 5:1, lens places, both ways up and both turns (\(sweepFailures) wrong)")

// MARK: The halo upright, outside the pill
let pill = up!.pillInArea!, haloSize = up!.area.size
check(abs(C.outside(CGPoint(x: pill.midX, y: pill.minY - 5), pill: pill) - 5) < 0.001
      && abs(C.outside(CGPoint(x: pill.maxX + 3, y: pill.midY), pill: pill) - 3) < 0.001
      && C.outside(CGPoint(x: pill.midX, y: pill.midY), pill: pill) < 0, "outside the outline: above, beside, inside")
check(pill.minX >= 0 && pill.maxX <= haloSize.width && pill.minY >= 0 && pill.maxY <= haloSize.height, "the pill inside the halo's area")
let halo = C.haloDots(size: haloSize, pill: pill)
check(halo.count > 50, "halo dots: a grid's worth (\(halo.count))")
check(halo.allSatisfy { C.outside($0.centre, pill: pill) - $0.radius >= C.clearance }, "no dot on or under the pill")
check(halo.allSatisfy { $0.centre.x > 0 && $0.centre.y > 0 && $0.centre.x < haloSize.width && $0.centre.y < haloSize.height && $0.band >= 0 },
      "every halo dot in the area")
check(halo.contains { $0.band == 0 } && Set(halo.map(\.band)).count <= 20, "bands from the outline, 20 at most")
let hn = halo.min { $0.band < $1.band }!, hf = halo.max { $0.band < $1.band }!
check(hn.radius > hf.radius && C.dotAlpha(hn.band) > C.dotAlpha(hf.band), "strongest at the outline, fading outward")
// Ripples: with no room below (the halo alone) exactly as before the room was filled: 6 rings, 24 pt in 24/7 s, steady.
let bare = C.haloRipples(below: haloSize.height - pill.maxY)
check(bare.travel == 24 && bare.count == 6 && abs(bare.period - 24.0 / 7) < 1e-9 && abs(bare.start - 1) < 1e-9,
      "no room below: the rings as before \(bare)")
for i in 0..<6 {
    check(abs(C.haloRipple(i, bare).out - (C.clearance + 4 * CGFloat(i))) < 0.0001
          && abs(C.haloRipple(i, bare).alpha - C.rippleAlpha * (1 - CGFloat(i) / 6)) < 0.0001, "no room below: ring \(i) as before")
}
// Filled: the rings run on down to the area's foot, steady near the pill, spreading apart on the way.
let fill = filled!, fillPill = fill.pillInArea!, below = fill.area.height - fillPill.maxY
for (room, rings) in [(below, 8), (CGFloat(7), 6), (CGFloat(120), 10), (CGFloat(500), 10)] {
    let plan = C.haloRipples(below: room)
    check(plan.count == rings, "\(room) below: \(rings) rings (\(plan.count))")
    check(room < 25.5 || abs(C.clearance + plan.travel - room) < 0.0001, "\(room) below: the rings reach the foot")
    check(C.haloRipple(0, plan).out == C.clearance && C.haloRipple(0, plan).alpha == C.rippleAlpha, "\(room) below: from just outside the pill")
    var gaps: [CGFloat] = []
    for i in 1..<plan.count {
        let a = C.haloRipple(i - 1, plan), b = C.haloRipple(i, plan)
        check(b.out > a.out && b.alpha < a.alpha && b.alpha > 0, "\(room) below: each pill-shaped ring farther out and fainter")
        gaps.append(b.out - a.out)
    }
    check(zip(gaps, gaps.dropFirst()).allSatisfy { $1 >= $0 - 0.0001 }, "\(room) below: spreading apart on the way \(gaps)")
    let first = plan.start * plan.travel / CGFloat(plan.period), last = (2 - plan.start) * plan.travel / CGFloat(plan.period)
    check(first <= C.haloRippleSpeed + 0.0001 && last <= C.haloRippleFastest + 0.0001 && plan.start > 0 && plan.start <= 1,
          "\(room) below: as fast as round the lens at the pill, 28 pt a second at most at the foot (\(first), \(last))")
    check(room > 150 || abs(first - C.haloRippleSpeed) < 0.0001, "\(room) below: as fast as round the lens near the pill")
    check(room > 150 || gaps[0] <= 6, "\(room) below: about as close as before near the pill (\(gaps[0]))")
    check(abs(C.haloRippleAlong(1, plan) - plan.travel) < 0.0001 && C.haloRippleAlong(0, plan) == 0, "\(room) below: the whole way in a period")
    // The timing handed to Core Animation is the same curve: a Bézier whose x is the time itself.
    let t = C.haloRippleTiming(plan)
    check(t.0 == 1 / 3 && t.2 == 2 / 3, "\(room) below: the timing's time steady")
    for k in 0...10 {
        let u = CGFloat(k) / 10, v = 1 - u
        let y = 3 * v * v * u * CGFloat(t.1) + 3 * v * u * u * CGFloat(t.3) + u * u * u
        check(abs(y * plan.travel - C.haloRippleAlong(u, plan)) < 0.01, "\(room) below: the timing at \(u)")
    }
}
check(below > 70 && below < 75, "the device's room under the pill (\(below))")
check(C.grown(pill, by: 3) == pill.insetBy(dx: -3, dy: -3), "a ring: the pill grown")
for (t, x, y, a) in [(0.0, pill.midX, pill.minY, -CGFloat.pi / 2), (0.25, pill.maxX, pill.midY, 0), (0.5, pill.midX, pill.maxY, CGFloat.pi / 2),
                     (0.75, pill.minX, pill.midY, CGFloat.pi), (1.0, pill.midX, pill.minY, -CGFloat.pi / 2)] {
    let at = C.around(pill, CGFloat(t))
    check(abs(at.point.x - x) < 0.01 && abs(at.point.y - y) < 0.01 && abs(cos(at.angle) - cos(a)) < 0.001 && abs(sin(at.angle) - sin(a)) < 0.001,
          "round the outline at \(t): \(at)")
}
check(C.around(pill, 0.05).point.x > pill.midX && C.around(pill, 0.95).point.x < pill.midX, "clockwise from the top: to the right first")
check(abs(C.around(pill, 1.25).point.x - C.around(pill, 0.25).point.x) < 0.01 && abs(C.around(pill, 1.25).point.y - C.around(pill, 0.25).point.y) < 0.01,
      "round again past a whole turn")
for i in 0..<40 {
    let at = C.around(pill, CGFloat(i) / 40)
    check(abs(C.outside(at.point, pill: pill)) < 0.01, "point \(i) on the outline")
    let out = CGPoint(x: at.point.x + 2 * cos(at.angle), y: at.point.y + 2 * sin(at.angle))
    check(abs(C.outside(out, pill: pill) - 2) < 0.01, "point \(i)'s direction outward")
}
check(near(C.outline(pill).boundingBoxOfPath, pill), "the outline: the pill's own bounds")
check(C.haloRayCount == 40 && C.haloRayMaximum(0) > C.haloRayMaximum(1) && C.haloRayMaximum(1) == C.haloRayMaximum(2)
      && C.haloRayMaximum(0) <= 14, "short rays round the outline, every third longer")
for i in 0..<C.haloRayCount {
    let l = C.haloRayLengths(i)
    check(l.allSatisfy { $0 > 0 && $0 <= 1.0001 } && abs((l.max() ?? 0) - 1) < 0.001 && abs(l.first! - l.last!) < 0.0001, "halo ray \(i)'s swing")
}
// Sun Rays: under the pill the rays pointing down run on into the room, never past its foot; the rest as before.
for i in 0..<C.haloRayCount {
    let at = C.around(C.grown(fillPill, by: C.rayGap), CGFloat(i) / CGFloat(C.haloRayCount))
    let reach = C.haloRayReach(i, angle: at.angle, below: below)
    check(reach >= C.haloRayMaximum(i) - 0.0001, "halo ray \(i): never shorter than before")
    check(sin(at.angle) > 0.01 || abs(reach - C.haloRayMaximum(i)) < 0.0001, "halo ray \(i): only those pointing down run on")
    check(at.point.y + reach * sin(at.angle) <= fill.area.height - C.haloRayFoot + 0.01, "halo ray \(i): its tip above the foot")
    check(abs(C.haloRayReach(i, angle: at.angle, below: haloSize.height - pill.maxY) - C.haloRayMaximum(i)) < 0.0001,
          "halo ray \(i): as before where nothing is below")
    let fade = C.haloRayFade(i, reach: reach)
    check(fade > 0 && fade <= 1 && abs(fade - min(1, C.haloRayMaximum(i) / reach)) < 0.0001, "halo ray \(i): solid for a short ray's length")
}
check(abs(C.haloRayReach(0, angle: .pi / 2, below: below) - (below - C.rayGap - C.haloRayFoot)) < 0.0001,
      "the ray straight down: to the foot less 2")
check(abs(C.haloRayReach(1, angle: .pi / 4, below: below) - (C.haloRayMaximum(1) + (below - C.rayGap - C.haloRayFoot - C.haloRayMaximum(1)) / 2)) < 0.0001,
      "a ray at 45°: half the run")
check(C.haloRayReach(0, angle: -.pi / 2, below: below) == C.haloRayMaximum(0) && C.haloRayReach(0, angle: 0, below: below) == C.haloRayMaximum(0)
      && C.haloRayReach(0, angle: .pi, below: below) == C.haloRayMaximum(0), "up, sideways: short")
check(C.haloRayReach(0, angle: .pi / 2, below: 3) == C.haloRayMaximum(0), "no room: short")
// Dots: the grid through all of it, fading from the pill; in layers a band each near it, the rest still in one.
let fillDots = C.haloDots(size: fill.area.size, pill: fillPill)
check(fillDots.allSatisfy { C.outside($0.centre, pill: fillPill) - $0.radius >= C.clearance }, "filled: no dot on or under the pill")
check(fillDots.contains { $0.centre.y > fill.area.height - C.dotSpacing } && fillDots.allSatisfy { $0.centre.y < fill.area.height },
      "filled: dots down to the foot")
for (size, dots) in [(haloSize, halo), (fill.area.size, fillDots),
                     (CGSize(width: 82, height: 664), C.haloDots(size: CGSize(width: 82, height: 664), pill: fillPill))] {
    let layers = C.dotLayers(dots)
    check(layers.reduce(0) { $0 + $1.dots.count } == dots.count && Set(layers.flatMap { $0.dots.map { "\($0.centre)" } }).count == dots.count,
          "\(size): every dot in one layer")
    check(layers.allSatisfy { l in l.dots.allSatisfy { l.frame.contains(CGRect(x: $0.centre.x - $0.radius, y: $0.centre.y - $0.radius, width: 2 * $0.radius, height: 2 * $0.radius)) } },
          "\(size): each dot inside its layer")
    check(layers.allSatisfy { $0.frame == $0.frame.integral && $0.frame.width <= size.width + 2 && $0.frame.height <= size.height + 2 },
          "\(size): whole points, no larger than the area")
    check(layers.allSatisfy { l in l.moves ? l.dots.allSatisfy { $0.band == l.band } && C.dotNearness(l.band) > 0
                                           : l.dots.allSatisfy { C.dotNearness($0.band) == 0 } && l.band == l.dots.map(\.band).min() },
          "\(size): a moving layer a band near the pill, the far ones still")
    check(layers.filter { !$0.moves }.count <= 1 && layers.count <= 18, "\(size): one still layer at most, 18 in all (\(layers.count))")
    check(Set(layers.filter(\.moves).map(\.band)).count == layers.filter(\.moves).count, "\(size): a band once")
}
check(C.dotLayers(fillDots).first { !$0.moves }.map { $0.frame.minY > fillPill.maxY + 40 && $0.frame.maxY <= fill.area.height + 1 } == true,
      "filled: the far dots, at the foot, one still layer \(C.dotLayers(fillDots).filter { !$0.moves }.map { ($0.band, $0.frame) })")
check(C.dotLayers(fillDots).filter(\.moves).allSatisfy { $0.frame.height < fill.area.height || $0.band > 8 },
      "filled: the bands near the pill only as large as they are")
check(C.batteryOut - C.ringWidth / 2 >= C.clearance, "the battery's outline clear of the pill")
check(pill.minX - C.batteryOut - C.ringWidth / 2 >= 0, "the battery's outline inside the area beside the pill")

// MARK: The shapes, clear of the lens (on its side)
for p in [sd, turned].compactMap({ $0 }) {
    let rl = p.lensRadius
    check(C.rippleStart(lensRadius: rl) >= rl + C.clearance && C.ripple(0, lensRadius: rl).radius == C.rippleStart(lensRadius: rl),
          "ripples start clear of the lens")
    for i in 1..<C.rippleCount {
        check(C.ripple(i, lensRadius: rl).radius > C.ripple(i - 1, lensRadius: rl).radius
              && C.ripple(i, lensRadius: rl).alpha < C.ripple(i - 1, lensRadius: rl).alpha && C.ripple(i, lensRadius: rl).alpha > 0,
              "each ring farther out and fainter")
    }
    let dots = C.dots(size: p.area.size, centre: p.centre, lensRadius: rl)
    check(dots.count > 100, "dots: a grid's worth (\(dots.count))")
    check(dots.allSatisfy { hypot($0.centre.x - p.centre.x, $0.centre.y - p.centre.y) - $0.radius >= rl + C.clearance },
          "no dot over the lens")
    check(dots.allSatisfy { $0.centre.x > 0 && $0.centre.y > 0 && $0.centre.x < p.area.width && $0.centre.y < p.area.height && $0.radius > 0 && $0.band >= 0 },
          "every dot in the area")
    check(Set(dots.map(\.band)).count <= 20, "a layer a band, 20 at most (\(Set(dots.map(\.band)).count))")
    let near = dots.min { $0.band < $1.band }!, far = dots.max { $0.band < $1.band }!
    check(near.radius > far.radius && C.dotAlpha(near.band) > C.dotAlpha(far.band), "larger and brighter near the lens")
    check(C.rayGap >= C.clearance && C.rayMaximum(0) > C.rayMaximum(1) && C.rayMaximum(1) == C.rayMaximum(2), "rays clear of the lens; every third longer")
    check(C.ringRadius(lensRadius: rl) - C.ringWidth / 2 >= rl + C.clearance, "the battery's ring clear of the lens")
    check(C.ringRadius(lensRadius: rl) + C.ringWidth / 2 <= min(p.centre.x, p.centre.y, p.area.width - p.centre.x, p.area.height - p.centre.y),
          "the battery's ring inside the area")
}
for band in 0..<20 {
    let o = C.dotOpacities(band)
    check(o.count == 13 && abs((o.max() ?? 0) - 1) < 0.001 && (o.min() ?? 0) > 0 && abs(o.first! - o.last!) < 0.0001, "band \(band)'s wave: a crest of 1, a loop")
    let phase = C.dotPhase(band, lensRadius: 18.5)
    check(phase >= 0 && phase < C.dotPeriod, "band \(band)'s phase within its period")
}
check(C.dotPhase(0, lensRadius: 18.5) != C.dotPhase(3, lensRadius: 18.5), "the wave runs outward")
check(abs(C.dotPeriod - 2 * Double.pi / 2.2) < 0.0001 && abs(C.ripplePeriod - 54.0 / 7) < 0.0001 && C.rippleCount == 6,
      "the mockup's motion")
check(C.rayCount == 36 && abs(C.rayTurn - 2 * Double.pi / 0.06) < 0.001 && abs(C.rayPeriod - 2 * Double.pi / 1.4) < 0.0001, "the mockup's rays")
for i in 0..<C.rayCount {
    let l = C.rayLengths(i)
    check(l.allSatisfy { $0 > 0 && $0 <= 1.0001 } && abs((l.max() ?? 0) - 1) < 0.001 && abs(l.first! - l.last!) < 0.0001, "ray \(i)'s swing")
    check(C.rayPhase(i) >= 0 && C.rayPhase(i) < C.rayPeriod, "ray \(i)'s phase within its period")
    check(C.rayAlpha(i) == (i % 3 == 0 ? 0.95 : 0.5), "ray \(i)'s brightness")
}

// MARK: The Mac Battery
// The colours are iOS's at every level (Noah, 2026-12-22): red at 20% and under, green above it and on power, yellow in
// the Mac's Low Power Mode.
for p in 0...100 {
    let onBattery = C.tint(MacBattery(percent: p)), onPower = C.tint(MacBattery(percent: p, charging: true))
    check(onBattery == (p <= 20 ? .red : .green), "\(p)% on its battery: \(onBattery)")
    check(onPower == .green, "\(p)% on power: green, whatever the level")
    check(C.tint(MacBattery(percent: p, lowPower: true)) == .yellow
          && C.tint(MacBattery(percent: p, charging: true, lowPower: true)) == .yellow, "\(p)% in Low Power Mode: yellow, on power too")
}
check(C.lowPercent == 20 && C.tint(.noBattery) == .green, "20% is low; no battery is no warning")
check(C.fill(57) == 0.57 && C.fill(0) == 0 && C.fill(100) == 1 && C.fill(130) == 1 && C.fill(-5) == 0, "the ring is the level")
check(C.Copy.percent(57) == "57%", "the percent")
check(C.Copy.value(.macBattery, battery: charging) == "Mac Battery, 57 percent, charging"
      && C.Copy.value(.macBattery, battery: some) == "Mac Battery, 57 percent" && C.Copy.value(.dots, battery: charging) == "Dots",
      "VoiceOver's value")
check(C.Copy.value(.macBattery, battery: MacBattery(percent: 57, lowPower: true)) == "Mac Battery, 57 percent, Low Power Mode"
      && C.Copy.value(.macBattery, battery: MacBattery(percent: 9, charging: true, lowPower: true)) == "Mac Battery, 9 percent, charging, Low Power Mode",
      "VoiceOver hears what the yellow says")
check(C.Copy.footnote(mac: "Studio", batteryOffered: true).contains("Studio’s charge")
      && !C.Copy.footnote(mac: "Studio", batteryOffered: false).contains("Studio"), "the footnote")
check(C.Copy.footnote(mac: "Studio", batteryOffered: true).hasPrefix("On the cover") && !C.Copy.footnote(mac: "Studio", batteryOffered: true).contains("Island")
      && C.Copy.footnote(mac: "Studio", batteryOffered: true, island: true).hasPrefix("Sill draws around the Dynamic Island. With the iPhone sideways, swipe")
      && C.Copy.footnote(mac: "Studio", batteryOffered: true, island: true).hasSuffix("Studio’s charge.")
      && !C.Copy.footnote(mac: "Studio", batteryOffered: false, island: true).contains("cover"), "the footnote on an iPhone with a Dynamic Island: its own words")

// MARK: The wire
let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
func json<T: Encodable>(_ v: T) -> String { String(data: try! enc.encode(v), encoding: .utf8)! }
check(json(MacBattery(percent: 57, charging: true)) == #"{"charging":true,"percent":57}"#, "57%, charging")
check(json(MacBattery(percent: 57, charging: false)) == #"{"percent":57}"# && json(MacBattery(percent: 57)) == #"{"percent":57}"#,
      "not charging: left out")
check(json(MacBattery.noBattery) == "{}" && json(MacBattery(percent: nil, charging: true)) == "{}", "no battery: {}")
check(json(MacBattery(percent: 57, charging: true, lowPower: true)) == #"{"charging":true,"lowPower":true,"percent":57}"#
      && json(MacBattery(percent: 57, lowPower: false)) == #"{"percent":57}"# && json(MacBattery(percent: nil, lowPower: true)) == "{}",
      "Low Power Mode said only while it is on, and never without a battery")
// A device from before Low Power Mode was said reads the rest and skips it; a Mac from before it reads as off.
struct Before: Codable, Equatable { var percent: Int?; var charging: Bool? }
check(try! JSONDecoder().decode(Before.self, from: enc.encode(MacBattery(percent: 57, charging: true, lowPower: true))) == Before(percent: 57, charging: true),
      "an older device skips lowPower")
check(try! JSONDecoder().decode(MacBattery.self, from: Data(#"{"percent":57}"#.utf8)).lowPower == nil, "an older Mac: not in Low Power Mode as far as known")
check(MacBattery(percent: 140).percent == 100 && MacBattery(percent: -3).percent == 0, "kept within 0 to 100")
for b in [MacBattery(percent: 57, charging: true), MacBattery(percent: 3), MacBattery(percent: 3, lowPower: true), .noBattery] {
    check(try! JSONDecoder().decode(MacBattery.self, from: enc.encode(b)) == b, "round trip: \(b)")
}
var list = WindowList(macName: "Mac", windows: [], active: .desktop)
check(!json(list).contains("macBattery"), "a list without it says nothing (as every host before)")
list.macBattery = MacBattery(percent: 9, charging: true)
let back = try! JSONDecoder().decode(WindowList.self, from: enc.encode(list))
check(back.macBattery == MacBattery(percent: 9, charging: true) && json(list).contains(#""macBattery":{"charging":true,"percent":9}"#),
      "a list's battery, there and back")
list.macBattery = .noBattery
check(try! JSONDecoder().decode(WindowList.self, from: enc.encode(list)).macBattery == MacBattery.noBattery, "a list's no battery, there and back")
struct OlderList: Decodable { var macName: String; var windows: [WindowInfo] }
check((try? JSONDecoder().decode(OlderList.self, from: enc.encode(list)))?.macName == "Mac", "an older device's list skips it")
check((try? JSONDecoder().decode(MacBattery.self, from: Data(#"{"percent":50,"later":1}"#.utf8)))?.percent == 50, "a later field skipped")
check(MacBattery.reading(present: true, current: 57, maximum: 100, charging: true) == MacBattery(percent: 57, charging: true), "a reading")
check(MacBattery.reading(present: true, current: 57, maximum: 100, charging: false, lowPower: true) == MacBattery(percent: 57, lowPower: true)
      && MacBattery.reading(present: false, current: 57, maximum: 100, charging: false, lowPower: true) == .noBattery, "a reading in Low Power Mode")
check(MacBattery.reading(present: true, current: 4, maximum: 7, charging: nil) == MacBattery(percent: 57)
      && MacBattery.reading(present: true, current: 2, maximum: 3, charging: false) == MacBattery(percent: 67), "a reading's percent, rounded")
check(MacBattery.reading(present: false, current: 57, maximum: 100, charging: true) == .noBattery
      && MacBattery.reading(present: true, current: 57, maximum: 0, charging: false) == .noBattery
      && MacBattery.reading(present: true, current: nil, maximum: 100, charging: false) == .noBattery, "no battery, or no sense: none")
check(MacBattery.test("57") == .some(MacBattery(percent: 57)) && MacBattery.test("57,charging") == .some(MacBattery(percent: 57, charging: true))
      && MacBattery.test(" 8 , Charging") == .some(MacBattery(percent: 8, charging: true)), "the test hook's words")
check(MacBattery.test("57,lowpower") == .some(MacBattery(percent: 57, lowPower: true))
      && MacBattery.test("57,charging,lowpower") == .some(MacBattery(percent: 57, charging: true, lowPower: true))
      && MacBattery.test("57,lowpower,charging") == nil, "the test hook's Low Power Mode")
check(MacBattery.test("none") == .some(MacBattery.noBattery) && MacBattery.test("unknown") == .some(nil), "none and unknown")
check(MacBattery.test("101") == nil && MacBattery.test("-1") == nil && MacBattery.test("57,full") == nil && MacBattery.test("") == nil
      && MacBattery.test("57,charging,x") == nil && MacBattery.test("x") == nil, "anything else does not parse")

// The bolt whenever the Mac is on power (Noah, 2026-12-20: "Mac is at 100 and charging but no charging icon shown").
check(MacBatteryWatch.onPower([kIOPSIsChargingKey: true, kIOPSPowerSourceStateKey: kIOPSACPowerValue]), "charging on power: the bolt")
check(MacBatteryWatch.onPower([kIOPSIsChargingKey: false, kIOPSPowerSourceStateKey: kIOPSACPowerValue])
      && MacBatteryWatch.onPower([kIOPSPowerSourceStateKey: kIOPSACPowerValue]), "full on its charger: the bolt")
check(!MacBatteryWatch.onPower([kIOPSIsChargingKey: false, kIOPSPowerSourceStateKey: kIOPSBatteryPowerValue])
      && !MacBatteryWatch.onPower([kIOPSPowerSourceStateKey: kIOPSBatteryPowerValue]) && !MacBatteryWatch.onPower([:]),
      "on its battery: none")
check(MacBatteryWatch.onPower([kIOPSIsChargingKey: true]), "charging, the source unsaid: the bolt")

// MARK: The host's watch: a test host's steps, only a change sent
check(MacBatteryWatch.testSteps("57;none;unknown")?.count == 3 && MacBatteryWatch.testSteps("57;x") == nil && MacBatteryWatch.testSteps("") == nil,
      "SILL_TEST_BATTERY's steps")
let quiet = MacBatteryWatch(testHost: false, environment: ["SILL_TEST_BATTERY": "57"]) { _ in }
check(quiet.testLine == nil, "the hook only on a test host")
check(MacBatteryWatch(testHost: true, environment: ["SILL_TEST_BATTERY": "57,x"]) { _ in }.testLine?.contains("ignored") == true, "a hook that does not parse: said")
final class Box: @unchecked Sendable { var words: [MacBattery?] = []; let lock = NSLock() }
let got = Box()
let watch = MacBatteryWatch(testHost: true, environment: ["SILL_TEST_BATTERY": "57;57;58,charging;58,charging;none;unknown;unknown;9"],
                            stepSeconds: 0.02) { word in got.lock.lock(); got.words.append(word); got.lock.unlock() }
check(watch.testLine?.hasPrefix("TEST: ") == true, "a test host's line")
watch.start()
Thread.sleep(forTimeInterval: 0.6)
got.lock.lock()
let said = got.words
got.lock.unlock()
check(said == [MacBattery(percent: 57), MacBattery(percent: 58, charging: true), .noBattery, nil, MacBattery(percent: 9)],
      "each change handed on once, a repeat never: \(said)")

// MARK: iOS's disc at the cover's camera, while a dot shows (Noah, 2026-12-23: "make the picture smaller so that it doesn't
// overlap in portrait and landscape"; next/row-toggles/noah-*.jpg)
let boxUp = r(384, 0, 82, 84), boxSide = r(0, 0, 84, 82), lensTurned = r(611.7, 399.7, 37, 37)
let discUp = C.disc([lensUp, boxUp], screen: screenUp), discSide = C.disc([lensSide, boxSide], screen: screenSide)
check(near(discUp, r(395.7, 25.3, 45, 66.09), 0.02) && near(discSide, r(25.3, 25.3, 45, 66.09), 0.02),
      "down from the lens both ways up, to 87.4 as measured, and 4 pt: \(String(describing: discUp)) \(String(describing: discSide))")
check(near(C.disc([lensTurned, r(594, 384, 84, 82)], screen: screenSide), r(607.7, 374.61, 45, 87.18), 0.02), "the other way round: as far up as down")
check(C.disc(nil, screen: screenUp) == nil && C.disc([lensUp], screen: screenUp) == nil, "no camera read: no disc")
// Full Screen: the Virtual Desktop sized to the space, and the shapes of the table.
let vdUp = CGSize(width: 1398, height: 1810), vdSide = CGSize(width: 2034, height: 1174)
let vdUpNow = C.fullScreenPicture(roomsUp, video: vdUp, disc: discUp), vdSideNow = C.fullScreenPicture(roomsSide, video: vdSide, disc: discSide)
check(near(vdUpNow, r(6.43, 91.39, 453.13, 586.61), 0.1), "upright: the Virtual Desktop's picture under the disc, in the middle, 0.972 of its size: \(vdUpNow)")
check(near(vdSideNow, r(14.48, 91.39, 649.04, 374.61), 0.1), "on its side: the same, 0.957: \(vdSideNow)")
for (shape, rooms) in [(vdUp, roomsUp), (vdSide, roomsSide)] {
    check(C.fullScreenPicture(rooms, video: shape, disc: nil) == C.fullScreenPicture(rooms, video: shape), "no disc: the regular, largest size")
}
check(C.fullScreenPicture(roomsUp, video: shapes[0].1, disc: discUp) == C.fullScreenPicture(roomsUp, video: shapes[0].1)
      && C.fullScreenPicture(roomsSide, video: shapes[2].1, disc: discSide) == C.fullScreenPicture(roomsSide, video: shapes[2].1),
      "a picture the disc does not reach (16:9 upright, 4:3 beside the camera) stays as it is")
let wide = C.fullScreenPicture(roomsSide, video: shapes[1].1, disc: discSide)
check(near(wide, r(0, 91.39, 678, 290.57), 0.02), "21:9 on its side: moved 4 pt down, no smaller: \(wide)")
check(near(C.fullScreenPicture(roomsSide, video: .zero, disc: discSide), r(0, 91.39, 678, 374.61), 0.02), "no picture yet: the room under the disc")
// With the controls: on its side the panel is edge to edge under the bar (78 pt), upright it is beside the column.
let barPanel = r(0, 78, 678, 388)
check(abs(C.discInset(panel: barPanel, video: CGSize(width: 1608, height: 1000), disc: discSide) - 13.39) < 0.02, "under the bar: 13.4 pt lower")
check(abs(C.discInset(panel: barPanel, video: .zero, disc: discSide) - 13.39) < 0.02, "no picture yet: as one that fills the panel")
check(abs(C.discInset(panel: barPanel.offsetBy(dx: -84, dy: 0), video: vdSide, disc: discSide?.offsetBy(dx: -84, dy: 0)) - 13.39) < 0.02, "in the reader's own space")
check(C.discInset(panel: barPanel, video: vdSide, disc: nil) == 0, "no disc: 0")
check(C.discInset(panel: barPanel, video: CGSize(width: 1200, height: 1600), disc: discSide) == 0, "a tall window in the middle, clear of it: 0")
check(C.discInset(panel: r(8, 8, 366, 229), video: CGSize(width: 1600, height: 1000), disc: discUp) == 0, "upright with the controls the picture is beside the column: 0")
check(C.discInset(panel: r(8, 86, 578, 372), video: vdSide, disc: C.disc([lensTurned, r(594, 384, 84, 82)], screen: screenSide)) == 0, "the other way round, beside it: 0")
check(C.discInset(panel: r(0, 78, 678, 388), video: vdSide, disc: r(300, 420, 45, 45)) == 0, "never down to a disc in the lower half")
// The sweep of above, with the disc: never under it or the hole, its shape, on the screen, no larger than at rest, only as small as
// the room under the disc makes it, and untouched where the disc does not reach it.
var discFailures = 0
for ratio in stride(from: 0.2, through: 5.0, by: 0.05) {
    let shape = CGSize(width: 1000 * ratio, height: 1000)
    for (rooms, lens, box) in [(roomsUp, lensUp, boxUp), (roomsSide, lensSide, boxSide), (roomsTurned, lensTurned, r(594, 384, 84, 82))] {
        let sc = rooms.screen, d = C.disc([lens, box], screen: sc)!
        let rest = C.fullScreenPicture(rooms, video: shape), p = C.fullScreenPicture(rooms, video: shape, disc: d)
        var ok = !onHole(p, d) && !onHole(p, rooms.hole) && abs(p.width / p.height - ratio) < 0.001 && p.minX >= -0.001 && p.minY >= -0.001
            && p.maxX <= sc.maxX + 0.001 && p.maxY <= sc.maxY + 0.001 && p.width <= rest.width + 0.001 && p.width >= rest.width * 0.95
        if !onHole(rest, d) { ok = ok && p == rest }
        if !ok { discFailures += 1; print("  disc: \(ratio) on \(sc.size): \(p), at rest \(rest)") }
    }
}
check(discFailures == 0, "the disc: every shape clear of it, in every way of holding the cover")

// MARK: Round a Dynamic Island (Noah, 2026-12-26; docs/steps/2026-12-26-camera-island.md)
typealias I = CameraIsland
func region(_ frame: CGRect, _ t: CGFloat = 0, _ l: CGFloat = 0, _ b: CGFloat = 0, _ tr: CGFloat = 0) -> I.Region { I.Region(frame: frame, top: t, leading: l, bottom: b, trailing: tr) }
func island(_ regions: [I.Region], _ size: CGSize, kept: I.Rest? = nil) -> CameraIsland? { I.now(regions, size: size, kept: kept, last: nil, lastSize: nil).island }
let m: CGFloat = 34.0 / 3, long: CGFloat = 376.0 / 3, thick: CGFloat = 110.0 / 3     // iOS's margin, the island (125.3×36.7)
let p17 = CGSize(width: 402, height: 874), s17 = CGSize(width: 874, height: 402)
// What an iPhone 17 reported on iOS 27 in the simulator, with the status bar's band beside it.
let up17 = [region(r(0, 0, 402, 62)), region(r(127, 0, 148, 62), 14, m, m, m)]
let is17 = island(up17, p17)
check(is17?.edge == .top && near(is17?.frame, r((402 - long) / 2, 14, long, thick), 0.05) && abs((is17?.depth ?? 0) - 62) < 0.01 && is17?.busy == false,
      "an iPhone 17 upright: 125.3×36.7, 14 from the top: \(String(describing: is17))")
// A quarter turn either way.
let lead17 = [region(r(0, 127, 62, 148), m, 14, m, m)], trail17 = [region(r(812, 127, 62, 148), m, m, m, 14)]
check(island(lead17, s17)?.edge == .leading && near(island(lead17, s17)?.frame, r(14, (402 - long) / 2, thick, long), 0.05), "sideways, the island at the left")
check(island(trail17, s17)?.edge == .trailing && near(island(trail17, s17)?.frame, r(874 - 14 - thick, (402 - long) / 2, thick, long), 0.05)
      && abs((island(trail17, s17)?.depth ?? 0) - 62) < 0.01, "sideways, the island at the right")
// Nothing that is not one: no word of iOS, the status bar's band, a notch, an iPad's band and window controls, the Duo's cameras.
let pad = CGSize(width: 744, height: 1133)
for (what, regions, size) in [("nothing read", [], p17), ("the status bar alone", [region(r(0, 0, 402, 62))], p17),
                              ("a notch", [region(r(114, 0, 162, 33.6))], CGSize(width: 390, height: 844)),
                              ("a notch with margins", [region(r(103, 0, 184, 45), 0, 11, 11, 11)], CGSize(width: 390, height: 844)),
                              ("a notch sideways", [region(r(0, 114, 33.6, 162))], CGSize(width: 844, height: 390)),
                              ("an iPad's band", [region(r(0, 0, 744, 32))], pad), ("window controls", [region(r(12, 12, 60, 32))], pad),
                              ("the Duo's camera", [region(lensUp), region(r(384, 0, 82, 84))], upright), ("on its side", [region(lensSide), region(r(0, 0, 84, 82))], side),
                              ("the Duo's inner camera", [region(r(21, 215.7, 37, 58))], CGSize(width: 669, height: 951)),
                              ("the same sideways", [region(r(677.3, 21, 58, 37))], CGSize(width: 951, height: 669)),
                              ("no margins said: at the edge", [region(r(127, 0, 148, 62))], p17), ("no size", up17, .zero)] as [(String, [I.Region], CGSize)] {
    check(island(regions, size) == nil, "\(what): no island, nothing drawn")
}
// By its thickness and its shape alone: each of these is where an island is, clear of the edge and in its middle.
for (what, w, h) in [("a short bar, too thin", 60, 20), ("a bar, too thick", 200, 60), ("a circle, a camera's", 37, 37), ("a square with round corners, nearly", 60, 36)] as [(String, CGFloat, CGFloat)] {
    check(island([region(r((402 - w) / 2 - m, 0, w + 2 * m, 14 + h + m), 14, m, m, m)], p17) == nil, "\(what): no island upright")
    check(island([region(r(0, (402 - w) / 2 - m, 14 + h + m, w + 2 * m), m, 14, m, m)], s17) == nil, "\(what): no island sideways")
}
check(!C.offers(duo: false, island: nil) && C.offers(duo: true, island: nil) && C.offers(duo: false, island: is17), "Settings' group: the Duo, and an iPhone with an island")
// Every size of screen an iPhone with one has, and a smaller island than any so far known here.
let phones: [(w: CGFloat, h: CGFloat, inset: CGFloat, length: CGFloat)] = [(393, 852, 59, long), (430, 932, 59, long), (402, 874, 62, long), (440, 956, 62, long),
                                                                            (420, 912, 68, long), (402, 874, 62, 82), (375, 812, 59, long)]
/// Every dot whole inside the area, and another as far on the other side of the pill's middle, both ways.
func even(_ dots: [C.Dot], _ size: CGSize, _ pill: CGRect) -> Bool {
    func key(_ x: CGFloat, _ y: CGFloat) -> String { "\(Int((x * 10).rounded())) \(Int((y * 10).rounded()))" }
    let all = Set(dots.map { key($0.centre.x - pill.midX, $0.centre.y - pill.midY) })
    let room = (x: min(pill.midX, size.width - pill.midX) - 8, y: min(pill.midY, size.height - pill.midY) - 8)
    return dots.allSatisfy { d in
        let x = d.centre.x - pill.midX, y = d.centre.y - pill.midY
        return CGRect(origin: .zero, size: size).contains(CGRect(x: d.centre.x - d.radius, y: d.centre.y - d.radius, width: 2 * d.radius, height: 2 * d.radius))
            && (abs(x) > room.x || abs(y) > room.y || (all.contains(key(-x, y)) && all.contains(key(x, -y))))
    }
}
for p in phones {
    let name = "\(Int(p.w))×\(Int(p.h)), \(Int(p.length)) long", gap = p.inset - m - thick, foot: CGFloat = 21
    let upSize = CGSize(width: p.w, height: p.h), sideSize = CGSize(width: p.h, height: p.w)
    let u = island([region(r((p.w - p.length) / 2 - m, 0, p.length + 2 * m, p.inset), gap, m, m, m)], upSize)
    check(near(u?.frame, r((p.w - p.length) / 2, gap, p.length, thick), 0.05), "\(name): the island upright")
    let place = C.placement(island: u, screen: upSize, safe: 0, foot: 34, pictureTop: p.inset + 8, fullScreen: false)
    check(near(place?.area, r((p.w - p.length) / 2 - 20, 0, p.length + 40, p.inset + 8), 0.05), "\(name): upright from the top to the picture, 20 each side")
    check(place?.halo == .lying && place?.swipes == [] && place?.words == nil, "\(name): upright no swipe, no words")
    check(C.placement(island: u, screen: upSize, safe: 0, foot: 34, pictureTop: p.inset + 8, fullScreen: true) == nil, "\(name): nothing in Full Screen")
    if let place, let pill = place.pillInArea {
        let ring = C.outline(C.grown(pill, by: C.batteryOut)).boundingBoxOfPath.insetBy(dx: -C.ringWidth / 2, dy: -C.ringWidth / 2)
        check(CGRect(origin: .zero, size: place.area.size).contains(ring), "\(name): the battery's ring whole upright")
        let st = C.standing(size: place.area.size, pill: pill)
        check(st.pill.height > st.pill.width && CGRect(origin: .zero, size: st.size).contains(st.pill), "\(name): turned to stand for the halo")
        let dots = C.haloDots(size: st.size, pill: st.pill, centred: true)
        check(even(dots, st.size, st.pill), "\(name): the grid the same either side of the island, no dot cut")
        check(dots.count > 60 && dots.allSatisfy { C.outside($0.centre, pill: st.pill) - $0.radius >= C.clearance }, "\(name): dots clear of the island")
        // Turned back, a dot is as far from the island as it was: the turn is the drawing's (-90 degrees).
        check(dots.allSatisfy { d in
            let q = CGPoint(x: d.centre.y, y: place.area.height - d.centre.x)
            let rho = pill.height / 2, x = min(max(q.x, pill.minX + rho), pill.maxX - rho)
            return abs(hypot(q.x - x, q.y - pill.midY) - rho - C.outside(d.centre, pill: st.pill)) < 0.01 && CGRect(origin: .zero, size: place.area.size).contains(q)
        }, "\(name): the turn puts it back round the island")
        check(place.beyond == C.pillGap && C.rayGap + (0..<C.haloRayCount).map { C.haloRayReach($0, angle: .pi / 2, below: place.beyond) }.max()! <= C.islandSide,
              "\(name): the rays end before iOS's clock and signs")
    }
    for edge in [I.Edge.leading, .trailing] {
        let x = edge == .leading ? 0 : p.h - p.inset
        let s = island([region(r(x, (p.w - p.length) / 2 - m, p.inset, p.length + 2 * m), m, edge == .leading ? gap : m, m, edge == .leading ? m : gap)], sideSize)
        check(s?.edge == edge, "\(name): the island at the \(edge)")
        let place = C.placement(island: s, screen: sideSize, safe: p.inset, foot: foot, pictureTop: nil, fullScreen: false)
        check(near(place?.area, r(x, 0, p.inset, p.w), 0.05) && place?.halo == .both, "\(name): the \(edge) strip, its whole height")
        check(C.placement(island: s, screen: sideSize, safe: p.inset, foot: foot, pictureTop: nil, fullScreen: true) == nil, "\(name): nothing in Full Screen sideways")
        guard let place, let pill = place.pillInArea else { continue }
        check(place.words.map { $0.minY >= place.pill!.maxY + C.batteryOut + C.ringWidth / 2 && $0.maxY <= p.w - foot && $0.height == 56 && $0.width == p.inset } == true,
              "\(name): the percent under the island, over the home bar")
        check(place.swipes?.count == 2 && place.swipes!.allSatisfy { z in
            z.height >= 44 && z.minY >= 0 && z.maxY <= p.w - foot && z.width == place.area.width && (z.maxY <= pill.minY - 40 || z.minY >= pill.maxY + 40)
        }, "\(name): swipes above and below the island alone, clear of the home bar: \(String(describing: place.swipes))")
        check(abs(place.beyond - (p.w - p.length) / 2) < 0.01, "\(name): the style runs on to the strip's ends")
        for i in 0..<C.haloRayCount {
            let at = C.around(C.grown(pill, by: C.rayGap), CGFloat(i) / CGFloat(C.haloRayCount)), reach = C.haloRayReach(i, angle: at.angle, below: place.beyond, both: true)
            let tip = CGPoint(x: at.point.x + reach * cos(at.angle), y: at.point.y + reach * sin(at.angle))
            check(tip.y >= 0 && tip.y <= place.area.height && reach >= C.haloRayMaximum(i) - 0.001, "\(name): ray \(i) ends inside the strip")
            check(abs(reach - C.haloRayReach(i, angle: -at.angle, below: place.beyond, both: true)) < 0.001, "\(name): ray \(i) as long upwards as downwards")
        }
        let dots = C.haloDots(size: place.area.size, pill: pill, centred: true)
        check(even(dots, place.area.size, pill), "\(name): the grid the same either side sideways, no dot cut")
        check(dots.allSatisfy { C.outside($0.centre, pill: pill) - $0.radius >= C.clearance }, "\(name): dots clear of it sideways")
    }
}
// The Duo's halo as it was: down from its pill to the area's foot, all of it a swipe's.
check(up?.halo == .down && up?.swipes == nil && filled.map { abs($0.beyond - ($0.area.height - $0.pillInArea!.maxY)) < 0.001 } == true && sd?.beyond == 0, "the Duo's own places unchanged")
check(C.haloRayReach(30, angle: -.pi / 2, below: 100) == C.haloRayMaximum(30), "on the Duo no ray runs on upwards")
// Never over the controls, nor where the island would not fit; the picture's top not known: to the end of iOS's band.
let l17 = island(lead17, s17)
check(C.placement(island: l17, screen: s17, safe: 50, foot: 21, pictureTop: nil, fullScreen: false) == nil, "a strip too narrow for the ring: nothing")
check(C.placement(island: l17, screen: s17, safe: 58, foot: 21, pictureTop: nil, fullScreen: false)?.area.width == 58, "never wider than the safe area: the controls start there")
check(C.placement(island: l17, screen: p17, safe: 62, foot: 21, pictureTop: nil, fullScreen: false) == nil && C.placement(island: is17, screen: s17, safe: 62, foot: 21, pictureTop: nil, fullScreen: false) == nil,
      "read before a turn: nothing till it is read again")
check(C.placement(island: is17, screen: p17, safe: 0, foot: 34, pictureTop: nil, fullScreen: false)?.area.height == 62 && C.placement(island: is17, screen: p17, safe: 0, foot: 34, pictureTop: 40, fullScreen: false) == nil,
      "upright without the picture's top: iOS's band; a picture over the island's foot: nothing")
check(C.placement(island: nil, screen: p17, safe: 0, foot: 34, pictureTop: 70, fullScreen: false) == nil, "no island: nothing")
// Who sees what (Noah, 2026-12-27: "if an iPhone has a dynamic island, it should default to using the Mac battery. If the Mac doesn't have
// a battery, then it should default to Dots"; "a notch or something, then obviously that would be none"), as the screen asks it.
func seen(_ raw: String?, _ battery: MacBattery?, island: CameraIsland?) -> C.Style? {
    guard C.offers(duo: false, island: island),
          C.placement(island: island, screen: p17, safe: 0, foot: 34, pictureTop: 70, fullScreen: false) != nil else { return nil }
    return C.shown(C.stored(raw), battery: battery)
}
let notched = island([region(r(103, 0, 184, 45), 0, 11, 11, 11)], CGSize(width: 390, height: 844)), noIsland = island([], CGSize(width: 375, height: 667))
check(seen(nil, some, island: is17) == .macBattery && seen(nil, charging, island: is17) == .macBattery && seen(nil, MacBattery(percent: 0), island: is17) == .macBattery,
      "an island, never chose, a Mac with a battery: the Mac Battery")
check(seen(nil, noBattery, island: is17) == .dots, "…a Mac without a battery: Dots")
check(seen(nil, none, island: is17) == .dots, "…an older Mac, which does not say: Dots")
for b in batteries {
    for raw in [nil] + C.Style.allCases.map(\.rawValue) {
        check(seen(raw, b, island: notched) == nil && seen(raw, b, island: noIsland) == nil, "a notch or no island: no style, whatever is kept (\(raw ?? "nothing"))")
    }
    for style in C.Style.allCases where C.offered(battery: b).contains(style) { check(seen(style.rawValue, b, island: is17) == style, "round an island a choice is kept: \(style)") }
}
check(seen("macBattery", noBattery, island: is17) == .dots && seen("macBattery", some, island: is17) == .macBattery, "the Mac Battery chosen, a Mac without one between: Dots there, then the choice again")
// Whoever used it before sees what they saw. An iPhone Duo with nothing chosen showed Dots until the start changed; one that ran a build with the
// new start (it holds the setup's word) showed the Mac Battery; a new one starts on it.
check(C.settledKey == "SillCameraCornerSettled" && C.settledKey != C.key, "settled once, under its own key")
check(C.sawDots(raw: nil, settled: false, savedMac: true, setUp: false), "a Duo that streamed before, nothing chosen: it saw Dots, and keeps them")
check(!C.sawDots(raw: nil, settled: false, savedMac: false, setUp: false), "a new Duo: the Mac Battery")
check(!C.sawDots(raw: nil, settled: false, savedMac: true, setUp: true), "one that showed the Mac Battery already: the Mac Battery")
check(!C.sawDots(raw: nil, settled: true, savedMac: true, setUp: false), "settled before (a new one's next launch): the Mac Battery")
for style in C.Style.allCases { check(!C.sawDots(raw: style.rawValue, settled: false, savedMac: true, setUp: false), "a choice is never written over: \(style)") }
for b in batteries { check(C.shown(C.stored(C.Style.dots.rawValue), battery: b) == .dots, "Dots kept so shows with every Mac, as it did") }
// With an app's thing on it iOS reports it larger: the style stays, a swipe is off, and it is over with the thing.
let grownUp = [region(r(402 / 2 - 230 / 2 - m, 0, 230 + 2 * m, 62), 14, m, m, m)]
let now1 = I.now(up17, size: p17, kept: nil, last: nil, lastSize: nil)
let now2 = I.now(grownUp, size: p17, kept: now1.rest, last: now1.island, lastSize: p17)
check(now2.island?.frame == now1.island?.frame && now2.island?.busy == true && now2.rest == now1.rest, "a timer on it: where it was, busy")
check(I.now(up17, size: p17, kept: now2.rest, last: now2.island, lastSize: p17).island == now1.island, "…and at rest again")
let oneEnd = [region(r(138.33 - m, 0, 160 + 2 * m, 62), 14, m, m, m)]
check(I.now(oneEnd, size: p17, kept: now1.rest, last: now1.island, lastSize: p17).island.map { $0.busy && $0.frame == now1.island!.frame } == true, "something at one end alone: busy")
check(I.now(oneEnd, size: p17, kept: nil, last: nil, lastSize: nil).island == nil && I.now(grownUp, size: p17, kept: nil, last: nil, lastSize: nil).island == nil,
      "only ever seen with something on it: not known, nothing drawn")
let sideBusy = [region(r(0, (402 - 181.33) / 2 - m, 62, 181.33 + 2 * m), m, 14, m, m)]
let busySide = I.now(sideBusy, size: s17, kept: now1.rest, last: now1.island, lastSize: p17).island
check(busySide?.busy == true && near(busySide?.frame, r(14, (402 - long) / 2, thick, long), 0.05), "turned with something on it: its measure upright holds sideways")
check(C.placement(island: busySide, screen: s17, safe: 62, foot: 21, pictureTop: nil, fullScreen: false)?.swipes == [], "an app's thing on the island: no swipe (Noah: \"then I would remove the swipes\")")
let card = [region(r(0, 0, 402, 180), 11, 11, 11, 11)]
check(I.now(card, size: p17, kept: now1.rest, last: now1.island, lastSize: p17).island.map { $0.busy && $0.frame == now1.island!.frame } == true, "open as a card: where it was, busy")
check(I.now(card, size: s17, kept: now1.rest, last: now1.island, lastSize: p17).island == nil && I.now([], size: p17, kept: now1.rest, last: nil, lastSize: nil).island == nil,
      "nothing read on another screen, or never: none")
// The shorter measure is the one at rest: a small island first seen a little grown is put right.
let small82 = region(r((402 - 82) / 2 - m, 0, 82 + 2 * m, 62), 14, m, m, m), small138 = region(r((402 - 138) / 2 - m, 0, 138 + 2 * m, 62), 14, m, m, m)
let first = I.now([small138], size: p17, kept: nil, last: nil, lastSize: nil), then = I.now([small82], size: p17, kept: first.rest, last: first.island, lastSize: p17)
check(abs((then.rest?.length ?? 0) - 82) < 0.01 && then.island?.busy == false && I.now([small138], size: p17, kept: then.rest, last: then.island, lastSize: p17).island?.busy == true,
      "the shortest seen is the rest")
// Display Zoom: another screen in points, measured again.
check(I.now(up17, size: p17, kept: I.Rest(short: 375, long: 815, gap: 13, length: 117, thickness: 34, depth: 58), last: nil, lastSize: nil).rest == now1.rest, "a measure of another screen is not taken")
// Kept across launches, for this iPhone alone.
let words17 = I.stored(now1.rest!, model: "iPhone18,3")
check(I.rest(words17, model: "iPhone18,3") == now1.rest && I.rest(words17, model: "iPhone19,2") == nil && I.rest(nil, model: "iPhone18,3") == nil && I.rest("", model: "") == nil
      && I.rest("iPhone18,3 402 874 0 125 36 62", model: "iPhone18,3") == nil && I.rest("iPhone18,3 402 874 14", model: "iPhone18,3") == nil, "kept with its iPhone's model: \(words17)")
check(island(grownUp, p17, kept: I.rest(words17, model: "iPhone18,3")).map { $0.busy && near($0.frame, r((402 - long) / 2, 14, long, thick), 0.05) } == true, "Sill opened with music on the island: known from before")
// The harness's.
check(near(I.standIn(inset: 62, edge: .top, size: p17).frame, is17!.frame, 0.01) && abs(I.standIn(inset: 59, edge: .leading, size: CGSize(width: 852, height: 393)).frame.minX - 11) < 0.01, "the harness's island: 14 from the edge at 62, 11 at 59")
// The outline of a pill that lies on its side: from its top's middle, clockwise, its own bounds; one that stands as before.
let lying = r(20, 14, 126, 37), lyingPath = C.outline(lying)
check(near(lyingPath.boundingBoxOfPath, lying, 0.05), "the lying outline's bounds")
var ends: [CGPoint] = []
lyingPath.applyWithBlock { e in
    switch e.pointee.type { case .moveToPoint, .addLineToPoint: ends.append(e.pointee.points[0]); case .addCurveToPoint: ends.append(e.pointee.points[2]); default: break }
}
check(ends.first == CGPoint(x: 83, y: 14) && ends[1].x > 83 && ends[1].y == 14 && ends.last.map { abs($0.x - 83) < 0.01 && abs($0.y - 14) < 0.01 } == true
      && ends.allSatisfy { abs(C.outside(CGPoint(x: 51 - $0.y, y: $0.x), pill: r(0, 20, 37, 126))) < 0.05 }, "from its top's middle clockwise, along the island: \(ends)")

print(failures == 0 ? "camera-corner: all \(checks) checks pass" : "camera-corner: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
