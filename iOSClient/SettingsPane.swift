import CoreGraphics

/// Settings as a whole-screen pane on every device and in every layout (docs/settings-pane-plan.md; Noah,
/// 2026-11-18: "Whole screen everywhere: Settings covers the stream completely on every device, with Done to go
/// back, like a settings page"): where its two parts go on the stream screen, around the iPhone Duo's fold, on
/// which screens they are two pages side by side (SettingsBook draws those), and what each way of closing it brings. The parts are HostSettingsPanel's: the Mac's (the header with Done, the
/// Mac's groups, Disconnect) and this device's (This iPad's group, Take the Tour, the version); a feature's rows
/// go in the one whose they are.
///
/// Pure (CoreGraphics, and DuoPosture's FoldInfo), so Tests/checks/settings-pane compiles it with
/// DuoPosture.swift and checks it at every size, both ways round and around every fold.
enum SettingsPane {
    // MARK: - Where the parts go

    /// From the safe area's sides, and a fold's page's edges, to a column.
    static let margin: CGFloat = 16
    /// The book pose keeps a column to each page only where each gets at least this (the Duo's pages give
    /// 423.5 pt); a fold whose pages are narrower is not kept to (no device has one).
    static let minColumn: CGFloat = 300
    /// Two pages side by side from this much screen (`sideBySide`).
    static let twoFrom = CGSize(width: 800, height: 560)
    /// No column wider than this, so a row's words and its control stay near each other on an iPad.
    static let maxColumn: CGFloat = 600
    /// The card a tapped badge opens (`Layout.note`): at most this wide, as the HDR notice in the picture, and this far from its badge
    /// and from its page's ends.
    static let noteWidest: CGFloat = 340
    static let noteGap: CGFloat = 8
    /// Under Disconnect pinned at the screen's foot, where the screen has no home indicator (`Layout.footBottom`).
    static let footGap: CGFloat = 16
    /// Between a menu's page's way back and the page's name under it, at the ordinary text size (it grows with the text):
    /// the pane's margin, which the header keeps from the screen's top and the rows from the header, and clear of the way
    /// back's tap area, 11 pt past its words (Noah, 2026-12-22: "in sub menus the titles are close to the return to main
    /// settings button").
    static let titleGap: CGFloat = 16

    /// Whether Settings has two pages side by side on a screen (or an iPad's window) of `area`, all of it, its safe areas
    /// too (Noah, 2026-12-25: "2 pages only when the screen is wider than tall and at least 800 by 560 points"): the iPhone
    /// Duo's inner display on its side, half open like a book or flat, an iPad on its side and a window of one that large.
    /// Every device upright, an iPhone on its side, the Duo's cover and a smaller window have one list.
    static func sideBySide(_ area: CGSize) -> Bool {
        area.width > area.height && area.width >= twoFrom.width && area.height >= twoFrom.height
    }
    /// The card a tap on the connection's line opens (ConnectionPane).
    enum CardPlace: Equatable { case sheet, centre, page }
    static let maxCard: CGFloat = 430
    static let cardGap: CGFloat = 8
    /// A screen at least this wide and this tall has the card in its middle (an iPad's, the Duo's open flat).
    static let cardCentres: CGFloat = 600
    /// The least height below (and above) the laptop pose's fold for the card to be a page there.
    static let minCardPage: CGFloat = 200
    /// Whether a finger that lets go of the sheet closes it: drawn down far enough, or thrown there.
    static func closesCard(drawn: CGFloat, heading: CGFloat) -> Bool { drawn > 0 && (drawn > 90 || heading > 220) }

    /// A scroll view's edges, from its leading one (the pure layout's names for SwiftUI's `Edge.Set`).
    struct Edges: OptionSet, Equatable {
        let rawValue: Int
        static let top = Edges(rawValue: 1)
        static let leading = Edges(rawValue: 2)
        static let bottom = Edges(rawValue: 4)
        static let trailing = Edges(rawValue: 8)
        static let all: Edges = [.top, .leading, .bottom, .trailing]
    }

    /// Where the pane's parts go on a stream screen of `size` (the screen less its top and side safe areas,
    /// down to its bottom edge: the layouts' own space, in which the fold is given). Two pages side by side on a large
    /// screen on its side (`sideBySide`, Noah, 2026-12-25), around the iPhone Duo's fold in the book pose; else one
    /// column, the laptop pose among them, its rows running across the fold as they scroll (Noah, 2026-12-25: "just one
    /// list that scrolls the entire screen") (Noah, 2026-11-23: "Settings should
    /// not be 2 columns, please make it 1 column"). Each part's
    /// scroll view spans its page, the whole screen in one column, out to the screen's edges, and its column lies
    /// inside it, so a drag anywhere on the pane scrolls the rows (Noah, 2026-11-23: "on iPad in landscape, you
    /// have to touch the middle 3rd of the display to scroll instead of anywhere on the screen").
    struct Layout: Equatable {
        enum Arrangement: String, Equatable {
            /// One scroll view under the header, Disconnect under it: both parts in one column.
            case oneColumn = "one column"
            /// Two pages side by side (`sideBySide`), a column on each: the Mac's part on the leading page and this
            /// device's on the trailing one at the start, then whatever SettingsMenus.leaves puts there. In the book pose
            /// the pages stand either side of the fold's band; elsewhere each is half the screen.
            case twoColumns = "two columns"
        }

        let size: CGSize
        let arrangement: Arrangement
        /// The Mac's part in the leading-edge space: x from the screen's leading edge (its left in English, its
        /// right in Arabic or Hebrew), y from its top. In one column the column both parts share.
        let mac: CGRect
        /// This device's part in that space: the trailing page's column, or `mac` in one column.
        let device: CGRect
        /// The Mac's part's scroll view in that space, its column `mac` inside it: the whole screen in one
        /// column, the leading of two pages from the screen's edge to the fold's band or the middle. At the screen's sides it reaches into the safe area beside the
        /// stream screen (`leadingInset`, `trailingInset`: an iPhone on its side, by its sensor housing; the
        /// Duo's cover, by its camera), so x may be less than 0 and the right edge past the width. x and width
        /// are the scroll view's own; y and height its part's, whose top the pinned header takes and whose foot
        /// Disconnect does, where the part has them.
        let macScroll: CGRect
        /// This device's part's: the book pose's trailing page from the fold's band to the screen's edge, into the
        /// safe area beside it as `macScroll`; in one column `macScroll`, the scroll view both parts share.
        let deviceScroll: CGRect
        /// The fold's band in that space, when the parts keep off it (the book pose); nil otherwise.
        let band: CGRect?
        /// What the content keeps clear of at the screen's bottom edge (the home indicator).
        let bottom: CGFloat
        let rightToLeft: Bool

        /// `topInset`: the safe area's over the stream screen, which only the rule for two pages asks for.
        /// `bottomInset`: the safe area's at the bottom edge. `leadingInset`, `trailingInset`: the safe area's
        /// beside the stream screen at its leading and trailing edges (the side the person reads from first, and
        /// the other), into which the scroll views reach. `fold`: the Duo's fold across the screen
        /// (StreamScreen's `\.duoFold`), in the screen's own space, left to right.
        init(size: CGSize, topInset: CGFloat = 0, bottomInset: CGFloat, leadingInset: CGFloat = 0, trailingInset: CGFloat = 0,
             fold: FoldInfo, rightToLeft: Bool = false) {
            let W = max(0, size.width), H = max(0, size.height)
            let m = SettingsPane.margin
            let L = max(0, leadingInset), T = max(0, trailingInset)
            self.size = size
            self.bottom = max(0, bottomInset)
            self.rightToLeft = rightToLeft
            let column = min(SettingsPane.maxColumn, max(0, W - 2 * m))
            let centred = (W - column) / 2
            // The book pose: a column on each page, centred there, each scroll view its page from the screen's edge
            // up to the band; the band between them holds nothing at rest. Without a fold, or with one off the middle (no
            // device has one: a page would change its width as it goes from one side to the other) or whose pages could
            // not hold a column, the same on two halves with nothing between.
            if SettingsPane.sideBySide(CGSize(width: W + L + T, height: H + max(0, topInset))) {
                let down = fold.verticalBand.map { Self.leading($0, width: W, rightToLeft: rightToLeft) }
                let kept = down.flatMap { abs($0.midX - W / 2) <= 0.5 && $0.minX - 2 * m >= SettingsPane.minColumn ? $0 : nil }
                let b = kept ?? CGRect(x: W / 2, y: 0, width: 0, height: H)
                let leadingPage = b.minX, trailingPage = W - b.maxX
                let first = min(SettingsPane.maxColumn, leadingPage - 2 * m)
                let second = min(SettingsPane.maxColumn, trailingPage - 2 * m)
                arrangement = .twoColumns
                mac = CGRect(x: (leadingPage - first) / 2, y: 0, width: first, height: H)
                device = CGRect(x: b.maxX + (trailingPage - second) / 2, y: 0, width: second, height: H)
                macScroll = CGRect(x: -L, y: 0, width: leadingPage + L, height: H)
                deviceScroll = CGRect(x: b.maxX, y: 0, width: trailingPage + T, height: H)
                band = kept
                return
            }
            // Everywhere else one column, both parts in it (Noah, 2026-11-23: "Settings should not be 2 columns, please
            // make it 1 column"; since 2026-12-25 on screens upright or smaller than `twoFrom`), in one
            // scroll view across the whole screen, edge to edge. The laptop pose's fold, across the
            // screen, is none to keep to: a row on it scrolls off it (Noah, 2026-12-25: "just one list that scrolls the entire screen").
            arrangement = .oneColumn
            mac = CGRect(x: centred, y: 0, width: column, height: H)
            device = mac
            macScroll = CGRect(x: -L, y: 0, width: W + L + T, height: H)
            deviceScroll = macScroll
            band = nil
        }

        /// The part of a scroll view's frame in the layouts' space, from 0 to the width: its page, where the pane
        /// lays it out; the scroll view takes itself on into the safe area beside the screen (`ignoresSafeArea`), as
        /// far as `macScroll` and `deviceScroll` say.
        func page(_ scroll: CGRect) -> CGRect {
            let from = max(0, scroll.minX), to = min(max(0, size.width), scroll.maxX)
            return CGRect(x: from, y: scroll.minY, width: max(0, to - from), height: scroll.height)
        }

        /// Where the small card a tapped badge opens goes (HostSettingsPanel's BadgeCard), in the leading-edge space, `badge` too: under the
        /// badge, over it where the page has no room below, else as low as the page lets it; within the badge's own column, so never on
        /// the fold, and clear of the home indicator. `height`: the card's in the room it is told; a taller one scrolls inside it.
        func note(by badge: CGRect, height: (CGSize) -> CGFloat) -> CGRect {
            let lower = page(deviceScroll)
            let there = lower.contains(CGPoint(x: badge.midX, y: badge.midY))
            let page = there ? lower : page(macScroll), column = there ? device : mac
            let top = page.minY + SettingsPane.noteGap
            let end = max(top, page.maxY - (page.maxY < size.height ? SettingsPane.noteGap : max(bottom, SettingsPane.noteGap)))
            let room = CGSize(width: min(SettingsPane.noteWidest, column.width), height: end - top)
            let tall = min(height(room), room.height)
            let x = min(max(badge.minX - 12, column.minX), column.maxX - room.width)       // its words begin where the badge does
            let under = badge.maxY + SettingsPane.noteGap, over = badge.minY - SettingsPane.noteGap - tall
            return CGRect(x: x, y: under + tall <= end ? under : over >= top ? over : end - tall, width: room.width, height: tall)
        }

        /// The pane's whole width in that space, from the screen's leading edge to its trailing one, the insets beside the
        /// stream screen in it: x is 0 or less, the leading inset. The first screen and a menu's page are each this wide
        /// (SettingsPager), so a page slides from the screen's own edge.
        var span: (x: CGFloat, width: CGFloat) {
            let from = min(macScroll.minX, deviceScroll.minX), to = max(macScroll.maxX, deviceScroll.maxX)
            return (from, to - from)
        }

        /// Two pages side by side: how far everything goes as they move on by one, from the trailing page's column to the
        /// leading page's (the Duo's book pose: 495.5 pt, its fold's band in it).
        var turn: CGFloat { device.minX - mac.minX }

        /// Where the page `place` pages on from the leading one stands, its leading edge from the pane's (`span`): 0 the
        /// leading page, 1 the trailing one, -1 the one that has gone past the leading edge, wholly off the screen.
        func stands(_ place: Int) -> CGFloat {
            let from = place <= 0 ? page(macScroll).minX + CGFloat(place) * turn : page(deviceScroll).minX + CGFloat(place - 1) * turn
            return from - span.x
        }

        /// A screen rect (left to right) in the leading-edge space.
        private static func leading(_ r: CGRect, width: CGFloat, rightToLeft: Bool) -> CGRect {
            rightToLeft ? CGRect(x: width - r.maxX, y: r.minY, width: r.width, height: r.height) : r
        }

        /// A rect of the leading-edge space in the screen's own, left to right (the checks' view of it), or one of those in this space.
        func onScreen(_ r: CGRect) -> CGRect { Self.leading(r, width: size.width, rightToLeft: rightToLeft) }

        /// The header's span, x and width in the leading-edge space: the Mac's column in one column,
        /// and in the book pose from the leading page's column across the fold to the
        /// trailing page's column's far edge, where Done goes. Pinned over the scroll view, it keeps to the column,
        /// as the rows and Disconnect do, however wide the scroll view.
        var header: (x: CGFloat, width: CGFloat) {
            arrangement == .twoColumns ? (mac.minX, device.maxX - mac.minX) : (mac.minX, mac.width)
        }

        /// The header's own inset at each end (HostSettingsPanel: its words and Done 4 pt in from the span).
        static let headerInset: CGFloat = 4

        /// The room under Disconnect, which ends the Mac's part (HostSettingsPanel's `withDisconnect`): at the
        /// screen's foot the home indicator's (`bottom`), 16 pt at least, so Disconnect is never in it.
        var footBottom: CGFloat { max(bottom, SettingsPane.footGap) }

        /// How wide the Mac's name and lines may be in the header: in the book pose the leading page's column
        /// less the header's insets, so they never reach the fold; nil in one column, where
        /// they share the row with Done.
        var headerWords: CGFloat? {
            arrangement == .twoColumns ? max(0, mac.width - 2 * Self.headerInset) : nil
        }

        /// Where the connection's card goes (ConnectionPane): beside a fold on this device's page, so nothing lies across it;
        /// up from the bottom where the screen is narrow or low; in the middle of any other, over both pages too where two stand
        /// side by side without a fold.
        var cardPlace: SettingsPane.CardPlace {
            if band != nil { return .page }
            return size.width >= SettingsPane.cardCentres && size.height >= SettingsPane.cardCentres ? .centre : .sheet
        }

        /// The laptop pose's page below its fold, for the card alone: the rows are one list across it, which scrolls off it, and a
        /// card would stand on it. Nil without a fold across the screen, or with one too near an edge.
        func belowFold(_ fold: FoldInfo) -> CGRect? {
            guard arrangement == .oneColumn, let across = fold.horizontalBand, across.minY >= SettingsPane.minCardPage,
                  size.height - across.maxY - bottom >= SettingsPane.minCardPage else { return nil }
            return CGRect(x: 0, y: across.maxY, width: size.width, height: size.height - across.maxY)
        }

        /// `cardPlace` with the laptop pose's fold counted: a page there too.
        func cardPlace(around fold: FoldInfo) -> SettingsPane.CardPlace { belowFold(fold) == nil ? cardPlace : .page }

        /// How wide the card is there: its page's column, or the screen less the gap at each side; never wider than its picture
        /// looks right at.
        var cardWidth: CGFloat {
            min(SettingsPane.maxCard, cardPlace == .page ? device.width : max(0, size.width - 2 * SettingsPane.cardGap))
        }

        /// The edges of each part's scroll view where iOS's own scroll edge effect (iOS 26 and later: a blur that
        /// deepens toward an edge it judges something lies over) stays off: all four, in every arrangement and on
        /// every screen. The pane has edges of its own (HostSettingsPanel's `ScrollEdgeFade`, 12 pt at each scroll
        /// view's top and bottom) and nothing of the system's (a bar, a toolbar) lies over its scroll views. Left
        /// on, the system's effect blurred all but the last rows of a 13-inch iPad's sideways screen in the
        /// harness (2026-11-24), whose drawing, turned a quarter round to fill the upright simulator, put the
        /// simulator's own top and bottom edges along the scroll view's sides.
        var systemEdgeEffectHidden: SettingsPane.Edges { .all }

        /// The DEBUG console's line: "one column 600 pt wide at 67, its scroll view -59–793 (734×393, 21 pt kept at
        /// the bottom)" (an iPhone 15 Pro on its side: the scroll view out to the screen's edges, 59 pt beyond the
        /// stream screen's each side), "two columns 423.5 pt wide, the Mac's at 16, this device's at 511.5, their
        /// scroll views 0–455.5 and 495.5–951, the fold 455.5–495.5 between (951×669, 34 pt kept at the bottom)"
        /// (the book pose). The columns and scroll views from the leading edge, the fold on the screen (as
        /// `onScreen` gives it). The bottom is the home indicator's room the pane was given, so a gate sees it
        /// arrive (none said where there is none).
        var description: String {
            func n(_ v: CGFloat) -> String { abs(v - v.rounded()) < 0.01 ? "\(Int(v.rounded()))" : String(format: "%.1f", Double(v)) }
            func across(_ r: CGRect) -> String { "\(n(r.minX))–\(n(r.maxX))" }
            let kept = bottom > 0 ? ", \(n(bottom)) pt kept at the bottom" : ""
            let screen = "(\(n(size.width))×\(n(size.height))\(kept)\(rightToLeft ? ", right to left" : ""))"
            switch arrangement {
            case .oneColumn:
                return "one column \(n(mac.width)) pt wide at \(n(mac.minX)), its scroll view \(across(macScroll)) \(screen)"
            case .twoColumns:
                // The book pose's columns have its fold between them; two halves have nothing.
                let fold = band.map { b in ", the fold \(n(onScreen(b).minX))–\(n(onScreen(b).maxX)) between" } ?? ""
                let widths = mac.width == device.width ? "\(n(mac.width)) pt wide" : "\(n(mac.width)) and \(n(device.width)) pt wide"
                return "two columns \(widths), the Mac's at \(n(mac.minX)), this device's at \(n(device.minX)), their scroll views "
                    + "\(across(macScroll)) and \(across(deviceScroll))\(fold) \(screen)"
            }
        }
    }

    // MARK: - Closing

    /// The pane's motion: up from the bottom edge as it opens, down as it closes; a fade under Reduce Motion. A menu's page
    /// comes and goes in `openSeconds` too. They are over then (`Animation.settling`): the spring of "0.35 s" they were until
    /// 2026-12-24 looked at rest by then and went on for 1.1 s.
    static let openSeconds: Double = 0.45
    static let closeSeconds: Double = 0.25

    /// How far the pane comes up and goes down: its own height, and the ground it has over that, under the status bar
    /// (`topInset`), so before it comes and once it has gone none of it is on the screen.
    static func travel(height: CGFloat, topInset: CGFloat) -> CGFloat { max(0, height) + max(0, topInset) }

    /// The ways the pane closes, by what comes after it (StreamScreen's `closeSettings`).
    enum Close: String, CaseIterable {
        /// Done, Esc, ⌘. or VoiceOver's escape gesture: the person is done with it.
        case done
        /// DEBUG `-SillSettingsCloseAt`: Done's stand-in.
        case harness
        /// The pairing overlay or the tour covers the stream next (Pair This iPad…, an outside sill://pair link,
        /// a tour's start).
        case overlay
        /// Take the Tour: the tour of the layout on screen runs next.
        case tour
        /// Full Screen: the controls hide next.
        case fullScreen
        /// A bar's control decides about the keyboard itself: the Menus pull-down opening, Apps, Keyboard, the Aa
        /// ruler, a thumbnail's lights (all under the pane while it shows; their own paths and the harness's
        /// keyboard toggle).
        case bar

        /// The stream screen is what shows next, as it was: the keyboard the pane took down comes back, and
        /// VoiceOver reads the screen afresh. Not where something else takes the screen or the keyboard (the
        /// overlay and the tour keep it down and put it back at their end, full screen brings it back with the
        /// controls, a bar's control does what it does).
        var backToStream: Bool { self == .done || self == .harness }

        /// What comes next waits for the pane's motion, so it never runs under the closing pane: the tour's
        /// card and full screen's hide. The pairing overlay comes over it at once, as it did over the panel.
        var waitsForClose: Bool { self == .tour || self == .fullScreen }
    }
}
