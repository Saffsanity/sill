import Foundation

/// The rate a stream runs at and what holds it there (Stats for Nerds says it: MacStats.heldBy), and how often the
/// capture is asked for a frame so that the stream really gets that rate.
///
/// Noah, 2026-12-22, on his iPhone Duo's 120 Hz inner screen over the cable: "framerates are surprisingly low? … Closer to
/// the mid 50s on average in all views? I feel like this should be locked at 120fps no?" (docs/steps, 2026-12-22-perf-120).
///
/// Pure (Foundation only), checked on its own with swiftc (Tests/checks/stream-rate).
enum StreamRate {
    // MARK: What holds it

    /// What keeps a stream under the rate its devices ask for: this Mac's Frame Rate setting, the refresh rate of the
    /// display it shows, or the software encoder (60 at most).
    enum Hold: String, Equatable { case limit, display, software }

    /// The most the software encoder is asked for.
    static let softwareMost = 60
    /// The least a stream runs at, and what a device that has not said its rate gets.
    static let least = 24, unsaid = 60

    struct Ruling: Equatable {
        /// What the stream runs at.
        let rate: Int
        /// What the devices ask: the highest of them.
        let asked: Int
        /// What holds `rate` under `asked`; nil when nothing does.
        let heldBy: Hold?
    }

    /// The rate for devices that ask `asked` (the highest; nil before any has said), held to this Mac's Frame Rate
    /// (`limit`), to the refresh rate of the display the stream shows (`displayHz`; nil for none known) and, while the
    /// software encoder carries the stream, to the most it is asked for (`software`; nil on the hardware); never under
    /// `least`. Of two that hold it at the same rate the one a person can change is named first: the limit, then the display.
    static func ruling(asked: Int?, limit: Int, software: Int?, displayHz: Double?) -> Ruling {
        let asked = max(least, asked ?? unsaid), limit = max(least, limit)
        let display = usable(displayHz).map { max(least, Int($0.rounded())) }
        let rate = min(asked, limit, display ?? asked, software ?? asked)
        guard rate < asked else { return Ruling(rate: rate, asked: asked, heldBy: nil) }
        return Ruling(rate: rate, asked: asked, heldBy: rate == limit ? .limit : rate == display ? .display : .software)
    }

    // MARK: How often the capture is asked

    /// What ScreenCaptureKit adds to each wait it is asked to keep, in seconds: see `captureInterval`.
    static let late = 0.001

    /// The least time between two frames that ScreenCaptureKit is asked for (`minimumFrameInterval`), in seconds.
    ///
    /// Asked for exactly one frame's time, as until 2026-12-22, it never gave the rate. Over a month of Noah's Sill.log, in
    /// the seconds of full motion: 57 frames of 60 at the median (3,884 such seconds at 3024×1964 alone), 70 of 75, 107 of
    /// 120, 29 of 30. That is one constant at every rate, `late` more than was asked for every frame: a refresh that comes a
    /// hair before the time is up is held back and handed over by a timer, a little late, and the next wait counts from
    /// there (the check's model of it gives those four numbers, within two frames, from that one constant).
    ///
    /// So on a display that refreshes no faster than the stream runs (`displayHz`), half a refresh is asked for: every
    /// refresh is then due when it comes, none waits for the timer, and the display itself keeps the rate. The same log since
    /// then: 60 of 60, 75 of 75, 120 of 120, 30 of 30 (docs/steps, 2026-12-22-perf-120). The same on a display of Sill's own
    /// (`sills`) that is faster and whose refresh rate the stream's divides (60 on the 120 Hz Virtual Desktop): every refresh
    /// is asked for and `EvenCap` takes every second, since a longer interval gives the right number of frames at uneven
    /// distances. On a faster display of the Mac's own, or one not known, a frame's time less `late`: the rate itself and no
    /// more, unevenly. Noah, 2026-12-23: "This should only be true on the virtual display. … Let's not waste power unnecessarily".
    static func captureInterval(rate: Int, displayHz: Double?, sills: Bool) -> Double {
        let frame = 1 / Double(max(1, rate))
        if let hz = usable(displayHz), every(rate: rate, displayHz: hz, sills: sills) != nil { return 0.5 / hz }
        return frame - min(late, frame / 4)
    }

    /// Of how many refreshes of a display at `displayHz` a stream at `rate` takes one: 1 where the display is no faster than
    /// the stream (each one), 2 for 60 on Sill's own display at 120 Hz (and at 119.88), 4 for 30 on it; nil on a faster display
    /// of the Mac's own (`sills` false), where the rate does not divide the display's (60 on 75), or with none known:
    /// ScreenCaptureKit's own interval keeps the rate.
    static func every(rate: Int, displayHz: Double?, sills: Bool) -> Int? {
        guard let hz = usable(displayHz) else { return nil }
        if hz < Double(rate) + 0.5 { return 1 }
        guard sills else { return nil }
        let steps = hz / Double(rate), whole = steps.rounded()
        return abs(steps - whole) <= 0.005 * whole ? Int(whole) : nil
    }

    /// Whether a capture of Sill's own display, started while it refreshed at `from`, has to start again now that it is at `to`: the stream's rate
    /// did not divide the old one (60 on 80 Hz), so it was asked for its rate alone, and on the new one it can take every second refresh (120), evenly,
    /// which only `EvenCap` does. Where the new one is the stream's own rate (80 on 120 Hz, now 80) every refresh is due as it is, and it runs on.
    static func startsAgain(rate: Int, from: Double?, to: Double?) -> Bool {
        guard let from = usable(from), every(rate: rate, displayHz: from, sills: true) == nil else { return false }
        return (every(rate: rate, displayHz: to, sills: true) ?? 1) > 1
    }

    /// The rate to ask the capture by, of Sill's own display at `now` that is on its way to `wanted` (VirtualDesktopSize.rate; nil: it stays): the
    /// one it will have, where the stream's own does not divide the one it has and every refresh is the stream's once it is there. A capture's
    /// asking cannot be changed as it runs (macOS 27 stops it), and the display follows a new Frame Rate some 50 ms after the capture has started: asked by
    /// the old one it went on at every 10.1 ms at 90 Hz, 1 ms short of a refresh. (On Noah's Mac, 2026-12-27, 31 of 35 seconds so begun missed one; whether for
    /// that is not known.) Until the display is there it gives a few frames too many.
    static func coming(rate: Int, now: Double?, wanted: Int?) -> Double? {
        guard let hz = usable(now), let wanted = usable(wanted.map(Double.init)), wanted < hz, every(rate: rate, displayHz: hz, sills: true) == nil,
              every(rate: rate, displayHz: wanted, sills: true) == 1 else { return now }
        return wanted
    }

    /// The capture line's words: "asked every 4.2 ms of a 120 Hz display", with the refreshes taken where they are not all:
    /// ", one refresh in 2 taken (every 16.7 ms)", or on a faster display that it is asked for the stream's rate alone; or with
    /// no display known "asked every 6.8 ms".
    static func captureWords(rate: Int, displayHz: Double?, sills: Bool) -> String {
        let asked = "asked every \(tenth(captureInterval(rate: rate, displayHz: displayHz, sills: sills))) ms"
        guard let hz = usable(displayHz) else { return asked }
        let of = asked + " of a \(Int(hz.rounded())) Hz display"
        guard let n = every(rate: rate, displayHz: hz, sills: sills) else { return of + ", for \(rate) a second" }
        return n == 1 ? of : of + ", one refresh in \(n) taken (every \(tenth(Double(n) / hz)) ms)"
    }

    /// Seconds as milliseconds to a tenth.
    private static func tenth(_ s: Double) -> Double { (s * 10_000).rounded() / 10 }

    /// The line for a capture of Sill's own display that runs on as the display goes from the rate it was begun at (`from`) to another (`to`): what it
    /// goes on asking, and of which display now. Its own line, printed as it began, named the old one ("of a 120 Hz display", 45 ms before that was at
    /// 90: Noah's Mac, 2026-12-27). Nil where the rate is the same, or either is not known.
    static func runsOnLine(rate: Int, from: Double?, to: Double?) -> String? {
        guard let from = usable(from), let to = usable(to), from.rounded() != to.rounded() else { return nil }
        let asked = tenth(captureInterval(rate: rate, displayHz: from, sills: true))
        return "Desktop: the Virtual Desktop is at \(Int(to.rounded())) Hz now (was \(Int(from.rounded())) Hz as its capture began); it runs on at \(rate) fps, asked every \(asked) ms."
    }

    /// A refresh rate that is one: above 0 (a display that reports none reads 0) and no nonsense.
    static func usable(_ hz: Double?) -> Double? {
        guard let hz, hz > 0, hz < 1000 else { return nil }      // NaN is not > 0
        return hz
    }
}
