import SillHostCore
import StreamProtocol

/// Every argument `SillHost` takes: the one table its parsing, its `--help` and docs/BUILD-AND-RUN.md's list come from
/// (CommandLineArguments.swift; `Tests/checks/cli-arguments`). main.swift reads what it was given only through this, so an
/// argument that is not here cannot be read, and one that is here is always listed. What each does in full is main.swift's
/// comment where it is used.
enum HostArgument: String, ArgumentName {
    case synthetic = "--synthetic"
    case remote = "--remote"
    case internet = "--internet"
    case pairing = "--pairing"
    case pairCable = "--pair-cable"
    case name = "--name"
    case directWireless = "--direct-wireless"
    case audio = "--audio"
    case noClipboard = "--no-clipboard"
    case noClipboardImages = "--no-clipboard-images"
    case noFiles = "--no-files"
    case letDevicesUnlock = "--let-devices-unlock"
    case noDeviceShortcuts = "--no-device-shortcuts"
    case offConsoleView = "--off-console-view"
    case virtualDisplay = "--virtual-display"
    case noFillPicture = "--no-fill-picture"
    case noHeadlessDisplay = "--no-headless-display"
    case virtualDesktop = "--virtual-desktop"
    case virtualDesktopOnlyWhileShown = "--virtual-desktop-only-while-shown"
    case virtualDesktopMirrored = "--virtual-desktop-mirrored"
    case virtualDesktopWait = "--virtual-desktop-wait"
    case noVirtualDesktopApps = "--no-virtual-desktop-apps"
    case hdr = "--hdr"
    case lockAfterSession = "--lock-after-session"
    case lockWait = "--lock-wait"
    case darken = "--darken"
    case darkenKeys = "--darken-keys"
    case darkenWait = "--darken-wait"
    case darkenPointer = "--darken-pointer"
    case darkenDrops = "--darken-drops"
    case darkenVoiceOver = "--darken-voiceover"
    case darkenSpeakers = "--darken-speakers"
    case printReachability = "--print-reachability"
    case printCable = "--print-cable"
    case printWindows = "--print-windows"
    case encoderSelfTest = "--encoder-selftest"
    case menuSelfTest = "--menu-selftest"
    case penSelfTest = "--pen-selftest"
    case virtualDisplaySelfTest = "--virtual-display-selftest"

    static let program = "SillHost"
    static let about = """
        Usage: SillHost [WINDOW] [ARGUMENT ...]

        Streams this Mac's windows to Sill on iPhone and iPad, from Terminal. It starts at once, with or without
        arguments: it advertises itself on the local network and reads the Mac's windows. Control-C stops it.
        """
    static let word: (name: String, help: String)? = ("WINDOW", "stream the first window whose app's name or title matches, before a device picks one")
    static let leavesSingleDash = false

    /// One window's name; after --virtual-display-selftest, its rate and size instead.
    static func refusal(words: [String], given: Set<HostArgument>) -> String? {
        if given.contains(.virtualDisplaySelfTest) {
            return SelfTestDisplay.stray(words).map { "\(shown($0)): \(HostArgument.virtualDisplaySelfTest.rawValue) takes one rate and one size in points, as 60 800x830." }
        }
        if words.contains("") { return "\"\": an empty argument names no window." }
        return words.count < 2 ? nil : "\(shown(words[1])): SillHost takes one window's name; a name with a space goes in quotes."
    }

    var value: ArgumentValue {
        switch self {
        case .synthetic, .internet, .pairing, .pairCable, .directWireless, .audio, .noClipboard, .noClipboardImages, .noFiles, .letDevicesUnlock, .noDeviceShortcuts,
             .offConsoleView, .virtualDisplay, .noFillPicture, .noHeadlessDisplay, .noVirtualDesktopApps, .virtualDesktopOnlyWhileShown, .virtualDesktopMirrored, .printReachability, .printCable,
             .printWindows, .encoderSelfTest, .penSelfTest, .virtualDisplaySelfTest:
            return .none
        case .remote:
            return .optional("PORT") { Int($0).map((1024...65535).contains) == true ? nil : "takes a port from 1024 to 65535." }
        // An empty name is this Mac's own, as Settings' empty Name field is.
        case .name: return .required("NAME") { _ in nil }
        case .virtualDesktop: return .optional("device|main|WxH@S[:HZ]") { VirtualDesktopBudget.flagRefusal($0) }
        case .virtualDesktopWait:
            return .oneOf(HostConfig.VirtualDesktopWait.allCases.map { String($0.rawValue) }, "seconds the Virtual Desktop stays once its devices are gone")
        case .hdr: return .required("sdr|hdr") { HDRChoice.typed($0) != nil ? nil : HDRWords.typed }
        case .lockAfterSession:
            return .optional("away,nosleep,afterunlock") {
                $0.split(separator: ",").allSatisfy { Self.lockWords.contains(String($0)) } ? nil : "takes any of " + Self.lockWords.joined(separator: ", ") + ", with commas between."
            }
        case .lockWait: return .oneOf(HostConfig.LockWait.allCases.map { String($0.rawValue) }, "seconds after the last device leaves before this Mac locks")
        case .darken:
            return .oneOf(HostConfig.Darken.allCases.filter { $0 != .off }.map(\.rawValue), "while a device away from home is connected, or while any is")
        case .darkenKeys: return .oneOf(["lock", "pass"], "a key on the dark Mac locks it, or reaches the app")
        case .darkenWait: return .oneOf(HostConfig.DarkenWait.allCases.map { String($0.rawValue) }, "seconds the screen stays dark after the last device leaves")
        case .darkenPointer: return .oneOf(["hide", "show"], "the pointer on the dark screen")
        case .darkenDrops: return .oneOf(["cover", "wait"], "dark 30 s after a dropped connection, or --darken-wait's seconds")
        case .darkenVoiceOver: return .oneOf(["lock", "pass"], "VoiceOver starting on the dark Mac locks it, or not")
        case .darkenSpeakers: return .oneOf(["silence", "play"], "this Mac's speakers while it is dark")
        case .menuSelfTest: return .optional("APP") { _ in nil }
        }
    }
    static let lockWords = ["away", "nosleep", "afterunlock"]

    var needs: HostArgument? { self == .internet ? .remote : nil }

    var exits: Bool {
        switch self {
        case .printReachability, .printCable, .printWindows, .encoderSelfTest, .menuSelfTest, .penSelfTest, .virtualDisplaySelfTest: return true
        default: return false
        }
    }

    var help: String {
        switch self {
        case .synthetic: "the Desktop is a moving test pattern, never the screen; no device's input is posted"
        case .remote: "also take paired devices away from home, on PORT or any free one; the code prints here"
        case .internet: "with --remote: also from outside this Mac's networks and VPNs"
        case .pairing: "devices at home pair first; the code prints here"
        case .pairCable: "with --pairing: a device on the USB cable pairs by itself; without it, it gets the code"
        case .name: "this Mac's name for Sill"
        case .directWireless: "also reach devices with no network in common, over peer-to-peer Wi-Fi"
        case .audio: "send the Mac's sound to devices that play it (a beta)"
        case .noClipboard: "share nothing of the clipboard"
        case .noClipboardImages: "share the clipboard's text alone"
        case .noFiles: "take no files from devices"
        case .letDevicesUnlock: "let paired devices unlock this Mac"
        case .noDeviceShortcuts: "run none of this Mac's shortcuts for a device's key row"
        case .offConsoleView: "show this account while another user is on the screen"
        case .virtualDisplay: "a picked window streams from a display of Sill's own"
        case .noFillPicture: "leave black bars beside a window that won't fit the device's picture"
        case .noHeadlessDisplay: "with --virtual-display: make no display when this Mac has no working screen"
        case .virtualDesktop: "a desktop of Sill's own, at the device's size and rate or this one's"
        case .virtualDesktopOnlyWhileShown: "it goes once no device shows it, though a device stays connected"
        case .virtualDesktopMirrored: "this Mac's screens show it too, at the device's shape"
        case .virtualDesktopWait: "seconds it stays once its devices are gone (5)"
        case .noVirtualDesktopApps: "an app picked on a device doesn't open on the Virtual Desktop"
        case .hdr: "the Virtual Desktop's color (sdr)"
        case .lockAfterSession: "with --synthetic only: say when this Mac would lock, and lock nothing"
        case .lockWait: "with --synthetic only: seconds before it would lock (30)"
        case .darken: "with --synthetic only: say when the screen would go dark, and darken nothing"
        case .darkenKeys: "with --synthetic only: what a key on the dark Mac does (lock)"
        case .darkenWait: "with --synthetic only: seconds it stays dark after the last device leaves (5)"
        case .darkenPointer: "with --synthetic only: the pointer on the dark screen (hide)"
        case .darkenDrops: "with --synthetic only: after a dropped connection (cover)"
        case .darkenVoiceOver: "with --synthetic only: VoiceOver starting on the dark Mac (lock)"
        case .darkenSpeakers: "with --synthetic only: the Mac's speakers while it is dark (play)"
        case .printReachability: "the addresses this Mac gives devices away from home"
        case .printCable: "what Sill reads of a USB cable to an iPhone or iPad"
        case .printWindows: "this Mac's windows, and what a device's list makes of each"
        case .encoderSelfTest: "whether the video encoder answers: about 5 s"
        case .menuSelfTest: "the menus a device would get for APP, or for the app in front"
        case .penSelfTest: "what this Mac reads of an Apple Pencil's pressure and tilt"
        case .virtualDisplaySelfTest: "make one display of Sill's own and remove it; a rate and a size may follow (60 800x830)"
        }
    }
}
