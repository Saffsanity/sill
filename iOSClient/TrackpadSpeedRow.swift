import SwiftUI

/// Trackpad Speed's row in Settings › Touch and Trackpad (TrackpadSpeed has the rule): its name, the number, and a slider
/// under them, slow to fast between a tortoise and a hare as iPadOS's own Tracking Speed. The number follows the finger; the
/// slider stands on tenths and holds a little at 1.0×, with a light tap felt there; Reset, beside the number while it is not
/// 1.0×, goes back to it. Each change is stored at once, and the trackpad reads it at its next move. One adjustable element for
/// VoiceOver: a tenth a swipe, "1.3 times", and Reset among its actions.
struct TrackpadSpeedRow: View {
    /// The person used the row (the session's idle rule).
    let used: () -> Void

    @AppStorage(TrackpadSpeed.defaultsKey) private var stored = TrackpadSpeed.standard.raw
    @State private var taps = 0
    /// The slider's thumb, as wide as the system draws it, for what stands over or under a place on the track.
    @Environment(\.dynamicTypeSize) private var typeSize

    /// How the row shows its number: beside its name (the choice), over the slider's thumb, or beside its name with the ends
    /// and the middle marked under the slider. DEBUG `-SillTrackpadSpeedLook title|thumb|ticks` for the mockups.
    enum Look: String { case title, thumb, ticks }
    static let look: Look = {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillTrackpadSpeedLook"), let look = Look(rawValue: raw) { return look }
        #endif
        return .title
    }()

    private var speed: TrackpadSpeed { TrackpadSpeed.stored(stored) }

    private func set(_ new: TrackpadSpeed) {
        let old = speed
        guard new != old else { return }
        if TrackpadSpeed.felt(from: old, to: new) { taps += 1 }
        stored = new.raw
        used()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { name; Spacer(minLength: 8); reset; number }
                VStack(alignment: .leading, spacing: 4) { name; HStack(spacing: 12) { number; reset } }
            }
            .id(typeSize)       // measured afresh after a change of the text's size, as AdaptiveRow is
            if Self.look == .thumb { overThumb }
            slider
            if Self.look == .ticks { ticks }
        }
        .padding(.vertical, 10)
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TrackpadSpeed.rowTitle)
        .accessibilityValue(speed.spoken)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(speed.stepped(up: true))
            case .decrement: set(speed.stepped(up: false))
            @unknown default: break
            }
        }
        .accessibilityAction(named: Text(TrackpadSpeed.reset)) { set(.standard) }
    }

    private var name: some View { Text(TrackpadSpeed.rowTitle).foregroundStyle(Palette.text) }

    @ViewBuilder private var number: some View {
        if Self.look != .thumb {
            Text(speed.label).monospacedDigit().foregroundStyle(Palette.muted)
        }
    }

    /// Its room is kept while it is not offered, so nothing moves under the finger.
    private var reset: some View {
        let offered = speed != .standard
        return Button(TrackpadSpeed.reset) { set(.standard) }
            .buttonStyle(.plain)
            .font(.subheadline)
            .foregroundStyle(Palette.accent)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .padding(.vertical, -8)
            .opacity(offered ? 1 : 0)
            .disabled(!offered)
    }

    private var slider: some View {
        Slider(value: Binding(get: { speed.position }, set: { set(TrackpadSpeed(position: $0)) }), in: 0...1) {
            Text(TrackpadSpeed.rowTitle)
        } minimumValueLabel: {
            end("tortoise.fill")
        } maximumValueLabel: {
            end("hare.fill")
        }
        .tint(Palette.accent)
    }

    @ViewBuilder private func end(_ symbol: String) -> some View {
        if Self.look == .title { Image(systemName: symbol).font(.footnote).foregroundStyle(Palette.muted) }
    }

    // MARK: The other two looks

    /// The middle of the system's thumb runs from half its width inside the track's leading edge to half inside the other.
    private static let thumbWidth: CGFloat = 36
    private func at(_ position: Double, in width: CGFloat) -> CGFloat {
        Self.thumbWidth / 2 + CGFloat(position) * (width - Self.thumbWidth)
    }

    private var overThumb: some View {
        GeometryReader { g in
            Text(speed.label).font(.subheadline.monospacedDigit()).foregroundStyle(Palette.text).fixedSize()
                .position(x: at(speed.position, in: g.size.width), y: g.size.height / 2)
        }
        .frame(height: 20)
    }

    private var ticks: some View {
        let marks = [TrackpadSpeed(tenths: TrackpadSpeed.range.lowerBound), .standard, TrackpadSpeed(tenths: TrackpadSpeed.range.upperBound)]
        return GeometryReader { g in
            ForEach(marks, id: \.tenths) { mark in
                VStack(spacing: 2) {
                    Capsule().fill(Palette.muted).frame(width: 1.5, height: 5)
                    Text(mark.label).font(.caption2.monospacedDigit()).foregroundStyle(Palette.muted).fixedSize()
                }
                .position(x: at(mark.position, in: g.size.width), y: g.size.height / 2)
            }
        }
        .frame(height: 22)
    }
}
