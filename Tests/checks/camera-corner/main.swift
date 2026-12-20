import Foundation
import CoreGraphics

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
check(C.defaultStyle == .dots, "the default: Dots")
check(C.key == "SillCameraCorner", "kept under SillCameraCorner")
check(C.stored(nil) == .dots && C.stored("") == .dots && C.stored("connection") == .dots && C.stored("Dots") == .dots,
      "nothing kept, or a value this build does not know: the default")
for style in C.Style.allCases { check(C.stored(style.rawValue) == style, "kept and read back: \(style)") }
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
      "the Mac Battery chosen, the Mac saying no battery or nothing: the default shows")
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
      "the Mac Battery chosen but not offered: a swipe steps from the default that shows")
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
check(C.frameRate.maximum <= 30 && C.frameRate.minimum <= C.frameRate.preferred && C.frameRate.preferred <= C.frameRate.maximum
      && C.frameRate.minimum >= 10 && C.frameRate.preferred <= 15, "a low frame rate, 30 at most")

// MARK: Where
func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
let upright = CGSize(width: 466, height: 678), side = CGSize(width: 678, height: 466)
let up = C.placement(closed: true, occlusions: [r(399.7, 29.3, 37, 37), r(382, 0, 84, 170)], screen: upright)
check(up?.area == r(382, 0, 84, 84) && up?.lens == r(399.7, 29.3, 37, 37) && up?.corner == .topLeading,
      "upright: the column's top, as long as it is wide, clear of the clock under it; words at its top-left \(String(describing: up))")
let sd = C.placement(closed: true, occlusions: [r(29.3, 29.3, 37, 37), r(0, 0, 84, 82)], screen: side)
check(sd?.area == r(0, 0, 84, 82) && sd?.corner == .topTrailing, "on its side: the whole box; words at its top-right, not the screen's corner")
let turned = C.placement(closed: true, occlusions: [r(611.7, 399.7, 37, 37), r(594, 384, 84, 82)], screen: side)
check(turned?.area == r(594, 384, 84, 82) && turned?.corner == .bottomLeading, "on its other side: the box at the bottom right")
check(C.placement(closed: true, occlusions: [r(382, 0, 84, 170), r(399.7, 29.3, 37, 37)], screen: upright) == up, "in any order")
let low = C.placement(closed: true, occlusions: [r(399.7, 611.7, 37, 37), r(382, 508, 84, 170)], screen: upright)
check(low?.area == r(382, 594, 84, 84), "a lens at the box's far end: that end")
check(C.placement(closed: true, occlusions: [r(399.7, 29.3, 37, 37), r(382, 0, 84, 400)], screen: upright)?.area == r(382, 0, 84, 84),
      "a box taken further down: still the top")
check(C.placement(closed: false, occlusions: [r(29.3, 29.3, 37, 37), r(0, 0, 84, 82)], screen: side) == nil, "open: nothing")
check(C.placement(closed: true, occlusions: nil, screen: side) == nil, "nothing read: nothing")
check(C.placement(closed: true, occlusions: [], screen: side) == nil, "nothing occluded: nothing")
check(C.placement(closed: true, occlusions: [r(29.3, 29.3, 37, 37)], screen: side) == nil, "a lens without its box: nothing")
check(C.placement(closed: true, occlusions: [r(0, 0, 84, 82)], screen: side) == nil, "a box without its lens: nothing")
check(C.placement(closed: true, occlusions: [r(129.3, 129.3, 37, 37), r(100, 100, 84, 82)], screen: side) == nil, "a box off the edges: nothing")
check(C.placement(closed: true, occlusions: [r(29.3, 29.3, 37, 37), r(0, 0, 84, 82)], screen: .zero) == nil, "no screen: nothing")
check(C.placement(closed: true, occlusions: [r(70, 29.3, 37, 37), r(0, 0, 84, 82)], screen: side) == nil, "a lens across the box's edge: nothing")
check(C.placement(closed: true, occlusions: [r(399.7, 120, 37, 37), r(382, 0, 84, 300)], screen: upright) == nil,
      "a lens in a long box's middle, past the area: nothing")
check(C.placement(closed: true, occlusions: [r(382, 0, 84, 170), r(390, 10, 70, 70), r(399.7, 29.3, 37, 37)], screen: upright)?.lens
      == r(399.7, 29.3, 37, 37), "two inside the box: the smaller is the lens")
for p in [up, sd, turned, low].compactMap({ $0 }) {
    check(p.lensRadius == 18.5 && abs(p.centre.x - (p.lens.midX - p.area.minX)) < 0.001, "the lens in the area's own space")
}

// MARK: The shapes, clear of the lens
for p in [up, sd].compactMap({ $0 }) {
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
check(C.tint(100) == .green && C.tint(21) == .green, "green above 20%")
check(C.tint(20) == .amber && C.tint(11) == .amber, "amber at 20% and under")
check(C.tint(10) == .red && C.tint(1) == .red && C.tint(0) == .red, "red at 10% and under")
check(C.fill(57) == 0.57 && C.fill(0) == 0 && C.fill(100) == 1 && C.fill(130) == 1 && C.fill(-5) == 0, "the ring is the level")
check(C.Copy.percent(57) == "57%", "the percent")
check(C.Copy.value(.macBattery, battery: charging) == "Mac Battery, 57 percent, charging"
      && C.Copy.value(.macBattery, battery: some) == "Mac Battery, 57 percent" && C.Copy.value(.dots, battery: charging) == "Dots",
      "VoiceOver's value")
check(C.Copy.footnote(mac: "Studio", batteryOffered: true).contains("Studio’s charge")
      && !C.Copy.footnote(mac: "Studio", batteryOffered: false).contains("Studio"), "the footnote")

// MARK: The wire
let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
func json<T: Encodable>(_ v: T) -> String { String(data: try! enc.encode(v), encoding: .utf8)! }
check(json(MacBattery(percent: 57, charging: true)) == #"{"charging":true,"percent":57}"#, "57%, charging")
check(json(MacBattery(percent: 57, charging: false)) == #"{"percent":57}"# && json(MacBattery(percent: 57)) == #"{"percent":57}"#,
      "not charging: left out")
check(json(MacBattery.noBattery) == "{}" && json(MacBattery(percent: nil, charging: true)) == "{}", "no battery: {}")
check(MacBattery(percent: 140).percent == 100 && MacBattery(percent: -3).percent == 0, "kept within 0 to 100")
for b in [MacBattery(percent: 57, charging: true), MacBattery(percent: 3), .noBattery] {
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
check(MacBattery.reading(present: true, current: 4, maximum: 7, charging: nil) == MacBattery(percent: 57)
      && MacBattery.reading(present: true, current: 2, maximum: 3, charging: false) == MacBattery(percent: 67), "a reading's percent, rounded")
check(MacBattery.reading(present: false, current: 57, maximum: 100, charging: true) == .noBattery
      && MacBattery.reading(present: true, current: 57, maximum: 0, charging: false) == .noBattery
      && MacBattery.reading(present: true, current: nil, maximum: 100, charging: false) == .noBattery, "no battery, or no sense: none")
check(MacBattery.test("57") == .some(MacBattery(percent: 57)) && MacBattery.test("57,charging") == .some(MacBattery(percent: 57, charging: true))
      && MacBattery.test(" 8 , Charging") == .some(MacBattery(percent: 8, charging: true)), "the test hook's words")
check(MacBattery.test("none") == .some(MacBattery.noBattery) && MacBattery.test("unknown") == .some(nil), "none and unknown")
check(MacBattery.test("101") == nil && MacBattery.test("-1") == nil && MacBattery.test("57,full") == nil && MacBattery.test("") == nil
      && MacBattery.test("57,charging,x") == nil && MacBattery.test("x") == nil, "anything else does not parse")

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

print(failures == 0 ? "camera-corner: all \(checks) checks pass" : "camera-corner: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
