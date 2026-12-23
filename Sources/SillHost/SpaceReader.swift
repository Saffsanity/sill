import CoreGraphics
import Foundation

/// What only the window server says of the Mac's Spaces, and the one thing only it can do: bring forward a window that is
/// in a Space no display shows. For windows in the Mac's full screen (issues #422, #456, #457) and #346's.
///
/// Private, as the CGVirtualDisplay and the keyboard shortcuts (SymbolicHotKeys) the host already uses are: looked up with
/// `dlsym` in SkyLight, never linked. A macOS without them, or a process with no window server, gets nil, and the window
/// list goes by where the windows are (CatalogWindows.look). Reading takes about 0.15 ms and 0.07 ms a Space (macOS 27.3)
/// and needs no permission. No public call says which Space a window is in, and Accessibility does not list the windows of
/// a Space that does not show.
enum SpaceReader {
    /// `CGSConnectionID SLSMainConnectionID(void)`.
    private typealias MainConnection = @convention(c) () -> Int32
    /// `CFArrayRef SLSCopyManagedDisplaySpaces(CGSConnectionID)`: each display's Spaces, and the one that shows.
    private typealias CopyDisplaySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    /// `CFArrayRef SLSCopyWindowsWithOptionsAndTags(CGSConnectionID, uint32_t owner, CFArrayRef spaces, uint32_t options,
    /// uint64_t *setTags, uint64_t *clearTags)`: the windows in those Spaces.
    private typealias CopyWindows = @convention(c) (Int32, UInt32, CFArray, UInt32, UnsafeMutablePointer<UInt64>,
                                                    UnsafeMutablePointer<UInt64>) -> Unmanaged<CFArray>?

    private static let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)

    private static let readers: (connection: MainConnection, spaces: CopyDisplaySpaces, windows: CopyWindows)? = {
        guard let sky, let connection = dlsym(sky, "SLSMainConnectionID"), let spaces = dlsym(sky, "SLSCopyManagedDisplaySpaces"),
              let windows = dlsym(sky, "SLSCopyWindowsWithOptionsAndTags") else { return nil }
        return (unsafeBitCast(connection, to: MainConnection.self), unsafeBitCast(spaces, to: CopyDisplaySpaces.self),
                unsafeBitCast(windows, to: CopyWindows.self))
    }()

    /// Only the windows open in a Space: without the bits that add the closed, the minimized and the hidden ones (read on
    /// macOS 27.3: exactly the ones on the screen for the Spaces that show, and the others with those bits).
    private static let openOnly: UInt32 = 2

    /// The windows minimized to the Dock among `spaces`: the same call with every window (these options add the closed, the
    /// minimized and the hidden ones) that has the window server's mark of a minimized one. Read on macOS 27.3, 0.07 ms for
    /// every Space at once: of 13 app windows on no screen, the one that Accessibility called minimized, and no other.
    private static let everyWindow: UInt32 = 7, minimizedMark: UInt64 = 1 << 60

    /// The Spaces now, with the windows open in each and the minimized ones; nil when the window server does not say.
    static func read() -> MacSpaces? {
        guard let readers else { return nil }
        let connection = readers.connection()
        guard connection != 0, let raw = readers.spaces(connection)?.takeRetainedValue() as? [[String: Any]] else { return nil }
        func windows(_ ids: [UInt64], _ options: UInt32, marked mark: UInt64 = 0) -> Set<UInt32>? {
            var set = mark, clear: UInt64 = 0
            let spaces = ids.map { NSNumber(value: $0) } as CFArray
            guard let found = readers.windows(connection, 0, spaces, options, &set, &clear)?.takeRetainedValue() as? [NSNumber] else { return nil }
            return Set(found.map(\.uint32Value))
        }
        guard var spaces = MacSpaces.read(raw, open: { windows($0, openOnly) }) else { return nil }
        spaces.minimized = windows(spaces.screens.flatMap { $0.spaces.map(\.id) }, everyWindow, marked: minimizedMark) ?? []
        return spaces
    }

    // MARK: Bringing one forward

    /// A process as the old Process Manager numbers it, which the window server's call below still takes.
    private struct ProcessNumber { var high: UInt32 = 0, low: UInt32 = 0 }
    /// `OSStatus GetProcessForPID(pid_t, ProcessSerialNumber *)`: deprecated, and hidden from Swift.
    private typealias ProcessForPID = @convention(c) (pid_t, UnsafeMutableRawPointer) -> Int32
    /// `CGError _SLPSSetFrontProcessWithOptions(ProcessSerialNumber *, uint32_t window, uint32_t options)`.
    private typealias SetFront = @convention(c) (UnsafeMutableRawPointer, UInt32, UInt32) -> Int32

    private static let front: (process: ProcessForPID, set: SetFront)? = {
        guard let sky, let set = dlsym(sky, "_SLPSSetFrontProcessWithOptions"),
              let services = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_NOW),
              let process = dlsym(services, "GetProcessForPID") else { return nil }
        return (unsafeBitCast(process, to: ProcessForPID.self), unsafeBitCast(set, to: SetFront.self))
    }()

    /// As a click on it: the app in front with this window of its, and no other.
    private static let asClicked: UInt32 = 0x200

    /// Brings the window `id` of `pid` forward as a click on it would, wherever it is: a display whose Space does not show
    /// it then goes to the one that does. No event is posted and no app is opened. False when there is no such call here,
    /// or it says no; whether the window came is read from the window list (FullScreenPick.Coming).
    static func bringForward(window id: CGWindowID, pid: pid_t) -> Bool {
        guard let front else { return false }
        var process = ProcessNumber()
        guard front.process(pid, &process) == 0 else { return false }
        return front.set(&process, id, asClicked) == 0
    }
}
