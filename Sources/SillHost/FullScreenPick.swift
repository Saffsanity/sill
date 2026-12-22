import CoreGraphics
import Foundation

/// A window in the Mac's own full screen, picked on a device (issues #422, #456, #457): what Sill does with it, in one
/// place, because it is on trial.
///
/// Noah, 2026-12-21, on the three ways put to him: "Let's do A I will test it and see if I like it". A: it is streamed as
/// it is, where it is. Sill never takes it out of full screen and never moves it; the Mac's screen goes to that app; the
/// picture has the shape of the Mac's screen, so a device shows bars around it. (B took it out of full screen and fitted
/// it as any window; C had it in full screen on Sill's own display.) `way` is the whole decision: another answer changes
/// it, and nothing before it.
///
/// Not one Sill put on its own display and that went into full screen there (its green light, a video): it stays the
/// stage's (VirtualStage, step 5b), whose display takes the device's shape and goes away with it, so there the window
/// leaves full screen before it goes home, as before.
///
/// Pure (Foundation, CoreGraphics): `Tests/checks/full-screen-windows`.
enum FullScreenPick {
    // MARK: The way

    enum Way: Equatable {
        /// As it is, where it is (A).
        case asItIs
        /// On Sill's virtual display, as any window with Virtual Display on.
        case stage
        /// Where it is, fitted to the device: any window with Virtual Display off, or not one the stage takes.
        case window
    }

    /// How a window streams: `fullScreen`, it is in the Mac's own full screen; `onSills`, it is the one on Sill's own
    /// display; `stages`, Virtual Display takes windows now.
    static func way(fullScreen: Bool, onSills: Bool, stages: Bool) -> Way {
        if fullScreen, !onSills { return .asItIs }
        return stages ? .stage : .window
    }

    // MARK: The picture

    /// What a device is shown of a window streamed as it is.
    enum Picture: Equatable {
        /// Its Space shows: this part of its display (global points: the whole of it, less a MacBook's camera strip, or its
        /// half beside another app), with its app's windows there and no other's, and the menu bar while macOS shows it (the
        /// pointer at the top). The window alone would be without its toolbar, which is a window of its own in full screen,
        /// and without its menus and sheets.
        case screen(CGRect)
        /// Another Space shows: the window alone, as it last drew itself, until its Space shows again.
        case window
    }

    /// What the last look at the Mac says of the window that streams: its part of its display while it is in full screen,
    /// and whether a screen shows it.
    struct Seen: Equatable {
        var area: CGRect?
        var onScreen: Bool
    }

    static func picture(_ seen: Seen) -> Picture {
        guard let area = seen.area, seen.onScreen else { return .window }
        return .screen(area)
    }

    /// The part of a display `display` (global points) that a picture of `area` captures, in the display's own points, and
    /// the area it comes to on the Mac: even pixels at `scale` both ways, so nothing is drawn between them. Nil `crop`: all
    /// of it.
    static func capture(_ area: CGRect, of display: CGRect, scale: CGFloat) -> (crop: CGRect?, area: CGRect) {
        let whole = area.intersection(display)
        guard !whole.isNull, whole.width >= 2, whole.height >= 2, scale > 0 else { return (nil, display) }
        if whole.width >= display.width - 2, whole.height >= display.height - 2 { return (nil, display) }
        let size = CGSize(width: CGFloat(evenPixels(whole.width * scale)) / scale, height: CGFloat(evenPixels(whole.height * scale)) / scale)
        let at = CGRect(origin: whole.origin, size: size)
        return (at.offsetBy(dx: -display.minX, dy: -display.minY), at)
    }

    /// When what streams needs its picture made again, asked at every look (`running` nil: an ordinary window streams).
    struct Follow {
        /// Another part of the display, seen once: what slides past in a moment is no reason.
        private var moved: CGRect?

        mutating func restarts(running: Picture?, seen: Seen) -> Bool {
            guard let area = seen.area else {
                // Out of full screen: any window again, once a screen shows it (between the two no list has it).
                moved = nil
                return running != nil && seen.onScreen
            }
            guard case .screen(let was)? = running, seen.onScreen else {
                moved = nil
                return running != FullScreenPick.picture(seen)
            }
            guard !WindowRestore.same(was, area), !Self.underMenuBar(area, was) else { moved = nil; return false }
            defer { moved = area }
            return moved.map { WindowRestore.same($0, area) } == true
        }

        /// Only the top edge is another, and lower: macOS shows the menu bar while the pointer is at the top, over the
        /// picture, and the app's toolbar goes down under it. Both are in the part already shown.
        static func underMenuBar(_ area: CGRect, _ was: CGRect) -> Bool {
            let tolerance = WindowRestore.tolerance
            return abs(area.minX - was.minX) <= tolerance && abs(area.maxX - was.maxX) <= tolerance
                && abs(area.maxY - was.maxY) <= tolerance && area.minY > was.minY
        }
    }

    // MARK: A window whose Space does not show

    /// Bringing the Space of a window to its display: a pick of it, a touch on it, its buttons. Accessibility first where
    /// it names the window (its app may list only the windows of the Spaces that show), else the window server
    /// (SpaceReader.bringForward), and the other once if the first did not bring it.
    struct Coming {
        enum Step: Equatable {
            case accessibility, windowServer
            case wait
            /// A screen shows it.
            case here
            /// Neither brought it: it streams, if it does, as it last drew itself.
            case givenUp
        }

        /// macOS slides from one Space to another for about 0.7 s.
        static let first = 1.0
        static let all = 2.5
        static let look = 0.05

        /// Accessibility has the window.
        let named: Bool
        private var asked: [Step] = []

        init(named: Bool) { self.named = named }

        /// `refused`: what was asked last said no at once.
        mutating func next(onScreen: Bool, elapsed: Double, refused: Bool = false) -> Step {
            if onScreen { return .here }
            let order: [Step] = named ? [.accessibility, .windowServer] : [.windowServer, .accessibility]
            if asked.count < order.count, asked.isEmpty || refused || elapsed >= Self.first {
                asked.append(order[asked.count])
                return asked[asked.count - 1]
            }
            return elapsed >= Self.all || refused ? .givenUp : .wait
        }
    }

    // MARK: The lines (Sill.log: an app's name, never a window's title)

    static func asItIsLine(app: String, picture: Picture) -> String {
        switch picture {
        case .screen(let area): return "Full screen: \(app) is in the Mac's full screen; it streams as it is, from \(WindowRestore.text(area))."
        case .window: return "Full screen: \(app) is in the Mac's full screen, but another Space shows there; its window streams alone until its own does."
        }
    }

    static func cameLine(app: String, by step: Coming.Step, ms: Int) -> String {
        "Spaces: \(app)'s window was in a Space no screen showed; it shows after \(ms) ms (\(step == .windowServer ? "the window server" : "Accessibility") brought it)."
    }

    static func stayedLine(app: String) -> String {
        "Spaces: \(app)'s window is in a Space no screen shows, and it did not come in \(AnswerWithin.words(Coming.all))."
    }
}
