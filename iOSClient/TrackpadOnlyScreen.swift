import StreamProtocol
import SwiftUI

/// Trackpad Only (issue #551): the whole screen is the Mac's trackpad, with the key row and the keyboard, and no
/// picture is asked for, decoded or shown: a remote for a Mac whose own screen the person is looking at, a TV
/// across the room. The pad sends how far the finger moved (`InputEvent.nudge`), never a place in a picture: the
/// pointer is the Mac's own, on whichever of its displays it is.
///
/// `StreamClient.trackpadOnly` says when it shows: this device's switch (`TrackpadOnlyMode.key`) while the Mac
/// takes it (`WindowList.trackpad`). ContentView shows this in the stream screen's place, so nothing of the
/// picture's (its display view, viewport, zoom, Picture in Picture) is on screen meanwhile.
struct TrackpadOnlyScreen: View {
    @ObservedObject var client: StreamClient
    @State private var overlay = InputOverlayProxy()
    @State private var keyboardShown = false
    @State private var latched: KeyModifiers = []
    @State private var locked: KeyModifiers = []
    /// An outside sill://pair link's confirmation covers the pad, as it covers the stream.
    @State private var pairing = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // To the screen's edges, the pad too, but above the software keyboard: the key row rides on it.
                surface.ignoresSafeArea(.container)
                controls(TrackpadOnlyMode.wideKeys(width: geo.size.width) ? .regular : .compact)
                // A sibling drawn last, so it takes the touches over the pad's UIKit view (StreamScreen).
                if pairing || client.pendingLink != nil {
                    PairingOverlay(client: client, scannerMode: CodeScanner.currentMode, close: { pairing = false })
                }
            }
        }
        .environment(\.macTakesPinch, PinchRouting.macTakes(client.hostPinch))
        // A stroke may begin or end at any edge: the first swipe there is the pad's, the second the system's.
        .background { Color.clear.statusBarHidden(true) }
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear {
            let proxy = overlay
            client.onCaretMayMove = { [weak proxy] in proxy?.caretMayHaveMoved() }
            if client.pendingLink != nil { pair() }
        }
        .onChange(of: client.pendingLink) { _, link in if link != nil { pair() } }
        .onReceive(HardwareKeyboardMonitor.shared.$attached) { overlay.update(attached: $0) }
        .onChange(of: pairing, initial: true) { _, on in overlay.update(takers: on ? [.pairing] : []) }
    }

    private func pair() {
        overlay.setKeyboard(shown: false)
        pairing = true
    }

    /// The well and its dots, the input view under the pad, which owns the keyboard (the software one and a
    /// hardware one) and has no picture to touch, and the pad.
    private var surface: some View {
        ZStack {
            Palette.trackpad
            TrackpadDots().allowsHitTesting(false)
            InputOverlay(videoSize: .zero,
                         send: { client.sendInput($0) },
                         setOwnPointer: { _, _ in },
                         proxy: overlay,
                         isKeyboardShown: $keyboardShown,
                         latchedModifiers: latched,
                         lockedModifiers: locked,
                         onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                         sendGesture: { client.sendGesture($0, fingers: $1) },
                         pen: client.penLink,
                         macRepeatsKeys: { KeyTyping.macRepeats(keyRepeat: client.hostKeyRepeat) },
                         macTakesPinch: { PinchRouting.macTakes(client.hostPinch) },
                         macHasISOKeys: { ISOKeys.macHasThem(keyRepeat: client.hostKeyRepeat) },
                         readZoom: { StreamZoom() },
                         writeZoom: { _ in })
                .accessibilityHidden(true)
            TrackpadView(send: { client.sendInput($0) },
                         setPointer: { _ in },
                         feed: { (nil, 0) },
                         onFingers: { _ in },
                         latched: latched,
                         onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                         locked: locked,
                         sendGesture: { client.sendGesture($0, fingers: $1) },
                         pictureless: true)
        }
    }

    private func controls(_ metrics: PortraitMetrics) -> some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Text(TrackpadOnlyMode.line(mac: client.macName, shade: client.lockShade))
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
                    .padding(.top, 10)
                    .allowsHitTesting(false)
                Spacer(minLength: 0)
                Button { client.setTrackpadOnly(false) } label: {
                    Label(TrackpadOnlyMode.showPicture, systemImage: "display")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Palette.control, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            if FileChip.shows(client) { FileChip(client: client) }
            // A recording ends as the picture does (`setTrackpadOnly`): whether it was saved is said here.
            if let note = client.recordingNote { RecordingNoteView(note: note) }
            Spacer(minLength: 0)
            if !keyboardShown {
                Text(TrackpadOnlyMode.hint)
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .allowsHitTesting(false)
            }
            KeyRow(metrics: metrics, keys: .full, latched: $latched, locked: $locked, keyboardShown: keyboardShown,
                   send: { client.sendInput($0) },
                   toggleKeyboard: { overlay.toggleKeyboard() },
                   showSpotlight: true)
        }
        .padding(.horizontal, metrics.padSide)
        .padding(.vertical, 10)
    }
}

/// Trackpad Only's switch, widths and words.
enum TrackpadOnlyMode {
    /// This device's switch: off unless turned on. The Mac is told on each connection (kind 51), never asked to
    /// remember it.
    static let key = "Sill.trackpadOnly"
    static var stored: Bool { UserDefaults.standard.bool(forKey: key) }

    /// Twelve caps in one row where a half's are (600 pt, ScreenLayout's threshold); under it, six and six.
    static func wideKeys(width: CGFloat) -> Bool { width >= 600 }

    static let title = "Trackpad Only"
    static let showPicture = "Show Picture"
    static let hint = "Drag to move the pointer. Tap to click, two fingers to scroll."

    static func line(mac: String, shade: LockedMac.Shade?) -> String {
        guard let shade, shade != .unlocking else { return mac }
        return LockedMac.title(mac: mac, shade: shade)
    }

    static func footnote(mac: String, device: String, macTakes: Bool) -> String {
        macTakes ? "Turns this \(device) into a trackpad and keyboard for \(mac), with no picture: for when you can see \(mac)’s own screen, such as on a TV."
                 : "Update Sill on \(mac) to use this \(device) as its trackpad with no picture."
    }
}
