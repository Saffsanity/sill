import Foundation
import CoreGraphics

/// Where the touch controller stands on a stream screen (docs/game-controller-plan.md §10), what its controls keep clear of
/// there and the margins its arrangement (TouchPadLayout) is tried with (`standing`); whether the picture takes touches while
/// it is on (`pictureTakesTouches`); and where, between them, the line that
/// says why no game has it yet goes (`note`). Pure; checked with Tests/checks/gamepad.
///
/// **Full Screen moves none of it** (Noah, 2026-12-22: "I wouldn't move the buttons up when you fullscreen, otherwise muscle
/// memory is lost when everything shifts. Use the same locations as when not in full screen"). The place is the one the
/// layout with Sill's controls SHOWN gives it, on every screen and in every pose: on its side the picture's pane under the
/// bar, upright the trackpad's place. Whether they are shown now only says in which space the stream screen measures
/// (`Screen.shown`, `Screen.window`), and nothing after that asks. So the hinge counts as read too: in Full Screen the
/// Duo's layouts take it as open flat (DuoPosture.forLayout), the controller does not.
///
/// What its controls keep clear of, everywhere but the iPhone Duo's cover: the window's safe area wherever that reaches into
/// the place, with TouchPadLayout's usual margins.
///
/// On the cover iOS's safe area is the camera's whole column (84 points, from top to bottom), but only the column's camera
/// end holds anything. Kept clear all the way down, it took 70 of the 438 points the rows above the controller span (Noah,
/// 2026-12-22, his Duo upright and on its side: "doesn't use whole width in portrait or landscape"). So there the
/// controller goes from edge to edge, by the rule the rows and the picture follow (2026-12-20): below the camera the column
/// is room like the rest; a place that has the camera in it keeps the whole column clear.
enum TouchPadRoom {
    /// The stream screen as its reader measures it, everything in the reader's own space.
    struct Screen: Equatable {
        /// The reader's size: with the controls hidden (`hidden`, Full Screen) the whole window; shown, the window less its
        /// safe area but for the foot.
        var size: CGSize
        var hidden: Bool
        /// The window's safe area with the controls shown (on an iPad with the status bar, which Full Screen hides).
        var safe: TouchPadLayout.Insets
        /// The hinge and the fold as read (DuoPosture.read), never as Full Screen's layouts take them.
        var posture = DuoPosture.unknown
        /// What is kept of the closed cover's camera (CameraCorner.kept); nil off the cover and where iOS says nothing of it.
        var camera: [CGRect]?

        /// Where the layouts lie with the controls shown: inside the safe area, down to the window's foot.
        var shown: CGRect {
            guard hidden else { return CGRect(origin: .zero, size: size) }
            return CGRect(x: safe.left, y: safe.top, width: max(0, size.width - safe.left - safe.right), height: max(0, size.height - safe.top))
        }
        var window: CGRect {
            guard !hidden else { return CGRect(origin: .zero, size: size) }
            return CGRect(x: -safe.left, y: -safe.top, width: size.width + safe.left + safe.right, height: size.height + safe.top)
        }
    }

    /// The stream screen's layout with its controls shown.
    enum Layout: Equatable {
        /// On its side: the picture under a bar `bar` tall.
        case side(bar: CGFloat)
        /// Upright in halves (an iPad, the Duo open): the picture, then the controls, `controls` tall in all but for the
        /// trackpad (PortraitMetrics.controlsHeight), `side` in from the screen's sides and `foot` over its foot. `aspect`:
        /// the picture's shape, which says where they begin on the Duo open flat (DuoPosture.portraitSplit). In a small
        /// window of an iPad's the picture gives way to the controller (TouchPadRoom.halves).
        case halves(controls: CGFloat, side: CGFloat, foot: CGFloat, aspect: CGFloat)
        /// A phone upright (an iPhone, the Duo's cover). `keyboard`: Larger Picture's (PhonePortraitLayout.keyboard);
        /// `keyRowShown`: TouchPadLayout.Placement.phoneKeyRowShown.
        case phone(keyboard: CGFloat?, keyRowShown: Bool)
    }

    struct Standing: Equatable {
        /// The controller's place, in the reader's space.
        var rect: CGRect
        /// The picture's place there: its pane as the layout has it (a phone's whole room for it), and in Full Screen the
        /// whole window, wherever in it the picture lies.
        var picture: CGRect
        /// What its controls keep clear of in it, the margins they are tried with and the Duo's fold, in the place's own space.
        var insets: TouchPadLayout.Insets
        var margins = TouchPadLayout.usualMargins
        var fold: CGRect?
        var style: TouchPadLayout.Style
        /// On the cover, edge to edge.
        var wide = false
        /// What a finger's travel on the controller's trackpad is measured against (TrackpadSurface's `horizontalSpan` and
        /// `verticalSpan`): what it is on the trackpad this place has without the controller, so the pointer moves as it does
        /// there. Upright that is the trackpad under the picture, on its side the whole picture (Trackpad mode's).
        var travel = CGSize.zero
        /// The trackpad in its middle is on (GamepadPolicy.touchTrackpadKey).
        var trackpad = true
        /// The controls there, in the place's own space.
        var controls: [TouchPadLayout.Control] {
            TouchPadLayout.controls(size: rect.size, insets: insets, fold: fold, margins: margins, style: style, trackpad: trackpad)
        }
    }

    /// The picture's pane on its side stands in from the bar and the screen's edges by this (StreamScreen's `landscape`).
    static let paneInset: CGFloat = 8
    /// From the cover's side edges to the controller: the rows' own inset (PhonePortraitLayout.side).
    static let coverSide: CGFloat = 14
    /// On the cover the insets are the whole margin.
    static let coverMargins = [TouchPadLayout.Margin(edge: 0, gap: TouchPadLayout.gap), TouchPadLayout.Margin(edge: 0, gap: TouchPadLayout.tightGap)]

    /// Where the controller stands on `screen` in `layout`, on its side arranged as `side`. `video`: the picture's size, for
    /// `travel` alone.
    static func standing(_ screen: Screen, _ layout: Layout, side: TouchPadLayout.Side = .row, video: CGSize = .zero) -> Standing {
        let shown = screen.shown
        // From here on in the layouts' own space, as they lay themselves out with the controls shown.
        func inShown(_ r: CGRect) -> CGRect { r.offsetBy(dx: -shown.minX, dy: -shown.minY) }
        let posture = DuoPosture(hinge: screen.posture.hinge, fold: screen.posture.fold.map(inShown))
        let camera = screen.camera?.map(inShown)
        let pose = posture.pose(shown.size), folded = posture.info(in: shown.size)
        let place: CGRect, pane: CGRect, down: CGFloat
        var style = TouchPadLayout.Style.upright, fold: CGRect?
        switch layout {
        case .side(let bar):
            style = .side(side)
            fold = folded.verticalBand
            let under = CGRect(x: 0, y: bar, width: shown.width, height: max(0, shown.height - bar))
            // The Duo's cover: on into the camera's column where the picture's pane does (CoverSide), edge to edge.
            let column = CoverSide.place(pose, leadingInset: screen.safe.left, trailingInset: screen.safe.right).map { at in
                CoverSide.reading(CGRect(x: at.edge == .leading ? -at.width : shown.width, y: 0, width: at.width, height: shown.height),
                                  edge: at.edge, occlusions: camera)
            }
            if let column, column.edgeToEdge(barBottom: bar) {
                place = CGRect(x: column.edge == .leading ? -column.width : 0, y: under.minY, width: under.width + column.width, height: under.height)
            } else {
                place = CGRect(x: paneInset, y: under.minY + paneInset, width: max(0, under.width - 2 * paneInset),
                               height: max(0, under.height - 2 * paneInset))
            }
            pane = place
            down = place.height
        case .halves(let controls, let side, let foot, let aspect):
            let split = halves(DuoPosture.portraitSplit(shown.size, folded, aspect: aspect, controls: controls), size: shown.size, fold: folded,
                               controls: controls, side: side), from = split.controls
            place = CGRect(x: side, y: from + controls - foot, width: max(0, shown.width - 2 * side), height: max(0, shown.height - from - controls))
            pane = CGRect(x: 0, y: 0, width: shown.width, height: split.picture).insetBy(dx: DuoPosture.paneInset, dy: DuoPosture.paneInset)
            down = PhonePortraitLayout.tallPictureSpan(padWidth: place.width, video: video)
                ?? DuoPane.padSpan(pad: place.size, video: video, fold: folded) ?? place.height
        case .phone(let keyboard, let keyRowShown):
            // The Duo's cover: the rows run on over the camera's column below it (PhonePortraitLayout.Column).
            let width = DuoPosture.coverColumn(pose, trailingInset: screen.safe.right)
            let column = width > 0 ? PhonePortraitLayout.Column.reading(CGRect(x: shown.width, y: 0, width: width, height: shown.height), occlusions: camera) : nil
            let rows = PhonePortraitLayout(size: CGSize(width: shown.width + width, height: shown.height), keyboard: keyboard, column: column)
            place = TouchPadLayout.Placement.phoneArea(trackpad: rows.trackpad, keys: rows.keys, keyRowShown: keyRowShown)
            pane = rows.picture
            down = rows.trackpadSpan(video: video)
        }
        // How far the window's safe area reaches into the place on each side.
        let window = inShown(screen.window), safe = screen.safe
        var insets = TouchPadLayout.Insets(top: max(0, window.minY + safe.top - place.minY), left: max(0, window.minX + safe.left - place.minX),
                                           bottom: max(0, place.maxY - window.maxY + safe.bottom), right: max(0, place.maxX - window.maxX + safe.right))
        var out = Standing(rect: place.offsetBy(dx: shown.minX, dy: shown.minY),
                           picture: screen.hidden ? screen.window : pane, insets: insets,     // shown, the reader's space is the layouts' own
                           fold: fold.map { $0.offsetBy(dx: -place.minX, dy: -place.minY) }, style: style,
                           travel: CGSize(width: place.width, height: down))
        if let camera, !camera.isEmpty, insets.left > 0 || insets.right > 0, !camera.contains(where: { overlaps($0, place) }) {
            // The same at both sides, so the two hands' controls mirror each other about the screen's middle.
            let edge = max(0, coverSide - (place.minX - window.minX), coverSide - (window.maxX - place.maxX))
            insets.left = edge
            insets.right = edge
            (out.insets, out.margins, out.wide) = (insets, coverMargins, true)
        } else if style == .upright {
            // Two points further in at the left, as Noah has it upright (2026-12-22: "looks good!"): until a finger on a
            // control was always the control's (EdgeSwipe.band), the controls kept clear of Full Screen's swipe in there.
            out.insets.left = max(insets.left, CGFloat(EdgeSwipe.band) - (place.minX - window.minX) - TouchPadLayout.tightMargin)
        }
        return out
    }

    // MARK: An iPad's small window

    /// The least height the controller gets under the key row in an iPad's window, for a place this wide: what every control
    /// needs at its least size, over the home indicator. A narrow place needs more, since there the sticks go under the D-pad
    /// and the face buttons, as on an iPhone upright.
    static let wideRoom: CGFloat = 224, wideFrom: CGFloat = 420
    static let narrowRoom: CGFloat = 290, narrowTo: CGFloat = 350
    static func leastRoom(width: CGFloat) -> CGFloat {
        let t = min(1, max(0, (width - narrowTo) / (wideFrom - narrowTo)))
        return (narrowRoom + (wideRoom - narrowRoom) * t).rounded(.up)
    }
    /// The picture's pane never gives more than leaves it this.
    static let leastPicture: CGFloat = 100

    /// The upright halves' split while Touch Controller is on (its switch, so nothing moves as Settings or Apps opens over
    /// the stream): `natural` (DuoPosture.portraitSplit), but in an iPad's window too short for the controller under half of
    /// it (`leastRoom`) the picture gives the controller the rest, as an iPhone's does, whose picture is never half its
    /// screen. In a larger window, and on the Duo, whose hinge says where the halves split (`fold` known), `natural`.
    static func halves(_ natural: DuoPosture.PortraitSplit, size: CGSize, fold: FoldInfo, controls: CGFloat, side: CGFloat) -> DuoPosture.PortraitSplit {
        guard case .inferred = fold else { return natural }
        let left = (size.height - controls - leastRoom(width: size.width - 2 * side)).rounded(.down)
        let picture = min(natural.picture, max(leastPicture, left))
        return DuoPosture.PortraitSplit(picture: picture, controls: picture)
    }

    /// Whether two rectangles share more than a sliver (half a point: a place that starts right under the camera's is
    /// clear of it).
    static func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let c = a.intersection(b)
        return !c.isNull && c.width > 0.5 && c.height > 0.5
    }

    // MARK: The picture's touches

    /// Whether the picture takes touches (a tap, a drag, a pinch, a scroll, a long press, a Pencil, the Touch Mode's own
    /// gestures), as it does without the controller: with no controller on screen (nil), and beside one that lies nowhere
    /// over it (Noah, 2026-12-25: "when the Device is in portrait and the controls don't overlap at all with the screen, I
    /// think the picture could be touchable same as when the controller is not active"): upright, on every device. On its
    /// side the controller lies over the picture, and in Full Screen the picture has the whole window: it takes none there.
    /// No switch (Noah, the same day: "The picture is very far away from the controller").
    ///
    /// A touch is whose it began as until it lifts, both ways (UIKit): one that began on the picture and slides onto a
    /// control presses nothing, one that began on a control never reaches the picture. The picture's zoom grows inside its
    /// pane and is cut off there, so it never reaches the controller. The bar, Settings, Full Screen's swipe in and the
    /// shake are not the picture's and work either way.
    static func pictureTakesTouches(_ standing: Standing?) -> Bool {
        guard let standing else { return true }
        return !overlaps(standing.rect, standing.picture)
    }

    /// Whether the controller lies over the picture, so its trackpad hides until it is touched (TouchPadTrackpad.Pane): exactly
    /// where the picture takes no touches.
    static func overPicture(_ standing: Standing) -> Bool { !pictureTakesTouches(standing) }

    // MARK: Why no game has it yet

    /// The least room the line needs, and the most it takes across.
    static let noteLeast = CGSize(width: 80, height: 44)
    /// Narrower than this it wraps to so many lines that it needs as much height too (an iPhone upright).
    static let noteNarrow: CGFloat = 96
    static let noteMost: CGFloat = 280
    /// The least of the trackpad's inside that holds it.
    static let notePad = CGSize(width: 110, height: 60)

    /// Where the line that says why no game has the controller goes among `controls` (GamepadPolicy.waiting): between the
    /// two hands' controls, over the sticks: upright under View and Menu; on its side from the triggers' row down. Left of
    /// `fold` where there is one. Clear of every control by TouchPadLayout.tightGap. Nil where it has no room: then Settings alone says it.
    /// With the trackpad there (`pad`), inside that or nowhere, so no plate lies across its outline.
    static func note(controls: [TouchPadLayout.Control], pad: TouchPadTrackpad.Shape? = nil, fold: CGRect? = nil,
                     style: TouchPadLayout.Style = .upright) -> CGRect? {
        if let pad {
            var room = pad.inside
            if let fold { room.size.width = min(room.width, fold.minX - TouchPadLayout.tightGap - room.minX) }
            return room.width >= notePad.width && room.height >= notePad.height ? room : nil
        }
        func frame(_ k: TouchPadLayout.Kind) -> CGRect? { controls.first { $0.kind == k }?.frame }
        guard let dpad = frame(.dpad), let west = frame(.button(.west)), let stick = frame(.stick(right: false)),
              let view = frame(.button(.view)), let menu = frame(.button(.menu)), let lt = frame(.trigger(right: false)),
              let lb = frame(.button(.leftShoulder)), let rb = frame(.button(.rightShoulder)) else { return nil }
        let left: CGFloat, right: CGFloat, top: CGFloat
        var bottom: CGFloat
        if style != .upright {
            // View and Menu end the triggers' row, or are down between the sticks.
            let inRow = view.maxY < stick.minY
            (left, right) = (inRow ? max(view.maxX, dpad.maxX) : max(lb.maxX, dpad.maxX), fold?.minX ?? (inRow ? min(menu.minX, west.minX) : min(rb.minX, west.minX)))
            (top, bottom) = (lt.minY - TouchPadLayout.tightGap, min(stick.minY, inRow ? .infinity : view.minY))
        } else if view.maxY < dpad.minY {
            (left, right) = (dpad.maxX, fold?.minX ?? west.minX)
            (top, bottom) = (max(view.maxY, lb.maxY), stick.minY)
        } else {
            return nil      // View and Menu between the D-pad and the face buttons: no room at the shoulders either
        }
        // Over L3 and R3 too, where those are over their sticks toward the middle.
        for c in controls where c.kind == .button(.leftStick) || c.kind == .button(.rightStick) {
            if c.frame.maxX > left, c.frame.minX < right { bottom = min(bottom, c.frame.minY) }
        }
        let gap = TouchPadLayout.tightGap
        // About the middle of View and Menu, as far as the nearer side lets it; beside a fold, and where that is too narrow
        // (an iPhone upright: the face buttons reach further in than the D-pad), about its own room's.
        var middle = fold == nil ? (view.midX + menu.midX) / 2 : (left + right) / 2
        func across() -> CGFloat { min(2 * min(middle - left - gap, right - gap - middle), noteMost) }
        if across() < noteLeast.width { middle = (left + right) / 2 }
        let width = across()
        let height = bottom - top - 2 * gap
        guard width >= noteLeast.width, height >= (width < noteNarrow ? noteNarrow : noteLeast.height) else { return nil }
        return CGRect(x: middle - width / 2, y: top + gap, width: width, height: height)
    }
}
