import Combine
import UIKit
import StreamProtocol

// MARK: - Client stats reporter

/// Sends what this device sees (fps, frame age, RTT) to the host once a second while connected,
/// so the Mac's log carries the device-side numbers. Created once by `ContentView`, next to the
/// app's `StreamClient`; runs in Release too, since it costs one tiny message a second.
///
/// Each report is one second the client closed (`StreamClient.linkStats`), sent as it closes. It
/// has no timer of its own: a second timer drifting against the client's would now and then send
/// a second twice or skip one. The client closes seconds only while connected, so nothing is sent
/// between sessions and nothing ticks in the background.
///
/// Holds the client weakly: the client is owned by `ContentView`'s `@StateObject`, and the sink
/// only captures `self` weakly, so nothing here keeps anything alive. Main thread.
final class ClientStatsReporter: ObservableObject {
    private weak var client: StreamClient?
    private var subscription: AnyCancellable?
    /// What Sill had used of the processor at the last report (`ClientStats.cpu`).
    private var used: ProcessorUse?

    /// Idempotent: `onAppear` can fire more than once.
    func attach(to client: StreamClient) {
        guard self.client !== client else { return }
        self.client = client
        subscription = client.linkSecond.$stats
            .compactMap { $0 }   // nil is "not measured yet" or a teardown, never a report
            .sink { [weak self] stats in self?.report(stats) }
    }

    /// The wire keeps its first four fields for older hosts: medians there, -1 for a second without
    /// a sample; the maxima ride in the optional fields that only newer hosts read.
    private func report(_ s: StreamClient.LinkStats) {
        guard let client, client.connected else { return }
        var stats = ClientStats(fps: s.fps,
                                frameAgeMs: s.frameAge?.median ?? -1,
                                rttMs: s.rtt?.median ?? -1,
                                device: Self.deviceName,
                                frameAgeMaxMs: s.frameAge?.max ?? -1,
                                rttMaxMs: s.rtt?.max ?? -1,
                                audioBehindMs: s.soundBehindMs,
                                audioLate: s.soundLate,
                                // True from the light until the movie is closed, left out otherwise (#284): the Mac's
                                // menu and log say this device records (RecordingNotice). Display only.
                                recording: RecordingPolicy.recordingField(RecordingPolicy.reports(client.recording.phase)),
                                // This device's own name, only on a session pinned to a saved Mac's key (docs/names-plan.md):
                                // a name changed during a session reaches the Mac within a second.
                                name: CustomDeviceName.sent(stored: UserDefaults.standard.string(forKey: CustomDeviceName.key),
                                                            pinned: client.sessionPinnedMacID != nil))
        // Share Camera's second, once the camera has run this session (StreamClient+Camera).
        client.cameraStatsFields(&stats)
        // A line for the Mac's log (StreamClient.noteForMac), to a paired Mac alone.
        stats.note = client.takeNoteForMac()
        // The picture between arriving and this screen (FramePace.Second), for the Mac's log: only what is known, and
        // nothing for a second without a frame.
        if let pace = s.pace, pace.handed > 0 {
            stats.shown = pace.shown
            stats.screenHz = pace.screen
            stats.overtaken = pace.overtaken
            stats.showMs = pace.toShown.map { Int($0.typical.rounded()) }
            stats.showMaxMs = pace.toShown.map { Int($0.worst.rounded()) }
            if let even = pace.even, let longest = even.longest {       // the picture ran
                stats.repeats = even.repeats
                stats.macSkips = even.macs
                stats.longestMs = Int(longest.rounded())
                stats.held = even.held
            }
        }
        // What Sill costs this device: since the last report, unless that is a session ago.
        let use = ProcessorUse.now()
        stats.cpu = use?.percent(since: used, within: 3).map { ($0 * 10).rounded() / 10 }
        used = use
        // The app icon, which only a session's Settings change: the Mac's menu bar can match it (issue #495).
        stats.appIcon = AppIconNow.name
        // The few apps the widgets show for this Mac, while their icons are small (SharpIcons).
        stats.sharpIcons = client.iconsToSharpen()
        client.send(.clientStats, payload: Wire.encode(stats))
    }

    /// What a pairing request names this device (kind 19): its own name in Sill (`Sill.customDeviceName`), else
    /// iOS's, which is "iPad" or "iPhone" on iOS 16 and later (issue #118, PR #199; CustomDeviceName).
    static var plainDeviceName: String {
        CustomDeviceName.pairingName(stored: UserDefaults.standard.string(forKey: CustomDeviceName.key),
                                     system: UIDevice.current.name)
    }

    /// "iPad (iPad14,1)": the model description a hello and every stats report carry as `device`, from the model
    /// word and the hardware identifier, never from a name (the name goes in `name`, to paired Macs alone), so a
    /// Mac's device word and card symbol keep working, older Macs too.
    static let deviceName: String = CustomDeviceName.modelDescription(word: UIDevice.current.model, identifier: hardwareIdentifier)

    /// "iPad14,1", or "iPad16,6 simulator": also what a pairing request gives as the model.
    static var hardwareIdentifier: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return "\(simulated) simulator"
        }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }
}

// MARK: - HUD (DEBUG only)

#if DEBUG
/// The on-screen readout: "58 fps · age 9/24 ms · rtt 7/80 ms · 3024×1898 · sound 62" in a
/// translucent capsule at the display view's top-right; each pair is the last second's median/max, "–"
/// for a second without a sample, and the last is how far the Mac's sound trailed the picture, while it
/// plays. Only built when launched with `-SillHUD 1`; never in Release.
/// Purely visual: it never takes a touch, so input still reaches the overlay underneath the stream.
final class DiagnosticsHUDView: UIView {
    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: "SillHUD") }

    private static let inset: CGFloat = 8
    private static let padding = UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)

    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = UIColor.black.withAlphaComponent(0.55)
        layer.cornerCurve = .continuous
        label.isUserInteractionEnabled = false
        label.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        label.textColor = .white
        label.numberOfLines = 1
        addSubview(label)
        update(stats: nil, videoSize: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// `stats` nil: no second measured yet.
    func update(stats: StreamClient.LinkStats?, videoSize: CGSize) {
        let size = videoSize == .zero ? "no video" : "\(Int(videoSize.width))×\(Int(videoSize.height))"
        let sound = stats?.soundBehindMs.flatMap { $0 >= 0 ? " · sound \($0)" : nil } ?? ""
        label.text = "\(stats?.fps ?? 0) fps · age \(Self.text(stats?.frameAge)) · rtt \(Self.text(stats?.rtt)) · \(size)\(sound)"
        superview?.setNeedsLayout()
    }

    /// "9/24 ms" (median/max) or "–".
    private static func text(_ spread: StreamClient.MedianMax?) -> String {
        guard let spread else { return "–" }
        return "\(spread.median)/\(spread.max) ms"
    }

    /// Called from the host view's `layoutSubviews`: pin to the top-right corner of `bounds`.
    /// `scale`: the picture's zoom, which scales the display view this sits in; `bounds` is then the part
    /// of it on screen (StreamZoom.visibleRect), and the readout keeps its size and its corner of the pane.
    func place(in bounds: CGRect, scale: CGFloat = 1) {
        let text = label.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        let p = Self.padding
        let size = CGSize(width: ceil(text.width) + p.left + p.right, height: ceil(text.height) + p.top + p.bottom)
        let s = max(1, scale)
        transform = s > 1 ? CGAffineTransform(scaleX: 1 / s, y: 1 / s) : .identity
        self.bounds = CGRect(origin: .zero, size: size)
        center = CGPoint(x: bounds.maxX - (Self.inset + size.width / 2) / s, y: bounds.minY + (Self.inset + size.height / 2) / s)
        label.frame = CGRect(x: p.left, y: p.top, width: ceil(text.width), height: ceil(text.height))
        layer.cornerRadius = size.height / 2
    }
}
#endif
