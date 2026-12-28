// iOSClient/SettingsPane.swift on its own, with DuoPosture.swift for the fold (docs/settings-pane-plan.md):
// Settings as a whole-screen pane. Where its two parts go at the real sizes (every phone either way round, the
// iPads, the iPhone Duo's displays in every pose, right to left too), then a grid of every width from 200 to
// 1,400 pt at heights from 240 to 1,400, each without a fold, with the book pose's band down it (centred and
// off centre) and with the laptop pose's across it, left to right and right to left: inside the screen and its
// margins, never wider than 600, never on the book pose's fold, the Mac's part leading, the arrangement exactly
// where its rule says (two pages side by side on a screen wider than tall and at least 800 by 560, Noah, 2026-12-25;
// else one column, the laptop pose too: Noah, 2026-11-23 and 2026-12-25), each scroll view across its
// page with its column inside it, out to the screen's edges through the safe area beside it (the whole screen in
// one column: Noah, 2026-11-23, a drag anywhere scrolls), the header over the Mac's column; and what each way of
// closing it brings.
//   swiftc -O iOSClient/SettingsPane.swift iOSClient/DuoPosture.swift Tests/checks/settings-pane/main.swift -o .build/checks/settings-pane/check
import CoreGraphics
import Foundation

typealias Layout = SettingsPane.Layout
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if !ok { fails += 1; print("FAIL", name) } else { passes += 1; print("ok  ", name) } }
func near(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.01) -> Bool { abs(a - b) <= tolerance }
func str(_ r: CGRect) -> String { String(format: "(%.1f, %.1f, %.1f×%.1f)", r.minX, r.minY, r.width, r.height) }
func size(_ w: CGFloat, _ h: CGFloat) -> CGSize { CGSize(width: w, height: h) }
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
/// A rect of a screen W wide, mirrored: where right to left puts what left to right has at `r`.
func mirror(_ r: CGRect, _ W: CGFloat) -> CGRect { rect(W - r.maxX, r.minY, r.width, r.height) }
func same(_ a: CGRect, _ b: CGRect) -> Bool { near(a.minX, b.minX) && near(a.minY, b.minY) && near(a.width, b.width) && near(a.height, b.height) }
/// Nothing of `a` on `b`: at most an edge shared (a page's scroll view ends where the fold's band begins).
func clear(_ a: CGRect, of b: CGRect) -> Bool {
    a.maxX <= b.minX + 0.001 || b.maxX <= a.minX + 0.001 || a.maxY <= b.minY + 0.001 || b.maxY <= a.minY + 0.001
}

// MARK: - The numbers

check("16 pt margins, a book page's column of 300 at least, 600 at most",
      SettingsPane.margin == 16 && SettingsPane.minColumn == 300 && SettingsPane.maxColumn == 600)
check("under Disconnect: 16 pt at a screen's foot with no home indicator", SettingsPane.footGap == 16)
check("two pages side by side from 800 by 560 pt", SettingsPane.twoFrom == size(800, 560))
// A menu's page's name under its way back (Noah, 2026-12-22: "in sub menus the titles are close to the return to main
// settings button"): the pane's margin, and past the 11 pt the way back's tap area reaches below its words.
check("a page's name 16 pt under its way back, as the pane's margin, clear of its tap area",
      SettingsPane.titleGap == 16 && SettingsPane.titleGap == SettingsPane.margin && SettingsPane.titleGap > 11)
// iOS's own scroll edge effect off every edge of the pane's scroll views (2026-11-24: left on, it blurred all but
// the last rows of the 13-inch iPad's sideways harness photos); the pane's own 12 pt fade is their only edge.
typealias Edges = SettingsPane.Edges
let fourEdges: Edges = [.top, .leading, .bottom, .trailing]
check("a scroll view's four edges, each its own: top, leading, bottom, trailing",
      [Edges.top, .leading, .bottom, .trailing].map(\.rawValue) == [1, 2, 4, 8] && Edges.all == fourEdges)

// MARK: - The real sizes
//
// The stream screen: the screen less its top and side safe areas, down to the bottom edge (the bottom inset
// is the home indicator's). The iPhone Duo's from the iOS 27.1 simulator (docs/iphone-duo-plan.md: the
// status bar hidden on the inner display in every pose; the cover less its camera's 84 pt strip).

let bookFold = rect(455.5, 0, 40, 669), laptopFold = rect(0, 455.5, 669, 40)

struct Case {
    let name: String
    let size: CGSize
    let bottom: CGFloat
    let fold: FoldInfo
    let arrangement: Layout.Arrangement
    /// The safe area over it, which only the rule for two pages asks for.
    let top: CGFloat
    /// The Mac's column and this device's, x and width, left to right.
    let mac: CGRect
    let device: CGRect
    /// Their scroll views, left to right: the page each column is on (the whole screen in one column), out to
    /// the screen's edges through the safe area beside the stream screen.
    let macScroll: CGRect
    let deviceScroll: CGRect
    /// That safe area, at the leading and the trailing edge (the sensor housing's strips of an iPhone on its side,
    /// the Duo's cover's camera strip).
    let lead: CGFloat
    let trail: CGFloat
}
func one(_ W: CGFloat, _ H: CGFloat) -> CGRect { let w = min(600, W - 32); return rect((W - w) / 2, 0, w, H) }

var cases: [Case] = []
func add(_ name: String, _ W: CGFloat, _ H: CGFloat, top: CGFloat = 0, bottom: CGFloat, lead: CGFloat = 0, trail: CGFloat = 0, fold: FoldInfo = .inferred,
         _ a: Layout.Arrangement, mac: CGRect? = nil, device: CGRect? = nil, macScroll: CGRect? = nil, deviceScroll: CGRect? = nil) {
    if a == .oneColumn {
        // One scroll view for both parts, the whole screen out to its edges: a drag anywhere on it scrolls the rows.
        let whole = rect(-lead, 0, W + lead + trail, H)
        cases.append(Case(name: name, size: size(W, H), bottom: bottom, fold: fold, arrangement: a, top: top, mac: one(W, H), device: one(W, H),
                          macScroll: whole, deviceScroll: whole, lead: lead, trail: trail))
    } else {
        cases.append(Case(name: name, size: size(W, H), bottom: bottom, fold: fold, arrangement: a, top: top, mac: mac!, device: device!,
                          macScroll: macScroll!, deviceScroll: deviceScroll!, lead: lead, trail: trail))
    }
}
/// Two pages side by side with no fold between them: each half the screen, its column 16 pt in, 600 at most and then centred, its
/// scroll view the whole half.
func addHalves(_ name: String, _ W: CGFloat, _ H: CGFloat, top: CGFloat = 0, bottom: CGFloat, fold: FoldInfo = .inferred) {
    let half = W / 2, w = min(600, half - 32)
    add(name, W, H, top: top, bottom: bottom, fold: fold, .twoColumns, mac: rect((half - w) / 2, 0, w, H), device: rect(half + (half - w) / 2, 0, w, H),
        macScroll: rect(0, 0, half, H), deviceScroll: rect(half, 0, half, H))
}
// Phones upright: one column, the width less 16 each side.
add("iPhone 18 Pro Max upright", 440, 956 - 62, bottom: 34, .oneColumn)
add("iPhone 15 Pro upright", 393, 852 - 59, bottom: 34, .oneColumn)
add("iPhone 13 mini upright", 375, 812 - 50, bottom: 34, .oneColumn)
add("iPhone SE upright", 375, 667 - 20, bottom: 0, .oneColumn)
add("iPhone SE with Display Zoom upright", 320, 568 - 20, bottom: 0, .oneColumn)
// Phones on their side (the notch's or the island's inset at each side): one column too, 600 pt and centred
// (Noah, 2026-11-23: "Settings should not be 2 columns, please make it 1 column"; until then two columns here).
add("iPhone 18 Pro Max on its side", 956 - 124, 440, bottom: 21, lead: 62, trail: 62, .oneColumn)
add("iPhone 15 Pro on its side", 852 - 118, 393, bottom: 21, lead: 59, trail: 59, .oneColumn)
add("iPhone 13 mini on its side", 812 - 88, 375, bottom: 21, lead: 44, trail: 44, .oneColumn)
add("iPhone SE on its side", 667, 375, bottom: 0, .oneColumn)
add("iPhone SE with Display Zoom on its side", 568, 320, bottom: 0, .oneColumn)
// iPads (the status bar's 24 pt off the top): on their side two pages side by side, each half the screen (Noah,
// 2026-12-25: "iPads on their side and Duo open flat on its side should work the same way"); upright one column,
// 600 pt and centred, and in narrow windows the window's width less 16 each side.
addHalves("iPad Pro 13-inch sideways", 1376, 1032 - 24, top: 24, bottom: 20)
addHalves("iPad Pro 11-inch sideways", 1210, 834 - 24, top: 24, bottom: 20)
addHalves("iPad Air 11-inch sideways", 1180, 820 - 24, top: 24, bottom: 20)
addHalves("iPad 10.2-inch sideways", 1080, 810 - 20, top: 20, bottom: 0)
addHalves("iPad mini sideways", 1133, 744 - 24, top: 24, bottom: 20)
add("iPad Pro 13-inch upright", 1032, 1376 - 24, top: 24, bottom: 20, .oneColumn)
add("iPad Pro 11-inch upright", 834, 1210 - 24, top: 24, bottom: 20, .oneColumn)
add("iPad mini upright", 744, 1133 - 24, top: 24, bottom: 20, .oneColumn)
// An iPad's window: two pages from 800 by 560 of it, the room over the pane counted, and only wider than tall.
addHalves("an iPad window of 800 by 560", 800, 560 - 32, top: 32, bottom: 20)
add("an iPad window of 799 by 560", 799, 560 - 32, top: 32, bottom: 20, .oneColumn)
add("an iPad window of 800 by 559", 800, 559 - 32, top: 32, bottom: 20, .oneColumn)
add("an iPad window of 900 by 900", 900, 900 - 32, top: 32, bottom: 20, .oneColumn)
addHalves("an iPad window of 901 by 900", 901, 900 - 32, top: 32, bottom: 20)
add("an iPad window of 900 by 950, wider than what is left of it under its top", 900, 950 - 60, top: 60, bottom: 20, .oneColumn)
add("iPad Pro 13-inch, half of Split View sideways", 683, 1032 - 24, bottom: 20, .oneColumn)
add("iPad Pro 13-inch, half of Split View upright", 507, 1376 - 24, bottom: 20, .oneColumn)
add("iPad in Slide Over", 320, 1000, bottom: 20, .oneColumn)
add("an iPad window 720 pt wide, upright", 720, 900, bottom: 20, .oneColumn)
// The iPhone Duo (iOS 27.1): the book pose keeps to the fold, a column on each page; the laptop pose (Noah,
// 2026-12-25: "just one list that scrolls the entire screen"), open flat upright and closed, one column as any screen; open flat on its side two halves.
add("Duo, the book pose", 951, 669, bottom: 34, fold: .known(bookFold), .twoColumns,
    mac: rect(16, 0, 423.5, 669), device: rect(511.5, 0, 423.5, 669),
    macScroll: rect(0, 0, 455.5, 669), deviceScroll: rect(495.5, 0, 455.5, 669))
add("Duo, the laptop pose", 669, 951, bottom: 34, fold: .known(laptopFold), .oneColumn)
addHalves("Duo, open flat sideways", 951, 669, bottom: 34, fold: .known(nil))
add("Duo, open flat upright", 669, 951, bottom: 34, fold: .known(nil), .oneColumn)
add("Duo, the cover upright", 382, 678, bottom: 34, trail: 84, fold: .known(nil), .oneColumn)
add("Duo, the cover on its side", 594, 466, bottom: 34, lead: 84, fold: .known(nil), .oneColumn)
// The harness's first guesses with its stand-in fold (DuoPosture.standInFold).
add("the harness's 1000×710, half", 1000, 710, bottom: 0, fold: .known(rect(480, 0, 40, 710)), .twoColumns,
    mac: rect(16, 0, 448, 710), device: rect(536, 0, 448, 710),
    macScroll: rect(0, 0, 480, 710), deviceScroll: rect(520, 0, 480, 710))
add("the harness's 710×1000, half", 710, 1000, bottom: 0, fold: .known(rect(0, 480, 710, 40)), .oneColumn)
// Before iOS 27.1 the crease is only inferred: never kept to by the pane (no device folds there).
add("an inferred crease (710×1000)", 710, 1000, bottom: 0, fold: .inferred, .oneColumn)

for c in cases {
    for rtl in [false, true] {
        let l = Layout(size: c.size, topInset: c.top, bottomInset: c.bottom, leadingInset: c.lead, trailingInset: c.trail, fold: c.fold,
                       rightToLeft: rtl)
        let dir = rtl ? ", right to left" : ""
        check("\(c.name)\(dir): \(c.arrangement.rawValue) (\(l.description))", l.arrangement == c.arrangement)
        // The first screen and a menu's page: the whole screen's width each, so a page slides in from the screen's edge.
        check("\(c.name)\(dir): the pane's whole width, the insets beside the stream screen in it",
              near(l.span.x, -c.lead) && near(l.span.width, c.size.width + c.lead + c.trail))
        // Left to right the leading space is the screen's; right to left, its mirror. The Duo's folds are centred,
        // so the same columns either way round on the screen, the Mac's on the leading side.
        let mac = l.onScreen(l.mac), device = l.onScreen(l.device)
        let wantMac = rtl && c.arrangement == .twoColumns ? c.device : c.mac
        let wantDevice = rtl && c.arrangement == .twoColumns ? c.mac : c.device
        check("\(c.name)\(dir): the Mac's part at \(str(wantMac)), this device's at \(str(wantDevice))",
              near(mac.minX, wantMac.minX) && near(mac.width, wantMac.width) && near(mac.minY, wantMac.minY) && near(mac.height, wantMac.height)
                && near(device.minX, wantDevice.minX) && near(device.width, wantDevice.width)
                && near(device.minY, wantDevice.minY) && near(device.height, wantDevice.height))
        // Each scroll view across its page out to the screen's edges, its column inside it: a drag beside the rows
        // scrolls them too (Noah, 2026-11-23: "on iPad in landscape, you have to touch the middle 3rd of the display
        // to scroll instead of anywhere on the screen"). Right to left the mirror of left to right (the insets are
        // the leading and the trailing side's, so they swap sides with it).
        let macScroll = l.onScreen(l.macScroll), deviceScroll = l.onScreen(l.deviceScroll)
        let wantMacScroll = rtl ? mirror(c.macScroll, c.size.width) : c.macScroll
        let wantDeviceScroll = rtl ? mirror(c.deviceScroll, c.size.width) : c.deviceScroll
        check("\(c.name)\(dir): the Mac's part scrolls across \(str(wantMacScroll)), this device's across \(str(wantDeviceScroll)), "
                + "each column inside its own",
              same(macScroll, wantMacScroll) && same(deviceScroll, wantDeviceScroll)
                && macScroll.insetBy(dx: -0.001, dy: -0.001).contains(mac) && deviceScroll.insetBy(dx: -0.001, dy: -0.001).contains(device))
        // Laid out on its page, the part of it in the stream screen: the safe area beside it is the scroll view's alone.
        let wantMacPage = rect(max(0, c.macScroll.minX), c.macScroll.minY,
                               min(c.size.width, c.macScroll.maxX) - max(0, c.macScroll.minX), c.macScroll.height)
        let wantDevicePage = rect(max(0, c.deviceScroll.minX), c.deviceScroll.minY,
                                  min(c.size.width, c.deviceScroll.maxX) - max(0, c.deviceScroll.minX), c.deviceScroll.height)
        check("\(c.name)\(dir): the parts laid out on their pages, \(str(rtl ? mirror(wantMacPage, c.size.width) : wantMacPage)) "
                + "and \(str(rtl ? mirror(wantDevicePage, c.size.width) : wantDevicePage))",
              same(l.onScreen(l.page(l.macScroll)), rtl ? mirror(wantMacPage, c.size.width) : wantMacPage)
                && same(l.onScreen(l.page(l.deviceScroll)), rtl ? mirror(wantDevicePage, c.size.width) : wantDevicePage))
        check("\(c.name)\(dir): the bottom inset kept, \(c.bottom)", l.bottom == c.bottom)
        check("\(c.name)\(dir): iOS's own scroll edge effect off all four edges of both scroll views",
              l.systemEdgeEffectHidden == fourEdges)
        // Disconnect clear of the home indicator (its room, 16 pt at least).
        let foot = max(16, c.bottom)
        check("\(c.name)\(dir): \(String(format: "%g", Double(foot))) pt under Disconnect, at the screen's foot", l.footBottom == foot)
    }
}

// The card a tapped badge opens (`note`; Noah, 2026-12-27: "a tap on experimental or recommended should explain why").
func card(_ l: Layout, _ badge: CGRect, tall: CGFloat) -> CGRect { l.note(by: badge) { _ in tall } }
let phoneL = Layout(size: size(402, 793), bottomInset: 34, fold: .inferred)
check("the badge's card: 8 under the badge, 340 wide, its words beginning where the badge does while the column has the room",
      card(Layout(size: size(744, 1109), bottomInset: 20, fold: .inferred), rect(180, 100, 100, 20), tall: 150) == rect(168, 128, 340, 150))
check("the badge's card: on an iPhone against the column's end", card(phoneL, rect(129, 100, 100, 20), tall: 150) == rect(46, 128, 340, 150))
check("the badge's card: from the column's start for a badge at it (under its title in the largest text)",
      card(phoneL, rect(20, 100, 100, 20), tall: 150) == rect(16, 128, 340, 150))
check("the badge's card: no wider than a narrow column", card(Layout(size: size(320, 1000), bottomInset: 20, fold: .inferred), rect(129, 100, 100, 20), tall: 150) == rect(16, 128, 288, 150))
check("the badge's card: over the badge where the home indicator leaves no room under it", card(phoneL, rect(129, 600, 100, 20), tall: 150) == rect(46, 442, 340, 150))
check("the badge's card: under it as long as it ends at the home indicator", card(phoneL, rect(129, 581, 100, 20), tall: 150).maxY == 759)
let lowL = Layout(size: size(594, 466), bottomInset: 34, fold: .known(nil))
check("the badge's card: as low as the page lets it where neither side has the room", card(lowL, rect(129, 200, 100, 20), tall: 300) == rect(117, 132, 340, 300))
check("the badge's card: taller than the page, as tall as the page, and told so", card(lowL, rect(129, 200, 100, 20), tall: 900) == rect(117, 8, 340, 424)
        && lowL.note(by: rect(129, 200, 100, 20)) { $0.width } == rect(117, 92, 340, 340) && lowL.note(by: rect(129, 200, 100, 20)) { $0.height }.height == 424)
var astray: [String] = []
for c in cases {
    for rtl in [false, true] {
        let l = Layout(size: c.size, bottomInset: c.bottom, leadingInset: c.lead, trailingInset: c.trail, fold: c.fold, rightToLeft: rtl)
        for (column, scroll) in [(l.mac, l.macScroll), (l.device, l.deviceScroll)] {
            for down in stride(from: CGFloat(0.05), through: 0.95, by: 0.05) {
                for along in [CGFloat(0), 0.4, 1] {
                    for tall in [CGFloat(90), 210, 2000] {
                        let badge = rect(column.minX + along * (column.width - 100), column.minY + down * (column.height - 20), 100, 20)
                        let at = card(l, badge, tall: tall), page = l.page(scroll)
                        if at.minX < column.minX - 0.001 || at.maxX > column.maxX + 0.001 || at.minY < page.minY + 8 - 0.001 || at.maxY > page.maxY - 8 + 0.001
                            || at.maxY > c.size.height - c.bottom + 0.001 { astray.append("\(c.name): \(str(badge)) \(tall) at \(str(at))") }
                    }
                }
            }
        }
    }
}
check("the badge's card: in its badge's column and on its page, off the fold and the home indicator, on every screen" + (astray.first.map { ": \($0)" } ?? ""), astray.isEmpty)

// The book pose: nothing on the band, the header's words on the leading page and Done on the trailing one.
let bookL = Layout(size: size(951, 669), bottomInset: 34, fold: .known(bookFold))
check("the book pose: the band 455.5–495.5 kept, between the columns",
      bookL.band == bookFold && bookL.mac.maxX <= 455.5 - 16 && bookL.device.minX >= 495.5 + 16)
check("the book pose: the header from 16 to 935, its words 415.5 pt wide (to 435.5, short of the fold)",
      bookL.header.x == 16 && bookL.header.width == 919 && bookL.headerWords == 415.5
        && bookL.header.x + Layout.headerInset + bookL.headerWords! <= 455.5)
check("the book pose: Done, at the header's trailing end, on the trailing page",
      bookL.header.x + bookL.header.width - Layout.headerInset > 495.5 + 44)
// The laptop pose: one list over the whole screen, across its fold (Noah, 2026-12-25: "in laptop mode for some reason
// you have two lists, one on each half that is independently scrollable instead of just one list that scrolls the
// entire screen"; until then a page each side of the fold, each scrolling on its own).
let laptopL = Layout(size: size(669, 951), bottomInset: 34, fold: .known(laptopFold))
check("the laptop pose: one scroll view for both parts, from the screen's top to its foot, across the fold",
      laptopL.arrangement == .oneColumn && laptopL.macScroll == rect(0, 0, 669, 951) && laptopL.deviceScroll == laptopL.macScroll
        && laptopL.mac == rect(34.5, 0, 600, 951) && laptopL.device == laptopL.mac && laptopL.band == nil)
check("the laptop pose: the header over the column, beside Done; Disconnect over the home indicator at the screen's foot",
      laptopL.header.x == 34.5 && laptopL.header.width == 600 && laptopL.headerWords == nil && laptopL.footBottom == 34)
check("the laptop pose is laid out as open flat upright, so bending the display moves no row, either way round",
      [false, true].allSatisfy { rtl in
          Layout(size: size(669, 951), bottomInset: 34, fold: .known(laptopFold), rightToLeft: rtl)
              == Layout(size: size(669, 951), bottomInset: 34, fold: .known(nil), rightToLeft: rtl)
      })
// How the pages move on (SettingsBook): by one, a page goes from the trailing page's place to the leading one's, its column
// from column to column; what has gone past the leading edge, and what has not come yet, is wholly off the screen.
check("the book pose: the pages 495.5 pt apart, 0 and 495.5 on the screen, the ones beyond wholly off it",
      bookL.turn == 495.5 && (-2...2).map(bookL.stands) == [-991, -495.5, 0, 495.5, 991] && bookL.stands(-1) + 455.5 <= 0 && bookL.stands(2) >= 951)
let flatL = Layout(size: size(951, 669), bottomInset: 34, fold: .known(nil)), miniL = Layout(size: size(1133, 720), topInset: 24, bottomInset: 20, fold: .inferred)
check("the Duo open flat on its side: columns of 443.5, 475.5 apart, no band",
      flatL.mac.width == 443.5 && flatL.device.width == 443.5 && flatL.turn == 475.5 && flatL.band == nil && flatL.stands(1) == 475.5)
check("an iPad mini on its side: columns of 534.5, 566.5 apart; Done at the trailing column's end, the name in the leading one",
      miniL.mac.width == 534.5 && miniL.turn == 566.5 && miniL.header.x == 16 && miniL.header.width == 1101 && miniL.headerWords == 526.5)
// A fold whose pages could not hold the columns is not kept to (no device has one).
check("a book band whose pages hold columns of 274 pt: not kept to, one column as without a fold",
      Layout(size: size(652, 500), bottomInset: 0, fold: .known(rect(306, 0, 40, 500))).arrangement == .oneColumn
        && Layout(size: size(652, 500), bottomInset: 0, fold: .known(rect(306, 0, 40, 500))).band == nil
        && Layout(size: size(652, 500), bottomInset: 0, fold: .known(rect(306, 0, 40, 500))).mac == rect(26, 0, 600, 500))
check("a book band on a screen smaller than 800 by 560: not kept to, one column, whatever its pages hold",
      Layout(size: size(790, 600), bottomInset: 0, fold: .known(rect(375, 0, 40, 600))).arrangement == .oneColumn
        && Layout(size: size(951, 540), bottomInset: 0, fold: .known(rect(455.5, 0, 40, 540))).arrangement == .oneColumn)
check("a wide book band whose pages hold columns of 300 pt: kept to; of 299.5: two halves, no band",
      Layout(size: size(900, 600), bottomInset: 0, fold: .known(rect(332, 0, 236, 600))).band == rect(332, 0, 236, 600)
        && Layout(size: size(900, 600), bottomInset: 0, fold: .known(rect(332, 0, 236, 600))).mac == rect(16, 0, 300, 600)
        && Layout(size: size(900, 600), bottomInset: 0, fold: .known(rect(331.5, 0, 237, 600))).band == nil
        && Layout(size: size(900, 600), bottomInset: 0, fold: .known(rect(331.5, 0, 237, 600))).mac == rect(16, 0, 418, 600))
check("a book band off the middle: not kept to, two halves, so no page changes its width as it moves",
      Layout(size: size(1000, 600), bottomInset: 0, fold: .known(rect(440, 0, 40, 600))).band == nil
        && Layout(size: size(1000, 600), bottomInset: 0, fold: .known(rect(440, 0, 40, 600))).mac.width == 468)
check("a laptop band wherever it lies across the screen: one column, none kept to",
      [150, 200, 455.5, 677, 678].allSatisfy { y in
          Layout(size: size(669, 951), bottomInset: 34, fold: .known(rect(0, y, 669, 40))) == Layout(size: size(669, 951), bottomInset: 34, fold: .known(nil))
      })

// Without a fold to keep to, one column on every screen but a large one on its side (Noah, 2026-11-23: "Settings should
// not be 2 columns, please make it 1 column"; 2026-12-25: "2 pages only when the screen is wider than tall and at least
// 800 by 560 points"): two columns came from 652 pt sideways and 732 upright until 2026-11-23.
check("without a fold, one column where two came until 2026-11-23: 652 pt sideways, 732 upright, a square, an iPad upright",
      [size(652, 400), size(732, 1000), size(700, 700), size(1000, 1000), size(1032, 1352)].allSatisfy { s in
          [FoldInfo.inferred, .known(nil)].allSatisfy { Layout(size: s, bottomInset: 0, fold: $0).arrangement == .oneColumn }
      })
check("on a screen larger than any device's, 2,732 by 2,048: two pages on its side, one column upright",
      [FoldInfo.inferred, .known(nil)].allSatisfy { Layout(size: size(2732, 2048), bottomInset: 20, fold: $0).arrangement == .twoColumns
          && Layout(size: size(2048, 2732), bottomInset: 20, fold: $0).arrangement == .oneColumn })
check("600 pt at most, centred on its page: an iPad Pro 13-inch sideways gives columns of 600 at 44 and 732",
      Layout(size: size(1376, 1008), bottomInset: 20, fold: .inferred).mac == rect(44, 0, 600, 1008)
        && Layout(size: size(1376, 1008), bottomInset: 20, fold: .inferred).device == rect(732, 0, 600, 1008))
check("one column 600 at most, centred", Layout(size: size(669, 951), bottomInset: 0, fold: .known(nil)).mac == rect(34.5, 0, 600, 951))
// The scroll view across the whole screen, not the column alone (Noah, 2026-11-23, of the first build with one
// column: "on iPad in landscape, you have to touch the middle 3rd of the display to scroll instead of anywhere on
// the screen"): his iPad mini upright, an iPad Pro 13-inch, an iPhone 15 Pro on its side (an iPad on its side: two pages, above).
let wideScreens: [(name: String, size: CGSize, bottom: CGFloat, sides: CGFloat, column: CGRect)] = [
    ("an iPad mini upright", size(744, 1109), 20, 0, rect(72, 0, 600, 1109)),
    ("an iPad Pro 13-inch upright", size(1032, 1352), 20, 0, rect(216, 0, 600, 1352)),
    ("an iPhone 15 Pro on its side, the island's 59 pt each side", size(734, 393), 21, 59, rect(67, 0, 600, 393)),
]
for (name, s, bottom, sides, column) in wideScreens {
    let l = Layout(size: s, bottomInset: bottom, leadingInset: sides, trailingInset: sides, fold: .inferred)
    check("\(name): the rows' column at \(str(column)), their scroll view the whole screen, \(Int(-sides))–\(Int(s.width + sides)), so "
            + "a drag at either edge scrolls them; laid out on the stream screen, 0–\(Int(s.width))",
          l.mac == column && l.macScroll == rect(-sides, 0, s.width + 2 * sides, s.height) && l.deviceScroll == l.macScroll
            && l.page(l.macScroll) == rect(0, 0, s.width, s.height))
}
check("the lines for the console, with the scroll views and the bottom the pane was given",
      bookL.description == "two columns 423.5 pt wide, the Mac's at 16, this device's at 511.5, their scroll views 0–455.5 and 495.5–951, "
            + "the fold 455.5–495.5 between (951×669, 34 pt kept at the bottom)"
        && laptopL.description == "one column 600 pt wide at 34.5, its scroll view 0–669 (669×951, 34 pt kept at the bottom)"
        && Layout(size: size(393, 793), bottomInset: 34, fold: .inferred).description
            == "one column 361 pt wide at 16, its scroll view 0–393 (393×793, 34 pt kept at the bottom)"
        && Layout(size: size(734, 393), bottomInset: 21, leadingInset: 59, trailingInset: 59, fold: .inferred).description
            == "one column 600 pt wide at 67, its scroll view -59–793 (734×393, 21 pt kept at the bottom)"
        && Layout(size: size(1376, 1008), bottomInset: 20, fold: .inferred, rightToLeft: true).description
            == "two columns 600 pt wide, the Mac's at 44, this device's at 732, their scroll views 0–688 and 688–1376 "
            + "(1376×1008, 20 pt kept at the bottom, right to left)")
check("the line without a bottom: nothing said (an iPhone SE on its side)",
      Layout(size: size(667, 375), bottomInset: 0, fold: .inferred).description == "one column 600 pt wide at 33.5, its scroll view 0–667 (667×375)")

// MARK: - The grid

final class Rule {
    let name: String
    var firstFailure: String?
    init(_ name: String) { self.name = name }
    func expect(_ ok: @autoclosure () -> Bool, _ what: @autoclosure () -> String) {
        guard firstFailure == nil else { return }
        if !ok() { firstFailure = what() }
    }
}
let inside = Rule("every part inside the screen, 16 pt from its sides (a screen wider than 32 pt)")
let widest = Rule("no part wider than 600 pt")
let decided = Rule("the arrangement is the rule's: two columns on a screen wider than tall and at least 800 by 560, else one column, a laptop band across it or not")
let offFold = Rule("nothing on a fold's band: the columns on its pages, 16 pt from them")
let leadingMac = Rule("the Mac's part leading (its column first in the leading-edge space), this device's trailing")
let foldsOnly = Rule("a fold kept to only by two columns, a book band in the middle with room for its columns always; without one, two columns are the screen's halves (Noah, 2026-12-25)")
let moves = Rule("two columns: side by side, a page's place each, what is past them wholly off the screen, a page going from one column to the other, as wide")
let single = Rule("one column: both parts in it, min(600, W − 32) wide, centred, the screen's height")
let headerRule = Rule("the header over the Mac's part (in the book pose out to the trailing page's column's edge, its words the leading page's column less 8)")
let mirrored = Rule("right to left mirrors left to right: the same rects on the screen, mirrored, the Mac's part on the leading side")
let footRule = Rule("Disconnect clear of the home indicator: at the screen's foot its room, 16 pt at least")
let scrolls = Rule("each scroll view across its page, out to the screen's edges through the safe area beside it, its column inside it: in one "
                   + "column one scroll view, the whole screen, a laptop band under it or not (Noah, 2026-12-25); in the book pose each page from "
                   + "the screen's edge to the band, never on it; laid out on its page, the stream screen's part of it")
let systemEdge = Rule("iOS's own scroll edge effect off all four edges of both scroll views, in every arrangement, on every screen, "
                      + "either way round and right to left (the pane's own fade their only edge; 2026-11-24)")
let rules = [inside, widest, decided, offFold, leadingMac, foldsOnly, moves, single, headerRule, mirrored, footRule, scrolls, systemEdge]


var gridLayouts = 0
for w in stride(from: 200, through: 1400, by: 1) {
    for h in stride(from: 240, through: 1400, by: 20) {
        let W = CGFloat(w), H = CGFloat(h)
        let bottom: CGFloat = h % 40 == 0 ? 34 : 0
        // The safe area beside the screen: both sides (an iPhone on its side), the leading alone (the Duo's cover
        // on its side, its camera's), the trailing alone.
        let lead: CGFloat = h % 60 == 0 ? 59 : (h % 60 == 20 ? 84 : 0)
        let trail: CGFloat = h % 60 == 0 ? 59 : (h % 60 == 40 ? 47 : 0)
        let top: CGFloat = h % 40 == 0 ? 24 : 0
        // No fold; a book band centred and one off centre; a laptop band across the middle; the Duo's widths.
        let folds: [FoldInfo] = [.inferred, .known(nil), .known(rect(W / 2 - 20, 0, 40, H)), .known(rect(W * 0.4 - 20, 0, 40, H)),
                                 .known(rect(0, H / 2 - 20, W, 40))]
        for fold in folds {
            var both: [Layout] = []
            for rtl in [false, true] {
                let l = Layout(size: size(W, H), topInset: top, bottomInset: bottom, leadingInset: lead, trailingInset: trail, fold: fold, rightToLeft: rtl)
                both.append(l)
                gridLayouts += 1
                let at = "\(w)×\(h), \(fold), \(rtl ? "right to left" : "left to right"): \(l.description)"
                let mac = l.onScreen(l.mac), device = l.onScreen(l.device)
                for r in [mac, device] {
                    inside.expect(r.minX >= -0.001 && r.maxX <= W + 0.001 && r.minY >= 0 && r.maxY <= H + 0.001
                                  && (W <= 32 || (r.minX >= 16 - 0.001 && r.maxX <= W - 16 + 0.001)), at)
                    widest.expect(r.width <= 600 + 0.001, at)
                }
                // The rule, restated.
                let m: CGFloat = 16
                var want: Layout.Arrangement
                if W + lead + trail > H + top, W + lead + trail >= 800, H + top >= 560 {
                    want = .twoColumns
                } else {
                    want = .oneColumn
                }
                decided.expect(l.arrangement == want, at + ", expected \(want.rawValue)")
                // Whatever the thresholds: side by side around a book band
                // in the middle whose pages hold a column of 300 each, else with nothing between; one column has no band.
                let holds = fold.verticalBand.map { near($0.midX, W / 2, 0.5) && $0.minX - 2 * m >= 300 && W - $0.maxX - 2 * m >= 300 } ?? false
                foldsOnly.expect((l.arrangement != .oneColumn || l.band == nil) && (l.arrangement != .twoColumns || (l.band != nil) == holds), at)
                if l.arrangement == .twoColumns {
                    moves.expect(near(l.turn, l.device.minX - l.mac.minX) && l.turn > 0 && near(l.mac.width, l.device.width) && near(l.stands(0), lead)
                                 && near(l.stands(1), l.page(l.deviceScroll).minX + lead)
                                 && near(l.stands(0) - l.stands(-1), l.turn) && near(l.stands(2) - l.stands(1), l.turn)
                                 && l.stands(-1) + l.page(l.macScroll).width <= lead + 0.001 && l.mac.maxX - l.turn <= 0
                                 && l.stands(2) >= W + lead - 0.001, at + ", \(l.turn) a page, at \(l.stands(-1)), \(l.stands(0)), \(l.stands(1)), \(l.stands(2))")
                }
                footRule.expect(l.footBottom == max(16, bottom) && l.footBottom >= bottom,
                                at + ", \(l.footBottom) under Disconnect")
                systemEdge.expect(l.systemEdgeEffectHidden == fourEdges, at + ", the system's edge effect hidden at \(l.systemEdgeEffectHidden.rawValue)")
                // The scroll views, in the leading-edge space (the mirror rule below holds them right to left): each
                // holds its column, spans its page and goes on into the safe area beside the screen where the page
                // meets its edge; laid out on the page, the part of it in the stream screen.
                let scrollsAt = { at + ", the scroll views \(str(l.macScroll)) and \(str(l.deviceScroll)), the safe area \(lead) and \(trail)" }
                scrolls.expect(l.macScroll.insetBy(dx: -0.001, dy: -0.001).contains(l.mac)
                               && l.deviceScroll.insetBy(dx: -0.001, dy: -0.001).contains(l.device)
                               && l.page(l.macScroll).insetBy(dx: -0.001, dy: -0.001).contains(l.mac)
                               && l.page(l.deviceScroll).insetBy(dx: -0.001, dy: -0.001).contains(l.device), scrollsAt())
                switch (l.arrangement, l.band) {
                case (.oneColumn, _):
                    scrolls.expect(same(l.macScroll, rect(-lead, 0, W + lead + trail, H)) && same(l.deviceScroll, l.macScroll)
                                   && same(l.page(l.macScroll), rect(0, 0, W, H)), scrollsAt())
                case (.twoColumns, let band?):
                    scrolls.expect(same(l.macScroll, rect(-lead, 0, band.minX + lead, H))
                                   && same(l.deviceScroll, rect(band.maxX, 0, W - band.maxX + trail, H))
                                   && same(l.page(l.macScroll), rect(0, 0, band.minX, H))
                                   && same(l.page(l.deviceScroll), rect(band.maxX, 0, W - band.maxX, H))
                                   && clear(l.macScroll, of: band) && clear(l.deviceScroll, of: band), scrollsAt())
                case (.twoColumns, nil):
                    scrolls.expect(same(l.macScroll, rect(-lead, 0, W / 2 + lead, H)) && same(l.deviceScroll, rect(W / 2, 0, W / 2 + trail, H))
                                   && same(l.page(l.macScroll), rect(0, 0, W / 2, H)) && same(l.page(l.deviceScroll), rect(W / 2, 0, W / 2, H))
                                   && near(l.mac.midX, W / 4) && near(l.device.midX, W * 3 / 4) && near(l.mac.width, min(600, W / 2 - 32))
                                   && near(l.device.width, l.mac.width), scrollsAt())
                default:
                    scrolls.expect(false, scrollsAt() + ", two columns without a band")
                }
                if let band = l.band.map(l.onScreen) {
                    offFold.expect(!mac.intersects(band) && !device.intersects(band), at)
                    // Each column centred on its page, 16 pt from its edges (or 600 wide at most).
                    let pages = [rect(0, 0, band.minX, H), rect(band.maxX, 0, W - band.maxX, H)]
                    for (r, page) in [(mac, pages.first { $0.contains(CGPoint(x: mac.midX, y: 1)) }),
                                      (device, pages.first { $0.contains(CGPoint(x: device.midX, y: 1)) })] {
                        offFold.expect(page != nil && near(r.midX, page!.midX) && near(r.width, min(600, page!.width - 32)), at)
                    }
                }
                switch l.arrangement {
                case .twoColumns:
                    leadingMac.expect(l.mac.maxX <= l.device.minX && (rtl ? mac.minX > device.minX : mac.minX < device.minX), at)
                    headerRule.expect(near(l.header.x, l.mac.minX) && near(l.header.width, l.device.maxX - l.mac.minX)
                                      && l.headerWords != nil && near(l.headerWords!, l.mac.width - 8), at)
                case .oneColumn:
                    single.expect(l.mac == l.device && near(l.mac.width, min(600, max(0, W - 32))) && near(mac.minX, W - mac.maxX)
                                  && l.mac.minY == 0 && l.mac.height == H, at)
                    headerRule.expect(near(l.header.x, l.mac.minX) && near(l.header.width, l.mac.width) && l.headerWords == nil, at)
                }
            }
            let rtl = both[1]
            // The mirror: right to left, each part is where the mirror of the same screen with the mirrored fold puts it.
            let mirroredFold: FoldInfo = fold.band.map { .known(mirror($0, W)) } ?? fold
            let ltrOfMirror = Layout(size: size(W, H), topInset: top, bottomInset: bottom, leadingInset: lead, trailingInset: trail, fold: mirroredFold,
                                     rightToLeft: false)
            mirrored.expect(rtl.arrangement == ltrOfMirror.arrangement
                            && same(rtl.onScreen(rtl.mac), mirror(ltrOfMirror.onScreen(ltrOfMirror.mac), W))
                            && same(rtl.onScreen(rtl.device), mirror(ltrOfMirror.onScreen(ltrOfMirror.device), W))
                            && same(rtl.onScreen(rtl.macScroll), mirror(ltrOfMirror.onScreen(ltrOfMirror.macScroll), W))
                            && same(rtl.onScreen(rtl.deviceScroll), mirror(ltrOfMirror.onScreen(ltrOfMirror.deviceScroll), W)),
                            "\(w)×\(h), \(fold): right to left \(rtl.description), the mirror's left to right \(ltrOfMirror.description)")
        }
    }
}
for rule in rules {
    check("\(rule.name) (\(gridLayouts) layouts)" + (rule.firstFailure.map { ": first at \($0)" } ?? ""), rule.firstFailure == nil)
}

// MARK: - The connection's card

func cards(_ w: CGFloat, _ h: CGFloat, _ fold: FoldInfo = .known(nil)) -> Layout { Layout(size: CGSize(width: w, height: h), bottomInset: 34, fold: fold) }
check("the card comes up from the bottom on a phone, either way round, and on the Duo's cover",
      [cards(393, 793), cards(734, 393), cards(382, 678), cards(594, 466)].allSatisfy { $0.cardPlace == .sheet })
check("in the middle of an iPad and of the Duo open flat, either way round",
      [cards(744, 1133), cards(1366, 1024), cards(951, 669), cards(669, 951)].allSatisfy { $0.cardPlace == .centre && $0.cardWidth == 430 })
check("a narrow or a low iPad window has the sheet", cards(599, 1000).cardPlace == .sheet && cards(1000, 599).cardPlace == .sheet && cards(600, 600).cardPlace == .centre)
check("8 pt from each side of a narrow screen, never wider than 430", cards(393, 793).cardWidth == 377 && cards(320, 568).cardWidth == 304 && cards(734, 393).cardWidth == 430)
do {
    let book = cards(951, 669, .known(CGRect(x: 455.5, y: 0, width: 40, height: 669))), laptop = cards(669, 951, .known(CGRect(x: 0, y: 455.5, width: 669, height: 40)))
    check("beside a fold it is this device's page, as wide as its column", book.arrangement == .twoColumns && book.cardPlace == .page && book.cardWidth == 423.5
          && book.belowFold(.known(CGRect(x: 455.5, y: 0, width: 40, height: 669))) == nil)
    // One list in the laptop pose (Noah, 2026-12-25), and the card still below its fold, never on it.
    let across = FoldInfo.known(CGRect(x: 0, y: 455.5, width: 669, height: 40))
    check("in the laptop pose it is a page below the fold, over the one list", laptop.arrangement == .oneColumn && laptop.cardPlace(around: across) == .page
          && laptop.belowFold(across) == CGRect(x: 0, y: 495.5, width: 669, height: 455.5) && laptop.cardWidth == 430)
    check("without a fold across the screen, or with one by an edge, where the screen's size says",
          cards(669, 951).cardPlace(around: .known(nil)) == .centre && laptop.cardPlace(around: .known(CGRect(x: 0, y: 150, width: 669, height: 40))) == .centre
          && laptop.cardPlace(around: .known(CGRect(x: 0, y: 740, width: 669, height: 40))) == .centre
          && book.cardPlace(around: .known(CGRect(x: 455.5, y: 0, width: 40, height: 669))) == .page && cards(393, 793).cardPlace(around: .known(nil)) == .sheet)
}
check("a finger closes it by drawing it far enough or throwing it, never upward",
      SettingsPane.closesCard(drawn: 91, heading: 91) && SettingsPane.closesCard(drawn: 20, heading: 221)
      && !SettingsPane.closesCard(drawn: 90, heading: 220) && !SettingsPane.closesCard(drawn: -5, heading: 400))

// MARK: - Closing

typealias Close = SettingsPane.Close
check("Done (and Esc, ⌘., the escape gesture) and the harness's stand-in go back to the stream: the keyboard, VoiceOver's reading",
      Close.done.backToStream && Close.harness.backToStream)
check("the overlay, the tour, full screen and a bar's control take over: no keyboard, no reading",
      [Close.overlay, .tour, .fullScreen, .bar].allSatisfy { !$0.backToStream })
check("the tour and full screen wait for the pane's motion; nothing else does",
      Close.allCases.filter(\.waitsForClose) == [.tour, .fullScreen])
check("six ways", Close.allCases.count == 6)
check("the motion: 0.45 s up, 0.25 s down", SettingsPane.openSeconds == 0.45 && SettingsPane.closeSeconds == 0.25)
check("it comes from below the screen, the ground it has under the status bar too",
      SettingsPane.travel(height: 793, topInset: 59) == 852 && SettingsPane.travel(height: 669, topInset: 0) == 669
      && SettingsPane.travel(height: -1, topInset: -1) == 0)

print(fails == 0 ? "settings-pane: all \(passes) checks pass" : "settings-pane: \(fails) of \(fails + passes) checks FAILED")
exit(fails == 0 ? 0 : 1)
