import CoreGraphics
import Foundation

// ChipCorner (iOSClient/ChipCorner.swift): how far the chip over the picture begins from its edge, so that the recording's
// light, in the leading corner of the same edge, stays in sight (review-071-ios-ui, 1).
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias L = ChipCorner
let bools = [false, true]

/// The recording's light: 10 pt from its corner, "1:42:10 · 1.26 GB · 4 min left" at its longest.
func recordingLight(_ p: CGSize, bottom: Bool) -> CGRect { CGRect(x: 10, y: bottom ? p.height - 36 : 10, width: 226, height: 26) }

let pictures: [(String, CGSize, Bool)] = [
    ("an iPhone SE upright", CGSize(width: 320, height: 200), false), ("an iPhone upright", CGSize(width: 393, height: 246), false),
    ("a Pro Max upright", CGSize(width: 440, height: 275), false), ("Larger Picture", CGSize(width: 393, height: 330), false),
    ("the cover upright", CGSize(width: 382, height: 239), false), ("the inner display upright", CGSize(width: 653, height: 420), false),
    ("an iPad upright", CGSize(width: 1016, height: 660), false), ("a narrow window", CGSize(width: 359, height: 300), false),
    ("an iPhone SE on its side", CGSize(width: 651, height: 281), true), ("an iPhone on its side", CGSize(width: 718, height: 299), true),
    ("the cover on its side", CGSize(width: 678, height: 388), true), ("the inner display on its side", CGSize(width: 935, height: 567), true),
    ("an iPad on its side", CGSize(width: 1360, height: 900), true),
]
var laid = 0, past = 0
for (name, p, landscape) in pictures { for line in bools { for recording in bools {
    for chip in [CGSize(width: 260, height: 44), CGSize(width: 480, height: 62)] {
        let corner = ClipboardPolicy.chipCorner(landscape: landscape, linkLineShown: line)
        let edge = L.edge(width: p.width, recording: recording, landscape: landscape, linkLineShown: line)
        let size = CGSize(width: min(chip.width, p.width - 2 * L.inset), height: chip.height)
        let y = corner == .topTrailing ? edge : p.height - edge - size.height
        let drawn = CGRect(x: p.width - L.inset - size.width, y: y, width: size.width, height: size.height)
        let what = "\(name), line \(line), recording \(recording), chip \(chip): \(drawn)"
        laid += 1
        check(CGRect(origin: .zero, size: p).contains(drawn), "the chip whole inside the picture: \(what)")
        guard recording else { check(edge == L.inset, "no recording: at the picture's edge: \(what)"); continue }
        // The light at the top on a device's side, at the bottom with the line: in sight beside the chip, or before it.
        let light = recordingLight(p, bottom: line)
        check(!drawn.intersects(light) || p.width >= L.sideBySide && chip.width > p.width - 16 - 236, "the recording's light in sight: \(what)")
        if edge > L.inset { past += 1; check(edge == 44, "past the light: \(what)") }
        if !landscape, !line { check(edge == L.inset, "upright without the line the light is at the top, the chip at the bottom: \(what)") }
        if p.width >= L.sideBySide { check(edge == L.inset, "a wide picture holds both side by side: \(what)") }
    }
}}}
check(laid == 104 && past == 22, "every shape laid out (\(laid)), the chip past the light in \(past)")

print("chip-corner: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
