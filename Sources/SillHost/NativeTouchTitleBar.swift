import CoreGraphics
import Foundation
import StreamProtocol

/// Native touch and a window's top (docs/steps/2026-12-26-native-touch-ghost.md). A tap 5 to 45 points below the top of a
/// window can make macOS begin a window drag just after the finger has lifted (docs/steps/2026-12-26-native-touch-stops.md):
/// macOS then takes every touch away from every app until a mouse button is pressed outside that app's windows. Two mends
/// on trial, each behind a hidden choice, both as before unless set. Pure: StreamCoordinator does what it says, and
/// EmptyMenuBar reads the menu bar. Checked by Tests/checks/native-touch.
enum NativeTouchTitleBar {
    /// A single finger that lands at a window's top: a touch as anywhere else, or a mouse's press as Direct Touch makes one.
    enum Way: String { case touch, click }
    /// What Sill does after a tap there that went as a touch: nothing, a click in the menu bar, or another app made active
    /// and the first one again.
    enum Cure: String { case off, click, activate }

    /// The hidden choices, read at every landing (`NativeTouchSettings.titleBar`).
    struct Choice: Equatable {
        var way = Way.touch
        var points = NativeTouchTitleBar.points
        var cure = Cure.off

        /// Anything that is none of the choices, and nothing, is the first of each.
        static func read(way: String?, points: Double, cure: String?) -> Choice {
            Choice(way: way.flatMap(Way.init(rawValue:)) ?? .touch,
                   points: points.isFinite && (1...200).contains(points) ? points : NativeTouchTitleBar.points,
                   cure: cure.flatMap(Cure.init(rawValue:)) ?? .off)
        }

        /// The log's line, as the choice is first read and each time it changes.
        var line: String {
            "Native Touch: a finger in the top \(NativeTouchTitleBar.whole(points)) pt of a window: \(way.rawValue); after a tap there: \(cure.rawValue)."
        }
    }

    /// How far below a window's top a drag can begin, in points: the taps of 2026-12-26 were 5 to 45 below it.
    static let points = 52.0
    /// How long after the lift Sill looks at what macOS says, and acts, in seconds. The ghosts began 7 to 20 ms after it
    /// (one of eight 360 ms after).
    static let after = 0.06
    /// Between the other app made active and the first one again, and between a click and the pointer put back.
    static let pause = 0.05

    /// The window under a finger, from the window list.
    struct Window: Equatable {
        var id: UInt32
        var pid: Int32
        var app = ""
        var frame = CGRect.zero
    }

    /// How far below `window`'s top `point` is, or nil where it is not in its top `points`.
    static func depth(_ point: CGPoint, in window: CGRect, points: Double) -> Double? {
        guard window.contains(point) else { return nil }
        let d = Double(point.y - window.minY)
        return d < points ? d : nil
    }

    // MARK: The window's own buttons

    /// A window's standard buttons. macOS makes them grow under a touch, not under the mouse, so a finger on one stays a
    /// touch with `Way.click` too (Noah, 2026-12-26).
    enum Light: String, CaseIterable { case close, minimize, zoom, fullScreen = "full-screen" }

    /// What a finger at a window's top landed on.
    enum On: Equatable {
        case light(Light)
        case nothing
        /// Where the window's buttons are could not be read: it goes as if it had none there.
        case unread

        var isLight: Bool { if case .light = self { return true }; return false }
    }

    /// How far beside a button still counts as on it, in points.
    static let lightMargin = 4.0
    /// How far from the window's left or right side the buttons can be: further in, nobody is asked where they are. The
    /// widest seen on 2026-12-26 ended 82 points in; they are at the right in a right-to-left language.
    static let lightReach = 120.0

    /// What is under `point` at the top of `window`. `lights`: the window's buttons, nil where they could not be read
    /// (WindowLights), asked only where one can be. Two whose margins meet: the nearer one.
    static func on(_ point: CGPoint, in window: CGRect, lights: () -> [Light: CGRect]?) -> On {
        guard min(point.x - window.minX, window.maxX - point.x) < lightReach else { return .nothing }
        guard let lights = lights() else { return .unread }
        var found: (light: Light, away: Double)?
        for light in Light.allCases {      // the zoom button before the full-screen one, which is mostly the same button
            guard let f = lights[light], f.width > 0, f.height > 0, f.insetBy(dx: -lightMargin, dy: -lightMargin).contains(point) else { continue }
            let away = hypot(point.x - f.midX, point.y - f.midY)
            if away < found?.away ?? .infinity { found = (light, away) }
        }
        return found.map { .light($0.light) } ?? .nothing
    }

    /// Whether a finger there goes as the mouse.
    static func clicks(_ way: Way, on: On) -> Bool { way == .click && !on.isLight }

    /// Whether the window list's frame and Accessibility's are one window's (WindowSizer's own 4 points).
    static func same(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 4 && abs(a.minY - b.minY) <= 4 && abs(a.width - b.width) <= 4 && abs(a.height - b.height) <= 4
    }

    /// The line for a finger that went as the mouse.
    static func went(_ was: Was, depth: Double, app: String, on: On) -> String {
        "Native Touch: a finger \(whole(depth)) pt under \(app)'s top went as a \(was.rawValue)" + (on == .unread ? "; where the window's buttons are could not be read." : ".")
    }

    static func whole(_ v: Double) -> Int { v.isFinite ? Int(max(-100_000, min(100_000, v)).rounded()) : 0 }

    // MARK: What macOS says after a lift

    /// The mouse buttons macOS says are down, 0 the left, 1 the right, 2 the middle one.
    struct Buttons: Equatable {
        var session: Set<Int> = [], hid: Set<Int> = [], appKit: Set<Int> = []

        static func words(_ down: Set<Int>) -> String {
            down.isEmpty ? "none" : down.sorted().map { $0 == 0 ? "left" : $0 == 1 ? "right" : $0 == 2 ? "middle" : "button \($0)" }.joined(separator: " and ")
        }
        var words: String { "\(Self.words(session)) (session), \(Self.words(hid)) (HID), \(Self.words(appKit)) (AppKit)" }
    }

    /// What a finger at a window's top was.
    enum Was: String { case tap, touch, click, drag, rightClick = "right click" }

    /// The line `after` seconds after the lift. `before` and `now`: the window's frame at the lift and then, nil where it is
    /// not on a screen.
    static func line(_ was: Was, depth: Double, app: String, on: On = .nothing, buttons: Buttons, before: CGRect?, now: CGRect?) -> String {
        let window: String
        switch (before, now) {
        case (nil, _): window = "where the window was is not known"
        case (_, nil): window = "the window is gone"
        case (let a?, let b?):
            window = a == b ? "the window stays"
                : "the window moved \(whole(Double(b.minX - a.minX))),\(whole(Double(b.minY - a.minY)))" + (a.size == b.size ? "" : " and changed its size")
        }
        var place = ""
        if case .light(let light) = on { place = ", on its \(light.rawValue) button" }
        return "Native Touch: after a \(was.rawValue) \(whole(depth)) pt under \(app)'s top\(place): macOS says buttons down: \(buttons.words); \(window)."
    }

    // MARK: An empty stretch of the menu bar

    enum Spot: Equatable {
        case at(CGPoint)
        /// None that is sure, and why.
        case none(String)
    }

    /// How far right of the last menu, and how much each side of the place must be the bar and nothing else, in points.
    static let clear = (right: 32.0, side: 16.0)

    /// The place to click: just right of the menus of the app in front, where nothing is while the bar's other items stand at
    /// its right end. `bar`: the menu bar on the display the finger was on, nil where none is shown. `menus`: the menus'
    /// rectangles. `notch`: the camera's. EmptyMenuBar then asks macOS what is under `probes`.
    static func spot(bar: CGRect?, menus: [CGRect], notch: CGRect?, menuOpen: Bool) -> Spot {
        guard let bar, bar.width > 0, bar.height > 0 else { return .none("no menu bar is on that display") }
        if menuOpen { return .none("a menu is open") }
        let menus = menus.filter { $0.width > 0 }
        guard let last = menus.map(\.maxX).max() else { return .none("the menus of the app in front could not be read") }
        guard menus.allSatisfy({ bar.insetBy(dx: -1, dy: -1).contains(CGPoint(x: $0.midX, y: $0.midY)) }) else { return .none("the app in front has its menus on another display") }
        let x = last + clear.right
        let needs = CGRect(x: x - clear.side, y: bar.minY, width: 2 * clear.side, height: bar.height)
        guard needs.maxX <= bar.maxX else { return .none("the menu bar is full") }
        if let notch, notch.width > 0, needs.minX < notch.maxX, notch.minX < needs.maxX { return .none("the menus reach the camera") }
        return .at(CGPoint(x: x.rounded(), y: bar.midY.rounded()))
    }

    /// Where macOS is asked what is there: the place itself and both its sides.
    static func probes(_ p: CGPoint) -> [CGPoint] { [p, CGPoint(x: p.x - clear.side, y: p.y), CGPoint(x: p.x + clear.side, y: p.y)] }

    /// The other app made active: Finder, which always runs, or another with a Dock icon where the finger was in Finder.
    static func other(than pid: Int32, finder: Int32?, running: [Int32]) -> Int32? {
        if let finder, finder != pid { return finder }
        return running.first { $0 != pid }
    }
}

extension NativeTouchSettings {
    /// Hidden choices while the mends are on trial on Noah's Mac, read at every landing so they can be changed while Sill
    /// runs: `defaults write me.saffer.sill.mac SillNativeTouchTitleBar -string touch|click`,
    /// `SillNativeTouchTitleBarPoints -int 52` and `SillNativeTouchGhostCure -string off|click|activate`.
    static let titleBarKey = "SillNativeTouchTitleBar", titleBarPointsKey = "SillNativeTouchTitleBarPoints", ghostCureKey = "SillNativeTouchGhostCure"
    static var titleBar: NativeTouchTitleBar.Choice {
        let d = UserDefaults.standard
        return .read(way: d.string(forKey: titleBarKey), points: d.double(forKey: titleBarPointsKey), cure: d.string(forKey: ghostCureKey))
    }

    /// TEST ONLY: SILL_TEST_TITLE_BAR=WAY[,POINTS[,CURE[,LIGHTS]]] on a synthetic host, in the hidden choices' place; nil
    /// anywhere else. LIGHTS: `buttons`, the test pattern has the three where Chrome's are; `unread`, they cannot be read;
    /// else it has none.
    static func testTitleBar(synthetic: Bool, environment env: [String: String]) -> (choice: NativeTouchTitleBar.Choice?, lights: [NativeTouchTitleBar.Light: CGRect]?, line: String?) {
        guard synthetic, let v = env["SILL_TEST_TITLE_BAR"] else { return (nil, [:], nil) }
        let parts = v.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        let choice = NativeTouchTitleBar.Choice.read(way: parts[0], points: parts.count > 1 ? Double(parts[1]) ?? 0 : 0, cure: parts.count > 2 ? parts[2] : nil)
        func light(_ x: Double) -> CGRect { CGRect(x: x, y: 12.5, width: 16, height: 16) }
        let named = parts.count > 3 ? parts[3] : ""
        let lights: [NativeTouchTitleBar.Light: CGRect]? = named == "unread" ? nil : named == "buttons" ? [.close: light(12), .minimize: light(35), .zoom: light(58)] : [:]
        return (choice, lights, "Test touch: title bars \(choice.way.rawValue), the top \(NativeTouchTitleBar.whole(choice.points)) pt, then \(choice.cure.rawValue)")
    }
}

/// One finger that landed at a window's top with `Way.click`, as Direct Touch sends one (InputOverlay's tap and TouchHold on
/// the device): a tap is the pointer's move, a press and a release at the lift; one held `hold` and lifted where it was
/// is a right click. One that moves past `slop` drags from where it landed, at once: in Direct Touch it would scroll
/// unless held first, but a title bar has nothing to scroll and a finger as a touch moves its window at once. A value,
/// the coordinator's, on the main actor.
struct TitleBarStroke {
    typealias Finger = TouchFrame.Finger

    /// What becomes of the fingers after a message.
    enum Next: Equatable {
        case goesOn
        /// The finger left.
        case over(NativeTouchTitleBar.Was?)
        /// A second finger landed before anything was pressed: all of them go on as touches.
        case touches
        /// A second finger landed under a drag, which ends: they count for nothing until they have all left.
        case barred
    }

    /// TouchHold's, checked against it.
    static let hold = 0.45, slop = 8.0

    let id: Int
    let since: Double
    private let start: (x: Double, y: Double)
    private var last: (x: Double, y: Double)
    private(set) var dragging = false

    init(_ finger: Finger, at now: Double) {
        id = finger.id
        since = now
        start = (finger.x, finger.y)
        last = start
    }

    /// The device's `slop` in the Mac's points: the picture fits the device's `panel`, whose size a device says (Viewport).
    /// Before it has, as many points as on the device.
    static func slopOnMac(picture: CGSize, panel: CGSize?) -> Double {
        guard let panel, panel.width > 0, panel.height > 0, picture.width > 0, picture.height > 0 else { return slop }
        return min(40, max(slop, slop * Double(max(picture.width / panel.width, picture.height / panel.height))))
    }

    mutating func took(_ fingers: [Finger], at now: Double, picture: CGSize, slop: Double) -> (events: [InputEvent], next: Next) {
        guard let f = fingers.first(where: { $0.id == id }) else {
            // The device no longer names it.
            let up = letGo()
            return (up, fingers.contains { $0.end == nil } ? (up.isEmpty ? .touches : .barred) : .over(nil))
        }
        if fingers.contains(where: { $0.id != id && $0.end == nil }) {
            let up = letGo()
            return (up, up.isEmpty ? .touches : .barred)
        }
        var events: [InputEvent] = []
        if f.end != Finger.cancel, (f.x, f.y) != last {
            last = (f.x, f.y)
            if !dragging, hypot((f.x - start.x) * Double(picture.width), (f.y - start.y) * Double(picture.height)) > slop {
                dragging = true
                events = [.pointer(.move, x: start.x, y: start.y), .pointer(.leftDown, x: start.x, y: start.y)]
            }
            if dragging { events.append(.pointer(.move, x: f.x, y: f.y)) }
        }
        guard let end = f.end else { return (events, .goesOn) }
        if dragging { return (events + letGo(), .over(.drag)) }
        guard end == Finger.up else { return ([], .over(nil)) }
        if now - since >= Self.hold {
            return ([.pointer(.move, x: start.x, y: start.y), .pointer(.rightDown, x: start.x, y: start.y), .pointer(.rightUp, x: start.x, y: start.y)], .over(.rightClick))
        }
        return ([.pointer(.move, x: f.x, y: f.y), .pointer(.leftDown, x: f.x, y: f.y), .pointer(.leftUp, x: f.x, y: f.y)], .over(.click))
    }

    /// The button up where the finger was last, if it is down.
    mutating func letGo() -> [InputEvent] {
        guard dragging else { return [] }
        dragging = false
        return [.pointer(.leftUp, x: last.x, y: last.y)]
    }
}
