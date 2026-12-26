import Foundation

// DisplayFacts (Sources/SillHost/DisplayFacts.swift): what a change of Sill's own display did to this Mac's screens, in the
// log (issues #333 and #380): a line for each screen that went, came, fell asleep or has another mode, and none otherwise.

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if !ok { failures += 1; print("FAIL \(what())") }
}
typealias F = DisplayFacts
typealias S = F.Screen

let builtIn = S(uuid: "37D8832A", name: "Built-in Retina Display", widthPt: 1512, heightPt: 982, scale: 2, hz: 0)
let lg = S(uuid: "F7749C49", name: "LG HDR 4K", widthPt: 1920, heightPt: 1080, scale: 2, hz: 60)
let dell = S(uuid: "99D7C812", name: "DELL P2219H", widthPt: 1920, heightPt: 1080, scale: 1, hz: 60)
func with(_ s: S, _ change: (inout S) -> Void) -> S { var s = s; change(&s); return s }

check(builtIn.mode == "1512×982 @2×" && lg.mode == "1920×1080 @2× at 60 Hz" && dell.mode == "1920×1080 at 60 Hz", "a mode: its points, its scale past 1, its rate when it says one")
check(F.looks == [1.5, 6], "looked at once macOS has settled, and once more for a slow monitor")

// Nothing changed: nothing said, whatever the order macOS lists them in.
check(F.lines(before: [builtIn, lg], after: [lg, builtIn], change: .came, seconds: 1.5).isEmpty, "nothing changed: no line")
check(F.lines(before: [], after: [], change: .went, seconds: 6).isEmpty, "no screens: no line")

// #333 as it is described: the monitor goes as a window is picked, and comes back only once it is unplugged.
check(F.lines(before: [builtIn, lg], after: [builtIn], change: .came, seconds: 1.5)
      == ["Displays: “LG HDR 4K” (1920×1080 @2× at 60 Hz) is no longer one of this Mac's, 1.5 s after Sill's display came."], "gone from the Mac's list")
check(F.lines(before: [builtIn], after: [builtIn, lg], change: .came, seconds: 6)
      == ["Displays: “LG HDR 4K” (1920×1080 @2× at 60 Hz) is there, 6 s after Sill's display came."], "there again at the second look")
check(F.lines(before: [builtIn, lg], after: [builtIn, with(lg) { $0.asleep = true }], change: .went, seconds: 6)
      == ["Displays: “LG HDR 4K” is asleep, 6 s after Sill's display went."], "listed, and asleep")
check(F.lines(before: [with(lg) { $0.asleep = true }], after: [with(lg) { $0.asleep = true }], change: .went, seconds: 6).isEmpty, "asleep all along: no line")
check(F.lines(before: [with(lg) { $0.asleep = true }], after: [lg], change: .went, seconds: 6).isEmpty, "awake again: nothing went wrong")
// The arrangement macOS saved for "the monitor and Sill's display", with a mode of its own for the monitor.
let other = with(lg) { $0.widthPt = 3840; $0.heightPt = 2160; $0.scale = 1; $0.hz = 30 }
check(F.lines(before: [lg], after: [other], change: .came, seconds: 1.5)
      == ["Displays: “LG HDR 4K” went from 1920×1080 @2× at 60 Hz to 3840×2160 at 30 Hz, 1.5 s after Sill's display came."], "another mode")
for (what, change) in [("width", { $0.widthPt = 1919 }), ("height", { $0.heightPt = 1200 }), ("scale", { $0.scale = 1 }), ("rate", { $0.hz = 59 })] as [(String, (inout S) -> Void)] {
    check(F.lines(before: [lg], after: [with(lg, change)], change: .came, seconds: 1.5).count == 1, "another \(what) alone: one line")
}
check(F.lines(before: [lg], after: [with(other) { $0.asleep = true }], change: .came, seconds: 1.5).count == 2, "asleep and at another mode: both")
// The same screen by its UUID: a replug gives it another ID and maybe another name, two of one name are two screens.
check(F.lines(before: [lg], after: [with(lg) { $0.name = "LG HDR 4K (1)" }], change: .came, seconds: 1.5).isEmpty, "another name for the same screen: no line")
let twin = with(lg) { $0.uuid = "ANOTHER" }
check(F.lines(before: [lg, twin], after: [twin], change: .came, seconds: 1.5) == F.lines(before: [lg], after: [], change: .came, seconds: 1.5),
      "one of two twins gone: that one, once")
check(F.lines(before: [builtIn, lg, dell], after: [dell, other], change: .went, seconds: 1.5).count == 2, "a line for each that changed, none for the one that did not")

print("display-facts: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
