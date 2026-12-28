import SwiftUI
import StreamProtocol

/// Full-screen Trackpad Only mode (issue #551) with Taptic Engine haptic feedback and iPhone Duo ergonomics:
/// - **Unfolded flat (7.6") / iPad**: the whole screen is the trackpad.
/// - **Laptop pose (half-folded Duo)**: the flat bottom half is the trackpad; the top half holds the Mac's
///   name, this phone's own widgets (LaptopWidgetLayout) and the key row, and a 64 pt taskbar is centred in the
///   crease. The software keyboard comes over the trackpad and moves none of them (#663).
/// - **Book pose**: the controls are split off the vertical crease.
/// - **Folded cover (5.4") / upright phone**: compact, beside the camera's column.
///
/// What it shows is laid out by `TrackpadOnlyLayout`; what the Mac's keyboard and text fields need of any screen
/// with an input view is `StreamInputWiring`'s, shared with StreamScreen.
struct TrackpadOnlyScreen: View {
    @ObservedObject var client: StreamClient
    @ObservedObject private var keyboardFrame = KeyboardFrameMonitor.shared
    @Environment(\.duoEnvironment) private var duoEnv
    @Environment(\.scenePhase) private var scenePhase

    @State private var latched: KeyModifiers = []
    @State private var locked: KeyModifiers = []
    @State private var keyboardShown = false
    @State private var keyRowShown = true
    @State private var settingsOpen = false
    /// The keyboard was up as Settings took it down: it comes back with Done.
    @State private var keyboardBeforeSettings = false
    /// Pair This iPhone…, or an outside sill://pair link: held open, as StreamScreen's (`openLinkOverlay`).
    @State private var pairingOverlay = false
    @State private var overlay = InputOverlayProxy()
    @State private var switcher = SwitcherHoldLink()
    /// This phone's own laptop-pose widget layout (empty: use the Mac's Trackpad Shortcuts).
    @AppStorage(LaptopWidgetLayout.storageKey) private var widgetLayoutRaw = ""
    private var haptics: TrackpadHaptics { .shared }

    private var takers: Set<HardwareKeyboardPolicy.Taker> {
        var takers: Set<HardwareKeyboardPolicy.Taker> = []
        if settingsOpen { takers.insert(.settings) }
        if pairingOverlay { takers.insert(.pairing) }
        return takers
    }

    var body: some View {
        // Two readers: the inner one runs to the screen's bottom edge, and a reader that ignores an edge reports no inset
        // there, so the outer one says how high the home indicator is (without the keyboard, which is `keyboardTop`'s).
        GeometryReader { safe in
            screen(bottomInset: safe.safeAreaInsets.bottom)
                .ignoresSafeArea(edges: .bottom)
        }
        .ignoresSafeArea(.keyboard)
        .modifier(StreamInputWiring(client: client, overlay: overlay, takers: takers, latched: $latched, locked: $locked))
        .onAppear {
            switcher.send = { [weak client] in client?.sendInput($0) }
            // A link that came in before this connection did waits here now.
            if client.pendingLink != nil { openLinkOverlay() }
        }
        .onChange(of: client.pendingLink) { _, link in if link != nil { openLinkOverlay() } }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { switcher.release() }
            if phase == .background { client.stopTrackpadBluetooth() }
        }
        // ⌘ and the click that ends it would go by two routes: neither side of the change keeps it.
        .onChange(of: client.trackpadBluetoothSurface) { _, _ in switcher.release() }
        .onDisappear {
            switcher.release()
            client.stopTrackpadBluetooth()
            LaptopWidgetFeed.want([], for: .deck, from: client)
        }
    }

    private func screen(bottomInset: CGFloat) -> some View {
        GeometryReader { geo in
            let posture = DuoPosture.read(geo, duoEnv)
            let layout = TrackpadOnlyLayout(
                size: geo.size,
                safeBottom: bottomInset,
                fold: posture.info(in: geo.size),
                keyboardTop: keyboardTop(geo, posture: posture),
                keyRowVisible: keyRowShown
            )
            let metrics: PortraitMetrics = TrackpadOnlyMode.wideKeys(width: geo.size.width) ? .regular : .compact
            let widgets = laptopWidgets
            let feed = layout.arrangement == .laptop ? LaptopWidgetFeed.kinds(of: widgets) : []
            let covered = settingsOpen || pairingOverlay

            ZStack(alignment: .topLeading) {
                Palette.trackpad.ignoresSafeArea()

                controls(layout: layout, metrics: metrics, widgets: widgets)
                    .allowsHitTesting(!covered)
                    .accessibilityHidden(covered)

                // Whole-screen Settings pane in the view hierarchy so it respects Duo's fold (`SettingsPane.Layout`).
                if settingsOpen {
                    HostSettingsPanel(client: client, close: { closeSettings(restoreKeyboard: true) },
                                      pairThisDevice: openPairingOverlay, bottomInset: bottomInset)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .transition(.opacity.lettingGo)
                }
                if pairingOverlay {
                    PairingOverlay(client: client, scannerMode: CodeScanner.currentMode,
                                   close: { withAnimation(.easeOut(duration: 0.2)) { pairingOverlay = false } })
                        .transition(.opacity.lettingGo)
                }
            }
            .duoStatusBar(posture, size: geo.size)
            .duoFold(posture, size: geo.size, screen: "trackpad-only")
            .onChange(of: feed, initial: true) { _, kinds in LaptopWidgetFeed.want(kinds, for: .deck, from: client) }
        }
    }

    /// Where the software keyboard begins in this reader's space, while the person's is up; nil while none is. In the
    /// laptop pose nothing moves for it (TrackpadOnlyLayout).
    private func keyboardTop(_ geo: GeometryProxy, posture: DuoPosture) -> CGFloat? {
        guard keyboardShown else { return nil }
        let origin = geo.frame(in: .global).origin
        func here(_ frame: CGRect?) -> CGRect? { frame?.offsetBy(dx: -origin.x, dy: -origin.y) }
        return DuoPane.glass(reported: here(keyboardFrame.frame), read: here(keyboardFrame.read), lastFlat: keyboardFrame.lastFlat,
                             size: geo.size, fold: posture.info(in: geo.size), band: posture.foldBand(in: geo.size), controlsTop: 0)?.top
    }

    /// Everything Settings and the pairing overlay cover.
    @ViewBuilder private func controls(layout: TrackpadOnlyLayout, metrics: PortraitMetrics, widgets: [LaptopWidget]) -> some View {
        // What the key row latched rides a click or a character only while the row shows it (ModifierLock.carried).
        let latchedNow = ModifierLock.carried(latched, keyRowOnScreen: layout.keyRow != nil)
        let lockedNow = ModifierLock.carried(locked, keyRowOnScreen: layout.keyRow != nil)

        // Hidden input proxy that hosts the software keyboard and hardware keyboard focus.
        InputOverlay(videoSize: .zero,
                     send: { sendKeys($0) },
                     setOwnPointer: { _, _ in },
                     proxy: overlay,
                     isKeyboardShown: $keyboardShown,
                     latchedModifiers: latchedNow,
                     lockedModifiers: lockedNow,
                     onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                     sendGesture: { client.sendGesture($0, fingers: $1) },
                     pen: client.penLink,
                     dictatedBreaks: client.dictatedBreakLink,
                     macRepeatsKeys: { KeyTyping.macRepeats(keyRepeat: client.hostKeyRepeat) },
                     macTakesPinch: { PinchRouting.macTakes(client.hostPinch) },
                     macHasISOKeys: { ISOKeys.macHasThem(keyRepeat: client.hostKeyRepeat) },
                     macHasLanguageKeys: { LanguageKeys.macHasThem(keyRepeat: client.hostKeyRepeat) },
                     macSwitching: { client.macSwitching },
                     readZoom: { StreamZoom() },
                     writeZoom: { _ in })
            .frame(width: 1, height: 1)
            .opacity(0.001)
            .accessibilityHidden(true)

        // Dedicated haptic trackpad canvas, positioned per Duo posture.
        trackpadCanvas(layout: layout, latched: latchedNow, locked: lockedNow)
            .frame(width: layout.trackpad.width, height: layout.trackpad.height)
            .position(x: layout.trackpad.midX, y: layout.trackpad.midY)

        // Top header (split off vertical crease in Book pose).
        headerOverlay(layout: layout)

        // Laptop pose: the widgets, and the taskbar in the crease.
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

        // Key row (in upper half for laptop pose; bottom/lifted elsewhere).
        if let keyRect = layout.keyRow {
            KeyRow(metrics: metrics, keys: TrackpadOnlyMode.wideKeys(width: keyRect.width) ? .full : .phone,
                   latched: $latched, locked: $locked, keyboardShown: keyboardShown,
                   send: { sendKeys($0) },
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
    }

    // MARK: - What covers it, and the keyboard

    /// Settings takes the keyboard down, as StreamScreen's does: keys typed there are not the Mac's, and Esc is its Done.
    private func openSettings() {
        guard !settingsOpen else { return }
        switcher.release()
        keyboardBeforeSettings = keyboardShown
        overlay.setKeyboard(shown: false)
        withAnimation(.easeOut(duration: 0.2)) { settingsOpen = true }
    }

    private func closeSettings(restoreKeyboard: Bool) {
        guard settingsOpen else { return }
        withAnimation(.easeOut(duration: 0.2)) { settingsOpen = false }
        if restoreKeyboard, keyboardBeforeSettings { overlay.setKeyboard(shown: true) }
        keyboardBeforeSettings = false
    }

    private func putAwayForOverlay() {
        switcher.release()
        closeSettings(restoreKeyboard: false)
        overlay.setKeyboard(shown: false)
    }

    /// Pair This iPhone… (StreamScreen's `openPairingOverlay`): what an earlier pairing left goes first.
    private func openPairingOverlay() {
        putAwayForOverlay()
        client.cancelPairing()
        withAnimation(.easeOut(duration: 0.2)) { pairingOverlay = true }
    }

    /// An outside link to confirm (StreamScreen's `openLinkOverlay`): a pairing still running is left alone.
    private func openLinkOverlay() {
        putAwayForOverlay()
        if !pairingOverlay {
            switch client.pairing {
            case .working, .idle: break
            case .failed, .paired: client.pairing = .idle
            }
        }
        withAnimation(.easeOut(duration: 0.2)) { pairingOverlay = true }
    }

    // MARK: - What goes to the Mac

    /// The pad's events. Those of a surface that Bluetooth's trial has replaced only let go of what it held: a key, a
    /// button or a scroll left open there would stay so on the Mac.
    private func sendPad(_ event: InputEvent, from surface: Int) {
        guard surface == client.trackpadBluetoothSurface || Self.letsGo(event) else { return }
        switcher.input()
        client.sendInput(event)
    }

    private static func letsGo(_ event: InputEvent) -> Bool {
        switch event {
        case .key(_, let down, _): return !down
        case .pointer(let action, _, _): return action == .leftUp || action == .rightUp
        case .scrollGesture(let phase, _, _): return phase == .ended || phase == .momentumEnded
        case .magnify(let phase, _, _, _): return phase == .ended
        case .rotate(let phase, _, _, _): return phase == .ended
        default: return false
        }
    }

    /// The keyboard's and the key row's: a key ends the app switcher first, as it would be a ⌘ shortcut under its ⌘.
    /// Escape goes under it, which closes the switcher with no app picked.
    private func sendKeys(_ event: InputEvent) {
        guard switcher.holding else { client.sendInput(event); return }
        if case .key(HIDKey.escape, let down, let modifiers) = event {
            client.sendInput(.key(hidUsage: HIDKey.escape, down: down, modifiers: modifiers | KeyModifiers.command.rawValue))
            if !down { switcher.release() }
        } else {
            switcher.release()
            client.sendInput(event)
        }
    }

    /// VoiceOver's clicks, where the pointer is.
    private func click(_ down: PointerAction, _ up: PointerAction, _ haptic: TrackpadHapticPolicy.Event) {
        haptics.play(haptic)
        client.sendInput(.pointer(down, x: 0.5, y: 0.5))
        client.sendInput(.pointer(up, x: 0.5, y: 0.5))
        switcher.clicked(byBluetooth: client.trackpadBluetoothState.ownsPointer)
    }

    private func leave(_ how: () -> Void) {
        switcher.release()          // while there is still a session to send it in
        how()
    }

    // MARK: - Trackpad Canvas

    private func trackpadCanvas(layout: TrackpadOnlyLayout, latched latchedNow: KeyModifiers, locked lockedNow: KeyModifiers) -> some View {
        let shape = RoundedRectangle(cornerRadius: layout.arrangement == .laptop ? 22 : 16, style: .continuous)
        let surface = client.trackpadBluetoothSurface
        let bluetooth = client.trackpadBluetoothState.ownsPointer
        return ZStack {
            Palette.trackpad
            TrackpadDots().allowsHitTesting(false)
            TrackpadView(send: { sendPad($0, from: surface) },
                         setPointer: { _ in },
                         feed: { (nil, 0) },
                         onFingers: { _ in },
                         // A modifier chord crosses two routes during the trial, so the pad itself only clicks.
                         latched: bluetooth ? [] : latchedNow,
                         onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                         locked: bluetooth ? [] : lockedNow,
                         sendGesture: { gesture, fingers in
                             surface == client.trackpadBluetoothSurface && client.sendGesture(gesture, fingers: fingers)
                         },
                         pictureless: true,
                         macDisplayWidth: CGFloat(client.settings.host?.pointerDisplayWidth ?? Double(TrackpadMacTracking.fallbackWidth)),
                         edgeInset: layout.edgeInset,
                         onClick: { switcher.clicked(byBluetooth: bluetooth) })
                .id(surface)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(layout.arrangement == .laptop ? 0.10 : 0.06), lineWidth: 1))
        // One element of its own: as a container of none, VoiceOver never came to it, nor to its actions.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(client.macName) trackpad")
        .accessibilityHint("Drag to move pointer, tap to click, two-finger tap to right-click, two-finger drag to scroll.")
        .accessibilityAction { click(.leftDown, .leftUp, .leftClick) }
        .accessibilityAction(named: Text("Primary Click")) { click(.leftDown, .leftUp, .leftClick) }
        .accessibilityAction(named: Text("Secondary Click")) { click(.rightDown, .rightUp, .rightClick) }
        .accessibilityAction(named: Text(keyboardShown ? "Hide Keyboard" : "Show Keyboard")) { toggleKeyboard() }
        .accessibilityAction(named: Text(TrackpadOnlyMode.showPicture)) { leave { client.setTrackpadOnly(false) } }
        .accessibilityAction(named: Text("Settings")) { openSettings() }
        .accessibilityAction(named: Text("Disconnect")) { leave { client.disconnect() } }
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
                if state.underWay { client.stopTrackpadBluetooth() }
                else { client.startTrackpadBluetooth() }
            } label: {
                HStack(spacing: 7) {
                    if state == .connecting { ProgressView().controlSize(.small) }
                    Text(title)
                    if state.underWay { Image(systemName: "xmark").accessibilityHidden(true) }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(state == .active ? Palette.accent : Palette.text)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Palette.control, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint(state.underWay ? "Stops the Bluetooth input trial" : "Uses Bluetooth for trackpad input")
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

            Button { openSettings() } label: {
                Image(systemName: "gearshape")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.text)
                    .frame(width: 40, height: 40)
                    .background(Palette.control, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")

            Button { leave { client.setTrackpadOnly(false) } } label: {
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

    // MARK: - Laptop Pose: the widget deck (this phone's own layout, else Sill for Mac's Trackpad Shortcuts)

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
        let grid = LaptopWidgetGrid(size: deck.size)
        return ZStack(alignment: .topLeading) {
            ForEach(widgets) { widget in
                let frame = grid.frame(widget)
                LaptopWidgetContent(client: client, widget: widget, size: frame.size) { triggerShortcut($0) }
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
            }
        }
        .frame(width: deck.width, height: deck.height, alignment: .topLeading)
    }

    private func triggerShortcut(_ id: String) {
        haptics.play(.keyTap)
        if id != "appSwitcher" { switcher.release() }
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
            switcher.press()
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

    // MARK: - Laptop Pose: the taskbar in the crease (switches Mac windows without leaving Trackpad Only)

    private var hingeTaskbarView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                taskbarPill(title: "Switch App", systemImage: "square.stack.3d.up") {
                    triggerShortcut("appSwitcher")
                }
                taskbarPill(title: "Desktop", systemImage: "macwindow") {
                    triggerShortcut("showDesktop")
                }
                ForEach(client.orderedWindows.prefix(10)) { window in
                    taskbarPill(title: window.appName, systemImage: "macwindow.on.rectangle") {
                        haptics.play(.keyTap)
                        switcher.release()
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

/// The words of the Mac's own state over the pad, which need the lock's shades (TrackpadOnlyMode is pure).
extension TrackpadOnlyMode {
    static func line(mac: String, shade: LockedMac.Shade?) -> String {
        guard let shade, shade != .unlocking else { return mac }
        return LockedMac.title(mac: mac, shade: shade)
    }
}

/// SwitcherHold with its clock and its keys: what the screen's buttons, pad and exits tell it, as what the Mac gets. A
/// class, so a moving finger pushes the deadline on without drawing the screen again.
@MainActor private final class SwitcherHoldLink {
    var send: ((InputEvent) -> Void)?
    private var hold = SwitcherHold()
    private var wait: Task<Void, Never>?

    var holding: Bool { hold.holding }

    func press() {
        run(hold.press(at: now))
        if wait == nil { waitForDeadline() }
    }

    private func waitForDeadline() {
        wait = Task { [weak self] in
            while let deadline = self?.hold.deadline, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(max(0.05, deadline - (self?.now ?? deadline))))
                guard !Task.isCancelled, let self else { return }
                self.run(self.hold.elapsed(at: self.now))
            }
            if !Task.isCancelled { self?.wait = nil }
        }
    }

    func input() { hold.input(at: now) }
    func clicked(byBluetooth: Bool) {
        run(hold.clicked(byBluetooth: byBluetooth, at: now))
        stopWaiting()                       // it sleeps to the old deadline
        if holding { waitForDeadline() }
    }
    func release() { run(hold.release()); stopWaiting() }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private func stopWaiting() {
        wait?.cancel()
        wait = nil
    }

    private func run(_ steps: [SwitcherHold.Step]) {
        for step in steps {
            switch step {
            case .commandDown: KeyChord.modifiersDown(.command).forEach { send?($0) }
            case .commandUp: KeyChord.modifiersUp(.command).forEach { send?($0) }
            case .tab:
                for down in [true, false] {
                    send?(.key(hidUsage: HIDKey.tab, down: down, modifiers: KeyModifiers.command.rawValue))
                }
            }
        }
    }
}
