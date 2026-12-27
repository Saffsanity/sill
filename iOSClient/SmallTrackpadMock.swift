#if DEBUG
import SwiftUI
import StreamProtocol

/// DEBUG `-SillSmallTrackpad under|beside|corner`: three mockups of a Small Trackpad on the iPhone Duo open flat (Noah,
/// 2026-12-22, of the layout a wrong shape had left him in: "this small trackpad view would be a good option as a switch in
/// settings for the app on Duo"). Drawn with the app's own controls, which work, so they can be photographed and tried;
/// there is no switch and nothing is stored until he picks one (docs/steps/2026-12-22-duo-layout-state.md). Only open
/// flat: the laptop pose keeps its halves and the cover its own arrangement.
///
/// | | upright (669×951) | on its side (951×669) |
/// |---|---|---|
/// | none, as now | the picture 653×408, the trackpad 641×347 | the picture 935×567, no keys and no trackpad |
/// | `under` | the picture 653×555, the rows as now, the trackpad 641×200 | one band under the picture: the keys in two rows, the trackpad after them |
/// | `beside` | the picture 653×709: the bar and the keys in two rows, the trackpad beside both | a column beside the picture: the keys four rows of three, the trackpad under them |
/// | `corner` | the picture 653×755, the bar and the keys under it, the trackpad over its corner | the picture as now, the trackpad over its corner |
enum SmallTrackpadMock: String {
    case under, beside, corner

    static let current = UserDefaults.standard.string(forKey: "SillSmallTrackpad").flatMap(SmallTrackpadMock.init(rawValue:))

    /// Beside: the block of the bar over two rows of keys, and the trackpad's width.
    static let besideHeight: CGFloat = 192
    static let besidePad: CGFloat = 229
    /// Corner: the trackpad over the picture's corner, and its distance from the picture's edges.
    static let cornerPad = CGSize(width: 244, height: 172)
    static let cornerInset: CGFloat = 12
    /// On its side: the band under the picture, and the column beside it.
    static let bandHeight: CGFloat = 116
    static let columnWidth: CGFloat = 236

    /// Upright, open flat: where the picture's pane ends and the controls begin; `natural` without a mockup, in the
    /// laptop pose and off the Duo.
    static func upright(_ natural: DuoPosture.PortraitSplit, size: CGSize, metrics: PortraitMetrics, fold: FoldInfo) -> DuoPosture.PortraitSplit {
        guard let mock = current, fold == .known(nil) else { return natural }
        let controls: CGFloat
        switch mock {
        case .under: controls = metrics.controlsHeight + DuoPosture.minimumTrackpad
        case .beside: controls = metrics.padTop + besideHeight + metrics.padBottom
        case .corner: controls = metrics.controlsHeight
        }
        return DuoPosture.PortraitSplit(picture: size.height - controls, controls: size.height - controls)
    }
}

/// What the mockups' controls need of the stream screen.
struct SmallTrackpadControls {
    let client: StreamClient
    @Binding var latched: KeyModifiers
    @Binding var locked: KeyModifiers
    @Binding var windowMenu: UInt32?
    let keyboardShown: Bool
    let toggleKeyboard: () -> Void

    func keys(_ metrics: PortraitMetrics) -> some View {
        KeyRow(metrics: metrics, keys: .full, latched: $latched, locked: $locked, keyboardShown: keyboardShown,
               send: { client.sendFromKeyRow($0) }, toggleKeyboard: toggleKeyboard, showSpotlight: client.active == .desktop)
    }

    /// The app's trackpad, its stroke as far down as across (DuoPane.padSpan).
    func pad(_ size: CGSize) -> some View {
        Trackpad(send: { client.sendInput($0) }, setPointer: { client.setOwnPointer($0, from: .trackpad) },
                 feed: { let f = client.pointerFeedState; return (f.anchor, f.reseeds) },
                 onFingers: { client.trackpadFingers($0) }, latched: latched, onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                 locked: locked,
                 verticalSpan: client.videoSize.width > 0 ? size.width * client.videoSize.height / client.videoSize.width : nil,
                 sendGesture: { client.sendGesture($0, fingers: $1) }, fingersSilent: { client.fingersSilent(strokeBeganAt: $0) },
                 hintShown: false)
            .frame(width: size.width, height: size.height)
    }

    /// The window bar in `beside`'s narrower block: the buttons as they are, the thumbnails' strip in what they leave.
    func bar(_ metrics: PortraitMetrics) -> some View {
        HStack(spacing: 12) {
            button("magnifyingglass", "Apps", metrics) {}
            WindowStrip(client: client, width: metrics.thumbWidth, height: metrics.thumbHeight, radius: metrics.thumbRadius,
                        spacing: metrics.thumbSpacing, pad: metrics.thumbPad, fade: metrics.thumbFade, badge: metrics.badge, menuFor: $windowMenu)
            TextScaleControl(scale: .constant(nil), open: .constant(false), width: metrics.buttonWidth, height: metrics.buttonHeight,
                             radius: metrics.buttonRadius, pointsPerStep: 36, available: client.textScaleSelectable)
            button(client.desktopButton.symbol, client.desktopButton.label, metrics, open: client.active == .desktop) { client.tapDesktop() }
            button("gearshape", "Settings", metrics) {}
        }
        .frame(height: metrics.barHeight)
    }

    private func button(_ symbol: String, _ label: String, _ metrics: PortraitMetrics, open: Bool = false,
                        action: @escaping () -> Void) -> some View {
        BarButton(open: open, width: metrics.buttonWidth, height: metrics.buttonHeight, radius: metrics.buttonRadius,
                  accessibilityLabel: label, action: action) {
            VStack(spacing: metrics.buttonSpacing) {
                Image(systemName: symbol).font(.system(size: metrics.buttonIcon)).foregroundStyle(open ? Palette.accent : Palette.text)
                Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(open ? Palette.accent : Palette.barLabel)
            }
        }
    }

    /// The trackpad over the picture's lower trailing corner.
    var corner: some View {
        pad(SmallTrackpadMock.cornerPad)
            .opacity(0.92)
            .shadow(color: .black.opacity(0.45), radius: 14, y: 5)
            .padding(8 + SmallTrackpadMock.cornerInset)
    }
}

/// Upright, over the halves' controls (PortraitStreamScreen's `controls`): `under` leaves them as they are at the smaller
/// size, `beside` draws its own block, `corner` keeps the bar and the keys (their trackpad has no room left) and puts the
/// trackpad over the picture above them.
struct SmallTrackpadUpright: ViewModifier {
    let controls: SmallTrackpadControls
    let metrics: PortraitMetrics
    let fold: FoldInfo

    func body(content: Content) -> some View {
        switch fold == .known(nil) ? SmallTrackpadMock.current : nil {
        case .beside?:
            HStack(spacing: 12) {
                VStack(spacing: metrics.rowGap) {
                    controls.bar(metrics)
                    controls.keys(metrics.mock(caps: 48, gap: 6, columns: 6))
                }
                controls.pad(CGSize(width: SmallTrackpadMock.besidePad, height: SmallTrackpadMock.besideHeight))
            }
            .padding(.horizontal, metrics.padSide)
            .padding(.top, metrics.padTop)
            .frame(maxHeight: .infinity, alignment: .top)
        case .corner?:
            content
                .clipped()
                .overlay(alignment: .topTrailing) {
                    controls.corner
                        .offset(y: -(SmallTrackpadMock.cornerPad.height + 2 * (8 + SmallTrackpadMock.cornerInset)))
                }
        default:
            content
        }
    }
}

/// On its side, round the stream's area under the bar (StreamScreen's `landscape`).
struct SmallTrackpadSide: ViewModifier {
    let mock: SmallTrackpadMock?
    let controls: SmallTrackpadControls

    func body(content: Content) -> some View {
        let metrics = PortraitMetrics.regular
        switch mock {
        case .under?:
            VStack(spacing: 0) {
                content
                HStack(spacing: 12) {
                    controls.keys(metrics.mock(caps: (SmallTrackpadMock.bandHeight - 8) / 2, gap: 8, columns: 6))
                    controls.pad(CGSize(width: 300, height: SmallTrackpadMock.bandHeight))
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }
        case .beside?:
            HStack(spacing: 0) {
                content
                VStack(spacing: metrics.rowGap) {
                    controls.keys(metrics.mock(caps: 48, gap: 8, columns: 3))
                    GeometryReader { geo in controls.pad(geo.size) }
                }
                .frame(width: SmallTrackpadMock.columnWidth)
                .padding(.vertical, 8)
                .padding(.trailing, 14)
                .padding(.leading, 6)
            }
        case .corner?:
            content.overlay(alignment: .bottomTrailing) { controls.corner }
        case nil:
            content
        }
    }
}

extension PortraitMetrics {
    /// These metrics with the key row in rows of `columns` caps.
    func mock(caps: CGFloat, gap: CGFloat, columns: Int) -> PortraitMetrics {
        PortraitMetrics(padTop: padTop, padSide: padSide, padBottom: padBottom, rowGap: rowGap, barHeight: barHeight,
                        buttonWidth: buttonWidth, buttonHeight: buttonHeight, buttonRadius: buttonRadius, buttonIcon: buttonIcon,
                        buttonSpacing: buttonSpacing, thumbWidth: thumbWidth, thumbHeight: thumbHeight, thumbRadius: thumbRadius,
                        thumbSpacing: thumbSpacing, thumbPad: thumbPad, thumbFade: thumbFade, badge: badge, capHeight: caps,
                        keyGap: gap, keyRowGap: 8, splitKeys: true, phone: false, keyColumns: columns)
    }
}
#endif
