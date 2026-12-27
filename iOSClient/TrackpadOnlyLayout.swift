import Foundation
import CoreGraphics

// Pure layout engine for iPhone Duo Trackpad Only mode (Phase 3).
//
// Foundation and CoreGraphics only — compiled alongside iOSClient/DuoPosture.swift by
// Tests/checks/trackpad-only-duo without UIKit or SwiftUI.
//
// In the laptop pose (horizontal fold across an upright inner display), every interactive control
// (header, extensible Shortcut & Control Deck, optional modifier key row, and 46 pt hinge taskbar)
// lives strictly above the `.division` fold band, while the bottom half is a dedicated haptic
// trackpad well strictly below the fold band. Opening or closing the software keyboard on the
// lower half therefore never moves or occludes upper-half controls (#663 safe).

struct TrackpadOnlyLayout: Equatable {
    enum Arrangement: String, Equatable {
        case laptop
        case book
        case flat
        case cover
    }

    struct ShortcutSlot: Equatable, Identifiable {
        enum Action: String, Equatable, CaseIterable {
            case dictation
            case spotlight
            case missionControl
            case playPause
            case volumeDown
            case volumeUp
            case keyboard
        }

        let action: Action
        let label: String
        let systemImage: String

        var id: String { action.rawValue }
    }

    /// Default extensible Shortcut & Control Deck items for the laptop pose (Keyboard lives in the header, no duplicate).
    static let shortcutSlots: [ShortcutSlot] = [
        ShortcutSlot(action: .dictation, label: "Dictation", systemImage: "mic.fill"),
        ShortcutSlot(action: .spotlight, label: "Spotlight", systemImage: "magnifyingglass"),
        ShortcutSlot(action: .missionControl, label: "Mission Control", systemImage: "rectangle.3.group"),
        ShortcutSlot(action: .playPause, label: "Play / Pause", systemImage: "playpause.fill"),
        ShortcutSlot(action: .volumeDown, label: "Vol −", systemImage: "speaker.wave.1.fill"),
        ShortcutSlot(action: .volumeUp, label: "Vol +", systemImage: "speaker.wave.3.fill")
    ]

    // MARK: - Layout constants

    static let minimumLaptopHalfHeight: CGFloat = 160
    static let laptopHeaderHeight: CGFloat = 48
    static let standardHeaderHeight: CGFloat = 44
    static let hingeTaskbarHeight: CGFloat = 64
    /// Laptop widget deck: a fixed 5-wide × 3-high grid of equal widget cells (shortcut buttons now,
    /// media/Spotify/volume widgets later). Cells divide the deck rect; spacing is between them.
    static let laptopDeckColumns = 5
    static let laptopDeckRows = 3
    static let laptopDeckSpacing: CGFloat = 8
    static let creaseTopClearance: CGFloat = 6
    static let creaseBottomClearance: CGFloat = 8
    static let bookBandClearance: CGFloat = 8
    static let keyRowHeight: CGFloat = 48
    static let compactKeyRowHeight: CGFloat = 44
    static let hintHeight: CGFloat = 32
    static let keyboardGap: CGFloat = 6

    // MARK: - Computed layout properties

    let arrangement: Arrangement
    let size: CGSize
    let foldBand: CGRect?
    let coverColumn: CGFloat

    /// Top bar (Mac status, Show Picture, Settings). In `.book`, this is the leading-page bar
    /// (clear of the vertical fold band) paired with `trailingHeader`.
    let header: CGRect
    /// Leading-page header bar in `.book` pose; `nil` in other arrangements.
    let leadingHeader: CGRect?
    /// Trailing-page header bar in `.book` pose; `nil` in other arrangements.
    let trailingHeader: CGRect?

    /// Extensible Shortcut & Control Deck in `.laptop` pose; `nil` in other arrangements.
    let shortcutDeck: CGRect?
    /// 64 pt quick-switcher taskbar centered in the crease (extending past both edges of the 40 pt fold
    /// band for comfortable reach) in `.laptop` pose; `nil` in other arrangements.
    let hingeTaskbar: CGRect?
    /// Optional modifier/key row. In `.laptop`, placed in the upper half between `shortcutDeck`
    /// and `hingeTaskbar` so the lower-half software keyboard never occludes it.
    let keyRow: CGRect?
    /// Primary haptic trackpad well.
    let trackpad: CGRect
    /// Floating status/gesture hint pill, kept clear of any fold band via `DuoPosture.offTheFold`.
    let hintFrame: CGRect

    /// Conservative bezel inset for `TrackpadPalmGuard`, tuned per posture.
    var edgeInset: CGFloat {
        switch arrangement {
        case .flat, .book: return 14
        case .laptop: return 10
        case .cover: return 8
        }
    }

    /// Header or Shortcut Deck always exposes a persistent keyboard toggle independent of UIKit
    /// keyboard frame reports (#663 safe).
    var keyboardDismissAlwaysVisible: Bool { true }

    /// One widget cell of the laptop deck's fixed 5 × 3 grid; nil outside `.laptop` or when no deck fits.
    var shortcutDeckCell: CGSize? {
        guard let deck = shortcutDeck else { return nil }
        let columns = CGFloat(Self.laptopDeckColumns)
        let rows = CGFloat(Self.laptopDeckRows)
        let spacing = Self.laptopDeckSpacing
        let width = (deck.width - (columns - 1) * spacing) / columns
        let height = (deck.height - (rows - 1) * spacing) / rows
        guard width > 0, height > 0 else { return nil }
        return CGSize(width: width, height: height)
    }

    // MARK: - Init

    init(
        size: CGSize,
        safeTop: CGFloat = 0,
        safeBottom: CGFloat = 0,
        coverColumn: CGFloat = 0,
        fold: FoldInfo = .inferred,
        keyboardTop: CGFloat? = nil,
        keyRowVisible: Bool = false
    ) {
        let clampedSize = CGSize(width: max(0, size.width), height: max(0, size.height))
        self.size = clampedSize

        let clampedCoverColumn = max(0, coverColumn)
        let arrangement = Self.resolveArrangement(
            size: clampedSize,
            coverColumn: clampedCoverColumn,
            fold: fold
        )
        self.arrangement = arrangement

        switch arrangement {
        case .laptop:
            let band = fold.horizontalBand!
            self.foldBand = band
            self.coverColumn = 0

            // Generous corner-safe insets for the Duo's rounded inner display corners (status bar is hidden).
            let sidePad: CGFloat = 24
            let gap: CGFloat = 10
            let contentWidth = max(0, clampedSize.width - 2 * sidePad)
            let topY = max(safeTop, 20)

            // Touch Bar / Hinge Taskbar sits directly IN the physical crease, centered vertically on band.midY.
            let taskbarY = (band.midY - Self.hingeTaskbarHeight / 2).rounded()
            let taskbarRect = CGRect(
                x: sidePad,
                y: taskbarY,
                width: contentWidth,
                height: Self.hingeTaskbarHeight
            )
            let upperLimit = max(topY, taskbarRect.minY - gap)

            let headerRect = CGRect(
                x: sidePad,
                y: topY,
                width: contentWidth,
                height: min(Self.laptopHeaderHeight, max(0, upperLimit - topY))
            )

            let keyRowRect: CGRect?
            let deckBottom: CGFloat
            if keyRowVisible {
                let krBottom = max(headerRect.maxY, upperLimit)
                let krHeight = min(Self.keyRowHeight, max(0, krBottom - (headerRect.maxY + gap)))
                if krHeight > 0 {
                    let krRect = CGRect(
                        x: sidePad,
                        y: krBottom - krHeight,
                        width: contentWidth,
                        height: krHeight
                    )
                    keyRowRect = krRect
                    deckBottom = krRect.minY - gap
                } else {
                    keyRowRect = nil
                    deckBottom = upperLimit
                }
            } else {
                keyRowRect = nil
                deckBottom = upperLimit
            }

            let deckTop = headerRect.maxY + gap
            let deckHeight = max(0, deckBottom - deckTop)
            let deckRect: CGRect? = deckHeight > 0
                ? CGRect(x: sidePad, y: deckTop, width: contentWidth, height: deckHeight)
                : nil

            let trackpadTop = max(ceil(band.maxY), taskbarRect.maxY) + Self.creaseBottomClearance
            let trackpadBottom = max(trackpadTop, clampedSize.height - max(safeBottom, 16))
            let trackpadRect = CGRect(
                x: sidePad,
                y: trackpadTop,
                width: contentWidth,
                height: max(0, trackpadBottom - trackpadTop)
            )

            self.header = headerRect
            self.leadingHeader = nil
            self.trailingHeader = nil
            self.shortcutDeck = deckRect
            self.hingeTaskbar = taskbarRect
            self.keyRow = keyRowRect
            self.trackpad = trackpadRect
            self.hintFrame = Self.centeredHint(in: trackpadRect, screenWidth: clampedSize.width, margin: sidePad, fold: fold)

        case .book:
            let band = fold.verticalBand!
            self.foldBand = band
            self.coverColumn = 0

            let sidePad: CGFloat = 24
            let gap: CGFloat = 10
            let topY = max(safeTop, 20)

            let leadingRight = max(sidePad, floor(band.minX) - Self.bookBandClearance)
            let leadingRect = CGRect(
                x: sidePad,
                y: topY,
                width: max(0, leadingRight - sidePad),
                height: Self.standardHeaderHeight
            )

            let trailingLeft = min(clampedSize.width - sidePad, ceil(band.maxX) + Self.bookBandClearance)
            let trailingRect = CGRect(
                x: trailingLeft,
                y: topY,
                width: max(0, clampedSize.width - sidePad - trailingLeft),
                height: Self.standardHeaderHeight
            )

            let bottomSafe = clampedSize.height - max(safeBottom, 12)
            let usableBottom: CGFloat
            if let kbTop = keyboardTop, kbTop < bottomSafe {
                usableBottom = max(leadingRect.maxY + gap, kbTop - Self.keyboardGap)
            } else {
                usableBottom = bottomSafe
            }

            let keyRowRect: CGRect?
            let trackpadBottom: CGFloat
            if keyRowVisible {
                // Place the compact key row cleanly on the wider page (leading on tie) so it never
                // crosses the vertical fold band.
                let useLeading = leadingRect.width >= trailingRect.width
                let krX = useLeading ? leadingRect.minX : trailingRect.minX
                let krW = useLeading ? leadingRect.width : trailingRect.width
                let krY = max(leadingRect.maxY + gap, usableBottom - Self.keyRowHeight)
                let krH = max(0, usableBottom - krY)
                if krW > 0, krH > 0 {
                    let rect = CGRect(x: krX, y: krY, width: krW, height: krH)
                    keyRowRect = rect
                    trackpadBottom = max(leadingRect.maxY + gap, rect.minY - gap)
                } else {
                    keyRowRect = nil
                    trackpadBottom = usableBottom
                }
            } else {
                keyRowRect = nil
                trackpadBottom = usableBottom
            }

            let trackpadTop = leadingRect.maxY + gap
            let trackpadRect = CGRect(
                x: sidePad,
                y: trackpadTop,
                width: max(0, clampedSize.width - 2 * sidePad),
                height: max(0, trackpadBottom - trackpadTop)
            )

            self.header = leadingRect
            self.leadingHeader = leadingRect
            self.trailingHeader = trailingRect
            self.shortcutDeck = nil
            self.hingeTaskbar = nil
            self.keyRow = keyRowRect
            self.trackpad = trackpadRect
            self.hintFrame = Self.centeredHint(in: trackpadRect, screenWidth: clampedSize.width, margin: sidePad, fold: fold)

        case .cover:
            self.foldBand = nil
            self.coverColumn = clampedCoverColumn

            let sidePad: CGFloat = 10
            let gap: CGFloat = 8
            let topY = max(safeTop, 8)
            let fullWidth = max(0, clampedSize.width - 2 * sidePad)
            let headerWidth = max(0, fullWidth - clampedCoverColumn)

            let headerRect = CGRect(
                x: sidePad,
                y: topY,
                width: headerWidth,
                height: Self.standardHeaderHeight
            )

            let bottomSafe = clampedSize.height - max(safeBottom, 10)
            let usableBottom: CGFloat
            if let kbTop = keyboardTop, kbTop < bottomSafe {
                usableBottom = max(headerRect.maxY + gap, kbTop - Self.keyboardGap)
            } else {
                usableBottom = bottomSafe
            }

            let keyRowRect: CGRect?
            let trackpadBottom: CGFloat
            if keyRowVisible {
                let krY = max(headerRect.maxY + gap, usableBottom - Self.compactKeyRowHeight)
                let krH = max(0, usableBottom - krY)
                if krH > 0 {
                    let rect = CGRect(x: sidePad, y: krY, width: fullWidth, height: krH)
                    keyRowRect = rect
                    trackpadBottom = max(headerRect.maxY + gap, rect.minY - gap)
                } else {
                    keyRowRect = nil
                    trackpadBottom = usableBottom
                }
            } else {
                keyRowRect = nil
                trackpadBottom = usableBottom
            }

            let trackpadTop = headerRect.maxY + gap
            let trackpadRect = CGRect(
                x: sidePad,
                y: trackpadTop,
                width: fullWidth,
                height: max(0, trackpadBottom - trackpadTop)
            )

            self.header = headerRect
            self.leadingHeader = nil
            self.trailingHeader = nil
            self.shortcutDeck = nil
            self.hingeTaskbar = nil
            self.keyRow = keyRowRect
            self.trackpad = trackpadRect
            self.hintFrame = Self.centeredHint(in: trackpadRect, screenWidth: clampedSize.width, margin: sidePad, fold: .known(nil))

        case .flat:
            self.foldBand = nil
            self.coverColumn = 0

            let sidePad: CGFloat = 24
            let gap: CGFloat = 10
            let topY = max(safeTop, 20)
            let contentWidth = max(0, clampedSize.width - 2 * sidePad)

            let headerRect = CGRect(
                x: sidePad,
                y: topY,
                width: contentWidth,
                height: Self.standardHeaderHeight
            )

            let bottomSafe = clampedSize.height - max(safeBottom, 12)
            let usableBottom: CGFloat
            if let kbTop = keyboardTop, kbTop < bottomSafe {
                usableBottom = max(headerRect.maxY + gap, kbTop - Self.keyboardGap)
            } else {
                usableBottom = bottomSafe
            }

            let keyRowRect: CGRect?
            let trackpadBottom: CGFloat
            if keyRowVisible {
                let krY = max(headerRect.maxY + gap, usableBottom - Self.keyRowHeight)
                let krH = max(0, usableBottom - krY)
                if krH > 0 {
                    let rect = CGRect(x: sidePad, y: krY, width: contentWidth, height: krH)
                    keyRowRect = rect
                    trackpadBottom = max(headerRect.maxY + gap, rect.minY - gap)
                } else {
                    keyRowRect = nil
                    trackpadBottom = usableBottom
                }
            } else {
                keyRowRect = nil
                trackpadBottom = usableBottom
            }

            let trackpadTop = headerRect.maxY + gap
            let trackpadRect = CGRect(
                x: sidePad,
                y: trackpadTop,
                width: contentWidth,
                height: max(0, trackpadBottom - trackpadTop)
            )

            self.header = headerRect
            self.leadingHeader = nil
            self.trailingHeader = nil
            self.shortcutDeck = nil
            self.hingeTaskbar = nil
            self.keyRow = keyRowRect
            self.trackpad = trackpadRect
            self.hintFrame = Self.centeredHint(in: trackpadRect, screenWidth: clampedSize.width, margin: sidePad, fold: .known(nil))
        }
    }

    // MARK: - Helpers

    private static func resolveArrangement(size: CGSize, coverColumn: CGFloat, fold: FoldInfo) -> Arrangement {
        if let band = fold.horizontalBand,
           band.minY >= minimumLaptopHalfHeight,
           size.height - band.maxY >= minimumLaptopHalfHeight {
            return .laptop
        }
        if fold.verticalBand != nil {
            return .book
        }
        if (size.width < 600 && size.height > size.width) || coverColumn > 0 {
            return .cover
        }
        return .flat
    }

    private static func centeredHint(in trackpad: CGRect, screenWidth: CGFloat, margin: CGFloat, fold: FoldInfo) -> CGRect {
        let maxW: CGFloat = 260
        let hintWidth = min(maxW, max(0, trackpad.width - 24))
        let hintH = min(Self.hintHeight, max(0, trackpad.height))
        let rawX = trackpad.midX - hintWidth / 2
        let safeX = DuoPosture.offTheFold(x: rawX, width: hintWidth, screenWidth: screenWidth, margin: margin, fold: fold)
        let hintY = max(trackpad.minY, trackpad.maxY - hintH - 12)
        return CGRect(x: safeX, y: hintY, width: hintWidth, height: hintH)
    }
}

/// One widget in a phone's laptop-pose 5 × 3 grid: its kind (a `TrackpadShortcut` id,
/// `LaptopWidgetLayout.volumeKind` or `.spotifyKind`) and the rectangle of cells it spans.
/// `width`/`height` are cells, at least 1; position + size stay inside the grid.
struct LaptopWidget: Equatable, Codable, Identifiable {
    var kind: String
    var column: Int
    var row: Int
    var width: Int
    var height: Int

    var id: String { kind }
    var columnEnd: Int { column + width }
    var rowEnd: Int { row + height }

    func intersects(_ other: LaptopWidget) -> Bool {
        column < other.columnEnd && other.column < columnEnd && row < other.rowEnd && other.row < rowEnd
    }

    /// Whether its rectangle is inside the 5 × 3 grid.
    var isInsideGrid: Bool {
        width >= 1 && height >= 1 && column >= 0 && row >= 0
            && column + width <= LaptopWidgetLayout.columns && row + height <= LaptopWidgetLayout.rows
    }
}

/// One device's laptop-pose widget layout: widgets with positions and sizes on the fixed 5 × 3
/// grid, stored only on that phone so several phones can each arrange their own. Pure Foundation
/// so `trackpad-only-duo` compiles and tests it.
///
/// Storage: JSON `[LaptopWidget]` under `storageKey`. Older builds stored `[String?]` (15 1 × 1
/// slots); those decode into 1 × 1 widgets at their old cells, so an arrangement made before sizes
/// existed keeps its places. Empty/missing storage means "use the shortcuts chosen in Sill for Mac".
struct LaptopWidgetLayout: Equatable, Codable {
    static let columns = TrackpadOnlyLayout.laptopDeckColumns
    static let rows = TrackpadOnlyLayout.laptopDeckRows
    static let slotCount = columns * rows
    /// Widget kind keys beyond the shortcut ids (same words as `Widgets.volumeKind`/`.spotifyKind`).
    static let volumeKind = "volume"
    static let spotifyKind = "spotify"
    /// Per-device UserDefaults key.
    static let storageKey = "Sill.trackpadLaptopWidgets"

    private(set) var widgets: [LaptopWidget]

    init(widgets: [LaptopWidget] = []) {
        self.widgets = widgets
    }

    /// The size a widget gets when added from the catalog: Spotify 3 × 1 (cover, song, controls),
    /// everything else 1 × 1 (the volume slider's default is a vertical 1 × 1).
    static func defaultSize(for kind: String) -> (width: Int, height: Int) {
        kind == spotifyKind ? (3, 1) : (1, 1)
    }

    /// Layout with `ids` placed as 1 × 1 in reading order (the fallback from the Mac's Trackpad
    /// Shortcuts); duplicates and overflow past 15 are ignored.
    static func filled(_ ids: [String]) -> LaptopWidgetLayout {
        var layout = LaptopWidgetLayout()
        for id in ids { _ = layout.add(id, width: 1, height: 1) }
        return layout
    }

    func widget(_ kind: String) -> LaptopWidget? {
        widgets.first { $0.kind == kind }
    }

    func index(of kind: String) -> Int? {
        widgets.firstIndex { $0.kind == kind }
    }

    /// Whether a widget of this kind and rectangle fits inside the grid and overlaps nothing else
    /// (`ignoring`: the widget being moved or resized).
    func canPlace(_ kind: String, column: Int, row: Int, width: Int, height: Int, ignoring: String? = nil) -> Bool {
        let candidate = LaptopWidget(kind: kind, column: column, row: row, width: width, height: height)
        guard candidate.isInsideGrid else { return false }
        return widgets.allSatisfy { $0.kind == ignoring || !$0.intersects(candidate) }
    }

    /// Adds `kind` at its default size in the first free place (scanning rows then columns). A
    /// Spotify bar with no 3-cell run free tries 2 × 1, then 1 × 1, so it can always fit a single
    /// cell. Returns the new widget's index, the existing index if already placed, or nil if full.
    @discardableResult
    mutating func add(_ kind: String, width: Int? = nil, height: Int? = nil) -> Int? {
        if let existing = index(of: kind) { return existing }
        let wanted = Self.defaultSize(for: kind)
        let w = width ?? wanted.width
        let h = height ?? wanted.height
        var sizes: [(Int, Int)] = [(w, h)]
        if kind == Self.spotifyKind, w > 1 {
            sizes.append((2, 1))
            sizes.append((1, 1))
        }
        for (cw, ch) in sizes {
            for r in 0..<Self.rows {
                for c in 0..<Self.columns where canPlace(kind, column: c, row: r, width: cw, height: ch) {
                    widgets.append(LaptopWidget(kind: kind, column: c, row: r, width: cw, height: ch))
                    sort()
                    return index(of: kind)
                }
            }
        }
        return nil
    }

    /// Moves `kind` so its top-left is at (`column`, `row`). Into free space it moves; onto one
    /// other widget of the exact same size it swaps; otherwise it does nothing and returns false.
    @discardableResult
    mutating func move(_ kind: String, toColumn column: Int, row: Int) -> Bool {
        guard let i = index(of: kind) else { return false }
        let original = widgets[i]
        var moved = original
        moved.column = column
        moved.row = row
        let hits = widgets.indices.filter { $0 != i && widgets[$0].intersects(moved) }
        if moved.isInsideGrid, hits.isEmpty {
            widgets[i] = moved
            sort()
            return true
        }
        if hits.count == 1, let j = hits.first {
            let other = widgets[j]
            if other.width == moved.width, other.height == moved.height, !moved.isInsideGrid == false,
               moved.column == other.column, moved.row == other.row {
                var swapped = other
                swapped.column = original.column
                swapped.row = original.row
                widgets[i] = moved
                widgets[j] = swapped
                sort()
                return true
            }
        }
        return false
    }

    /// Resizes the widget anchored at its top-left, clamped to the grid; refused (false) when the
    /// new rectangle would overlap another widget, leaving the layout unchanged.
    @discardableResult
    mutating func resize(_ kind: String, width: Int, height: Int) -> Bool {
        guard let i = index(of: kind) else { return false }
        var w = widgets[i]
        w.width = min(max(1, width), Self.columns - w.column)
        w.height = min(max(1, height), Self.rows - w.row)
        guard w.isInsideGrid, widgets.indices.allSatisfy({ $0 == i || !widgets[$0].intersects(w) }) else { return false }
        widgets[i] = w
        return true
    }

    /// The largest size `kind` can take keeping its top-left and overlapping nothing else.
    func maxSize(of kind: String) -> (width: Int, height: Int)? {
        guard let w = widget(kind) else { return nil }
        var maxW = Self.columns - w.column
        var maxH = Self.rows - w.row
        for other in widgets where other.kind != kind {
            // A blocker only limits a size it sits beside the widget's top or bottom rows.
            if other.row < w.row + w.height && w.row < other.rowEnd {
                if other.columnEnd > w.column && other.column < w.column + maxW { maxW = max(w.width, other.column - w.column) }
            }
            if other.column < w.column + w.width && w.column < other.columnEnd {
                if other.rowEnd > w.row && other.row < w.row + maxH { maxH = max(w.height, other.row - w.row) }
            }
        }
        return (max(1, maxW), max(1, maxH))
    }

    mutating func remove(_ kind: String) {
        widgets.removeAll { $0.kind == kind }
    }

    mutating func remove(at index: Int) {
        guard widgets.indices.contains(index) else { return }
        widgets.remove(at: index)
    }

    /// Drops unknown kinds, duplicates, out-of-grid and overlapping widgets in storage order,
    /// keeping every valid widget where it is.
    func resolved(valid: Set<String>) -> LaptopWidgetLayout {
        var result = LaptopWidgetLayout()
        for w in widgets where valid.contains(w.kind) {
            guard w.isInsideGrid, result.index(of: w.kind) == nil, !result.widgets.contains(where: { $0.intersects(w) }) else { continue }
            result.widgets.append(w)
        }
        return result
    }

    private mutating func sort() {
        widgets.sort { ($0.row, $0.column) < ($1.row, $1.column) }
    }

    func encoded() -> String? {
        guard let data = try? JSONEncoder().encode(widgets) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func decoded(_ raw: String?) -> LaptopWidgetLayout? {
        guard let raw, !raw.isEmpty, let data = raw.data(using: .utf8) else { return nil }
        if let widgets = try? JSONDecoder().decode([LaptopWidget].self, from: data) {
            return LaptopWidgetLayout(widgets: widgets)
        }
        // Older storage: `[String?]`, one widget per cell in reading order.
        if let slots = try? JSONDecoder().decode([String?].self, from: data) {
            var widgets: [LaptopWidget] = []
            for (index, cell) in slots.prefix(slotCount).enumerated() {
                guard let kind = cell, !widgets.contains(where: { $0.kind == kind }) else { continue }
                widgets.append(LaptopWidget(kind: kind, column: index % columns, row: index / columns, width: 1, height: 1))
            }
            return LaptopWidgetLayout(widgets: widgets)
        }
        return nil
    }
}
