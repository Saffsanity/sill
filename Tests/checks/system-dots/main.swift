import CoreGraphics
import Foundation

// SystemDots (iOSClient/SystemDots.swift): iOS's own dot for a live microphone or camera kept in sight (Noah, 2026-12-23: "The
// dots should show sideways"), over every pose, with the controls and in Full Screen.
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias S = SystemDots
let bools = [false, true]
let poses: [(DuoPosture.Pose, DuoPosture.Hinge)] = [
    (.unknown, .unknown), (.book, .partiallyOpen), (.laptop, .partiallyOpen), (.flatLandscape, .fullyOpen), (.flatPortrait, .fullyOpen),
    (.closedUpright, .closed), (.closedSide, .closed),
]

// MARK: What Sill asks for

for (pose, hinge) in poses { for full in bools {
    let duo = hinge != .unknown, hides = DuoPosture.hidesStatusBar(pose)
    let live = S.statusBar(live: true, duo: duo, poseHides: hides, fullScreen: full)
    let still = S.statusBar(live: false, duo: duo, poseHides: hides, fullScreen: full)
    let what = "\(pose), Full Screen \(full)"
    check(live != .hidden, "never hidden while the microphone or the camera runs: \(what)")
    check(live == (duo ? .shown : .system), "asked for outright on the Duo, iOS's own choice elsewhere: \(what): \(live)")
    check(still == (hides || full ? .hidden : .system), "neither runs: as before: \(what): \(still)")
}}

// MARK: Over the picture

for (pose, hinge) in poses {
    let inner = DuoPosture(hinge: hinge).onInnerDisplay
    check(S.overPicture(live: true, innerDisplay: inner) == inner, "over the picture on the inner display alone: \(pose)")
    check(!S.overPicture(live: false, innerDisplay: inner), "and only while one runs: \(pose)")
}
// The window's safe area with the bar shown, as the probe measured it on both displays (DuoPosture.displayInsets).
for (size, inner) in [(CGSize(width: 951, height: 669), true), (CGSize(width: 669, height: 951), true),
                      (CGSize(width: 466, height: 678), false), (CGSize(width: 678, height: 466), false)] {
    let shown = DuoPosture.displayInsets(size)!
    let strip = S.strip(live: true, innerDisplay: inner, top: shown.top, leading: shown.leading, trailing: shown.trailing)
    if inner {
        check(strip == S.Strip(top: shown.top, leading: shown.leading, trailing: shown.trailing) && strip != .none, "\(size): the bar's strip: \(strip)")
        check(strip.sides == (size.width > size.height ? 84 : 0) && strip.top == (size.width > size.height ? 0 : 82), "\(size): 84 pt at the side, 82 at the top")
        // Hidden or over the picture, the screen keeps the same room: nothing on it moves as the microphone starts.
        let hidden = DuoPosture.displayInsets(size, statusBarHidden: true)!
        check(hidden.top == 0 && hidden.leading == 0 && hidden.trailing == 0, "\(size): with the bar hidden the whole screen")
    } else {
        check(strip == .none, "\(size): the cover's strip is the camera's, kept as before")
    }
    check(S.strip(live: false, innerDisplay: inner, top: shown.top, leading: shown.leading, trailing: shown.trailing) == .none, "\(size): none while neither runs")
}
check(S.strip(live: true, innerDisplay: true, top: 0, leading: 84, trailing: 0).sides == 84, "the other way round, at the leading side")
check(S.strip(live: true, innerDisplay: true, top: -1, leading: -2, trailing: -3) == .none, "never less than nothing")

// MARK: The console's line

check(S.line(microphone: true, camera: false, asked: .shown, homeIndicatorFades: true, pose: "flat-landscape", fullScreen: true)
      == "dots: the microphone runs; asked iOS for the status bar shown, the home indicator fading (flat-landscape, Full Screen)", "the microphone, Full Screen")
check(S.line(microphone: false, camera: true, asked: .system, homeIndicatorFades: false, pose: "unknown", fullScreen: false)
      == "dots: the camera runs; asked iOS for nothing about the status bar, the home indicator as it is (unknown)", "the camera on another device")
check(S.line(microphone: true, camera: true, asked: .shown, homeIndicatorFades: false, pose: "book", fullScreen: false).hasPrefix("dots: the microphone and the camera run; "), "both")
check(S.line(microphone: false, camera: false, asked: .hidden, homeIndicatorFades: false, pose: "book", fullScreen: false)
      == "dots: neither the microphone nor the camera runs; asked iOS for the status bar hidden, the home indicator as it is (book)", "neither")

print("system-dots: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
