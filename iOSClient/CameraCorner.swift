import Foundation
import CoreGraphics
import StreamProtocol

// The iPhone Duo's cover: a style around its camera (Noah, 2026-12-20, his own Duo in hand: "make a cool pattern around
// the camera", "Give the user the option to swipe through them", "Have them be animated", "I want them to run as
// efficiently as possible. Do the battery/charging indicator one", "Except remove the charging animation just show the
// percentage"; docs/steps/2026-12-20-duo-corner.md). Closed, the cover keeps a column for the camera (the left 84 pt on
// its side, the right 84 pt upright, docs/iphone-duo-plan.md), black until now: Sill draws in the part of it around the
// lens that iOS leaves empty, never over the lens's cut-out nor the clock and Wi-Fi iOS draws under it upright.
//
// Pure: Foundation, CoreGraphics and the wire's MacBattery, so Tests/checks/camera-corner compiles it with swiftc. What
// draws it is CameraCornerView.swift: Core Animation layers whose repeating animations the render server runs, so the
// app does no work per frame.

enum CameraCorner {
    // MARK: The styles

    /// What is drawn around the camera. A new style is a new case (the stored choice is its raw value, and one this
    /// build does not know reads as the default), with its place in `order` and its name.
    enum Style: String, CaseIterable, Equatable, Sendable {
        case none
        case ripples
        case dots
        case sunRays
        case macBattery

        /// Its name in the Settings panel's menu, the name a swipe shows, and VoiceOver's value.
        var name: String {
            switch self {
            case .none: return "None"
            case .ripples: return "Ripples"
            case .dots: return "Dots"
            case .sunRays: return "Sun Rays"
            case .macBattery: return "Mac Battery"
            }
        }

        /// It moves (while `animates` says so); the Mac Battery never does, and None draws nothing.
        var moves: Bool { self == .ripples || self == .dots || self == .sunRays }
    }

    /// The menu's order, and a swipe's (None only from the menu: a swipe steps through what draws).
    static let order: [Style] = [.none, .ripples, .dots, .sunRays, .macBattery]

    /// Where the choice is kept across launches (UserDefaults).
    static let key = "SillCameraCorner"
    /// The choice until one is made, and what shows while the one made is not offered.
    static let defaultStyle: Style = .dots

    /// The kept choice: the default for nothing kept or a value this build does not know.
    static func stored(_ raw: String?) -> Style {
        raw.flatMap(Style.init(rawValue:)) ?? defaultStyle
    }

    /// Whether the Mac said it has a battery: a host from 2026-12-20 on says `{}` without one; one before says nothing.
    static func batteryShown(_ battery: MacBattery?) -> Bool { battery?.present == true }

    /// The menu's styles: all of them, the Mac Battery only while the Mac says it has a battery (not with a Mac
    /// without one, nor with an older Sill for Mac, which says nothing).
    static func offered(battery: MacBattery?) -> [Style] {
        order.filter { $0 != .macBattery || batteryShown(battery) }
    }

    /// What a swipe steps through: what is offered, None left out.
    static func swipeOrder(battery: MacBattery?) -> [Style] {
        offered(battery: battery).filter { $0 != .none }
    }

    /// What shows for the kept choice: it, while it is offered; else the default (the Mac Battery chosen with a Mac
    /// that does not say its battery), until it is offered again. The choice itself stays kept.
    static func shown(_ chosen: Style, battery: MacBattery?) -> Style {
        offered(battery: battery).contains(chosen) ? chosen : defaultStyle
    }

    /// The style after a swipe of `by` (+1 the next, -1 the one before) from what shows, wrapping round. None stays
    /// None: with it nothing is drawn and the column takes no touch.
    static func step(_ chosen: Style, by: Int, battery: MacBattery?) -> Style {
        let from = shown(chosen, battery: battery)
        let order = swipeOrder(battery: battery)
        guard let at = order.firstIndex(of: from) else { return from }   // None is in no swipe's order
        let n = order.count
        return order[((at + by) % n + n) % n]
    }

    /// A drag's step on the column: sideways at least `swipeDistance` and mostly sideways, else none. A swipe to the
    /// left is the next style (as a page turns), to the right the one before.
    static func swipeStep(dx: CGFloat, dy: CGFloat) -> Int? {
        guard abs(dx) >= swipeDistance, abs(dx) > abs(dy) * 1.5 else { return nil }
        return dx < 0 ? 1 : -1
    }

    static let swipeDistance: CGFloat = 24

    /// How long a style's name shows after a swipe.
    static let nameSeconds: Double = 1.2

    // MARK: When it moves

    /// Whether a moving style's animations exist: only while the stream screen is in front (the app active, nothing
    /// over the screen), never with Reduce Motion or in Low Power Mode, which draw it still. Anything else removes
    /// them (none is merely paused). Off the closed poses nothing is drawn at all (`placement`).
    static func animates(_ style: Style, front: Bool, reduceMotion: Bool, lowPower: Bool) -> Bool {
        style.moves && front && !reduceMotion && !lowPower
    }

    /// The frame rate the animations ask the render server for (CAFrameRateRange): as low as still looks smooth for
    /// motion this slow (7 pt a second at most: half a point a frame at 15), never above 30; what it costs is measured in
    /// docs/steps/2026-12-20-duo-corner.md.
    static let frameRate = (minimum: Float(10), maximum: Float(20), preferred: Float(15))

    // MARK: Where

    /// Where a style is drawn, in the space of the reader that measured the occlusions (the window's): `area`, the part
    /// of the column around the lens; `lens`, the camera's cut-out; `corner`, the area's corner for words (the Mac
    /// Battery's percent, a swipe's name).
    struct Placement: Equatable {
        var area: CGRect
        var lens: CGRect
        var corner: Corner

        /// The lens's centre and radius in the area's own space (its origin the area's top-left).
        var centre: CGPoint { CGPoint(x: lens.midX - area.minX, y: lens.midY - area.minY) }
        var lensRadius: CGFloat { min(lens.width, lens.height) / 2 }
    }

    enum Corner: Equatable { case topLeading, topTrailing, bottomLeading, bottomTrailing }

    /// Where to draw on a screen of `size`, from what iOS reports as occluded there (the reserved regions of kind
    /// occlusion, DuoPosture.occlusions; nil: nothing could be read). Only `closed` (the cover, in either closed
    /// pose). The box: an occlusion at the screen's edge that holds a smaller one, the lens (the smallest it holds).
    /// The area: the whole box when it is about square (on its side), else its end nearest the lens, as long as the
    /// column is wide (upright the box runs on under the lens for the clock and the Wi-Fi, which are left alone). Nil when nothing like it is reported: nothing is drawn.
    static func placement(closed: Bool, occlusions: [CGRect]?, screen size: CGSize) -> Placement? {
        guard closed, let occlusions, size.width > 0, size.height > 0 else { return nil }
        let screen = CGRect(origin: .zero, size: size)
        let boxes = occlusions.filter { !$0.isEmpty && atEdge($0, screen) }
            .sorted { $0.width * $0.height > $1.width * $1.height }
        for box in boxes {
            let inside = occlusions.filter { $0 != box && !$0.isEmpty && box.contains($0) }
            guard let lens = inside.min(by: { $0.width * $0.height < $1.width * $1.height }) else { continue }
            let side = min(box.width, box.height)
            var area = box
            if max(box.width, box.height) <= side * 1.5 {
                // About square (on its side, 84×82): the whole box.
            } else if box.height > box.width {
                area.size.height = side
                if lens.midY - box.minY > box.maxY - lens.midY { area.origin.y = box.maxY - side }
            } else if box.width > box.height {
                area.size.width = side
                if lens.midX - box.minX > box.maxX - lens.midX { area.origin.x = box.maxX - side }
            }
            area = area.intersection(screen)
            guard !area.isNull, area.contains(lens) else { continue }
            return Placement(area: area, lens: lens, corner: corner(area, lens: lens, screen: screen))
        }
        return nil
    }

    private static func atEdge(_ r: CGRect, _ screen: CGRect) -> Bool {
        r.minX <= screen.minX + 1 || r.minY <= screen.minY + 1 || r.maxX >= screen.maxX - 1 || r.maxY >= screen.maxY - 1
    }

    /// The area's corner for words: never one at the screen's own corner (the display rounds it off), the farthest
    /// from the lens of the others, the upper first, then the leading, when two are as far.
    static func corner(_ area: CGRect, lens: CGRect, screen: CGRect) -> Corner {
        let centre = CGPoint(x: lens.midX, y: lens.midY)
        let all: [(Corner, CGPoint)] = [(.topLeading, CGPoint(x: area.minX, y: area.minY)),
                                        (.topTrailing, CGPoint(x: area.maxX, y: area.minY)),
                                        (.bottomLeading, CGPoint(x: area.minX, y: area.maxY)),
                                        (.bottomTrailing, CGPoint(x: area.maxX, y: area.maxY))]
        func screenCorner(_ p: CGPoint) -> Bool {
            (abs(p.x - screen.minX) <= 1 || abs(p.x - screen.maxX) <= 1) && (abs(p.y - screen.minY) <= 1 || abs(p.y - screen.maxY) <= 1)
        }
        let open = all.filter { !screenCorner($0.1) }
        let far = open.map { hypot($0.1.x - centre.x, $0.1.y - centre.y) }.max() ?? 0
        // In `all`'s order (top before bottom, leading before trailing), the first within half a point of the farthest.
        return open.first { hypot($0.1.x - centre.x, $0.1.y - centre.y) >= far - 0.5 }?.0 ?? .topTrailing
    }

    // MARK: The styles' shapes (the mockup Noah approved, next/duo-corner/MOCKUP.js), from the lens's radius

    /// How far clear of the lens's cut-out anything is drawn, at the least.
    static let clearance: CGFloat = 1.5

    /// Ripples: `rippleCount` rings, each growing from just outside the lens by `rippleTravel` points in
    /// `ripplePeriod` seconds as it fades from `rippleAlpha` to nothing; a ring starts every period / count.
    static let rippleCount = 6
    static let rippleTravel: CGFloat = 54
    static let ripplePeriod: Double = 54.0 / 7
    static let rippleAlpha: CGFloat = 0.9
    static func rippleStart(lensRadius r: CGFloat) -> CGFloat { r + clearance }
    /// Ring `i` (of `rippleCount`) at the animation's start, still: its radius and opacity.
    static func ripple(_ i: Int, lensRadius r: CGFloat) -> (radius: CGFloat, alpha: CGFloat) {
        let along = rippleTravel * CGFloat(i) / CGFloat(rippleCount)
        return (rippleStart(lensRadius: r) + along, rippleAlpha * (1 - along / rippleTravel))
    }

    /// Dots: a grid every `dotSpacing` points over the area, none within `dotGap` of the lens's edge, brighter and
    /// larger near it, a wave of brightness running outward (`dotWave` radians a second, one radian every `dotWaveSpan`
    /// points). They are drawn in rings `dotBand` points deep, each one layer whose opacity the wave moves.
    static let dotSpacing: CGFloat = 6
    static let dotGap: CGFloat = 3.5
    static let dotFalloff: CGFloat = 50
    static let dotWave: Double = 2.2
    static let dotWaveSpan: CGFloat = 5
    static let dotBand: CGFloat = 3

    struct Dot: Equatable {
        var centre: CGPoint
        var radius: CGFloat
        var band: Int
    }

    /// The dots of an area of `size` around a lens at `centre` of radius `r` (the area's own space).
    static func dots(size: CGSize, centre: CGPoint, lensRadius r: CGFloat) -> [Dot] {
        var dots: [Dot] = []
        let inner = r + dotGap
        var y = dotSpacing / 2
        while y < size.height {
            var x = dotSpacing / 2
            while x < size.width {
                let d = hypot(x - centre.x, y - centre.y)
                if d >= inner {
                    let band = Int((d - inner) / dotBand)
                    dots.append(Dot(centre: CGPoint(x: x, y: y), radius: 0.5 + 1.28 * dotNearness(band), band: band))
                }
                x += dotSpacing
            }
            y += dotSpacing
        }
        return dots
    }

    /// How near the lens a band is, 1 at the lens to 0 `dotFalloff` points out.
    static func dotNearness(_ band: Int) -> CGFloat {
        max(0, 1 - (CGFloat(band) + 0.5) * dotBand / dotFalloff)
    }

    /// A band's colour opacity at the wave's crest, and its layer's opacity through one wave (`samples` of it, the
    /// crest 1): the mockup's 0.15 + 0.8 × nearness × (0.6 + 0.4 sin).
    static func dotAlpha(_ band: Int) -> CGFloat { 0.15 + 0.8 * dotNearness(band) }
    static func dotOpacities(_ band: Int, samples: Int = 12) -> [CGFloat] {
        let k = dotNearness(band), top = dotAlpha(band)
        return (0...samples).map { s in
            let w = 0.6 + 0.4 * sin(2 * Double.pi * Double(s) / Double(samples))
            return (0.15 + 0.8 * k * CGFloat(w)) / top
        }
    }
    static var dotPeriod: Double { 2 * Double.pi / dotWave }
    /// Where in its wave a band starts (seconds into `dotPeriod`): farther out, later.
    static func dotPhase(_ band: Int, lensRadius r: CGFloat) -> Double {
        let d = Double(r + dotGap + (CGFloat(band) + 0.5) * dotBand)
        let lag = d / Double(dotWaveSpan) / dotWave
        let p = dotPeriod
        return (p - lag.truncatingRemainder(dividingBy: p)).truncatingRemainder(dividingBy: p)
    }

    /// Sun Rays: `rayCount` rays from `rayGap` outside the lens, every third longer and brighter, turning once in
    /// `rayTurn` seconds, each growing and shrinking over `rayPeriod` seconds a little after the one before.
    static let rayCount = 36
    static let rayGap: CGFloat = 5.5
    static let rayTurn: Double = 2 * Double.pi / 0.06
    static let rayPeriod: Double = 2 * Double.pi / 1.4
    static let rayShortest: CGFloat = 14
    static let raySwing: CGFloat = 12
    static let rayLonger: CGFloat = 10
    static func rayLong(_ i: Int) -> Bool { i % 3 == 0 }
    static func rayAlpha(_ i: Int) -> CGFloat { rayLong(i) ? 0.95 : 0.5 }
    /// Ray `i`'s longest, and its length through one swing as a part of that (`samples` of it).
    static func rayMaximum(_ i: Int) -> CGFloat { rayShortest + raySwing + (rayLong(i) ? rayLonger : 0) }
    static func rayLengths(_ i: Int, samples: Int = 12) -> [CGFloat] {
        (0...samples).map { s in
            let w = 0.5 + 0.5 * sin(2 * Double.pi * Double(s) / Double(samples))
            return (rayShortest + raySwing * CGFloat(w) + (rayLong(i) ? rayLonger : 0)) / rayMaximum(i)
        }
    }
    /// Where in its swing ray `i` starts (seconds into `rayPeriod`): the mockup's 1.9 radians after the one before.
    static func rayPhase(_ i: Int) -> Double {
        (Double(i) * 1.9 / 1.4).truncatingRemainder(dividingBy: rayPeriod)
    }

    // MARK: The Mac Battery

    /// The ring's colour: green, amber at 20% and under, red at 10% and under.
    enum Tint: Equatable { case green, amber, red }
    static func tint(_ percent: Int) -> Tint {
        percent <= 10 ? .red : (percent <= 20 ? .amber : .green)
    }

    /// How much of the ring is filled, 0 to 1, from the top going clockwise.
    static func fill(_ percent: Int) -> CGFloat { CGFloat(min(100, max(0, percent))) / 100 }

    /// The ring: its radius from the lens's centre, and its width (its inner edge clear of the lens).
    static func ringRadius(lensRadius r: CGFloat) -> CGFloat { r + 8.5 }
    static let ringWidth: CGFloat = 4

    // MARK: Words (Noah's to confirm)

    enum Copy {
        /// The Settings panel's row, on the iPhone Duo.
        static let rowTitle = "Around the Camera"
        /// Under it: where it shows and how to change it there; and the Mac Battery, or why it is not in the menu.
        static func footnote(mac: String, batteryOffered: Bool) -> String {
            let first = "On the cover, closed, Sill draws around the camera. Swipe sideways there to change it."
            return batteryOffered ? first + " Mac Battery shows \(mac)’s charge."
                                  : first + " Mac Battery is for a Mac with a battery that runs the latest Sill."
        }
        /// VoiceOver's name for the column's one element; its value is the style (`value`), and it is adjustable.
        static let label = "Around the camera"
        static func value(_ style: Style, battery: MacBattery?) -> String {
            guard style == .macBattery, let percent = battery?.percent else { return style.name }
            return "Mac Battery, \(percent) percent" + (battery?.charging == true ? ", charging" : "")
        }
        /// The percent beside the ring.
        static func percent(_ percent: Int) -> String { "\(percent)%" }
    }
}
