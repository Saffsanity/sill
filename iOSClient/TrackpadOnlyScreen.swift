import SwiftUI
import StreamProtocol

/// Full-screen Trackpad Only mode (issue #551) with Taptic Engine haptic feedback and iPhone Duo ergonomics:
/// - **Unfolded flat (7.6") / iPad**: full Magic Trackpad-sized canvas with conservative edge/palm rejection.
/// - **Laptop pose (half-folded Duo)**: flat bottom half as dedicated haptic trackpad; angled top half holds
///   Mac status, extensible Shortcut & Control Deck (Dictation/Mic, Spotlight, Mission Control, Media/Volume,
///   persistent Keyboard toggle), optional KeyRow, and a Hinge-Adjacent Taskbar flush above the fold band
///   (structurally clear of the 40 pt `.division` crease and immune to #663 keyboard occlusion).
/// - **Book pose**: controls & hint split cleanly off the vertical crease.
/// - **Folded cover (5.4") / upright phone**: compact one-handed layout respecting the camera column.
struct TrackpadOnlyScreen: View {
    @ObservedObject var client: StreamClient
    @Environment(\.duoEnvironment) private var duoEnv
    @Environment(\.scenePhase) private var scenePhase

    @State private var latched: KeyModifiers = []
    @State private var locked: KeyModifiers = []
    @State private var keyboardShown = false
    @State private var keyRowShown = true
    @State private var settingsOpen = false
    @State private var overlay = InputOverlayProxy()
    /// This phone's own laptop-pose widget layout (empty: use the Mac's Trackpad Shortcuts).
    @AppStorage(LaptopWidgetLayout.storageKey) private var widgetLayoutRaw = ""
    private let haptics = TrackpadHaptics()

    var body: some View {
        GeometryReader { geo in
            let posture = DuoPosture.read(geo, duoEnv)
            let fold = posture.info(in: geo.size)
            let pose = posture.pose(geo.size)
            let coverCol = DuoPosture.coverColumn(pose, trailingInset: geo.safeAreaInsets.trailing)
            let layout = TrackpadOnlyLayout(
                size: geo.size,
                safeTop: geo.safeAreaInsets.top,
                safeBottom: geo.safeAreaInsets.bottom,
                coverColumn: coverCol,
                fold: fold,
                keyboardTop: nil,
                keyRowVisible: keyRowShown
            )
            let metrics: PortraitMetrics = TrackpadOnlyMode.wideKeys(width: geo.size.width) ? .regular : .compact
            let widgets = laptopWidgets
            let needsWidgetFeed = layout.arrangement == .laptop && widgets.contains {
                $0.kind == LaptopWidgetLayout.volumeKind || $0.kind == LaptopWidgetLayout.spotifyKind
            }

            ZStack(alignment: .topLeading) {
                Palette.trackpad.ignoresSafeArea()

                // Hidden input proxy that hosts the software keyboard and hardware keyboard focus.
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
                    .frame(width: 1, height: 1)
                    .opacity(0.001)
                    .accessibilityHidden(true)

                // Dedicated haptic trackpad canvas, positioned per Duo posture.
                trackpadCanvas(layout: layout)
                    .frame(width: layout.trackpad.width, height: layout.trackpad.height)
                    .position(x: layout.trackpad.midX, y: layout.trackpad.midY)

                // Top header (split off vertical crease in Book pose).
                headerOverlay(layout: layout)

                // Laptop pose: extensible Shortcut & Control Deck + Hinge-Adjacent Taskbar above the fold.
                if layout.arrangement == .laptop {
                    if let deck = layout.shortcutDeck {
                        shortcutDeckView(deck: deck, widgets: widgets)
                            .frame(width: deck.width, height: deck.height)
                            .position(x: deck.midX, y: deck.midY)
                    }
                    if let taskbar = layout.hingeTaskbar {
                        hingeTaskbarView
                            .frame(width: taskbar.width, height: taskbar.height)
                            .position(x: taskbar.midX, y: taskbar.midY)
                    }
                }

                // Key row (in upper half for laptop pose; bottom/lifted elsewhere).
                if let keyRect = layout.keyRow {
                    KeyRow(metrics: metrics, keys: TrackpadOnlyMode.wideKeys(width: keyRect.width) ? .full : .phone,
                           latched: $latched, locked: $locked, keyboardShown: keyboardShown,
                           send: { client.sendInput($0) },
                           toggleKeyboard: { toggleKeyboard() },
                           showSpotlight: true)
                        .frame(width: keyRect.width, height: keyRect.height)
                        .position(x: keyRect.midX, y: keyRect.midY)
                }

                // Subtle bottom/pad hint (kept off vertical crease in Book pose).
                if !keyboardShown, layout.hintFrame.width > 120 {
                    Text(TrackpadOnlyMode.hint)
                        .font(.footnote)
                        .foregroundStyle(Palette.muted.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .frame(width: layout.hintFrame.width)
                        .position(x: layout.hintFrame.midX, y: layout.hintFrame.midY)
                        .allowsHitTesting(false)
                }

                // Floating file transfer / recording notices if active.
                if FileChip.shows(client) || client.recordingNote != nil {
                    VStack(spacing: 8) {
                        if FileChip.shows(client) { FileChip(client: client) }
                        if let note = client.recordingNote { RecordingNoteView(note: note) }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, layout.header.maxY + 8)
                }
                // Whole-screen Settings pane in the view hierarchy so it respects Duo's fold (`SettingsPane.Layout`).
                if settingsOpen {
                    HostSettingsPanel(client: client, close: { settingsOpen = false }, bottomInset: geo.safeAreaInsets.bottom)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .transition(.opacity)
                }
            }
            .duoStatusBar(posture, size: geo.size)
            .duoFold(posture, size: geo.size, screen: "trackpad-only")
            .onChange(of: needsWidgetFeed, initial: true) { _, on in client.setWidgetsWanted(on) }
        }
        .ignoresSafeArea(edges: .bottom)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { client.stopTrackpadBluetooth() }
        }
        .onDisappear {
            client.stopTrackpadBluetooth()
            client.setWidgetsWanted(false)
        }
    }

    // MARK: - Trackpad Canvas

    private func trackpadCanvas(layout: TrackpadOnlyLayout) -> some View {
        let shape = RoundedRectangle(cornerRadius: layout.arrangement == .laptop ? 22 : 16, style: .continuous)
        let surface = client.trackpadBluetoothSurface
        let bluetooth = client.trackpadBluetoothState.ownsPointer
        return ZStack {
            Palette.trackpad
            TrackpadDots().allowsHitTesting(false)
            TrackpadView(send: { event in
                             if surface == client.trackpadBluetoothSurface { client.sendInput(event) }
                             else if case .key(_, false, _) = event { client.sendInput(event) }
                         },
                         setPointer: { _ in },
                         feed: { (nil, 0) },
                         onFingers: { _ in },
                         // A modifier chord crosses two routes during the trial, so the pad itself only clicks.
                         latched: bluetooth ? [] : latched,
                         onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                         locked: bluetooth ? [] : locked,
                         sendGesture: { gesture, fingers in
                             surface == client.trackpadBluetoothSurface && client.sendGesture(gesture, fingers: fingers)
                         },
                         pictureless: true,
                         macDisplayWidth: CGFloat(client.settings.host?.pointerDisplayWidth ?? Double(TrackpadMacTracking.fallbackWidth)),
                         edgeInset: layout.edgeInset)
                .id(surface)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(layout.arrangement == .laptop ? 0.10 : 0.06), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(client.macName) trackpad")
        .accessibilityHint("Drag to move pointer, tap to click, two-finger tap to right-click, two-finger drag to scroll.")
        .accessibilityAction(named: Text("Primary Click")) {
            haptics.play(.leftClick)
            client.sendInput(.pointer(.leftDown, x: 0.5, y: 0.5))
            client.sendInput(.pointer(.leftUp, x: 0.5, y: 0.5))
        }
        .accessibilityAction(named: Text("Secondary Click")) {
            haptics.play(.rightClick)
            client.sendInput(.pointer(.rightDown, x: 0.5, y: 0.5))
            client.sendInput(.pointer(.rightUp, x: 0.5, y: 0.5))
        }
        .accessibilityAction(named: Text(keyboardShown ? "Hide Keyboard" : "Show Keyboard")) { toggleKeyboard() }
        .accessibilityAction(named: Text(TrackpadOnlyMode.showPicture)) { client.setTrackpadOnly(false) }
        .accessibilityAction(named: Text("Settings")) { settingsOpen = true }
        .accessibilityAction(named: Text("Disconnect")) { client.disconnect() }
        .overlay(alignment: .topTrailing) {
            if client.canTryTrackpadBluetooth {
                bluetoothControl
                    .padding(12)
            }
        }
    }

    private var bluetoothControl: some View {
        let state = client.trackpadBluetoothState
        let title: String = switch state {
        case .off, .failed: "Try Bluetooth"
        case .connecting: "Connecting Bluetooth…"
        case .active: "Bluetooth On"
        }
        return VStack(alignment: .trailing, spacing: 5) {
            Button {
                if state.ownsPointer { client.stopTrackpadBluetooth() }
                else { client.startTrackpadBluetooth() }
            } label: {
                HStack(spacing: 7) {
                    if state == .connecting { ProgressView().controlSize(.small) }
                    Text(title)
                    if state.ownsPointer { Image(systemName: "xmark").accessibilityHidden(true) }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(state == .active ? Palette.accent : Palette.text)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Palette.control, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint(state.ownsPointer ? "Stops the Bluetooth input trial" : "Uses Bluetooth for trackpad input")
            if case .failed(let reason) = state {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(Palette.text)
                    .padding(8)
                    .background(Palette.bar, in: RoundedRectangle(cornerRadius: 8))
                    .frame(maxWidth: 250, alignment: .trailing)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Header

    @ViewBuilder
    private func headerOverlay(layout: TrackpadOnlyLayout) -> some View {
        if layout.arrangement == .book, let left = layout.leadingHeader, let right = layout.trailingHeader {
            statusTitle
                .frame(width: left.width, height: left.height, alignment: .leading)
                .position(x: left.midX, y: left.midY)
            trailingControls(compact: false)
                .frame(width: right.width, height: right.height, alignment: .trailing)
                .position(x: right.midX, y: right.midY)
        } else {
            HStack(spacing: 8) {
                statusTitle
                Spacer(minLength: 4)
                trailingControls(compact: layout.arrangement == .cover)
            }
            .frame(width: layout.header.width, height: layout.header.height)
            .position(x: layout.header.midX, y: layout.header.midY)
        }
    }

    private var statusTitle: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(client.lockShade == nil ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(TrackpadOnlyMode.line(mac: client.macName, shade: client.lockShade))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .allowsHitTesting(false)
    }

    private func trailingControls(compact: Bool) -> some View {
        HStack(spacing: 8) {
            // Persistent Keyboard toggle — always reachable independently of UIKit keyboard timing (#663).
            Button { toggleKeyboard() } label: {
                Image(systemName: keyboardShown ? "keyboard.chevron.compact.down" : "keyboard")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(keyboardShown ? Palette.accent : Palette.text)
                    .frame(width: 40, height: 40)
                    .background(keyboardShown ? Palette.controlOpen : Palette.control, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(keyboardShown ? "Hide Keyboard" : "Show Keyboard")

            Button {
                haptics.play(.keyTap)
                keyRowShown.toggle()
            } label: {
                Image(systemName: "command")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(keyRowShown ? Palette.accent : Palette.muted)
                    .frame(width: 40, height: 40)
                    .background(keyRowShown ? Palette.controlOpen : Palette.control, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(keyRowShown ? "Hide Modifier Keys" : "Show Modifier Keys")

            Button { settingsOpen = true } label: {
                Image(systemName: "gearshape")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.text)
                    .frame(width: 40, height: 40)
                    .background(Palette.control, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")

            Button { client.setTrackpadOnly(false) } label: {
                if compact {
                    Image(systemName: "display")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.text)
                        .frame(width: 40, height: 40)
                        .background(Palette.control, in: Circle())
                } else {
                    Label(TrackpadOnlyMode.showPicture, systemImage: "display")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(Palette.control, in: Capsule())
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(TrackpadOnlyMode.showPicture)
        }
    }

    // MARK: - Laptop Pose: Extensible Shortcut & Control Deck (synced live from Sill for Mac Settings)

    private var activeShortcuts: [TrackpadShortcut] {
        TrackpadShortcut.resolved(client.settings.host?.trackpadDeck)
    }

    /// This phone's laptop widgets: its saved layout (migrating the old 15-slot format) when it has
    /// one, otherwise the Mac's Trackpad Shortcuts selection as 1 × 1 widgets in order.
    private var laptopWidgets: [LaptopWidget] {
        let valid = Set(TrackpadShortcut.all.map(\.id) + [LaptopWidgetLayout.volumeKind, LaptopWidgetLayout.spotifyKind])
        let fallback = LaptopWidgetLayout.filled(activeShortcuts.map(\.id))
        return (LaptopWidgetLayout.decoded(widgetLayoutRaw) ?? fallback).resolved(valid: valid).widgets
    }

    private func shortcutDeckView(deck: CGRect, widgets: [LaptopWidget]) -> some View {
        let columns = TrackpadOnlyLayout.laptopDeckColumns
        let rows = TrackpadOnlyLayout.laptopDeckRows
        let spacing = TrackpadOnlyLayout.laptopDeckSpacing
        let cell = layoutCell(deck: deck, columns: columns, rows: rows, spacing: spacing)
        return ZStack(alignment: .topLeading) {
            ForEach(widgets) { widget in
                let w = CGFloat(widget.width) * cell.width + CGFloat(widget.width - 1) * spacing
                let h = CGFloat(widget.height) * cell.height + CGFloat(widget.height - 1) * spacing
                laptopWidgetView(widget, size: CGSize(width: w, height: h))
                    .frame(width: w, height: h)
                    .position(x: CGFloat(widget.column) * (cell.width + spacing) + w / 2,
                              y: CGFloat(widget.row) * (cell.height + spacing) + h / 2)
            }
        }
        .frame(width: deck.width, height: deck.height, alignment: .topLeading)
    }

    private func layoutCell(deck: CGRect, columns: Int, rows: Int, spacing: CGFloat) -> CGSize {
        CGSize(
            width: max(0, (deck.width - CGFloat(columns - 1) * spacing) / CGFloat(columns)),
            height: max(0, (deck.height - CGFloat(rows - 1) * spacing) / CGFloat(rows))
        )
    }

    private func laptopWidgetView(_ widget: LaptopWidget, size: CGSize) -> some View {
        LaptopWidgetContent(client: client, widget: widget, size: size) { triggerShortcut($0) }
    }

    private func triggerShortcut(_ id: String) {
        haptics.play(.keyTap)
        switch id {
        case "dictation":
            client.sendInput(.specialKey(name: SpecialKey.dictation.rawValue, modifiers: 0))
        case "spotlight":
            client.sendInput(.specialKey(name: SpecialKey.spotlight.rawValue, modifiers: 0))
        case "missionControl":
            client.sendInput(.specialKey(name: SpecialKey.missionControl.rawValue, modifiers: 0))
        case "showDesktop":
            _ = client.sendGesture(.spread, fingers: 4)
        case "appSwitcher":
            KeyChord.press(0x2B, with: .command).forEach { client.sendInput($0) }
        case "playPause":
            client.sendInput(.specialKey(name: SpecialKey.playPause.rawValue, modifiers: 0))
        case "mute":
            client.sendInput(.specialKey(name: SpecialKey.mute.rawValue, modifiers: 0))
        case "volumeDown":
            client.sendInput(.specialKey(name: SpecialKey.volumeDown.rawValue, modifiers: 0))
        case "volumeUp":
            client.sendInput(.specialKey(name: SpecialKey.volumeUp.rawValue, modifiers: 0))
        case "brightnessDown":
            client.sendInput(.specialKey(name: SpecialKey.brightnessDown.rawValue, modifiers: 0))
        case "brightnessUp":
            client.sendInput(.specialKey(name: SpecialKey.brightnessUp.rawValue, modifiers: 0))
        case "screenshot":
            // ⇧⌘5 opens macOS Screenshot toolbar.
            KeyChord.press(0x22, with: [.command, .shift]).forEach { client.sendInput($0) }
        case "copy":
            KeyChord.press(0x06, with: .command).forEach { client.sendInput($0) }
        case "paste":
            KeyChord.press(0x19, with: .command).forEach { client.sendInput($0) }
        case "undo":
            KeyChord.press(0x1D, with: .command).forEach { client.sendInput($0) }
        case "lockScreen":
            // ⌃⌘Q locks macOS screen.
            KeyChord.press(0x14, with: [.command, .control]).forEach { client.sendInput($0) }
        default:
            break
        }
    }

    // MARK: - Laptop Pose: Hinge-Adjacent Taskbar / Quick-Switcher (switches Mac windows without leaving Trackpad Only)

    private var hingeTaskbarView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                taskbarPill(title: "Switch App", systemImage: "square.stack.3d.up") {
                    haptics.play(.keyTap)
                    KeyChord.press(0x2B, with: .command).forEach { client.sendInput($0) }
                }
                taskbarPill(title: "Desktop", systemImage: "macwindow") {
                    haptics.play(.keyTap)
                    _ = client.sendGesture(.spread, fingers: 4)
                }
                ForEach(client.orderedWindows.prefix(10)) { window in
                    taskbarPill(title: window.appName, systemImage: "macwindow.on.rectangle") {
                        haptics.play(.keyTap)
                        // Focus/raise the app window directly on the Mac while staying in Trackpad Only mode.
                        client.command(.focus, window: window.id)
                    }
                }
            }
            .padding(.horizontal, 6)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.bar.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func taskbarPill(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(Palette.control, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func toggleKeyboard() {
        haptics.play(.keyTap)
        overlay.toggleKeyboard()
    }
}

/// Trackpad Only's switch, widths and copy.
enum TrackpadOnlyMode {
    static let key = "Sill.trackpadOnly"
    static var stored: Bool { UserDefaults.standard.bool(forKey: key) }

    static func wideKeys(width: CGFloat) -> Bool { width >= 600 }

    static let title = "Trackpad Only"
    static let connectAction = "Use as Trackpad"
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
/// the speaker icon reflects mute and dragging unmutes (the Mac's own slider behavior). Remote
/// updates from the Mac show unless a finger is on it.
struct VolumeWidget: View {
    @ObservedObject var client: StreamClient
    let size: CGSize
    @State private var dragValue: Double?
    @State private var dragStart: Double?
    @State private var lastSentAt: CFTimeInterval = 0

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
                DragGesture(minimumDistance: 0)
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
                    .onEnded { _ in
                        dragStart = nil
                        guard available, let final = dragValue else { return }
                        client.setWidgetVolume(final)
                        let held = final
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(450))
                            if dragValue == held { dragValue = nil }
                        }
                    }
            )
        }
        .frame(width: size.width, height: size.height)
        .background(Palette.bar.opacity(0.9), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement()
        .accessibilityLabel("Mac volume slider")
        .accessibilityValue(available ? "\(Int((value * 100).rounded())) percent\(muted ? ", muted" : "")" : "Unavailable")
        .accessibilityHint(available ? "Drag up and down, or left and right, to change the Mac's volume" : "Update Sill on this Mac")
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

// MARK: - Laptop Widget Layout editor (Settings → Touch and Trackpad, iPhone Duo only)

private struct WidgetResize: Equatable {
    let kind: String
    let width: Int
    let height: Int
}

/// Builds the laptop-pose 5 × 3 widget grid: move/swap widgets (tap or drag), resize with the
/// selected widget's corner handle, add shortcut / Volume / Spotify widgets from the catalog, and
/// see a live preview of the whole laptop screen (header, deck, key row, hinge taskbar, trackpad).
/// Saved only on this phone (`LaptopWidgetLayout.storageKey`); falls back to the Mac's Trackpad
/// Shortcuts until edited. Shown only on an iPhone Duo and applied only in laptop pose.
struct LaptopWidgetEditor: View {
    @ObservedObject var client: StreamClient
    let back: () -> Void
    let done: () -> Void

    @Environment(\.duoFold) private var duoFold
    @AppStorage(LaptopWidgetLayout.storageKey) private var layoutRaw = ""
    @State private var selected: String?
    @State private var hint: String?
    @State private var dragKind: String?
    @State private var dragOffset: CGSize = .zero
    @State private var resizing: WidgetResize?

    private let catalog = TrackpadShortcut.all
    private let extraKinds = [LaptopWidgetLayout.volumeKind, LaptopWidgetLayout.spotifyKind]

    private var validKinds: Set<String> { Set(catalog.map(\.id) + extraKinds) }

    private var fallback: [String] {
        TrackpadShortcut.resolved(client.settings.host?.trackpadDeck).map(\.id)
    }

    private var layout: LaptopWidgetLayout {
        let base = LaptopWidgetLayout.decoded(layoutRaw) ?? LaptopWidgetLayout.filled(fallback)
        return base.resolved(valid: validKinds)
    }

    /// The layout as shown while a corner resize drag is under way (last valid size).
    private var displayedLayout: LaptopWidgetLayout {
        guard let r = resizing else { return layout }
        var next = layout
        return next.resize(r.kind, width: r.width, height: r.height) ? next : layout
    }

    private var previewLayout: TrackpadOnlyLayout {
        TrackpadOnlyLayout(
            size: CGSize(width: 669, height: 951),
            fold: .known(CGRect(x: 0, y: 455.5, width: 669, height: 40)),
            keyRowVisible: true
        )
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let insets = geo.safeAreaInsets
            ZStack(alignment: .topLeading) {
                Palette.bar.ignoresSafeArea()
                if let band = duoFold.horizontalBand,
                   band.minY >= SettingsPane.minPage, size.height - band.maxY >= SettingsPane.minPage {
                    laptopBody(size: size, band: band, insets: insets)
                } else if let band = duoFold.verticalBand,
                          band.minX >= SettingsPane.minColumn, size.width - band.maxX >= SettingsPane.minColumn {
                    bookBody(size: size, band: band, insets: insets)
                } else {
                    singleBody(size: size, insets: insets)
                }
            }
        }
        .background(Palette.bar.ignoresSafeArea())
        .tint(Palette.accent)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { back() }
    }

    // MARK: Layout around the Duo's fold

    private func laptopBody(size: CGSize, band: CGRect, insets: EdgeInsets) -> some View {
        let content = min(max(0, size.width - 2 * SettingsPane.margin), 600)
        let pageMargin = max(SettingsPane.margin, (size.width - content) / 2)
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                header(margin: pageMargin + SettingsPane.Layout.headerInset)
                preview
                    .padding(.horizontal, pageMargin)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: size.width, height: band.minY, alignment: .top)

            ScrollView(.vertical, showsIndicators: false) {
                editorContent(width: content)
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.horizontal, SettingsPane.margin)
                    .padding(.top, 12)
                    .padding(.bottom, max(16, insets.bottom))
            }
            .scrollDisabled(dragKind != nil || resizing != nil)
            .frame(width: size.width, height: size.height - band.maxY)
            .offset(y: band.maxY)
        }
    }

    private func bookBody(size: CGSize, band: CGRect, insets: EdgeInsets) -> some View {
        let page = size.width - band.maxX
        let content = min(max(0, page - 2 * SettingsPane.margin), 600)
        let pageMargin = max(SettingsPane.margin, (page - content) / 2)
        return HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                header(margin: pageMargin + SettingsPane.Layout.headerInset)
                preview
                    .padding(.horizontal, pageMargin)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: band.minX, height: size.height, alignment: .top)

            ScrollView(.vertical, showsIndicators: false) {
                editorContent(width: content)
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.horizontal, SettingsPane.margin)
                    .padding(.top, 16)
                    .padding(.bottom, max(16, insets.bottom))
            }
            .scrollDisabled(dragKind != nil || resizing != nil)
            .frame(width: page, height: size.height)
        }
    }

    private func singleBody(size: CGSize, insets: EdgeInsets) -> some View {
        let content = min(max(0, size.width - 2 * SettingsPane.margin), 600)
        let pageMargin = max(SettingsPane.margin, (size.width - content) / 2)
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                header(margin: pageMargin + SettingsPane.Layout.headerInset)
                preview
                    .padding(.horizontal, pageMargin)
                    .frame(maxWidth: .infinity)
                    .frame(height: min(430, max(220, size.height * 0.42)))
                editorContent(width: content)
                    .frame(maxWidth: .infinity)
            }
            .padding(.bottom, max(16, insets.bottom))
        }
        .scrollDisabled(dragKind != nil || resizing != nil)
    }

    // MARK: Header

    private func header(margin: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Button(action: back) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.body.weight(.semibold))
                        Text("Touch and Trackpad")
                    }
                    .padding(.vertical, 11)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
                }
                .padding(.vertical, -11)
                .padding(.horizontal, -4)
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accent)
                .font(.body)
                .accessibilityLabel("Touch and Trackpad")
                .accessibilityHint(SettingsMenus.backHint)
                .keyboardShortcut("[", modifiers: .command)

                Spacer(minLength: 8)

                Button(action: done) {
                    Text("Done")
                        .font(.body.weight(.semibold))
                        .padding(.vertical, 11)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                }
                .padding(.vertical, -11)
                .padding(.horizontal, -4)
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accent)
                .keyboardShortcut(.cancelAction)
            }
            Text("Laptop Widget Layout")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Palette.text)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, margin)
        .padding(.top, 16)
        .padding(.bottom, 4)
    }

    // MARK: Live preview

    private var preview: some View {
        let base = CGSize(width: 669, height: 951)
        return GeometryReader { geo in
            let scale = min(geo.size.width / base.width, geo.size.height / base.height)
            LaptopWidgetPreview(client: client, layout: previewLayout, widgets: displayedLayout.widgets)
                .frame(width: base.width, height: base.height)
                .scaleEffect(scale, anchor: .center)
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
        .aspectRatio(base.width / base.height, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of Trackpad Only in laptop pose")
        .accessibilityValue("\(displayedLayout.widgets.count) widgets placed")
    }

    // MARK: Editor

    private func editorContent(width: CGFloat) -> some View {
        // Same horizontal inset as Settings' rows (`rowFrame`'s 14 pt) so the text lines up with the
        // rest of the settings pages.
        let inner = max(0, width - 28)
        return VStack(alignment: .leading, spacing: 14) {
            editorGrid(width: inner)
            catalogSection
            footnote
            Button { resetDefaults() } label: {
                Text("Reset to Mac Shortcuts")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(Palette.control, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Uses the shortcuts chosen in Sill for Mac")
        }
        .frame(width: inner, alignment: .leading)
        .padding(.horizontal, 14)
        .frame(width: width, alignment: .leading)
    }

    private func editorGrid(width: CGFloat) -> some View {
        let spacing = TrackpadOnlyLayout.laptopDeckSpacing
        let columns = LaptopWidgetLayout.columns
        let rows = LaptopWidgetLayout.rows
        let cellW = max(40, (width - CGFloat(columns - 1) * spacing) / CGFloat(columns))
        let cellH = max(40, cellW * 0.8)
        let gridH = CGFloat(rows) * cellH + CGFloat(rows - 1) * spacing
        let shown = displayedLayout
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Widgets")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if selected != nil {
                    Button("Remove") { removeSelected() }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .buttonStyle(.plain)
                }
            }
            ZStack(alignment: .topLeading) {
                ForEach(0..<LaptopWidgetLayout.slotCount, id: \.self) { index in
                    let col = index % columns
                    let row = index / columns
                    Button { tapEmptyCell(column: col, row: row) } label: {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Palette.bar.opacity(0.55))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Palette.muted.opacity(0.16), lineWidth: 1))
                            .frame(width: cellW, height: cellH)
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .position(x: CGFloat(col) * (cellW + spacing) + cellW / 2,
                              y: CGFloat(row) * (cellH + spacing) + cellH / 2)
                    .accessibilityLabel("Empty cell, row \(row + 1), column \(col + 1)")
                    .accessibilityHint(selected == nil ? "Select a widget first" : "Moves the selected widget here")
                }
                ForEach(shown.widgets) { widget in
                    editorCard(widget, cellW: cellW, cellH: cellH, spacing: spacing)
                }
            }
            .frame(width: width, height: gridH, alignment: .topLeading)
            .coordinateSpace(name: "widgetGrid")

            if let hint {
                Text(hint)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(selected == nil
                     ? "Tap a widget to select it, drag to move it, or tap an empty cell after selecting to move it there."
                     : "Drag the blue corner to resize. Tap an empty cell to move, tap another widget to swap, or tap this widget again to remove it.")
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: width, alignment: .leading)
    }

    private func editorCard(_ widget: LaptopWidget, cellW: CGFloat, cellH: CGFloat, spacing: CGFloat) -> some View {
        let frameW = CGFloat(widget.width) * cellW + CGFloat(widget.width - 1) * spacing
        let frameH = CGFloat(widget.height) * cellH + CGFloat(widget.height - 1) * spacing
        let centerX = CGFloat(widget.column) * (cellW + spacing) + frameW / 2
        let centerY = CGFloat(widget.row) * (cellH + spacing) + frameH / 2
        let isSelected = selected == widget.kind
        let isDragging = dragKind == widget.kind
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return ZStack {
            LaptopWidgetContent(client: client, widget: widget,
                                size: CGSize(width: frameW, height: frameH),
                                onShortcut: { _ in })
                .allowsHitTesting(false)
        }
        .frame(width: frameW, height: frameH)
        .clipShape(shape)
        .overlay {
            if isSelected { shape.strokeBorder(Palette.accent.opacity(0.7), lineWidth: 2) }
        }
        .overlay {
            if isSelected {
                // A thick stroke following the card's own corner radius, masked to the bottom-right
                // so it sits exactly on the widget's edge (half its width extends outside it).
                shape.stroke(Palette.accent, lineWidth: 8)
                    .mask(alignment: .bottomTrailing) { Rectangle().frame(width: 48, height: 48) }
                    .allowsHitTesting(false)
            }
        }
        .contentShape(shape)
        .gesture(cardGesture(widget, cellW: cellW, cellH: cellH, spacing: spacing))
        // Overlays are attached before `.position`, so they stay anchored to this widget's corner
        // rather than the grid's (which put the resize grip at the grid's bottom-right, unmovable).
        .overlay(alignment: .bottomTrailing) {
            if isSelected { resizeHandle(widget, cellW: cellW, cellH: cellH, spacing: spacing) }
        }
        .position(x: centerX, y: centerY)
        .offset(isDragging ? dragOffset : .zero)
        .scaleEffect(isDragging ? 1.04 : 1)
        .shadow(color: .black.opacity(isDragging ? 0.35 : 0), radius: isDragging ? 10 : 0, y: isDragging ? 4 : 0)
        .zIndex(isDragging || resizing?.kind == widget.kind ? 2 : (isSelected ? 1 : 0))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(widgetName(widget.kind)), row \(widget.row + 1), column \(widget.column + 1), \(widget.width) by \(widget.height) cells")
        .accessibilityHint(isSelected ? "Selected. Drag the blue corner to resize, or tap an empty cell to move it." : "Tap to select, drag to move.")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Remove") { selected = widget.kind; removeSelected() }
    }

    private func resizeHandle(_ widget: LaptopWidget, cellW: CGFloat, cellH: CGFloat, spacing: CGFloat) -> some View {
        Color.clear
            .frame(width: 52, height: 52)
            .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("widgetGrid"))
                .onChanged { value in
                    guard let base = layout.widget(widget.kind) else { return }
                    let dw = Int((value.translation.width / (cellW + spacing)).rounded())
                    let dh = Int((value.translation.height / (cellH + spacing)).rounded())
                    let w = max(1, min(LaptopWidgetLayout.columns - base.column, base.width + dw))
                    let h = max(1, min(LaptopWidgetLayout.rows - base.row, base.height + dh))
                    var test = layout
                    if test.resize(widget.kind, width: w, height: h) {
                        resizing = WidgetResize(kind: widget.kind, width: w, height: h)
                    }
                }
                .onEnded { _ in
                    let r = resizing
                    resizing = nil
                    guard let r else { return }
                    var next = layout
                    if next.resize(widget.kind, width: r.width, height: r.height) {
                        commit(next, select: widget.kind)
                    }
                }
        )
        .accessibilityLabel("Resize \(widgetName(widget.kind))")
        .accessibilityHint("Drag the blue corner to change its cells")
    }

    /// Tap selects or moves; drag moves in the named grid space (stable, so it neither fights the
    /// scroll view nor feeds its own offset back into the translation).
    private func cardGesture(_ widget: LaptopWidget, cellW: CGFloat, cellH: CGFloat, spacing: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named("widgetGrid"))
            .onChanged { value in
                guard resizing == nil else { return }
                dragKind = widget.kind
                dragOffset = value.translation
            }
            .onEnded { value in
                guard resizing == nil, dragKind == widget.kind, let base = layout.widget(widget.kind) else {
                    dragKind = nil
                    dragOffset = .zero
                    return
                }
                let dc = Int((value.translation.width / (cellW + spacing)).rounded())
                let dr = Int((value.translation.height / (cellH + spacing)).rounded())
                let col = min(max(0, base.column + dc), LaptopWidgetLayout.columns - base.width)
                let row = min(max(0, base.row + dr), LaptopWidgetLayout.rows - base.height)
                dragKind = nil
                dragOffset = .zero
                guard col != base.column || row != base.row else { return }
                var next = layout
                if next.move(widget.kind, toColumn: col, row: row) {
                    commit(next, select: widget.kind)
                } else {
                    hint = "No room there — move or shrink what is in the way."
                }
            }
            .exclusively(before: TapGesture().onEnded { tapWidget(widget.kind) })
    }

    // MARK: Catalog and footnotes

    private var catalogSection: some View {
        let placed = Set(layout.widgets.map(\.kind))
        return VStack(alignment: .leading, spacing: 12) {
            catalogGroup(title: "Widgets", kinds: extraKinds, placed: placed)
            catalogGroup(title: "Shortcuts", kinds: catalog.map(\.id), placed: placed)
        }
    }

    private func catalogGroup(title: String, kinds: [String], placed: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.muted)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(kinds, id: \.self) { kind in
                    let on = placed.contains(kind)
                    Button { addWidget(kind) } label: {
                        HStack(spacing: 7) {
                            Image(systemName: widgetIcon(kind))
                                .foregroundStyle(Palette.accent)
                            Text(widgetName(kind))
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            if on {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Palette.accent)
                                    .accessibilityHidden(true)
                            }
                        }
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 40)
                        .background(on ? Palette.controlOpen : Palette.control,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(widgetName(kind))
                    .accessibilityValue(on ? "Placed" : "")
                    .accessibilityHint(on ? "Selects its cell" : "Adds it to the grid")
                }
            }
        }
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Saved on this device only, so each phone keeps its own layout. Applies only to Trackpad Only in laptop pose on this iPhone Duo.")
            Text("Reset returns to the shortcuts chosen in Sill for Mac → Settings → General → Trackpad Shortcuts.")
        }
        .font(.footnote)
        .foregroundStyle(Palette.muted)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func widgetName(_ kind: String) -> String {
        switch kind {
        case LaptopWidgetLayout.volumeKind: return "Volume"
        case LaptopWidgetLayout.spotifyKind: return "Spotify"
        default: return catalog.first { $0.id == kind }?.label ?? kind
        }
    }

    private func widgetIcon(_ kind: String) -> String {
        switch kind {
        case LaptopWidgetLayout.volumeKind: return "speaker.wave.2.fill"
        case LaptopWidgetLayout.spotifyKind: return "music.note"
        default: return catalog.first { $0.id == kind }?.systemImage ?? "questionmark"
        }
    }

    // MARK: Actions

    private func commit(_ next: LaptopWidgetLayout, select: String?) {
        layoutRaw = next.encoded() ?? ""
        selected = select
        hint = nil
        client.noteAction()
    }

    private func tapWidget(_ kind: String) {
        guard layout.widget(kind) != nil else { return }
        // Tapping the selected widget again deselects it, and deselecting removes it as asked.
        if selected == kind {
            var next = layout
            next.remove(kind)
            commit(next, select: nil)
            return
        }
        guard let held = selected, let target = layout.widget(kind) else {
            selected = kind
            hint = nil
            return
        }
        var next = layout
        if next.move(held, toColumn: target.column, row: target.row) {
            commit(next, select: held)
        } else {
            hint = "No room to move \(widgetName(held)) onto \(widgetName(kind)). Drag to move it, or make room first."
            selected = kind
        }
    }

    private func tapEmptyCell(column: Int, row: Int) {
        guard let held = selected, let widget = layout.widget(held) else { return }
        let col = min(max(0, column), LaptopWidgetLayout.columns - widget.width)
        let dr = min(max(0, row), LaptopWidgetLayout.rows - widget.height)
        if col == widget.column && dr == widget.row { return }
        var next = layout
        if next.move(held, toColumn: col, row: dr) {
            commit(next, select: held)
        } else {
            hint = "No room there — move or shrink what is in the way."
        }
    }

    private func addWidget(_ kind: String) {
        if let existing = layout.widget(kind) {
            selected = kind
            hint = "\(widgetName(kind)) is already on the grid, at row \(existing.row + 1), column \(existing.column + 1)."
            return
        }
        var next = layout
        if let index = next.add(kind) {
            commit(next, select: next.widgets[index].kind)
            if kind == LaptopWidgetLayout.spotifyKind, let added = next.widgets.first(where: { $0.kind == kind }), added.width < 3 {
                hint = "No 3-cell run was free, so Spotify went in \(added.width) × \(added.height). Drag it or resize it for the full bar."
            }
        } else {
            hint = "The \(LaptopWidgetLayout.columns) × \(LaptopWidgetLayout.rows) grid is full. Remove or shrink a widget first."
        }
    }

    private func removeSelected() {
        guard let held = selected else { return }
        var next = layout
        next.remove(held)
        commit(next, select: nil)
    }

    private func resetDefaults() {
        layoutRaw = ""
        selected = nil
        resizing = nil
        dragKind = nil
        dragOffset = .zero
        hint = nil
        client.noteAction()
    }
}

/// A scaled-down, read-only rendering of the whole laptop-pose screen so the editor shows how the
/// arrangement will look, trackpad included. Geometry comes from `TrackpadOnlyLayout` with the
/// Duo's 669 × 951 laptop-pose size and fold band; widgets render through the real widget views,
/// disabled for hit testing.
private struct LaptopWidgetPreview: View {
    @ObservedObject var client: StreamClient
    let layout: TrackpadOnlyLayout
    let widgets: [LaptopWidget]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Palette.trackpad

            headerMock
                .frame(width: layout.header.width, height: layout.header.height, alignment: .leading)
                .position(x: layout.header.midX, y: layout.header.midY)

            if let deck = layout.shortcutDeck, let cell = layout.shortcutDeckCell {
                let spacing = TrackpadOnlyLayout.laptopDeckSpacing
                ForEach(widgets) { widget in
                    let w = CGFloat(widget.width) * cell.width + CGFloat(widget.width - 1) * spacing
                    let h = CGFloat(widget.height) * cell.height + CGFloat(widget.height - 1) * spacing
                    LaptopWidgetContent(client: client, widget: widget,
                                        size: CGSize(width: w, height: h),
                                        onShortcut: { _ in })
                        .allowsHitTesting(false)
                        .frame(width: w, height: h)
                        .position(x: deck.minX + CGFloat(widget.column) * (cell.width + spacing) + w / 2,
                                  y: deck.minY + CGFloat(widget.row) * (cell.height + spacing) + h / 2)
                }
            }

            if let key = layout.keyRow {
                keyRowMock
                    .frame(width: key.width, height: key.height)
                    .position(x: key.midX, y: key.midY)
            }

            if let taskbar = layout.hingeTaskbar {
                taskbarMock
                    .frame(width: taskbar.width, height: taskbar.height)
                    .position(x: taskbar.midX, y: taskbar.midY)
            }

            let trackpad = layout.trackpad
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Palette.trackpad)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                .frame(width: trackpad.width, height: trackpad.height)
                .position(x: trackpad.midX, y: trackpad.midY)

            Text(TrackpadOnlyMode.hint)
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted.opacity(0.8))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: layout.hintFrame.width, height: layout.hintFrame.height)
                .position(x: layout.hintFrame.midX, y: layout.hintFrame.midY)
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }

    private var headerMock: some View {
        HStack(spacing: 6) {
            Circle().fill(Color.green).frame(width: 5, height: 5)
            Capsule().fill(Palette.text.opacity(0.85)).frame(width: 70, height: 7)
            Spacer(minLength: 2)
            ForEach(0..<3, id: \.self) { _ in
                Circle().fill(Palette.control).frame(width: 20, height: 20)
            }
            Capsule().fill(Palette.control).frame(width: 52, height: 20)
        }
    }

    private var keyRowMock: some View {
        HStack(spacing: 4) {
            ForEach(0..<8, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Palette.control)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(Palette.bar.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var taskbarMock: some View {
        HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { index in
                Capsule()
                    .fill(Palette.control)
                    .frame(width: index == 0 ? 70 : 54, height: 26)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.bar.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }
}
