import Foundation
import CoreGraphics

/// The room the touch controller has in the place a stream screen gives it (docs/game-controller-plan.md §10): what its
/// controls keep clear of there and the margins its arrangement (TouchPadLayout) is tried with; and where, between them,
/// the line that says why no game has it yet goes (`note`). Pure; checked with Tests/checks/gamepad.
///
/// Everywhere but the iPhone Duo's cover: clear of the window's safe area wherever that reaches into the place, and of the
/// band at the left edge where full screen's swipe in begins, with TouchPadLayout's usual margins.
///
/// On the cover iOS's safe area is the camera's whole column (84 points, from top to bottom), but only the column's camera
/// end holds anything. Kept clear all the way down, it took 70 of the 438 points the rows above the controller span (Noah,
/// 2026-12-22, his Duo upright: "Doesn't use whole width"). So there the controller goes from edge to edge, by the rule
/// the rows and the picture follow (2026-12-20): below the camera (or above it, turned the other way) the column is room
/// like the rest; a place that has the camera in it keeps the whole column clear.
enum TouchPadRoom {
    /// Where the stream screens put it.
    enum Place: Equatable {
        /// Upright with the controls shown: the trackpad's place, whose sides already stand in from the screen's.
        case trackpad
        /// Sideways with the controls shown: over the picture.
        case pane
        /// The controls hidden.
        case fullScreen
    }

    struct Room: Equatable {
        var insets: TouchPadLayout.Insets
        var margins: [TouchPadLayout.Margin]
        /// On the cover, edge to edge.
        var wide: Bool
    }

    /// From the cover's side edges to the controller, the controls shown: the rows' own inset (PhonePortraitLayout.side).
    static let coverSide: CGFloat = 14
    /// From the edges of a place that does not stand in by itself (the picture's), at the least.
    static let coverInside: CGFloat = 8
    /// Under such a place's top.
    static let coverTop: CGFloat = 12
    /// On the cover the insets are the whole margin.
    static let coverMargins = [TouchPadLayout.Margin(edge: 0, gap: TouchPadLayout.gap), TouchPadLayout.Margin(edge: 0, gap: TouchPadLayout.tightGap)]

    /// The room in a place of `area`, everything in the place's own space: `screen`, the window; `safe`, how far its safe
    /// area reaches into the place on each side; `swipe`, how far from the screen's left edge full screen's swipe in
    /// begins (EdgeSwipe.reach), and `swipeOnCover` how far it begins for a touch on a control (EdgeSwipe.band);
    /// `camera`, on the closed cover, what is kept of the camera there (CameraCorner.kept); nil everywhere else and where
    /// iOS says nothing of it.
    static func room(area: CGSize, screen: CGRect, safe: TouchPadLayout.Insets, swipe: CGFloat, swipeOnCover: CGFloat, place: Place,
                     camera: [CGRect]?) -> Room {
        guard let camera, !camera.isEmpty, safe.left > 0 || safe.right > 0,
              !camera.contains(where: { overlaps($0, CGRect(origin: .zero, size: area)) }) else {
            var insets = safe
            insets.left = max(insets.left, swipe + screen.minX - TouchPadLayout.tightMargin)
            return Room(insets: insets, margins: TouchPadLayout.usualMargins, wide: false)
        }
        let edge = place == .fullScreen ? max(coverSide, swipeOnCover) : coverSide
        let inside = place == .trackpad ? 0 : coverInside
        // The same at both sides, so the two hands' controls mirror each other about the place's middle.
        let side = max(inside, edge + screen.minX, edge - (screen.maxX - area.width))
        return Room(insets: TouchPadLayout.Insets(top: safe.top + (place == .trackpad ? 0 : coverTop), left: side,
                                                  bottom: safe.bottom, right: side),
                    margins: coverMargins, wide: true)
    }

    /// Whether two rectangles share more than a sliver (half a point: a place that starts right under the camera's is
    /// clear of it).
    static func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let c = a.intersection(b)
        return !c.isNull && c.width > 0.5 && c.height > 0.5
    }

    // MARK: Why no game has it yet

    /// The least room the line needs, and the most it takes across.
    static let noteLeast = CGSize(width: 96, height: 44)
    static let noteMost: CGFloat = 280

    /// Where the line that says why no game has the controller goes among `controls` (GamepadPolicy.waiting): in the middle
    /// between the D-pad and the face buttons, under View and Menu and over the sticks (left of `fold` where there is one);
    /// or, where View and Menu are there, between the shoulders at the top. Clear of every control by
    /// TouchPadLayout.tightGap. Nil where neither holds it: then Settings alone says it.
    static func note(controls: [TouchPadLayout.Control], fold: CGRect? = nil) -> CGRect? {
        func frame(_ k: TouchPadLayout.Kind) -> CGRect? { controls.first { $0.kind == k }?.frame }
        guard let dpad = frame(.dpad), let west = frame(.button(.west)), let stick = frame(.stick(right: false)),
              let view = frame(.button(.view)), let menu = frame(.button(.menu)),
              let lb = frame(.button(.leftShoulder)), let rb = frame(.button(.rightShoulder)) else { return nil }
        let left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat
        if view.maxY < dpad.minY {
            (left, right) = (dpad.maxX, fold?.minX ?? west.minX)
            (top, bottom) = (max(view.maxY, lb.maxY), stick.minY)
        } else {
            (left, right) = (lb.maxX, rb.minX)
            (top, bottom) = (lb.minY - TouchPadLayout.tightGap, min(dpad.minY, view.minY))
        }
        let gap = TouchPadLayout.tightGap
        // About the middle of View and Menu, as far as the nearer side lets it; beside a fold, about its own room's.
        let middle = fold == nil ? (view.midX + menu.midX) / 2 : (left + right) / 2
        let width = min(2 * min(middle - left - gap, right - gap - middle), noteMost)
        let height = bottom - top - 2 * gap
        guard width >= noteLeast.width, height >= noteLeast.height else { return nil }
        return CGRect(x: middle - width / 2, y: top + gap, width: width, height: height)
    }
}
