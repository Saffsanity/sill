import StreamProtocol
import SwiftUI

// What protects a connection, drawn the same in both apps (Noah, 2026-12-25, on the mockup of the quantum-safe line: the line
// as its design A, "I like the details menu from B", Stats for Nerds as B): the line under a device or a Mac, the card a tap on
// it opens, and the mark, a piece of the lattice the new key exchange is built on. The words are ConnectionDetails'. Nothing
// here moves or is drawn again while nothing changes.
//
// This file lives in Sill for Mac's folder and is compiled into the iOS app too (`../Sources/SillMenuBar/ConnectionCard.swift`).

/// The line: one small symbol of Apple's before the words, a chevron after them, all in the colour it is given.
struct ConnectionLine: View {
    let details: ConnectionDetails

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            // As wide whichever it is, so the words of two lines begin together.
            Image(systemName: ConnectionDetails.Mark.safe.symbol).hidden()
                .overlay { Image(systemName: details.mark.symbol) }
            // The chevron stays with the last word, and "quantum-safe" is never cut at its hyphen.
            VStack(alignment: .leading, spacing: 1) {
                Text("\(details.line.unbroken)\u{00A0}\(Text(Image(systemName: "chevron.right")).font(.system(size: Self.chevron, weight: .semibold)))")
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                if let more = details.more { Text(more).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading) }
            }
        }
    }

    #if os(macOS)
    private static let chevron = 7.0
    #else
    private static let chevron = 9.0
    #endif
}

extension ConnectionDetails.Mark {
    /// Apple's symbol for it: the shield says "protected" without a word, the plain lock is exactly what an encrypted
    /// connection is.
    var symbol: String {
        switch self {
        case .lock: return "lock"
        case .safe: return "checkmark.shield"
        case .both: return "checkmark.shield.fill"          // filled once the other side proved its identity too
        }
    }
}

private extension String {
    /// Its hyphens never break a line.
    var unbroken: String { replacingOccurrences(of: "-", with: "\u{2011}") }
}

/// The card: a picture of the two sides, what it means in a sentence or two, and what was used. Always dark, as the picture is.
struct ConnectionCard: View {
    let details: ConnectionDetails
    var corner = Self.corner
    /// More room under the last row: the home indicator lies over a sheet's foot.
    var foot = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LatticePicture(details: details)
            VStack(alignment: .leading, spacing: Self.gap) {
                Text(details.title.unbroken)
                    .font(Self.titleFont)
                    .foregroundStyle(Ink.text)
                    .accessibilityAddTraits(.isHeader)
                ForEach(details.sentences, id: \.self) { Text($0.unbroken).font(Self.font).foregroundStyle(Ink.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Self.side - 2)
            .padding(.horizontal, Self.side)
            VStack(spacing: Self.rowGap) {
                ForEach(details.rows) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text(row.name).foregroundStyle(Ink.muted)
                        Spacer(minLength: 0)
                        Text(row.value).foregroundStyle(Ink.text).multilineTextAlignment(.trailing)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
            .font(Self.font)
            .padding(.top, Self.side - 4)
            .padding(.horizontal, Self.side)
            .padding(.bottom, Self.side + foot)
        }
        .background(Ink.card)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
        .environment(\.colorScheme, .dark)
    }

    #if os(macOS)
    static let corner = 12.0, width = 348.0
    private static let side = 14.0, gap = 4.0, rowGap = 6.0
    private static let titleFont = Font.system(size: 15, weight: .semibold), font = Font.system(size: 12)
    #else
    static let corner = 22.0
    private static let side = 18.0, gap = 6.0, rowGap = 12.0
    private static let titleFont = Font.title3.weight(.semibold), font = Font.subheadline
    #endif

    /// The card's own ground, for a popover's arrow.
    static let ground = Ink.card
}

/// Seven points of a lattice where the connection is quantum-safe, joined by lines once the identity is too; a plain lock where it is not.
struct LatticeMark: View {
    let mark: ConnectionDetails.Mark

    var body: some View {
        Canvas { context, size in
            var c = context
            c.translateBy(x: size.width / 2, y: size.height / 2)
            c.scaleBy(x: size.width / 20, y: size.height / 20)
            Lattice.draw(mark, in: c)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The card's picture: each side's piece of the lattice, and the seven points they share.
private struct LatticePicture: View {
    let details: ConnectionDetails

    var body: some View {
        Canvas { context, size in
            var c = context
            c.scaleBy(x: size.width / 340, y: size.height / 160)
            Lattice.picture(details.mark, in: c)
        }
        .aspectRatio(340 / 160, contentMode: .fit)
        .accessibilityHidden(true)
        .overlay(alignment: .bottom) {
            HStack(spacing: 12) {
                Text(details.me).foregroundStyle(details.mark == .lock ? Ink.muted : Ink.accent)
                Spacer(minLength: 0)
                Text(details.other).foregroundStyle(Ink.text).truncationMode(.middle)
            }
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
        }
        .background(EllipticalGradient(stops: details.mark == .lock ? Ink.plainGround : Ink.latticeGround,
                                       center: UnitPoint(x: 0.5, y: 0.35), startRadiusFraction: 0, endRadiusFraction: 1.2))
    }
}

/// The drawing itself, in the mockup's own units: the mark 20 across about its middle, the picture 340 by 160.
private enum Lattice {
    static let corners = (0..<6).map { CGPoint(x: cos(Double($0) * .pi / 3), y: sin(Double($0) * .pi / 3)) }
    static let tint = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color(rgb: 0xE4EBFF), Color(rgb: 0x8CABFF)]),
                                                             startPoint: CGPoint(x: -8, y: -8), endPoint: CGPoint(x: 8, y: 8))

    static func hexagon(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path { p in
            p.addLines(corners.map { CGPoint(x: x + $0.x * r, y: y + $0.y * r) })
            p.closeSubpath()
        }
    }

    static func dot(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }

    static func draw(_ mark: ConnectionDetails.Mark, in c: GraphicsContext, points: Double = 1) {
        switch mark {
        case .lock: lock(in: c, y: -1, scale: 1, width: 1.5, color: Color(rgb: 0xC4C9D1))
        case .safe: for p in [.zero] + corners { c.fill(dot(p.x * 8, p.y * 8, 1.9 * points), with: tint) }
        case .both:
            var lines = hexagon(0, 0, 8)
            for p in corners { lines.move(to: .zero); lines.addLine(to: CGPoint(x: p.x * 8, y: p.y * 8)) }
            c.stroke(lines, with: tint, style: StrokeStyle(lineWidth: 1.25 * points, lineJoin: .round))
            for p in corners { c.fill(dot(p.x * 8, p.y * 8, 1.75 * points), with: tint) }
            c.fill(dot(0, 0, 2 * points), with: tint)
        }
    }

    static func lock(in context: GraphicsContext, y: Double, scale: Double, width: Double, color: Color) {
        var c = context
        c.translateBy(x: 0, y: y)
        c.scaleBy(x: scale, y: scale)
        var path = Path(roundedRect: CGRect(x: -5, y: -1.2, width: 10, height: 7.8), cornerRadius: 1.7)
        path.move(to: CGPoint(x: -2.9, y: -1.2))
        path.addLine(to: CGPoint(x: -2.9, y: -4))
        path.addArc(center: CGPoint(x: 0, y: -4), radius: 2.9, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: 2.9, y: -1.2))
        c.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    static func picture(_ mark: ConnectionDetails.Mark, in c: GraphicsContext) {
        let step = 25.0, rise = step * 3.0.squareRoot() / 2, x0 = 170.0, y0 = 72.0
        let line = StrokeStyle(lineWidth: 1.3, lineJoin: .round)
        guard mark != .lock else {
            let grey = GraphicsContext.Shading.color(Color(rgb: 0x7D848F)), thin = StrokeStyle(lineWidth: 1.5, lineJoin: .round)
            c.stroke(hexagon(x0 - 74, y0, 32), with: grey, style: thin)
            c.stroke(hexagon(x0 + 74, y0, 32), with: grey, style: thin)
            c.stroke(Path { p in
                p.move(to: CGPoint(x: x0 - 42, y: y0)); p.addLine(to: CGPoint(x: x0 - 20, y: y0))
                p.move(to: CGPoint(x: x0 + 20, y: y0)); p.addLine(to: CGPoint(x: x0 + 42, y: y0))
            }, with: grey, style: thin)
            var middle = c
            middle.translateBy(x: x0, y: y0 - 2)
            lock(in: middle, y: 0, scale: 1.7, width: 1.3, color: Color(rgb: 0xD5D9E0))
            return
        }
        for j in -3...3 {
            for i in -8...8 {
                let x = Double(i) + (j % 2 == 0 ? 0 : 0.5), row = abs(Double(j))
                func within(_ middle: Double) -> Bool { row <= 2 && abs(x - middle) + row / 2 <= 2.01 }
                if row <= 1, abs(x) + row / 2 <= 1.01 { continue }        // the seven the two share
                let mine = within(-1), theirs = within(1)
                let opacity = mine || theirs ? 0.8 : max(0, 0.2 * (1 - hypot(x / 7, Double(j) / 3.6)))
                guard opacity > 0.015 else { continue }
                c.fill(dot(x0 + x * step, y0 + Double(j) * rise, mine || theirs ? 2.1 : 1.5),
                       with: .color((mine && !theirs ? Ink.accent : Ink.text).opacity(opacity)))
            }
        }
        let own = hexagon(x0 - step, y0, 2 * step)
        c.fill(own, with: .color(Ink.accent.opacity(0.07)))
        c.stroke(own, with: .color(Ink.accent.opacity(0.55)), style: line)
        if mark == .both {          // the other side's edge: only once it has proved its identity
            let theirs = hexagon(x0 + step, y0, 2 * step)
            c.fill(theirs, with: .color(Ink.text.opacity(0.05)))
            c.stroke(theirs, with: .color(Ink.text.opacity(0.6)), style: line)
        }
        c.fill(dot(x0, y0, 52), with: .radialGradient(Gradient(colors: [Ink.accent.opacity(0.34), Ink.accent.opacity(0)]),
                                                      center: CGPoint(x: x0, y: y0), startRadius: 0, endRadius: 52))
        var middle = c
        middle.translateBy(x: x0, y: y0)
        middle.scaleBy(x: step / 8, y: step / 8)
        draw(mark, in: middle, points: 0.72)
    }
}

/// The card's colours, the iPhone's own (Palette), on the Mac too.
private enum Ink {
    static let text = Color(rgb: 0xEEF0F3), muted = Color(rgb: 0xA4ABB5), accent = Color(rgb: 0x9BB7FF), card = Color(rgb: 0x1D2026)
    static let latticeGround = [Gradient.Stop(color: Color(rgb: 0x232A3D), location: 0), .init(color: Color(rgb: 0x191C23), location: 0.62),
                                .init(color: Color(rgb: 0x16181D), location: 1)]
    static let plainGround = [Gradient.Stop(color: Color(rgb: 0x25282E), location: 0), .init(color: Color(rgb: 0x1A1C20), location: 0.62),
                              .init(color: Color(rgb: 0x17191D), location: 1)]
}

private extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
