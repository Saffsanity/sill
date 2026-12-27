import CoreGraphics
import Foundation

/// Which display is the Mac's main one (at the global origin: the menu bar, the Dock's home, new windows, the lock
/// screen's password field) while Sill's Virtual Desktop is up beside the Mac's own screens: one of the Mac's, the one it
/// was before (docs/virtual-desktop-plan.md, open decision 7: "never main beside a real screen").
///
/// macOS decides it each time a display comes, and makes it Sill's at times: #576 and #535, each a MacBook with its lid
/// closed and one monitor. It saves one arrangement for each set of displays (com.apple.windowserver.displays), each display
/// known by its identity alone, which is the same for Sill's at any size (SillDisplayRole), with the mode each had.
/// WindowServer's own log on Noah's Mac (macOS 27.2.1 and 27.3, 2026-12-15 to 12-21, read only) shows what it does with it:
/// - a set it never saw gets a default arrangement, which is then saved. That is how Sill's display is saved as the main
///   one: it is a closed Mac's main display (its monitor away, off or asleep, a device connected) and then a monitor comes
///   beside it. Two of the sets saved on that Mac have it so, both from 2026-12-16 04:45:04: its lid closed, Sill's
///   display up for an iPhone (1920×1080 at 60 Hz, the size saved), and two monitors plugged in;
/// - a set it has saved, with every saved mode on offer, is arranged as it was saved, the main display with it;
/// - a set it has saved, with a mode that is not on offer ("validation failed"), gets the default: the new display goes
///   beside the others and their main one stays it. What was saved stays as it was.
/// So once saved, Sill's display comes up as the main one at each make at that size and rate, and at no other: #535's iPad
/// did, an iPhone on the same Mac and a fixed size did not.
///
/// `plan` puts the Mac's own screens back where they were and Sill's display beside them (`CGConfigureDisplayOrigin`,
/// public; the display at (0, 0) is the main one); `VirtualDesktopLife` says when. When the screens go back exactly as
/// the person had them, macOS is asked to keep that (`remember`: `.permanently`), which replaces what it had saved for
/// this set of displays, so the next make comes up beside them; a best guess is for this run of Sill only (`.forAppOnly`).
///
/// Pure: compiled and checked by Tests/checks/virtual-desktop. Untried on a Mac when it was written: no agent may change
/// this one's displays (the same calls made Sill's display the main one for a closed lid, LidLock, on 2026-12-15).
enum MainDisplay {
    /// A display, now or before Sill made its own.
    struct Place: Equatable {
        var id: UInt32
        /// The same screen's after a sleep or a replug, where its ID may have changed (CGDisplayCreateUUIDFromDisplayID).
        var uuid: String
        /// Global points (CGDisplayBounds).
        var frame: CGRect
        /// A screen of the Mac's that works, as the Virtual Desktop's rule counts them (never Sill's own, the stage's,
        /// macOS's stand-in, or a closed lid's: HeadlessDesktopPolicy.countsAsScreen).
        var screen: Bool
        /// The Mac's own screen.
        var builtIn = false
        /// It mirrors another display, whose place is its own: giving it one would take it out of its mirror set.
        var mirrors = false
    }

    /// What to ask macOS for.
    struct Plan: Equatable {
        /// The origins to ask for: the Mac's screens' and Sill's display's (any other display macOS keeps as near as it can),
        /// or, with everything moved alike, every display's.
        var origins: [UInt32: CGPoint]
        /// The screen that is the main display again.
        var main: UInt32
        /// The screens are where the person has them: macOS may save it for this set of displays.
        var remember: Bool
    }

    /// The displays online `now`, `sills` (Sill's display) the main one among them, and the Mac's screens as they were
    /// `before` Sill made it (empty: not known).
    /// - The same screens as before, each at its size: each where it was. One screen alone: at the origin, wherever it was.
    ///   Sill's display goes to the right of the rightmost, level with its top, as macOS puts a new one.
    /// - Else (a monitor came or went since): everything moved alike, so the arrangement keeps its shape and the main place
    ///   is the screen's that had it before, else the Mac's own, else the leftmost's.
    /// Nil with no screen of the Mac's, or without Sill's display.
    static func plan(now: [Place], sills: UInt32, before: [Place]) -> Plan? {
        let screens = now.filter { $0.screen && !$0.mirrors && $0.id != sills }
        guard now.contains(where: { $0.id == sills }), !screens.isEmpty else { return nil }
        let was = before.filter { $0.screen && !$0.mirrors }
        // By its ID while that is still the same screen; by its UUID after a replug, unless two screens share one.
        func old(_ p: Place) -> Place? {
            if let same = was.first(where: { $0.id == p.id && $0.uuid == p.uuid }) { return same }
            let twins = was.filter { $0.uuid == p.uuid }
            return twins.count == 1 && screens.filter({ $0.uuid == p.uuid }).count == 1 ? twins[0] : nil
        }
        func beside(_ placed: [CGRect]) -> CGPoint {
            let right = placed.max { ($0.maxX, -$0.minY) < ($1.maxX, -$1.minY) }!
            return CGPoint(x: right.maxX, y: right.minY)
        }
        if screens.count == 1 {
            let screen = screens[0]
            return Plan(origins: [screen.id: .zero, sills: beside([CGRect(origin: .zero, size: screen.frame.size)])],
                        main: screen.id, remember: true)
        }
        if was.count == screens.count, screens.allSatisfy({ old($0)?.frame.size == $0.frame.size }),
           let main = screens.first(where: { old($0)?.frame.origin == .zero }) {
            var origins: [UInt32: CGPoint] = [:]
            for s in screens { origins[s.id] = old(s)!.frame.origin }
            origins[sills] = beside(screens.map { old($0)!.frame })
            return Plan(origins: origins, main: main.id, remember: true)
        }
        let main = screens.first { old($0)?.frame.origin == .zero } ?? screens.first(where: \.builtIn)
            ?? screens.min { ($0.frame.minX, $0.frame.minY, $0.id) < ($1.frame.minX, $1.frame.minY, $1.id) }!
        let origins = Dictionary(now.filter { !$0.mirrors }.map {
            ($0.id, CGPoint(x: $0.frame.minX - main.frame.minX, y: $0.frame.minY - main.frame.minY))
        }, uniquingKeysWith: { a, _ in a })
        return Plan(origins: origins, main: main.id, remember: false)
    }

    /// The screens to go back to at a later hand-back: `now`'s, while one of the Mac's is the main display; else what was
    /// known (`kept`): a make right after another display of Sill's went can still read that one as the main one.
    static func before(now: [Place], kept: [Place]) -> [Place] {
        now.contains { $0.screen && !$0.mirrors && $0.frame.origin == .zero && !$0.frame.isEmpty } ? now : kept
    }

    // MARK: The lines (Sill.log)

    /// "Virtual Desktop: macOS made it the main display; LG FULL HD is the main display again, where it was."; for a best
    /// guess "… again, until Sill quits or the Virtual Desktop goes."; not taken, with CoreGraphics' code when it gave one
    /// (0: it answered yes, and Sill's display is the main one still). `screen`: the main screen's name.
    static func line(screen: String, remember: Bool, took: Bool, code: Int32) -> String {
        let made = "Virtual Desktop: macOS made it the main display"
        guard took else {
            return made + ", and did not take \(screen) as the main one again ("
                + (code == 0 ? "it answered yes and changed nothing" : "CoreGraphics error \(code)")
                + "); it stays as it is while a device shows it."
        }
        return made + "; \(screen) is the main display again, "
            + (remember ? "where it was." : "until Sill quits or the Virtual Desktop goes.")
    }

    // MARK: TEST ONLY: macOS's side on a test host, whose displays are only said

    /// TEST ONLY: macOS's side of the main place for a test host's said Virtual Desktop (SILL_TEST_VD_STEPS' `main`,
    /// `main-kept`, `main-follow`): this set of displays saved with Sill's display as the main one, as #576's Mac had it.
    /// Each make comes up so, until a hand-back macOS may remember (`Plan.remember`) replaces what it saved; `kept`: macOS
    /// takes none; `atFollow` (`main-follow`): saved at another size than the make's, the one its next follow in place
    /// gives it. With no real screen Sill's display is the main one, and stays it as a screen comes back beside it.
    struct TestMac: Equatable {
        let kept: Bool
        let atFollow: Bool
        private(set) var saved = true
        private(set) var isMain = false

        init(kept: Bool = false, atFollow: Bool = false) { self.kept = kept; self.atFollow = atFollow }

        /// Sill's display was said to be made, with `screens` real ones working.
        mutating func made(screens: Int) { isMain = saved && !atFollow || screens == 0 }

        /// Its size was changed in place.
        mutating func followed() { if atFollow, saved { isMain = true } }

        /// Sill's display exists or not, with `screens` real ones working: whether it is the main one now.
        mutating func look(exists: Bool, screens: Int) -> Bool {
            if !exists { isMain = false } else if screens == 0 { isMain = true }
            return isMain
        }

        /// The main place given back: whether it took.
        mutating func handBack(remember: Bool) -> Bool {
            guard !kept else { return false }
            isMain = false
            if remember { saved = false }
            return true
        }
    }
}
