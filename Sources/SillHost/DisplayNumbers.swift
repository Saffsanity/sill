import Foundation

/// The number macOS gives each display (`CGDisplayUnitNumber`, public), and what Sill does when a display of its own has
/// the number of another one (issue #357: every picked window black until the Mac restarted).
///
/// macOS numbers a virtual display as it comes by how many virtual ones are there: on Noah's Mac the first gets 3 and one
/// that comes beside two gets 5; on a Mac with more ports the first gets 5. It never asks which numbers are free. So once
/// an older virtual display has gone, the next one gets the number of one that is still there. ScreenCaptureKit goes by
/// the number: every live stream of either then shows the same one's picture, while a screenshot of each is right (Apple's
/// developer forum, thread 786829, FB17797423). Who makes the display plays no part: a monitor on a DisplayLink dock is
/// one, and a Sidecar iPad. A monitor on the Mac's own ports has had a number below them all wherever one was written
/// down, so it should never share one.
///
/// The night of 2026-11-12 on Noah's Mac: Sill's display for a Mac with no screen came first and got 3; his two monitors, on
/// a dock, came back beside it and got 4 and 5; Sill's went; and every display Sill made for a window from then on came
/// beside two and got 5, the main monitor's. The windows were drawn right, and the stream showed the main monitor's empty
/// place for them, at its 75 Hz. The rule fits every other line of that night, and public reports of three other programs
/// that make displays measured the same (October to December 2026, one with a test of its own). One of them adds that the
/// other display's own list of modes is mixed up while a number is shared, even for a second: DisplayFacts' lines say what
/// became of this Mac's screens.
///
/// What Sill does (SillDisplays carries it out):
/// - A display Sill just made that has another's number is kept for a moment while Sill makes one more beside it, which gets
///   the next number; then the first goes. At most `makes` in all: that many numbers can be taken only once two older
///   displays have gone.
/// - With none to be had it goes, and the window streams where it is. Sill tries again once this Mac's displays have
///   changed (`tries`).
/// - A monitor that comes later with the number of a display Sill has (a dock out and in again) has Sill make its own again,
///   once this Mac's displays have been quiet for `settles`.
/// - One of Sill's own whose number another of Sill's had for that moment can be the worse for it: on Noah's Mac, 2026-12-26
///   02:34:50, the Virtual Desktop's number was a window's display's for 0.6 s, and from then on macOS read no mode of the
///   Virtual Desktop: its picture came at half its sharpness, and it took no other size as the device turned. The Virtual
///   Desktop is then made again, once the displays are quiet (SillDisplays.unread, VirtualDesktopLife's `unread`).
///
/// Pure; Tests/checks/display-numbers.
enum DisplayNumbers {
    enum What: Equatable {
        /// The Mac's own screen, a monitor, or another program's display.
        case screen
        /// One of Sill's.
        case sills
        /// macOS's stand-in for a Mac with no screen: it goes by itself as Sill's comes, so it counts for nothing here.
        case standIn
    }

    /// A display online now.
    struct Display: Equatable {
        var id: UInt32
        var number: UInt32
        var what: What
        /// NSScreen's name for it ("LEN P24q-20"); nil while AppKit does not list it.
        var name: String?
        var words: String {
            switch what {
            case .screen: return name.map { "“\($0)”" } ?? "display \(id)"
            case .sills: return "another display of Sill's"
            case .standIn: return "macOS's stand-in"
            }
        }
    }

    /// What `CGDisplayUnitNumber` reads of a display that has no number yet: a moment after it came, or once it has gone.
    static let none = UInt32.max

    /// The other display that has the number of `mine`; nil when `mine` has one of its own, has none yet or is not there.
    static func sharing(_ mine: UInt32, in online: [Display]) -> Display? {
        guard let number = online.first(where: { $0.id == mine })?.number, number != none else { return nil }
        return online.first { $0.id != mine && $0.number == number && $0.what != .standIn }
    }

    /// How many displays Sill makes, each beside the ones before, for one with a number of its own.
    static let makes = 3

    /// Whether another is made after `made` that all shared a number.
    static func again(after made: Int) -> Bool { made < makes }

    /// Whether one is made at all: not beside the very displays the last try gave up beside.
    static func tries(gaveUpBeside: Set<UInt32>?, others: Set<UInt32>) -> Bool { gaveUpBeside != others }

    /// How long this Mac's displays have been quiet before Sill makes a display of its own again for its number, in seconds:
    /// a dock's monitors come one after the other.
    static let settles: Double = 2

    // MARK: The lines (Sill.log)

    static func sharedLine(mine: UInt32, other: Display) -> String {
        "Displays: macOS gave Sill's display \(mine) the number of \(other.words) (\(other.number)), and a stream of it would show that screen instead; making one more beside it."
    }
    static func ownLine(mine: UInt32, number: UInt32) -> String {
        "Displays: Sill's display is \(mine) now, with a number of its own (\(number))."
    }
    static func gaveUpLine(other: Display, made: Int) -> String {
        "Displays: Sill's display has the number of \(other.words) (\(other.number)) after \(made) \(made == 1 ? "try" : "tries"). Unplugging this Mac's monitors for a moment while no device is connected clears it, and so does a restart."
    }
    /// Another display came with the number of one Sill has.
    static func cameLine(mine: UInt32, other: Display) -> String {
        "Displays: \(other.words) came with the number of Sill's display \(mine) (\(other.number)), and a stream of either may show the other; making Sill's again."
    }
    /// The displays and their numbers, while one of Sill's is there: "Displays: numbers 3 “DELL P2219H”, 4 “LEN P24q-20”, 5
    /// Sill's."; nil without one, when no stream of Sill's own displays can go wrong.
    static func numbersLine(_ online: [Display]) -> String? {
        guard online.contains(where: { $0.what == .sills }) else { return nil }
        return "Displays: numbers " + online.sorted { ($0.number, $0.id) < ($1.number, $1.id) }
            .map { "\($0.number == none ? "none" : "\($0.number)") \($0.what == .sills ? "Sill's" : $0.words)" }.joined(separator: ", ") + "."
    }
    /// The menu's few words after "real window (virtual display: …)" (VirtualStage.Failure), and the Virtual Desktop's.
    static let summary = "macOS mixes it up with another display"
}
