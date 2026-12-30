import CoreGraphics
import Foundation

/// The stage's way out (VirtualStage.releaseHome): the staged window goes home through Accessibility, and Sill's display
/// is removed only once the window server shows the window off it, or after `commitDeadline`; once the display has gone,
/// the window is watched for `afterLook` and put back once if macOS moved it.
///
/// Why (Noah's test of PR #355, 2026-11-12, 04:30, Virtual Display on): Google Chrome, filling the Dell to the left of the
/// main display, was picked, staged, then sent home as the Desktop was picked, and Sill's display was removed in the same
/// millisecond. The window list shows an Accessibility move only once the app commits it, a few to tens of milliseconds
/// after the writes return (VirtualStage's `lastReleased`, 2026-09-23). So when the display went, the window server still
/// had Chrome on it and moved it to the main display, where Chrome, which had filled its screen, filled the main one
/// (2560×1410 at 0,30); the next pick took that for its home. Noah: "Windows should return to the display, size and
/// position they were in before windowed mode". Earlier the same night the same order left Chrome home: a race.
///
/// Pure (CoreGraphics' rectangles only): checked by `Tests/checks/stage-release`.
enum StageRelease {
    /// The longest Sill's display waits for the window to leave it. Then it goes all the same (an app that never commits
    /// the move, a hung one) and the look after the removal puts the window back. Prepare's own wait for a move is 1 s.
    static let commitDeadline: Double = 1.0
    /// How often the window list is read while the display waits.
    static let pollInterval: Double = 0.01
    /// After the removal, how long the window is watched, and how often: macOS and the app handle a display's going within
    /// a few hundred milliseconds (Chrome had handled it 200 ms after, 2026-11-12).
    static let afterLook: Double = 1.5
    static let afterPoll: Double = 0.1
    /// Two frames this close (points, on every edge) are the same place.
    static let tolerance: CGFloat = 2

    /// Whether the window server shows the window off Sill's display (`stage`, global points): listed at its home, or
    /// listed nowhere on the display (its home display unplugged meanwhile, so the stage's restore kept it on the main
    /// display), or not listed at all (closed). The commit moves a window in one step, so a listed frame still touching
    /// the display is the frame from before the move.
    static func leftStage(listed: CGRect?, home: CGRect, stage: CGRect) -> Bool {
        guard let listed else { return true }
        if same(listed, home) { return true }
        let overlap = listed.intersection(stage)
        return overlap.isNull || overlap.width <= 0 || overlap.height <= 0
    }

    /// While Sill's display waits, `elapsed` seconds after the window was sent home.
    enum Wait: Equatable {
        case wait
        /// Remove the display now; `left`: the window is off it.
        case remove(left: Bool)
    }

    static func decide(elapsed: Double, listed: CGRect?, home: CGRect, stage: CGRect) -> Wait {
        if leftStage(listed: listed, home: home, stage: stage) { return .remove(left: true) }
        return elapsed >= commitDeadline ? .remove(left: false) : .wait
    }

    /// After the removal, what the window's listing now asks for.
    enum After: Equatable {
        case stay
        /// macOS moved it (or it never left the display in time): put it back once.
        case putBack
        /// Not listed any more (closed): nothing to watch.
        case gone
    }

    /// `settled`: where the window was listed once it was off the display (nil when it never left in time); it is
    /// expected there, else at its home.
    static func afterRemoval(listed: CGRect?, settled: CGRect?, home: CGRect) -> After {
        guard let listed else { return .gone }
        return same(listed, settled ?? home) ? .stay : .putBack
    }

    /// The release can commit the move without committing the old size. Limit the
    /// follow-up to one size write and one position write, in that order.
    @MainActor
    static func confirmHome(_ home: CGRect, restoreSize: Bool, read: () -> CGRect?,
                            size: (CGSize) -> Void, position: (CGPoint) -> Void,
                            pause: () async -> Void = { try? await Task.sleep(for: .milliseconds(25)) }) async -> CGRect? {
        for _ in 0..<4 { await pause() }
        guard var frame = read() else { return nil }
        func nearSize(_ a: CGSize, _ b: CGSize) -> Bool {
            abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
        }
        func nearPosition(_ a: CGPoint, _ b: CGPoint) -> Bool {
            abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance
        }
        if restoreSize && !nearSize(frame.size, home.size) {
            size(home.size)
            for _ in 0..<40 {
                await pause()
                guard let live = read() else { return nil }
                frame = live
                if nearSize(frame.size, home.size) { break }
            }
        }
        if !nearPosition(frame.origin, home.origin) {
            position(home.origin)
            for _ in 0..<20 {
                await pause()
                guard let live = read() else { return nil }
                frame = live
                if nearPosition(frame.origin, home.origin) { break }
            }
        }
        return frame
    }

    // MARK: Several windows at once (the Virtual Desktop as it goes), and Quit

    /// The longest Quit holds a display of Sill's for its windows to leave it: an app commits a move within tens of
    /// milliseconds, and nothing puts a window right once Sill has ended. Short, as Quit holds the main thread meanwhile.
    static let quitDeadline: Double = 0.3

    /// How many of the windows sent off `display` (`sent`: each one's number and where it went) the window server still
    /// lists on it, each judged as the picked window is (`leftStage`).
    static func stillOn(_ sent: [(id: CGWindowID, to: CGRect)], display: CGRect, listed: (CGWindowID) -> CGRect?) -> Int {
        sent.filter { !leftStage(listed: listed($0.id), home: $0.to, stage: display) }.count
    }

    /// Waits until every window sent off `display` has left it, `commitDeadline` at most: how many were still on it then,
    /// and how long it took. The caller removes the display after this.
    @MainActor
    static func leave(_ sent: [(id: CGWindowID, to: CGRect)], display: CGRect, listed: (CGWindowID) -> CGRect?,
                      now: () -> Double = { ProcessInfo.processInfo.systemUptime },
                      pause: () async -> Void = { try? await Task.sleep(for: .seconds(pollInterval)) }) async -> (still: Int, seconds: Double) {
        let t0 = now()
        while true {
            let still = stillOn(sent, display: display, listed: listed), took = now() - t0
            if still == 0 || took >= commitDeadline { return (still, took) }
            await pause()
        }
    }

    /// The same for Quit, which cannot await: it holds the caller's thread, `quitDeadline` at most.
    @discardableResult
    static func leaveForQuit(_ sent: [(id: CGWindowID, to: CGRect)], display: CGRect, listed: (CGWindowID) -> CGRect?,
                             now: () -> Double = { ProcessInfo.processInfo.systemUptime },
                             pause: () -> Void = { usleep(useconds_t(pollInterval * 1_000_000)) }) -> (still: Int, seconds: Double) {
        let t0 = now()
        while true {
            let still = stillOn(sent, display: display, listed: listed), took = now() - t0
            if still == 0 || took >= quitDeadline { return (still, took) }
            pause()
        }
    }

    /// The wait's line: "Virtual Desktop: its 3 windows had left it after 34 ms."; nil when it had none.
    static func leftLine(windows: Int, still: Int, seconds: Double) -> String? {
        guard windows > 0 else { return nil }
        let ms = Int((seconds * 1000).rounded())
        guard still > 0 else { return "Virtual Desktop: its \(windows == 1 ? "window" : "\(windows) windows") had left it after \(ms) ms." }
        return "Virtual Desktop: \(still) of its \(windows) windows had not left it after \(ms) ms; macOS puts \(still == 1 ? "that one" : "those") somewhere as it goes."
    }

    static func same(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }

    /// Where a window sent off Sill's display for a picked window goes (#426): the main display when it is not the
    /// stage's, else another display that is not; nil when the stage's display is the Mac's only one. On a Mac with no
    /// monitor macOS takes its stand-in away once Sill's display comes (a Mac mini, measured by the reporter), so Sill's
    /// display was the main and only one, and each window "moved off" it was centred on it again, still over the picked
    /// one, and moved again at the next tap (893 moves in three days). With nowhere to go nothing is moved: the picked
    /// window is raised over the others as on a real screen, and each window keeps its place for macOS's stand-in, which
    /// comes back at the same origin when Sill's display goes.
    static func homeDisplay(stage: CGDirectDisplayID, main: CGDirectDisplayID, online: [CGDirectDisplayID]) -> CGDirectDisplayID? {
        if main != stage { return main }
        return online.first { $0 != stage }
    }

    /// The line the stage says once a display when there is nowhere to send the other windows (`homeDisplay` nil).
    static let nowhereToEvictLine = "Sill's display is this Mac's only display, so the windows on it stay where they are; the picked one is raised over them."

    // MARK: The window's home while macOS moves the displays

    /// A display, as it was when a window's frame was read, or now. `stage`: Sill's, for a picked window.
    struct Display: Equatable {
        var id: UInt32
        /// The same screen's after a sleep or a replug, where its ID may have changed.
        var uuid: String
        /// Global points (CGDisplayBounds).
        var frame: CGRect
        var stage = false
    }

    /// Where a window's home is now.
    enum Home: Equatable {
        case at(CGRect)
        /// It has no place of its own any more: centred on this display.
        case onto(UInt32)
    }

    /// A window's home (`read`, global points, while the displays were as `then`) with the displays as they are `now`: at
    /// the same place on the screen that held most of it, wherever macOS has that screen now.
    ///
    /// Global points are counted from the main display's corner, and macOS can make Sill's display for the picked window
    /// the main one, as it did the Virtual Desktop's (#576; MainDisplay): every screen of the Mac's then moves aside, its
    /// windows with it, and moves back as Sill's display goes. A home kept as bare points was wrong on both sides of that
    /// (2026-12-22, a stand-in Mac: a window at (200, 120) read as being on Sill's display, was given another home in the
    /// shifted points, and was put there once they were no longer shifted, mostly off its monitor).
    ///
    /// With that screen gone, or the window on a display of Sill's for a picked window when it was read: another display
    /// (`homeDisplay`) if Sill's display is the main one (the points as read mean another place now) or the frame would be
    /// on it, else the frame as it was read (`WindowSizer.restore` keeps it on a screen; with Sill's display the Mac's only
    /// one it is the stand-in's, #426).
    static func home(_ read: CGRect, then: [Display], now: [Display], main: UInt32) -> Home {
        func share(_ d: Display) -> CGFloat {
            let i = d.frame.intersection(read)
            return i.isNull ? 0 : i.width * i.height
        }
        let held = then.filter { share($0) > 0 }.max { share($0) < share($1) }
        if let held, !held.stage, let screen = again(held, then: then, now: now) {
            return .at(read.offsetBy(dx: screen.frame.minX - held.frame.minX, dy: screen.frame.minY - held.frame.minY))
        }
        guard let stage = now.first(where: { $0.stage }),
              held?.stage == true || stage.frame.origin == .zero || read.intersects(stage.frame),
              let other = homeDisplay(stage: stage.id, main: main, online: now.map(\.id)) else { return .at(read) }
        return .onto(other)
    }

    /// `d` of `then` among the displays now: by its ID while that is still the same screen; by its UUID after a replug,
    /// unless two screens share one.
    private static func again(_ d: Display, then: [Display], now: [Display]) -> Display? {
        if let same = now.first(where: { $0.id == d.id && $0.uuid == d.uuid }) { return same }
        let twins = now.filter { $0.uuid == d.uuid }
        return twins.count == 1 && then.filter({ $0.uuid == d.uuid }).count == 1 ? twins[0] : nil
    }

    /// Whether the displays can be believed after Sill's (`gone`) was removed, at two looks in a row: the others are where
    /// they were at the last look, and one of them is the main one (its corner at the origin). The displays and the window
    /// list do not change in the same instant: a window read against displays still shifted looks moved, and putting it
    /// "back" then is what moves it. When Sill's display was not the main one the others never moved: true at once.
    static func atRest(last: [Display], now: [Display], gone: UInt32) -> Bool {
        let rest = others(now, than: gone)
        return rest == others(last, than: gone) && rest.contains { $0.frame.origin == .zero }
    }

    /// The displays a window that has left Sill's (`gone`) can be resting on. Its place is noted among these: one hanging
    /// past its monitor's edge, where Sill's display stands beside it, can have most of its points on Sill's and is home all
    /// the same (`leftStage`); noted with Sill's display it read as on that, and was put back though nothing had moved it.
    static func others(_ displays: [Display], than gone: UInt32) -> [Display] { displays.filter { $0.id != gone } }
}
