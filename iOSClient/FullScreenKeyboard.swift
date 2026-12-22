import CoreGraphics
import Foundation

/// The device's keyboard in Full Screen, without the controls coming back (issue #528; Noah, 2026-12-21, of the mockups: "C
/// would be my choice", a swipe in from the right edge, the mirror of the swipe from the left edge that brings the controls
/// back). The same swipe puts it away again, as does the lit key at the end of the one row of keys that stands over it.
///
/// - **The swipe.** One finger, alone, that lands at the very edge (`band`) and sets off to the left, no steeper than 45°:
///   EdgeSwipe's rule and numbers, mirrored (RevealEdgePan at the right edge). Everything else goes on to the Mac whole, so a
///   scroll bar at the Mac's right edge, which a finger drags up or down, and a tap there stay the Mac's: of the picture only
///   a stroke to the left that starts within `band` of the edge is lost. The corners stay iOS's (`corner`): Control Center
///   from the top one, the Home bar and an iPad's Quick Note from the bottom one.
/// - **The picture** (`Layout`). Upright it moves up, just far enough, and stays whole; one too tall for the room over the row
///   is made to fit it. On its side it stays where it is and the keyboard covers its lower part, as it does with the controls
///   showing. The Mac is told nothing of it: no window and no Virtual Desktop is resized for a keyboard (StreamScreen).
/// - **The row.** Esc, tab and the modifiers, the arrows where they fit, and the Keyboard key, lit, over the keyboard's glass.
///
/// Pure (Foundation and CoreGraphics only), checked with swiftc in Tests/checks/full-screen-keyboard. The glue is FullScreen.swift
/// (the recognizer on the window) and StreamScreen; the row's view is PortraitStreamScreen.swift's.
enum FullScreenKeyboard {
    /// Swipe to Show Keyboard (Settings › Picture and Display, with Full Screen's), a Bool on this device, on unless turned
    /// off, never sent. Off, nothing listens at the right edge.
    static let switchKey = "Sill.fullScreenKeyboard"
    static let defaultOn = true

    // MARK: The swipe

    /// How far in from the right edge the finger may land. Narrower than the left edge's 24 pt, since the Mac's scroll bars are
    /// here: Noah's swipes in were first seen 0 to 9 pt from the edge upright (docs/full-screen-plan.md, "The numbers"), up to
    /// 21 at speed on an iPad's side, where the few that land past this want a second try.
    static let band: Double = 16

    /// The band in a window whose right edge has `free` points with no picture in them (an iPhone on its side keeps the
    /// housing's side clear): nothing of the Mac's is there, and a thumb over the bezel is first seen anywhere in it.
    static func reach(free: Double) -> Double { max(band, free) }

    /// The corners left to iOS, from the window's top and bottom edges.
    static let corner: Double = 44

    /// Whether a finger that lands `y` down a window `height` tall may be the swipe: clear of the corners, and over the key row
    /// while one stands there (`rowTop`), which slides under a finger itself.
    static func takes(y: Double, height: Double, rowTop: Double?) -> Bool {
        y >= corner && y <= min(height - corner, rowTop ?? .infinity)
    }

    /// The keyboard comes (or goes) once the finger has come this far in, still on the glass...
    static let pull: Double = 40
    /// ...or at the lift of a flick: this fast, once it has moved this far.
    static let flickSpeed: Double = 300
    static let flickTravel: Double = 12

    /// Whether the swipe does its work now: `travel` and `speed` to the left, from where the pan began (RevealEdgePan).
    static func fires(travel: Double, speed: Double, lifted: Bool) -> Bool {
        travel >= pull || (lifted && speed >= flickSpeed && travel >= flickTravel)
    }

    // MARK: Where everything goes while the keyboard is up

    /// The key row's caps.
    static let capHeight: CGFloat = 44
    /// Between the caps, and the black kept under the row, over the keyboard's glass: upright as on a phone (PhonePortraitLayout),
    /// on its side, where every point counts, less.
    static func gap(upright: Bool) -> CGFloat { upright ? 8 : 6 }
    static func clearance(upright: Bool) -> CGFloat { upright ? 10 : 4 }
    /// The row's margin from the screen's sides, and the black over it.
    static let side: CGFloat = 14
    static let above: CGFloat = 6
    /// From the picture to the row, upright.
    static let underPicture: CGFloat = 16
    /// A cap is never narrower than this where the arrows join the row.
    static let leastCap: CGFloat = 44

    /// What the screen is, in its own space.
    struct Screen: Equatable {
        var size: CGSize
        /// The safe area's sides (an iPhone's housing on its side).
        var left: CGFloat = 0
        var right: CGFloat = 0
        /// The Duo's cover: the camera's hole and the 8 pt round it (CameraCorner.FullScreenRooms.hole), which the row may
        /// pass under or over; nil elsewhere, where the sides are kept clear all the way down.
        var hole: CGRect? = nil
        /// The keyboard's glass: where it begins; nil for one that does not stand at the foot of the screen (an iPad's, afloat).
        var glass: CGFloat? = nil
        /// The bottom margin of a row with no keyboard under it: the home indicator's.
        var bottom: CGFloat = 0
        /// The Duo's fold across the screen while iOS's keyboard is its laptop page; nil otherwise.
        var fold: CGRect? = nil

        var upright: Bool { size.height > size.width }
    }

    struct Layout: Equatable {
        /// The key row, its Keyboard key at the trailing end.
        let row: CGRect
        /// The Keyboard key, and the rest of the row before it.
        let key: CGRect
        let caps: CGRect
        /// Whether the arrows stand in the row (esc to shift alone where they would be under `leastCap`).
        let arrows: Bool
        /// The black the row stands on, down to the screen's foot: nothing of the picture shows through it or takes a touch.
        let ground: CGRect
        /// Where the picture goes instead, or nil where it stays.
        let picture: CGRect?

        /// `rooms`: where the picture may be in Full Screen (one, or the Duo's cover's two, clear of its camera); `video`: its
        /// shape (16:10 before there is one); `shown`: where it is without the keyboard.
        init(_ screen: Screen, rooms: [CGRect], video: CGSize, shown: CGRect) {
            let upright = screen.upright, gap = FullScreenKeyboard.gap(upright: upright)
            var bottom = (screen.glass.map { min($0, screen.size.height) } ?? screen.size.height - screen.bottom) - FullScreenKeyboard.clearance(upright: upright)
            // Never on the crease: a keyboard that leaves the row no room under the fold (emoji, Pinyin) has it over the fold.
            if let fold = screen.fold, bottom - FullScreenKeyboard.capHeight < fold.maxY, bottom > fold.minY {
                bottom = fold.minY - FullScreenKeyboard.clearance(upright: false)
            }
            bottom = bottom.rounded(.down)
            let top = bottom - FullScreenKeyboard.capHeight
            // The sides: the safe area's, but on the Duo's cover the screen's own where the row clears the hole.
            let clear = screen.hole.map { $0.maxY <= top || $0.minY >= bottom } ?? false
            let left = clear ? FullScreenKeyboard.side : max(FullScreenKeyboard.side, screen.left)
            let right = clear ? FullScreenKeyboard.side : max(FullScreenKeyboard.side, screen.right)
            let whole = CGRect(x: left, y: top, width: max(0, screen.size.width - left - right), height: FullScreenKeyboard.capHeight)
            func cap(_ count: CGFloat) -> CGFloat { max(0, (whole.width - (count - 1) * gap) / count) }
            let withArrows = cap(11) >= FullScreenKeyboard.leastCap
            let one = cap(withArrows ? 11 : 7)
            row = whole
            arrows = withArrows
            key = CGRect(x: whole.maxX - one, y: top, width: one, height: whole.height)
            caps = CGRect(x: whole.minX, y: top, width: max(0, whole.width - one - gap), height: whole.height)
            let groundTop = top - FullScreenKeyboard.above
            ground = CGRect(x: 0, y: groundTop, width: screen.size.width, height: max(0, screen.size.height - groundTop))
            picture = upright ? Self.lifted(rooms, video: video, shown: shown, foot: top - FullScreenKeyboard.underPicture) : nil
        }

        /// The picture over `foot`: where it is, if that is over it already (nil); else as large as it was, moved up just far
        /// enough, and where that does not fit, the largest of its shape in what `rooms` have over it, whichever gives the larger.
        private static func lifted(_ rooms: [CGRect], video: CGSize, shown: CGRect, foot: CGFloat) -> CGRect? {
            guard shown.maxY > foot + 0.5 else { return nil }
            let shape = video.width > 0 && video.height > 0 ? video : CGSize(width: 16, height: 10)
            var best: CGRect?
            for room in rooms {
                let space = min(room.maxY, foot) - room.minY
                guard room.width > 0, space > 0 else { continue }
                let over = CGRect(x: room.minX, y: room.minY, width: room.width, height: space)
                let s = min(over.width / shape.width, over.height / shape.height, shown.width > 0 ? shown.width / shape.width : .infinity)
                let size = CGSize(width: shape.width * s, height: shape.height * s)
                guard size.width * size.height > (best.map { $0.width * $0.height } ?? 0) + 0.01 else { continue }
                // As near as may be to where it was: under itself across, and no higher than it has to go.
                let x = min(max(shown.midX - size.width / 2, over.minX), over.maxX - size.width)
                let y = max(over.minY, min(shown.minY, over.maxY - size.height).rounded(.down))
                best = CGRect(x: abs(x - shown.minX) < 0.5 ? shown.minX : x, y: y, width: size.width, height: size.height)
            }
            return best
        }
    }

    // MARK: The words

    enum Copy {
        /// Settings › Picture and Display.
        static let title = "Swipe to Show Keyboard"
        static let footnote = "In Full Screen, swipe in from the right edge to bring up the keyboard. The same swipe puts it away."
        /// The card by the right edge, the first few times the controls hide.
        static let hintTitle = "Need the keyboard?"
        static let hintLine = "Swipe in from the right edge."
        /// The row's lit key, and the hidden picture's action for VoiceOver, Switch Control and Voice Control.
        static let show = "Show the Keyboard"
        static let hide = "Hide the Keyboard"
        static func action(shown: Bool) -> String { shown ? hide : show }
    }

    /// The card shows the first few times on this device after this came (FullScreenPolicy.showsHint's count, its own here).
    static let hintsKey = "Sill.fullScreenKeyboardHints"
    /// How long the two cards stay when both are due: the first alone has 2.5 s (FullScreenPolicy.hintSeconds).
    static let bothHintsSeconds: Double = 4
}
