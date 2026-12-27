import CoreGraphics

/// The device in the first-time setup's pictures: the one the setup runs on, as it is held (Noah, 2026-12-26: "if you're an
/// iPhone, it should show an iPhone. If it's an iPhone Duo, it should show an iPhone Duo. If it's an iPad, it should show an iPad.").
/// Which one that is, what it looks like in its own points with Sill's screen on it (as photos of the app have it), and where
/// it stands in a picture. Pure, checked by Tests/checks/setup; SetupArt draws it.
enum SetupDevice: Hashable, CaseIterable {
    /// An iPhone upright and on its side: with a Dynamic Island, with a notch, with a Home button.
    case island, notch, home, islandSide, notchSide, homeSide
    /// The iPhone Duo closed, upright, on its side with the hinge down, and on its other side; open flat, half open like a book, open
    /// upright, and as a laptop.
    case cover, coverSide, coverSideHingeUp, open, book, openUpright, laptop
    case pad, padSide

    /// The device a screen of `size` with `safe` kept by iOS is. `pose`: the Duo's (`.unknown`: no Duo). `padSideways`: which way
    /// an iPad is held, which a window of its screen does not say.
    static func of(size: CGSize, safe: SetupLayout.Safe, pose: DuoPosture.Pose, pad isPad: Bool, padSideways: Bool) -> SetupDevice {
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
        if isPad { return padSideways ? .padSide : .pad }
        let sideways = size.width > size.height
        // What iOS keeps at the camera's edge: 59 to 68 points under a Dynamic Island, 44 to 50 at a notch, the status bar's 20 at the most without one.
        let kept = sideways ? max(safe.leading, safe.trailing) : safe.top
        if kept >= islandFrom { return sideways ? .islandSide : .island }
        if kept >= notchFrom { return sideways ? .notchSide : .notch }
        return sideways ? .homeSide : .home
    }
    static let islandFrom: CGFloat = 55, notchFrom: CGFloat = 40

    // MARK: What it looks like

    /// The hardware in or beside its screen.
    enum Cut { case none, island, notch, home, lensAndPill, lens }

    /// A row of Sill's buttons: `y` and `height`, and each button's x and width.
    struct Row: Equatable { var y: CGFloat, height: CGFloat, cells: [Span] }
    struct Span: Equatable { var x: CGFloat, width: CGFloat }

    /// Its screen in its own points, and what shows on it.
    struct Face: Equatable {
        var screen: CGSize
        /// The iPhone Duo's own body, whose corners are not alike; nil: an iPhone's or an iPad's, by the next two.
        var duo: DuoBody? = nil
        /// The screen's corner, and the frame round it.
        var corner: CGFloat = 0
        var border: CGFloat = 11
        /// What a Home button adds at two ends: above and below, or at the sides.
        var chin: CGFloat = 0
        var sideChin: CGFloat = 0
        var cut = Cut.none
        /// The cut on its side.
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
            a.screen == b.screen && a.duo == b.duo && a.bent == b.bent && a.leaves == b.leaves && a.picture == b.picture && a.rows == b.rows && a.trackpad == b.trackpad && a.cut == b.cut && a.desktop == b.desktop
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

        /// The Duo's body as it is seen, from the back, each part cut at the fold of a half open one: a part of each half.
        var body: [DuoBody.Part] {
            guard let duo else { return [] }
            return duo.parts.flatMap { part in halves(part.path).map { DuoBody.Part(kind: part.kind, path: $0) } }
        }
        /// Its screen as it is seen, a path for each half.
        var glass: [CGPath] { duo.map { halves($0.glassPath) } ?? [] }
        private func halves(_ path: CGPath) -> [CGPath] {
            guard bent || leaves else { return [path] }
            let far: CGFloat = 2000, sides = bent ? [CGRect(x: -far, y: -far, width: 2 * far, height: far + Self.fold), CGRect(x: -far, y: Self.fold, width: 2 * far, height: far)]
                                                  : [CGRect(x: -far, y: -far, width: far + Self.fold, height: 2 * far), CGRect(x: Self.fold, y: -far, width: far, height: 2 * far)]
            return sides.map { path.intersection(CGPath(rect: $0, transform: nil)) }.filter { !$0.isEmpty }.map { $0.bent(seen) }
        }

        /// All of it as it is seen, frame, spine and chins counted in, in the screen's own points.
        var whole: CGRect {
            guard let duo else { return CGRect(origin: .zero, size: screen).insetBy(dx: -border - sideChin, dy: -border - chin) }
            let r = duo.whole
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
        case .island: return Self.phone(CGSize(width: 402, height: 874), corner: 62, cut: .island, picture: CGRect(x: 8, y: 70, width: 386, height: 241),
                                        up: 0, trackpad: CGRect(x: 14, y: 532, width: 374, height: 318))
        case .notch: return Self.phone(CGSize(width: 390, height: 844), corner: 47, cut: .notch, picture: CGRect(x: 8, y: 52, width: 374, height: 234),
                                       up: 24, trackpad: CGRect(x: 14, y: 506, width: 362, height: 314))
        case .home:
            var face = Self.phone(CGSize(width: 375, height: 667), corner: 4, cut: .home, picture: CGRect(x: 8, y: 26, width: 359, height: 224),
                                  up: 70, trackpad: CGRect(x: 14, y: 462, width: 347, height: 191))
            (face.border, face.chin) = (13, 62)
            return face
        case .islandSide, .notchSide:
            return Face(screen: CGSize(width: 874, height: 402), corner: self == .islandSide ? 62 : 47, cut: self == .islandSide ? .island : .notch, sideways: true,
                        picture: CGRect(x: 80, y: 94, width: 716, height: 300),
                        rows: [Row(y: 12, height: 62, cells: Self.bar(76, 62, windows: [150, 250], 90, [390, 466, 542, 618, 694]))], desktop: (0, 6))
        case .homeSide:
            return Face(screen: CGSize(width: 667, height: 375), corner: 4, border: 13, sideChin: 62, cut: .home, sideways: true,
                        picture: CGRect(x: 40, y: 92, width: 587, height: 275),
                        rows: [Row(y: 12, height: 62, cells: Self.bar(20, 58, windows: [90, 180], 82, [330, 398, 466, 534, 602]))], desktop: (0, 6))
        case .cover:
            return Face(screen: CGSize(width: 466, height: 678), duo: .closed(hinge: .left), cut: .lensAndPill, picture: CGRect(x: 8, y: 8, width: 365, height: 228),
                        rows: [Row(y: 260, height: 50, cells: Self.even(5, 14, 456, 8)),
                               Row(y: 332, height: 50, cells: Self.spans([(14, 82), (106, 82), (198, 82), (290, 70), (371, 81)])),
                               Row(y: 399, height: 44, cells: Self.even(8, 14, 456, 8))],
                        desktop: (0, 3), trackpad: CGRect(x: 14, y: 454, width: 438, height: 208))
        case .coverSide:
            return Face(screen: CGSize(width: 678, height: 466), duo: .closed(hinge: .bottom), cut: .lens, sideways: true, picture: CGRect(x: 1, y: 78, width: 676, height: 387),
                        rows: [Row(y: 10, height: 58, cells: Self.bar(98, 64, windows: [182], 92, [296, 372, 448, 524, 600]))], desktop: (0, 5))
        case .coverSideHingeUp:
            // The camera beside the picture, which stops at its column, as the controls do.
            return Face(screen: CGSize(width: 678, height: 466), duo: .closed(hinge: .top), cut: .lens, sideways: true, picture: CGRect(x: 8, y: 78, width: 578, height: 380),
                        rows: [Row(y: 10, height: 58, cells: Self.bar(14, 64, windows: [98], 92, [212, 288, 364, 440, 516]))], desktop: (0, 5))
        case .open, .book:
            return Face(screen: CGSize(width: 951, height: 669), duo: .open(sideways: true), picture: CGRect(x: 9, y: 94, width: 933, height: 566),
                        rows: [Row(y: 10, height: 66, cells: Self.bar(22, 66, windows: [109, 226, 343], 104, [551, 629, 707, 785, 863]))], desktop: (0, 7), leaves: self == .book)
        case .openUpright, .laptop:
            return Face(screen: CGSize(width: 669, height: 951), duo: .open(sideways: false), picture: CGRect(x: 9, y: 9, width: 651, height: 437),
                        rows: [Row(y: 519, height: 57, cells: Self.bar(14, 63, windows: [98, 202, 306], 92, [410, 487, 564].map { $0 + 28 })),
                               Row(y: 597, height: 47, cells: Self.even(11, 14, 655, 9))],
                        desktop: (0, 5), trackpad: CGRect(x: 14, y: 655, width: 641, height: 273), bent: self == .laptop)
        case .pad:
            return Face(screen: CGSize(width: 744, height: 1133), corner: 30, border: 28, picture: CGRect(x: 9, y: 33, width: 726, height: 540),
                        rows: [Row(y: 604, height: 57, cells: Self.bar(13, 64, windows: [97, 202, 307], 93, [439, 515, 591, 667])),
                               Row(y: 682, height: 48, cells: Self.even(11, 13, 731, 9))],
                        desktop: (0, 6), trackpad: CGRect(x: 13, y: 750, width: 718, height: 356))
        case .padSide:
            return Face(screen: CGSize(width: 1133, height: 744), corner: 30, border: 28, picture: CGRect(x: 9, y: 94, width: 1115, height: 641),
                        rows: [Row(y: 10, height: 66, cells: Self.bar(16, 66, windows: [106, 220, 334, 448], 102, [735, 813, 891, 969, 1047]))], desktop: (0, 8))
        }
    }

    /// An iPhone upright: Apps, Aa, Keyboard, Desktop and Settings, the windows and Menus, the keys; `up`, how much higher than
    /// under a Dynamic Island.
    private static func phone(_ size: CGSize, corner: CGFloat, cut: Cut, picture: CGRect, up: CGFloat, trackpad: CGRect) -> Face {
        let k = size.width / 402, windows = [(14, 82), (104, 82), (194, 82), (320, 68)].map { Span(x: CGFloat($0.0) * k, width: CGFloat($0.1) * k) }
        return Face(screen: size, corner: corner, cut: cut, picture: picture,
                    rows: [Row(y: 335 - up, height: 50, cells: even(5, 14, size.width - 14, 8)), Row(y: 408 - up, height: 50, cells: windows),
                           Row(y: 476 - up, height: 44, cells: even(6, 14, size.width - 14, 8))], desktop: (0, 3), trackpad: trackpad)
    }

    // MARK: Where it stands

    /// It in a picture: `scale`, and its screen's top-left corner.
    struct Stand: Equatable {
        let device: SetupDevice
        let scale: CGFloat
        let origin: CGPoint
        /// All of it, frame and chins counted in.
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
            // An iPhone's frame is drawn as a thin ring there.
            let r = device.face.duo == nil ? CGRect(origin: .zero, size: size).insetBy(dx: -SetupCamera.ring / scale, dy: -SetupCamera.ring / scale) : device.face.whole
            return CGRect(x: at.x + r.minX * scale, y: at.y + r.minY * scale, width: r.width * scale, height: r.height * scale)
        }
    }

    static let grid = CGSize(width: 360, height: 354), ring: CGFloat = 3.5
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
        guard let upright = shown(.island, edge: .top, CGPoint(x: 134, y: 6), 0.55, foot: 240),
              let sideways = shown(.islandSide, edge: .leading, CGPoint(x: 4, y: 184), 0.4027, foot: nil) else { return nil }
        return SetupCamera(upright: upright, sideways: sideways, closer: CGRect(x: 2, y: 6, width: 118, height: 158), closerScale: 0.7, from: CGPoint(x: 0, y: 88))
    }()

    /// The picture for `device`: the Duo's closed cover in any pose of it, an iPhone with an island. Nil: this page is not shown there.
    static func of(_ device: SetupDevice) -> SetupCamera? {
        switch device {
        case .cover, .coverSide, .coverSideHingeUp, .open, .book, .openUpright, .laptop: return duo
        case .island, .islandSide: return island
        case .notch, .home, .notchSide, .homeSide, .pad, .padSide: return nil
        }
    }
}
