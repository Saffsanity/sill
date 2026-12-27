import SwiftUI
import StreamProtocol

/// The setup's "Pick a style around the camera", drawn (SetupCamera has the places): the device upright and on its side with the
/// app's own style round its camera, live, and that style once more, closer. What lies under the style is Sill's screen in the
/// app's own colours, symbols and sizes. The styles move while the page shows, at the stream screen's resting rate.
struct SetupCameraPicture: View {
    let camera: SetupCamera
    let style: CameraCorner.Style
    let battery: MacBattery
    let moves: Bool

    var body: some View {
        GeometryReader { geo in
            let grid = SetupCamera.grid, k = min(geo.size.width / grid.width, geo.size.height / grid.height)
            ZStack(alignment: .topLeading) {
                phone(camera.upright)
                // The one in front stands clear of the one behind it.
                shape(camera.sideways, camera.sideways.device.face.duo?.parts.map(\.path) ?? [])
                    .stroke(.black.opacity(0.4), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
                phone(camera.sideways)
                closer
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.white.opacity(0.62), lineWidth: 1.2)
                    .frame(width: camera.marked.width, height: camera.marked.height)
                    .offset(x: camera.marked.minX, y: camera.marked.minY)
            }
            .frame(width: grid.width, height: grid.height, alignment: .topLeading)
            .scaleEffect(k, anchor: .center)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
        .accessibilityHidden(true)
    }

    private func screen(_ shown: SetupCamera.Shown) -> some View {
        ZStack(alignment: .topLeading) {
            SetupSillScreen(face: shown.device.face)
            CameraCornerPicture(style: style, place: shown.place, battery: battery, moves: moves)
                .offset(x: shown.place.area.minX, y: shown.place.area.minY)
            SetupSillScreen.Hardware(place: shown.place)
        }
        .frame(width: shown.size.width, height: shown.size.height, alignment: .topLeading)
        .background(.black)
    }

    /// The whole device at its scale: the Duo's own body (DuoBody), and the screen cut to its corners.
    @ViewBuilder private func phone(_ shown: SetupCamera.Shown) -> some View {
        if let duo = shown.device.face.duo { self.duo(duo, shown) } else { iPhone(shown) }
    }

    private func duo(_ duo: DuoBody, _ shown: SetupCamera.Shown) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(duo.parts.enumerated()), id: \.offset) { _, part in
                shape(shown, [part.path]).fill(Color(hex: part.colour))
                if part.edged { shape(shown, [part.path]).stroke(Color(hex: 0x7A7F8B), lineWidth: 1) }
            }
            screen(shown)
                .clipShape(Drawn(path: Path(duo.glassPath)))
                .scaleEffect(shown.scale, anchor: .topLeading)
                .frame(width: shown.size.width * shown.scale, height: shown.size.height * shown.scale, alignment: .topLeading)
                .offset(x: shown.at.x, y: shown.at.y)
        }
    }

    /// An iPhone at its scale, down to its foot.
    private func iPhone(_ shown: SetupCamera.Shown) -> some View {
        let ring = SetupCamera.ring, w = shown.size.width * shown.scale, h = shown.size.height * shown.scale, r = shown.device.face.corner * shown.scale
        return screen(shown)
            .scaleEffect(shown.scale, anchor: .topLeading)
            .frame(width: w, height: h, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
            .padding(ring)
            .background(RoundedRectangle(cornerRadius: r + ring, style: .continuous).fill(.black))
            .overlay(RoundedRectangle(cornerRadius: r + ring, style: .continuous).strokeBorder(Color(hex: 0x5A5F6B), lineWidth: 1.4))
            .frame(width: w + 2 * ring, height: shown.foot.map { $0 - shown.at.y + ring } ?? h + 2 * ring, alignment: .top)
            .clipped()
            .offset(x: shown.at.x - ring, y: shown.at.y - ring)
    }

    /// Paths of the device's own points where it stands on the picture.
    private func shape(_ shown: SetupCamera.Shown, _ paths: [CGPath]) -> Drawn {
        var all = Path()
        for p in paths { all.addPath(Path(p)) }
        return Drawn(path: all.applying(CGAffineTransform(a: shown.scale, b: 0, c: 0, d: shown.scale, tx: shown.at.x, ty: shown.at.y)))
    }
    private struct Drawn: Shape {
        let path: Path
        func path(in rect: CGRect) -> Path { path }
    }

    private var closer: some View {
        let window = camera.closer, k = camera.closerScale, shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return screen(camera.sideways)
            // Up to the corner of the real one's screen, which is round there.
            .clipShape(Drawn(path: Path(camera.sideways.device.face.duo?.glassPath ?? CGPath(rect: CGRect(origin: .zero, size: camera.sideways.size), transform: nil))))
            .offset(x: -camera.from.x, y: -camera.from.y)
            .scaleEffect(k, anchor: .topLeading)
            .frame(width: window.width, height: window.height, alignment: .topLeading)
            .background(.black)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.62), lineWidth: 1.5))
            .offset(x: window.minX, y: window.minY)
    }
}

/// Sill's screen in its own points on a device that is only drawn (SetupDevice.Face): the Mac's picture, the bar's or the phone's
/// rows of buttons and the trackpad, in the app's colours, symbols and sizes.
struct SetupSillScreen: View {
    let face: SetupDevice.Face

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            if face.sideways {
                Rectangle().fill(Palette.bar)
                    .frame(width: face.screen.width - bar, height: face.picture.minY)
                    .offset(x: bar)
            }
            Mac(size: face.picture.size)
                .clipShape(RoundedRectangle(cornerRadius: face.sideways ? 0 : 16, style: .continuous))
                .offset(x: face.picture.minX, y: face.picture.minY)
            ForEach(Array(face.rows.enumerated()), id: \.offset) { r, row in
                ForEach(Array(row.cells.enumerated()), id: \.offset) { c, cell in
                    content(row: r, cell: c, of: row.cells.count)
                        .frame(width: cell.width, height: row.height)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(lit(r, c) ? Palette.controlOpen : Palette.control))
                        .offset(x: cell.x, y: row.y)
                }
            }
            if let pad = face.trackpad {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Palette.trackpad)
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.1), lineWidth: 1))
                    .frame(width: pad.width, height: pad.height)
                    .offset(x: pad.minX, y: pad.minY)
            }
        }
        .frame(width: face.screen.width, height: face.screen.height, alignment: .topLeading)
    }

    /// Where the bar begins on its side: beside the camera's column.
    private var bar: CGFloat { face.rows.first?.cells.first.map { $0.x - 14 } ?? 0 }
    private func lit(_ row: Int, _ cell: Int) -> Bool { face.desktop == (row, cell) }

    private enum Cell { case symbol(String, String), size, window(String, UInt32), key(String) }
    private static let windows: [Cell] = [.window("Fi", 0x2F63C6), .window("No", 0x8A6A10), .window("Sa", 0x4A56C8), .window("Co", 0x1E6E88)]
    /// What each of `row`'s cells is: the phone's three rows upright; on its side one bar, Apps, the windows, the buttons.
    private func cells(_ row: Int, _ count: Int) -> [Cell] {
        let menus = Cell.symbol(MacMenuButton.symbol, "Menus"), desktop = Cell.symbol("rectangle.dashed", "Virtual"), settings = Cell.symbol("gearshape", "Settings")
        let apps = Cell.symbol("magnifyingglass", "Apps"), keyboard = Cell.symbol("keyboard", "Keyboard")
        if face.sideways { return [apps] + Self.windows.prefix(max(0, count - 6)) + [menus, .size, keyboard, desktop, settings] }
        switch row {
        case 0: return [apps, .size, keyboard, desktop, settings]
        case 1: return Self.windows.prefix(max(0, count - 1)) + [menus]
        default: return ["esc", "tab", "ctrl", "opt", "cmd", "shift", "←", "→"].map(Cell.key)
        }
    }

    @ViewBuilder private func content(row: Int, cell: Int, of count: Int) -> some View {
        let all = cells(row, count), on = lit(row, cell)
        if all.indices.contains(cell) {
            switch all[cell] {
            case .symbol(let symbol, let label):
                VStack(spacing: 4) {
                    Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(on ? Palette.accent : Palette.text).frame(height: 24)
                    word(label, on: on)
                }
            case .size:
                VStack(spacing: 4) {
                    Text("Aa").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.text).frame(height: 24)
                    word("Off", on: false)
                }
            case .key(let name): Text(name).font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.text)
            case .window(let app, let colour):
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.thumbBody)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach([0.72, 0.46, 0.62, 0.34], id: \.self) { w in Capsule().fill(.white.opacity(0.2)).frame(width: 74 * w, height: 3) }
                        }
                        .padding(8)
                    }
                    .overlay(alignment: .bottomLeading) {
                        Text(app).font(.system(size: 9, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: colour)))
                            .offset(x: -6, y: 5)
                    }
            }
        }
    }

    private func word(_ label: String, on: Bool) -> some View {
        Text(label)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(on ? Palette.accent : Palette.barLabel)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
    }

    /// The Mac's own screen: a window on its desktop, the menu bar, the Dock.
    struct Mac: View {
        let size: CGSize

        var body: some View {
            Canvas { context, size in
                let w = size.width, h = size.height
                func fill(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ r: CGFloat, _ colour: Color) {
                    context.fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: r, style: .continuous), with: .color(colour))
                }
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    Gradient(stops: [.init(color: Color(hex: 0x3F73E0), location: 0), .init(color: Color(hex: 0x7D5FD0), location: 0.55), .init(color: Color(hex: 0xD0707E), location: 1)]),
                    startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
                fill(0, 0, w, h * 0.043, 0, .black.opacity(0.28))
                let x = w * 0.14, y = h * 0.084, ww = w * 0.72, wh = h * 0.7, bar = h * 0.066, r = h * 0.018
                fill(x - 2, y + 4, ww + 4, wh, r * 1.4, .black.opacity(0.18))
                fill(x, y, ww, wh, r, .white)
                context.fill(Path(roundedRect: CGRect(x: x, y: y, width: ww, height: bar), cornerRadii: .init(topLeading: r, topTrailing: r), style: .continuous),
                             with: .color(Color(hex: 0x9BB7FF)))
                for (i, alpha) in [0.85, 0.6, 0.42].enumerated() {
                    let d = bar * 0.34
                    context.fill(Path(ellipseIn: CGRect(x: x + bar * 0.4 + CGFloat(i) * d * 1.6, y: y + (bar - d) / 2, width: d, height: d)), with: .color(.white.opacity(alpha)))
                }
                for (i, part) in [0.3, 0.46, 0.4, 0.5, 0.26].enumerated() {
                    let line = h * 0.026
                    fill(x + ww * 0.06, y + bar + h * 0.05 + CGFloat(i) * line * 2.5, ww * part, line, line / 2, Color(hex: 0x5A5F6B).opacity(i == 0 ? 0.85 : 0.5))
                }
                let side = h * 0.08, gap = side * 0.2, dock = side * 6 + gap * 7
                fill((w - dock) / 2, h - side - gap * 3, dock, side + gap * 2, gap * 1.8, .white.opacity(0.28))
                for (i, colour) in ([0x3B7BE8, 0x5B5FE6, 0x2E9E5B, 0x9A7B1E, 0xB8506E, 0x2C8FA8] as [UInt32]).enumerated() {
                    fill((w - dock) / 2 + gap + CGFloat(i) * (side + gap), h - side - gap * 2, side, side, side * 0.24, Color(hex: colour))
                }
            }
            .frame(width: size.width, height: size.height)
        }
    }

    /// The camera itself, rimmed as thinly as a real one shows against black: the pill iOS draws over it, upright.
    struct Hardware: View {
        let place: CameraCorner.Placement
        var body: some View {
            let pill = place.pill ?? place.lens
            ZStack(alignment: .topLeading) {
                Capsule().fill(.black).overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.7))
                    .frame(width: pill.width, height: pill.height)
                    .offset(x: pill.minX, y: pill.minY)
                if place.pill != nil, place.lens != pill {
                    Text("9:41").font(.system(size: 17, weight: .semibold))
                        .frame(width: pill.width)
                        .offset(x: pill.minX, y: place.lens.maxY + 14)
                    Image(systemName: "wifi").font(.system(size: 15, weight: .semibold))
                        .frame(width: pill.width)
                        .offset(x: pill.minX, y: place.lens.maxY + 46)
                }
            }
        }
    }
}
