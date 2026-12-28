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

// MARK: - 2. Laptop Pose (669x951, horizontal fold 455.5..495.5)

do {
    let base = TrackpadOnlyLayout(
        size: laptopSize,
        safeBottom: 0,
        fold: laptopFold,
        keyboardTop: nil,
        keyRowVisible: false
    )

    check(base.arrangement == .laptop, "laptop pose resolves to .laptop")
    check(base.edgeInset == 10, "laptop edgeInset is 10")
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
    do {
        let cell = LaptopWidgetGrid(size: deck.size).cell
        let spacing = TrackpadOnlyLayout.laptopDeckSpacing
        let gridW = 5 * cell.width + 4 * spacing
        let gridH = 3 * cell.height + 2 * spacing
        check(abs(gridW - deck.width) < 0.01, "5 widget cells + spacing fill deck width (\(gridW) vs \(deck.width))")
        check(abs(gridH - deck.height) < 0.01, "3 widget cells + spacing fill deck height (\(gridH) vs \(deck.height))")
        check(cell.width > 100 && cell.height > 80, "widget cells are large touch targets (\(cell))")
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
        safeBottom: 0,
        fold: laptopFold,
        keyboardTop: nil,
        keyRowVisible: true
    )
    check(withKeys.keyRow != nil, "laptop keyRow shown when keyRowVisible")
    if let kr = withKeys.keyRow, let krDeck = withKeys.shortcutDeck, let krTaskbar = withKeys.hingeTaskbar {
        check(!kr.intersects(laptopBand), "laptop keyRow does not intersect fold band")
        check(kr.maxY < krTaskbar.minY, "laptop keyRow sits above hingeTaskbar")
        check(kr.minY > krDeck.maxY, "laptop keyRow sits below shortcutDeck")
        check(krTaskbar == taskbar, "hingeTaskbar stays anchored in the crease when keyRow opens")
        do {
            let cell = LaptopWidgetGrid(size: krDeck.size).cell
            let gridH = 3 * cell.height + 2 * TrackpadOnlyLayout.laptopDeckSpacing
            check(abs(gridH - krDeck.height) < 0.01, "widget cells still fill the shorter deck with key row open")
        }
    }

    // #663 regression guard: software keyboard opening/closing on bottom half (English 555, Emoji 506, or UIKit page 455.5)
    // must NEVER move or hide upper-half controls!
    for kbTop in [CGFloat(555), CGFloat(506), CGFloat(455.5)] {
        let kbNoKeys = TrackpadOnlyLayout(
            size: laptopSize,
            safeBottom: 0,
            fold: laptopFold,
            keyboardTop: kbTop,
            keyRowVisible: false
        )
        check(kbNoKeys.header == base.header, "#663: header unchanged with keyboardTop=\(kbTop)")
        check(kbNoKeys.shortcutDeck == base.shortcutDeck, "#663: shortcutDeck unchanged with keyboardTop=\(kbTop)")
        check(kbNoKeys.hingeTaskbar == base.hingeTaskbar, "#663: hingeTaskbar unchanged with keyboardTop=\(kbTop)")

        let kbWithKeys = TrackpadOnlyLayout(
            size: laptopSize,
            safeBottom: 0,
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
        safeBottom: 0,
        fold: bookFold,
        keyboardTop: nil,
        keyRowVisible: true
    )

    check(book.arrangement == .book, "book pose resolves to .book")
    check(book.edgeInset == 14, "book edgeInset is 14")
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
        safeBottom: 0,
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
        safeBottom: 20,
        fold: .known(nil),
        keyboardTop: nil,
        keyRowVisible: true
    )
    check(cover.arrangement == .cover, "382x678 cover upright resolves to .cover")
    check(cover.edgeInset == 8, "cover edgeInset is 8")
    check(cover.shortcutDeck == nil && cover.hingeTaskbar == nil, "cover has no laptop deck/taskbar")
    // 382 is what the reader reports: the 466 pt cover without the camera's 84. Taking the column off
    // again left the header 278 pt wide.
    check(coverUprightSize.width == 466 - coverCol, "the cover's reader ends at the camera's column")
    check(cover.header.minX == 10 && cover.header.maxX == coverUprightSize.width - 10,
          "cover header runs to the column, not 84 pt short of it (\(cover.header))")

    let coverKB = TrackpadOnlyLayout(
        size: coverUprightSize,
        safeBottom: 20,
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
        safeBottom: 0,
        fold: .known(nil),
        keyboardTop: nil,
        keyRowVisible: false
    )
    check(coverSide.arrangement == .flat, "594x466 cover side (landscape) resolves to .flat")
    check(coverSide.shortcutDeck == nil && coverSide.hingeTaskbar == nil, "cover side has no laptop deck/taskbar")
    check(coverSide.trackpad.width >= 540 && coverSide.trackpad.height >= 375, "cover side maximizes trackpad")
}

// MARK: - 6. Standard iPhone & iPad Sizes (FoldInfo.inferred)

do {
    let iphoneP = TrackpadOnlyLayout(size: size(393, 852 - 59), safeBottom: 34, fold: .inferred)
    check(iphoneP.arrangement == .cover, "iPhone portrait resolves to .cover")
    check(iphoneP.edgeInset == 8, "iPhone portrait edgeInset is 8")

    let iphoneL = TrackpadOnlyLayout(size: iPhoneLandscapeSize, safeBottom: 21, fold: .inferred)
    check(iphoneL.arrangement == .flat, "iPhone landscape resolves to .flat")
    check(iphoneL.edgeInset == 14, "iPhone landscape edgeInset is 14")

    let ipadL = TrackpadOnlyLayout(size: iPadLandscapeSize, safeBottom: 20, fold: .inferred)
    check(ipadL.arrangement == .flat, "iPad landscape resolves to .flat")
    check(ipadL.edgeInset == 14, "iPad landscape edgeInset is 14")

    let ipadP = TrackpadOnlyLayout(size: iPadPortraitSize, safeBottom: 20, fold: .inferred)
    check(ipadP.arrangement == .flat, "iPad portrait resolves to .flat")
    check(ipadP.edgeInset == 14, "iPad portrait edgeInset is 14")
}

// MARK: - 7. The screen's real insets: the reader starts under the top inset and runs to the bottom edge

do {
    /// The rect on the screen of one the layout gives in its reader, which starts at the insets' corner.
    func onScreen(_ r: CGRect, top: CGFloat) -> CGRect { r.offsetBy(dx: 0, dy: top) }
    for (name, screen, top, bottom, fold) in [
        ("iPhone upright", size(393, 852), CGFloat(59), CGFloat(34), FoldInfo.inferred),
        ("iPhone on its side", size(734, 393), 0, 21, .inferred),
        ("iPad", size(1024, 768), 24, 20, .inferred),
        ("Duo laptop pose", laptopSize, 0, 21, laptopFold),
        ("Duo book pose", bookSize, 0, 21, bookFold)
    ] {
        for keys in [false, true] {
            let l = TrackpadOnlyLayout(size: size(screen.width, screen.height - top), safeBottom: bottom, fold: fold, keyRowVisible: keys)
            let header = onScreen(l.header, top: top), pad = onScreen(l.trackpad, top: top)
            check(header.minY >= top && header.minY <= top + 20, "\(name): the header is right under the top inset, counted once (\(header.minY) of \(top))")
            check(pad.maxY <= screen.height - bottom, "\(name): the pad ends above the home indicator (\(pad.maxY))")
            if let row = l.keyRow { check(onScreen(row, top: top).maxY <= screen.height - bottom, "\(name): so does the key row") }
        }
    }
    // The keyboard up: the row and the pad stand above it in every pose but the laptop's.
    for (name, reader, fold) in [("flat", flatPortraitSize, FoldInfo.known(nil)), ("book", bookSize, bookFold), ("cover", coverUprightSize, .known(nil))] {
        let top = reader.height - 300
        let l = TrackpadOnlyLayout(size: reader, safeBottom: 21, fold: fold, keyboardTop: top, keyRowVisible: true)
        check((l.keyRow?.maxY ?? .infinity) < top && l.trackpad.maxY < top, "\(name): nothing under the keyboard")
        check(l.trackpad.height > 0, "\(name): the pad stays")
    }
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

// MARK: - 9. Stored numbers nobody can trust, and what the Mac chose that does not fit

do {
    // A layout stored damaged must be dropped, never trap in `column + width`.
    for (c, r, w, h) in [(1, 0, Int.max, 1), (0, 1, 1, Int.max), (Int.max, 0, 1, 1), (0, Int.max, 1, 1),
                         (Int.min, 0, 1, 1), (0, 0, Int.min, 1), (-1, 0, 2, 1), (0, 0, 0, 0)] {
        let bad = LaptopWidget(kind: "dictation", column: c, row: r, width: w, height: h)
        check(!bad.isInsideGrid, "(\(c), \(r)) \(w) × \(h) is outside the grid")
        let good = LaptopWidget(kind: "spotlight", column: 0, row: 0, width: 1, height: 1)
        _ = bad.intersects(good)
        let kept = LaptopWidgetLayout(widgets: [bad, good]).resolved(valid: ["dictation", "spotlight"])
        check(kept.widgets == [good], "the damaged one goes, the other stays")
        let raw = "[{\"kind\":\"dictation\",\"column\":\(c),\"row\":\(r),\"width\":\(w),\"height\":\(h)}]"
        check(LaptopWidgetLayout.decoded(raw)?.resolved(valid: ["dictation"]).widgets.isEmpty == true, "read from storage too")
    }
    var layout = LaptopWidgetLayout.filled(["a", "b"])
    check(!layout.move("a", toColumn: Int.max, row: Int.max) && !layout.canPlace("c", column: Int.max, row: 0, width: 1, height: 1),
          "a move past every number is refused")

    // The Mac offers sixteen shortcuts and the grid holds fifteen: the first fifteen, and the rest named.
    let sixteen = (1...16).map { "s\($0)" }
    check(LaptopWidgetLayout.filled(sixteen).widgets.map(\.kind) == Array(sixteen.prefix(15)), "the first fifteen, in order")
    check(LaptopWidgetLayout.leftOut(sixteen) == ["s16"], "the sixteenth is named, not lost without a word")
    check(LaptopWidgetLayout.leftOut(Array(sixteen.prefix(15))).isEmpty, "fifteen all fit")

    // A corner dragged into a neighbour: the largest size that fits, never past what was asked.
    var both = LaptopWidgetLayout()
    both.add("volume")
    both.add("spotify")
    check(both.fitting("volume", width: 3, height: 3)! == (1, 3), "beside Spotify the volume grows down alone")
    check(both.fitting("spotify", width: 99, height: 99)! == (4, 3), "Spotify fills what is free")
    check(both.fitting("spotify", width: -4, height: 0)! == (1, 1), "never under one cell")
    check(both.fitting("missing", width: 1, height: 1) == nil, "nothing for a widget that is not there")
    check(both.isTaken(column: 0, row: 0) && both.isTaken(column: 3, row: 0) && !both.isTaken(column: 4, row: 0) && !both.isTaken(column: 0, row: 1),
          "which cells are under a widget")
}

// MARK: - 10. The grid's geometry and the resize corner

do {
    for (deck, name) in [(size(621, 200), "deck"), (size(340, 170), "editor on the cover"), (size(600, 340), "editor open flat")] {
        let grid = LaptopWidgetGrid(size: deck)
        let last = grid.frame(LaptopWidget(kind: "x", column: 4, row: 2, width: 1, height: 1))
        check(abs(last.maxX - deck.width) < 0.01 && abs(last.maxY - deck.height) < 0.01, "\(name): the cells fill it")
        let whole = grid.frame(LaptopWidget(kind: "x", column: 0, row: 0, width: 5, height: 3))
        check(abs(whole.width - deck.width) < 0.01 && abs(whole.height - deck.height) < 0.01, "\(name): 5 × 3 is all of it")
        check(grid.cells(for: size(grid.cell.width + grid.spacing, -(grid.cell.height + grid.spacing))) == (1, -1), "\(name): one cell's drag is one cell")
        check(grid.cells(for: size(grid.cell.width * 0.4, 0)) == (0, 0), "\(name): less than half a cell is none")
        // The corner's touch area is 44 pt and leaves the card itself most of a single cell.
        let card = grid.cell, handle = LaptopWidgetGrid.handle(on: card)
        check(handle.width == 44 && handle.height == 44, "\(name): 44 pt to touch")
        let covered = handle.intersection(CGRect(origin: .zero, size: card))
        check(!handle.contains(pt(card.width / 2, card.height / 2)) && covered.width * covered.height < 0.25 * card.width * card.height,
              "\(name): the card's middle still selects and moves (\(covered) of \(card))")
    }
    check(LaptopWidgetGrid(size: .zero).cells(for: size(100, 100)) == (0, 0), "no room, no cells, no trap")
}

// MARK: - 11. The layout editor's pages around the fold

do {
    func pages(_ s: CGSize, _ fold: FoldInfo) -> LaptopEditorPages { LaptopEditorPages(size: s, fold: fold, minPage: 200, minColumn: 300) }
    let book = pages(bookSize, bookFold)
    check(book.head == rect(0, 0, 455.5, 669), "book: the preview's page ends at the fold (\(book.head))")
    check(book.editor == rect(495.5, 0, 455.5, 669), "book: the editor's page starts past it (\(String(describing: book.editor)))")
    let laptop = pages(laptopSize, laptopFold)
    check(laptop.head == rect(0, 0, 669, 455.5) && laptop.editor == rect(0, 495.5, 669, 455.5), "laptop: above and below it")
    for (p, band) in [(book, bookBand), (laptop, laptopBand)] {
        check(!p.head.intersects(band) && p.editor.map { !$0.intersects(band) } == true, "neither page lies in the fold")
    }
    for s in [flatLandscapeSize, flatPortraitSize, coverUprightSize, coverSideSize] {
        let one = pages(s, .known(nil))
        check(one.editor == nil && one.head == CGRect(origin: .zero, size: s), "no fold in the way: one page (\(s))")
    }
    check(pages(size(951, 669), .known(rect(100, 0, 40, 669))).editor == nil, "a page too narrow is no page")
}

// MARK: - 12. Switch App: ⌘ held while the Mac's switcher is open

do {
    var hold = SwitcherHold()
    check(!hold.holding && hold.release().isEmpty && hold.clicked(byBluetooth: false, at: 0).isEmpty && hold.elapsed(at: 1000).isEmpty, "nothing held, nothing to let go")
    check(hold.press(at: 10) == [.commandDown, .tab], "the first press opens the switcher and leaves ⌘ down")
    check(hold.holding && hold.deadline == 15, "for five seconds")
    check(hold.press(at: 12) == [.tab], "the next only taps Tab")
    check(hold.deadline == 17, "and counts afresh")
    hold.input(at: 16)
    check(hold.elapsed(at: 20.9).isEmpty && hold.holding, "a moving finger keeps it open")
    check(hold.elapsed(at: 21) == [.commandUp] && !hold.holding, "five seconds without input: ⌘ up")
    check(hold.elapsed(at: 30).isEmpty, "once")

    _ = hold.press(at: 40)
    check(hold.clicked(byBluetooth: false, at: 0) == [.commandUp] && !hold.holding, "a click picks the app, then ⌘ comes up")
    check(hold.clicked(byBluetooth: false, at: 0).isEmpty, "the next click is only a click")
    var late = SwitcherHold()
    _ = late.press(at: 100)
    check(late.clicked(byBluetooth: true, at: 101).isEmpty && late.holding, "a click by Bluetooth goes out before the ⌘ comes up")
    late.input(at: 101.2)
    _ = late.clicked(byBluetooth: true, at: 101.2)
    check(late.elapsed(at: 101.25).isEmpty && late.elapsed(at: 101 + SwitcherHold.bluetoothClickSeconds) == [.commandUp],
          "…and ⌘ comes up soon after it, whatever the finger does meanwhile")
    _ = late.press(at: 200)
    _ = late.clicked(byBluetooth: true, at: 201)
    check(late.press(at: 201.1) == [.tab] && late.elapsed(at: 202).isEmpty, "Switch App again right after it opens the switcher anew")

    _ = hold.press(at: 50)
    check(hold.release() == [.commandUp] && hold.release().isEmpty, "leaving lets go, once")
    hold.input(at: 60)
    check(!hold.holding && hold.deadline == nil, "input never takes ⌘")

    // Whatever comes, every ⌘ that went down comes up, and none comes up that is not down.
    var seed: UInt64 = 7, down = false
    var any = SwitcherHold()
    for step in 0..<4000 {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        let t = Double(step)
        let steps: [SwitcherHold.Step]
        switch (seed >> 33) % 5 {
        case 0: steps = any.press(at: t)
        case 1: steps = any.clicked(byBluetooth: seed & 1 == 0, at: t)
        case 2: steps = any.elapsed(at: t)
        case 3: steps = any.release()
        default: any.input(at: t); steps = []
        }
        for s in steps {
            switch s {
            case .commandDown: check(!down, "⌘ down only from up"); down = true
            case .tab: check(down, "Tab only under ⌘")
            case .commandUp: check(down, "⌘ up only from down"); down = false
            }
        }
        if down != any.holding { check(false, "what is held is what it says"); break }
    }
}

// MARK: - 13. Trackpad Only, by Mac

do {
    typealias M = TrackpadOnlyMode
    check(!M.choice(for: "a", asked: nil, in: [:]), "a Mac never chosen for: with its picture")
    check(M.choice(for: "a", asked: true, in: ["a": false]) && !M.choice(for: "a", asked: false, in: ["a": true]), "what the menu asks wins")
    check(M.choice(for: "a", asked: nil, in: ["a": true, "b": false]) && !M.choice(for: "b", asked: nil, in: ["a": true, "b": false]),
          "a plain tap: that Mac's last choice, not another's")
    check(!M.choice(for: nil, asked: nil, in: ["a": true]), "a Mac without an identity: with its picture")
    check(M.remember(true, for: "a", in: ["b": false]) == ["a": true, "b": false], "remembered beside the others")
    check(M.remember(true, for: nil, in: ["b": false]) == ["b": false], "nothing to remember it under")

    let name = "trackpad-only-duo-check"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    check(M.begin(mac: "a", asked: true, defaults: d) && d.bool(forKey: M.key), "Use as Trackpad turns it on")
    check(!M.begin(mac: "a", asked: nil, defaults: d), "a tap later: nothing changes")
    check(M.begin(mac: "b", asked: nil, defaults: d) && !d.bool(forKey: M.key), "another Mac: its picture")
    check(M.begin(mac: "a", asked: nil, defaults: d) && d.bool(forKey: M.key), "and the first again as a trackpad")
    M.set(false, mac: "a", defaults: d)
    check(!d.bool(forKey: M.key) && !M.begin(mac: "a", asked: nil, defaults: d), "Show Picture is that Mac's choice too")
    d.removePersistentDomain(forName: name)
}

if failures > 0 {
    print("trackpad-only-duo: \(failures) FAILED of \(checks) checks")
    exit(1)
}
print("trackpad-only-duo: all \(checks) checks passed")
