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
            case .none: return String(localized: "None (Around the Camera)", defaultValue: "None", comment: "A choice of Around the Camera: nothing is drawn")
            case .ripples: return String(localized: "Ripples")
            case .dots: return String(localized: "Dots")
            case .sunRays: return String(localized: "Sun Rays")
            case .macBattery: return String(localized: "Mac Battery")
            }
        }

        /// It moves (while `animates` says so); the Mac Battery never does, and None draws nothing.
        var moves: Bool { self == .ripples || self == .dots || self == .sunRays }
    }

    /// The menu's order, and a swipe's (None only from the menu: a swipe steps through what draws).
    static let order: [Style] = [.none, .ripples, .dots, .sunRays, .macBattery]

    /// Where the choice is kept across launches (UserDefaults).
    static let key = "SillCameraCorner"
    /// The choice until one is made (Noah, 2026-12-26: "it should default to Mac battery"; Dots before), on the iPhone Duo and
    /// on an iPhone with a Dynamic Island alike.
    static let defaultStyle: Style = .macBattery
    /// What shows while the choice is not offered: the Mac Battery, with a Mac that has none or does not say.
    static let fallback: Style = .dots

    /// Kept once an iPhone Duo's start is settled, so that it is settled once (UserDefaults; CameraCornerStart).
    static let settledKey = "SillCameraCornerSettled"
    /// Whether this device's cover showed Dots until now with nothing chosen, the start before it became the Mac Battery: then Dots
    /// is kept as its choice (Noah, 2026-12-27: who "never touched the setting" and saw Dots "should still see" it). `savedMac`: it
    /// streamed before this launch, for the style shows beside a Mac's picture alone. `setUp`: it holds the first-time setup's word,
    /// so it ran a build whose start was the Mac Battery already. On the Duo alone: an iPhone's island had no style before.
    static func sawDots(raw: String?, settled: Bool, savedMac: Bool, setUp: Bool) -> Bool {
        raw == nil && !settled && savedMac && !setUp
    }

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

    /// What shows for the kept choice: it, while it is offered; else Dots (the Mac Battery with a Mac that does not say its
    /// battery), until it is offered again. The choice itself stays kept.
    static func shown(_ chosen: Style, battery: MacBattery?) -> Style {
        offered(battery: battery).contains(chosen) ? chosen : fallback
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

    /// How fast a moving style is drawn (Noah, 2026-12-23, of every animation at up to 120 a second: "That should include the
    /// pill effects"; docs/full-rate-plan.md, "The style round the camera"): at the screen's full rate whenever the screen runs
    /// at it anyway, for the picture, a finger or anything of Sill's that moves (ScreenPace), a change of style among them; else,
    /// the style alone moving, at `rest`. A style never stops, so at the full rate always it would hold the whole screen there
    /// for as long as the cover shows, a still picture beside it.
    enum Pace: Equatable { case full, rest }

    /// `true`: at the full rate always, whatever the rest of the screen does (Noah's to choose; the cost is in the plan).
    static let alwaysFull = false
    /// What the animations ask the render server for with nothing else moving (CAFrameRateRange).
    static let rest = (minimum: Float(20), maximum: Float(30), preferred: Float(30))
    /// The screen at rest again, the style goes on at the full rate this long: a picture that stops and starts (typing) does not
    /// change it each time.
    static let paceHolds = 1.0

    /// The pace now: `fast`, the screen runs at its full rate for something else; `since`, how long it has not.
    static func pace(fast: Bool, since: Double) -> Pace { alwaysFull || fast || since < paceHolds ? .full : .rest }

    // MARK: Where

    /// Where a style is drawn, in the space of the reader that measured the occlusions (the window's): `area`, the part
    /// of the column around the lens; `lens`, the camera's cut-out; `corner`, the area's corner for words (the Mac
    /// Battery's percent, a swipe's name) on its side; `pill`, upright, the pill iOS draws over the column (the style is
    /// a halo outside it, never under it), nil on its side (a circle round the lens); `words`, upright, where words go
    /// inside the area under all that is kept, over the style (nil: no room, VoiceOver says them).
    struct Placement: Equatable {
        var area: CGRect
        var lens: CGRect
        var corner: Corner
        var pill: CGRect? = nil
        var words: CGRect? = nil
        /// Which way a halo runs on from its pill: down the column under it (the Duo's cover upright), up and down alike (a
        /// Dynamic Island sideways), or nowhere, the pill lying on its side (an island upright).
        var halo: Halo = .down
        /// Where a swipe changes the style, in the area's own space; nil: all of it.
        var swipes: [CGRect]? = nil

        /// The room past the pill the halo's rings and long rays run into.
        var beyond: CGFloat {
            guard let pill = pillInArea else { return 0 }
            switch halo {
            case .down: return area.height - pill.maxY
            case .both: return max(pill.minY, area.height - pill.maxY)
            case .lying: return CameraCorner.pillGap
            }
        }

        /// The lens's centre and radius in the area's own space (its origin the area's top-left).
        var centre: CGPoint { CGPoint(x: lens.midX - area.minX, y: lens.midY - area.minY) }
        var lensRadius: CGFloat { min(lens.width, lens.height) / 2 }
        /// The pill in the area's own space.
        var pillInArea: CGRect? { pill.map { $0.offsetBy(dx: -area.minX, dy: -area.minY) } }
    }

    enum Halo: Equatable { case down, both, lying }

    enum Corner: Equatable { case topLeading, topTrailing, bottomLeading, bottomTrailing }

    /// The cover's camera as iOS reports it (`camera`), and what of its column is kept in fact (`kept`): what the rows
    /// upright (PhonePortraitLayout.Column), the picture on its side (CoverSide) and the style's area are measured from.
    /// What the real iPhone Duo reported on iOS 27.3 (2026-12-20, docs/steps/2026-12-20-duo-real.md): the lens (37×37)
    /// and a box round it, 82×84 at the top right upright and 84×82 at the top left on its side; nothing for the pill iOS
    /// draws over the column upright (the location arrow, the clock, Wi-Fi), down to about 163 pt. The simulator's box
    /// upright ran on to 170.
    struct Camera: Equatable {
        /// The lens's cut-out: the smallest occlusion the box holds.
        var lens: CGRect
        /// The occlusion at the screen's edge that holds the lens.
        var box: CGRect
        /// Held upright (the screen taller than wide): iOS draws its pill down from the lens.
        var upright: Bool
        /// Upright, the pill iOS draws: as wide as the lens and `pillPad` each side, its top a half circle round the lens,
        /// its bottom `pillGap` above the bottom of a box that runs on below the lens for the clock (the simulator's,
        /// taller than wide but short of the screen's middle), else `pillReach` lens radii below the lens's centre (as
        /// measured on the device, whose box is only the lens's square). Nil on its side.
        var pill: CGRect?
        /// What is kept: upright the box and the pill with `pillGap` under it; on its side the lens and `lensMargin`
        /// round it, whatever the box (the box's last points beside the bar hold nothing; a box a few points taller must
        /// not keep the picture out).
        var kept: CGRect
        /// Upright, the halo's own area: the column from the box's top to `pillGap` under the pill (all of what is kept
        /// but a box that runs on further). The style's area runs on below it to the bottom of what is beside the column
        /// (`placement`'s `freeTo`). Nil on its side.
        var halo: CGRect?
    }

    /// The pill's width each side of the lens, its gap above the bottom of what is kept, and its length below the lens's
    /// centre in lens radii where iOS reports nothing of it (the device: 54 pt wide, 20 to 163 pt, the lens at 29.3,
    /// 37 pt).
    static let pillPad: CGFloat = 8.5
    static let pillGap: CGFloat = 7
    static let pillReach: CGFloat = 6.25
    /// On its side, what is kept round the lens.
    static let lensMargin: CGFloat = 8

    /// The camera in what iOS reports as occluded (`occlusions`, nil: nothing read) on a screen `screen` (in the same
    /// space): the box, an occlusion at the screen's edge that holds a smaller one, the lens (the smallest it holds); the
    /// largest such box first. Nil when nothing like it is reported.
    static func camera(_ occlusions: [CGRect]?, screen: CGRect) -> Camera? {
        guard let occlusions, screen.width > 0, screen.height > 0 else { return nil }
        let boxes = occlusions.filter { !$0.isEmpty && atEdge($0, screen) }
            .sorted { $0.width * $0.height > $1.width * $1.height }
        for box in boxes {
            let inside = occlusions.filter { $0 != box && !$0.isEmpty && box.contains($0) }
            guard let lens = inside.min(by: { $0.width * $0.height < $1.width * $1.height }) else { continue }
            let r = min(lens.width, lens.height) / 2
            guard screen.height > screen.width else {
                let kept = lens.insetBy(dx: -lensMargin, dy: -lensMargin).intersection(screen)
                return Camera(lens: lens, box: box, upright: false, pill: nil, kept: kept, halo: nil)
            }
            let half = r + pillPad
            let top = lens.midY - half
            // The box runs on below the lens for the clock (taller than wide, but not the whole column): the pill to
            // its bottom; else as measured.
            let runsOn = box.height > box.width * 1.5 && box.height < screen.height / 2
            let bottom = runsOn ? box.maxY - pillGap : lens.midY + pillReach * r
            let pill = CGRect(x: lens.midX - half, y: top, width: 2 * half, height: bottom - top)
            let halo = CGRect(x: box.minX, y: box.minY, width: box.width, height: bottom + pillGap - box.minY).intersection(screen)
            return Camera(lens: lens, box: box, upright: true, pill: pill, kept: box.union(halo).intersection(screen), halo: halo)
        }
        return nil
    }

    /// What iOS reports as occluded, `occlusions` (nil: nothing read), as the cover's rules take it: the camera's box and
    /// lens replaced by what is kept of them (`Camera.kept`), and anything else across the camera's column (between the
    /// box's two sides) left out, as nothing of Sill's sits under it; everything as reported where no camera is.
    static func kept(_ occlusions: [CGRect]?, screen: CGRect) -> [CGRect]? {
        guard let occlusions else { return nil }
        guard let camera = camera(occlusions, screen: screen) else { return occlusions }
        return [camera.kept] + occlusions.filter { $0.maxX <= camera.box.minX || $0.minX >= camera.box.maxX }
    }

    /// Where to draw on a screen of `size`, from what iOS reports as occluded there (the reserved regions of kind
    /// occlusion, DuoPosture.occlusions; nil: nothing could be read). Only `closed` (the cover, in either closed
    /// pose). Upright the area is the column from its top down to `freeTo`, the bottom of what is beside it (the
    /// picture's bottom edge while the controls show, Full Screen's room's where the picture keeps out of the column;
    /// Noah, 2026-12-20: "there's still some empty space below the animation. Can you also make sure to fill that?"),
    /// never shorter than the halo's (`Camera.halo`: to just under the pill iOS draws); the style a halo round the pill's
    /// outline through all of it. The words go inside it under all that is kept, at most `wordsRoom` deep, when there is
    /// `wordsHeight` of room there. On its side the whole box when it is about square, else its end nearest the lens, its
    /// bottom at `bottom` (the bar's bottom edge, or the picture's top in Full Screen) when that is below the lens. Nil when
    /// nothing like it is reported: nothing is drawn.
    /// `fullScreen`: Full Screen, where nothing is drawn round the camera (Noah, 2026-12-21: "the gifs should go away").
    static func placement(closed: Bool, occlusions: [CGRect]?, screen size: CGSize, bottom: CGFloat? = nil,
                          freeTo: CGFloat? = nil, fullScreen: Bool = false) -> Placement? {
        guard closed, !fullScreen, size.width > 0, size.height > 0 else { return nil }
        let screen = CGRect(origin: .zero, size: size)
        guard let camera = camera(occlusions, screen: screen) else { return nil }
        let lens = camera.lens, box = camera.box
        if camera.upright, let halo = camera.halo {
            guard !halo.isNull, halo.contains(lens) else { return nil }
            // On down beside the column to the bottom of what is beside it, never past the screen.
            var area = halo
            if let freeTo, freeTo > area.maxY { area.size.height = min(freeTo, screen.maxY) - area.minY }
            // The words under all that is kept (a box that runs on further keeps them below it too), inside the area.
            let under = max(halo.maxY, camera.kept.maxY)
            let room = min(area.maxY - under, wordsRoom)
            let words = room >= wordsHeight ? CGRect(x: area.minX, y: under, width: area.width, height: room) : nil
            return Placement(area: area, lens: lens, corner: .bottomLeading, pill: camera.pill, words: words)
        }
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
        // Its bottom on the bar's bottom edge (or the picture's top), when the lens is clear above it and the area's top
        // is the screen's: the camera at the top.
        if let bottom, area.minY <= screen.minY + 1, bottom >= lens.maxY + clearance {
            area.size.height = bottom - area.minY
        }
        area = area.intersection(screen)
        guard !area.isNull, area.contains(lens) else { return nil }
        return Placement(area: area, lens: lens, corner: corner(area, lens: lens, screen: screen))
    }

    // MARK: Full Screen on the cover

    /// Full Screen on the closed cover (Noah, 2026-12-21: "you should use all available area as long as you're not cutting
    /// it away with the camera hole"; "whenever the picture clears the camera cutout, not the pill. When you're in full
    /// screen mode, the pill goes away"): only the lens counts, and `lensMargin` kept round it (`hole`); never the pill
    /// iOS draws (it hides it with the status bar), the box or the column. Two rooms clear of it, in the space the
    /// occlusions were read in: `under`, the screen's full width on the far side of the hole from the edge it is at (under
    /// it with the camera at the top, above it with the camera at the bottom), and `beside`, the screen's full height on
    /// the far side of it across. On the device upright (466×678) the hole is (391.7, 21.3, 53×53): under 466×603.7,
    /// beside 391.7×678; on its side (678×466) the hole (21.3, 21.3, 53×53): under 678×391.7, beside 603.7×466.
    struct FullScreenRooms: Equatable {
        var screen: CGRect
        var hole: CGRect
        var under: CGRect
        var beside: CGRect
        var upright: Bool
    }

    /// The rooms on a screen `screen` from what iOS reports as occluded there (`camera`); nil where no camera is read,
    /// so Full Screen keeps the room it had.
    static func fullScreenRooms(_ occlusions: [CGRect]?, screen: CGRect) -> FullScreenRooms? {
        guard let camera = camera(occlusions, screen: screen) else { return nil }
        let hole = camera.lens.insetBy(dx: -lensMargin, dy: -lensMargin).intersection(screen)
        guard !hole.isNull, !hole.isEmpty else { return nil }
        let under = hole.midY <= screen.midY
            ? CGRect(x: screen.minX, y: hole.maxY, width: screen.width, height: screen.maxY - hole.maxY)
            : CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: hole.minY - screen.minY)
        let beside = hole.midX >= screen.midX
            ? CGRect(x: screen.minX, y: screen.minY, width: hole.minX - screen.minX, height: screen.height)
            : CGRect(x: hole.maxX, y: screen.minY, width: screen.maxX - hole.maxX, height: screen.height)
        return FullScreenRooms(screen: screen, hole: hole, under: under, beside: beside, upright: camera.upright)
    }

    /// The largest size of `shape`'s shape inside `room` (zero without a shape or a room).
    static func fit(_ shape: CGSize, in room: CGRect) -> CGSize {
        guard shape.width > 0, shape.height > 0, room.width > 0, room.height > 0 else { return .zero }
        let s = min(room.width / shape.width, room.height / shape.height)
        return CGSize(width: shape.width * s, height: shape.height * s)
    }

    /// Where the picture goes in Full Screen on the cover, a picture of `video`'s shape: the largest of its shape that
    /// fits either room, whichever is the larger (under on a tie); at the screen's middle when that clears the hole, else
    /// moved just far enough into its room to clear it. Square corners (the stream screen's Full Screen). Without a
    /// picture yet, the space the Mac is told (`fullScreenSpace`). On the device upright: 16:9 466×262, 21:9 466×200 and
    /// 4:3 466×350 at the middle, 3:4 453×604 under the hole; on its side: 16:9 678×381 under the hole (y 74.3), 21:9
    /// 678×291 at the middle, 4:3 604×453 beside the hole, 3:4 350×466 at the middle.
    static func fullScreenPicture(_ rooms: FullScreenRooms, video: CGSize) -> CGRect {
        let u = fit(video, in: rooms.under), b = fit(video, in: rooms.beside)
        guard u.width * u.height > 0 || b.width * b.height > 0 else { return fullScreenSpace(rooms) }
        let (size, room) = b.width * b.height > u.width * u.height ? (b, rooms.beside) : (u, rooms.under)
        let middle = CGRect(x: rooms.screen.midX - size.width / 2, y: rooms.screen.midY - size.height / 2,
                            width: size.width, height: size.height)
        guard overlaps(middle, rooms.hole) else { return middle }
        return CGRect(x: min(max(middle.minX, room.minX), room.maxX - size.width),
                      y: min(max(middle.minY, room.minY), room.maxY - size.height),
                      width: size.width, height: size.height)
    }

    /// The picture's space in Full Screen on the cover, as the Mac is told it (the viewport's panel and room, which a
    /// Virtual Desktop is sized to): upright the larger room (under on a tie; on the device under, 466×603.7), on its side
    /// always the room under the hole, the full width (Noah, 2026-12-21, of the mockup with a Virtual Desktop: "closer to
    /// the 16 by 9 image"; 678×391.7), never beside it.
    static func fullScreenSpace(_ rooms: FullScreenRooms) -> CGRect {
        guard rooms.upright else { return rooms.under }
        return rooms.beside.width * rooms.beside.height > rooms.under.width * rooms.under.height ? rooms.beside : rooms.under
    }

    // MARK: iOS's disc at the cover's camera, while a dot shows

    /// How far iOS's disc reaches down from the lens's centre, in lens radii: while the microphone or a camera runs (SystemDots.disc)
    /// iOS lengthens the camera's cut-out downwards, however the cover is held, to hold its dot. On Noah's six screenshots of
    /// 2026-12-23 it ends 87.4 pt down upright and on its side, the lens's centre at 47.8 and its radius 18.5, no wider than the
    /// lens. iOS does not report it: the picture went on starting 74.3 pt down on them, which is the lens as iOS reports it
    /// and `lensMargin`.
    static let discReach: CGFloat = 2.14
    /// What the picture keeps from it. Less than the 8 pt round the lens: the disc shows only where it covers the picture.
    static let discMargin: CGFloat = 4

    /// What iOS's disc takes of a cover `screen`, `discMargin` round it, from what iOS reports as occluded there; nil where no
    /// camera is read. With the camera in the lower half (the cover on its side, the other way round, of which there is no
    /// screenshot) as far upwards too.
    static func disc(_ occlusions: [CGRect]?, screen: CGRect) -> CGRect? {
        guard let lens = camera(occlusions, screen: screen)?.lens else { return nil }
        let reach = discReach * min(lens.width, lens.height) / 2
        let top = lens.midY > screen.midY ? lens.midY - reach : lens.minY
        let disc = CGRect(x: lens.minX, y: top, width: lens.width, height: lens.midY + reach - top)
        return disc.insetBy(dx: -discMargin, dy: -discMargin).intersection(screen)
    }

    /// Where the picture goes in Full Screen on the cover while iOS's disc shows (`disc`; nil: it does not): where it goes at rest
    /// (`fullScreenPicture`) if that is clear of the disc, whichever room it is in; else the largest of its shape in the room
    /// under the disc, moved just far enough into it. Never into the other room, so it only ever gets a little smaller where it
    /// is. The space the Mac is told (`fullScreenSpace`) stays: a Virtual Desktop keeps its size, its windows and its stream, and
    /// its picture is scaled meanwhile (to 0.957 on its side, 0.972 upright).
    static func fullScreenPicture(_ rooms: FullScreenRooms, video: CGSize, disc: CGRect?) -> CGRect {
        let rest = fullScreenPicture(rooms, video: video)
        guard let disc, overlaps(rest, disc) else { return rest }
        let u = rooms.under
        let room = disc.midY <= rooms.screen.midY
            ? CGRect(x: u.minX, y: max(u.minY, disc.maxY), width: u.width, height: u.maxY - max(u.minY, disc.maxY))
            : CGRect(x: u.minX, y: u.minY, width: u.width, height: min(u.maxY, disc.minY) - u.minY)
        let size = fit(video, in: room)
        guard size.width > 0, size.height > 0 else { return room }
        return CGRect(x: rooms.screen.midX - size.width / 2,
                      y: min(max(rooms.screen.midY - size.height / 2, room.minY), room.maxY - size.height),
                      width: size.width, height: size.height)
    }

    /// With the controls showing: how much lower the picture's `panel` starts while iOS's disc shows (`disc`; nil: it does not), both
    /// in one space: down to the disc's end where the picture, of `video`'s shape in the panel's middle, would lie under it;
    /// else 0, and always 0 upright, where the panel is beside the camera's column. The Mac is told the panel without it.
    static func discInset(panel: CGRect, video: CGSize, disc: CGRect?) -> CGFloat {
        guard let disc, disc.midY < panel.midY else { return 0 }
        let fitted = fit(video, in: panel)
        let size = fitted.width > 0 ? fitted : panel.size
        let picture = CGRect(x: panel.midX - size.width / 2, y: panel.midY - size.height / 2, width: size.width, height: size.height)
        return overlaps(picture, disc) ? disc.maxY - panel.minY : 0
    }

    /// Two rectangles share some area (more than a hair: touching edges do not).
    static func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let i = a.intersection(b)
        return !i.isNull && i.width > 0.001 && i.height > 0.001
    }

    /// Upright, the least room for words under what is kept (a swipe's name, the Mac Battery's percent), and the most
    /// they take (the rest of the area under them is the style's alone).
    static let wordsHeight: CGFloat = 22
    static let wordsRoom: CGFloat = 56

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

    // MARK: The halo upright (Noah, 2026-12-20: "A halo around the whole pill looks good to me.")
    //
    // Upright iOS draws its own dark pill over the column (the lens, the location arrow, the clock, Wi-Fi), and whatever
    // is under it is hidden or dimmed: each style is drawn outside the pill's outline alone, strongest at it and fading
    // outward (duo/mock/upright-halo-all-styles.png). The pill (`Placement.pill`) is in the area's own space here.

    /// How far `p` lies outside the pill's outline (less than zero inside): its distance from the pill's middle line, less
    /// the pill's radius.
    static func outside(_ p: CGPoint, pill: CGRect) -> CGFloat {
        let rho = pill.width / 2
        let top = pill.minY + rho, bottom = max(top, pill.maxY - rho)
        return hypot(p.x - pill.midX, p.y - min(max(p.y, top), bottom)) - rho
    }

    /// Dots round the pill: the grid over an area of `size`, none within `dotGap` of the outline, in bands `dotBand` deep
    /// counted outward from it (the same sizes and brightness as round the lens). `centred`: the grid the same on either side
    /// of the pill (round a Dynamic Island), no dot cut at the area's edge.
    static func haloDots(size: CGSize, pill: CGRect, centred: Bool = false) -> [Dot] {
        var dots: [Dot] = []
        let across = grid(size.width, middle: centred ? pill.midX : nil), down = grid(size.height, middle: centred ? pill.midY : nil)
        var y = down.from
        while y < down.to {
            var x = across.from
            while x < across.to {
                let d = outside(CGPoint(x: x, y: y), pill: pill)
                if d >= dotGap {
                    let band = Int((d - dotGap) / dotBand)
                    dots.append(Dot(centre: CGPoint(x: x, y: y), radius: 0.5 + 1.28 * dotNearness(band), band: band))
                }
                x += dotSpacing
            }
            y += dotSpacing
        }
        return dots
    }

    /// Where the grid's dots lie along `length`: from half a spacing to its end, or out from `middle` both ways, whole dots
    /// only (two rows then fit over an island 14 pt from the edge, as many under it).
    private static func grid(_ length: CGFloat, middle: CGFloat?) -> (from: CGFloat, to: CGFloat) {
        guard let middle else { return (dotSpacing / 2, length) }
        let largest: CGFloat = 0.5 + 1.28
        let first = middle.truncatingRemainder(dividingBy: dotSpacing)
        return (first < largest ? first + dotSpacing : first, length - largest)
    }

    /// The halo's dots as layers: one per band near enough the pill for the wave to move it (`dotNearness` above 0),
    /// framed by its own dots (whole points, so a band draws no larger than it is), and all the farther ones, whose
    /// brightness never changes, in one still layer. Every dot in exactly one.
    struct DotLayer: Equatable {
        var band: Int
        var moves: Bool
        var frame: CGRect
        var dots: [Dot]
    }
    static func dotLayers(_ dots: [Dot]) -> [DotLayer] {
        var layers: [DotLayer] = []
        for (band, inBand) in Dictionary(grouping: dots, by: { dotNearness($0.band) > 0 ? $0.band : -1 }).sorted(by: { $0.key < $1.key }) {
            let frame = inBand.reduce(CGRect.null) {
                $0.union(CGRect(x: $1.centre.x - $1.radius, y: $1.centre.y - $1.radius, width: 2 * $1.radius, height: 2 * $1.radius))
            }
            let whole = CGRect(x: frame.minX.rounded(.down), y: frame.minY.rounded(.down),
                               width: frame.maxX.rounded(.up) - frame.minX.rounded(.down),
                               height: frame.maxY.rounded(.up) - frame.minY.rounded(.down))
            layers.append(DotLayer(band: band < 0 ? inBand.map(\.band).min() ?? 0 : band, moves: band >= 0, frame: whole, dots: inBand))
        }
        return layers
    }

    /// Ripples round the pill: rings in its shape, each growing from `clearance` outside the outline down to the area's
    /// foot (`below`, the room under the pill; `haloRippleTravel` at the least) as it fades, so they spread through all of
    /// the room. Near the pill they move at `haloRippleSpeed` (as fast as round the lens) and lie `haloRippleNear` apart
    /// (as before the room below was filled), then speed up, at most `haloRippleFastest` at the foot, so they spread
    /// apart; one ring every `haloRippleSpacing` of the way, `rippleCount` to `haloRippleMost`.
    struct HaloRipples: Equatable {
        /// How far out the rings go, from `clearance`.
        var travel: CGFloat
        var count: Int
        var period: Double
        /// The speed at the start as a part of the average (1: steady; less than 1, the speed grows on the way).
        var start: CGFloat
    }
    static let haloRippleTravel: CGFloat = 24
    static let haloRippleSpeed: CGFloat = 7
    static let haloRippleNear: CGFloat = 4
    static let haloRippleFastest: CGFloat = 28
    static let haloRippleSpacing: CGFloat = 10
    static let haloRippleMost = 10
    static func haloRipples(below: CGFloat) -> HaloRipples {
        let travel = max(haloRippleTravel, below - clearance)
        let count = min(haloRippleMost, max(rippleCount, Int((travel / haloRippleSpacing).rounded(.up))))
        // Rings `haloRippleNear` apart at `haloRippleSpeed` near the pill, unless the foot would come faster than
        // `haloRippleFastest`: then a longer period.
        let period = max(Double(haloRippleNear) * Double(count) / Double(haloRippleSpeed),
                         2 * Double(travel) / Double(haloRippleSpeed + haloRippleFastest))
        return HaloRipples(travel: travel, count: count, period: period,
                           start: min(1, haloRippleSpeed * CGFloat(period) / travel))
    }
    /// How far a ring has gone, `u` of the way through its period (0 to 1): the speed growing steadily from `start`.
    static func haloRippleAlong(_ u: CGFloat, _ plan: HaloRipples) -> CGFloat {
        plan.travel * (plan.start * u + (1 - plan.start) * u * u)
    }
    /// Ring `i` still: how far out, how bright (fading with the distance gone).
    static func haloRipple(_ i: Int, _ plan: HaloRipples) -> (out: CGFloat, alpha: CGFloat) {
        let along = haloRippleAlong(CGFloat(i) / CGFloat(plan.count), plan)
        return (clearance + along, rippleAlpha * (1 - along / plan.travel))
    }
    /// The rings' timing (a cubic Bézier through 0 and 1, the time on its x steady): `haloRippleAlong` exactly.
    static func haloRippleTiming(_ plan: HaloRipples) -> (Float, Float, Float, Float) {
        (1 / 3, Float(plan.start / 3), 2 / 3, Float((1 + plan.start) / 3))
    }

    /// The pill grown by `by` on every side, its ends still half circles.
    static func grown(_ pill: CGRect, by: CGFloat) -> CGRect { pill.insetBy(dx: -by, dy: -by) }

    /// The pill's outline from its top's middle, clockwise: the point `t` of the way round (0 to 1) and the outward
    /// direction there (radians, 0 to the right, a quarter turn down).
    static func around(_ pill: CGRect, _ t: CGFloat) -> (point: CGPoint, angle: CGFloat) {
        let rho = pill.width / 2
        let straight = max(0, pill.height - 2 * rho)
        let top = CGPoint(x: pill.midX, y: pill.minY + rho), bottom = CGPoint(x: pill.midX, y: pill.minY + rho + straight)
        let arc = CGFloat.pi * rho
        var s = (t - t.rounded(.down)) * (2 * arc + 2 * straight)
        func on(_ c: CGPoint, _ a: CGFloat) -> (point: CGPoint, angle: CGFloat) { (CGPoint(x: c.x + rho * cos(a), y: c.y + rho * sin(a)), a) }
        if s < arc / 2 { return on(top, -.pi / 2 + s / rho) }
        s -= arc / 2
        if s < straight { return (CGPoint(x: pill.maxX, y: top.y + s), 0) }
        s -= straight
        if s < arc { return on(bottom, s / rho) }
        s -= arc
        if s < straight { return (CGPoint(x: pill.minX, y: bottom.y - s), .pi) }
        s -= straight
        return on(top, .pi + s / rho)
    }

    /// The pill's outline as a path from its top's middle, clockwise (the Mac Battery's level runs along it); of a pill that
    /// lies on its side too (a Dynamic Island upright).
    static func outline(_ pill: CGRect) -> CGPath {
        guard pill.width <= pill.height else { return lyingOutline(pill) }
        let rho = pill.width / 2
        let top = CGPoint(x: pill.midX, y: pill.minY + rho), bottom = CGPoint(x: pill.midX, y: max(top.y, pill.maxY - rho))
        let path = CGMutablePath()
        path.move(to: CGPoint(x: pill.midX, y: pill.minY))
        path.addRelativeArc(center: top, radius: rho, startAngle: -.pi / 2, delta: .pi / 2)
        path.addLine(to: CGPoint(x: pill.maxX, y: bottom.y))
        path.addRelativeArc(center: bottom, radius: rho, startAngle: 0, delta: .pi)
        path.addLine(to: CGPoint(x: pill.minX, y: top.y))
        path.addRelativeArc(center: top, radius: rho, startAngle: .pi, delta: .pi / 2)
        return path
    }

    private static func lyingOutline(_ pill: CGRect) -> CGPath {
        let rho = pill.height / 2
        let left = CGPoint(x: pill.minX + rho, y: pill.midY), right = CGPoint(x: pill.maxX - rho, y: pill.midY)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: pill.midX, y: pill.minY))
        path.addLine(to: CGPoint(x: right.x, y: pill.minY))
        path.addRelativeArc(center: right, radius: rho, startAngle: -.pi / 2, delta: .pi)
        path.addLine(to: CGPoint(x: left.x, y: pill.maxY))
        path.addRelativeArc(center: left, radius: rho, startAngle: .pi / 2, delta: .pi)
        path.addLine(to: CGPoint(x: pill.midX, y: pill.minY))
        return path
    }

    /// Sun Rays round the pill: `haloRayCount` short rays along the outline, pointing outward from `rayGap` outside it,
    /// every third longer and brighter, each growing and shrinking as round the lens (no turn: a pill does not turn).
    static let haloRayCount = 40
    static let haloRayShortest: CGFloat = 4
    static let haloRaySwing: CGFloat = 5
    static let haloRayLonger: CGFloat = 4
    static func haloRayMaximum(_ i: Int) -> CGFloat { haloRayShortest + haloRaySwing + (rayLong(i) ? haloRayLonger : 0) }
    /// Under the pill the rays pointing down run on into the room below (`below`), the straight-down ones to
    /// `haloRayFoot` short of the area's foot, the others the less the more they lean (by the square of the sine of their
    /// direction), fading to their tips; the rest as they were. Ray `i`'s longest, at `angle` (0 to the right, a quarter
    /// turn down), from `rayGap` outside the outline. Each swings by the same part of its length as before.
    static let haloRayFoot: CGFloat = 2
    /// `both`: those pointing up run on as those pointing down do (`Halo.both`).
    static func haloRayReach(_ i: Int, angle: CGFloat, below: CGFloat, both: Bool = false) -> CGFloat {
        let base = haloRayMaximum(i), down = both ? abs(sin(angle)) : max(0, sin(angle))
        return base + max(0, below - rayGap - haloRayFoot - base) * down * down
    }
    /// Where a ray's tip begins to fade, as a part of its length: its own short length solid, the rest fading.
    static func haloRayFade(_ i: Int, reach: CGFloat) -> CGFloat { min(1, haloRayMaximum(i) / max(reach, 1)) }
    static func haloRayLengths(_ i: Int, samples: Int = 12) -> [CGFloat] {
        (0...samples).map { s in
            let w = 0.5 + 0.5 * sin(2 * Double.pi * Double(s) / Double(samples))
            return (haloRayShortest + haloRaySwing * CGFloat(w) + (rayLong(i) ? haloRayLonger : 0)) / haloRayMaximum(i)
        }
    }

    /// The Mac Battery upright: the level along the pill's outline, grown so the stroke (`ringWidth`) stays outside it.
    static let batteryOut: CGFloat = ringWidth / 2 + clearance

    // MARK: The Mac Battery

    /// The level's colour, as iOS colours its own battery at every level (Noah, 2026-12-22: "match iOS's colors at all
    /// percentages, including 20%"), for the Mac's: yellow while the Mac is in Low Power Mode, whatever the level and on
    /// power too; else green on power, whatever the level; else red at 20% and under, and green above. Sources:
    /// docs/steps/2026-12-22-small-1222.md.
    enum Tint: Equatable { case green, yellow, red }
    static func tint(_ battery: MacBattery) -> Tint {
        if battery.lowPower == true { return .yellow }
        if battery.charging == true { return .green }
        return (battery.percent ?? 100) <= lowPercent ? .red : .green
    }
    /// iOS's low battery: at this and under.
    static let lowPercent = 20

    /// How much of the ring is filled, 0 to 1, from the top going clockwise.
    static func fill(_ percent: Int) -> CGFloat { CGFloat(min(100, max(0, percent))) / 100 }

    /// The ring: its radius from the lens's centre, and its width (its inner edge clear of the lens).
    static func ringRadius(lensRadius r: CGFloat) -> CGFloat { r + 8.5 }
    static let ringWidth: CGFloat = 4

    // MARK: Words (Noah's to confirm)

    enum Copy {
        /// The Settings panel's row, on the iPhone Duo and on an iPhone with a Dynamic Island.
        static let rowTitle = String(localized: "Around the Camera")
        /// Under it: where it shows and how to change it there; and the Mac Battery, or why it is not in the menu.
        /// `island`: an iPhone with a Dynamic Island, not the Duo.
        static func footnote(mac: String, batteryOffered: Bool, island: Bool = false) -> String {
            let first = island
                ? String(localized: "Sill draws around the Dynamic Island. With the iPhone sideways, swipe left or right above or below it to change it.")
                : String(localized: "On the cover, closed, Sill draws around the camera. Swipe sideways there to change it.")
            return batteryOffered ? first + sentenceGap + String(localized: "Mac Battery shows \(mac)’s charge.")
                                  : first + sentenceGap + String(localized: "Mac Battery is for a Mac with a battery that runs the latest Sill.")
        }
        /// VoiceOver's name for the column's one element; its value is the style (`value`), and it is adjustable.
        static let label = String(localized: "Around the camera")
        static func value(_ style: Style, battery: MacBattery?) -> String {
            guard style == .macBattery, let percent = battery?.percent else { return style.name }
            return [String(localized: "Mac Battery, \(percent) percent"), battery?.charging == true ? String(localized: "charging") : nil,
                    battery?.lowPower == true ? String(localized: "Low Power Mode") : nil].compactMap { $0 }.joined(separator: ", ")
        }
        /// The percent beside the ring.
        static func percent(_ percent: Int) -> String { "\(percent)%" }
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
