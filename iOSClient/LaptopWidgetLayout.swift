import Foundation
import CoreGraphics

// The laptop pose's widgets as data (Trackpad Only on an iPhone Duo): which are where, at what size, how they are stored,
// and where the grid and its editor put them. Foundation and CoreGraphics only, checked by Tests/checks/trackpad-only-duo.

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

    /// Whether the two share a cell. One outside the grid is nowhere on it, so it shares none.
    func intersects(_ other: LaptopWidget) -> Bool {
        guard isInsideGrid, other.isInsideGrid else { return false }
        return column < other.column + other.width && other.column < column + width
            && row < other.row + other.height && other.row < row + height
    }

    /// Whether its rectangle is inside the 5 × 3 grid. Taken by subtraction from the grid's own size, as the numbers
    /// come from storage: a damaged one added up trapped, and the app with it, at every launch.
    var isInsideGrid: Bool {
        width >= 1 && height >= 1
            && (0..<LaptopWidgetLayout.columns).contains(column) && (0..<LaptopWidgetLayout.rows).contains(row)
            && width <= LaptopWidgetLayout.columns - column && height <= LaptopWidgetLayout.rows - row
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
    /// Shortcuts); duplicates are ignored, and so is what is past 15 (`leftOut` names those).
    static func filled(_ ids: [String]) -> LaptopWidgetLayout {
        var layout = LaptopWidgetLayout()
        for id in ids { _ = layout.add(id, width: 1, height: 1) }
        return layout
    }

    /// The ids `filled` has no cell for, in order: the Mac offers sixteen shortcuts and the grid holds fifteen.
    static func leftOut(_ ids: [String]) -> [String] {
        let placed = filled(ids)
        return ids.filter { placed.index(of: $0) == nil }
    }

    /// Whether a widget lies over this cell.
    func isTaken(column: Int, row: Int) -> Bool {
        !canPlace("", column: column, row: row, width: 1, height: 1)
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
        guard moved.isInsideGrid else { return false }
        let hits = widgets.indices.filter { $0 != i && widgets[$0].intersects(moved) }
        if hits.isEmpty {
            widgets[i] = moved
            sort()
            return true
        }
        if hits.count == 1, let j = hits.first {
            let other = widgets[j]
            if other.width == moved.width, other.height == moved.height,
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

    /// The largest size up to the one asked for that `kind` can take with its top-left kept and nothing overlapped
    /// (the wider of two as large): what its corner shows as it is dragged into a neighbour. Nil for no such widget.
    func fitting(_ kind: String, width: Int, height: Int) -> (width: Int, height: Int)? {
        guard let w = widget(kind), w.isInsideGrid else { return nil }
        let maxW = min(max(1, width), Self.columns - w.column), maxH = min(max(1, height), Self.rows - w.row)
        var best = (width: 1, height: 1)
        for tall in 1...maxH {
            for wide in 1...maxW where canPlace(kind, column: w.column, row: w.row, width: wide, height: tall, ignoring: kind) {
                if (wide * tall, wide) > (best.width * best.height, best.width) { best = (wide, tall) }
            }
        }
        return best
    }

    mutating func remove(_ kind: String) {
        widgets.removeAll { $0.kind == kind }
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

/// The grid's cells in points: the deck's, the editor's and the preview's, all placed by this one rule.
struct LaptopWidgetGrid: Equatable {
    let cell: CGSize
    let spacing: CGFloat

    init(size: CGSize, spacing: CGFloat = TrackpadOnlyLayout.laptopDeckSpacing) {
        let columns = CGFloat(LaptopWidgetLayout.columns), rows = CGFloat(LaptopWidgetLayout.rows)
        self.spacing = spacing
        cell = CGSize(width: max(0, (size.width - (columns - 1) * spacing) / columns),
                      height: max(0, (size.height - (rows - 1) * spacing) / rows))
    }

    /// The rectangle of a widget, from the grid's top-left corner.
    func frame(_ w: LaptopWidget) -> CGRect {
        CGRect(x: CGFloat(w.column) * (cell.width + spacing), y: CGFloat(w.row) * (cell.height + spacing),
               width: CGFloat(w.width) * cell.width + CGFloat(w.width - 1) * spacing,
               height: CGFloat(w.height) * cell.height + CGFloat(w.height - 1) * spacing)
    }

    /// How many whole cells a drag of `translation` is, to the nearest.
    func cells(for translation: CGSize) -> (columns: Int, rows: Int) {
        guard cell.width > 0, cell.height > 0 else { return (0, 0) }
        return (Int((translation.width / (cell.width + spacing)).rounded()), Int((translation.height / (cell.height + spacing)).rounded()))
    }

    /// The resize corner's touch area on a card of `size`, in the card's space: 44 pt centred on its bottom-right corner,
    /// so most of it lies outside the card. Inside it, at 52 pt, it took nearly every touch meant for a 1 × 1 card.
    static func handle(on size: CGSize) -> CGRect {
        CGRect(x: size.width - handleSide / 2, y: size.height - handleSide / 2, width: handleSide, height: handleSide)
    }
    static let handleSide: CGFloat = 44
}

/// Where the layout editor puts its preview and its grid: on the two pages around the Duo's fold where each has the
/// room Settings asks of a page (SettingsPane), else all in one.
struct LaptopEditorPages: Equatable {
    /// The header and the preview's page; everything where there is one page.
    let head: CGRect
    /// The grid and the catalog's page, past the fold; nil with one page.
    let editor: CGRect?

    init(size: CGSize, fold: FoldInfo, minPage: CGFloat, minColumn: CGFloat) {
        if let band = fold.horizontalBand, band.minY >= minPage, size.height - band.maxY >= minPage {
            head = CGRect(x: 0, y: 0, width: size.width, height: band.minY)
            editor = CGRect(x: 0, y: band.maxY, width: size.width, height: size.height - band.maxY)
        } else if let band = fold.verticalBand, band.minX >= minColumn, size.width - band.maxX >= minColumn {
            head = CGRect(x: 0, y: 0, width: band.minX, height: size.height)
            editor = CGRect(x: band.maxX, y: 0, width: size.width - band.maxX, height: size.height)
        } else {
            head = CGRect(origin: .zero, size: size)
            editor = nil
        }
    }
}
