import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// Whether screen sharing shows the pairing window (issue #108): Settings › Devices' "Show the
/// pairing window to screen sharing", saved as `showPairingWindowToScreenSharing` (HostSettings).
/// Pure, so `Tests/checks/pairing-sharing` runs it with swiftc, the window's `NSWindow.SharingType`
/// for each answer included (`windowSharingType`, below, which PairDeviceWindowController sets: the
/// check imports AppKit for that enum alone, and makes no window).
///
/// The pairing window is the one window Sill keeps out of what other apps see of the screen
/// (`.none`): Screen Sharing, Apple Remote Desktop and VNC apps such as Screens leave it out
/// (issues #108 and #137), so its QR code and its 12 digits stay with whoever sits at the Mac. A Mac
/// used only through them, one with no display or one at home used from afar, could then pair a
/// device over the USB cable alone. The switch, off by default, shows the window to them as any
/// window is shown (`.readOnly`, AppKit's default), whoever opened it: the Mac's user from the menu
/// or a pane, or a device by asking. A device pairs by tapping the Mac, which asks, and the window
/// that ask opens is the one read over Screen Sharing. Nothing else changes (Noah, 2026-10-19: the
/// pairing window only, as a switch): the cable notice and Sill's other windows keep AppKit's
/// default, as before, and no device streaming this Mac sees any of Sill's windows either way (the
/// Desktop stream leaves them out, and a picked window is never one of them).
///
/// `.none` was a best effort to begin with: ScreenCaptureKit is reported to ignore it from macOS
/// 15, so an app allowed to record the screen can read the code whatever this says. What it keeps
/// out is the remote viewers above. So the switch lives in UserDefaults, not beside Require pairing
/// in the keychain: it lets no device in, and only lets a remote viewer see what anyone at the Mac
/// sees.
enum PairingWindowSharing: Equatable {
    /// Left out of what other apps capture of the screen (`NSWindow.SharingType.none`).
    case hidden
    /// Captured as any window is (`NSWindow.SharingType.readOnly`).
    case shown

    /// The pairing window, opened on this Mac or by a device's ask (`byDevice`, the offer's): shown
    /// exactly while the switch is on, whoever opened it.
    static func pairingWindow(switchOn: Bool, byDevice: Bool) -> PairingWindowSharing {
        switchOn ? .shown : .hidden
    }

    /// Added to the menu's "‹device› Wants to Pair" while the window shows or can (#502, #515): with the switch
    /// off, someone watching this Mac through Screen Sharing sees the request and learns why no window shows.
    static func requestNote(switchOn: Bool) -> String? {
        switchOn ? nil : String(localized: "Hidden from screen sharing.")
    }

    // MARK: The notice in the pairing window's place (#502, #515)

    /// A plain window of Sill's right behind the pairing window while screen sharing leaves that one out
    /// (PairDeviceWindowController's `notice`): whoever is at the Mac sees the code over it, and whoever looks from afar sees
    /// this where the code would be. It carries no code. Said so that it holds whatever the pairing window shows: a code, an
    /// outcome, a pairing that has run out.
    static let noticeTitle = String(localized: "Sill’s pairing window is here")
    static let noticeLine = String(localized: "It shows on this Mac’s own screen. Screen sharing leaves it out, so its code stays with whoever is at the Mac. To see it from where you are, turn on “Show the pairing window to screen sharing” in Sill’s Settings › Devices.")

    /// Whether it is there: while the pairing window is up and hidden from screen sharing.
    static func noticeShows(windowUp: Bool, sharing: PairingWindowSharing) -> Bool { windowUp && sharing == .hidden }

    /// Its place behind the pairing window's `frame`: far enough inside it that nothing of its square corners shows past the
    /// other's round ones.
    static func noticeFrame(behind frame: CGRect) -> CGRect { frame.insetBy(dx: noticeInset, dy: noticeInset) }
    static let noticeInset: CGFloat = 16

    /// The Log's line each time the pairing window shows: on which screen, and whether screen sharing shows it (#502's log
    /// could say neither). `screen` nil: on none.
    static func shownLine(switchOn: Bool, screen: String?) -> String {
        "Pairing window: up on \(screen.map { "“\($0)”" } ?? "no screen"), "
            + (switchOn ? "and in screen sharing (Settings › Devices)." : "and left out of screen sharing (Settings › Devices).")
    }

    /// The Log's line when the switch changes, and at launch while it is on.
    static func line(on: Bool) -> String {
        on ? "Pairing window: shown to screen sharing (Settings › Devices); anyone who can see this Mac’s screen remotely can read its code."
           : "Pairing window: hidden from screen sharing (Settings › Devices)."
    }
}

#if canImport(AppKit)
extension PairingWindowSharing {
    /// What the window server is told (`NSWindow.sharingType`): `.none` hidden, so Screen Sharing,
    /// Apple Remote Desktop and VNC apps leave the window out; `.readOnly`, AppKit's default for any
    /// window, shown.
    var windowSharingType: NSWindow.SharingType {
        switch self {
        case .hidden: .none
        case .shown: .readOnly
        }
    }
}
#endif
