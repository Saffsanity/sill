import StreamProtocol
import SwiftUI
import UIKit

// The strip of controls in the crease at work (CreaseStrip: when, where, what; CreaseStripFace: how it looks). Its icons do what
// the bar's and the key row's do, through the same calls; PortraitStreamScreen places it, and draws a held window's card.

extension CreaseStrip.Trial {
    /// The one of this launch (`key`), read once. Given as a launch argument it is kept, so that the next launch from the Home
    /// Screen has it too; not in the harness (`-SillLayout`), whose next photo is another's.
    static let now: CreaseStrip.Trial = {
        let defaults = UserDefaults.standard
        if let given = defaults.volatileDomain(forName: UserDefaults.argumentDomain)[key],
           defaults.string(forKey: "SillLayout") == nil { defaults.set("\(given)", forKey: key) }
        let trial = CreaseStrip.Trial(defaults.string(forKey: key))
        #if DEBUG
        if trial != CreaseStrip.Trial() { print("crease: a trial: \(trial.shift) pt lower than drawn, \(trial.height.map { "\($0)" } ?? "as") pt tall, the icons \(trial.low) lower on it") }
        #endif
        return trial
    }()
}

struct CreaseStripView: View {
    @ObservedObject var client: StreamClient
    let place: CreaseStrip.Place
    /// The key row's Mic and Camera (ShareKeys), and whatever else its toggles come to have.
    let share: ShareKeys
    let aaInBar: Bool
    let drawerOpen: Bool
    let settingsOpen: Bool
    @Binding var textScale: Double?
    @Binding var scaleOpen: Bool
    /// The window whose card is up (the stream screen's, as for a thumbnail's lights).
    @Binding var windowMenu: UInt32?
    let openApps: () -> Void
    let openSettings: () -> Void
    let menusOpened: () -> Void
    let menusClosed: () -> Void
    /// False: the swipe in's picture of it, on the black it needs, which hears nothing.
    var live = true

    @State private var menusOpen = false
    /// Where Aa's knob is, and the ruler as it was laid out when the finger landed.
    @State private var knob = 1.0
    @State private var ruler: CreaseStrip.Ruler?
    @State private var heldAt = 0
    @AppStorage(ThumbnailHold.key) private var storedHold = ThumbnailHold.standard
    @AppStorage(StreamClient.cameraPositionKey) private var cameraPosition = CameraCodec.positionFront
    @AppStorage(StreamClient.cameraMirroredKey) private var cameraMirrored = CameraPolicy.mirrorDefaultOn

    /// Sound Key (SoundKey.switchKey): whether Sound is here, as in the key row.
    @AppStorage(SoundKey.switchKey) private var soundKey = SoundKey.defaultOn

    private var side: CGFloat { place.strip.minX }
    private var contents: CreaseStrip.Contents {
        CreaseStrip.Contents(menus: client.menus.hasMenus, textSize: aaInBar, recording: client.recording.lit,
                             toggles: soundKey ? share.shown : share.shown.filter { $0 != .sound })
    }

    var body: some View {
        let layout = CreaseStrip.Layout(width: place.strip.width, contents), top = place.strip.minY - place.touch.minY
        let ruler = scaleOpen ? self.ruler ?? newRuler(layout) : nil
        ZStack(alignment: .topLeading) {
            if live {
                // Under every icon: whatever misses them all ends here, never on the Mac.
                CreaseSink()
            } else {
                Color.black
            }
            CreaseGround(lines: ruler == nil ? layout.lines : [layout.lines[0], layout.lines[layout.lines.count - 1]],
                         height: place.strip.height, low: place.low)
                .frame(width: place.strip.width)
                .offset(x: side, y: top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            windows(layout)
                .offset(x: side + layout.windows.lowerBound)
                .modifier(UnderRuler(ruler != nil))
            ForEach(layout.icons, id: \.item) { icon in
                let cell = layout.cell(icon.item, side: side) ?? 0...0
                item(icon.item, room: CreaseRoom(leading: icon.x - cell.lowerBound, trailing: cell.upperBound - icon.x - layout.slot, top: top,
                                                 bottom: place.touch.height - top - place.strip.height, width: layout.slot,
                                                 height: place.strip.height, low: place.low), layout)
                    .offset(x: side + cell.lowerBound)
                    .modifier(UnderRuler(ruler != nil && ![.apps, .textSize, .settings].contains(icon.item)))
            }
            if let ruler {
                CreaseRulerFace(ruler: ruler, live: knob, height: place.strip.height)
                    .offset(x: side, y: top)
                    .overlay(alignment: .topLeading) { CreaseValue(value: knob).offset(x: side + ruler.x(knob) - 38, y: -44) }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity.lettingGo)
            }
        }
        .frame(width: place.touch.width, height: place.touch.height, alignment: .topLeading)
        .allowsHitTesting(live)
        // As the keys under it: it never turns round.
        .environment(\.layoutDirection, .leftToRight)
        .animation(.easeOut(duration: 0.18), value: layout)
        .animation(.easeOut(duration: 0.16), value: scaleOpen)
        // Aa's ruler asked open where Aa cannot be used folds at once, and one that is open as its window goes folds and
        // changes nothing (TextScaleControl's rules).
        .onChange(of: scaleOpen, initial: true) { _, open in
            guard live else { return }
            if !open { self.ruler = nil } else if !client.textScaleSelectable { scaleOpen = false } else if self.ruler == nil { knob = position }
        }
        .onChange(of: client.textScaleSelectable) { _, now in if live, !now, scaleOpen { scaleOpen = false } }
        .onChange(of: client.windows) { _, now in
            if live, let id = windowMenu, !now.contains(where: { $0.id == id }) { windowMenu = nil }
        }
        .onDisappear { if live, scaleOpen { scaleOpen = false } }
        #if DEBUG
        .onAppear { if live { harness() } }
        .onChange(of: place, initial: true) { _, now in
            if live { print("crease: the strip at \(now.strip), a finger's room \(now.touch), the keys from \(now.keysTop)") }
        }
        #endif
    }

    // MARK: The icons

    @ViewBuilder private func item(_ item: CreaseStrip.Item, room: CreaseRoom, _ layout: CreaseStrip.Layout) -> some View {
        let word = CreaseStrip.Copy.word(item)
        switch item {
        case .apps:
            button(word, "magnifyingglass", lit: drawerOpen, room, label: drawerOpen ? String(localized: "Close the app list") : String(localized: "Open the app list"), openApps)
        case .menus:
            CreaseCell(lit: menusOpen, width: room.width, height: room.height, low: room.low) { CreaseSymbol(name: MacMenuButton.symbol, lit: menusOpen) }
                .padding(room.insets)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay { if live { MacMenuTrigger(client: client, open: $menusOpen, onOpen: menusOpened, onClose: menusClosed) } }
        case .textSize:
            aa(room, layout)
        case .desktop:
            let desktop = client.desktopButton
            Button { client.tapDesktop() } label: {
                CreaseSymbol(name: desktop.symbol, lit: client.active == .desktop)
                    // Clear of the stops' dots under it.
                    .offset(y: desktop.dots > 0 || desktop.counter != nil ? -2 : 0)
            }
            .buttonStyle(CreaseButton(lit: client.active == .desktop, room: room))
            .accessibilityLabel(desktop.accessibilityLabel)
            // On the foot of its lit ground.
            .desktopStops(desktop, inset: room.bottom + (room.height - CreaseStrip.mark) / 2 - room.low + 2)
            .accessibilityShowsLargeContentViewer { Label(desktop.label, systemImage: desktop.symbol) }
        case .stop:
            Button { client.stopRecording(.stop) } label: {
                Image(systemName: "stop.fill").font(.system(size: 19)).foregroundStyle(CreaseLook.stop)
            }
            .buttonStyle(CreaseButton(room: room))
            .accessibilityLabel(RecordingPolicy.Copy.stop)
            .accessibilityShowsLargeContentViewer { Label(word, systemImage: "stop.fill") }
        case .toggle(.camera):
            camera(room)
        case .toggle(.sound):
            sound(room, share.sound ?? .off)
        case .toggle(let toggle):
            let on = share.on.contains(toggle)
            button(word, ShareKeys.symbol(toggle, on: on), lit: on, room, label: share.label(toggle)) { share.tap(toggle) }
                .accessibilityAddTraits(.isToggle)
                .accessibilityValue(share.value(toggle))
        case .settings:
            button(word, "gearshape", lit: settingsOpen, room,
                   label: client.macName.isEmpty ? String(localized: "Settings for the Mac") : String(localized: "Settings for \(client.macName)"), openSettings)
        }
    }

    private func button(_ word: String, _ symbol: String, lit: Bool, _ room: CreaseRoom, label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { CreaseSymbol(name: symbol, lit: lit) }
            .buttonStyle(CreaseButton(lit: lit, room: room))
            .accessibilityLabel(label)
            .accessibilityShowsLargeContentViewer { Label(word, systemImage: symbol) }
    }

    /// Camera: a tap is the key row's, a hold is Settings' Camera: Front | Back and Mirror Camera, on or off, so that the right
    /// one is chosen before anybody sees it.
    private func camera(_ room: CreaseRoom) -> some View {
        let on = share.on.contains(.camera), symbol = ShareKeys.symbol(.camera, on: on)
        return Menu {
            Picker(CameraPolicy.Copy.position, selection: Binding(get: { cameraPosition }, set: { chosen in
                cameraPosition = chosen
                client.noteAction()
                client.cameraPositionChanged()
            })) {
                Text(CameraPolicy.Copy.front).tag(CameraCodec.positionFront)
                Text(CameraPolicy.Copy.back).tag(CameraCodec.positionBack)
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Toggle(CameraPolicy.Copy.mirror, isOn: Binding(get: { cameraMirrored }, set: { on in
                cameraMirrored = on
                client.noteAction()
                client.cameraMirrorChanged()
            }))
        } label: {
            CreaseSymbol(name: symbol, lit: on)
        } primaryAction: {
            share.tap(.camera)
        }
        .menuStyle(.button)
        .menuOrder(.fixed)
        .buttonStyle(CreaseButton(lit: on, room: room))
        .accessibilityLabel(share.label(.camera))
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(share.value(.camera))
    }

    /// Sound: the key row's (KeyRow.soundCap), its state in its symbol and colour; a tap mutes this device or brings the sound back,
    /// press and hold has Mute and Send Audio.
    private func sound(_ room: CreaseRoom, _ state: SoundKey.State) -> some View {
        let look = SoundKey.look(state), symbol = SoundKey.symbol(state)
        return Menu {
            SoundMenu(share: share)
        } label: {
            CreaseSymbol(name: symbol, lit: look == .lit, warning: look == .warning)
        } primaryAction: {
            share.tap(.sound)
        }
        .menuStyle(.button)
        .menuOrder(.fixed)
        .buttonStyle(CreaseButton(lit: look == .lit, room: room))
        .accessibilityLabel(share.label(.sound))
        .accessibilityAddTraits(state == .failed ? [] : .isToggle)
        .accessibilityValue(share.value(.sound))
        .accessibilityActions {
            Button(SoundKey.Copy.sendAction(on: share.sendsSound)) { share.sendSound(!share.sendsSound) }
        }
    }

    // MARK: The windows

    private func windows(_ layout: CreaseStrip.Layout) -> some View {
        let windows = client.orderedWindows, room = layout.windows.upperBound - layout.windows.lowerBound
        let over = layout.slides(windows.count) > 0, top = place.strip.minY - place.touch.minY
        _ = storedHold
        let hold = ThumbnailHold.seconds(stored: UserDefaults.standard.object(forKey: ThumbnailHold.key))
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array(windows.enumerated()), id: \.element.id) { index, window in
                        let active = client.active == .window(window.id)
                        CreaseWindowIcon(icon: client.icons[window.bundleID].map(Image.init(uiImage:)), name: window.appName, active: active,
                                         minimized: window.minimized == true, held: windowMenu == window.id)
                            .offset(y: place.low)
                            .frame(width: layout.slot, height: place.strip.height)
                            .padding(.top, top)
                            .padding(.bottom, place.touch.height - top - place.strip.height)
                            .contentShape(Rectangle())
                            .anchorPreference(key: CreaseHeldKey.self, value: .bounds) { windowMenu == window.id ? $0 : nil }
                            .modifier(WindowSpoken(window: window, isActive: active, onSelect: { client.pick(window: window.id) },
                                                   onCommand: { client.command($0, window: window.id) },
                                                   onMove: { client.moveWindow(window.id, to: index + $0); client.persistWindowOrder() }))
                            .overlay {
                                HoldDragOverlay(minimumHold: hold,
                                                onTap: { CreaseTick.tap(); client.pick(window: window.id) },
                                                onHold: { heldAt = index; show(window.id) },
                                                onMove: { slide(by: $0.width, slot: layout.slot) },
                                                onEnd: {})
                            }
                    }
                }
                .padding(.trailing, over ? CreaseStrip.fade : 0)
            }
            .scrollDisabled(!over)
            .frame(width: room)
            .mask {
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, over ? .clear : .black], startPoint: .leading, endPoint: .trailing).frame(width: min(room, CreaseStrip.fade))
                }
            }
            // The window on the picture is one of those in view, in their middle: at the end of the room the fade would lie on it.
            .onChange(of: client.active, initial: true) { was, now in
                guard case .window(let id) = now else { return }
                withAnimation(was == now ? nil : .easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    private func show(_ id: UInt32) {
        guard windowMenu != id else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        windowMenu = id
    }

    /// The finger that held one slides on: the card is the window's it is over.
    private func slide(by dx: CGFloat, slot: CGFloat) {
        let windows = client.orderedWindows
        guard windowMenu != nil, !windows.isEmpty else { return }
        let id = windows[CreaseStrip.slid(from: heldAt, by: dx, count: windows.count, slot: slot)].id
        guard windowMenu != id else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        windowMenu = id
    }

    // MARK: Aa

    private var position: Double { TextScale.position(of: textScale, offered: client.textScaleOffersOff) }
    private func newRuler(_ layout: CreaseStrip.Layout) -> CreaseStrip.Ruler {
        CreaseStrip.Ruler(layout, side: side, from: position, offered: client.textScaleOffersOff)
    }

    private func aa(_ room: CreaseRoom, _ layout: CreaseStrip.Layout) -> some View {
        let available = client.textScaleSelectable, offered = client.textScaleOffersOff
        return CreaseCell(width: room.width, height: room.height, low: room.low) { CreaseAa(available: available) }
            .opacity(scaleOpen ? 0 : 1)
            .padding(room.insets)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { g in
                        if ruler == nil {
                            CreaseTick.tap()
                            knob = position
                            ruler = newRuler(layout)
                            scaleOpen = true
                        }
                        guard let now = ruler?.value(g.translation.width, offered: offered), now != knob else { return }
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(.easeOut(duration: 0.1)) { knob = now }
                    }
                    .onEnded { _ in
                        // A tap changes nothing, nor does a drag its window left during.
                        if ruler != nil, client.textScaleSelectable, position != knob { textScale = TextScale.scale(at: knob) }
                        scaleOpen = false
                    },
                including: available ? .all : .none
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Text size")
            .accessibilityValue(TextScale.spoken(at: position))
            .accessibilityHint(available ? "" : client.textScaleUnavailableHint)
            .accessibilityAdjustableAction { direction in
                guard available else { return }
                switch direction {
                case .increment: textScale = TextScale.scale(at: TextScale.step(from: position, up: true, offered: offered))
                case .decrement: textScale = TextScale.scale(at: TextScale.step(from: position, up: false, offered: offered))
                @unknown default: break
                }
            }
            .disabled(!available)
    }

    #if DEBUG
    /// `-SillWindowMenu N`, as WindowStrip has it: the Nth window's card up, a moment after the strip shows.
    private func harness() {
        let n = UserDefaults.standard.integer(forKey: "SillWindowMenu")
        guard n > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            let windows = client.orderedWindows
            if !windows.isEmpty { windowMenu = windows[min(n, windows.count) - 1].id }
        }
    }
    #endif
}

/// Where the icon of the window whose card is up stands, for the stream screen, which draws the card.
struct CreaseHeldKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = nextValue() ?? value }
}

/// A held window's card over the bend: its picture and names, its three lights. A tap anywhere else puts it away.
struct CreaseWindowCard: View {
    let window: WindowInfo
    let picture: UIImage?
    let place: CGRect
    let command: (WindowCommand.Action) -> Void
    let dismiss: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle()).onTapGesture(perform: dismiss).accessibilityHidden(true)
            VStack(spacing: place.height - 85 - WindowLights.size.height) {
                CreaseWindowLook(picture: picture.map(Image.init(uiImage:)), app: window.appName, title: window.title)
                    .accessibilityElement(children: .combine)
                WindowLights(window: window, command: command)
            }
            .offset(x: place.minX, y: place.minY)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(window.appName) window actions")
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, dismiss)
    }
}

/// An icon's own slot on the strip, and what is round it for a finger.
private struct CreaseRoom {
    let leading: CGFloat, trailing: CGFloat, top: CGFloat, bottom: CGFloat
    let width: CGFloat, height: CGFloat, low: CGFloat
    var insets: EdgeInsets { EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing) }
}

/// An icon's button: its whole room is the finger's, its cell lightens under it, with a key's soft tick.
private struct CreaseButton: ButtonStyle {
    var lit = false
    let room: CreaseRoom

    func makeBody(configuration: Configuration) -> some View {
        CreaseCell(lit: lit, pressed: configuration.isPressed, width: room.width, height: room.height, low: room.low) { configuration.label }
            .padding(room.insets)
            .contentShape(Rectangle())
            .onChange(of: configuration.isPressed) { _, down in if down { CreaseTick.tap() } }
    }
}

/// The keys' tick (LaptopTyping's).
@MainActor private enum CreaseTick {
    private static let haptic = UIImpactFeedbackGenerator(style: .rigid)
    static func tap() { haptic.impactOccurred(intensity: 0.5) }
}

/// Out of sight, touch and VoiceOver while Aa's ruler lies over it.
private struct UnderRuler: ViewModifier {
    let covered: Bool
    init(_ covered: Bool) { self.covered = covered }

    func body(content: Content) -> some View {
        content.opacity(covered ? 0 : 1).allowsHitTesting(!covered)
    }
}

/// The strip's own ground for fingers: takes every touch that no icon took and does nothing with it. A Debug build says where
/// it was, for the first tries on a real Duo.
private struct CreaseSink: UIViewRepresentable {
    func makeUIView(context: Context) -> Sink { Sink() }
    func updateUIView(_ view: Sink, context: Context) {}

    final class Sink: UIView {
        init() {
            super.init(frame: .zero)
            backgroundColor = .clear
            isMultipleTouchEnabled = true
            isAccessibilityElement = false
        }
        required init?(coder: NSCoder) { fatalError("not used") }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            #if DEBUG
            for touch in touches {
                let p = touch.location(in: self)
                print(String(format: "crease: a finger between the icons at %.1f, %.1f of %.0f×%.0f: nothing", p.x, p.y, bounds.width, bounds.height))
            }
            #endif
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {}
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {}
    }
}
