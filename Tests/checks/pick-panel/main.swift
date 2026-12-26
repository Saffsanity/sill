import CoreGraphics
import Foundation

// PickPanel (Sources/SillHost/PickPanel.swift) on its own: where a device's Get Files shows the Mac's Open panel.
var failures = 0, checks = 0
func eq<T: Equatable>(_ a: T, _ b: T, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if a != b { failures += 1; print("FAIL (line \(line)): \(what()): got \(a), expected \(b)") }
}
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) { eq(ok, true, what(), line: line) }
typealias P = PickPanel

// MARK: - Which display

for dark in [false, true] {
    // The Desktop streams: the display it shows, whatever the main one is, and darkened too (its black is no picture's).
    eq(P.place(.init(stream: .desktop, desktop: 7, stops: [3, 7, 9], dark: dark)), .picture(7, shows: false), "the Desktop on the second stop (dark \(dark))")
    eq(P.place(.init(stream: .desktop, desktop: 44, stops: [3, 7, 44], dark: dark)), .picture(44, shows: false), "the Virtual Desktop (dark \(dark))")
    // A window: the display it is on, its Desktop shown for the pick.
    eq(P.place(.init(stream: .window, window: 7, stops: [3, 7], dark: dark)), .picture(7, shows: true), "a window on the second display (dark \(dark))")
    // A window on Sill's own display (no display of its own to name), or on one that is no stop: the main one.
    eq(P.place(.init(stream: .window, stops: [3, 7], dark: dark)), .picture(3, shows: true), "a window on Sill's own display: the main display (dark \(dark))")
    eq(P.place(.init(stream: .window, window: 12, stops: [3, 7], dark: dark)), .picture(3, shows: true), "a window on a display that is no stop: the main one (dark \(dark))")
    eq(P.place(.init(stream: .nothing, stops: [3, 7], dark: dark)), .picture(3, shows: true), "nothing streams: the main display (dark \(dark))")
    eq(P.place(.init(stream: .nothing, window: 7, stops: [3, 7], dark: dark)), .picture(3, shows: true), "nothing streams: no window's display (dark \(dark))")
    // No display to show: the Mac's own screen, and on a dark one nobody could see it.
    let left: P.Place = dark ? .refuse : .mac
    eq(P.place(.init(stream: .window, stops: [], dark: dark)), left, "no display (dark \(dark))")
    eq(P.place(.init(stream: .nothing, stops: [], dark: dark)), left, "no display, nothing streams (dark \(dark))")
    eq(P.place(.init(stream: .desktop, stops: [3], dark: dark)), left, "a Desktop whose display is not known (dark \(dark))")
    eq(P.left(dark: dark), left, "no picture can show it (dark \(dark))")
}

let two: [(id: UInt32, frame: CGRect)] = [(1, CGRect(x: 0, y: 0, width: 2560, height: 1440)), (2, CGRect(x: 2560, y: 0, width: 1920, height: 1080))]
eq(P.display(of: CGRect(x: 100, y: 100, width: 800, height: 600), among: two), 1, "a window on the first")
eq(P.display(of: CGRect(x: 2600, y: 100, width: 800, height: 600), among: two), 2, "on the second")
eq(P.display(of: CGRect(x: 2360, y: 100, width: 800, height: 600), among: two), 2, "across both: where most of it is")
eq(P.display(of: CGRect(x: 1960, y: 100, width: 800, height: 600), among: two), 1, "across both, the other way")
eq(P.display(of: CGRect(x: 9000, y: 9000, width: 800, height: 600), among: two), nil, "on none of them")
eq(P.display(of: CGRect(x: 4480, y: 0, width: 800, height: 600), among: two), nil, "beside the second, touching it")
eq(P.display(of: CGRect(x: 0, y: 0, width: 10, height: 10), among: []), nil, "no displays")

// MARK: - Its frame there

let area = CGRect(x: 2560, y: 100, width: 1920, height: 1055)
eq(P.origin(CGSize(width: 800, height: 450), in: area), CGPoint(x: 3120, y: 402.5), "in the middle of the second display's usable area")
let small = CGRect(x: 0, y: 0, width: 700, height: 400)     // the Duo's cover's Virtual Desktop, smaller than the panel
eq(P.size(CGSize(width: 800, height: 450), in: small), CGSize(width: 700, height: 400), "held to a small Virtual Desktop")
eq(P.size(CGSize(width: 800, height: 450), in: area), CGSize(width: 800, height: 450), "its own size where it fits")
eq(P.origin(CGSize(width: 800, height: 450), in: small), CGPoint(x: -100, y: 0), "one that will not get smaller: its lower right corner, its buttons, inside")
check(P.isPlaced(CGRect(origin: P.origin(CGSize(width: 800, height: 450), in: area), size: CGSize(width: 800, height: 450)), in: area), "in the middle: placed")
check(P.isPlaced(CGRect(x: 2560, y: 100, width: 800, height: 450), in: area), "in a corner, wholly inside: left where a person put it")
check(P.isPlaced(CGRect(x: 2559.5, y: 100, width: 800, height: 450), in: area), "half a point out: still inside")
check(!P.isPlaced(CGRect(x: 100, y: 100, width: 800, height: 450), in: area), "on the other display")
check(!P.isPlaced(CGRect(x: 2400, y: 100, width: 800, height: 450), in: area), "across the left edge")
check(!P.isPlaced(CGRect(x: 4000, y: 100, width: 800, height: 450), in: area), "across the right edge")
check(!P.isPlaced(CGRect(x: 3000, y: 20, width: 800, height: 450), in: area), "under the Dock's edge")
check(!P.isPlaced(CGRect(x: 3000, y: 900, width: 800, height: 450), in: area), "over the menu bar")
let wide = CGSize(width: 800, height: 450)
check(P.isPlaced(CGRect(origin: P.origin(wide, in: small), size: wide), in: small), "too large for it, its buttons inside: placed")
check(!P.isPlaced(CGRect(x: 0, y: -50, width: 800, height: 450), in: small), "too large for it, its buttons outside: not")
check(!P.isPlaced(CGRect(x: -2000, y: 0, width: 800, height: 450), in: small), "too large for it and off to the left: not")
// Whatever the panel and the display, moved there once it is placed, and stays.
var g = SystemRandomNumberGenerator()
func r(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &g) }
for _ in 0..<20_000 {
    let a = CGRect(x: r(-5000, 5000), y: r(-3000, 3000), width: r(300, 6000), height: r(200, 3500))
    let asked = P.size(CGSize(width: r(300, 1600), height: r(250, 1100)), in: a)
    // AppKit may refuse to make it that small.
    let made = CGSize(width: max(asked.width, 480), height: max(asked.height, 350))
    let f = CGRect(origin: P.origin(made, in: a), size: made)
    if !P.isPlaced(f, in: a) { check(false, "\(f) in \(a)"); break }
    if f.maxX > a.maxX + 0.001 || f.minY < a.minY - 0.001 { check(false, "its buttons outside: \(f) in \(a)"); break }
}
checks += 1

// MARK: - The Mac goes back

check(P.givesBack(sillActive: true, otherWindows: false, before: 501, own: 77, runs: true), "Sill still in front, nothing else of its own: the app before it")
check(!P.givesBack(sillActive: false, otherWindows: false, before: 501, own: 77, runs: true), "somebody went on to another app: left alone")
check(!P.givesBack(sillActive: true, otherWindows: true, before: 501, own: 77, runs: true), "Sill's Settings open: stays in front")
check(!P.givesBack(sillActive: true, otherWindows: false, before: 77, own: 77, runs: true), "Sill was in front before it")
check(!P.givesBack(sillActive: true, otherWindows: false, before: nil, own: 77, runs: true), "nothing was in front")
check(!P.givesBack(sillActive: true, otherWindows: false, before: 501, own: 77, runs: false), "that app has quit")

// MARK: - The log

eq(P.line(device: "iPad", display: "display 2 of 3 (DELL P2219H)"),
   "Files: the Open panel for iPad's Get Files is on display 2 of 3 (DELL P2219H), in the devices' picture.", "in the picture")
eq(P.line(device: "iPad", display: "display 1 of 2 (LEN P24q-20)", back: "\"Safari — Apple\""),
   "Files: the Open panel for iPad's Get Files is on display 1 of 2 (LEN P24q-20), in the devices' picture; the Desktop shows for it, then \"Safari — Apple\" again.",
   "the Desktop shown for it")
eq(P.leftLine(device: "iPad", why: .notListed, dark: false),
   "Files: the Open panel for iPad's Get Files is not in the devices' picture (macOS does not list its window for the picture); it is on this Mac's own screen.", "left on the Mac")
check(P.leftLine(device: "iPad", why: .noDesktop, dark: true).hasSuffix("closed, as this Mac's screen is dark."), "dark: closed")
check(Set([P.Why.notListed, .noDesktop, .noDisplay].map(\.words)).count == 3, "each reason its own words")
eq(P.movedLine(display: "display 3 of 3 (Virtual Desktop)"), "Files: the Open panel moved to display 3 of 3 (Virtual Desktop) with the Desktop.", "a step")
eq(P.frontLine(active: true, key: true), "Files: the Open panel is in front, and takes the keys.", "in front with the keys")
check(P.frontLine(active: true, key: false).contains("Sill is the active app") && P.frontLine(active: false, key: true).contains("Sill is not the active app"), "in front without them")

// MARK: - The test host's word

eq(P.testView("window:9", stops: [3, 9]), .init(stream: .window, window: 9, stops: [3, 9]), "a window on display 9")
eq(P.testView("staged,dark", stops: [3]), .init(stream: .window, stops: [3], dark: true), "a staged window, dark")
eq(P.testView("nothing", stops: [3]), .init(stream: .nothing, stops: [3]), "nothing streams")
for bad in ["", "dark", "window", "window:", "window:x", "desktop", "nothing,window:3", "staged,dark,dark"] { eq(P.testView(bad, stops: [3]), nil, "not a view: \(bad)") }

print("pick-panel: \(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
