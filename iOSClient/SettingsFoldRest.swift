import SwiftUI

/// Settings' list coming to rest with the iPhone Duo's fold between two rows (SettingsFold has the rule and Noah's words). The rows
/// say where they are (`FoldMark`), the scroll view asks as a finger lifts (`FoldRest`) and goes there with its own slowing down,
/// so nothing moves after it has stopped. Under Reduce Motion too: it is the scroll's own end, no motion added to it.
///
/// Only with a fold across the list (`settingsFoldBand`): on every other screen no row says anything and the scroll view's own
/// place stands. Bending the Duo, a switch turned and a place Settings itself scrolls to move nothing more than they did.

/// What one list's rows say of themselves. An object, not state: nothing is drawn from it.
final class FoldSeams {
    fileprivate var rows: [UUID: SettingsFold.Span] = [:]
    fileprivate var lines: [UUID: CGFloat] = [:]
    /// The scroll view's frame in the pane's space (`SettingsFoldRest.pane`).
    fileprivate var list = CGRect.zero

    fileprivate func rest(from: CGFloat, to: CGFloat, band: CGRect, furthest: CGFloat) -> CGFloat {
        let line = SettingsFold.line(band, list: list)
        let seams = SettingsFold.seams(Array(rows.values), lines: Array(lines.values))
        let rest = SettingsFold.rest(from: from, to: to, line: line, seams: seams, furthest: furthest)
        #if DEBUG
        print("settings: let go, would stop at \(Int(to)) of \(Int(furthest)), stops at \(String(format: "%.1f", Double(rest))); the fold line "
              + (line.map { "\(Int($0)) pt down the list, on \(seams.contains { abs($0 - rest - (line ?? 0)) < 0.5 } ? "a gap" : "a row")" } ?? "not in the list"))
        #endif
        return rest
    }
}

private struct FoldBandKey: EnvironmentKey { static let defaultValue: CGRect? = nil }
private struct FoldSeamsKey: EnvironmentKey { static let defaultValue: FoldSeams? = nil }

extension EnvironmentValues {
    /// The fold across the one list, in the pane's space (HostSettingsPanel); nil in every other pose and on every other device.
    var settingsFoldBand: CGRect? {
        get { self[FoldBandKey.self] }
        set { self[FoldBandKey.self] = newValue }
    }

    /// Who the rows of a list tell where they are; nil, nobody asks.
    fileprivate var foldSeams: FoldSeams? {
        get { self[FoldSeamsKey.self] }
        set { self[FoldSeamsKey.self] = newValue }
    }
}

/// For one of Settings' scroll views (HostSettingsPanel's `part`).
struct SettingsFoldRest: ViewModifier {
    /// The pane's space, which is the stream screen's: the fold is given in it.
    static let pane = "Sill.settings.pane"

    @Environment(\.settingsFoldBand) private var band
    @State private var seams = FoldSeams()

    func body(content: Content) -> some View {
        content
            .scrollTargetBehavior(FoldRest(seams: seams, band: band))
            .environment(\.foldSeams, band == nil ? nil : seams)
            .background {
                if band != nil {
                    Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.pane)) } action: { seams.list = $0 }
                }
            }
            #if DEBUG
            .overlay(alignment: .top) { FoldLine(band: band) }
            #endif
    }
}

private struct FoldRest: ScrollTargetBehavior {
    let seams: FoldSeams
    let band: CGRect?

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        // A row of icons in the list scrolls sideways.
        guard let band, context.axes.contains(.vertical) else { return }
        target.rect.origin.y = seams.rest(from: context.originalTarget.rect.minY, to: target.rect.minY, band: band,
                                          furthest: context.contentSize.height - context.containerSize.height)
    }
}

/// A row says where it is in its list: a card, the words under one, a notice (`row`), or where one row of a card ends and the next
/// begins (`line`, this view's top). What says nothing is taken for a heading (SettingsFold.gap).
struct FoldMark: ViewModifier {
    enum Kind { case row, line }
    let kind: Kind
    @Environment(\.foldSeams) private var seams

    init(_ kind: Kind) { self.kind = kind }

    func body(content: Content) -> some View {
        content.background { if let seams { FoldTeller(kind: kind, seams: seams) } }
    }
}

private struct FoldTeller: View {
    let kind: FoldMark.Kind
    let seams: FoldSeams
    @State private var id = UUID()

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // In the rows' own space, so a scroll changes nothing here.
            .onGeometryChange(for: SettingsFold.Span.self) { geo in
                let at = geo.frame(in: .named(SettingsPlaceKeeper.rows))
                return SettingsFold.Span(top: at.minY, bottom: at.maxY)
            } action: { at in
                switch kind {
                case .row: seams.rows[id] = at
                case .line: seams.lines[id] = at.top
                }
            }
            .onDisappear {
                seams.rows[id] = nil
                seams.lines[id] = nil
            }
    }
}

#if DEBUG
/// `-SillSettingsFoldLine 1`: the fold drawn over the list, its middle a line and iOS's 40 pt a band, for photos.
private struct FoldLine: View {
    let band: CGRect?
    private static let shown = UserDefaults.standard.bool(forKey: "SillSettingsFoldLine")

    var body: some View {
        if Self.shown, let band {
            GeometryReader { geo in
                Color.orange.opacity(0.18)
                    .overlay { Color.orange.frame(height: 1) }
                    .frame(height: band.height)
                    .offset(y: band.minY - geo.frame(in: .named(SettingsFoldRest.pane)).minY)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
#endif
