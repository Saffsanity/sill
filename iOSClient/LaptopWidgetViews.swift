import SwiftUI
import StreamProtocol

// MARK: - Laptop widgets (volume slider and Spotify bar)

/// Renders one laptop widget at a given size: shortcut buttons, the volume slider, or the Spotify bar.
/// `onShortcut` runs a shortcut's Mac action; volume and Spotify talk to `StreamClient` themselves.
struct LaptopWidgetContent: View {
    @ObservedObject var client: StreamClient
    let widget: LaptopWidget
    let size: CGSize
    let onShortcut: (String) -> Void

    @ViewBuilder var body: some View {
        switch widget.kind {
        case LaptopWidgetLayout.volumeKind:
            VolumeWidget(client: client, size: size)
        case LaptopWidgetLayout.spotifyKind:
            SpotifyWidget(client: client, size: size, oneCell: widget.width == 1 && widget.height == 1)
        default:
            if let shortcut = TrackpadShortcut.all.first(where: { $0.id == widget.kind }) {
                Button { onShortcut(shortcut.id) } label: {
                    VStack(spacing: 8) {
                        Image(systemName: shortcut.systemImage)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                        Text(shortcut.label)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Palette.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 8)
                    .frame(width: size.width, height: size.height)
                    .background(Palette.bar.opacity(0.9), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(shortcut.label)
            }
        }
    }
}

/// The Mac's output volume as one large slider surface: drag anywhere on the card to change the
/// volume (vertical in a taller-than-wide cell, horizontal otherwise). No separate mute button;
/// the speaker icon reflects mute and dragging unmutes (the Mac's own slider behavior), so a touch
/// that never moves sends nothing. Remote updates from the Mac show unless a finger is on it.
struct VolumeWidget: View {
    @ObservedObject var client: StreamClient
    let size: CGSize
    @State private var dragValue: Double?
    @State private var dragStart: Double?
    @State private var lastSentAt: CFTimeInterval = 0
    /// A finger is dragging it. SwiftUI lets this go for a drag it cancels too (a call, the fold), which `onEnded` never
    /// hears of: the slider stayed at the finger's last place then, deaf to the Mac.
    @GestureState private var dragging = false

    private var state: WidgetState? { client.widgetsState }
    private var vertical: Bool { size.height > size.width * 1.05 }
    private var available: Bool { state?.volume != nil }
    private var value: Double { min(1, max(0, dragValue ?? state?.volume ?? 0)) }
    private var muted: Bool { state?.muted ?? false }

    private var iconSize: CGFloat { min(22, max(12, min(size.width, size.height) * 0.18)) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let height = max(1, geo.size.height)
            ZStack {
                if vertical {
                    let top: CGFloat = 34
                    let bottom: CGFloat = 16
                    let usable = max(1, height - top - bottom)
                    let trackWidth: CGFloat = 14
                    Capsule().fill(Palette.control)
                        .frame(width: trackWidth, height: usable)
                        .position(x: width / 2, y: top + usable / 2)
                    Capsule().fill(Palette.accent.opacity(available ? 1 : 0.35))
                        .frame(width: trackWidth, height: max(trackWidth, usable * value))
                        .position(x: width / 2, y: top + usable - max(trackWidth, usable * value) / 2)
                    Circle().fill(Palette.text)
                        .frame(width: 24, height: 24)
                        .position(x: width / 2, y: top + usable * (1 - value))
                    speakerIcon
                        .position(x: width / 2, y: 18)
                } else {
                    let left: CGFloat = 34
                    let right: CGFloat = 16
                    let usable = max(1, width - left - right)
                    let trackHeight: CGFloat = 14
                    Capsule().fill(Palette.control)
                        .frame(width: usable, height: trackHeight)
                        .position(x: left + usable / 2, y: height / 2)
                    Capsule().fill(Palette.accent.opacity(available ? 1 : 0.35))
                        .frame(width: max(trackHeight, usable * value), height: trackHeight)
                        .position(x: left + max(trackHeight, usable * value) / 2, y: height / 2)
                    Circle().fill(Palette.text)
                        .frame(width: 24, height: 24)
                        .position(x: left + usable * value, y: height / 2)
                    speakerIcon
                        .position(x: 18, y: height / 2)
                }
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .updating($dragging) { _, on, _ in on = true }
                    .onChanged { gesture in
                        guard available else { return }
                        if dragStart == nil { dragStart = state?.volume ?? 0 }
                        let start = dragStart ?? 0
                        let usable: CGFloat
                        let delta: Double
                        if vertical {
                            usable = max(1, height - 34 - 16)
                            delta = Double(-gesture.translation.height / usable)
                        } else {
                            usable = max(1, width - 34 - 16)
                            delta = Double(gesture.translation.width / usable)
                        }
                        let next = min(1, max(0, start + delta))
                        dragValue = next
                        let now = CFAbsoluteTimeGetCurrent()
                        if now - lastSentAt > 0.05 {
                            lastSentAt = now
                            client.setWidgetVolume(next)
                        }
                    }
            )
        }
        .onChange(of: dragging) { _, on in if !on { dragEnded() } }
        .frame(width: size.width, height: size.height)
        .background(Palette.bar.opacity(0.9), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement()
        .accessibilityLabel("Mac volume slider")
        .accessibilityValue(available ? "\(Int((value * 100).rounded())) percent\(muted ? ", muted" : "")" : "Unavailable")
        .accessibilityHint(available ? "Drag up and down, or left and right, to change the Mac's volume" : unavailableHint)
        .accessibilityAdjustableAction { direction in
            guard available else { return }
            let step = 0.05
            switch direction {
            case .increment: client.setWidgetVolume(min(1, value + step))
            case .decrement: client.setWidgetVolume(max(0, value - step))
            @unknown default: break
            }
        }
    }

    /// Why there is nothing to drag: a Mac that knows widgets but sends no volume has an output without one (HDMI, a DAC).
    private var unavailableHint: String {
        client.hostWidgets == nil ? "Update Sill on this Mac" : "The Mac's sound output has no volume to set from here"
    }

    /// The finger left: the last value goes out, and stays shown until the Mac's own word is back.
    private func dragEnded() {
        dragStart = nil
        guard let held = dragValue else { return }
        if available { client.setWidgetVolume(held) }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            if !dragging, dragValue == held { dragValue = nil }
        }
    }

    private var speakerIcon: some View {
        Image(systemName: muted || !available ? "speaker.slash.fill" : (value < 0.02 ? "speaker.fill" : (value < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill")))
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(muted || !available ? Palette.muted : Palette.accent)
            .allowsHitTesting(false)
    }
}

/// The Spotify bar: album art, track and artist, and previous / play-pause / next controls, adapting
/// to the rectangle it spans. A 1 × 1 cell is just the cover (tap to play/pause); 2 × 1 shows cover
/// and track; 3 × 1 and larger also show the transport controls. Taller cells stack them.
struct SpotifyWidget: View {
    @ObservedObject var client: StreamClient
    let size: CGSize
    let oneCell: Bool

    private var pos: SpotifyWireState? { client.widgetsState?.spotify }
    private var status: String { pos?.status ?? Widgets.spotifyUnavailable }
    private var hasTrack: Bool { pos?.track != nil }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Group {
            if oneCell {
                coverOnly
            } else if hasTrack {
                fullContent
            } else {
                statusCard
            }
        }
        .frame(width: size.width, height: size.height)
        .background(Palette.bar.opacity(0.9), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        .clipShape(shape)
        .accessibilityElement(children: .contain)
    }

    // MARK: 1 × 1 cover

    private var coverOnly: some View {
        ZStack {
            if hasTrack {
                artwork(fill: true)
                if status == Widgets.spotifyPaused || status == Widgets.spotifyStopped {
                    Circle().fill(Palette.bar.opacity(0.65)).frame(width: 34, height: 34)
                    Image(systemName: "play.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.text)
                }
            } else {
                statusIcon("music.note")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if hasTrack { client.spotifyWidget(Widgets.playPause) } }
        .accessibilityLabel(hasTrack ? "\(pos?.track ?? "Spotify"), play or pause" : spotifyStatusWords)
        .accessibilityAddTraits(hasTrack ? .isButton : [])
    }

    // MARK: Larger cards

    private var fullContent: some View {
        let vertical = size.height > size.width * 1.15
        let artSide: CGFloat = vertical
            ? max(28, min(size.width - 24, size.height * 0.38))
            : max(28, min(size.height - 18, size.width * 0.36))
        let wide = size.width >= 290
        return Group {
            if vertical {
                VStack(alignment: .leading, spacing: 8) {
                    artwork(fill: false, side: artSide)
                    texts(wide: true)
                    Spacer(minLength: 0)
                    controls(large: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if wide {
                // Three or more cells wide: cover, track on the left, big transport controls on the right,
                // using the whole rectangle.
                HStack(spacing: 12) {
                    artwork(fill: false, side: artSide)
                    texts(wide: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    controls(large: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Two cells wide: cover beside track and a compact transport row under it.
                HStack(spacing: 10) {
                    artwork(fill: false, side: artSide)
                    VStack(alignment: .leading, spacing: 4) {
                        texts(wide: false)
                        Spacer(minLength: 0)
                        controls(large: false)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func texts(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(pos?.track ?? "Not Playing")
                .font(.system(size: wide ? 16 : 13, weight: .semibold))
                .foregroundStyle(Palette.text)
                .lineLimit(size.height > 130 ? 2 : 1)
                .minimumScaleFactor(0.75)
            if let artist = pos?.artist, !artist.isEmpty {
                Text(artist)
                    .font(.system(size: wide ? 13 : 11, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            if wide, size.height > 150, let album = pos?.album, !album.isEmpty {
                Text(album)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted.opacity(0.8))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func controls(large: Bool) -> some View {
        let spacing: CGFloat = large ? 8 : 6
        let maxByHeight = size.height - (large ? 14 : 30)
        let maxByWidth = (size.width - 24 - 2 * spacing) / 3.22
        let side = max(22, min(large ? 58 : 38, maxByHeight, maxByWidth))
        return HStack(spacing: spacing) {
            controlButton("backward.fill", label: "Previous Track", action: Widgets.previous, side: side)
            controlButton(pos?.isPlaying == true ? "pause.fill" : "play.fill",
                          label: pos?.isPlaying == true ? "Pause" : "Play",
                          action: Widgets.playPause, side: side, primary: true)
            controlButton("forward.fill", label: "Next Track", action: Widgets.next, side: side)
        }
    }

    private func controlButton(_ symbol: String, label: String, action: String, side: CGFloat, primary: Bool = false) -> some View {
        let width = primary ? side * 1.22 : side
        return Button { client.spotifyWidget(action) } label: {
            Image(systemName: symbol)
                .font(.system(size: side * (primary ? 0.46 : 0.40), weight: .bold))
                .foregroundStyle(primary ? Palette.bar : Palette.text)
                .frame(width: width, height: side)
                .background(primary ? Palette.accent : Palette.control, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func artwork(fill: Bool, side: CGFloat = 0) -> some View {
        if let urlString = pos?.artwork, let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    placeholderArt
                }
            }
            .frame(width: fill ? size.width : side, height: fill ? size.height : side)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: fill ? 0 : 10, style: .continuous))
        } else {
            placeholderArt
                .frame(width: fill ? size.width : side, height: fill ? size.height : side)
                .clipShape(RoundedRectangle(cornerRadius: fill ? 0 : 10, style: .continuous))
        }
    }

    private var placeholderArt: some View {
        ZStack {
            Palette.control
            Image(systemName: "music.note")
                .font(.system(size: oneCell ? 22 : 18, weight: .semibold))
                .foregroundStyle(Palette.accent)
        }
    }

    private var statusCard: some View {
        VStack(spacing: 5) {
            statusIcon(statusIconName)
            if size.width > 95 {
                Text(spotifyStatusWords)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(spotifyStatusWords)
    }

    private func statusIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: oneCell ? 22 : 20, weight: .semibold))
            .foregroundStyle(Palette.muted)
    }

    private var statusIconName: String {
        switch status {
        case Widgets.spotifyNotInstalled: return "arrow.down.circle"
        case Widgets.spotifyNotRunning: return "music.note"
        case Widgets.spotifyPermission: return "lock.fill"
        default: return "music.note"
        }
    }

    private var spotifyStatusWords: String {
        switch status {
        case Widgets.spotifyPlaying, Widgets.spotifyPaused, Widgets.spotifyStopped: return "Spotify"
        case Widgets.spotifyNotInstalled: return "Install Spotify on Mac"
        case Widgets.spotifyNotRunning: return "Open Spotify on Mac"
        case Widgets.spotifyPermission: return "Allow Sill to control Spotify"
        default: return "Spotify unavailable"
        }
    }
}

/// Which widgets the Mac is asked to send the state of. The deck and the layout editor over it both ask, and either may
/// come or go first, so what is sent is what the two want together.
@MainActor enum LaptopWidgetFeed {
    enum Place { case deck, editor }
    private static var wanted: [Place: Set<String>] = [:]

    static func want(_ kinds: Set<String>, for place: Place, from client: StreamClient) {
        wanted[place] = kinds
        client.setWidgetsWanted(wanted.values.reduce(into: []) { $0.formUnion($1) })
    }

    /// The kinds among `widgets` the Mac has a state for; a shortcut is only a button.
    static func kinds(of widgets: [LaptopWidget]) -> Set<String> {
        Set(widgets.map(\.kind)).intersection([LaptopWidgetLayout.volumeKind, LaptopWidgetLayout.spotifyKind])
    }
}
