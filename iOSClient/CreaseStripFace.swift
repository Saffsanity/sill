import StreamProtocol
import SwiftUI

// How the strip in the crease looks (CreaseStrip has the rules and the places, CreaseStripView the fingers): the key row's and
// the bar's colours and symbols on one ground, 30 points tall, no words. SwiftUI alone, so it can be drawn off a screen too.

enum CreaseLook {
    /// A lit icon's ground (Mic on, the Desktop streaming) and one's under a finger: brighter than a bar button's, on a strip
    /// that has the button's own colour.
    static let lit = Color(hex: 0x34406A)
    static let pressed = Color(hex: 0x40444E)
    static let stop = Color(hex: 0xFF453A)
    static let symbol: CGFloat = 16.5
}

/// What the icons stand on, with the lines between their groups.
struct CreaseGround: View {
    let lines: [CGFloat]
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: CreaseStrip.radius, style: .continuous).fill(Palette.control)
            ForEach(lines, id: \.self) { x in
                Color.white.opacity(0.14).frame(width: 1, height: max(0, height - 14)).offset(x: x - 0.5, y: 7)
            }
        }
        .frame(height: height)
    }
}

/// One icon's room on the strip, lit or under a finger.
struct CreaseCell<Icon: View>: View {
    var lit = false
    var pressed = false
    let height: CGFloat
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        ZStack {
            if lit || pressed {
                RoundedRectangle(cornerRadius: CreaseStrip.radius - 1.5, style: .continuous)
                    .fill(pressed ? CreaseLook.pressed : CreaseLook.lit)
                    .padding(.horizontal, 1)
                    .padding(.vertical, 1.5)
            }
            icon()
        }
        .frame(width: CreaseStrip.slot, height: height)
    }
}

/// A symbol, in the accent while lit.
struct CreaseSymbol: View {
    let name: String
    var lit = false
    var size = CreaseLook.symbol

    var body: some View {
        Image(systemName: name).font(.system(size: size)).foregroundStyle(lit ? Palette.accent : Palette.text)
    }
}

/// Aa, dimmed while it can do nothing.
struct CreaseAa: View {
    let available: Bool

    var body: some View {
        Text("Aa").font(.system(size: 15.5, weight: .semibold)).foregroundStyle(Palette.text).opacity(available ? 1 : 0.35)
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
                Text(name.prefix(2)).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: size - 3, height: size - 3)
                    .background(RoundedRectangle(cornerRadius: 5.5, style: .continuous).fill(Palette.iconFallback))
            }
        }
        .frame(width: size, height: size)
        .opacity(minimized ? 0.45 : 1)
        .overlay {
            if minimized {
                Image(systemName: MinimizedWindow.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .overlay {
            if active {
                RoundedRectangle(cornerRadius: 7.5, style: .continuous).strokeBorder(Palette.accent, lineWidth: 2).padding(-1)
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
        let first = ruler.x(ruler.detents[0])
        ZStack(alignment: .topLeading) {
            ForEach(0...(small * (ruler.detents.count - 1)), id: \.self) { i in
                let big = i % small == 0
                Rectangle().fill(Palette.barLabel.opacity(big ? 0.8 : 0.4))
                    .frame(width: big ? 1.5 : 1, height: big ? 9 : 5)
                    .offset(x: first + CGFloat(i) * quarter - (big ? 0.75 : 0.5), y: big ? 4 : 7)
            }
            ForEach(ruler.detents, id: \.self) { value in
                Text(value == TextScale.off ? "Off" : TextScale.title(at: value))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(value == live ? Palette.text : Palette.barLabel)
                    .fixedSize()
                    .frame(width: 44, height: 12)
                    .offset(x: ruler.x(value) - 22, y: height - 14.5)
            }
            Capsule().fill(Palette.accent).frame(width: 4, height: 13).offset(x: ruler.x(live) - 2, y: 2.5)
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
