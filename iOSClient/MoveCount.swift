#if DEBUG
import QuartzCore
import SwiftUI

/// DEBUG: how many frames a second each of Sill's own moves draws (docs/full-rate-plan.md). Each move's line is on the console,
/// and the latest three at the screen's foot (`MoveCountLine`) with `-SillMoveFrames 1`, or on a device while Debug Mode is on:
/// "open settings 120 · scrolled 119 a second", the last one last. Until 2026-12-25 Stats for Nerds showed it (Noah: "This seems a
/// step above that, more like a debug mode").
///
/// A frame is a refresh of the screen before which an animation of Sill's gave its place, or rows under a finger, or gliding
/// after it, changed theirs. A move is named by the code that began it, or the view it is in. On a simulator the screen is the
/// Mac's window at 60, and SwiftUI never asks for more there: the numbers that count are Sill's own work for a frame and when a
/// move ends; the rate only a device says. What moves in Core Animation (the style round the camera, the microphone's level) is
/// not counted here, for no code of Sill's runs at its frames.
///
/// Where a move is short of the screen's rate its line says why: main's work for a refresh, whichever turn of its run loop did it
/// (8.3 ms is all of one at 120); how many refreshes had nothing new; and the steps SwiftUI's own time went on by, with what
/// SwiftUI asks of its clock: steps of 16.7 ms and a clock not asked are SwiftUI at 60, whatever the screen does; the line then ends
/// in what the clock's point did. What a move owes its tap has a line of its own (`Moves.step`).
/// * `-SillFullRate 0`: nothing asked and nothing told, as before 2026-12-23, to compare.
/// * `-SillFullRateClock 0`: the screen asked, and SwiftUI's clock left at 60 (`FastClock`), as before 2026-12-24.
/// * `-SillFullRateAgain 0`: that clock not started again where SwiftUI lost it (`ClockWatch`), to see it lost.
@MainActor final class MoveCount: ObservableObject {
    static let shared = MoveCount()
    nonisolated static let asks = UserDefaults.standard.object(forKey: "SillFullRate") == nil || UserDefaults.standard.bool(forKey: "SillFullRate")
    nonisolated static let clock = UserDefaults.standard.object(forKey: "SillFullRateClock") == nil || UserDefaults.standard.bool(forKey: "SillFullRateClock")
    nonisolated static let again = UserDefaults.standard.object(forKey: "SillFullRateAgain") == nil || UserDefaults.standard.bool(forKey: "SillFullRateAgain")
    nonisolated static let shown = UserDefaults.standard.bool(forKey: "SillMoveFrames")

    @Published private(set) var said = ""
    var asked: Int?

    private struct Run {
        let site: UInt?         // nil: rows scrolled
        let began: Double
        var others = 0
        var first: Double?
        var last: Double?
        var frames = 0          // steps of `spans`
        var spans = 0.0         // seconds between one frame and the next, the hand's rests left out
        var longest = 0.0
        var work: [Double] = []
        var refreshes = 0
        /// Refreshes with nothing new, between two frames; `waits`, those since the last frame.
        var idle = 0
        var waits = 0
        var steps: [Double] = []
        var clock = 0
        /// Refreshes at which SwiftUI's link was asked for more than 60, and at which the clock's point had gone along; when it last had.
        var clocked = 0
        var pointed = 0
        var pointedAt: Double?
        var again = 0
        var aside = 0
        var since: Double?
        var until: Double?
        var places = 0
    }
    private var run: Run?
    private var latest: [(name: String, rate: Int)] = []

    private init() { if Self.shown { names(true) } }

    func names(_ on: Bool) {
        Moves.names = on || Self.shown
        if Moves.names { _ = Moves.listens }
    }

    // MARK: Main's work

    /// When main last had something to do, nil while it sleeps, and what it did before that since the last refresh.
    private var woke: Double?
    private var worked = 0.0
    private var loop: CFRunLoopObserver?

    /// Main's work since the last refresh. The first of a move starts the count, and has none.
    private func work(at now: Double) -> Double? {
        defer { worked = 0; woke = now }
        guard loop == nil else { return worked + (woke.map { now - $0 } ?? 0) }
        // After Core Animation's own observer (2,000,000), whose commit is work too.
        let made = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.afterWaiting.rawValue, true, 3_000_000) { [weak self] _, activity in
            let now = CACurrentMediaTime()
            MainActor.assumeIsolated {
                guard let self else { return }
                if activity == .afterWaiting { self.woke = now } else if let woke = self.woke { self.worked += now - woke; self.woke = nil }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), made, .commonModes)
        loop = made
        return nil
    }

    /// The screen refreshed: what gave a place since the last time is a frame.
    func refreshed(at t: Double, draws: Bool, scrolled: Bool, over: Bool, again: Bool) {
        let drawn = Moves.takeDrawn()
        if let new = drawn.began, new.site != run?.site || run?.first != nil {
            end()
            run = Run(site: new.site, began: new.at)
        }
        if run != nil, run!.site != nil, !draws { end() }
        if run?.site == nil, let site = drawn.sites.first { end(); run = Run(site: site, began: t) }
        if run == nil, scrolled { run = Run(site: nil, began: t) }
        if over {
            end()
            loop.map { CFRunLoopObserverInvalidate($0) }
            loop = nil
            return
        }
        let took = work(at: CACurrentMediaTime())
        guard run != nil else { return }
        if run!.refreshes > 0, let took { run!.work.append(took) }
        run!.refreshes += 1
        if run!.since == nil { run!.since = t }
        run!.until = t
        run!.others = max(run!.others, drawn.sites.filter { $0 != run!.site }.count)
        run!.places = drawn.places
        run!.steps += drawn.steps
        run!.aside = drawn.aside
        run!.clock = max(run!.clock, Moves.clock)
        if Moves.clock > 60 { run!.clocked += 1 }
        if drawn.pointed { run!.pointed += 1; run!.pointedAt = t }
        if again { run!.again += 1 }
        if run!.site == nil ? scrolled : !drawn.sites.isEmpty {
            if let last = run!.last {
                // A finger that rests, or the moment between two flicks, is no late frame.
                if run!.site != nil || t - last < 0.1 {
                    run!.frames += 1; run!.spans += t - last; run!.longest = max(run!.longest, t - last)
                }
            } else {
                run!.first = t
            }
            run!.last = t
            run!.idle += run!.waits
            run!.waits = 0
        } else if run!.first != nil {
            run!.waits += 1
        }
    }

    private func end() {
        guard let r = run else { return }
        run = nil
        guard let first = r.first, let last = r.last, r.frames > 4, r.spans > 0 else { return }
        let rate = Int((Double(r.frames) / r.spans).rounded())
        let screen = r.refreshes > 1 ? Int((Double(r.refreshes - 1) / max((r.until ?? 0) - (r.since ?? 0), 0.001)).rounded()) : 0
        let work = r.work.sorted()
        func ms(_ s: Double) -> String { String(format: "%.1f", s * 1000) }
        let name = r.site.map(Moves.name) ?? "scrolled"
        var line = "move frames: \(name)\(r.others > 0 ? " and \(r.others) more" : ""): \(r.frames + 1) frames, \(rate) a second, the longest \(ms(r.longest)) ms; the screen \(screen) Hz"
        line += asked.map { ", asked for \($0)" } ?? ", not asked"
        if let typical = work.isEmpty ? nil : work[work.count / 2], let worst = work.last {
            line += "; Sill's work for one \(ms(typical)) ms (worst \(ms(worst)))"
        }
        if r.site != nil {
            line += "; the first \(ms(first - r.began)) ms after it began; \(r.places) places, \(Int((Double(r.places) / max(last - r.began, 0.001)).rounded())) a second"
            let steps = r.steps.sorted()
            line += "; \(r.idle) refreshes with nothing new"
            if !steps.isEmpty { line += ", SwiftUI's steps \(ms(steps[steps.count / 2])) ms" }
            line += r.clock > 0 ? ", its clock asked for \(r.clock) at \(r.clocked) of \(r.refreshes) refreshes, its point moving at \(r.pointed)" : ", its clock not asked"
            if r.again > 0 { line += " and started again \(r.again == 1 ? "once" : "\(r.again) times")" }
            if r.aside > 0 { line += ", \(r.aside) places off main" }
            line += "; the move \(ms(last - first)) ms, over after \(ms(last - r.began)) ms"
            if let step = steps.isEmpty ? nil : steps[steps.count / 2], step > 0.012, screen > 80 {
                line += "; HALF THE SCREEN'S RATE: "
                if r.pointed * 4 < r.refreshes {
                    line += "the clock's point stood still\(r.pointedAt.map { " from \(ms($0 - r.began)) ms on" } ?? " throughout")"
                } else {
                    line += r.clocked * 4 < r.refreshes ? "the clock's point moved and SwiftUI asked for nothing" : "SwiftUI asked and was not given it"
                }
            }
        }
        print(line)
        // From the tap: what was done one after the other, up to the first frame (`Moves.step`).
        if r.site != nil {
            let steps = Moves.takeSteps(r.began)
            if let tap = steps.first {
                var from = tap.at
                let parts = steps.dropFirst().filter { $0.at <= first }.map { step in defer { from = step.at }; return "\(step.name) \(ms(step.at - from))" }
                print("move frames: \(name): \(ms(first - tap.at)) ms from the tap to the first frame: \((parts + ["shown \(ms(first - from))"]).joined(separator: ", "))")
            }
        }
        latest.removeAll { $0.name == name }
        latest.append((name, rate))
        latest = latest.suffix(3)
        said = latest.map { "\($0.name) \($0.rate)" }.joined(separator: " · ") + " a second"
    }
}

/// This device's Debug Mode, in Debug builds alone: a switch in Settings under Stats for Nerds, off unless turned on, for what is
/// only of use while Sill is worked on (`MoveCountLine`). No other build has the switch, its key or its words
/// (Tests/checks/full-rate/rules.py).
enum DebugMode {
    static let key = "debugMode"
    static let defaultOn = false

    enum Copy {
        static let title = "Debug Mode"
        static let footnote = "Shows how many frames a second Sill’s own animations draw, in orange at the bottom of the screen."
    }
}

/// MoveCount's line, at the screen's foot in the home indicator's room.
struct MoveCountLine: View {
    @ObservedObject private var count = MoveCount.shared
    @AppStorage(DebugMode.key) private var debugMode = DebugMode.defaultOn
    private var shows: Bool { MoveCount.shown || (debugMode && UserDefaults.standard.string(forKey: "SillLayout") == nil) }

    var body: some View {
        Group {
            if shows, !count.said.isEmpty {
                Text(verbatim: count.said)
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.orange)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 60)
                    .padding(.bottom, 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: shows, initial: true) { _, shows in MoveCount.shared.names(shows) }
    }
}
#endif
