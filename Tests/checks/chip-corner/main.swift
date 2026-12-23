import CoreGraphics
import Foundation

// LiveSigns (iOSClient/LiveSigns.swift): the signs that this device's camera and microphone are live on the Mac, never
// covered by a chip, the link's line or each other (review-071-ios-ui, 1).
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias L = LiveSigns
typealias Corner = ClipboardPolicy.Corner
let bools = [false, true]

// MARK: Which, and in what order

for camera in bools { for microphone in bools { for chip in bools { for settings in bools { for corner in [Corner.topTrailing, .bottomTrailing] {
    let stack = L.stack(camera: camera, microphone: microphone, chip: chip, settingsOpen: settings, corner: corner)
    let what = "camera \(camera), microphone \(microphone), chip \(chip), Settings \(settings), \(corner): \(stack)"
    check(stack.contains(.camera) == (camera && !settings), "the camera's sign while it is live, but under Settings: \(what)")
    check(stack.contains(.microphone) == (microphone && !settings), "the microphone's sign the same: \(what)")
    check(stack.contains(.chip) == chip && Set(stack).count == stack.count, "the chip when there is one, each once: \(what)")
    // From the corner's edge on: the camera's sign, the microphone's, the chip.
    let fromCorner = corner == .topTrailing ? stack : stack.reversed()
    check(fromCorner == L.Item.allCases.filter { stack.contains($0) }, "nearest the corner first: \(what)")
}}}}}

// MARK: The symbol alone

for full in bools { for panel in L.Panel.allCases {
    let open = panel != .none
    check(L.compact(.camera, fullScreen: full, panel: panel) == (full || open), "the camera's symbol alone in Full Screen and over an open panel (the Apps list, the tour, the pairing overlay)")
    check(L.compact(.microphone, fullScreen: full, panel: panel) == open, "the microphone's over a panel alone: its word stays in Full Screen")
    check(!L.compact(.chip, fullScreen: full, panel: panel), "a chip is what it is")
    check(L.wide([.camera], fullScreen: full, panel: panel) == !(full || open) && L.wide([.chip], fullScreen: full, panel: panel)
          && !L.wide([.microphone], fullScreen: full, panel: panel) && !L.wide([], fullScreen: full, panel: panel)
          && L.wide([.microphone, .chip], fullScreen: full, panel: panel), "wide: a chip, or the camera's sign with its words")
}}

// MARK: Where: the chips' corner, and over the tour and the pairing overlay a row at the top

for landscape in bools { for line in bools {
    for panel in [L.Panel.none, .appsList] {
        check(L.corner(landscape: landscape, linkLineShown: line, panel: panel) == ClipboardPolicy.chipCorner(landscape: landscape, linkLineShown: line)
              && L.row([.camera, .microphone], panel: panel) == nil, "the chips' corner, a column")
    }
    check(L.corner(landscape: landscape, linkLineShown: line, panel: .overlay) == .topTrailing, "the top over the tour and the pairing overlay")
}}
check(L.row(L.stack(camera: true, microphone: true, chip: false, settingsOpen: false, corner: .topTrailing), panel: .overlay) == [.microphone, .camera],
      "a row there, the camera's sign in the corner itself")

// MARK: Laid out over the picture

/// The column as StreamScreen draws it: from its corner of the picture, `LiveSigns.edge` in, `gap` between two, 8 pt from the
/// side. The signs' sizes as drawn; a chip as wide as the picture lets it be, or its own width.
struct Drawn { var item: L.Item; var rect: CGRect }
func column(_ stack: [L.Item], in p: CGSize, corner: Corner, edge: CGFloat, chip: CGSize, compact: Bool, fullScreen: Bool) -> [Drawn] {
    func size(_ i: L.Item) -> CGSize {
        switch i {
        case .camera: return compact || fullScreen ? CGSize(width: 28, height: 28) : CGSize(width: min(300, p.width - 16), height: 44)
        case .microphone: return compact ? CGSize(width: 34, height: 26) : CGSize(width: 112, height: 26)
        case .chip: return CGSize(width: min(chip.width, p.width - 16), height: chip.height)
        }
    }
    let height = stack.map { size($0).height }.reduce(0, +) + CGFloat(max(0, stack.count - 1)) * L.gap
    var y = corner == .topTrailing ? edge : p.height - edge - height
    return stack.map { i in
        let s = size(i)
        defer { y += s.height + L.gap }
        return Drawn(item: i, rect: CGRect(x: p.width - L.inset - s.width, y: y, width: s.width, height: s.height))
    }
}
/// The link's line: a capsule at the top centre, two lines at most, the picture's width less 32 pt.
func linkLine(_ p: CGSize) -> CGRect { CGRect(x: 16, y: 8, width: p.width - 32, height: 50) }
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
var laid = 0, wideBesideLight = 0
for (name, p, landscape) in pictures { for line in bools { for recording in bools { for full in bools { for list in bools {
    for camera in bools { for microphone in bools { for chip in [nil, CGSize(width: 260, height: 44), CGSize(width: 480, height: 62)] as [CGSize?] {
        // A chip never shows with the Apps list open (StreamScreen), and the link's line neither.
        if list && (chip != nil || line) { continue }
        if full && line { continue }                                     // the line brings the controls back
        let corner = ClipboardPolicy.chipCorner(landscape: landscape, linkLineShown: line)
        let stack = L.stack(camera: camera, microphone: microphone, chip: chip != nil, settingsOpen: false, corner: corner)
        let edge = L.edge(width: p.width, wide: L.wide(stack, fullScreen: full, panel: list ? .appsList : .none), recording: recording, landscape: landscape, linkLineShown: line)
        let drawn = column(stack, in: p, corner: corner, edge: edge, chip: chip ?? .zero, compact: list, fullScreen: full)
        let what = "\(name), line \(line), recording \(recording), Full Screen \(full), list \(list): \(drawn.map { "\($0.item) \($0.rect)" })"
        laid += 1
        let signs = drawn.filter { $0.item != .chip }
        for (i, a) in drawn.enumerated() { for b in drawn[(i + 1)...] { check(!a.rect.intersects(b.rect), "nothing in the corner over another: \(what)") } }
        for s in signs {
            check(CGRect(origin: .zero, size: p).contains(s.rect), "\(s.item)'s sign whole inside the picture: \(what)")
            if line { check(!s.rect.intersects(linkLine(p)), "never under the link's line: \(what)") }
        }
        // The recording's light, at the top on a device's side, at the bottom with the line: in sight beside or past it.
        if recording {
            let light = recordingLight(p, bottom: line)
            for d in drawn where d.item != .microphone && !(d.item == .camera && (list || full)) {
                check(!d.rect.intersects(light) || d.item == .chip && p.width >= L.sideBySide && chip!.width > p.width - 16 - 236,
                      "the recording's light in sight: \(what)")
                if edge > L.inset { wideBesideLight += 1 }
            }
            if !signs.isEmpty, signs.count == drawn.count, full || list { check(edge == L.inset, "small signs move for nothing: \(what)") }
        } else {
            check(edge == L.inset, "no recording: at the picture's edge")
        }
    }}}
}}}}}
// Upright the tour's card fills the picture: its Skip and Next along its foot, its title at its top. The signs, each its
// symbol alone, are clear of the buttons and of the title's words, wherever the picture is a phone's, upright.
/// The card TourOverlay draws in the picture: 8 pt in, its title's line 14 pt down (17 pt of type, "What’s New in Sill 0.7.1",
/// the longest title, 220 pt), its buttons 48 pt high, 12 pt from its foot.
for (name, p, landscape) in pictures where !landscape {
    let row = L.row(L.stack(camera: true, microphone: true, chip: false, settingsOpen: false, corner: .topTrailing), panel: .overlay)!
    let edge = L.edge(width: p.width, wide: L.wide(row, fullScreen: false, panel: .overlay), recording: true, landscape: false, linkLineShown: false)
    var x = p.width - L.inset
    var rects: [CGRect] = []
    for item in row.reversed() {
        let s = item == .camera ? CGSize(width: 28, height: 28) : CGSize(width: 34, height: 26)
        x -= s.width
        rects.append(CGRect(origin: CGPoint(x: x, y: edge), size: s))
        x -= L.gap
    }
    let title = CGRect(x: 22, y: 22, width: 220, height: 21), buttons = CGRect(x: 8, y: p.height - 8 - 12 - 48, width: p.width - 16, height: 48)
    check(rects.allSatisfy { !$0.intersects(buttons) }, "\(name): the signs off the tour's Skip and Next: \(rects)")
    if p.width >= 340 { check(rects.allSatisfy { !$0.intersects(title) }, "\(name): and off its title: \(rects)") }
    // Before the row: the column in the chips' corner lay on Next (the photo of 2026-12-21).
    let column = CGRect(x: p.width - 8 - 34, y: p.height - 8 - 62, width: 34, height: 62)
    check(column.intersects(buttons), "\(name): the column in the chips' corner lay on Next")
}

check(laid > 700 && wideBesideLight > 100, "every shape laid out (\(laid)), wide things past the light in \(wideBesideLight)")
check(L.edge(width: 393, wide: true, recording: true, landscape: false, linkLineShown: false) == L.inset, "upright without the line the light is at the top, the column at the bottom")
check(L.edge(width: 1360, wide: true, recording: true, landscape: true, linkLineShown: false) == L.inset, "a wide picture holds both side by side")

// The placement before: the microphone's sign by itself, 10 pt from the picture's top trailing corner, whatever stood there.
var hiddenByChips = 0, hiddenByLine = 0
for (_, p, landscape) in pictures {
    let sign = CGRect(x: p.width - 10 - 112, y: 10, width: 112, height: 26)
    let corner = ClipboardPolicy.chipCorner(landscape: landscape, linkLineShown: false)
    for stack in [[L.Item.camera], [.chip]] {
        let drawn = column(stack, in: p, corner: corner, edge: 8, chip: CGSize(width: 260, height: 44), compact: false, fullScreen: false)
        if drawn.contains(where: { $0.rect.contains(sign) }) { hiddenByChips += 1 }
    }
    if linkLine(p).intersects(sign) { hiddenByLine += 1 }
}
check(hiddenByChips == 10 && hiddenByLine == pictures.count,
      "before: on every device's side under the camera's chip and under any other (\(hiddenByChips)), everywhere under the link's line (\(hiddenByLine))")

print("live-signs: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
