import CoreGraphics

/// How Settings' menus move and what going back finds (Noah, 2026-12-22, on his iPhone Duo's cover: "When entering menus,
/// text size shifts and it looks unnatural … Also going backwards to main settings page doesnt remember your location from
/// before when it should"; docs/settings-pane-plan.md, "Menus"). A menu's page slides over the first screen from the
/// trailing edge, as iOS's own navigation does, the first screen staying where it is under it; the swipe back draws the page
/// with the finger. Nothing in either screen changes its size or its place in it while they move (SettingsPager).
///
/// Pure (CoreGraphics, and SettingsMenus' names), so Tests/checks/settings-look compiles it with SettingsMenus.swift.
enum SettingsMotion {
    /// Under a page the first screen stands this share of the pane's width toward the leading edge, and comes back with the
    /// page's going.
    static let under: CGFloat = 0.3
    /// How dark the first screen is under a page: the two share one background, so without it the page's edge would not show.
    static let shade: Double = 0.35
    /// The page's leading edge casts a shadow this wide on the first screen.
    static let edge: CGFloat = 12

    /// Where the first screen stands from the pane's leading edge (0: in its place): `open`, a page is over it; `pull`, how
    /// far a finger has drawn the page back, 0…1 of the width.
    static func first(width: CGFloat, open: Bool, pull: CGFloat) -> CGFloat {
        open ? -under * width * (1 - share(pull)) : 0
    }

    /// Where the page stands from the pane's leading edge while a finger draws it back.
    static func page(width: CGFloat, pull: CGFloat) -> CGFloat { width * share(pull) }

    /// The first screen's darkness under the page.
    static func shade(open: Bool, pull: CGFloat) -> Double { open ? shade * Double(1 - share(pull)) : 0 }

    // Two pages side by side (SettingsBook): all the pages move as one strip, `turn` a page (SettingsPane.Layout).

    /// How far a finger has drawn the strip back, 0…1 of a page, `pull` of the pane's width gone: the pages stay under it.
    static func strip(pull: CGFloat, width: CGFloat, turn: CGFloat) -> CGFloat { turn > 0 ? share(pull * width / turn) : 0 }

    /// How far from where it is laid out everything is drawn, toward the trailing edge: laid out for `level`, the menus opened
    /// one in another, and drawn as at `at`, anywhere between two (1.5: half way).
    static func strip(level: CGFloat, at: CGFloat, turn: CGFloat) -> CGFloat { (level - at) * turn }

    private static func share(_ pull: CGFloat) -> CGFloat { min(max(pull, 0), 1) }
}

/// A place in a screen's scrolling rows, told by a row and not by a distance, so it is the same place on a screen of another
/// size: a menu's row or a group's (`Mark`), and how far down the room it stands.
struct SettingsPlace: Equatable {
    enum Mark: Hashable, Sendable {
        case menu(SettingsMenus.Page)
        case row(SettingsMenus.Row)
        /// One of Favorites' rows (SettingsFavorites).
        case favorite(SettingsMenus.Setting)
    }

    /// A mark as it stands: its top from the scroll view's top (`top`) and from its rows' first (`from`), its height, and
    /// the scroll view's (`room`; 0 where the rows fit and nothing scrolls).
    struct Seen: Equatable, Sendable {
        var top: CGFloat
        var from: CGFloat
        var height: CGFloat
        var room: CGFloat

        /// How far its rows are scrolled.
        var scrolled: CGFloat { from - top }
        /// Whole in view.
        var whole: Bool { top >= -0.5 && top + height <= room + 0.5 }
        /// How far down the room it stands: 0 at the top, 1 at the bottom, whatever the room and its own height.
        var share: CGFloat { room > height ? min(max(top / (room - height), 0), 1) : 0 }
    }

    let mark: Mark
    /// How far down the room the mark goes back to (`Seen.share`), or nil: the rows stood at their top, so they stay there,
    /// scrolled only as far as shows the mark.
    let share: CGFloat?

    /// Where a finger left the rows: the first mark whole in view, or, where none is (a group taller than the room), the one
    /// that reaches into it from above, at the top. Nil: at their top, where a screen begins anyway.
    static func left(_ seen: [Mark: Seen]) -> SettingsPlace? {
        let scrolled = seen.filter { $0.value.room > 0 && $0.value.scrolled > 0.5 }.sorted { $0.value.from < $1.value.from }
        if let first = scrolled.first(where: { $0.value.whole }) { return SettingsPlace(mark: first.key, share: first.value.share) }
        return scrolled.first { $0.value.top + $0.value.height > 0 }.map { SettingsPlace(mark: $0.key, share: 0) }
    }

    /// Where the first screen goes back to from `page`'s menu: that menu's row where it stood as it was tapped.
    static func opening(_ page: SettingsMenus.Page, _ seen: [Mark: Seen]) -> SettingsPlace {
        let mark = Mark.menu(page)
        guard let at = seen[mark], at.room > 0, at.scrolled > 0.5 else { return SettingsPlace(mark: mark, share: nil) }
        return SettingsPlace(mark: mark, share: at.share)
    }
}

/// Where the person left a screen of Settings, through whatever lays it out again: a turn, a fold, or Settings closed and
/// opened. The scroll view itself keeps its place while nothing does (the first screen stays under a page); laid out again it
/// begins at its top, or at the same distance down rows of another height, and says so like any scroll: what it says within
/// `settle` of a new layout is that layout's, not the person's, and changes nothing here. So any number of folds in a row goes
/// back to the place they began from.
struct SettingsPlaceMemory {
    /// A new layout's own scrolling is over by then: the pane's and a turn's motions are 0.45 s at most.
    static let settle: Double = 0.6

    typealias Mark = SettingsPlace.Mark
    typealias Seen = SettingsPlace.Seen

    /// Every mark as it stands in this layout, as the ones before had it, and as the person last left it, in which layout.
    private var now: [Mark: Seen] = [:]
    private var before: [Mark: Seen] = [:]
    private var left: [Mark: Seen] = [:]
    private var leftIn: AnyHashable?
    /// The menu opened last, where its row stood, until the rows are scrolled again.
    private var opened: SettingsPlace?
    private var layout: AnyHashable?
    private var laidOutAt = -Double.infinity

    init() {}

    /// Where a screen laid out again goes: nil, its top.
    var place: SettingsPlace? { opened ?? SettingsPlace.left(left) }

    /// A mark stands so in `layout` (the pane's size and arrangement, and which opening of Settings it is) at `time`.
    mutating func stands(_ mark: Mark, _ seen: Seen, layout: AnyHashable, at time: Double) {
        laidOut(layout, at: time)
        guard seen.room > 0 else { return }          // the rows fit: nothing scrolls, so nothing was left anywhere
        let moved = abs(seen.scrolled - (standing(mark)?.scrolled ?? 0)) > 0.5
        now[mark] = seen
        guard moved, time - laidOutAt >= Self.settle else { return }
        // A finger moved the rows: the place is where it leaves them. Every mark's as it stands in this layout, for a
        // fold's two halves scroll apart, and one that does not move says nothing.
        opened = nil
        if leftIn != layout {
            left = now
            leftIn = layout
        }
        left[mark] = seen
    }

    /// The pane is laid out as `layout` from `time` on.
    mutating func laidOut(_ layout: AnyHashable, at time: Double) {
        guard layout != self.layout else { return }
        self.layout = layout
        laidOutAt = time
        before.merge(now) { $1 }
        now = [:]
    }

    /// `mark` as it stands: told again only when it changes, so one a new layout left as it was stands as before.
    private func standing(_ mark: Mark) -> Seen? { now[mark] ?? before[mark] }

    /// `page`'s menu was tapped.
    mutating func opens(_ page: SettingsMenus.Page) {
        opened = SettingsPlace.opening(page, standing(.menu(page)).map { [.menu(page): $0] } ?? [:])
    }

    /// `mark`'s row is taken out of the screen (a favorite deleted): nothing was left at it.
    mutating func gone(_ mark: Mark) {
        now[mark] = nil
        before[mark] = nil
        left[mark] = nil
    }

    /// Another screen's rows from here on (a page opening): nothing is left anywhere.
    mutating func forget() { self = SettingsPlaceMemory() }
}

/// Settings opened again as it was closed, the same size and arrangement: each of its scroll views begins where its rows stood.
///
/// Until 2026-12-24 the rows were scrolled to their place as the pane appeared, and every opening that did it ran at half the
/// screen's rate from its first frame to its last (Noah's iPhone Duo: 7 of 7, and none of the 3 that had nowhere to go back to;
/// docs/full-rate-plan.md, "Why every opening after a menu's page was slow"). So the scroll view is made at its place, as a share
/// of how far its rows go, and nothing is scrolled while the pane comes up. A turn or a fold meanwhile lays the rows out anew:
/// that is SettingsPlaceMemory's, by the row.
struct SettingsStarts {
    /// One scroll view's rows: how far they are scrolled, and the furthest they go (nil: not told yet).
    private struct Rows {
        var scrolled: CGFloat = 0
        var furthest: CGFloat?
    }
    /// The rows as they stand in this layout, and as they stood when Settings was last closed, by scroll view.
    private var now: [AnyHashable: Rows] = [:]
    private var closed: [AnyHashable: Rows] = [:]
    private var opening: AnyHashable?
    private var shape: AnyHashable?
    /// This opening began in the shape the last one ended in, and has it still.
    private var same = false

    init() {}

    /// Settings, opened as `opening`, is laid out in `shape`. Said before anything is asked or told; again and again.
    mutating func laidOut(_ opening: AnyHashable, _ shape: AnyHashable) {
        guard opening != self.opening || shape != self.shape else { return }
        same = opening != self.opening && shape == self.shape
        closed = same ? now : [:]
        now = [:]
        self.opening = opening
        self.shape = shape
    }

    /// That is the layout now: a row that tells of another, one that is going, is not heard.
    func isNow(_ opening: AnyHashable, _ shape: AnyHashable) -> Bool { opening == self.opening && shape == self.shape }

    /// The rows of the scroll view `part` stand so far down.
    mutating func stands(_ part: AnyHashable, scrolled: CGFloat) { now[part, default: Rows()].scrolled = scrolled }
    /// And go so far.
    mutating func goes(_ part: AnyHashable, furthest: CGFloat) { now[part, default: Rows()].furthest = furthest }

    /// Nothing is to be scrolled to its place: each scroll view begins there.
    var begins: Bool { same }
    /// Where `part` begins, 0…1 of how far its rows go; nil, at their top.
    func start(_ part: AnyHashable) -> CGFloat? {
        guard same, let rows = closed[part], let furthest = rows.furthest, furthest > 0.5, rows.scrolled > 0.5 else { return nil }
        return min(rows.scrolled / furthest, 1)
    }
    /// Its rows did not fit when Settings was closed, so they are not laid out once more to see whether they do.
    func scrolls(_ part: AnyHashable) -> Bool { same && (closed[part]?.furthest ?? 0) > 0.5 }
}
