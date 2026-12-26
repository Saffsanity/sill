import Foundation
import CoreGraphics

// The style around the camera (CameraCorner) on an iPhone with a Dynamic Island, upright and sideways (Noah, 2026-12-26:
// "I think we should offer it on iPhones with Dynamic Island, but both in portrait and landscape as you demoed";
// docs/steps/2026-12-26-camera-island.md). The same styles, the same kept choice and the same group in Settings as on the
// iPhone Duo's cover, and nothing in Full Screen, as there.
//
// Where the island is, iOS says itself, from iOS 27.1 on: a reserved region of kind occlusion ("an element, such as the Dynamic
// Island, a camera, or window controls", Apple's words for it), its frame with margins round it. An iPhone 17 says
// (127, 0, 148×62) with margins of 14 above and 11.3 on the other sides: an island of 125.3×36.7, 14 from the top. No table of
// models: the island is not one size (the iPhone 18 Pro's is smaller), and iOS's word is right on each. Where iOS says nothing
// that looks like an island at its edge (a notch, an iPad, before iOS 27.1) nothing is drawn and Settings has no group.
//
// Pure: Foundation and CoreGraphics, so Tests/checks/camera-corner compiles it with swiftc. DuoPostureReader reads the regions
// and keeps the island (DuoEnvironment.island); CameraCornerView draws.

/// The island as Sill draws round it: its place at rest. iOS makes the region larger while an app has something on it (a timer,
/// music, a call): the style stays where it is, and iOS covers it.
struct CameraIsland: Equatable {
    /// The screen's edge it is at: the top, held upright; either side, sideways.
    enum Edge: String, Equatable { case top, leading, trailing }
    var edge: Edge
    /// The island at rest, in the window's space.
    var frame: CGRect
    /// From the screen's edge to the end of what iOS keeps round it on the far side (62 on an iPhone 17), at rest.
    var depth: CGFloat
    /// An app has something on it now, so touches at it are that app's.
    var busy: Bool

    /// The console's words for it (DEBUG's `island:` line).
    var line: String {
        func n(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
        return "\(edge.rawValue) (\(n(frame.minX)),\(n(frame.minY)) \(n(frame.width))×\(n(frame.height))), depth \(n(depth))" + (busy ? ", something on it" : "")
    }

    /// A reserved region as iOS gives it: its frame, margins included, and the margins.
    struct Region: Equatable {
        var frame: CGRect
        var top: CGFloat = 0, leading: CGFloat = 0, bottom: CGFloat = 0, trailing: CGFloat = 0
        /// The thing itself, its margins taken off.
        var inner: CGRect {
            CGRect(x: frame.minX + leading, y: frame.minY + top, width: frame.width - leading - trailing, height: frame.height - top - bottom)
        }
    }

    /// The island at rest whichever way the iPhone is held: `gap` from the screen's edge, `length` along it, `thickness`
    /// across, `depth` as above; on a screen of `short`×`long` points (Display Zoom changes them).
    struct Rest: Equatable {
        var short: CGFloat, long: CGFloat
        var gap: CGFloat, length: CGFloat, thickness: CGFloat, depth: CGFloat

        func fits(_ size: CGSize) -> Bool {
            abs(min(size.width, size.height) - short) < 1 && abs(max(size.width, size.height) - long) < 1
        }
    }

    /// What a region has to be to be an island: this thick, clear of the screen's edge by this much (a notch starts at it), and
    /// longer than thick by this much (the Duo's camera is a circle).
    static let thickness: ClosedRange<CGFloat> = 28...48
    static let gap: ClosedRange<CGFloat> = 5...30
    static let leastShape: CGFloat = 1.8
    /// Longer than this many times its thickness, or off the edge's middle, an app has something on it (at rest 3.4 on an
    /// iPhone 17, 6 and more with something on it, upright).
    static let mostShape: CGFloat = 4

    /// The island among the regions iOS reports on a screen `size` (in its space): at which edge, and what it measures now.
    static func read(_ regions: [Region], size: CGSize) -> (edge: Edge, now: Rest, centred: Bool)? {
        guard size.width > 0, size.height > 0 else { return nil }
        let upright = size.height > size.width
        for region in regions {
            let r = region.inner
            guard r.width > 0, r.height > 0 else { continue }
            let edge: Edge = upright ? .top : r.midX < size.width / 2 ? .leading : .trailing
            let gap: CGFloat, depth: CGFloat
            switch edge {
            case .top: (gap, depth) = (r.minY, region.frame.maxY)
            case .leading: (gap, depth) = (r.minX, region.frame.maxX)
            case .trailing: (gap, depth) = (size.width - r.maxX, size.width - region.frame.minX)
            }
            let length = upright ? r.width : r.height, thick = upright ? r.height : r.width
            guard thickness.contains(thick), self.gap.contains(gap), length >= thick * leastShape else { continue }
            let off = upright ? r.midX - size.width / 2 : r.midY - size.height / 2
            return (edge, Rest(short: min(size.width, size.height), long: max(size.width, size.height),
                               gap: gap, length: length, thickness: thick, depth: depth), abs(off) <= 1)
        }
        return nil
    }

    /// The island now and what to keep of it, from the regions iOS reports on a screen `size`; `kept`, its measure at rest as
    /// kept so far (this iPhone's: `rest(_:model:)`), `last`, the island before. The shorter measure is the one at rest, so an app's
    /// thing on the island never moves the style. While iOS reports nothing like an island (it is open as a card), the last one
    /// stays on the same screen. An island only ever seen with something on it is not known at rest: nil until it is.
    static func now(_ regions: [Region], size: CGSize, kept: Rest?, last: CameraIsland?, lastSize: CGSize?) -> (island: CameraIsland?, rest: Rest?) {
        guard let read = read(regions, size: size) else {
            guard var last, lastSize == size else { return (nil, kept) }
            last.busy = true
            return (last, kept)
        }
        var rest = kept.flatMap { $0.fits(size) ? $0 : nil }
        if read.centred, read.now.length <= read.now.thickness * mostShape, read.now.length <= (rest?.length ?? .infinity) { rest = read.now }
        guard let rest else { return (nil, kept) }
        let busy = !read.centred || read.now.length > rest.length + 2
        return (CameraIsland(edge: read.edge, frame: frame(rest, edge: read.edge, size: size), depth: rest.depth, busy: busy), rest)
    }

    /// The island at rest at `edge` of a screen `size`, in the middle of it.
    static func frame(_ rest: Rest, edge: Edge, size: CGSize) -> CGRect {
        switch edge {
        case .top: return CGRect(x: (size.width - rest.length) / 2, y: rest.gap, width: rest.length, height: rest.thickness)
        case .leading: return CGRect(x: rest.gap, y: (size.height - rest.length) / 2, width: rest.thickness, height: rest.length)
        case .trailing:
            return CGRect(x: size.width - rest.gap - rest.thickness, y: (size.height - rest.length) / 2, width: rest.thickness, height: rest.length)
        }
    }

    // MARK: Kept across launches

    /// Where the measure at rest is kept (UserDefaults), so that Sill opened with music on the island knows it.
    static let key = "SillIslandAtRest"

    /// Which iPhone it was measured on goes with it: a backup may bring it to another.
    static func stored(_ rest: Rest, model: String) -> String {
        ([model] + [rest.short, rest.long, rest.gap, rest.length, rest.thickness, rest.depth].map { String(Double($0)) }).joined(separator: " ")
    }
    static func rest(_ raw: String?, model: String) -> Rest? {
        guard let parts = raw?.split(separator: " ").map(String.init), parts.count == 7, parts[0] == model else { return nil }
        let n = parts.dropFirst().compactMap(Double.init).map { CGFloat($0) }
        guard n.count == 6, thickness.contains(n[4]), gap.contains(n[2]) else { return nil }
        return Rest(short: n[0], long: n[1], gap: n[2], length: n[3], thickness: n[4], depth: n[5])
    }

    /// The harness's island for a fake screen with `inset` of safe area at its edge: an iPhone 17's, which ends 11.3 short of the
    /// inset (14 from the edge at 62; 11 at 59).
    static func standIn(inset: CGFloat, edge: Edge, size: CGSize, busy: Bool = false) -> CameraIsland {
        let length: CGFloat = 376.0 / 3, thick: CGFloat = 110.0 / 3
        let rest = Rest(short: min(size.width, size.height), long: max(size.width, size.height),
                        gap: inset - 34.0 / 3 - thick, length: length, thickness: thick, depth: inset)
        return CameraIsland(edge: edge, frame: frame(rest, edge: edge, size: size), depth: inset, busy: busy)
    }
}

extension CameraCorner {
    // MARK: Around a Dynamic Island

    /// Whether this device has the style at all, and so Settings its group: the iPhone Duo (`duo`), and an iPhone whose island
    /// iOS reports.
    static func offers(duo: Bool, island: CameraIsland?) -> Bool { duo || island != nil }

    /// How far each side of the island the style goes upright: iOS's clock and signs start 23 pt and more from it on the
    /// screens of the iPhone 17, and it shows them there while Sill streams.
    static let islandSide: CGFloat = 20
    /// Sideways, a swipe starts at least this far above or below the island: iOS puts a circle of 28 pt at either end of it for
    /// an app's thing, which takes touches of its own.
    static let islandClear: CGFloat = 40
    /// The least room a swipe is taken in.
    static let islandSwipeRoom: CGFloat = 44

    /// Where a style goes on a screen of `size` round `island`, while Sill's controls show; nil in Full Screen (as on the Duo) and
    /// without an island. Upright: the band round the island from the screen's top to `pictureTop`, `islandSide` each side; no
    /// words there (no room) and no swipe (iOS's own signs, pulls and touches are there). Sideways: the strip beside the
    /// controls, as wide as the safe area on that side (`safe`), the whole height, the style running on above the island as
    /// below; the words under the island above the home bar (`foot`). Swipes above and below the island, clear of it and
    /// of the home bar, and none while an app has something on the island.
    static func placement(island: CameraIsland?, screen size: CGSize, safe: CGFloat, foot: CGFloat, pictureTop: CGFloat?,
                          fullScreen: Bool) -> Placement? {
        guard let island, !fullScreen, size.width > 0, size.height > 0 else { return nil }
        let pill = island.frame, ring = batteryOut + ringWidth / 2
        guard (island.edge == .top) == (size.height > size.width) else { return nil }
        guard island.edge != .top else {
            let area = CGRect(x: pill.minX - islandSide, y: 0, width: pill.width + 2 * islandSide, height: pictureTop ?? island.depth)
            guard area.maxY >= pill.maxY + ring, area.minX >= 0 else { return nil }
            return Placement(area: area, lens: pill, corner: .bottomLeading, pill: pill, halo: .lying, swipes: [])
        }
        let width = min(island.depth, safe)
        let area = CGRect(x: island.edge == .leading ? 0 : size.width - width, y: 0, width: width, height: size.height)
        guard area.insetBy(dx: -0.01, dy: 0).contains(pill.insetBy(dx: -ring, dy: -ring)) else { return nil }
        let under = pill.maxY + pillGap
        let room = min(area.maxY - foot - under, wordsRoom)
        let words = room >= wordsHeight ? CGRect(x: area.minX, y: under, width: width, height: room) : nil
        let above = CGRect(x: 0, y: 0, width: width, height: pill.minY - islandClear)
        let below = CGRect(x: 0, y: pill.maxY + islandClear, width: width, height: size.height - foot - pill.maxY - islandClear)
        let swipes = island.busy ? [] : [above, below].filter { $0.height >= islandSwipeRoom }
        return Placement(area: area, lens: pill, corner: .bottomLeading, pill: pill, words: words, halo: .both, swipes: swipes)
    }

    /// A pill that lies on its side as one that stands, for the halo's shapes, which are made for one that stands: the area's
    /// size and the pill a quarter turn round. The drawing is turned back as a whole (its x is the screen's height less, its y
    /// the screen's x).
    static func standing(size: CGSize, pill: CGRect) -> (size: CGSize, pill: CGRect) {
        (CGSize(width: size.height, height: size.width),
         CGRect(x: size.height - pill.maxY, y: pill.minX, width: pill.height, height: pill.width))
    }
}
