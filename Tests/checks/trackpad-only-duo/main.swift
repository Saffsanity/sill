import Foundation
import CoreGraphics

var failures = 0
var checks = 0

func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok {
        failures += 1
        print("FAIL (line \(line)): \(what())")
    }
}

func size(_ w: CGFloat, _ h: CGFloat) -> CGSize { CGSize(width: w, height: h) }
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

// MARK: - Duo Pose Fixtures (iOS 27.1 simulator numbers from DuoPosture)

let laptopSize = size(669, 951)
let laptopBand = rect(0, 455.5, 669, 40)
let laptopFold = FoldInfo.known(laptopBand)

let bookSize = size(951, 669)
let bookBand = rect(455.5, 0, 40, 669)
let bookFold = FoldInfo.known(bookBand)

let flatLandscapeSize = size(951, 669)
let flatPortraitSize = size(669, 951)
let coverUprightSize = size(382, 678)
let coverSideSize = size(594, 466)

let iPhonePortraitSize = size(393, 852)
let iPhoneLandscapeSize = size(852, 393)
let iPadLandscapeSize = size(1024, 768)
let iPadPortraitSize = size(768, 1024)

// MARK: - 1. ShortcutDeck defaults

check(TrackpadOnlyLayout.shortcutSlots.count == 6, "default shortcut deck has 6 slots (no duplicate keyboard)")
check(
    TrackpadOnlyLayout.shortcutSlots.map(\.action) == [
        .dictation, .spotlight, .missionControl, .playPause, .volumeDown, .volumeUp
    ],
    "default shortcut deck actions match expected order"
)

// MARK: - 2. Laptop Pose (669x951, horizontal fold 455.5..495.5)

do {
    let base = TrackpadOnlyLayout(
        size: laptopSize,
        safeTop: 0,
        safeBottom: 0,
        coverColumn: 0,
        fold: laptopFold,
        keyboardTop: nil,
        keyRowVisible: false
    )

    check(base.arrangement == .laptop, "laptop pose resolves to .laptop")
    check(base.edgeInset == 10, "laptop edgeInset is 10")
    check(base.keyboardDismissAlwaysVisible, "keyboardDismissAlwaysVisible is true")
    check(base.foldBand == laptopBand, "laptop foldBand preserved")
    check(base.leadingHeader == nil && base.trailingHeader == nil, "laptop has no split book headers")
    check(base.keyRow == nil, "laptop keyRow nil when hidden")

    guard let deck = base.shortcutDeck, let taskbar = base.hingeTaskbar else {
        check(false, "laptop must provide shortcutDeck and hingeTaskbar")
        fatalError("unreachable")
    }

    check(base.header.minX >= 24 && base.header.minY >= 20, "laptop header has generous corner insets (\(base.header))")
    check(taskbar.height == 64, "hingeTaskbar is 64 pt tall (got \(taskbar.height))")
    check(abs(taskbar.midY - laptopBand.midY) <= 1.0, "hingeTaskbar sits centered in the crease (\(taskbar.midY) vs \(laptopBand.midY))")
    check(taskbar.minY < laptopBand.minY && taskbar.maxY > laptopBand.maxY, "hingeTaskbar extends past both edges of the crease for comfortable tapping")
    check(base.trackpad.minY >= taskbar.maxY + 8, "trackpad starts >= 8 pt below crease taskbar (\(base.trackpad.minY) >= \(taskbar.maxY + 8))")
    check(base.trackpad.height >= 400, "laptop trackpad well fills bottom half (got \(base.trackpad.height))")
    check(deck.minY > base.header.maxY && deck.maxY < taskbar.minY, "shortcutDeck sits cleanly between header and hingeTaskbar")

    // Widget grid: fixed 5-wide × 3-high cells dividing the deck rect.
    check(TrackpadOnlyLayout.laptopDeckColumns == 5, "laptop widget deck is 5 columns wide")
    check(TrackpadOnlyLayout.laptopDeckRows == 3, "laptop widget deck is 3 rows high")
    if let cell = base.shortcutDeckCell {
        let spacing = TrackpadOnlyLayout.laptopDeckSpacing
        let gridW = 5 * cell.width + 4 * spacing
        let gridH = 3 * cell.height + 2 * spacing
        check(abs(gridW - deck.width) < 0.01, "5 widget cells + spacing fill deck width (\(gridW) vs \(deck.width))")
        check(abs(gridH - deck.height) < 0.01, "3 widget cells + spacing fill deck height (\(gridH) vs \(deck.height))")
        check(cell.width > 100 && cell.height > 80, "widget cells are large touch targets (\(cell))")
    } else {
        check(false, "laptop deck provides a widget cell size")
    }

    // Zero overlap with fold band for upper-half controls and lower-half trackpad (hingeTaskbar intentionally lives in the crease).
    for (name, r) in [
        ("header", base.header),
        ("shortcutDeck", deck),
        ("trackpad", base.trackpad),
        ("hintFrame", base.hintFrame)
    ] {
        check(!r.intersects(laptopBand), "laptop \(name) must not intersect fold band: \(r) vs \(laptopBand)")
    }

    // With keyRowVisible = true in laptop pose
    let withKeys = TrackpadOnlyLayout(
        size: laptopSize,
        safeTop: 0,
        safeBottom: 0,
        coverColumn: 0,
        fold: laptopFold,
        keyboardTop: nil,
        keyRowVisible: true
    )
    check(withKeys.keyRow != nil, "laptop keyRow shown when keyRowVisible")
    if let kr = withKeys.keyRow, let krDeck = withKeys.shortcutDeck, let krTaskbar = withKeys.hingeTaskbar {
        check(!kr.intersects(laptopBand), "laptop keyRow does not intersect fold band")
        check(kr.maxY < krTaskbar.minY, "laptop keyRow sits above hingeTaskbar")
        check(kr.minY > krDeck.maxY, "laptop keyRow sits below shortcutDeck")
        check(krTaskbar == taskbar, "hingeTaskbar stays anchored flush above crease when keyRow opens")
        if let cell = withKeys.shortcutDeckCell {
            let gridH = 3 * cell.height + 2 * TrackpadOnlyLayout.laptopDeckSpacing
            check(abs(gridH - krDeck.height) < 0.01, "widget cells still fill the shorter deck with key row open")
        } else {
            check(false, "laptop deck with key row provides a widget cell size")
        }
    }

    // #663 regression guard: software keyboard opening/closing on bottom half (English 555, Emoji 506, or UIKit page 455.5)
    // must NEVER move or hide upper-half controls!
    for kbTop in [CGFloat(555), CGFloat(506), CGFloat(455.5)] {
        let kbNoKeys = TrackpadOnlyLayout(
            size: laptopSize,
            safeTop: 0,
            safeBottom: 0,
            coverColumn: 0,
            fold: laptopFold,
            keyboardTop: kbTop,
            keyRowVisible: false
        )
        check(kbNoKeys.header == base.header, "#663: header unchanged with keyboardTop=\(kbTop)")
        check(kbNoKeys.shortcutDeck == base.shortcutDeck, "#663: shortcutDeck unchanged with keyboardTop=\(kbTop)")
        check(kbNoKeys.hingeTaskbar == base.hingeTaskbar, "#663: hingeTaskbar unchanged with keyboardTop=\(kbTop)")

        let kbWithKeys = TrackpadOnlyLayout(
            size: laptopSize,
            safeTop: 0,
            safeBottom: 0,
            coverColumn: 0,
            fold: laptopFold,
            keyboardTop: kbTop,
            keyRowVisible: true
        )
        check(kbWithKeys.header == withKeys.header, "#663: header unchanged (keys visible) with keyboardTop=\(kbTop)")
        check(kbWithKeys.shortcutDeck == withKeys.shortcutDeck, "#663: shortcutDeck unchanged (keys visible) with keyboardTop=\(kbTop)")
        check(kbWithKeys.keyRow == withKeys.keyRow, "#663: keyRow unchanged with keyboardTop=\(kbTop)")
        check(kbWithKeys.hingeTaskbar == withKeys.hingeTaskbar, "#663: hingeTaskbar unchanged (keys visible) with keyboardTop=\(kbTop)")
    }

    // Small horizontal fold that leaves < 160 pt on either half must NOT enter .laptop
    let tinyHalf = TrackpadOnlyLayout(
        size: size(669, 300),
        fold: .known(rect(0, 130, 669, 40))
    )
    check(tinyHalf.arrangement != .laptop, "horizontal fold with < 160 pt half does not use .laptop")
}

// MARK: - 3. Book Pose (951x669, vertical fold 455.5..495.5)

do {
    let book = TrackpadOnlyLayout(
        size: bookSize,
        safeTop: 0,
        safeBottom: 0,
        coverColumn: 0,
        fold: bookFold,
        keyboardTop: nil,
        keyRowVisible: true
    )

    check(book.arrangement == .book, "book pose resolves to .book")
    check(book.edgeInset == 14, "book edgeInset is 14")
    check(book.keyboardDismissAlwaysVisible, "book keyboardDismissAlwaysVisible is true")
    check(book.shortcutDeck == nil && book.hingeTaskbar == nil, "book has no laptop shortcutDeck or hingeTaskbar")
    check(book.leadingHeader != nil && book.trailingHeader != nil, "book splits header across leading and trailing pages")

    if let lh = book.leadingHeader, let rh = book.trailingHeader {
        check(!lh.intersects(bookBand), "book leadingHeader does not intersect vertical fold band")
        check(!rh.intersects(bookBand), "book trailingHeader does not intersect vertical fold band")
        check(lh.maxX <= bookBand.minX, "book leadingHeader ends before fold")
        check(rh.minX >= bookBand.maxX, "book trailingHeader starts after fold")
    }
    check(!book.header.intersects(bookBand), "book primary header does not intersect fold band")
    check(!book.hintFrame.intersects(bookBand), "book hintFrame kept off fold band via DuoPosture.offTheFold")
    check(book.keyRow != nil, "book keyRow shown when requested")
    if let kr = book.keyRow {
        check(!kr.intersects(bookBand), "book keyRow does not intersect vertical fold band")
    }
    check(book.trackpad.width >= 900, "book trackpad spans the full canvas width")
}

// MARK: - 4. Flat Landscape (951x669) & Flat Portrait (669x951)

do {
    let flatL = TrackpadOnlyLayout(
        size: flatLandscapeSize,
        safeTop: 0,
        safeBottom: 0,
        coverColumn: 0,
        fold: .known(nil),
        keyboardTop: nil,
        keyRowVisible: true
    )
    check(flatL.arrangement == .flat, "951x669 open flat resolves to .flat")
    check(flatL.edgeInset == 14, "flat landscape edgeInset is 14")
    check(flatL.shortcutDeck == nil && flatL.hingeTaskbar == nil, "flat landscape has no laptop deck/taskbar")
    check(flatL.keyRow != nil, "flat landscape shows keyRow when requested")
    check(flatL.trackpad.height > 400, "flat landscape gives maximum canvas to trackpad")

    let flatLWithKB = TrackpadOnlyLayout(
        size: flatLandscapeSize,
        fold: .known(nil),
        keyboardTop: 400,
        keyRowVisible: true
    )
    if let kr = flatLWithKB.keyRow {
        check(kr.maxY < 400, "flat landscape lifts keyRow cleanly above keyboardTop")
    } else {
        check(false, "flat landscape keyRow expected with keyboard open")
    }

    let flatP = TrackpadOnlyLayout(
        size: flatPortraitSize,
        fold: .known(nil),
        keyboardTop: nil,
        keyRowVisible: false
    )
    check(flatP.arrangement == .flat, "669x951 open flat resolves to .flat")
    check(flatP.edgeInset == 14, "flat portrait edgeInset is 14")
    check(flatP.shortcutDeck == nil && flatP.hingeTaskbar == nil, "flat portrait has no laptop deck/taskbar")
    check(flatP.trackpad.height > 800, "flat portrait gives maximum vertical canvas to trackpad")
}

// MARK: - 5. Cover Upright (382x678, coverColumn = 84) & Cover Side (594x466)

do {
    let coverCol = DuoPosture.coverColumn(.closedUpright, trailingInset: 84)
    check(coverCol == 84, "DuoPosture.coverColumn returns 84 on closedUpright")

    let cover = TrackpadOnlyLayout(
        size: coverUprightSize,
        safeTop: 12,
        safeBottom: 20,
        coverColumn: coverCol,
        fold: .known(nil),
        keyboardTop: nil,
        keyRowVisible: true
    )
    check(cover.arrangement == .cover, "382x678 cover upright resolves to .cover")
    check(cover.edgeInset == 8, "cover edgeInset is 8")
    check(cover.coverColumn == 84, "cover layout records coverColumn = 84")
    check(cover.shortcutDeck == nil && cover.hingeTaskbar == nil, "cover has no laptop deck/taskbar")
    check(cover.header.maxX <= coverUprightSize.width - coverCol, "cover header narrows by coverColumn in camera band")

    let coverKB = TrackpadOnlyLayout(
        size: coverUprightSize,
        safeTop: 12,
        safeBottom: 20,
        coverColumn: coverCol,
        fold: .known(nil),
        keyboardTop: 390,
        keyRowVisible: true
    )
    if let kr = coverKB.keyRow {
        check(kr.maxY < 390, "cover lifts keyRow cleanly above keyboardTop")
        check(coverKB.trackpad.maxY < kr.minY, "cover trackpad ends above lifted keyRow")
    } else {
        check(false, "cover keyRow expected when keyboard open")
    }

    let coverSide = TrackpadOnlyLayout(
        size: coverSideSize,
        safeTop: 0,
        safeBottom: 0,
        coverColumn: DuoPosture.coverColumn(.closedSide, trailingInset: 84),
        fold: .known(nil),
        keyboardTop: nil,
        keyRowVisible: false
    )
    check(coverSide.arrangement == .flat, "594x466 cover side (landscape, coverColumn 0) resolves to .flat")
    check(coverSide.shortcutDeck == nil && coverSide.hingeTaskbar == nil, "cover side has no laptop deck/taskbar")
    check(coverSide.trackpad.width >= 540 && coverSide.trackpad.height >= 375, "cover side maximizes trackpad")
}

// MARK: - 6. Standard iPhone & iPad Sizes (FoldInfo.inferred)

do {
    let iphoneP = TrackpadOnlyLayout(size: iPhonePortraitSize, safeTop: 59, safeBottom: 34, fold: .inferred)
    check(iphoneP.arrangement == .cover, "iPhone portrait resolves to .cover")
    check(iphoneP.edgeInset == 8, "iPhone portrait edgeInset is 8")
    check(iphoneP.header.minY >= 59, "iPhone portrait respects safeTop")

    let iphoneL = TrackpadOnlyLayout(size: iPhoneLandscapeSize, safeTop: 0, safeBottom: 21, fold: .inferred)
    check(iphoneL.arrangement == .flat, "iPhone landscape resolves to .flat")
    check(iphoneL.edgeInset == 14, "iPhone landscape edgeInset is 14")

    let ipadL = TrackpadOnlyLayout(size: iPadLandscapeSize, safeTop: 24, safeBottom: 20, fold: .inferred)
    check(ipadL.arrangement == .flat, "iPad landscape resolves to .flat")
    check(ipadL.edgeInset == 14, "iPad landscape edgeInset is 14")

    let ipadP = TrackpadOnlyLayout(size: iPadPortraitSize, safeTop: 24, safeBottom: 20, fold: .inferred)
    check(ipadP.arrangement == .flat, "iPad portrait resolves to .flat")
    check(ipadP.edgeInset == 14, "iPad portrait edgeInset is 14")
}

// MARK: - 7. TrackpadPalmGuard

do {
    let bounds = rect(0, 0, 645, 435)
    var guardState = TrackpadPalmGuard()
    check(guardState.config.edgeInset == 14, "default edgeInset is 14")
    check(guardState.config.inwardCommit == 18, "default inwardCommit is 18")
    check(guardState.config.maxFingerRadius == 38, "default maxFingerRadius is 38")
    check(guardState.acceptedCount == 0, "initial acceptedCount is 0")

    // 7a. Normal interior finger touch -> .accept
    let d1 = guardState.began(.init(id: 1, point: pt(200, 200), majorRadius: 12, radiusReliable: true), in: bounds, holdingDrag: false)
    check(d1 == .accept, "interior finger accepted")
    check(guardState.isAccepted(1) && guardState.acceptedCount == 1, "acceptedCount tracks interior finger")

    // 7b. Already-accepted touch stays accepted FOREVER even if radius grows past maxFingerRadius or moves into edge
    let d1Broad = guardState.moved(.init(id: 1, point: pt(6, 200), majorRadius: 65, radiusReliable: true), in: bounds)
    check(d1Broad == .accept && guardState.isAccepted(1), "already-accepted touch never dropped when radius broadens or hits edge")

    // 7c. Palm landing with reliable majorRadius > 38 -> .rejectPalm, excluded from acceptedCount
    let d2 = guardState.began(.init(id: 2, point: pt(300, 220), majorRadius: 42, radiusReliable: true), in: bounds, holdingDrag: false)
    check(d2 == .rejectPalm, "large reliable radius rejected as palm")
    check(!guardState.isAccepted(2), "rejected palm is not accepted")
    check(guardState.acceptedCount == 1, "rejected palm excluded from acceptedCount")

    // Rejected palm stays rejected even if it moves or shrinks
    let d2Move = guardState.moved(.init(id: 2, point: pt(320, 220), majorRadius: 10, radiusReliable: true), in: bounds)
    check(d2Move == .rejectPalm && guardState.acceptedCount == 1, "rejected palm stays rejected on move")

    // 7d. Large radius when radiusReliable == false is NOT rejected as palm
    let d3 = guardState.began(.init(id: 3, point: pt(250, 180), majorRadius: 60, radiusReliable: false), in: bounds, holdingDrag: false)
    check(d3 == .accept && guardState.acceptedCount == 2, "unreliable large radius is not rejected")

    // 7e. holdingDrag == true NEVER rejects even on bezel edge with huge radius
    let d4 = guardState.began(.init(id: 4, point: pt(2, 200), majorRadius: 55, radiusReliable: true), in: bounds, holdingDrag: true)
    check(d4 == .accept && guardState.isAccepted(4) && guardState.acceptedCount == 3, "holdingDrag never rejects")

    // 7f. Edge touch held, stays held when sliding parallel to bezel, rescued on inward swipe
    let d5 = guardState.began(.init(id: 5, point: pt(5, 200), majorRadius: 14, radiusReliable: true), in: bounds, holdingDrag: false)
    check(d5 == .holdEdge && !guardState.isAccepted(5) && guardState.acceptedCount == 3, "left-edge touch held and excluded from acceptedCount")

    let d5Slide = guardState.moved(.init(id: 5, point: pt(5, 260), majorRadius: 14, radiusReliable: true), in: bounds)
    check(d5Slide == .holdEdge && !guardState.isAccepted(5), "bezel-parallel slide stays held")

    let d5SmallInward = guardState.moved(.init(id: 5, point: pt(18, 260), majorRadius: 14, radiusReliable: true), in: bounds)
    check(d5SmallInward == .holdEdge, "small inward movement (< 18 pt) stays held")

    let d5Rescue = guardState.moved(.init(id: 5, point: pt(23, 260), majorRadius: 14, radiusReliable: true), in: bounds)
    check(d5Rescue == .accept && guardState.isAccepted(5) && guardState.acceptedCount == 4, "inward travel >= 18 pt rescues edge touch to .accept")

    // 7g. Right, top, and bottom edge holds + rescue by crossing edgeInset + inwardCommit
    let dRight = guardState.began(.init(id: 6, point: pt(638, 200), majorRadius: 12, radiusReliable: true), in: bounds, holdingDrag: false)
    check(dRight == .holdEdge, "right-edge touch held")
    let dRightRescue = guardState.moved(.init(id: 6, point: pt(610, 200), majorRadius: 12, radiusReliable: true), in: bounds)
    check(dRightRescue == .accept, "right-edge touch rescued past edgeInset + inwardCommit")

    let dTop = guardState.began(.init(id: 7, point: pt(300, 4), majorRadius: 12, radiusReliable: true), in: bounds, holdingDrag: false)
    check(dTop == .holdEdge, "top-edge touch held")
    let dTopRescue = guardState.moved(.init(id: 7, point: pt(300, 22), majorRadius: 12, radiusReliable: true), in: bounds)
    check(dTopRescue == .accept, "top-edge touch rescued on 18 pt inward move")

    let dBottom = guardState.began(.init(id: 8, point: pt(300, 430), majorRadius: 12, radiusReliable: true), in: bounds, holdingDrag: false)
    check(dBottom == .holdEdge, "bottom-edge touch held")
    let dBottomRescue = guardState.moved(.init(id: 8, point: pt(300, 412), majorRadius: 12, radiusReliable: true), in: bounds)
    check(dBottomRescue == .accept, "bottom-edge touch rescued on 18 pt inward move")

    // 7h. ended(_:) decrements acceptedCount
    let countBeforeEnd = guardState.acceptedCount
    guardState.ended(1)
    check(!guardState.isAccepted(1) && guardState.acceptedCount == countBeforeEnd - 1, "ended removes accepted touch")

    // 7i. reset() clears all state
    guardState.reset()
    check(guardState.acceptedCount == 0 && !guardState.isAccepted(5) && !guardState.isAccepted(6), "reset clears all tracked touches")
}

// MARK: - 8. Laptop widget layout (per-phone 5 × 3 grid with sizes and migration)

do {
    check(LaptopWidgetLayout.slotCount == 15, "laptop widget layout grid is 5 × 3")

    let empty = LaptopWidgetLayout()
    check(empty.widgets.isEmpty, "empty layout has no widgets")

    var layout = LaptopWidgetLayout.filled(["dictation", "spotlight", "missionControl", "playPause", "volumeDown", "volumeUp"])
    check(layout.widgets.count == 6 && layout.widgets.allSatisfy { $0.width == 1 && $0.height == 1 },
          "filled layout places 1 × 1 widgets in reading order")
    check(layout.widget("spotlight")?.column == 1 && layout.widget("spotlight")?.row == 0, "widget keeps its old cell")
    check(layout.widgets.allSatisfy { $0.isInsideGrid } && !layout.widgets.dropFirst().contains { $0.intersects(layout.widgets[0]) },
          "no overlap in filled layout")

    // Adding an existing widget returns its index, no duplicate.
    check(layout.add("dictation") == 0 && layout.widgets.count == 6, "adding a placed widget does not duplicate it")

    // Volume default 1 × 1; Spotify default 3 × 1.
    check(LaptopWidgetLayout.defaultSize(for: LaptopWidgetLayout.volumeKind) == (1, 1), "volume default is 1 × 1")
    check(LaptopWidgetLayout.defaultSize(for: LaptopWidgetLayout.spotifyKind) == (3, 1), "Spotify default is 3 × 1")
    var withWidgets = LaptopWidgetLayout()
    _ = withWidgets.add(LaptopWidgetLayout.volumeKind)
    _ = withWidgets.add(LaptopWidgetLayout.spotifyKind)
    check(withWidgets.widget(LaptopWidgetLayout.volumeKind)?.width == 1, "volume added at 1 × 1")
    check(withWidgets.widget(LaptopWidgetLayout.spotifyKind)?.width == 3 && withWidgets.widget(LaptopWidgetLayout.spotifyKind)?.height == 1,
          "Spotify added at 3 × 1")
    check(withWidgets.widget(LaptopWidgetLayout.volumeKind)?.column == 0
          && withWidgets.widget(LaptopWidgetLayout.spotifyKind)?.column == 1, "Spotify fits after the volume in the first row")

    // Spotify falls back to smaller sizes when no 3-cell run is free.
    var tight = LaptopWidgetLayout.filled((0..<13).map { "w\($0)" })
    if let idx = tight.add(LaptopWidgetLayout.spotifyKind) {
        let spot = tight.widgets[idx]
        check(spot.width == 2 && spot.height == 1 || spot.width == 1 && spot.height == 1,
              "Spotify shrinks to fit a tighter gap (got \(spot.width) × \(spot.height))")
    } else {
        check(false, "Spotify can fit remaining cells")
    }

    // Move into empty space, reject overlap/out of grid, swap equal sizes.
    var moved = layout
    check(!moved.move("dictation", toColumn: 10, row: 2), "move outside the grid is refused")
    check(moved == layout, "refused move leaves the layout unchanged")
    check(moved.move("dictation", toColumn: 4, row: 2), "move to an empty cell succeeds")
    check(moved.widget("dictation")?.column == 4 && moved.widget("dictation")?.row == 2, "widget lands in the new cell")
    var blocked = withWidgets
    check(!blocked.move(LaptopWidgetLayout.volumeKind, toColumn: 2, row: 0), "move into a different-sized widget is refused")
    check(blocked.widget(LaptopWidgetLayout.volumeKind)?.column == 0, "refused overlap leaves the widget where it was")
    // Same-size swap: dictation at 4,2 moving onto spotlight at 1,0 swaps their cells.
    var swap = layout
    check(swap.move("dictation", toColumn: 1, row: 0), "move onto a same-size widget swaps")
    check(swap.widget("dictation")?.column == 1 && swap.widget("spotlight")?.column == 0, "both widgets swapped cells")

    // Resizing: bounds, overlap and success.
    var resized = withWidgets
    check(resized.resize("volume", width: 1, height: 2), "volume can grow downward into free cells")
    check(resized.widget("volume")?.height == 2, "volume height changed")
    check(!resized.resize("volume", width: 2, height: 2), "resize into a neighbour is refused")
    check(resized.widget("volume")?.width == 1, "refused resize leaves the size")
    check(resized.resize(LaptopWidgetLayout.spotifyKind, width: 99, height: 99), "oversize request clamps to the grid")
    let spot = resized.widget(LaptopWidgetLayout.spotifyKind)!
    check(spot.isInsideGrid && spot.column + spot.width == LaptopWidgetLayout.columns && spot.row + spot.height == LaptopWidgetLayout.rows,
          "clamped Spotify fills to the grid edge")
    check(!resized.resize("missing", width: 1, height: 1), "resizing an absent widget is refused")

    // Remove.
    var removed = withWidgets
    removed.remove(LaptopWidgetLayout.volumeKind)
    check(removed.widget(LaptopWidgetLayout.volumeKind) == nil && removed.widget(LaptopWidgetLayout.spotifyKind) != nil, "remove drops one widget")

    // Unknown kinds, duplicates, out-of-grid and overlaps are dropped on resolve; others keep their cells.
    let rawBad = LaptopWidgetLayout(widgets: [
        LaptopWidget(kind: "dictation", column: 0, row: 0, width: 1, height: 1),
        LaptopWidget(kind: "futureWidget", column: 1, row: 0, width: 1, height: 1),
        LaptopWidget(kind: "spotlight", column: 0, row: 0, width: 1, height: 1),
        LaptopWidget(kind: "dictation", column: 4, row: 2, width: 1, height: 1),
        LaptopWidget(kind: LaptopWidgetLayout.volumeKind, column: 4, row: 2, width: 2, height: 1),
        LaptopWidget(kind: LaptopWidgetLayout.spotifyKind, column: 2, row: 1, width: 2, height: 2)
    ])
    let valid: Set<String> = ["dictation", "spotlight", LaptopWidgetLayout.volumeKind, LaptopWidgetLayout.spotifyKind]
    let resolved = rawBad.resolved(valid: valid)
    check(resolved.widget("dictation")?.column == 0 && resolved.widget("dictation")?.row == 0, "first valid widget kept")
    check(resolved.widget("futureWidget") == nil, "unknown widget dropped")
    check(resolved.widget("spotlight") == nil, "overlapping widget dropped")
    check(resolved.widget(LaptopWidgetLayout.volumeKind) == nil, "out-of-grid widget dropped")
    check(resolved.widget(LaptopWidgetLayout.spotifyKind)?.width == 2 && resolved.widget(LaptopWidgetLayout.spotifyKind)?.height == 2,
          "valid multi-cell widget kept")

    // Encode/decode round trip (sizes included) and fallback on bad data.
    if let raw = resized.encoded(), let back = LaptopWidgetLayout.decoded(raw) {
        check(back == resized, "layout with sizes survives JSON encode/decode")
    } else {
        check(false, "layout encodes and decodes")
    }
    // Old 15-slot `[String?]` storage migrates to 1 × 1 widgets at the same cells.
    if let old = try? JSONEncoder().encode([Optional("dictation"), nil, Optional(LaptopWidgetLayout.spotifyKind), nil] as [String?]),
       let migrated = LaptopWidgetLayout.decoded(String(data: old, encoding: .utf8)) {
        check(migrated.widget("dictation")?.column == 0 && migrated.widget("dictation")?.row == 0, "old slot 0 → (0, 0)")
        check(migrated.widget(LaptopWidgetLayout.spotifyKind)?.column == 2 && migrated.widget(LaptopWidgetLayout.spotifyKind)?.row == 0
              && migrated.widget(LaptopWidgetLayout.spotifyKind)?.width == 1, "old slot 2 → 1 × 1 at (2, 0)")
    } else {
        check(false, "old layout format migrates")
    }
    check(LaptopWidgetLayout.decoded(nil) == nil && LaptopWidgetLayout.decoded("") == nil
          && LaptopWidgetLayout.decoded("not json") == nil && LaptopWidgetLayout.decoded("{}") == nil,
          "missing or malformed saved layout falls back (nil)")
}

if failures > 0 {
    print("trackpad-only-duo: \(failures) FAILED of \(checks) checks")
    exit(1)
}
print("trackpad-only-duo: all \(checks) checks passed")
