import StreamProtocol
import SwiftUI

// How the strip in the crease looks (CreaseStrip has the rules and the places, CreaseStripView the fingers): the key row's and
// the bar's colours and symbols on one ground, no words. SwiftUI alone, so it can be drawn off a screen too.

enum CreaseLook {
    /// A lit icon's ground (Mic on, the Desktop streaming) and one's under a finger: brighter than a bar button's, on a strip
    /// that has the button's own colour.
    static let lit = Color(hex: 0x34406A)
    static let pressed = Color(hex: 0x40444E)
    static let stop = Color(hex: 0xFF453A)
    static let symbol: CGFloat = 22
}

/// What the icons stand on, with the lines between their groups.
struct CreaseGround: View {
    let lines: [CGFloat]
    let height: CGFloat
    /// How much lower than its middle the icons are, and the lines with them.
    var low: CGFloat = 0
    private static let line: CGFloat = 22

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: CreaseStrip.radius, style: .continuous).fill(Palette.control)
            ForEach(lines, id: \.self) { x in
                Color.white.opacity(0.14).frame(width: 1, height: Self.line).offset(x: x - 0.5, y: (height - Self.line) / 2 + low)
            }
        }
        .frame(height: height)
    }
}

/// One icon's room on the strip, lit or under a finger.
struct CreaseCell<Icon: View>: View {
    var lit = false
    var pressed = false
    let width: CGFloat
    let height: CGFloat
    /// How much lower than the strip's middle.
    var low: CGFloat = 0
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        ZStack {
            if lit || pressed {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(pressed ? CreaseLook.pressed : CreaseLook.lit)
                    .padding(.horizontal, 1)
                    .frame(height: CreaseStrip.mark)
            }
            icon()
        }
        .offset(y: low)
        .frame(width: width, height: height)
    }
}

/// A symbol, in the accent while lit.
struct CreaseSymbol: View {
    let name: String
    var lit = false
    /// Something is wrong with it: orange (Sound, while the Mac says why none comes).
    var warning = false
    var size = CreaseLook.symbol

    var body: some View {
        Image(systemName: name).font(.system(size: size)).foregroundStyle(warning ? .orange : lit ? Palette.accent : Palette.text)
    }
}

/// Aa, dimmed while it can do nothing.
struct CreaseAa: View {
    let available: Bool

    var body: some View {
        Text("Aa").font(.system(size: 21, weight: .semibold)).foregroundStyle(Palette.text).opacity(available ? 1 : 0.35)
    }
}

/// A window: its app's icon, a ring round the one on the picture, dimmed under the Dock's mark while it is in the Dock.
struct CreaseWindowIcon: View {
    let icon: Image?
    let name: String
    let active: Bool
    let minimized: Bool
    /// Its card is up.
    var held = false

    var body: some View {
        let size = CreaseStrip.icon
        Group {
            if let icon {
                icon.resizable().aspectRatio(contentMode: .fit)
            } else {
                Text(name.prefix(2)).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: size - 4, height: size - 4)
                    .background(RoundedRectangle(cornerRadius: 7.5, style: .continuous).fill(Palette.iconFallback))
            }
        }
        .frame(width: size, height: size)
        .opacity(minimized ? 0.45 : 1)
        .overlay {
            if minimized {
                Image(systemName: MinimizedWindow.symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .overlay {
            if active {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.accent, lineWidth: 2.5).padding(-1.5)
            }
        }
        .scaleEffect(held ? 1.08 : 1)
    }
}

/// Aa's ruler along the strip, its knob at `live`.
struct CreaseRulerFace: View {
    let ruler: CreaseStrip.Ruler
    let live: Double
    let height: CGFloat

    var body: some View {
        // Four marks between two detents where they have the room.
        let small = ruler.step >= 60 ? 8 : 4, quarter = ruler.step / CGFloat(small)
        let first = ruler.x(ruler.detents[0]), top = (height - 40) / 2
        ZStack(alignment: .topLeading) {
            ForEach(0...(small * (ruler.detents.count - 1)), id: \.self) { i in
                let big = i % small == 0
                Rectangle().fill(Palette.barLabel.opacity(big ? 0.8 : 0.4))
                    .frame(width: big ? 2 : 1, height: big ? 12 : 7)
                    .offset(x: first + CGFloat(i) * quarter - (big ? 1 : 0.5), y: top + (big ? 5 : 8.5))
            }
            ForEach(ruler.detents, id: \.self) { value in
                Text(value == TextScale.off ? String(localized: "Off") : TextScale.title(at: value))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(value == live ? Palette.text : Palette.barLabel)
                    .fixedSize()
                    .frame(width: 56, height: 16)
                    .offset(x: ruler.x(value) - 28, y: top + 23)
            }
            Capsule().fill(Palette.accent).frame(width: 5, height: 18).offset(x: ruler.x(live) - 2.5, y: top + 2)
        }
        .frame(height: height, alignment: .topLeading)
    }
}

/// The knob's value over the bend, where the finger does not cover it.
struct CreaseValue: View {
    let value: Double

    var body: some View {
        Text(TextScale.title(at: value))
            .font(.system(size: 19, weight: .semibold).monospacedDigit())
            .foregroundStyle(Palette.accent)
            .frame(width: 76, height: 38)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.controlOpen))
    }
}

/// A held window's picture and names, over its three lights.
struct CreaseWindowLook: View {
    let picture: Image?
    let app: String
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let picture {
                    picture.resizable().aspectRatio(contentMode: .fit)
                } else {
                    VStack(spacing: 0) { Palette.thumbTitleBar.frame(height: 9); Palette.thumbBody }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .frame(width: 98, height: 65)
            VStack(alignment: .leading, spacing: 2) {
                Text(app).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.text)
                if !title.isEmpty, title != app {
                    Text(title).font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
            }
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(width: CreaseStrip.card.width, height: 85)
        .background(CreaseCardGround())
    }
}

/// The ground of what floats over the picture: the thumbnails' lights have the same (WindowLights).
struct CreaseCardGround: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(Palette.control)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
            .shadow(color: .black.opacity(0.5), radius: 16, y: 6)
    }
}
