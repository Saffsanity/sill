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
package enum FullScreenPick {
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

    // MARK: An app in full screen that brings another one forward

    /// Steam's Resume shows its game: the Mac goes from the Space of the app a device watches to another app's. Noah,
    /// 2026-12-25, on "should the device follow?", "only within a few seconds of your own tap, key or button press, and only
    /// if the other app is full screen on the same display": yes. Else the device stays on what it picked, as before.
    ///
    /// The Mac's own apps did it, so nothing is raised for it: the stream goes where the Mac went. The first app's window is
    /// there still (closed, or out of full screen, it follows the rules it had). Asked at every look; each time the Mac
    /// leaves the watched app is judged once.
    package struct Handover {
        /// The last tap, key or controller button of a device may be this old as the other app is seen in front: an app
        /// takes a moment to answer, macOS slides for 0.7 s, and the looks come up to 2 s apart where no notice of a Space
        /// comes (the CLI).
        static let within = 4.0

        /// The window a device watches as it is. `display`: the one its Space is on; nil: in full screen no more.
        /// `pictured`: the picture that runs is of its Space, so a screen showed it.
        struct Watched: Equatable {
            var window: UInt32
            var pid: Int32
            var display: UInt32?
            var onScreen: Bool
            var pictured: Bool
        }

        /// A window in full screen that a screen shows now.
        struct Other: Equatable {
            var window: UInt32
            var pid: Int32
            var display: UInt32?
            var titled: Bool
            /// Its part of its display, in square points.
            var size: CGFloat
        }

        enum Verdict: Equatable {
            /// Stream this one; the device's input was so long before.
            case follows(UInt32, after: Double)
            /// Stay, and why.
            case stays(UInt32, Why)
            /// Untitled at its first look: macOS shows a window of its own for a moment as one goes in or out of full screen.
            case waits
        }

        enum Why: Equatable {
            case off
            /// No device's input in time; how long ago the last was, nil for none.
            case noInput(Double?)
        }

        /// The watched window, and when a look last had it on a screen.
        private var shown: (window: UInt32, at: Double)?
        /// Judged already since a screen showed it.
        private var judged: UInt32?
        private var untitled: (window: UInt32, at: Double)?

        /// `front`: the app in front, which decides between two side by side; `on`: the switch; `input`: the last tap, key
        /// or button of any device; `now` by the same clock.
        mutating func look(_ watched: Watched?, others: [Other], front: Int32?, on: Bool, input: Double?, now: Double) -> Verdict? {
            guard let watched, let display = watched.display else { self = Handover(); return nil }
            if watched.onScreen {
                shown = (watched.window, now)
                judged = nil; untitled = nil
                return nil
            }
            if shown?.window != watched.window {
                // Picked and left again before any look had it on a screen.
                guard watched.pictured, judged != watched.window else { return nil }
                shown = (watched.window, now)
            }
            func before(_ a: Other, _ b: Other) -> Bool {
                if (a.pid == front) != (b.pid == front) { return b.pid == front }
                return a.size == b.size ? a.window > b.window : a.size < b.size
            }
            guard let other = others.filter({ $0.pid != watched.pid && $0.display == display }).max(by: before) else {
                // A desktop shows there: on its way (a game opens its window there first), or left for good.
                if let shown, now - shown.at > Self.within { self.shown = nil; judged = watched.window }
                return nil
            }
            var came = now
            if !other.titled {
                guard let seen = untitled, seen.window == other.window else { untitled = (other.window, now); return .waits }
                came = seen.at
            }
            shown = nil; untitled = nil
            judged = watched.window
            guard on else { return .stays(other.window, .off) }
            guard let input, came - input <= Self.within else { return .stays(other.window, .noInput(input.map { came - $0 })) }
            return .follows(other.window, after: max(0, came - input))
        }

        static func followsLine(app: String, from first: String, device: String, after: Double) -> String {
            "Full screen: \(app) came forward in full screen over \(first), \(tenths(after)) s after \(device)'s input; it streams now."
        }

        static func staysLine(app: String, from first: String, why: Why) -> String {
            let reason = switch why {
            case .off: "Follow apps in full screen is off"
            case .noInput(nil): "no device sent a tap, a key or a button"
            case .noInput(let ago?): "a device's last tap, key or button was \(tenths(ago)) s before, not within \(AnswerWithin.words(within))"
            }
            return "Full screen: \(app) came forward in full screen over \(first), which streams on: \(reason)."
        }

        private static func tenths(_ s: Double) -> String { String(format: "%.1f", s) }

        /// The switch in Sill for Mac's Settings › Displays, and the sentence under it.
        package static let macSwitch = String(localized: "Follow apps in full screen")
        package static let macNote = String(localized: "When you tap, type or press a button in a full-screen app and another full-screen app comes forward, your device shows that app.")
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
