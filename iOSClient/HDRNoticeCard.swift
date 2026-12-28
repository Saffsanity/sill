import SwiftUI
import UIKit
import StreamProtocol

/// Whether this device's screen shows HDR (HDRDevices): said to every Mac in the hello, and what the row in Settings
/// needs. Read on the main thread as the client is made and as Sill comes back in front, since the hello goes out from any.
enum HDRScreen {
    private static let lock = NSLock()
    private static var known = false

    /// As last looked. Any thread.
    static var shows: Bool { lock.withLock { known } }

    /// Looks at the device: its model, and for one this build does not know its own screen (`UIScreen.main`), never a display
    /// plugged into it, on which Sill's window may be. Main thread.
    static func look() {
        var now = HDRDevices.shows(model: model, room: Double(UIScreen.main.potentialEDRHeadroom))
        #if DEBUG
        // `-SillHDRScreen 1|0` (docs/BUILD-AND-RUN.md): the simulator's screen shows none, so a photo of the row and a session
        // with a test host say it for one run.
        if let raw = UserDefaults.standard.string(forKey: "SillHDRScreen") { now = raw == "1" }
        #endif
        lock.withLock { known = now }
    }

    /// "iPhone19,4". None in the simulator, whose screen shows no HDR whatever it stands for.
    private static var model: String {
        #if targetEnvironment(simulator)
        return ""
        #else
        return ClientStatsReporter.hardwareIdentifier
        #endif
    }

    /// How many times ordinary white `screen` goes to now, and at most, as iOS says it, for Stats for Nerds: the first falls as
    /// the brightness slider goes up. nil for a screen that says none.
    static func room(of screen: UIScreen?) -> (now: Double, most: Double)? {
        guard let screen, screen.potentialEDRHeadroom > 1 else { return nil }
        return (Double(screen.currentEDRHeadroom), Double(screen.potentialEDRHeadroom))
    }
}

/// The notice when the Mac's encoder can't hold the stream's rate in HDR (HDRNotice; Noah, 2026-12-22: "Give the user a
/// notification … and offer the levers you described"): what is wrong, the three ways out, each the setting of the same name
/// for every device, and a close button. On the trackpad upright, so the picture stays clear, else in the picture's corner
/// (StreamScreen). The same three are Settings' callout (HostSettingsPanel) for as long as the Mac says it.
struct HDRNoticeCard: View {
    let mac: String
    /// The stream's rate now, about how many of them the encoder holds, and the levers that would change something.
    let rate: Int
    let about: Int
    let levers: [HDRLever]
    let choose: (HDRLever) -> Void
    let close: () -> Void

    static let widest: CGFloat = 440
    static let inPicture: CGFloat = 340

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(HDRWords.noticeTitle(rate: rate)).fontWeight(.semibold).foregroundStyle(Palette.text)
                    .padding(.trailing, 36)
                Text(HDRWords.noticeBody(mac: mac, about: about)).foregroundStyle(Palette.barLabel)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 2)
            .padding(.top, 3)
            .accessibilityElement(children: .combine)
            HDRLeverButtons(rate: rate, levers: levers, choose: choose)
        }
        .noticeCard(close: close, label: HDRWords.close)
    }
}

extension View {
    /// The shape of a small card with an X in its corner: the HDR notice, and what a tap on Touch Mode's badge opens (BadgeCard). The words
    /// at its top keep 36 clear for the X. `ground`: how much of what is under it its ground hides.
    func noticeCard(largest: DynamicTypeSize = .accessibility1, ground: Double = 0.95, close: @escaping () -> Void, label: String) -> some View {
        font(.footnote)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.bar.opacity(ground)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
            .overlay(alignment: .topTrailing) {
                Button(action: close) {
                    Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Palette.barLabel)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Palette.control))
                        .frame(width: 44, height: 44)           // a finger's room around it
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
            }
            .shadow(color: .black.opacity(0.5), radius: 15, y: 8)
            .dynamicTypeSize(...largest)
            .accessibilityElement(children: .contain)
    }
}

/// The levers as buttons, one under another, for the notice and Settings' callout.
struct HDRLeverButtons: View {
    let rate: Int
    let levers: [HDRLever]
    var leading = false
    let choose: (HDRLever) -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(levers, id: \.self) { lever in
                Button { choose(lever) } label: {
                    Text(HDRWords.lever(lever, rate: rate))
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(leading ? .leading : .center)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: leading ? .leading : .center)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Palette.control))
            }
        }
    }
}
