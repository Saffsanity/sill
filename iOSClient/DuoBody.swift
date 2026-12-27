import SwiftUI

/// The iPhone Duo's body as every picture of Sill's draws it (Noah, 2026-12-27: "The duo has one edge that's squared and one edge
/// that's rounded … Make sure that the mock device that you're making looks as similar to the duo as possible, including the front
/// screen."): closed, the side with the hinge is straight with square corners and the hinge's spine shows along it, the side that
/// opens is round; open, all four corners are round and the hinge shows as a line in the frame's two edges.
///
/// Drawn from measures alone: the sizes and corner radii the iPhone Duo of Xcode 27.1's Simulator gives its two screens, how wide
/// the frame round them is there, where its buttons are, and the camera where iOS reports it (docs/iphone-duo-plan.md). All in the
/// screen's own points, its top-left corner (0, 0). A shape and its numbers only; SetupArt and SetupCameraPicture draw it, folded
/// as SetupDevice.Face has it.
struct DuoBody: Equatable {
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
    /// The cover's camera; nil on the inner screen, whose camera is under it.
    var lens: CGRect?
    /// The hinge's line across the open one's frame.
    var seams: [CGRect] = []

    /// How wide the frame's metal is.
    static let metal: CGFloat = 5

    /// Closed: the cover, 466 by 678 upright, a quarter turn to the left for each side the hinge goes on.
    static func closed(hinge: Side) -> DuoBody {
        let screen = CGSize(width: 466, height: 678), shell = CGRect(x: -14, y: -14, width: 492, height: 706)
        let body = DuoBody(screen: screen, glass: Corners(topLeft: 8, topRight: 59, bottomRight: 59, bottomLeft: 8),
                           front: Corners(topLeft: 15, topRight: 68, bottomRight: 68, bottomLeft: 15),
                           shell: Corners(topLeft: 2, topRight: 73, bottomRight: 73, bottomLeft: 2),
                           frontRect: shell.insetBy(dx: metal, dy: metal), shellRect: shell,
                           spine: CGRect(x: -25, y: -9, width: 11, height: 696),
                           buttons: [CGRect(x: 290, y: -17, width: 63, height: 6), CGRect(x: 210, y: -17, width: 63, height: 6), CGRect(x: 475, y: 188, width: 6, height: 107)],
                           lens: CGRect(x: 399.7, y: 29.3, width: 37, height: 37))
        return (0..<Side.allCases.firstIndex(of: hinge)!).reduce(body) { turned, _ in turned.turnedLeft }
    }

    /// Open: the inner screen, 669 by 951 upright, or turned to the right on its side.
    static func open(sideways: Bool) -> DuoBody {
        func all(_ r: CGFloat) -> Corners { Corners(topLeft: r, topRight: r, bottomRight: r, bottomLeft: r) }
        let screen = CGSize(width: 669, height: 951), shell = CGRect(origin: .zero, size: screen).insetBy(dx: -16, dy: -16)
        let body = DuoBody(screen: screen, glass: all(55), front: all(64), shell: all(69), frontRect: shell.insetBy(dx: metal, dy: metal), shellRect: shell,
                           spine: nil, buttons: [CGRect(x: -19, y: 97, width: 6, height: 63), CGRect(x: -19, y: 171, width: 6, height: 63), CGRect(x: 179, y: -19, width: 107, height: 6)],
                           seams: [CGRect(x: -16, y: 474, width: 16, height: 3), CGRect(x: 669, y: 474, width: 16, height: 3)])
        return sideways ? body.turnedLeft.turnedLeft.turnedLeft : body
    }

    /// The same body a quarter turn to the left: what was at the right is at the top.
    var turnedLeft: DuoBody {
        func turn(_ r: CGRect) -> CGRect { CGRect(x: r.minY, y: screen.width - r.maxX, width: r.height, height: r.width) }
        func turn(_ c: Corners) -> Corners { Corners(topLeft: c.topRight, topRight: c.bottomRight, bottomRight: c.bottomLeft, bottomLeft: c.topLeft) }
        return DuoBody(screen: CGSize(width: screen.height, height: screen.width), glass: turn(glass), front: turn(front), shell: turn(shell),
                       frontRect: turn(frontRect), shellRect: turn(shellRect), spine: spine.map { turn($0) }, buttons: buttons.map { turn($0) },
                       lens: lens.map { turn($0) }, seams: seams.map { turn($0) })
    }

    /// All of it: the frame, and the spine beside it.
    var whole: CGRect { spine.map { shellRect.union($0) } ?? shellRect }

    // MARK: What is drawn, from the back

    struct Part {
        enum Kind { case spine, button, shell, front, seam }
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
            }
        }
        var edged: Bool { kind == .spine || kind == .shell }
    }
    var parts: [Part] {
        (spine.map { [Part(kind: .spine, path: Self.path($0, Corners(topLeft: 5, topRight: 5, bottomRight: 5, bottomLeft: 5)))] } ?? [])
            + buttons.map { Part(kind: .button, path: Self.path($0, Corners(topLeft: 3, topRight: 3, bottomRight: 3, bottomLeft: 3))) }
            + [Part(kind: .shell, path: Self.path(shellRect, shell)), Part(kind: .front, path: Self.path(frontRect, front))]
            + seams.map { Part(kind: .seam, path: CGPath(rect: $0, transform: nil)) }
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
