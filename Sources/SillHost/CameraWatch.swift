import Foundation

/// The log's one line on whether an app that uses Sill Camera sees the device's picture, and when it does not, why
/// (docs/camera-plan.md §24). On 2026-12-22 Photo Booth showed Sill Camera's words for a minute while the Mac took 30
/// pictures a second from the iPhone, and nothing in the log said that anything was wrong. Fed once a second by
/// CameraReceiver with that second's whole path, from the device to the app; Foundation only, checked with swiftc
/// (Tests/checks/camera-host).
///
/// - The picture shows for `pictureAfter` seconds: said once for each use, with its rate and how it is fitted.
/// - Words stand in its place for `wordsAfter` seconds while the device's camera is live: said, naming the first step of
///   the path that gave nothing (nothing arrives, nothing decodes, nothing handed over, Sill Camera's own reason), and
///   again only when that step changes.
/// - It shows but arrives at under half the rate asked for `slowAfter` seconds: said, at most once a minute.
/// - Nobody uses it, nobody holds it, or the device paused: nothing (CameraHostPolicy says those), and all is forgotten.
struct CameraWatch: Equatable {
    /// One second of the path.
    struct Second: Equatable {
        /// The app, nil when Sill Camera cannot name it.
        var app: String?
        var device: String
        /// Pictures a second asked of the device, and taken from it in this second, with their kilobits.
        var asked: Int
        var arrived: Int
        var kbps: Int
        var decoded: Int
        /// Handed to Sill Camera.
        var handed: Int
        /// What Sill Camera says the app sees (nil: it does not say), and why it shows none of the pictures.
        var shows: CameraSight.Shows?
        var why: String?
        /// How the pictures are fitted into the app's size, in words.
        var fitted: String?
    }

    static let pictureAfter = 2
    static let wordsAfter = 3
    static let slowAfter = 5
    static let slowSpacing: Double = 60

    /// The step that gave nothing.
    private enum Step: Equatable { case arrive, decode, hand, show }

    private var device: String?
    private var picture = 0, words = 0, slow = 0
    private var pictureSaid = false
    private var stepSaid: Step?
    private var slowSaidAt = -Double.infinity

    init() {}

    /// The second just closed (nil: no app waits for a device's picture); the line to log, if any.
    mutating func second(_ s: Second?, at now: Double) -> String? {
        guard let s else {
            self = CameraWatch()
            return nil
        }
        if s.device != device {
            self = CameraWatch()
            device = s.device
        }
        let app = s.app ?? "An app"
        let rate = "\(s.arrived) fps arriving of \(s.asked) asked"
        switch s.shows {
        case .picture?:
            words = 0
            stepSaid = nil
            picture += 1
            slow = s.arrived * 2 < s.asked ? slow + 1 : 0
            if !pictureSaid, picture >= Self.pictureAfter {
                pictureSaid = true
                return "Camera: \(app) shows \(s.device)'s picture: \(rate), \(Self.mbps(s.kbps))\(s.fitted.map { ", \($0)" } ?? "")."
            }
            if slow >= Self.slowAfter, now - slowSaidAt >= Self.slowSpacing {
                slowSaidAt = now
                return "Camera: \(s.device)'s picture is slow in \(app): \(rate), \(Self.mbps(s.kbps))."
            }
            return nil
        case .words?:
            picture = 0
            slow = 0
            pictureSaid = false
            words += 1
            guard words >= Self.wordsAfter else { return nil }
            let found = Self.step(s)
            guard found.step != stepSaid else { return nil }
            stepSaid = found.step
            return "Camera: \(app) shows Sill Camera's words, not \(s.device)'s picture: \(rate)\(found.words)."
        case nil:
            // It does not say: neither has shown for so many seconds on end.
            picture = 0
            words = 0
            slow = 0
            return nil
        }
    }

    /// The first step of the path that gave nothing, and what it adds to the line.
    private static func step(_ s: Second) -> (step: Step, words: String) {
        if s.arrived == 0 { return (.arrive, "") }
        if s.decoded == 0 { return (.decode, ", none decoded") }
        if s.handed == 0 { return (.hand, ", \(s.decoded) decoded, none handed to Sill Camera") }
        return (.show, ", \(s.decoded) decoded, \(s.handed) handed to Sill Camera, which shows none: \(s.why ?? "it doesn't say why")")
    }

    private static func mbps(_ kbps: Int) -> String { String(format: "%.1f Mbps", Double(kbps) / 1000) }
}

/// What the app that uses Sill Camera sees, as its output last heard it (CameraOutput.sight).
package struct CameraSight: Equatable {
    package enum Shows: Equatable { case picture, words }
    package var shows: Shows?
    /// Why the device's pictures are not shown though they come, in the log's words.
    package var why: String?
    /// Pictures handed to Sill Camera since the receiver last asked.
    package var handed: Int
    package var fitted: String?
    package init(shows: Shows? = nil, why: String? = nil, handed: Int = 0, fitted: String? = nil) {
        self.shows = shows; self.why = why; self.handed = handed; self.fitted = fitted
    }
}
