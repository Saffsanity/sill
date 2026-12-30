import SwiftUI
import UIKit
import StreamProtocol

// The first-time setup on screen (SetupPolicy, the rules; SetupCopy, the words; SetupLayout, the places; SetupPicture, the
// pictures; docs/first-run-setup-plan.md). A view in the hierarchy where the connect screen goes, never a sheet, as the tour and
// Settings are: the Duo's harness and its fold need that. Run again from Settings it is over the stream, and nothing it takes
// reaches the Mac (StreamScreen).

// MARK: - What is kept

/// Whether the setup is owed on this device, for every window of Sill's: decided once, before anything of Sill's stores a
/// thing (SillApp.init). While it holds the search, no client looks for a Mac (StreamClient.startBrowsing), so iOS asks for
/// the local network only after the page that says why; for everybody else nothing about the launch changes. Main thread.
///
/// A setup that gave way to a pairing code (or a file) is put off: it shows at the next launch, or as Sill comes back after a while
/// with nothing going on in any window (SetupPolicy.opens). The first session is what it always was.
///
/// DEBUG: a launch with an argument of Sill's own (`-Sill…`) never shows the setup nor writes a word of it, so no harness
/// photo and no gate meets it, but with `-SillSetup` (SetupHarness), which shows it whatever is stored, and writes nothing here.
final class SetupMemory: ObservableObject {
    static let shared = SetupMemory()

    @Published private(set) var shows: Bool
    @Published private(set) var holdsSearch: Bool
    private let writes: Bool
    /// What is kept under SetupPolicy.key, as this run has it.
    private var stored: Int?
    /// Every question was asked: the last page came (SetupPolicy.asked).
    private var asked = false
    /// Every window's client, for whether anything is going on; and when Sill last went out of sight.
    private let clients = NSHashTable<StreamClient>.weakObjects()
    private var leftAt: ContinuousClock.Instant?

    private init() {
        let defaults = UserDefaults.standard
        #if DEBUG
        let harness = defaults.string(forKey: "SillLayout") != nil
        if defaults.volatileDomain(forName: UserDefaults.argumentDomain).keys.contains(where: { $0.hasPrefix(SetupPolicy.prefix) }) {
            writes = false
            let show = SetupHarness.asked != nil && !harness   // not read back: neither is set yet
            shows = show; holdsSearch = show
            return
        }
        #endif
        writes = true
        // The app's own stored settings alone: `standard` also answers for iOS's and the launch arguments'.
        let own = Bundle.main.bundleIdentifier.flatMap(defaults.persistentDomain(forName:)) ?? [:]
        let before = own[SetupPolicy.key] as? Int
        let launch = SetupPolicy.launch(stored: before, keys: Array(own.keys),
                                        savedMac: !SavedMacs.decode(own[SavedMacs.defaultsKey] as? String).isEmpty,
                                        onMac: ProcessInfo.processInfo.isiOSAppOnMac)
        if let write = launch.write { defaults.set(write, forKey: SetupPolicy.key) }
        // Bring Windows to the Desktop is on for new people alone: off, once, for someone who already used Sill.
        if let off = DesktopPick.start(usedBefore: SetupPolicy.usedBefore(stored: before, launch: launch), stored: own[DesktopPick.switchKey] as? Bool) {
            defaults.set(off, forKey: DesktopPick.switchKey)
            defaults.set(true, forKey: DesktopPick.seededKey)
        }
        let kept = launch.write ?? before
        stored = kept
        shows = launch.shows
        holdsSearch = launch.shows && SetupPolicy.holdsSearch(stored: kept)
        #if DEBUG
        print("setup: \(!launch.shows ? "not shown" : kept == SetupPolicy.later ? "put off before: shown" : "a new person: shown")\(launch.write.map { ", \(SetupPolicy.key) \($0)" } ?? "")")
        #endif
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.leftAt = .now }
        // Active, not merely in front: a link that brought Sill back has come by then.
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.async { self?.cameBack() }
        }
    }

    /// A window's client.
    func watch(_ client: StreamClient) { clients.add(client) }

    /// Sill is in front again: a setup that was put off shows, if this is an opening of Sill's own (SetupPolicy.opens).
    private func cameBack() {
        guard let left = leftAt else { return }
        leftAt = nil
        let away = left.duration(to: .now)
        guard !shows, SetupPolicy.opens(stored: stored, away: Double(away.components.seconds), busy: clients.allObjects.contains { $0.busyForSetup }) else { return }
        #if DEBUG
        print("setup: put off before: shown, after \(away.components.seconds) s away")
        #endif
        withAnimation(.easeOut(duration: 0.25)) { shows = true }
    }

    /// The last page came: nothing is left to ask.
    func askedAll() { asked = true }

    /// Find your Mac's Continue: the clients look, so iOS asks now, over that page.
    func startSearch() { if holdsSearch { holdsSearch = false } }

    /// The setup is over on this device: done, or left on Welcome.
    func end() { close(SetupPolicy.version) }

    /// A link or a file came from outside: it goes first, and the setup waits for the next opening.
    func giveWay() { close(SetupPolicy.gaveWay(asked: asked)) }

    private func close(_ kept: Int) {
        guard shows else { return }
        stored = kept
        if writes { UserDefaults.standard.set(kept, forKey: SetupPolicy.key) }
        #if DEBUG
        print("setup: \(kept == SetupPolicy.later ? "put off to the next opening" : "over on this device")")
        #endif
        startSearch()
        shows = false
    }
}

extension DuoEnvironment {
    /// Whether Around the Camera is offered here, the question Settings' group asks (HostSettingsPanel's `cameraCorner`):
    /// Tests/checks/setup holds the two together.
    var offersAroundCamera: Bool { CameraCorner.offers(duo: hinge != .unknown, island: island) }
}

private struct UnderSetupKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// The setup covers the stream screen, whose own style round the camera rests meanwhile.
    var underSetup: Bool {
        get { self[UnderSetupKey.self] }
        set { self[UnderSetupKey.self] = newValue }
    }
}

// MARK: - The look

/// The page's own colours. Sill's screens are dark, and so is the setup (`follows` false: Noah saw it drawn in both); the light
/// ones show with `follows` true on a device in its light look, and in the harness.
struct SetupLook: Equatable {
    static let follows = false

    let light: Bool
    var page: UIColor { light ? UIColor(red: 0.949, green: 0.957, blue: 0.98, alpha: 1) : UIColor(red: 0.02, green: 0.024, blue: 0.039, alpha: 1) }
    var ink: UIColor { light ? UIColor(red: 0.043, green: 0.047, blue: 0.063, alpha: 1) : .white }
    var text: Color { Color(uiColor: ink) }
    var second: Color { text.opacity(light ? 0.74 : 0.76) }
    var third: Color { text.opacity(light ? 0.54 : 0.56) }
    var card: Color { .white.opacity(light ? 0.6 : 0.09) }
    var cardOn: Color { .white.opacity(light ? 0.95 : 0.19) }
    var line: Color { text.opacity(light ? 0.1 : 0.15) }
    /// Words on the tint, in both looks.
    static let onTint = Color(hex: 0x0B0C10)
}

// MARK: - The screen

struct SetupScreen: View {
    let client: StreamClient
    /// From Settings: no Welcome, no Find your Mac, each page on what is so now, Done on the last.
    let again: Bool
    /// What the window keeps free at its foot (the home bar's), where the screen it stands in ignores that edge and so reports
    /// none: over the stream (StreamScreen's `insets`, as Settings' pane has it). Else 0: this screen reads it itself.
    let bottomInset: CGFloat
    /// It is over; `done`, by the last page's own button.
    let over: (_ done: Bool) -> Void

    @State private var run: SetupRun
    /// What Find your Mac says, and in a run from Settings whether this Mac's desktops are asked about: as the setup came.
    @State private var finds: SetupFinds
    @State private var macTakesDesktop: Bool
    /// The picture is played again, the lights drift again.
    @State private var turn = 0
    /// A page on its way out or in: how far beside its place, and whether it shows.
    @State private var beside: CGFloat = 0
    @State private var hidden = false
    @State private var turning = false
    /// iOS did not change the icon: said in the note's place, until the next pick.
    @State private var iconFailed = false
    @State private var iconChanging = false
    /// Find your Mac's Continue: the search started, and iOS's own question is up, or about to be.
    @State private var asking = false
    @State private var askShown = false
    @State private var sharing = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// The page is longer than its room: it scrolls, and fades out over the buttons.
    @State private var longer = false
    /// Around the Camera's page was offered here: it stays while the setup is up. As the iPhone turns, iOS may say nothing of its
    /// island for a moment, and the page made for turning it would be left for the one before.
    @State private var cameraOffered = false
    @AccessibilityFocusState private var titleFocused: Bool

    @Environment(\.duoEnvironment) private var duoEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var typeSize
    /// How much larger than standard this device's text is: the title's, and everything else's.
    @ScaledMetric(relativeTo: .largeTitle) private var titleScale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    init(client: StreamClient, again: Bool, bottomInset: CGFloat = 0, over: @escaping (_ done: Bool) -> Void) {
        self.client = client
        self.again = again
        self.bottomInset = bottomInset
        self.over = over
        let defaults = UserDefaults.standard
        var picks = SetupPicks(touch: defaults.string(forKey: TouchMode.defaultsKey), mac: again ? client.hostNativeTouch : nil,
                               keyboard: defaults.object(forKey: TextFieldKeyboard.key), muted: client.soundMuted,
                               desktop: again ? client.settings.displayed?.virtualDesktop : defaults.object(forKey: SetupPolicy.desktopKey) as? Bool, iconName: AppIconNow.alternateName(), camera: defaults.string(forKey: CameraCorner.key), again: again)
        var page: SetupPage = again ? .touch : .welcome
        if let asked = SetupHarness.asked { asked.apply(&page, &picks) }
        _run = State(initialValue: SetupRun(page: page, again: again, picks: picks, skipped: SettingsTourStore.skipped))
        _finds = State(initialValue: SetupFinds.of(macs: SetupHarness.macs ?? client.macsForSetup, holdsSearch: SetupMemory.shared.holdsSearch || SetupHarness.mock))
        _macTakesDesktop = State(initialValue: client.takesDesktopNow)
        _iconFailed = State(initialValue: SetupHarness.iconFailed)
    }

    private var pages: [SetupPage] {
        SetupPolicy.pages(icon: AppIconPicker.offered,
                          camera: duoEnvironment.offersAroundCamera || cameraOffered || SetupHarness.camera || SetupHarness.asked?.page == .camera,
                          desktop: (again ? macTakesDesktop && client.takesDesktopNow : SetupPolicy.desktopOffered) || SetupHarness.asked?.page == .desktop, again: again)
    }
    private var device: String { StreamClient.deviceWord }
    private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// The device itself, whatever window of it Sill has: which model, its screen's pixels and how it is held; the harness's own screen is
    /// all there is.
    private func hand(_ size: CGSize) -> SetupDevice.Hand {
        let model = ClientStatsReporter.hardwareIdentifier
        if SetupHarness.mock {
            return .init(model: pad ? "" : model, pixels: CGSize(width: size.width * 2, height: size.height * 2), hold: size.width > size.height ? .topLeft : .upright)
        }
        // The top is at the right where the Home button, or the home bar's end of an iPhone, is at the left: landscapeLeft.
        let way = UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first?.effectiveGeometry.interfaceOrientation
        let screen = UIScreen.main.bounds.size
        return .init(model: model, pixels: UIScreen.main.nativeBounds.size, hold: screen.width <= screen.height ? .upright : way == .landscapeLeft ? .topRight : .topLeft)
    }
    private var look: SetupLook { SetupLook(light: SetupHarness.light ?? (SetupLook.follows && colorScheme == .light)) }
    private var hue: SetupHue { SetupHue.of(run.page, run.picks) }
    private var tint: Color { Color(uiColor: hue.tint) }
    private var moves: Bool { !reduceMotion && !lowPower }

    var body: some View {
        GeometryReader { geo in
            let e = geo.safeAreaInsets
            let size = CGSize(width: geo.size.width + e.leading + e.trailing, height: geo.size.height + e.top + e.bottom)
            let posture = DuoPosture.read(geo, duoEnvironment)
            let l = SetupLayout(size: size, safe: .init(top: e.top, leading: e.leading, bottom: max(e.bottom, bottomInset), trailing: e.trailing),
                                pose: posture.pose(size), fold: posture.fold?.offsetBy(dx: e.leading, dy: e.top), pad: pad, hand: hand(size))
            ZStack(alignment: .topLeading) {
                SetupGround(hue: hue, page: look.page, sideways: l.kind == .book || l.kind == .side,
                            moves: moves && !SetupHarness.still, turn: turn)
                    .accessibilityHidden(true)
                if let place = l.picture {
                    picture(l)
                        .modifier(PageMotion(beside: beside, hidden: hidden, order: 0, still: reduceMotion))
                        .placed(place, in: size)
                }
                column(l)
                    .placed(l.column, in: size)
                top(l)
                    .placed(l.top, in: size)
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .simultaneousGesture(edgeSwipe(size))
            .padding(.leading, -e.leading)
            .padding(.top, -e.top)
            .duoStatusBar(posture, size: size)
            .duoLog(posture, size: size, screen: "setup")
            .onChange(of: Self.line(l), initial: true) { _, line in
                #if DEBUG
                print("setup: layout \(line)")
                #endif
            }
        }
        // The style itself round the real camera, as the stream screen draws it: beside the page, so that it reads the window's
        // edges as it does there.
        .overlay {
            if run.page == .camera {
                GeometryReader { geo in
                    // On its side the style round an island takes the safe area at the island's own edge, left or right.
                    let e = geo.safeAreaInsets, right = (duoEnvironment.island?.edge == .trailing) == (direction == .leftToRight)
                    CameraCornerLayer(battery: SetupHarness.battery, front: moves && !SetupHarness.still,
                                      preview: run.picks.camera, freeTo: run.picks.camera == .macBattery ? 200 : nil,
                                      safe: right ? e.trailing : e.leading, foot: e.bottom)
                }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .opacity(hidden ? 0 : 1)
            }
        }
        .ignoresSafeArea(.keyboard)
        .foregroundStyle(look.text)
        .onChange(of: duoEnvironment.offersAroundCamera, initial: true) { _, offered in if offered { cameraOffered = true } }
        .onChange(of: pages, initial: true) { _, pages in run.go(to: SetupPolicy.settled(run.page, in: pages)) }
        .onChange(of: run.page, initial: true) { _, page in if !again, SetupPolicy.asked(at: page) { SetupMemory.shared.askedAll() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        // iOS's question about the local network came up over the last page and was answered: the setup is over.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in if asking { askShown = true } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in if asking, askShown { finish(done: true) } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { back() }
        .background(EscapeKey(action: back))
        .onAppear { titleFocused = true }
        #if DEBUG
        .onChange(of: "\(run.page.rawValue) \(run.picks)", initial: true) { _, _ in print("setup: \(run.page.rawValue), \(run.picks)") }
        .task { await SetupHarness.press(go: go, skip: notNow, back: back) }
        #endif
    }

    private static func line(_ l: SetupLayout) -> String {
        "\(l.kind.rawValue)\(l.short ? ", short" : "") \(Int(l.size.width))×\(Int(l.size.height)), column \(Int(l.column.minX)),\(Int(l.column.minY)) \(Int(l.column.width))×\(Int(l.column.height))"
    }

    // MARK: The top row

    private func top(_ l: SetupLayout) -> some View {
        let at = (pages.firstIndex(of: run.page) ?? 0) + 1
        let shown = at > 1 || again
        return ZStack {
            HStack(spacing: 6) {
                ForEach(Array(pages.enumerated()), id: \.element) { i, _ in
                    Capsule()
                        .fill(look.text.opacity(i + 1 == at ? 1 : i + 1 < at ? 0.6 : 0.26))
                        .frame(width: i + 1 == at ? 22 : 6, height: 6)
                }
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.25), value: at)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(SetupCopy.step(at, of: pages.count))
            HStack {
                Button(action: back) {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(look.text)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(look.card))
                        .overlay(Circle().strokeBorder(look.line, lineWidth: 1))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SetupCopy.back)
                .opacity(shown ? 1 : 0)
                .offset(x: shown || reduceMotion ? 0 : -6)
                .allowsHitTesting(shown)
                .accessibilityHidden(!shown)
                .animation(.easeOut(duration: 0.25), value: shown)
                .padding(.leading, -4)
                Spacer()
            }
        }
    }

    // MARK: The picture

    private func scene(_ device: SetupDevice) -> SetupScene {
        switch run.page {
        case .welcome, .camera: return .welcome(device)
        case .touch: return run.picks.touch == .direct ? .direct : run.picks.touch == .native ? .native : .trackpad
        case .keyboard: return run.picks.keyboardByItself ? .keyboardUp : .keyboardWaits
        case .sound: return .sound(plays: !run.picks.muted, on: device)
        case .desktop: return .desktop(own: run.picks.ownDesktop, on: device)
        case .icon: return .icon(run.picks.icon)
        case .find: return .find(device)
        }
    }

    /// The live picture; a tap plays it again. The device in it is this one, as it is held; around the camera it is the app's own
    /// drawing of the style, upright and on its side.
    private func picture(_ l: SetupLayout) -> some View {
        let scene = scene(l.device)
        return ZStack {
            if run.page == .camera, let camera = SetupCamera.of(l.device) ?? (SetupHarness.camera ? SetupCamera.duo : nil) {
                SetupCameraPicture(camera: camera, style: run.picks.camera, battery: SetupHarness.battery, moves: moves && !SetupHarness.still)
                    .transition(.opacity.lettingGo)
            } else {
                SetupPicture(scene: scene, tint: hue.tint, ink: look.ink, moves: moves, turn: turn)
                    .id(scene)
                    .transition(.opacity.lettingGo)
            }
        }
        .animation(.easeOut(duration: 0.2), value: scene)
        .environment(\.layoutDirection, .leftToRight)       // a drawing, never mirrored: a Mac's screen is not
        .contentShape(Rectangle())
        .onTapGesture { turn += 1 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SetupCopy.picture(run.page, run.picks, device: device))
        .accessibilityAddTraits(.isImage)
    }

    // MARK: The words and the choices

    private func column(_ l: SetupLayout) -> some View {
        VStack(spacing: SetupLayout.footGap) {
            GeometryReader { g in
                ScrollView(.vertical) {
                    PageParts(room: g.size.height, wordsFrom: l.wordsFrom, split: l.split) {
                        fitted(l)
                        if l.picture == nil {
                            picture(l)
                                .padding(.leading, l.pictureLeading - l.pictureOver)
                                .padding(.trailing, l.pictureTrailing - l.pictureOver)
                                .modifier(PageMotion(beside: beside, hidden: hidden, order: 0, still: reduceMotion))
                        }
                    }
                    .onGeometryChange(for: Bool.self, of: { $0.size.height > g.size.height + 0.5 }) { longer = $0 }
                    // The last line ends above the fade.
                    .padding(.bottom, longer ? 24 : 0)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
                .scrollClipDisabled()
                // What scrolls ends at the buttons, and fades out under the row at the top; the cards' rings and the picture's
                // light are not cut at the sides.
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 40)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: longer ? 36 : 8)
                    }
                    .padding(.horizontal, -l.spills)
                    .padding(.top, -46)
                    .padding(.bottom, -8)
                }
            }
            foot(l)
        }
    }

    /// The words as large as the page's room takes them without scrolling (SetupLayout.Fit); with text larger than standard they
    /// keep every sentence and scroll.
    @ViewBuilder private func fitted(_ l: SetupLayout) -> some View {
        if typeSize > .large {
            ViewThatFits(in: .vertical) { words(l, .full); words(l, .snug) }
        } else {
            ViewThatFits(in: .vertical) { words(l, .full); words(l, .snug); words(l, .brief); words(l, .least) }
        }
    }

    private func words(_ l: SetupLayout, _ fit: SetupLayout.Fit) -> some View {
        let page = run.page, titleSize = l.titleSize * fit.title, title = SetupCopy.title(page, device: device, finds: finds)
        return VStack(alignment: .leading, spacing: 0) {
            Balanced(least: Balanced.widest(title, size: titleSize * min(titleScale, 1.8))) {
                Text(title)
                    .font(.system(size: titleSize * min(titleScale, 1.8), weight: .heavy))
                    .tracking(-0.022 * titleSize)
            }
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
                .accessibilitySortPriority(1)
                .padding(.top, l.kind != .phone && l.kind != .cover ? 0 : fit.tight ? 4 : l.short ? 10 : 14)
                .modifier(PageMotion(beside: beside, hidden: hidden, order: 1, still: reduceMotion))
            if let body = SetupCopy.body(page, device: device, finds: finds) {
                Text(body)
                    .font(.system(size: (fit.tight ? 15 : 17) * textScale))
                    .foregroundStyle(look.second)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, fit.tight ? 5 : 10)
                    .modifier(PageMotion(beside: beside, hidden: hidden, order: 2, still: reduceMotion))
            }
            choices(l, fit)
                .padding(.top, fit.tight ? 8 : l.kind == .side ? 10 : l.short ? 12 : 16)
                .modifier(PageMotion(beside: beside, hidden: hidden, order: 3, still: reduceMotion))
            if fit.note || iconFailed && page == .icon {
                notes(l, fit)
                    .modifier(PageMotion(beside: beside, hidden: hidden, order: 4, still: reduceMotion))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // As tall as they are, never pressed into the room: where no form fits (Larger Text) the page scrolls.
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func choices(_ l: SetupLayout, _ fit: SetupLayout.Fit) -> some View {
        switch run.page {
        case .welcome: EmptyView()
        case .touch:
            cards(l, fit, SetupCopy.touchOrder.map { mode in
                Card(id: mode.rawValue, symbol: mode == .direct ? .direct : mode == .native ? .native : .trackpad, words: SetupCopy.touch(mode),
                     on: run.picks.touch == mode) { pick { $0.touch = mode } }
            })
        case .keyboard:
            cards(l, fit, [true, false].map { up in
                Card(id: "\(up)", symbol: up ? .keyboardUp : .keyboard, words: SetupCopy.keyboard(byItself: up),
                     on: run.picks.keyboardByItself == up) { pick { $0.keyboardByItself = up } }
            })
        case .sound:
            cards(l, fit, [false, true].map { muted in
                Card(id: "\(muted)", symbol: muted ? .quiet : .plays, words: SetupCopy.sound(muted: muted, device: device),
                     on: run.picks.muted == muted) { pick { $0.muted = muted } }
            })
        case .desktop:
            VStack(alignment: .leading, spacing: fit.tight || l.kind == .side ? 7 : l.short ? 9 : 12) {
                cards(l, fit, [true, false].map { own in
                    Card(id: "\(own)", symbol: own ? .ownDesktop : .mac, words: desktopWords(own),
                         on: run.picks.ownDesktop == own) { pick { $0.ownDesktop = own } }
                })
                HStack(spacing: 10) {
                    SetupGlyph(kind: .mac).frame(width: 25, height: 22).foregroundStyle(tint)
                    Text(SetupCopy.desktopWaits(again: again, knows: finds.knows))
                        .font(.system(size: (fit.tight || l.kind == .side ? 13.5 : 15) * textScale))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 2)
            }
        case .icon: icons(l, fit)
        case .camera: styles
        case .find: macRow(l)
        }
    }

    /// A Virtual Desktop shows first once Continue took it; from Settings, where it was on already, as this device starts now.
    private func desktopWords(_ own: Bool) -> SetupCopy.Choice {
        SetupCopy.desktop(own: own, device: device, first: !again || !run.kept.ownDesktop || StreamClient.startsOnVirtualDesktop)
    }

    // MARK: The cards

    private struct Card: Identifiable {
        let id: String
        let symbol: SetupGlyph.Kind
        let words: SetupCopy.Choice
        let on: Bool
        let choose: () -> Void
    }

    private func cards(_ l: SetupLayout, _ fit: SetupLayout.Fit, _ all: [Card]) -> some View {
        VStack(spacing: fit.tight || l.kind == .side ? 6 : l.short ? 7 : 8) {
            ForEach(Array(all.enumerated()), id: \.element.id) { i, card in
                Button(action: card.choose) { face(l, fit, card) }
                    .buttonStyle(Pressed(scale: 0.985))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(card.words.spoken)
                    .accessibilityValue("\(i + 1) of \(all.count)")
                    .accessibilityAddTraits(card.on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(SetupCopy.title(run.page, device: device))
    }

    private func face(_ l: SetupLayout, _ fit: SetupLayout.Fit, _ card: Card) -> some View {
        // The names alone: a low row.
        let sentence = l.sentences && fit.sentences, side = l.kind == .side || !sentence
        return HStack(spacing: 12) {
            SetupGlyph(kind: card.symbol)
                .frame(width: side ? 24 : 30, height: side ? 24 : 30)
            VStack(alignment: .leading, spacing: 1) {
                NameAndBadge {
                    Text(card.words.name).font(.system(size: (side ? 16 : 17) * textScale, weight: .semibold))
                    if let badge = card.words.badge { badgeFace(badge) }
                }
                if sentence {
                    Text(card.words.sentence)
                        .font(.system(size: (fit.tight ? 13 : 14) * textScale))
                        .foregroundStyle(look.second)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            mark(on: card.on)
        }
        .foregroundStyle(look.text)
        .padding(.horizontal, side ? 12 : 14)
        .padding(.vertical, side ? (fit == .least ? 2 : 5) : fit.tight ? 5 : l.short ? 8 : 10)
        .frame(minHeight: side ? (fit == .least ? 38 : 42) : fit.tight ? 50 : l.short ? 56 : 60)
        .background { ring(on: card.on, radius: side ? 15 : 20) }
        .contentShape(RoundedRectangle(cornerRadius: side ? 15 : 20, style: .continuous))
        .animation(.easeOut(duration: 0.25), value: card.on)
    }

    private func ring(on: Bool, radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            if on { RoundedRectangle(cornerRadius: radius + 3, style: .continuous).strokeBorder(tint.opacity(0.26), lineWidth: 3).padding(-3) }
            shape.fill(on ? look.cardOn : look.card)
            shape.strokeBorder(on ? tint : look.line, lineWidth: 1)
        }
    }

    private func mark(on: Bool) -> some View {
        ZStack {
            Circle().strokeBorder(on ? tint : look.third, lineWidth: 1.5)
            if on {
                Circle().fill(tint)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(SetupLook.onTint)
            }
        }
        .frame(width: 24, height: 24)
    }

    /// Both in one form, as beside Touch Mode in Settings: Recommended green, Experimental amber (Noah, 2026-12-27).
    private func badgeFace(_ badge: SetupCopy.Badge) -> some View {
        let recommended = badge == .recommended
        let ink = recommended ? Color(hex: look.light ? 0x1A6638 : 0x84DDA3) : Color(hex: look.light ? 0x8A4B00 : 0xFFC46B)
        return Text(badge.title)
            .font(.system(size: 11.5 * min(textScale, 2), weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(ink)
            .padding(.horizontal, 8)
            .frame(minHeight: 20)
            .background {
                Capsule().fill(recommended ? Color(hex: 0x50DC82, opacity: 0.15) : Color(hex: 0xFFB450, opacity: 0.15))
                Capsule().strokeBorder(ink.opacity(0.62), lineWidth: 1)
            }
    }

    // MARK: The icons and the styles

    private func icons(_ l: SetupLayout, _ fit: SetupLayout.Fit) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: l.iconsAcross), spacing: fit.tight ? 9 : 12) {
            ForEach(AppIconChoice.allCases) { icon in
                let on = icon == run.picks.icon
                Button { pick { $0.icon = icon } } label: {
                    Image(icon.previewImageName)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            GeometryReader { g in
                                RoundedRectangle(cornerRadius: g.size.width * 0.225 + 5, style: .continuous)
                                    .strokeBorder(tint, lineWidth: 2.5)
                                    .padding(-5)
                                    .opacity(on ? 1 : 0)
                            }
                        }
                        .scaleEffect(on ? 1.04 : 1)
                        .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.3), value: on)
                }
                .buttonStyle(Pressed(scale: 0.96))
                .disabled(iconChanging)
                .accessibilityLabel(icon.spoken)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        // On a wide page they would be larger than the pictures are.
        .frame(maxWidth: CGFloat(l.iconsAcross) * (fit == .full ? 106 : fit == .snug ? 74 : 56) - 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(SetupCopy.title(.icon, device: device))
    }

    private var styles: some View {
        HStack(alignment: .top, spacing: 7) {
            ForEach(CameraCorner.order, id: \.self) { style in
                let on = style == run.picks.camera
                Button { pick { $0.camera = style } } label: {
                    VStack(spacing: 5) {
                        // Settings' own tile of it.
                        CameraCornerPreview(style: style, battery: SetupHarness.battery)
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .frame(maxWidth: 44)
                            .padding(.horizontal, 4)
                        Text(style.name)
                            .font(.system(size: 11.5 * min(textScale, 1.5), weight: .medium))
                            .foregroundStyle(on ? look.text : look.second)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.7)
                            .lineLimit(2)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 7)
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity, minHeight: 74, maxHeight: .infinity, alignment: .top)
                    .background { ring(on: on, radius: 16) }
                    .contentShape(Rectangle())
                    .animation(.easeOut(duration: 0.25), value: on)
                }
                .buttonStyle(Pressed(scale: 0.96))
                .accessibilityLabel(style.name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(SetupCopy.title(.camera, device: device))
    }

    // MARK: Find your Mac

    /// Where Sill for Mac comes from, and its address to the Mac by AirDrop or however the share sheet offers; with the largest text
    /// the button under the words, which need the width.
    private func macRow(_ l: SetupLayout) -> some View {
        let under = typeSize.isAccessibilitySize
        // A Mac this device is paired with: itself, found, in Sill for Mac's place.
        var known: (name: String, sentence: String)?
        if case .known(let macs) = finds { known = SetupCopy.Mac.known(macs, device: device) }
        let row = under ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        return row {
            if l.column.width >= 300, !under { SetupGlyph(kind: .mac).frame(width: 34, height: 30) }
            VStack(alignment: .leading, spacing: 1) {
                Text(known?.name ?? SetupCopy.Mac.name).font(.system(size: 16 * textScale, weight: .semibold))
                    .lineLimit(known == nil ? nil : 2)
                Text(known?.sentence ?? SetupCopy.Mac.sentence)
                    .font(.system(size: 13.5 * textScale))
                    .foregroundStyle(look.second)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if known != nil {
                mark(on: true).accessibilityHidden(true)
            } else {
                ShareLink(item: SillLinks.download) {
                    Text(SetupCopy.Mac.send)
                        .font(.system(size: 14 * min(textScale, 1.5), weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(look.text)
                        .padding(.horizontal, 13)
                        .frame(minHeight: 34)
                        .background(Capsule().fill(look.cardOn))
                        .overlay(Capsule().strokeBorder(look.line, lineWidth: 1))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.vertical, known == nil ? 6 : 12)
        .background { ring(on: known != nil, radius: 20) }
    }

    // MARK: The line under the choices

    @ViewBuilder private func notes(_ l: SetupLayout, _ fit: SetupLayout.Fit) -> some View {
        // Where the cards have the names alone for want of room, the picked one's sentence comes here.
        let size = (l.kind == .side || fit.tight ? 12.5 : 13.5) * textScale, whole = l.sentences && !fit.sentences
        Group {
            switch run.page {
            case .welcome: EmptyView()
            // The room is the longest line's whichever is picked, so nothing moves with a pick.
            case .touch: note(run.picks.touch, of: SetupCopy.touchOrder, size) { Text(SetupCopy.touch($0).line(whole: whole)) }
            case .keyboard: note(run.picks.keyboardByItself, of: [true, false], size) { Text(SetupCopy.keyboard(byItself: $0).line(whole: whole)) }
            case .sound: note(run.picks.muted, of: [false, true], size) { Text(SetupCopy.sound(muted: $0, device: device).line(whole: whole)) }
            case .desktop: note(run.picks.ownDesktop, of: [true, false], size) { Text(desktopWords($0).line(whole: whole)) }
            case .icon:
                if iconFailed {
                    Label(AppIconChoice.Copy.failed, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: size))
                        .foregroundStyle(.orange)
                } else {
                    note(run.picks.icon, of: AppIconChoice.allCases, size) { icon in
                        let words = SetupCopy.iconNote(icon)
                        return Text(words.name).font(.system(size: size, weight: .semibold)).foregroundColor(look.second) + Text(words.rest)
                    }
                }
            case .camera: note(run.picks.camera, of: CameraCorner.order, size) { Text(SetupCopy.cameraNote($0)) }
            case .find:
                // A Mac that was used from here has had its tour's turn.
                if !finds.knows { Text(SetupCopy.Mac.tour).font(.system(size: size)).foregroundStyle(look.third) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 2)
        .padding(.top, l.kind == .side || fit.tight ? 6 : 10)
    }

    private func note<T: Hashable>(_ picked: T, of all: [T], _ size: CGFloat, _ words: @escaping (T) -> Text) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(all, id: \.self) { one in
                words(one)
                    .font(.system(size: size))
                    .foregroundStyle(look.third)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(one == picked ? 1 : 0)
                    .accessibilityHidden(one != picked)
            }
        }
        .animation(.easeOut(duration: 0.18), value: picked)
    }

    // MARK: The two buttons

    private func foot(_ l: SetupLayout) -> some View {
        let words = SetupCopy.go(run.page, last: pages.last == run.page, again: again)
        let stacked = !l.beside || typeSize.isAccessibilitySize
        let large = Button(action: go) {
            Text(words)
                .font(.system(size: 17 * min(textScale, 1.6), weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(SetupLook.onTint)
                .frame(maxWidth: .infinity, minHeight: l.buttonHeight)
                .background {
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(1), tint], startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().fill(LinearGradient(colors: [.white.opacity(0.24), .clear], startPoint: .top, endPoint: .bottom)))
                        .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
                        .shadow(color: tint.opacity(0.42), radius: 12, y: 8)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(Pressed(scale: 0.97))
        .disabled(iconChanging || asking)
        let quiet = Button(action: notNow) {
            Text(SetupCopy.notNow)
                .font(.system(size: 15 * min(textScale, 1.6), weight: .medium))
                .lineLimit(1)
                .foregroundStyle(look.third)
                .padding(.horizontal, l.kind == .tall ? 22 : l.kind == .side ? 12 : 16)
                .frame(maxWidth: stacked ? .infinity : nil, minHeight: stacked ? 44 : l.buttonHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(iconChanging || asking)
        // The large button first for VoiceOver, wherever it stands.
        return Group {
            if stacked {
                VStack(spacing: 0) { large; quiet }
            } else {
                HStack(spacing: 8) { quiet; large.accessibilitySortPriority(1) }
            }
        }
        .animation(.easeOut(duration: 0.45), value: hue)
    }

    // MARK: What a finger does

    private func pick(_ change: (inout SetupPicks) -> Void) {
        guard !turning, !iconChanging, !asking else { return }
        let before = run.picks
        change(&run.picks)
        iconFailed = false
        turn += 1
        guard run.picks != before else { return }
        if run.page == .icon {
            let landing = UIImpactFeedbackGenerator(style: .soft)
            landing.prepare()
            DispatchQueue.main.asyncAfter(deadline: .now() + (moves ? 0.45 : 0)) { landing.impactOccurred() }
        } else {
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    private func go() {
        guard !turning, !iconChanging, !asking else { return }
        if case .icon(let icon)? = run.write { change(to: icon); return }
        if let write = run.write { store(write) }
        follow(run.confirmed(in: pages))
    }

    private func notNow() {
        guard !turning, !iconChanging, !asking else { return }
        iconFailed = false
        follow(run.declined(in: pages))
    }

    /// Back: the page before. On the first page of a run from Settings, back to Settings, as Not Now on the rest.
    private func back() {
        guard !turning, !iconChanging, !asking else { return }
        iconFailed = false
        if let page = run.back(in: pages) { show(page, forward: false) } else if again { finish(done: false) }
    }

    private func follow(_ next: SetupRun.Next) {
        // The questions passed over so far, for the Settings Tour's last card; a run left by quitting has kept its own.
        if !SetupHarness.mock { SettingsTourStore.keep(skipped: run.skipped) }
        switch next {
        case .page(let page): show(page, forward: true)
        case .over(let done): finish(done: done)
        case .search:
            // iOS asks now, over this page, whose words said why; whatever is answered, that is the setup's end. Where iOS has its
            // answer already nothing comes up, and the setup ends a moment later; at once where the search was never held (put off).
            guard finds == .asks else { finish(done: true); return }
            asking = true
            SetupMemory.shared.startSearch()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.2))
                if asking, !askShown { finish(done: true) }
            }
        }
    }

    private func finish(done: Bool) {
        asking = false
        askShown = false
        if done { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        #if DEBUG
        print("setup: over (\(done ? "done" : "Not Now"))")
        #endif
        over(done)
    }

    /// The page goes to one side and the next comes from the other, a part after a part; the buttons stay. Under Reduce Motion the
    /// one fades into the other.
    private func show(_ page: SetupPage, forward: Bool) {
        turning = true
        let way: CGFloat = forward == (direction == .leftToRight) ? 1 : -1
        withAnimation(.easeOut(duration: 0.18)) {
            hidden = true
            if !reduceMotion { beside = -34 * way }
        } completion: {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                run.go(to: page)
                turn += 1
                if !reduceMotion { beside = 46 * way }
            }
            // A turn of the run loop later, so that the new page is laid out where it comes from.
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.45)) {
                    hidden = false
                    beside = 0
                }
                turning = false
                titleFocused = true
                AccessibilityNotification.ScreenChanged().post()
            }
        }
    }

    private func edgeSwipe(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 20).onEnded { drag in
            let right = direction == .rightToLeft
            let from = right ? size.width - drag.startLocation.x : drag.startLocation.x
            let went = right ? -drag.translation.width : drag.translation.width
            if from < 30, went > 60, went > 1.5 * abs(drag.translation.height) { back() }
        }
    }

    // MARK: What it stores

    /// Each choice in its setting's own place; nowhere in the harness, whose defaults are the simulator's own.
    private func store(_ write: SetupWrite) {
        #if DEBUG
        print("setup: \(SetupHarness.mock ? "would store" : "stores") \(write)")
        if SetupHarness.mock { return }
        #endif
        let defaults = UserDefaults.standard
        switch write {
        case .touch(let mode): defaults.set(mode.rawValue, forKey: TouchMode.defaultsKey)
        case .keyboard(let on):
            defaults.set(on, forKey: TextFieldKeyboard.key)
            client.updateTextFocusAsk()     // run again over a stream: a Mac told to stop looking at its text fields looks again now
        case .mute(let on): client.setSoundMuted(on)
        case .desktop(let own) where again:
            // Settings' own switch on this Mac, now, as another desktop was picked than it has (SetupRun.write). It shows first, and
            // the answer that waits for the next Mac, where the first run left one, is this one.
            client.changeSettings(HostSettingsChange(virtualDesktop: own))
            if own { client.setStartsOnVirtualDesktop(true) }
            if StreamClient.setupDesktop != nil { defaults.set(own, forKey: SetupPolicy.desktopKey) }
        case .desktop(let own):
            // It shows first: this device's own Start on the Virtual Desktop, off again if the other card is taken after all.
            if own || defaults.bool(forKey: SetupPolicy.desktopKey) { client.setStartsOnVirtualDesktop(own) }
            defaults.set(own, forKey: SetupPolicy.desktopKey)
        case .camera(let style): defaults.set(style.rawValue, forKey: CameraCorner.key)
        case .icon: break       // iOS keeps it (`change`)
        }
    }

    /// The icon changes once, here: iOS says so with an alert of its own. Where it refuses, the page stays and says that.
    private func change(to icon: AppIconChoice) {
        iconFailed = false
        guard case .set(let name) = AppIconChoice.request(icon, from: AppIconNow.alternateName()) else {
            follow(run.confirmed(in: pages))
            return
        }
        #if DEBUG
        if SetupHarness.mock || AppIconNow.standIn != nil {
            print("setup: would ask iOS for \(name ?? "the primary icon")")
            follow(run.confirmed(in: pages))
            return
        }
        #endif
        iconChanging = true
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(name)
                AppIconNow.refresh()
                iconChanging = false
                follow(run.confirmed(in: pages))
            } catch {
                iconChanging = false
                iconFailed = true
                AccessibilityNotification.Announcement(AppIconChoice.Copy.failed).post()
                #if DEBUG
                print("setup: iOS did not change the icon: \(error)")
                #endif
            }
        }
    }
}

// MARK: - Parts

private extension View {
    /// This view at `rect` of a screen `size`, both from the leading edge, so right to left mirrors it.
    func placed(_ rect: CGRect, in size: CGSize) -> some View {
        frame(width: max(0, rect.width), height: max(0, rect.height))
            .padding(.leading, max(0, rect.minX))
            .padding(.top, max(0, rect.minY))
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// A page's part on its way out or in: `order` parts come one after another.
private struct PageMotion: ViewModifier {
    let beside: CGFloat
    let hidden: Bool
    let order: Int
    let still: Bool

    func body(content: Content) -> some View {
        content
            .offset(x: still ? 0 : beside * (1 + 0.12 * CGFloat(order)))
            .opacity(hidden ? 0 : 1)
    }
}

private struct Pressed: ButtonStyle {
    let scale: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Words whose lines are about as long as each other: as narrow as they go without another line.
private struct Balanced: Layout {
    /// The widest word's width: in less it would be broken in its middle ("Welcom / e to Sill", with the largest text).
    let least: CGFloat
    static func widest(_ title: String, size: CGFloat) -> CGFloat {
        let font = UIFont.systemFont(ofSize: size, weight: .heavy)
        return title.split(separator: " ").map { NSAttributedString(string: String($0), attributes: [.font: font]).size().width }.max() ?? 0
    }

    private func fit(_ proposal: ProposedViewSize, _ words: LayoutSubview) -> CGSize {
        let whole = words.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        guard let width = proposal.width, width.isFinite, width > 0, words.sizeThatFits(.unspecified).width > width else { return whole }
        var low = min(width, max(width / 2, least)), high = width
        for _ in 0..<7 {
            let middle = (low + high) / 2, size = words.sizeThatFits(ProposedViewSize(width: middle, height: nil))
            if size.height > whole.height + 0.5 || size.width > middle + 0.5 { low = middle } else { high = middle }
        }
        return CGSize(width: high.rounded(.up), height: whole.height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first.map { fit(proposal, $0) } ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

/// The page's words, first, and the picture over them where the two share a column: where each goes in `room` (SetupLayout.parts). The
/// words are asked what they need in the room they have, so they come as large as they fit it (`fitted`); longer ones scroll.
private struct PageParts: Layout {
    let room: CGFloat
    let wordsFrom: CGFloat
    let split: CGFloat?

    private func words(_ width: CGFloat) -> ProposedViewSize { ProposedViewSize(width: width, height: max(0, room - wordsFrom)) }

    private func places(_ width: CGFloat, _ subviews: Subviews) -> (picture: CGFloat, from: CGFloat, words: CGFloat) {
        guard let first = subviews.first else { return (0, 0, 0) }
        let h = first.sizeThatFits(words(width)).height
        guard subviews.count > 1 else { return (0, max(0, (room - h) / 2), h) }
        let parts = SetupLayout.parts(room: room, words: h, split: split)
        return (parts.picture, max(parts.words, wordsFrom), h)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320, p = places(width, subviews)
        return CGSize(width: width, height: max(room, p.from + p.words))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let p = places(bounds.width, subviews)
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.minY + p.from), proposal: words(bounds.width))
        if subviews.count > 1 { subviews[1].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: p.picture)) }
    }
}

/// A card's name with its badge right after it on its line, or under it where the two do not fit.
private struct NameAndBadge<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { content }.fixedSize()
            VStack(alignment: .leading, spacing: 3) { content }
        }
    }
}

/// The choices' own small drawings, on a grid of 30 (the Mac's 34 by 30), in the words' colour.
struct SetupGlyph: View {
    enum Kind { case direct, native, trackpad, keyboardUp, keyboard, plays, quiet, ownDesktop, mac }
    let kind: Kind

    var body: some View {
        Canvas { context, size in
            let k = size.height / 30
            context.scaleBy(x: k, y: k)
            let line = StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
            func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
            func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
            }
            func through(_ points: [(CGFloat, CGFloat)], closed: Bool = false) -> Path {
                Path { p in
                    p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
                    if closed { p.closeSubpath() }
                }
            }
            func touch(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ ring: CGFloat) {
                context.fill(circle(x, y, r), with: .foreground)
                var faint = context
                faint.opacity = 0.55
                faint.stroke(circle(x, y, ring), with: .foreground, style: line)
            }
            func keys(_ y: CGFloat) {
                context.stroke(rounded(3.5, y, 23, 12, 3.5), with: .foreground, style: line)
                for x in [8, 12, 16, 20] as [CGFloat] { context.stroke(through([(x, y + 4), (x + 0.01, y + 4)]), with: .foreground, style: line) }
                context.stroke(through([(10.5, y + 8), (19.5, y + 8)]), with: .foreground, style: line)
            }
            func speaker() {
                let horn = through([(4, 12), (8, 12), (14, 7), (14, 23), (8, 18), (4, 18)], closed: true)
                context.fill(horn, with: .foreground)
                context.stroke(horn, with: .foreground, style: line)
            }
            switch kind {
            case .direct: touch(15, 15, 5.5, 10.5)
            case .native: touch(10, 19.5, 4, 7.5); touch(20, 10.5, 4, 7.5)
            case .trackpad:
                context.stroke(rounded(3.5, 6, 23, 18, 5), with: .foreground, style: line)
                context.fill(through([(11.5, 10), (11.5, 19.5), (14, 17.5), (15.7, 21.3), (17.4, 20.5), (15.7, 16.8), (19, 16.8)], closed: true), with: .foreground)
            case .keyboard: keys(9)
            case .keyboardUp:
                keys(13)
                context.stroke(through([(15, 9.5), (15, 3.5)]), with: .foreground, style: line)
                context.stroke(through([(12, 6.2), (15, 3.2), (18, 6.2)]), with: .foreground, style: line)
            case .plays:
                speaker()
                for (r, half) in [(5.0, 44.4), (10.0, 44.4)] {
                    context.stroke(Path { $0.addArc(center: CGPoint(x: 14.4, y: 15), radius: r, startAngle: .degrees(-half), endAngle: .degrees(half), clockwise: false) },
                                   with: .foreground, style: line)
                }
            case .quiet:
                speaker()
                context.stroke(through([(19.5, 11.5), (26, 18.5)]), with: .foreground, style: line)
                context.stroke(through([(26, 11.5), (19.5, 18.5)]), with: .foreground, style: line)
            case .ownDesktop:
                context.stroke(rounded(3.5, 6, 23, 18, 4), with: .foreground, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round, dash: [3.6, 3.4]))
                context.stroke(through([(15, 11.5), (15, 18.5)]), with: .foreground, style: line)
                context.stroke(through([(11.5, 15), (18.5, 15)]), with: .foreground, style: line)
            case .mac:
                context.translateBy(x: (size.width / k - 34) / 2, y: 0)      // in a card's square too
                context.stroke(rounded(3, 3.5, 28, 19, 3.5), with: .foreground, style: line)
                context.stroke(through([(12.5, 27), (21.5, 27)]), with: .foreground, style: line)
                context.stroke(through([(17, 22.5), (17, 27)]), with: .foreground, style: line)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - A Mac that kept its own desktops

/// The notice when this Mac kept a choice made there over the one picked in the setup (SetupCarry's `notice`): said once, after the
/// tour, and closed by the person alone. It looks as HDRNoticeCard and stands where that does (StreamScreen).
struct SetupKeptCard: View {
    let mac: String
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(SetupCopy.Kept.title(mac: mac)).fontWeight(.semibold).foregroundStyle(Palette.text)
            Text(SetupCopy.Kept.body(device: StreamClient.deviceWord)).foregroundStyle(Palette.barLabel)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.trailing, 32)         // clear of the X, which reaches past the title's line
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .font(.footnote)
        .padding(.horizontal, 14)
        .padding(.vertical, 15)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.bar))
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
            .accessibilityLabel(SetupCopy.Kept.close)
        }
        .shadow(color: .black.opacity(0.5), radius: 15, y: 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - The harness

/// The setup's launch arguments, DEBUG only (docs/BUILD-AND-RUN.md):
/// - `-SillSetup <page>[:<choice>]`: that page (SetupPage's names) with that choice picked (Touch Mode's, `itself|ask`,
///   `play|quiet`, `own|mac`, an icon's or a style's own name), on the harness's screen (`-SillLayout`) or, without one, in the app as a new
///   person has it. `-SillSetupAgain 1`: as Set Up Sill Again runs it; `-SillSetupOver 1`: over the stream screen, where it runs.
/// - `-SillSetupAt <s>|end|play`: the picture stopped at that second of its play, on its last moment, or playing; without it
///   stopped where the mockup's stills have it (`SetupScene.photo`), the lights standing.
/// - `-SillSetupLook light|dark`; `-SillSetupCamera 1`: Around the Camera's page on a device without it.
/// - `-SillSetupPress '<s> go|skip|back; …'`: a stand-in for a finger, each so many seconds after the setup came.
/// - `-SillSetupMac '<name>[|<name>…]'`: Find your Mac as it is with those Macs paired already (a setup that was put off).
/// - `-SillSetupKept 1`, on the mock's stream: the notice that the Mac kept its own desktops.
/// On the harness's screen nothing is stored and iOS is asked for nothing; the console says what would be.
enum SetupHarness {
    struct Asked {
        let page: SetupPage
        let choice: String?

        func apply(_ on: inout SetupPage, _ picks: inout SetupPicks) {
            on = page
            guard let choice else { return }
            switch page {
            case .touch: picks.touch = TouchMode(rawValue: choice) ?? picks.touch
            case .keyboard: picks.keyboardByItself = choice == "itself"
            case .sound: picks.muted = choice == "quiet"
            case .desktop: picks.ownDesktop = choice == "own"
            case .icon: picks.icon = AppIconChoice(rawValue: choice) ?? picks.icon
            case .camera: picks.camera = CameraCorner.Style(rawValue: choice) ?? picks.camera
            case .welcome, .find: break
            }
        }
    }

    #if DEBUG
    private static func word(_ key: String) -> String? { UserDefaults.standard.string(forKey: key) }
    static let asked: Asked? = word("SillSetup").flatMap { raw in
        let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
        return parts.first.flatMap(SetupPage.init(rawValue:)).map { Asked(page: $0, choice: parts.count > 1 ? parts[1] : nil) }
    }
    static let again = UserDefaults.standard.bool(forKey: "SillSetupAgain")
    static let overStream = UserDefaults.standard.bool(forKey: "SillSetupOver")
    static let camera = UserDefaults.standard.bool(forKey: "SillSetupCamera")
    static let light: Bool? = word("SillSetupLook").map { $0 == "light" }
    static let iconFailed = asked != nil && UserDefaults.standard.bool(forKey: "SillAppIconFailed")
    static let macs = word("SillSetupMac").map { $0.split(separator: "|").map(String.init) }
    /// The harness's screen: a mock.
    static let mock = word("SillLayout") != nil
    /// The pictures and the lights stand still for a photo.
    static let still = asked != nil && word("SillSetupAt") != "play" && word("SillSetupPress") == nil
    static func moment(_ scene: SetupScene) -> Double? {
        guard still else { return nil }
        guard let at = word("SillSetupAt") else { return scene.photo }
        return at == "end" ? 60 : Double(at)
    }

    @MainActor static func press(go: () -> Void, skip: () -> Void, back: () -> Void) async {
        for step in (word("SillSetupPress") ?? "").split(separator: ";") {
            let words = step.split(separator: " ")
            guard words.count == 2, let after = Double(words[0]) else { print("setup: cannot read \(step)"); return }
            try? await Task.sleep(for: .seconds(after))
            guard !Task.isCancelled else { return }
            print("setup: a stand-in presses \(words[1])")
            switch words[1] {
            case "go": go()
            case "skip": skip()
            case "back": back()
            default: print("setup: cannot read \(step)")
            }
        }
    }
    #else
    static let asked: Asked? = nil
    static let camera = false, still = false, iconFailed = false, mock = false
    static let light: Bool? = nil
    static let macs: [String]? = nil
    static func moment(_ scene: SetupScene) -> Double? { nil }
    #endif

    /// The Mac Battery before any Mac: the charge Settings' own tile of it shows then (CameraCornerPreview).
    static let battery = MacBattery(percent: 64)
}
