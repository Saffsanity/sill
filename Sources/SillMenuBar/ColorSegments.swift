import StreamProtocol
import SwiftUI

/// The Color row's control, SDR and HDR (Noah, 2026-12-23: "be colorful when selected"), built into both apps, as Thanks.swift is. Each platform's own segmented control in size and shape, which
/// colours a chosen segment one way for all of them, so this one is drawn here: SDR chosen is an ordinary chosen segment,
/// HDR has HDRPaint's colours, lit from above, with a soft glow. A tap chooses, and so does sliding the chosen
/// segment along; on the Mac the arrow keys do.
/// VoiceOver, Voice Control and Switch Control meet the system's own segmented control instead, with the same words
/// whatever its colours (`accessibilityRepresentation`).
struct ColorSegments: View {
    @Binding var choice: HDRChoice
    /// The segments, SDR first (HDRChoice.offered).
    let choices: [HDRChoice]
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.layoutDirection) private var direction
    /// The segment under the finger while the chosen one is slid along.
    @GestureState private var under: HDRChoice?

    #if os(macOS)
    private static let segment = 52.0, height = 22.0, inset = 1.0, text = 13.0, corner = 6.0
    #else
    private static let segment = 56.0, height = 32.0, inset = 2.0, text = 14.0, corner = 16.0      // a capsule
    #endif
    private static func shape(_ radius: Double) -> RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .circular) }

    var body: some View {
        Segments(parent: self)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .fixedSize()
            // A Form's LabeledContent makes its value's words selectable on the Mac, and that takes the click from the segment.
            .textSelection(.disabled)
            .accessibilityRepresentation {
                Picker(HDRWords.row, selection: $choice) {
                    ForEach(choices, id: \.self) { Text(HDRWords.name($0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(!isEnabled)
            }
    }

    /// The control at the text size as `body` limits it: a device's narrowest row has room for the segments up to there.
    private struct Segments: View {
        let parent: ColorSegments
        @ScaledMetric(relativeTo: .footnote) private var scale = 1.0      // 1 at the default size
        var body: some View { parent.drawn(scale: scale) }
    }

    private func drawn(scale: Double) -> some View {
        let shown = under ?? choice
        let segment = Self.segment * scale, height = (Self.height - 2 * Self.inset) * scale
        return HStack(spacing: 0) {
            ForEach(choices, id: \.self) { c in
                Text(HDRWords.name(c))
                    .font(.system(size: Self.text * scale, weight: c == shown ? .semibold : .medium))
                    .foregroundStyle(c == shown && c.isOn ? Color(rgb: contrast == .increased ? 0 : HDRPaint.ink) : Self.words(scheme))
                    .frame(width: segment, height: height)
                    .padding(.vertical, 6)              // a finger's room above and below
                    .contentShape(Rectangle())
                    .onTapGesture { choose(c) }
                    .padding(.vertical, -6)
            }
        }
        .background(alignment: .leading) {
            thumb(shown, Self.shape((Self.corner - Self.inset) * scale))
                .frame(width: segment, height: height)
                .padding(.leading, segment * Double(choices.firstIndex(of: shown) ?? 0))
        }
        .simultaneousGesture(DragGesture(minimumDistance: 8)
            .updating($under) { v, s, _ in s = slid(v, segment: segment) }
            .onEnded { v in if let c = slid(v, segment: segment) { choose(c) } })
        .padding(Self.inset)
        .background(Self.shape(Self.corner * scale).fill(Self.track(scheme)))
        .overlay { if contrast == .increased { Self.shape(Self.corner * scale).strokeBorder(Self.words(scheme).opacity(0.7), lineWidth: 1) } }
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: shown)
        .saturation(isEnabled ? 1 : 0.4)
        .opacity(isEnabled ? 1 : 0.45)
        #if os(macOS)
        .contentShape(.focusEffect, Self.shape(Self.corner * scale))
        .focusable(isEnabled, interactions: .activate)
        .onMoveCommand { d in
            let step = d == .right ? 1 : d == .left ? -1 : 0, i = (choices.firstIndex(of: choice) ?? 0) + (direction == .rightToLeft ? -step : step)
            if step != 0, choices.indices.contains(i) { choose(choices[i]) }
        }
        #endif
    }

    @ViewBuilder private func thumb(_ c: HDRChoice, _ shape: RoundedRectangle) -> some View {
        let paint = HDRPaint.colors(c).map { Color(rgb: $0) }
        ZStack {
            shape.fill(Self.thumb(scheme))
                .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.18), radius: 1.5, y: 0.5)
            if !paint.isEmpty {
                shape.fill(LinearGradient(colors: paint, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0)], startPoint: .top, endPoint: .center)))
                    .shadow(color: paint[1].opacity(isEnabled && !reduceTransparency && contrast != .increased ? 0.5 : 0), radius: 5)
                    .transition(.opacity)
                    .id(c)
            }
            if contrast == .increased { shape.strokeBorder(Self.words(scheme), lineWidth: 1.5) }
        }
    }

    private func choose(_ c: HDRChoice) {
        guard isEnabled, c != choice else { return }
        choice = c
    }

    /// The segment a slide is over; nil for one that did not begin on the chosen segment, or goes up or down, a scroll.
    private func slid(_ v: DragGesture.Value, segment: Double) -> HDRChoice? {
        func at(_ x: Double) -> HDRChoice {
            let i = min(choices.count - 1, max(0, Int(x / segment)))
            return choices[direction == .rightToLeft ? choices.count - 1 - i : i]
        }
        guard isEnabled, at(v.startLocation.x) == choice, abs(v.translation.width) > abs(v.translation.height) else { return nil }
        return at(v.location.x)
    }

    // The system's own segmented control's colours, opaque: over a row of the device's Settings (always dark) and of the Mac's.
    private static func words(_ s: ColorScheme) -> Color { s == .dark ? Color(rgb: 0xEEF0F3) : Color(rgb: 0x1D1D1F) }
    #if os(macOS)
    private static func track(_ s: ColorScheme) -> Color { s == .dark ? Color(rgb: 0x3A3A3C) : Color(rgb: 0xE2E2E4) }
    private static func thumb(_ s: ColorScheme) -> Color { s == .dark ? Color(rgb: 0x6A6A6E) : .white }
    #else
    private static func track(_ s: ColorScheme) -> Color { Color(rgb: 0x383A41) }
    private static func thumb(_ s: ColorScheme) -> Color { Color(rgb: 0x6D6E76) }
    #endif
}

private extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
