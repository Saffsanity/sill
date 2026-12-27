import CoreGraphics
import Foundation
import StreamProtocol

/// Sill never works on itself for a device (2026-12-27: a tap on Sill's icon in a widget had Sill for Mac move a window of its own
/// and crash; docs/steps/2026-12-27-sill-never-itself.md). Two rules, each enough by itself:
///
/// - **At the door** (`refuses`): a device that asks for Sill as an app to open or to bring to the Desktop is refused, in one line.
///   The Desktop shows instead where the ask would have shown it, or where the device has no picture at all (`showsDesktop`).
///   The Apps list leaves Sill out, so only a device or a widget from before still asks.
/// - **At Accessibility** (`element`): no question and no order to this process. For its own process macOS sends nothing: the
///   call runs AppKit's code at once, on the caller's thread, and AppKit ends the process when a window is moved off the main
///   thread. Every app element in the host is made by `AppElement.of`, which asks here.
///
/// Pure (Foundation, CoreGraphics). Tests/checks/own-app.
enum OwnApp {
    // MARK: The door

    /// Whether `bundleID` is Sill for Mac: by its name, or by this process's own (`own`, nil for the CLI).
    static func refuses(_ bundleID: String, own: String?) -> Bool {
        SillItself.isIt(bundleID) || own.map { $0.lowercased() == bundleID.lowercased() } ?? false
    }

    /// Whether a refused ask still shows the Desktop: one to bring Sill to it (`brings`, kind 54), or any with no picture.
    static func showsDesktop(brings: Bool, streaming: Bool) -> Bool { brings || !streaming }

    static func refusedLine(device: String) -> String {
        "Sill itself was asked for by \(device): not opened and not moved. Sill's own windows are never shown to a device."
    }

    // MARK: Accessibility

    /// `make`'s element for the app `pid`, or nil, and nothing made, when that is this process.
    static func element<T>(_ pid: pid_t, own: pid_t = getpid(), _ make: (pid_t) -> T) -> T? {
        pid == own ? nil : make(pid)
    }

    /// Whether a look at the text focus asks anybody: not while Sill is the app in front (`front`) or a window of its own has the
    /// keyboard (`ownKey`). The system-wide element answers for whatever has the keyboard, so it would ask Sill then; and no
    /// field that a device sees has it.
    static func asksFocus(front: pid_t, own: pid_t = getpid(), ownKey: Bool) -> Bool { front != own && !ownKey }

    /// Whether macOS may be asked what lies at `point`: not where a window of Sill's own is there, in front or behind, since
    /// that question may then come to Sill. The app in front is asked alone there. `windows`: those on screen.
    static func asksWhatLies(at point: CGPoint, own: pid_t = getpid(), windows: [(pid: pid_t, frame: CGRect)]) -> Bool {
        !windows.contains { $0.pid == own && $0.frame.contains(point) }
    }
}
