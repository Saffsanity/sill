import CoreGraphics

/// Where Settings' list comes to rest while the iPhone Duo is half open with its fold across the list (the laptop pose, held
/// upright): the fold line between two rows, up to half a row from where it would have stopped (Noah, 2026-12-28: "For
/// settings on the fold when the duo is folded in portrait, let's go with B"). It stays one list over the whole screen (#677);
/// iOS marks 40 pt at the fold and a row is 44 pt at least, so the two rows' edges are still in the curve.
///
/// Pure, so Tests/checks/settings-fold compiles it on its own. SettingsFoldRest.swift hands it what the rows say of themselves
/// and gives its answer to the scroll view.
enum SettingsFold {
    /// The list goes no further than this by itself, two rows' least height. A row up to 160 pt tall is never left on the fold;
    /// in the middle of a taller one (long words at the largest text) it stops where it would have.
    static let farthest: CGFloat = 88
    /// Two rows further apart than this have something between them that said nothing of itself, a heading: the fold line goes
    /// to that gap's ends, never through its middle.
    static let gap: CGFloat = 18

    /// From a row's top to its bottom, counted from the top of the list's first.
    struct Span: Equatable {
        var top: CGFloat
        var bottom: CGFloat
    }

    /// How far down `list`, the scroll view's frame, the fold line is: the middle of `band`, both in one space. Nil, and nothing
    /// changes, without a fold across the screen or with one not wholly inside the list (the keyboard up under a search).
    static func line(_ band: CGRect?, list: CGRect) -> CGFloat? {
        guard let band, band.width >= band.height, band.minY >= list.minY, band.maxY <= list.maxY else { return nil }
        return band.midY - list.minY
    }

    /// Where a list may have the fold line, from its top down: between two rows (`rows`: a card, the words under one, a notice)
    /// and between two of one card (`lines`, where the lower begins).
    static func seams(_ rows: [Span], lines: [CGFloat]) -> [CGFloat] {
        let rows = rows.filter { $0.bottom - $0.top > 1 }.sorted { $0.top < $1.top }
        guard let first = rows.first else { return [] }
        var seams = [first.top], end = first.bottom
        for row in rows.dropFirst() {
            if row.top - end > gap {
                seams += [end, row.top]
            } else if row.top >= end - 1 {
                seams.append((end + row.top) / 2)
            }
            end = max(end, row.bottom)
        }
        seams.append(end)
        return (seams + lines.filter { $0 > first.top && $0 < end }).sorted()
    }

    /// Where a scroll ends that began at `from` and would stop at `to` (how far down the list, `furthest` its end). `line`: this
    /// file's `line`.
    /// - The top and the end stay as they are, so both can be reached.
    /// - Within half a row of them the nearest place between two rows may be past the list's end: then it stops where it would.
    /// - Nothing moved: the scroll view asks as its size or its rows change too, and a switch turned must not move the list.
    static func rest(from: CGFloat, to: CGFloat, line: CGFloat?, seams: [CGFloat], furthest: CGFloat) -> CGFloat {
        guard let line, abs(to - from) > 0.5, to > 0, to < furthest - 0.5 else { return to }
        let places = seams.map { $0 - line }
        guard let away = places.map({ abs($0 - to) }).min(), away <= farthest else { return to }
        // Of two as near, the one further on.
        return places.filter { abs($0 - to) <= away + 0.01 && $0 >= 0 && $0 <= furthest }.max() ?? to
    }
}
