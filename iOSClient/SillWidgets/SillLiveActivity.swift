import ActivityKit
import SwiftUI
import WidgetKit

/// Sill's own Live Activity (LiveFace says what it shows): the card on the Lock Screen, and the Dynamic Island. A tap opens Sill.
struct SillLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SillActivity.self) { context in
            LiveCard(face: context.state.face, stale: context.isStale)
        } dynamicIsland: { context in
            let face = context.state.face, stale = context.isStale, paint = LivePaint(face, stale: stale, dark: true)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: face.symbol(stale: stale)).font(.system(size: 26)).foregroundStyle(paint.ink).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let clock = face.clock(stale: stale) {
                        LiveClock(range: clock).font(.system(size: 27, weight: .semibold, design: .rounded)).foregroundStyle(paint.ink)
                            .frame(maxWidth: 110, alignment: .trailing).padding(.trailing, 4)
                    } else if let ring = face.ring(stale: stale) {
                        Text(timerInterval: ring, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
                            .font(.system(size: 27, weight: .semibold, design: .rounded)).foregroundStyle(paint.ink)
                            .frame(maxWidth: 80, alignment: .trailing).padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) { LiveHeld(face: face, stale: stale) }
            } compactLeading: {
                LiveSign(face: face, stale: stale, place: .leading, tight: false)
            } compactTrailing: {
                Trailing(face: face, stale: stale)
            } minimal: {
                LiveSign(face: face, stale: stale, place: .alone, tight: true)
            }
            .keylineTint(paint.ink)
        }
    }

    /// The trailing sign: a clock where there is room, the Mac where there is not.
    private struct Trailing: View {
        let face: LiveFace
        let stale: Bool
        var body: some View {
            if #available(iOS 27.0, *) { Measured(face: face, stale: stale) } else { LiveSign(face: face, stale: stale, place: .trailing, tight: false) }
        }
    }

    @available(iOS 27.0, *)
    private struct Measured: View {
        @Environment(\.isDynamicIslandLimitedInWidth) private var tight
        let face: LiveFace
        let stale: Bool
        var body: some View { LiveSign(face: face, stale: stale, place: .trailing, tight: tight) }
    }
}
