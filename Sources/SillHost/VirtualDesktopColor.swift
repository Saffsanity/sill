import Foundation

/// Color (SDR or HDR) changed on the Virtual Desktop IN PLACE: the same display, its windows where they are, no second one
/// beside it (VirtualDesktopLife's `.inPlace`; the swap is the way back when macOS refuses, or tells no app).
///
/// Measured on Noah's Mac (2026-12-25, macOS 27.3.1, a 1402×850 display at 2x, five ways, once each; next/hdr-after's `go live`):
/// - `applySettings:` with the size the display has and the other transfer function answers YES in about 310 ms, the same ID,
///   and what is drawn over white is captured at its light at once (100, 100, 397, 797 nits for white, 1, 4 and 8 times it), by an app open
///   before the change and by one opened after.
/// - What an app that was open is TOLD (NSScreen's room over white, by which a browser or a video player chooses HDR) is another matter.
///   The plain change told it once (10.00) and three times did not: by way of 60 Hz (1.00), with the reference setting sent
///   first (1.00), and from HDR to SDR (10.00 still). Another size and back (1280×800) told it.
/// - The process that made the display was told exactly what the open app was, in all five.
///
/// So: the plain change first; if Sill's own reading (`told`) has turned by `tellWait`, that is all of it. If not, another size
/// (`other`) and back, which macOS tells every app of. If the reading has not turned then, the apps open now would draw flat, or over
/// white on a display without room, until they are opened again: the display is swapped for one they are told of.
/// NOT measured: the three steps right after one another (the measurement rested a second after each; `tellWait`, `stay` and `lastWait` are this
/// file's own), a larger size in place of a smaller one, and the size and back from HDR to SDR. `told` judges each as it happens.
///
/// Pure: times are seconds on one clock, nothing here reads a clock or a display. Tests/checks/virtual-desktop.
struct VirtualDesktopColor: Equatable {
    typealias Size = VirtualDesktopSize.Size

    /// How long Sill's own reading may take to turn after the plain change, before the other size.
    static let tellWait = 0.15
    /// How long the other size stays at least, so that an app slower than Sill sees it; and at most, while Sill is not told.
    static let stay = 0.15
    static let stayMost = 0.5
    /// How long the reading may take once the display is back at its size: the measurement read it a second after each step.
    static let lastWait = 1.0
    /// How many points a side the other size is off by.
    static let step = 32

    /// A size beside `size` for the way there and back: `step` points more each way, where a window keeps its place, when the
    /// backing holds it; else `step` less, where one at the edge is moved in a little. Nil when neither lands at once and is kept at 2x.
    static func other(than size: Size, made: Size, backing: VirtualDesktopSize.Backing) -> Size? {
        [step, -step].lazy.map { Size(widthPt: size.widthPt + $0, heightPt: size.heightPt + $0, scale: size.scale) }
            .first { VirtualDesktopSize.fits($0, backing) && landsAtOnce($0, made: made) }
    }

    /// Whether `applySettings:` with `size` lands at it at once on a display made at `made`: at 1x always; at 2x not one that stands on a display
    /// made lying down (P2c), nor one whose pixels fit 1920×1080 (P4), which land at 1x first and take a switch, nor one macOS does not
    /// keep at 2x (P3, P4). Such a display is swapped: the way there and back would take six steps, and is not measured.
    static func landsAtOnce(_ size: Size, made: Size) -> Bool {
        guard size.scale == 2 else { return true }
        let long = max(size.widthPt, size.heightPt), short = min(size.widthPt, size.heightPt)
        guard short >= VirtualDesktopSize.phoneShort, long >= VirtualDesktopSize.phoneLong else { return false }
        return !(size.heightPt > size.widthPt && made.widthPt >= made.heightPt) && !(long * 2 <= 1920 && short * 2 <= 1080)
    }

    enum Action: Equatable {
        /// applySettings: with this size alone, the new Color's way.
        case apply(Size)
        /// Look again a moment later.
        case wait
        /// It is as Color says, and its apps are told.
        case done(ms: Int)
        /// It did not come to that: another display takes its place.
        case swap(Failure, ms: Int)
    }

    enum Failure: Equatable {
        /// applySettings: answered NO, or threw: with nothing changed.
        case refused
        /// Never back at its size: it reads this one (nil: none).
        case astray(Size?)
        /// It changed, and Sill's own reading of it did not.
        case notTold
    }

    private enum Phase: Equatable { case plain, away, back, ended }

    let size: Size
    let other: Size?
    let hdr: Bool
    let started: Double
    private var phase = Phase.plain
    private var asked: Double?          // applySettings: answered YES, and it has not landed yet
    private var landed: Double?
    /// What was done, for the log.
    private(set) var trace: [String] = []

    init(size: Size, other: Size?, hdr: Bool, at now: Double) {
        self.size = size
        self.other = other
        self.hdr = hdr
        started = now
    }

    var first: Action { .apply(size) }

    private var goal: Size { phase == .away ? other ?? size : size }

    /// applySettings: answered (`answered`: YES; false for NO or a throw); the display reads `reading`, and Sill is told what Color says.
    mutating func applied(_ answered: Bool, reading: Size?, told: Bool, at now: Double) -> Action {
        guard phase != .ended, asked == nil, landed == nil else { return .wait }
        trace.append("\(goal.widthPt)×\(goal.heightPt) \(answered ? "YES" : "NO") at +\(ms(now)) ms")
        guard answered else {
            switch phase {
            case .plain: return end(.refused, at: now)
            // At its size still, and nothing more to try.
            case .away: return end(reading == size ? .notTold : .astray(reading), at: now)
            default: return end(.astray(reading), at: now)
            }
        }
        asked = now
        return saw(reading, told: told, at: now)
    }

    /// The display reads `reading` now (nil: no mode), and Sill's own process is told what Color says of it, or not (`told`).
    mutating func saw(_ reading: Size?, told: Bool, at now: Double) -> Action {
        guard phase != .ended else { return .wait }
        if let since = asked {
            if reading == goal {
                asked = nil
                landed = now
            } else if now - since < VirtualDesktopSize.InPlace.landWait {
                return .wait
            } else {
                // Not where it was sent in time: home once, and no further.
                guard phase == .away else { return end(.astray(reading), at: now) }
                return go(.back, to: size)
            }
        }
        guard let landed else { return .wait }
        let since = now - landed
        switch phase {
        case .plain:
            if told { return finish(at: now) }
            guard since >= Self.tellWait else { return .wait }
            trace.append("its apps not told at +\(ms(now)) ms")
            guard let other else { return end(.notTold, at: now) }
            return go(.away, to: other)
        case .away:
            return since >= Self.stayMost || (told && since >= Self.stay) ? go(.back, to: size) : .wait
        case .back:
            if told { return finish(at: now) }
            return since >= Self.lastWait ? end(.notTold, at: now) : .wait
        case .ended:
            return .wait
        }
    }

    private mutating func go(_ next: Phase, to size: Size) -> Action {
        phase = next
        asked = nil
        landed = nil
        return .apply(size)
    }

    private mutating func finish(at now: Double) -> Action {
        trace.append("told at +\(ms(now)) ms")
        phase = .ended
        return .done(ms: ms(now))
    }

    private mutating func end(_ why: Failure, at now: Double) -> Action {
        phase = .ended
        return .swap(why, ms: ms(now))
    }

    func ms(_ now: Double) -> Int { Int((1000 * (now - started)).rounded()) }

    // MARK: The lines (Sill.log)

    /// "Virtual Desktop: Color changed, so it is an HDR display now, in place (id 184) in 1390 ms. The devices kept the last picture
    /// meanwhile. (979×612 YES at +310 ms; its apps not told at +460 ms; 1011×644 YES at +790 ms; 979×612 YES at +1270 ms; told at +1290 ms)": `ms`
    /// to the first of the stream again; `id` nil, a test host's, none made; `held`: a device was shown it.
    func doneLine(id: UInt32?, ms: Int, held: Bool, headless: Bool = false) -> String {
        (headless ? "Headless display" : "Virtual Desktop") + ": Color changed, so it is an \(hdr ? "HDR" : "SDR") display now, in place" + (id.map { " (id \($0))" } ?? "") + " in \(ms) ms."
            + (held ? " The devices kept the last picture meanwhile." : "") + " (\(trace.joined(separator: "; ")))" + (id == nil ? " (TEST ONLY: said.)" : "")
    }

    /// It was not to be: "Virtual Desktop: Color could not be changed in place (applySettings: answered NO, after 3 ms): from now on
    /// another display takes its place. (979×612 NO at +3 ms)"
    func failedLine(_ why: Failure, ms: Int, headless: Bool = false) -> String {
        let words: String
        switch why {
        case .refused: words = "applySettings: answered NO"
        case .astray(let s): words = "the display did not come back to its size, but reads " + (s.map(VirtualDesktopSize.InPlace.words) ?? "none")
        case .notTold: words = "it changed, but macOS did not tell the apps that were open"
        }
        return (headless ? "Headless display" : "Virtual Desktop") + ": Color could not be changed in place (\(words), after \(ms) ms): from now on another display takes its place. "
            + "(\(trace.joined(separator: "; ")))"
    }

    // MARK: TEST ONLY

    /// TEST ONLY: what macOS tells the apps of a test host's said display, as ways C, D and B measured it: nothing of a plain change of Color,
    /// all of it once the display has landed at another size. SILL_TEST_VD_STEPS: `color-refused` answers NO to another Color, `color-untold` tells
    /// the apps nothing whatever is done, `color-told` tells them of the plain change (way A).
    struct TestTold: Equatable {
        var knobs = VirtualDesktopSize.TestKnobs()
        private(set) var hdr: Bool
        private(set) var told: Bool
        private var at: Size?

        init(hdr: Bool, size: Size?, knobs: VirtualDesktopSize.TestKnobs = .init()) {
            self.hdr = hdr
            told = hdr
            at = size
            self.knobs = knobs
        }

        /// applySettings: in the new Color; its answer.
        mutating func apply(hdr new: Bool) -> Bool {
            if new != hdr, knobs.colorRefused { return false }
            if new != hdr, knobs.colorTold { told = new }
            hdr = new
            return true
        }

        /// The display reads `size` now.
        mutating func reads(_ size: Size?) {
            guard let size, size != at else { return }
            if at != nil, !knobs.colorUntold { told = hdr }
            at = size
        }
    }
}
