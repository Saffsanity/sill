#if DEBUG
import SwiftUI
import StreamProtocol

// DEBUG: what the layout harness has for a device that is folded and turned while Sill runs (`-SillLayout device`,
// ContentView's contract; Scripts/harness-photos.sh's `--then`): a mock Mac whose Virtual Desktop follows this device's
// picture, a desktop drawn in it, and the harness's word for what a finger would do between two folds.

/// `--then=S:do=WHAT` of Scripts/harness-photos.sh: the script posts a Darwin notification inside the simulator
/// (`notifyutil -p me.saffer.sill.harness.WHAT`), so the keyboard, Full Screen and the swipe in come in step with the
/// folds the script makes, never by a guess of how long those take. The mock harness alone listens (a DEBUG build with
/// `-SillLayout` and no live session), so nothing reaches a Mac.
enum HarnessDo: String, CaseIterable {
    /// The Keyboard button.
    case keyboard
    /// Settings › Full Screen, or its way back without the swipe.
    case fullscreen
    /// The swipe in from the left edge, played.
    case swipe

    static let prefix = "me.saffer.sill.harness."
    private static var act: ((HarnessDo) -> Void)?

    /// The stream screen on screen does what the script says, until another one listens.
    static func listen(_ act: @escaping (HarnessDo) -> Void) {
        let first = Self.act == nil
        Self.act = act
        guard first else { return }
        for what in allCases {
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, name, _, _ in
                guard let raw = name?.rawValue as String?, let what = HarnessDo(rawValue: String(raw.dropFirst(HarnessDo.prefix.count))) else { return }
                DispatchQueue.main.async {
                    print("harness: do \(what.rawValue)")
                    HarnessDo.act?(what)
                }
            }, (prefix + what.rawValue) as CFString, nil, .deliverImmediately)
        }
    }
}

/// DEBUG `-SillMockVirtualDesktop 1` (ContentView's contract): the harness's mock Mac streams its Virtual Desktop, made at
/// the size of the space the picture has on this device and following it, as a Mac's does (the host's
/// VirtualDesktopSize, rule A: the viewport's panel, an iPhone's pixel for pixel, no side under 540 points and one of 800
/// at least; at once when only Full Screen or the controls changed it, after a second still when the device turned or
/// folded). So a photo shows what the layouts make of a picture whose shape they gave the Mac themselves
/// (docs/steps/2026-12-22-duo-layout-state.md). Nothing here reaches a Mac or makes a display.
enum MockVirtualDesktop {
    static let on = UserDefaults.standard.bool(forKey: "SillMockVirtualDesktop")
    /// The last viewport's room: the same again, and the change was a tap.
    private static var room: ViewportRoom?
    private static var pending: DispatchWorkItem?
    /// How long the Mac takes to resize the display and send its first picture (0.3 to 0.4 s on Noah's Mac, 2026-11-24).
    private static let took = 0.4

    /// The mock's Mac on the last of two stops, its Virtual Desktop, with no picture until the first viewport makes it.
    static func seed(_ client: StreamClient) {
        guard on else { return }
        client.active = .desktop
        client.hostDesktopDisplays = 2
        client.hostDesktopDisplay = 2
        client.hostDesktopVirtual = 2
        client.hostDesktopDisplayNames = ["Built-in Retina Display", DesktopDisplays.virtualDesktopName]
        client.videoSize = .zero
    }

    /// A viewport goes to the mock's Mac (StreamClient.sendViewport): its display takes that shape.
    static func follow(_ v: Viewport, _ client: StreamClient) {
        guard on, client.mockDiscovery, client.active == .desktop else { return }
        let tap = v.room != nil && v.room == room
        room = v.room
        pending?.cancel()
        let made = size(v)
        let work = DispatchWorkItem { [weak client] in
            guard let client, client.active == .desktop, client.videoSize != made else { return }
            print("mock: the Virtual Desktop follows: \(Int(made.width / 2))×\(Int(made.height / 2)) pt @2× for a picture of "
                  + "\(Int(v.width.rounded()))×\(Int(v.height.rounded())) pt" + (tap ? " (a tap)" : " (a turn or a fold, or its first)"))
            client.videoSize = made
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + took + (tap ? 0 : 1), execute: work)
    }

    /// The display a Mac makes for viewport `v`, in pixels: an iPhone's own pixels as a 2x desktop, grown evenly to the
    /// least macOS keeps at 2x.
    static func size(_ v: Viewport) -> CGSize {
        let scale = v.screen?.scale ?? 3
        var w = v.width * scale / 2, h = v.height * scale / 2
        let grow = max(1, 540 / min(w, h), 800 / max(w, h))
        w = (w * grow).rounded(.down); h = (h * grow).rounded(.down)
        return CGSize(width: w * 2, height: h * 2)
    }
}

/// The harness's `-SillPictureFill desktop`: a Mac's desktop drawn where the picture shows, laid out in the Mac's own points
/// (the frame's pixels at 2x) and scaled as the picture is, so a photo shows how large its things are on the device: a menu
/// bar, a window with text at 13 points, a Dock.
struct HarnessDesktop: View {
    let videoSize: CGSize

    var body: some View {
        GeometryReader { geo in
            let points = CGSize(width: videoSize.width / 2, height: videoSize.height / 2)
            let fit = min(geo.size.width / points.width, geo.size.height / points.height)
            desktop(points)
                .frame(width: points.width, height: points.height)
                .clipped()
                .scaleEffect(fit)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func desktop(_ size: CGSize) -> some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(hex: 0x3B6FB5), Color(hex: 0x6C4FA3), Color(hex: 0xC9736B)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(spacing: 18) {
                Image(systemName: "apple.logo")
                Text("Notes").fontWeight(.bold)
                ForEach(["File", "Edit", "Format", "View", "Window", "Help"], id: \.self) { Text($0) }
                Spacer(minLength: 0)
                Text("9:41")
            }
            .font(.system(size: 13))
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(width: size.width, height: 26)
            .background(Color.black.opacity(0.28))

            window
                .frame(width: size.width * 0.72, height: max(120, size.height - 26 - 40 - 96))
                .offset(y: 26 + 24)

            VStack {
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    ForEach(Array([0x2F62C4, 0x4A55C9, 0x1F7A45, 0x8A6A10, 0xA3475F, 0x1F6F8B, 0x3A3D44].enumerated()), id: \.offset) { _, colour in
                        RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(hex: UInt32(colour))).frame(width: 48, height: 48)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.26)))
                .padding(.bottom, 6)
            }
        }
    }

    private var window: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) { Circle().fill(Color(hex: $0)).frame(width: 12, height: 12) }
                Spacer(minLength: 0)
                Text("Packing list").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(Color(hex: 0xE9E9EC))
            VStack(alignment: .leading, spacing: 8) {
                Text("Packing list").font(.system(size: 22, weight: .bold))
                ForEach(["Passport and tickets", "Charger, cable and the small battery", "Two shirts, one jacket", "Headphones",
                         "The book from the table by the door", "Swimming things", "A card for Grandma"], id: \.self) { line in
                    HStack(spacing: 8) {
                        Circle().strokeBorder(Color(hex: 0xC2A21E), lineWidth: 1.5).frame(width: 15, height: 15)
                        Text(line).font(.system(size: 13))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white)
        }
        .foregroundStyle(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
    }
}
#endif
