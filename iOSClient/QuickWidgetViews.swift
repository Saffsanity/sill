import SwiftUI
import WidgetKit

// How Sill's widgets are drawn, from what QuickWidget says they show. In both targets: the extension draws them for iOS, and a
// Debug build of the app draws them on one page (QuickWidgetGallery, `-SillWidgetGallery`), so they can be looked at without
// a Home Screen. Nothing here reads a file or knows of a connection.
//
// iOS gives a widget one of four looks. In Light and Dark it is Sill's own: white in Light, as other apps' widgets are (Noah,
// 2026-12-25). In Tinted and Clear iOS takes the background and the colours away and keeps how opaque each thing is, so what is
// quieter is said by opacity there, and an app's icon is drawn without its colours.

/// Sill's colours, light and dark, and the plain ones for the looks whose colours are iOS's.
struct QuickWidgetColours {
    let background, text, muted, accent, tile: Color

    init(dark: Bool, own: Bool) {
        guard own else {
            background = .clear; text = .white; muted = .white.opacity(0.72); accent = .white; tile = .white.opacity(0.14)
            return
        }
        func hex(_ v: UInt32) -> Color {
            Color(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
        }
        background = hex(dark ? 0x16181C : 0xFFFFFF)
        text = hex(dark ? 0xEEF0F3 : 0x101216)
        muted = hex(dark ? 0xA4ABB5 : 0x61666F)
        accent = hex(dark ? 0x9BB7FF : 0x3D62C9)
        tile = dark ? hex(0x23262C) : hex(0x3D62C9).opacity(0.10)
    }
}

/// What a widget is drawn with: the look, the apps' icons by their name on the shelf, and the link of each tap.
struct QuickWidgetPaint {
    var dark = true
    /// Light or Dark, whose colours are Sill's own; false in Tinted and Clear.
    var own = true
    var icons: [String: UIImage] = [:]
    var link: (QuickOpen.Request?) -> URL? = { _ in nil }

    var colours: QuickWidgetColours { QuickWidgetColours(dark: dark, own: own) }
}

/// A Mac's shape, or another symbol, at a size of the design's.
private struct QuickSymbol: View {
    let name: String
    let size: CGFloat
    var body: some View {
        Image(systemName: name).font(.system(size: size, weight: .medium)).widgetAccentable().accessibilityHidden(true)
    }
}

private extension View {
    /// One part to VoiceOver, with these words; none of a Mac or an app while iOS covers names (`privacySensitive`).
    func quickSpoken(_ words: String) -> some View { modifier(QuickSpoken(words: words)) }
}

/// Names of Macs and apps are `privacySensitive`: with Lock Screen Widgets or Today View off under Allow Access When Locked
/// (Settings, Face ID & Passcode) iOS covers them while the device is locked; VoiceOver then says Sill alone.
private struct QuickSpoken: ViewModifier {
    @Environment(\.redactionReasons) private var covered
    let words: String
    func body(content: Content) -> some View {
        content.accessibilityElement(children: .ignore).accessibilityLabel(covered.contains(.privacy) ? "Sill" : words)
    }
}

/// An app's icon as its Mac draws it, or its first letter until this device has it.
struct QuickAppIcon: View {
    let app: QuickOpen.App
    let size: CGFloat
    let paint: QuickWidgetPaint

    /// A Mac's icon has air around its shape, 100 of its 1024 on each side; drawn so much larger, the shape fills the slot.
    static let air: CGFloat = 1024.0 / 824.0

    var body: some View {
        Group {
            if let image = app.icon.flatMap({ paint.icons[$0] }) {
                picture(Image(uiImage: paint.own ? image : Self.grey(image)).resizable().interpolation(.high)).frame(width: size * Self.air, height: size * Self.air)
            } else {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(paint.colours.tile)
                    .overlay {
                        Text(app.name.prefix(1).uppercased()).font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(paint.colours.accent)
                    }
            }
        }
        .frame(width: size, height: size)
        .privacySensitive()
        .accessibilityHidden(true)
    }

    /// The picture as it is, in every look. Never `.desaturated`: in iOS 18 and later a Link that holds a picture drawn so is no
    /// Link (Apple's forums, threads 763804 and 795408), and a tap on it opens the widget's own link, the Desktop. That is what a
    /// tap on an app did on Noah's iPhone Duo on 2026-12-27.
    @ViewBuilder private func picture(_ image: Image) -> some View {
        if #available(iOS 18.0, *) { image.widgetAccentedRenderingMode(.fullColor) } else { image }
    }

    /// The icon without its colours, for Tinted and Clear: drawn here, not asked of iOS.
    static func grey(_ image: UIImage) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = false
        let whole = CGRect(origin: .zero, size: image.size)
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: whole)
            UIColor.gray.setFill()
            UIRectFillUsingBlendMode(whole, .saturation)
            image.draw(in: whole, blendMode: .destinationIn, alpha: 1)     // its own shape again
        }
    }
}

// MARK: - The Home Screen

/// The square one: the Mac at the top left, a small mark at the top right when what opens is not its Desktop, the name and
/// what opens under them.
struct QuickSquare: View {
    let face: QuickWidget.Face
    let paint: QuickWidgetPaint

    var body: some View {
        let c = paint.colours
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                QuickSymbol(name: face.symbol, size: 28).foregroundStyle(c.accent)
                Spacer(minLength: 4)
                switch face.mark {
                case .none: EmptyView()
                case .symbol(let name): QuickSymbol(name: name, size: 17).foregroundStyle(c.muted)
                case .app(let app): QuickAppIcon(app: app, size: 26, paint: paint)
                }
            }
            .frame(height: 40)
            Spacer(minLength: 0)
            Text(face.name).font(.headline).foregroundStyle(c.text).lineLimit(2).minimumScaleFactor(0.8).privacySensitive()
            Text(face.detail).font(.footnote).foregroundStyle(c.muted).lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .quickSpoken(face.spoken)
    }
}

/// The wide ones with one Mac: its name over four taps.
struct QuickRow: View {
    let row: QuickWidget.Row
    let paint: QuickWidgetPaint

    static let headHeight: CGFloat = 28, labelHeight: CGFloat = 20

    var body: some View {
        let c = paint.colours
        GeometryReader { geo in
            // The icons take what the name and their labels leave, up to 50 points: an iPad's widgets are lower.
            let side = min(50, max(28, min(geo.size.height - Self.headHeight - Self.labelHeight - 6, geo.size.width / 4 - 14)))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 9) {
                    QuickSymbol(name: row.head.symbol, size: 21).foregroundStyle(c.accent)
                    Text(row.head.name).font(.headline).foregroundStyle(c.text).lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
                }
                .frame(height: Self.headHeight)
                .quickSpoken(row.head.spoken)
                Spacer(minLength: 0)
                if let hint = row.hint {
                    Text(hint).font(.footnote).foregroundStyle(c.muted).lineLimit(3)
                    Spacer(minLength: 0)
                } else {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(0..<QuickWidget.across, id: \.self) { i in
                            Group {
                                if i < row.tiles.count { tap(row.tiles[i], side) } else { Color.clear.accessibilityHidden(true) }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: side + Self.labelHeight)
                    // The first and the last icon in line with the edges of the name.
                    .padding(.horizontal, -max(0, (geo.size.width / 4 - side) / 2 - 1))
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    @ViewBuilder private func tap(_ tile: QuickWidget.Tile, _ side: CGFloat) -> some View {
        let look = VStack(spacing: 6) {
            switch tile.picture {
            case .symbol(let name):
                RoundedRectangle(cornerRadius: side * 0.24, style: .continuous).fill(paint.colours.tile)
                    .overlay { QuickSymbol(name: name, size: side * 0.44).foregroundStyle(paint.colours.accent) }
                    .frame(width: side, height: side)
            case .app(let app): QuickAppIcon(app: app, size: side, paint: paint)
            }
            Text(tile.title).font(.caption2).foregroundStyle(paint.colours.text).lineLimit(1).minimumScaleFactor(0.85).privacySensitive()
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .quickSpoken(tile.spoken)
        if let url = paint.link(tile.request) { Link(destination: url) { look } } else { look }
    }
}

/// Several Macs, up to four, two by two.
struct QuickMacs: View {
    let faces: [QuickWidget.Face]
    let paint: QuickWidgetPaint

    var body: some View {
        VStack(spacing: 8) {
            ForEach(0..<2, id: \.self) { line in
                HStack(spacing: 8) {
                    ForEach(0..<2, id: \.self) { i in
                        let at = line * 2 + i
                        if at < faces.count { tap(faces[at]) } else { Color.clear.accessibilityHidden(true) }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    @ViewBuilder private func tap(_ face: QuickWidget.Face) -> some View {
        let c = paint.colours
        let look = HStack(spacing: 8) {
            QuickSymbol(name: face.symbol, size: 18).foregroundStyle(c.accent).frame(width: 28)
            Text(face.name).font(.system(.footnote, weight: .semibold)).foregroundStyle(c.text).lineLimit(2).minimumScaleFactor(0.85)
                .multilineTextAlignment(.leading).privacySensitive()
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(c.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .quickSpoken(face.spoken)
        if let url = paint.link(face.request) { Link(destination: url) { look } } else { look }
    }
}

// MARK: - The Lock Screen, whose colours are iOS's

/// The round one: the Mac alone. A name does not fit in it at a size anyone can read.
struct QuickRound: View {
    let face: QuickWidget.Face
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            QuickSymbol(name: face.symbol, size: 24)
        }
        .quickSpoken(face.spoken)
    }
}

/// The wide one: the Mac, its name and what opens.
struct QuickLine: View {
    let face: QuickWidget.Face
    var body: some View {
        HStack(spacing: 8) {
            QuickSymbol(name: face.symbol, size: 24).frame(width: 40)
            VStack(alignment: .leading, spacing: 0) {
                Text(face.name).font(.headline).lineLimit(2).minimumScaleFactor(0.8).privacySensitive()
                Text(face.detail).font(.subheadline).opacity(0.8).lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
        .quickSpoken(face.spoken)
    }
}

#if DEBUG

/// `-SillWidgetGallery light|dark|tinted|clear[,square|,low]`: the widgets at the size an iPhone gives them, on one page, drawn
/// by the views above with a made-up shelf: the wide ones; `square` the square ones and the Lock Screen's; `low` both at the
/// size of a small iPhone's and an iPad mini's. Light and Dark are what the widgets draw. In Tinted and Clear iOS itself draws the ground and
/// takes the colours away; the page imitates that, so a photo of them shows whether the shapes carry, not iOS's own finish.
struct QuickWidgetGallery: View {
    enum Look: String { case light, dark, tinted, clear }
    enum Page: String { case wide, square, low }
    let look: Look
    let page: Page

    static var asked: QuickWidgetGallery? {
        let words = (UserDefaults.standard.string(forKey: "SillWidgetGallery") ?? "").split(separator: ",").map(String.init)
        guard let look = words.first.flatMap(Look.init) else { return nil }
        return QuickWidgetGallery(look: look, page: words.dropFirst().first.flatMap(Page.init) ?? .wide)
    }

    private var own: Bool { look == .light || look == .dark }

    private static func icon(_ hex: UInt32, _ letter: String) -> UIImage {
        let side: CGFloat = 64, shape = side * 824 / 1024, inset = (side - shape) / 2
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1        // 64 pixels, as a Mac sends an app's icon
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: inset, y: inset, width: shape, height: shape), cornerRadius: shape * 0.225).fill()
            let text = NSAttributedString(string: letter, attributes: [.font: UIFont.systemFont(ofSize: 28, weight: .semibold), .foregroundColor: UIColor.white])
            let size = text.size()
            text.draw(at: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2))
        }
    }

    private static let icons: [String: UIImage] = [
        name(1): icon(0x2F86EA, "S"), name(2): icon(0xE2B32B, "N"), name(3): icon(0x2B8DF5, "M"), name(4): icon(0x2A2C31, ">"),
    ]
    private static func name(_ n: Int) -> String { String(format: "%032x", n) }
    private static func app(_ id: String, _ title: String, _ n: Int?) -> QuickOpen.App { .init(id: id, name: title, icon: n.map(name)) }
    private static func id(_ n: Int) -> String { String(format: "%016d", n) }

    static let shelf: QuickOpen.Shelf = {
        let safari = app("com.apple.Safari", "Safari", 1), notes = app("com.apple.Notes", "Notes", 2)
        let mail = app("com.apple.mail", "Mail", 3), terminal = app("com.apple.Terminal", "Terminal", 4), code = app("com.example.code", "Code", nil)
        return QuickOpen.Shelf(pass: String(repeating: "0", count: 64), macs: [
            .init(id: id(1), name: "Mac mini", kind: "macmini", favorites: [safari, notes, mail], recent: [terminal, safari]),
            .init(id: id(2), name: "MacBook Pro", kind: "macbookpro", favorites: [], recent: [safari, code]),
            .init(id: id(3), name: "Studio", kind: "macstudio", favorites: [], recent: []),
            .init(id: id(4), name: "Office iMac", kind: "imac", favorites: [], recent: []),
            .init(id: id(5), name: "Mac Pro", kind: "macpro", favorites: [], recent: []),
            .init(id: id(6), name: "Noah’s MacBook Air Upstairs", kind: "macbookair", favorites: [], recent: []),
            .init(id: id(7), name: "Den Mac", kind: nil, favorites: [], recent: []),
        ], last: id(1))
    }()

    var body: some View {
        let paint = QuickWidgetPaint(dark: look != .light, own: own, icons: Self.icons, link: { QuickWidget.link($0, on: Self.shelf) })
        let macs = Self.shelf.macs
        let faces: [QuickWidget.Face] = [
            QuickWidget.face(macs[0], .desktop), QuickWidget.face(macs[2], .virtualDesktop),
            QuickWidget.face(macs[1], .app(id: "com.apple.Safari", name: "Safari")), QuickWidget.face(macs[5], .lastWindow),
            QuickWidget.face(macs[3], .desktop), QuickWidget.face(macs[4], .desktop), QuickWidget.face(macs[6], .desktop), QuickWidget.pair,
        ]
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 338), spacing: 14)], spacing: 14) {
                if page != .square {
                    wide { QuickRow(row: QuickWidget.apps(on: macs[0], .favorites), paint: paint) }
                    wide { QuickRow(row: QuickWidget.places(on: macs[1], .recent), paint: paint) }
                    wide(12) { QuickMacs(faces: QuickWidget.macs([], on: Self.shelf), paint: paint) }
                }
                if page == .wide {
                    wide { QuickRow(row: QuickWidget.apps(on: macs[4], .recent), paint: paint) }
                    wide { QuickRow(row: QuickWidget.apps(on: nil, .favorites), paint: paint) }
                } else {
                    ForEach(0..<(page == .low ? 2 : 4), id: \.self) { i in
                        HStack(spacing: 22) {
                            ForEach(0..<2, id: \.self) { j in
                                QuickSquare(face: faces[i * 2 + j], paint: paint).padding(16).frame(width: height, height: height).modifier(Ground(look: look, paint: paint))
                            }
                        }
                    }
                }
                if page == .square {
                    HStack(spacing: 14) {
                        QuickLine(face: faces[0]).frame(width: 160, height: 72)
                        QuickRound(face: faces[1]).frame(width: 72, height: 72).clipShape(Circle())
                        QuickRound(face: faces[2]).frame(width: 72, height: 72).clipShape(Circle())
                    }
                    .foregroundStyle(.white)
                }
            }
            .padding(.vertical, 6)
        }
        .environment(\.colorScheme, look == .light ? .light : .dark)
        .background(LinearGradient(colors: paper, startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func wide(_ margin: CGFloat = 16, @ViewBuilder _ content: () -> some View) -> some View {
        content().padding(margin).frame(width: page == .low ? 292 : 338, height: height)
            .modifier(Ground(look: look, paint: QuickWidgetPaint(dark: look != .light, own: own)))
    }

    private var height: CGFloat { page == .low ? 141 : 158 }

    private var paper: [Color] {
        switch look {
        case .light: return [Color(red: 0.66, green: 0.76, blue: 0.91), Color(red: 0.75, green: 0.62, blue: 0.62)]
        case .dark: return [Color(red: 0.11, green: 0.15, blue: 0.25), Color(red: 0.27, green: 0.19, blue: 0.24)]
        case .tinted: return [Color(red: 0.08, green: 0.13, blue: 0.12), Color(red: 0.13, green: 0.19, blue: 0.17)]
        case .clear: return [Color(red: 0.25, green: 0.37, blue: 0.57), Color(red: 0.59, green: 0.39, blue: 0.37)]
        }
    }

    /// The ground iOS gives a widget, and its corner.
    private struct Ground: ViewModifier {
        let look: Look
        let paint: QuickWidgetPaint
        func body(content: Content) -> some View {
            let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
            switch look {
            case .light, .dark: content.background(paint.colours.background, in: shape).clipShape(shape)
            case .tinted: content.saturation(0).colorMultiply(Color(red: 0.72, green: 1, blue: 0.93)).background(Color(red: 0.28, green: 0.55, blue: 0.5).opacity(0.38), in: shape).clipShape(shape)
            case .clear: content.saturation(0).background(.white.opacity(0.17), in: shape).clipShape(shape)
            }
        }
    }
}

#endif
