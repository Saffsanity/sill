import SwiftUI

/// The body of each device Sill's pictures draw, one drawing for all of them (Noah, 2026-12-27: "The duo has one edge that's squared
/// and one edge that's rounded … Make sure that the mock device that you're making looks as similar to the duo as possible", and then:
/// "Make sure you look at all of the other device types and ensure that they are accurate as well."): the iPhone Duo closed and open, an
/// iPhone with a Dynamic Island, with either size of notch and with a Home button, and the iPads.
///
/// The Duo, closed: the side with the hinge is straight with square corners and the hinge's spine shows along it, the side that opens is
/// round; open, all four corners are round and the hinge shows as a line in the frame's two edges.
///
/// Drawn from measures alone: the sizes and corner radii Xcode's Simulator gives each device's screen and where its buttons are, how
/// wide the front is round the screen from the sizes Apple publishes (docs/first-run-setup-plan.md has them all), and the Duo's camera
/// where iOS reports it (docs/iphone-duo-plan.md). All in the screen's own points, its top-left corner (0, 0). A shape and its numbers
/// only; SetupArt and SetupCameraPicture draw it, folded as SetupDevice.Face has it.
struct DeviceBody: Equatable {
    /// Where the hinge is, as the closed Duo is held: at the left upright, at the bottom or the top on its side.
    enum Side: CaseIterable { case left, bottom, right, top }
    struct Corners: Equatable { var topLeft: CGFloat, topRight: CGFloat, bottomRight: CGFloat, bottomLeft: CGFloat }

    var screen: CGSize
    /// The screen's corners, the black front's round it, and the frame's round that.
    var glass: Corners, front: Corners, shell: Corners
    var frontRect: CGRect, shellRect: CGRect
    /// The hinge's spine beside the closed one's square edge.
    var spine: CGRect?
    /// Volume up, volume down, and the side button: what stands out of the frame.
    var buttons: [CGRect]
    /// The camera in the closed Duo's screen; nil on its inner screen, whose camera is under it, and on every other device.
    var lens: CGRect?
    /// In an iPhone's screen, at its top: the Dynamic Island, or the notch, which is one with the front.
    var island: CGRect? = nil
    var notch: CGPath? = nil
    /// On the front beside the screen: the Home button, the slot over it and an iPad's camera.
    var home: CGRect? = nil, slot: CGRect? = nil, eye: CGRect? = nil
    /// The hinge's line across the open one's frame.
    var seams: [CGRect] = []

    /// How wide the frame's metal is.
    static let metal: CGFloat = 5

    /// Closed: the cover, 466 by 678 upright, a quarter turn to the left for each side the hinge goes on.
    static func closed(hinge: Side) -> DeviceBody {
        let screen = CGSize(width: 466, height: 678), shell = CGRect(x: -14, y: -14, width: 492, height: 706)
        let body = DeviceBody(screen: screen, glass: Corners(topLeft: 8, topRight: 59, bottomRight: 59, bottomLeft: 8),
                           front: Corners(topLeft: 15, topRight: 68, bottomRight: 68, bottomLeft: 15),
                           shell: Corners(topLeft: 2, topRight: 73, bottomRight: 73, bottomLeft: 2),
                           frontRect: shell.insetBy(dx: metal, dy: metal), shellRect: shell,
                           spine: CGRect(x: -25, y: -9, width: 11, height: 696),
                           buttons: [CGRect(x: 290, y: -17, width: 63, height: 6), CGRect(x: 210, y: -17, width: 63, height: 6), CGRect(x: 475, y: 188, width: 6, height: 107)],
                           lens: CGRect(x: 399.7, y: 29.3, width: 37, height: 37))
        return (0..<Side.allCases.firstIndex(of: hinge)!).reduce(body) { turned, _ in turned.turnedLeft }
    }

    /// Open: the inner screen, 669 by 951 upright, or turned to the right on its side.
    static func open(sideways: Bool) -> DeviceBody {
        func all(_ r: CGFloat) -> Corners { Corners(topLeft: r, topRight: r, bottomRight: r, bottomLeft: r) }
        let screen = CGSize(width: 669, height: 951), shell = CGRect(origin: .zero, size: screen).insetBy(dx: -16, dy: -16)
        let body = DeviceBody(screen: screen, glass: all(55), front: all(64), shell: all(69), frontRect: shell.insetBy(dx: metal, dy: metal), shellRect: shell,
                           spine: nil, buttons: [CGRect(x: -19, y: 97, width: 6, height: 63), CGRect(x: -19, y: 171, width: 6, height: 63), CGRect(x: 179, y: -19, width: 107, height: 6)],
                           seams: [CGRect(x: -16, y: 474, width: 16, height: 3), CGRect(x: 669, y: 474, width: 16, height: 3)])
        return sideways ? body.turnedLeft.turnedLeft.turnedLeft : body
    }

    // MARK: An iPhone and an iPad

    /// Upright: a screen of `size` with `corner`, `side` of front and frame beside it and `cap` above and below, `outer` the frame's own
    /// corner. A button is where it starts and how long it is: `left` and `right` from the screen's top, `top` from its left edge.
    private static func slab(_ size: CGSize, corner: CGFloat, side: CGFloat, cap: CGFloat? = nil, outer: CGFloat,
                             left: [(CGFloat, CGFloat)] = [], right: [(CGFloat, CGFloat)] = [], top: [(CGFloat, CGFloat)] = []) -> DeviceBody {
        func all(_ r: CGFloat) -> Corners { Corners(topLeft: r, topRight: r, bottomRight: r, bottomLeft: r) }
        let cap = cap ?? side, shell = CGRect(origin: .zero, size: size).insetBy(dx: -side, dy: -cap)
        return DeviceBody(screen: size, glass: all(corner), front: all(outer - metal), shell: all(outer), frontRect: shell.insetBy(dx: metal, dy: metal), shellRect: shell, spine: nil,
                          buttons: left.map { CGRect(x: shell.minX - 3, y: $0.0, width: 6, height: $0.1) } + right.map { CGRect(x: shell.maxX - 3, y: $0.0, width: 6, height: $0.1) }
                              + top.map { CGRect(x: $0.0, y: shell.minY - 3, width: $0.1, height: 6) },
                          lens: nil)
    }

    static func iPhone(_ phone: SetupDevice.Phone) -> DeviceBody {
        switch phone {
        case .island:       // an iPhone 17
            var body = slab(CGSize(width: 402, height: 874), corner: 62, side: 15, outer: 77, left: [(142, 34), (203, 64), (282, 64)], right: [(244, 101)])
            body.island = CGRect(x: 138.3, y: 14, width: 125.4, height: 36.7)
            return body
        case .notch, .wideNotch:        // an iPhone 14, an iPhone 12
            var body = slab(CGSize(width: 390, height: 844), corner: 47, side: 21, outer: 68, left: [(121, 32), (185, 72), (269, 72)], right: [(208, 117)])
            body.notch = notch(phone == .notch ? 162 : 208, deep: phone == .notch ? 34 : 32, on: 390)
            return body
        case .home:         // an iPhone SE
            var body = slab(CGSize(width: 375, height: 667), corner: 0, side: 28, cap: 111, outer: 61, left: [(3, 36), (77, 68), (158, 68)], right: [(77, 68)])
            body.home = CGRect(x: 154.5, y: 689, width: 66, height: 66)
            body.slot = CGRect(x: 157.5, y: -60, width: 60, height: 9)
            return body
        }
    }

    static func iPad(_ pad: SetupDevice.Pad) -> DeviceBody {
        // Volume beside the screen at the right, or on top; the top button; the camera at the middle of the long side the Pencil is on, or on top.
        switch pad {
        case .mini: return slab(CGSize(width: 744, height: 1133), corner: 21.5, side: 60, outer: 81, top: [(22, 65), (98, 65), (611, 111)]).eyed(CGPoint(x: 372, y: -30))
        case .eleven: return slab(CGSize(width: 820, height: 1180), corner: 18, side: 54, outer: 75, right: [(61, 52), (123, 52)], top: [(701, 89)]).eyed(CGPoint(x: 847, y: 590))
        case .elevenPro: return slab(CGSize(width: 834, height: 1210), corner: 30, side: 44, outer: 75, right: [(54, 52), (117, 52)], top: [(741, 63)]).eyed(CGPoint(x: 856, y: 605))
        case .thirteen: return slab(CGSize(width: 1024, height: 1366), corner: 18, side: 46, outer: 66, right: [(61, 52), (123, 52)], top: [(897, 89)]).eyed(CGPoint(x: 1047, y: 683))
        case .thirteenPro: return slab(CGSize(width: 1032, height: 1376), corner: 30, side: 44, outer: 75, right: [(54, 52), (117, 52)], top: [(939, 63)]).eyed(CGPoint(x: 1054, y: 688))
        case .home:
            var body = slab(CGSize(width: 810, height: 1080), corner: 0, side: 47, cap: 111, outer: 48, right: [(-27, 52), (36, 52)], top: [(729, 63)]).eyed(CGPoint(x: 405, y: -55))
            body.home = CGRect(x: 377, y: 1107, width: 56, height: 56)
            return body
        }
    }
    private func eyed(_ at: CGPoint) -> DeviceBody {
        var body = self
        body.eye = CGRect(x: at.x - 7, y: at.y - 7, width: 14, height: 14)
        return body
    }

    /// A notch `wide` at its middle in the top edge of a screen `across`: its own corners round, and the screen's edge round into it.
    private static func notch(_ wide: CGFloat, deep: CGFloat, on across: CGFloat) -> CGPath {
        let path = CGMutablePath(), a = (across - wide) / 2, b = across - a, ear: CGFloat = 7, r: CGFloat = 21
        path.move(to: CGPoint(x: a - ear, y: 0))
        path.addArc(tangent1End: CGPoint(x: a, y: 0), tangent2End: CGPoint(x: a, y: deep), radius: ear)
        path.addArc(tangent1End: CGPoint(x: a, y: deep), tangent2End: CGPoint(x: b, y: deep), radius: r)
        path.addArc(tangent1End: CGPoint(x: b, y: deep), tangent2End: CGPoint(x: b, y: 0), radius: r)
        path.addArc(tangent1End: CGPoint(x: b, y: 0), tangent2End: CGPoint(x: b + ear, y: 0), radius: ear)
        path.addLine(to: CGPoint(x: b + ear, y: 0))
        return path
    }

    /// Held as `hold` says: what was its top at the left, or at the right.
    func held(_ hold: SetupDevice.Hold) -> DeviceBody {
        switch hold {
        case .upright: return self
        case .topLeft: return turnedLeft
        case .topRight: return turnedLeft.turnedLeft.turnedLeft
        }
    }

    /// The same body a quarter turn to the left: what was at the right is at the top.
    var turnedLeft: DeviceBody {
        func turn(_ r: CGRect) -> CGRect { CGRect(x: r.minY, y: screen.width - r.maxX, width: r.height, height: r.width) }
        func turn(_ c: Corners) -> Corners { Corners(topLeft: c.topRight, topRight: c.bottomRight, bottomRight: c.bottomLeft, bottomLeft: c.topLeft) }
        return DeviceBody(screen: CGSize(width: screen.height, height: screen.width), glass: turn(glass), front: turn(front), shell: turn(shell),
                       frontRect: turn(frontRect), shellRect: turn(shellRect), spine: spine.map { turn($0) }, buttons: buttons.map { turn($0) },
                       lens: lens.map { turn($0) }, island: island.map { turn($0) }, notch: notch.map { notch in
                           var t = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: screen.width)
                           return notch.copy(using: &t) ?? notch
                       }, home: home.map { turn($0) }, slot: slot.map { turn($0) }, eye: eye.map { turn($0) }, seams: seams.map { turn($0) })
    }

    /// All of it: the frame, and the spine beside it.
    var whole: CGRect { spine.map { shellRect.union($0) } ?? shellRect }

    // MARK: What is drawn, from the back

    struct Part {
        enum Kind { case spine, button, shell, front, seam, home, slot, eye }
        var kind: Kind
        var path: CGPath
        /// Its colour, and whether the light catches its edge.
        var colour: UInt32 {
            switch kind {
            case .spine: return 0x3A3E48
            case .button: return 0x5A5F6B
            case .shell: return 0x2A2E37
            case .front: return 0x000000
            case .seam: return 0x7A7F8B
            case .home: return 0x0C0D11
            case .slot: return 0x3A3F4A
            case .eye: return 0x1D2430
            }
        }
        var edged: Bool { kind == .spine || kind == .shell || kind == .home }
    }
    var parts: [Part] {
        (spine.map { [Part(kind: .spine, path: Self.path($0, Corners(topLeft: 5, topRight: 5, bottomRight: 5, bottomLeft: 5)))] } ?? [])
            + buttons.map { Part(kind: .button, path: Self.path($0, Corners(topLeft: 3, topRight: 3, bottomRight: 3, bottomLeft: 3))) }
            + [Part(kind: .shell, path: Self.path(shellRect, shell)), Part(kind: .front, path: Self.path(frontRect, front))]
            + seams.map { Part(kind: .seam, path: CGPath(rect: $0, transform: nil)) }
            + [(Part.Kind.home, home), (.slot, slot), (.eye, eye)].compactMap { kind, r in
                r.map { Part(kind: kind, path: CGPath(roundedRect: $0, cornerWidth: min($0.width, $0.height) / 2, cornerHeight: min($0.width, $0.height) / 2, transform: nil)) }
            }
    }
    /// The screen itself, all that shows on it cut to this.
    var glassPath: CGPath { Self.path(CGRect(origin: .zero, size: screen), glass) }

    /// `rect` with a radius for each corner, round the way iOS rounds a screen.
    static func path(_ rect: CGRect, _ c: Corners) -> CGPath {
        UnevenRoundedRectangle(topLeadingRadius: c.topLeft, bottomLeadingRadius: c.bottomLeft, bottomTrailingRadius: c.bottomRight, topTrailingRadius: c.topRight, style: .continuous)
            .path(in: rect).cgPath
    }
}

extension CGPath {
    /// Each point of it where `place` has it.
    func bent(_ place: (CGPoint) -> CGPoint) -> CGPath {
        let path = CGMutablePath()
        applyWithBlock { step in
            let p = step.pointee.points
            switch step.pointee.type {
            case .moveToPoint: path.move(to: place(p[0]))
            case .addLineToPoint: path.addLine(to: place(p[0]))
            case .addQuadCurveToPoint: path.addQuadCurve(to: place(p[1]), control: place(p[0]))
            case .addCurveToPoint: path.addCurve(to: place(p[2]), control1: place(p[0]), control2: place(p[1]))
            case .closeSubpath: path.closeSubpath()
            @unknown default: break
            }
        }
        return path
    }
}
