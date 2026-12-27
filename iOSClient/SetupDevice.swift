import CoreGraphics

/// The device in the first-time setup's pictures: the one the setup runs on, as it is held (Noah, 2026-12-26: "if you're an
/// iPhone, it should show an iPhone. If it's an iPhone Duo, it should show an iPhone Duo. If it's an iPad, it should show an iPad.").
/// Which one that is, what it looks like in its own points with Sill's screen on it (as photos of the app have it), and where
/// it stands in a picture. Pure, checked by Tests/checks/setup; SetupArt draws it.
enum SetupDevice: Hashable, CaseIterable {
    case iPhone(Phone, Hold), iPad(Pad, Hold)
    /// The iPhone Duo closed, upright, on its side with the hinge down, and on its other side; open flat, half open like a book, open
    /// upright, and as a laptop.
    case cover, coverSide, coverSideHingeUp, open, book, openUpright, laptop

    /// An iPhone by what is at its top: a Dynamic Island, a notch (from the iPhone 13 on), the wide one before it, or a Home button below.
    enum Phone: CaseIterable { case island, notch, wideNotch, home }
    /// An iPad by its size and its front: the mini; the 11-inch ones and the 10th generation; the 11-inch Pro from 2024 on, whose screen is
    /// rounder and whose front is narrower; the 13-inch ones, and that Pro; and those with a Home button.
    enum Pad: CaseIterable { case mini, eleven, elevenPro, thirteen, thirteenPro, home }
    /// How it is held: upright, or on its side with its top at the left or at the right.
    enum Hold: CaseIterable { case upright, topLeft, topRight }

    static let allCases: [SetupDevice] = Phone.allCases.flatMap { p in Hold.allCases.map { .iPhone(p, $0) } } + Pad.allCases.flatMap { p in Hold.allCases.map { .iPad(p, $0) } }
        + [.cover, .coverSide, .coverSideHingeUp, .open, .book, .openUpright, .laptop]

    /// What iOS says of the device itself, whatever window of it Sill has: the model ("iPad16,2"), its screen's own pixels, how it is held.
    struct Hand: Equatable {
        var model = ""
        var pixels = CGSize.zero
        var hold = Hold.upright
    }

    /// The device a screen of `size` with `safe` kept by iOS is. `pose`: the Duo's (`.unknown`: no Duo).
    static func of(size: CGSize, safe: SetupLayout.Safe, pose: DuoPosture.Pose, pad isPad: Bool, hand: Hand) -> SetupDevice {
        switch pose {
        case .closedUpright: return .cover
        // The hinge is on the camera's far side: the column iOS keeps at the right, the camera is at the bottom right and the hinge on top.
        case .closedSide: return safe.trailing > safe.leading ? .coverSideHingeUp : .coverSide
        case .flatLandscape: return .open
        case .book: return .book
        case .flatPortrait: return .openUpright
        case .laptop: return .laptop
        case .unknown: break
        }
        if isPad { return .iPad(pad(hand), hand.hold) }
        let sideways = size.width > size.height, hold: Hold = !sideways ? .upright : hand.hold == .topRight ? .topRight : .topLeft
        // What iOS keeps at the camera's edge: 59 to 68 points under a Dynamic Island, 44 to 50 at a notch, the status bar's 20 at the most without one.
        let kept = sideways ? max(safe.leading, safe.trailing) : safe.top
        if kept >= islandFrom { return .iPhone(.island, hold) }
        if kept >= notchFrom { return .iPhone((generation(hand.model, "iPhone") ?? 99) <= lastWideNotch ? .wideNotch : .notch, hold) }
        return .iPhone(.home, hold)
    }
    static let islandFrom: CGFloat = 55, notchFrom: CGFloat = 40
    /// The iPhone 12's identifiers begin with 13: the last with the wide notch.
    static let lastWideNotch = 13
    /// 13 of "iPhone13,2".
    private static func generation(_ model: String, _ word: String) -> Int? {
        model.hasPrefix(word) ? Int(model.dropFirst(word.count).prefix { $0.isNumber }) : nil
    }

    /// Which iPad has a screen of so many pixels, the nearest one's for a size not known here. The 12.9-inch Pro of 2017 has the pixels of
    /// the ones without a Home button: its model says.
    static func pad(_ hand: Hand) -> Pad {
        if generation(hand.model, "iPad") == 7 { return .home }
        let short = min(hand.pixels.width, hand.pixels.height), long = max(hand.pixels.width, hand.pixels.height)
        guard short > 0 else { return .mini }
        return pads.min { abs($0.short - short) + abs($0.long - long) < abs($1.short - short) + abs($1.long - long) }!.pad
    }
    static let pads: [(short: CGFloat, long: CGFloat, pad: Pad)] = [
        (1488, 2266, .mini), (1512, 2316, .mini), (1536, 2048, .home), (1620, 2160, .home), (1668, 2224, .home), (1640, 2360, .eleven), (1668, 2388, .eleven),
        (1668, 2420, .elevenPro), (2048, 2732, .thirteen), (2064, 2752, .thirteenPro)]

    // MARK: What it looks like

    /// A row of Sill's buttons: `y` and `height`, and each button's x and width.
    struct Row: Equatable { var y: CGFloat, height: CGFloat, cells: [Span] }
    struct Span: Equatable { var x: CGFloat, width: CGFloat }

    /// Its screen in its own points, and what shows on it.
    struct Face: Equatable {
        var screen: CGSize { body.screen }
        /// The device itself.
        var body: DeviceBody
        /// The pill iOS draws over the closed Duo's camera, held upright.
        var pill: CGRect? = nil
        /// Sill has one bar over the picture: the Duo closed and an iPhone, on its side.
        var sideways = false
        /// Where the Mac's picture goes, Sill's rows, the Desktop button among them, and the trackpad.
        var picture: CGRect
        var rows: [Row]
        var desktop: (row: Int, cell: Int)
        var trackpad: CGRect? = nil
        /// Folded as a laptop: the upper half stands, the lower one lies towards you (`bend`).
        var bent = false
        /// Half open like a book: each half turned to you round the fold (`leaf`).
        var leaves = false

        static func == (a: Face, b: Face) -> Bool {
            a.body == b.body && a.pill == b.pill && a.bent == b.bent && a.leaves == b.leaves && a.picture == b.picture && a.rows == b.rows && a.trackpad == b.trackpad && a.desktop == b.desktop
        }

        /// The fold's height on a bent one, how deep the lower half shows, and how much wider it is at the front.
        static let fold: CGFloat = 475.5, depth: CGFloat = 300, spread: CGFloat = 0.17
        /// Where a point of the lower half is seen.
        static func bend(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let t = (y - fold) / fold
            return CGPoint(x: 334.5 + (x - 334.5) * (1 + spread * t), y: fold + depth * t)
        }

        /// How far each half of a book is turned to you, and from how far away it is seen.
        static let leafTurn: CGFloat = 32 * .pi / 180, leafFrom: CGFloat = 2520
        /// Where a point of a half is seen: narrower, and larger the further it is from the fold.
        static func leaf(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let near = 1 / (1 - abs(x - fold) * sin(leafTurn) / leafFrom)
            return CGPoint(x: fold + (x - fold) * cos(leafTurn) * near, y: 334.5 + (y - 334.5) * near)
        }
        /// Where a point of the screen or the frame is seen, folded as it is.
        func seen(_ p: CGPoint) -> CGPoint {
            leaves ? Self.leaf(p.x, p.y) : bent && p.y > Self.fold ? Self.bend(p.x, p.y) : p
        }

        /// Its body as it is seen, from the back, each part cut at the fold of a half open Duo: a part of each half.
        var parts: [DeviceBody.Part] {
            body.parts.flatMap { part in halves(part.path).map { DeviceBody.Part(kind: part.kind, path: $0) } }
        }
        /// Its screen as it is seen, a path for each half.
        var glass: [CGPath] { halves(body.glassPath) }
        private func halves(_ path: CGPath) -> [CGPath] {
            guard bent || leaves else { return [path] }
            let far: CGFloat = 2000, sides = bent ? [CGRect(x: -far, y: -far, width: 2 * far, height: far + Self.fold), CGRect(x: -far, y: Self.fold, width: 2 * far, height: far)]
                                                  : [CGRect(x: -far, y: -far, width: far + Self.fold, height: 2 * far), CGRect(x: Self.fold, y: -far, width: far, height: 2 * far)]
            return sides.map { path.intersection(CGPath(rect: $0, transform: nil)) }.filter { !$0.isEmpty }.map { $0.bent(seen) }
        }

        /// All of it as it is seen, frame and spine counted in, in the screen's own points.
        var whole: CGRect {
            let r = body.whole
            guard bent || leaves else { return r }
            let corners = [r.minX, r.maxX].flatMap { x in [r.minY, r.maxY].map { seen(CGPoint(x: x, y: $0)) } }, xs = corners.map(\.x), ys = corners.map(\.y)
            return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        }
        var outer: CGSize { whole.size }
    }

    private static func even(_ n: Int, _ a: CGFloat, _ b: CGFloat, _ gap: CGFloat) -> [Span] {
        let w = (b - a - gap * CGFloat(n - 1)) / CGFloat(n)
        return (0..<n).map { Span(x: a + CGFloat($0) * (w + gap), width: w) }
    }
    /// A top bar: Apps, the windows, the buttons.
    private static func bar(_ x: CGFloat, _ w: CGFloat, windows: [CGFloat], _ windowWidth: CGFloat, _ buttons: [CGFloat]) -> [Span] {
        [Span(x: x, width: w)] + windows.map { Span(x: $0, width: windowWidth) } + buttons.map { Span(x: $0, width: w) }
    }
    private static func spans(_ all: [(CGFloat, CGFloat)]) -> [Span] { all.map { Span(x: $0.0, width: $0.1) } }

    var face: Face {
        switch self {
        case .iPhone(let phone, let hold): return Self.phone(phone, .iPhone(phone).held(hold), upright: hold == .upright)
        case .iPad(let pad, let hold): return Self.pad(.iPad(pad).held(hold), upright: hold == .upright)
        case .cover:
            return Face(body: .closed(hinge: .left), pill: CGRect(x: 391, y: 21, width: 54, height: 143), picture: CGRect(x: 8, y: 8, width: 365, height: 228),
                        rows: [Row(y: 260, height: 50, cells: Self.even(5, 14, 456, 8)),
                               Row(y: 332, height: 50, cells: Self.spans([(14, 82), (106, 82), (198, 82), (290, 70), (371, 81)])),
                               Row(y: 399, height: 44, cells: Self.even(8, 14, 456, 8))],
                        desktop: (0, 3), trackpad: CGRect(x: 14, y: 454, width: 438, height: 208))
        case .coverSide:
            return Face(body: .closed(hinge: .bottom), sideways: true, picture: CGRect(x: 1, y: 78, width: 676, height: 387),
                        rows: [Row(y: 10, height: 58, cells: Self.bar(98, 64, windows: [182], 92, [296, 372, 448, 524, 600]))], desktop: (0, 5))
        case .coverSideHingeUp:
            // The camera beside the picture, which stops at its column, as the controls do.
            return Face(body: .closed(hinge: .top), sideways: true, picture: CGRect(x: 8, y: 78, width: 578, height: 380),
                        rows: [Row(y: 10, height: 58, cells: Self.bar(14, 64, windows: [98], 92, [212, 288, 364, 440, 516]))], desktop: (0, 5))
        case .open, .book:
            return Face(body: .open(sideways: true), picture: CGRect(x: 9, y: 94, width: 933, height: 566),
                        rows: [Row(y: 10, height: 66, cells: Self.bar(22, 66, windows: [109, 226, 343], 104, [551, 629, 707, 785, 863]))], desktop: (0, 7), leaves: self == .book)
        case .openUpright, .laptop:
            return Face(body: .open(sideways: false), picture: CGRect(x: 9, y: 9, width: 651, height: 437),
                        rows: [Row(y: 519, height: 57, cells: Self.bar(14, 63, windows: [98, 202, 306], 92, [410, 487, 564].map { $0 + 28 })),
                               Row(y: 597, height: 47, cells: Self.even(11, 14, 655, 9))],
                        desktop: (0, 5), trackpad: CGRect(x: 14, y: 655, width: 641, height: 273), bent: self == .laptop)
        }
    }

    /// An iPhone. Upright: Apps, Aa, Keyboard, Desktop and Settings, the windows and Menus, the keys, each row where the screen's height
    /// and what iOS keeps at its top have it. On its side: the bar beside what iOS keeps, the picture under it.
    private static func phone(_ phone: Phone, _ body: DeviceBody, upright: Bool) -> Face {
        let (w, h) = (body.screen.width, body.screen.height)
        guard upright else {
            // Beside the island's 62 points or the notch's 47; an iPhone with a Home button keeps none.
            if phone == .home {
                return Face(body: body, sideways: true, picture: CGRect(x: 40, y: 92, width: 587, height: 275),
                            rows: [Row(y: 12, height: 62, cells: bar(20, 58, windows: [90, 180], 82, [330, 398, 466, 534, 602].map { $0 - 10 }))], desktop: (0, 6))
            }
            let kept: CGFloat = phone == .island ? 62 : 47, x = kept + 14
            return Face(body: body, sideways: true, picture: CGRect(x: kept + 18, y: 94, width: w - 2 * kept - 34, height: h - 102),
                        rows: [Row(y: 12, height: 62, cells: bar(x, 62, windows: [x + 84, x + 188], 92, (0..<5).map { w - x - 62 - 76 * CGFloat(4 - $0) }))], desktop: (0, 6))
        }
        let up: CGFloat, picture: CGRect, trackpad: CGRect
        switch phone {
        case .island: (up, picture, trackpad) = (0, CGRect(x: 8, y: 70, width: 386, height: 241), CGRect(x: 14, y: 532, width: 374, height: 318))
        case .notch, .wideNotch: (up, picture, trackpad) = (24, CGRect(x: 8, y: 52, width: 374, height: 234), CGRect(x: 14, y: 506, width: 362, height: 314))
        case .home: (up, picture, trackpad) = (70, CGRect(x: 8, y: 26, width: 359, height: 224), CGRect(x: 14, y: 462, width: 347, height: 191))
        }
        let k = w / 402, windows = [(14, 82), (104, 82), (194, 82), (320, 68)].map { Span(x: CGFloat($0.0) * k, width: CGFloat($0.1) * k) }
        return Face(body: body, picture: picture,
                    rows: [Row(y: 335 - up, height: 50, cells: even(5, 14, w - 14, 8)), Row(y: 408 - up, height: 50, cells: windows),
                           Row(y: 476 - up, height: 44, cells: even(6, 14, w - 14, 8))], desktop: (0, 3), trackpad: trackpad)
    }

    /// An iPad, by the photos of the mini and the 11-inch Pro. Upright: the picture to the middle, one row of Apps, the windows and four
    /// buttons, the keys, the trackpad. On its side: one bar under the status bar, with five. The buttons keep their size: a larger iPad
    /// shows more windows.
    private static func pad(_ body: DeviceBody, upright: Bool) -> Face {
        let (w, h) = (body.screen.width, body.screen.height), first = upright ? w - 305 : w - 401, from: CGFloat = upright ? 97 : 108, step: CGFloat = upright ? 105 : 117
        let windows = (0..<Int((first - from) / step)).map { from + step * CGFloat($0) }
        guard upright else {
            return Face(body: body, picture: CGRect(x: 9, y: 118, width: w - 18, height: h - 127),
                        rows: [Row(y: 34, height: 66, cells: bar(22, 66, windows: windows, 104, (0..<5).map { first + 78 * CGFloat($0) }))], desktop: (0, windows.count + 4))
        }
        let foot = (h * 0.506).rounded()
        return Face(body: body, picture: CGRect(x: 9, y: 33, width: w - 18, height: foot - 33),
                    rows: [Row(y: foot + 31, height: 57, cells: bar(13, 64, windows: windows, 93, (0..<4).map { first + 76 * CGFloat($0) })),
                           Row(y: foot + 109, height: 48, cells: even(11, 13, w - 13, 9))],
                    desktop: (0, windows.count + 3), trackpad: CGRect(x: 13, y: foot + 177, width: w - 26, height: h - foot - 204))
    }

    // MARK: Where it stands

    /// It in a picture: `scale`, and its screen's top-left corner.
    struct Stand: Equatable {
        let device: SetupDevice
        let scale: CGFloat
        let origin: CGPoint
        /// All of it, its frame counted in.
        let bounds: CGRect

        /// As large as fits a box `width` by `height` round (x, y).
        init(_ device: SetupDevice, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
            let face = device.face, outer = face.outer, k = min(width / outer.width, height / outer.height)
            self.device = device
            scale = k
            bounds = CGRect(x: x - outer.width * k / 2, y: y - outer.height * k / 2, width: outer.width * k, height: outer.height * k)
            origin = CGPoint(x: bounds.minX - face.whole.minX * k, y: bounds.minY - face.whole.minY * k)
        }

        /// A place on its screen, in the picture.
        func place(_ r: CGRect) -> CGRect {
            CGRect(x: origin.x + r.minX * scale, y: origin.y + r.minY * scale, width: r.width * scale, height: r.height * scale)
        }
        /// The Mac's picture on it as it is seen, on a book's two halves.
        var picture: CGRect {
            let face = device.face, r = face.picture, a = face.seen(r.origin), b = face.seen(CGPoint(x: r.maxX, y: r.maxY))
            return place(CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y))
        }
        /// The middle of its trackpad; nil without one.
        var trackpad: CGPoint? {
            guard let pad = device.face.trackpad else { return nil }
            let at = device.face.seen(CGPoint(x: pad.midX, y: pad.midY))
            return CGPoint(x: origin.x + at.x * scale, y: origin.y + at.y * scale)
        }
        /// The middle of its screen (the upper half's, folded as a laptop).
        var middle: CGPoint {
            let face = device.face
            return CGPoint(x: origin.x + face.screen.width / 2 * scale, y: origin.y + (face.bent ? Face.fold / 2 : face.screen.height / 2) * scale)
        }
    }

    /// How much wider than tall it is.
    private var shape: CGFloat { let o = face.outer; return o.width / o.height }

    /// Beside a Mac on the pictures' grid of 360 by 240 (Sound, Desktop): the device, and the Mac's place and scale; a wide
    /// device gets more room, and the Mac beside it stands a little smaller.
    var besideMac: (device: Stand, mac: CGPoint, macScale: CGFloat) {
        let wide = shape, width: CGFloat = wide > 1.2 ? 176 : wide > 0.8 ? 158 : 146
        let w = Stand(self, x: 0, y: 0, width: width, height: 196).bounds.width
        let its = Stand(self, x: 350 - w / 2 - (wide < 0.6 ? 12 : 0), y: 118, width: width, height: 196)
        return (its, CGPoint(x: wide < 0.6 ? 24 : 14, y: wide > 1.2 ? 48 : 34), wide > 0.8 ? 0.84 : 1)
    }
    /// The Mac beside it: 150 by 125, its screen's inside 136 by 78 from (7, 7).
    static let macSize = CGSize(width: 150, height: 125), macScreen = CGRect(x: 7, y: 7, width: 136, height: 78)

    /// Find your Mac: left on that grid, the Mac on its right.
    var looking: Stand { Stand(self, x: shape > 0.8 ? 98 : 104, y: 118, width: 132, height: 132) }

    /// Welcome's grid (360 by 330): at the right below the Mac, `turn` degrees to one side but for the laptop, which stands.
    var welcome: (device: Stand, turn: CGFloat) {
        let wide = shape, turn: CGFloat = face.bent ? 0 : wide < 0.8 ? -4 : -5, a = abs(turn) * .pi / 180
        let s = Stand(self, x: 0, y: 0, width: wide > 1.2 ? 200 : wide > 0.8 ? 184 : 150, height: wide < 0.6 ? 232 : 204).bounds.size
        return (Stand(self, x: 352 - (s.width * cos(a) + s.height * sin(a)) / 2, y: 312 - (s.height * cos(a) + s.width * sin(a)) / 2, width: s.width, height: s.height), turn)
    }

    /// A desktop of the shape this device's picture has: its size on the picture of the Mac.
    var ownDesktop: CGSize {
        let p = face.picture, a = p.width / p.height
        return a > 1.4 ? CGSize(width: 112, height: 112 / a) : CGSize(width: 80 * a, height: 80)
    }
}

/// The picture of "Pick a style around the camera" (Noah, 2026-12-26: it "should show an iPhone in portrait and landscape so that
/// they can get an actual idea of what the feature would look like"): the device upright, and before it the device on its side, each
/// screen in its own points with the style where the app itself puts it (CameraCorner.placement), scaled as a whole. On its side
/// the style is small, so its place is shown closer as well: larger, never brighter.
struct SetupCamera: Equatable {
    struct Shown: Equatable {
        var device: SetupDevice
        /// Its screen's top-left corner on the picture's grid, and its scale there.
        var at: CGPoint
        var scale: CGFloat
        var place: CameraCorner.Placement
        /// Where it ends on the picture: the rest is behind the other one. Nil: whole.
        var foot: CGFloat? = nil
        var size: CGSize { device.face.screen }
        /// All of it on the grid, frame and spine counted in.
        var whole: CGRect {
            let r = device.face.whole
            return CGRect(x: at.x + r.minX * scale, y: at.y + r.minY * scale, width: r.width * scale, height: r.height * scale)
        }
    }

    static let grid = CGSize(width: 360, height: 354)
    var upright: Shown
    var sideways: Shown
    /// The closer view's window on the grid, its scale, and the point of the sideways screen at its corner.
    var closer: CGRect
    var closerScale: CGFloat
    var from: CGPoint
    /// Where on the picture that part of the sideways screen is.
    var marked: CGRect {
        CGRect(x: sideways.at.x + from.x * sideways.scale, y: sideways.at.y + from.y * sideways.scale,
               width: closer.width / closerScale * sideways.scale, height: closer.height / closerScale * sideways.scale)
    }

    /// The closed iPhone Duo, its camera as the real one reports it (DuoPosture.standInOcclusions): upright the style runs down to the
    /// picture's bottom, on its side to the bar's, as StreamScreen's `cornerEnds` says.
    static let duo: SetupCamera? = {
        func shown(_ device: SetupDevice, _ at: CGPoint) -> Shown? {
            let face = device.face
            return CameraCorner.placement(closed: true, occlusions: DuoPosture.standInOcclusions(face.screen, boxBottom: nil), screen: face.screen,
                                          bottom: device == .coverSide ? face.picture.minY : nil, freeTo: device == .cover ? face.picture.maxY : nil)
                .map { Shown(device: device, at: at, scale: 0.44, place: $0) }
        }
        guard let upright = shown(.cover, CGPoint(x: 149, y: 7)), let sideways = shown(.coverSide, CGPoint(x: 7, y: 137.5)) else { return nil }
        return SetupCamera(upright: upright, sideways: sideways, closer: CGRect(x: 2, y: 6, width: 128, height: 116), closerScale: 1, from: .zero)
    }()

    /// An iPhone with a Dynamic Island, one of 62 points of safe area (CameraIsland.standIn, an iPhone 17's): upright the style is the band
    /// round the island down to the picture's top, on its side the strip beside the controls.
    static let island: SetupCamera? = {
        func shown(_ device: SetupDevice, edge: CameraIsland.Edge, _ at: CGPoint, _ scale: CGFloat, foot: CGFloat?) -> Shown? {
            let face = device.face
            return CameraCorner.placement(island: CameraIsland.standIn(inset: 62, edge: edge, size: face.screen), screen: face.screen, safe: 62, foot: 21,
                                          pictureTop: edge == .top ? face.picture.minY : nil, fullScreen: false)
                .map { Shown(device: device, at: at, scale: scale, place: $0, foot: foot) }
        }
        guard let upright = shown(.iPhone(.island, .upright), edge: .top, CGPoint(x: 136, y: 15), 0.53, foot: 240),
              let sideways = shown(.iPhone(.island, .topLeft), edge: .leading, CGPoint(x: 9.5, y: 190), 0.39, foot: nil) else { return nil }
        return SetupCamera(upright: upright, sideways: sideways, closer: CGRect(x: 2, y: 6, width: 118, height: 158), closerScale: 0.7, from: CGPoint(x: 0, y: 88))
    }()

    /// The picture for `device`: the Duo's closed cover in any pose of it, an iPhone with an island. Nil: this page is not shown there.
    static func of(_ device: SetupDevice) -> SetupCamera? {
        switch device {
        case .cover, .coverSide, .coverSideHingeUp, .open, .book, .openUpright, .laptop: return duo
        case .iPhone(.island, _): return island
        case .iPhone, .iPad: return nil
        }
    }
}
