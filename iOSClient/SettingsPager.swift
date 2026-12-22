import SwiftUI

/// Settings' first screen with a menu's page over it (Noah, 2026-12-22: "When entering menus, text size shifts and it looks
/// unnatural"; docs/settings-pane-plan.md, "Menus"), and what the two screens need of their own beside HostSettingsPanel's
/// rows: the place the first screen is left at (`SettingsPlaceKeeper`), a page's header (`SettingsPageHeader`) and the menus
/// as buttons (`SettingsMenuButtons`, look `c`).
///
/// A page slides over the first screen from the trailing edge and back, as iOS's own navigation does, and a finger's swipe
/// in from the leading edge draws it back with it, as full screen's own swipe comes in with the finger. Until 2026-12-22
/// each screen was made anew at every move and slid beside the other, and two things in it changed as it went:
/// - each scroll view found its width by reaching into the safe area beside it (`ignoresSafeArea`), which there is only
///   where the pane rests: on the Duo's cover, whose camera keeps 84 pt, every line of a moving page was wrapped 84 pt
///   narrower and wrapped again as it came to rest. Now the pane takes the whole width once, out here, where nothing moves,
///   and inside every width is said (`SettingsPane.Layout`), so none follows where a page is;
/// - the controls are UIKit's, which SwiftUI moves and grows from wherever they start to their place with the slide's own
///   animation (the Apps list's fault of 2026-12-20). Now nothing inside either screen is animated (`still`): the page
///   moves whole.
/// The first screen stays where it is, under the page, so going back finds it as it was left.
struct SettingsPager: View {
    /// The menu whose page is over the first screen; nil, none.
    let page: SettingsMenus.Page?
    /// Both screens, each as wide as the pane; their types erased, so the pager's is the same however many rows they have
    /// (the iOS 27.3 crash, docs/steps/2026-12-20-build-b.md).
    let first: AnyView
    let over: AnyView?
    /// The pane's width, its side insets in it.
    let width: CGFloat
    /// Reduce Motion: a page fades in over the first screen and out again, and nothing slides.
    let fades: Bool
    let motion: Animation
    /// Back to the first screen, with `motion`.
    let back: () -> Void
    /// DEBUG `-SillSettingsGo`'s `swipe`: a finger holding the page drawn back this far, 0…1; nil again, it lifts, and the
    /// page goes back.
    var held: CGFloat? = nil

    /// How far a finger has drawn the page back, 0…1 of the width.
    @State private var pull: CGFloat = 0

    var body: some View {
        let open = page != nil
        let drawn = fades ? 0 : pull
        ZStack(alignment: .topLeading) {
            first
                .still()
                .overlay {
                    Color.black.opacity(fades ? 0 : SettingsMotion.shade(open: open, pull: drawn))
                        .ignoresSafeArea(edges: .vertical)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .standing(at: fades ? 0 : SettingsMotion.first(width: width, open: open, pull: drawn))
                .allowsHitTesting(!open)
                .accessibilityHidden(open)
            if let page, let over {
                over
                    // The rows stay put under a finger that draws the page back.
                    .scrollDisabled(pull > 0)
                    .still()
                    .background { Palette.bar.ignoresSafeArea(edges: .vertical) }
                    .background(alignment: .leading) { PageEdge() }
                    .standing(at: SettingsMotion.page(width: width, pull: drawn))
                    .id(page)
                    .transition(turning(drawn))
                    .zIndex(1)
            }
        }
        .frame(width: width, alignment: .topLeading)
        // A swipe in from the leading edge goes back a page (SettingsBackSwipe), before anything else a stroke there might do.
        .background(SettingsBackSwipe(active: open, moved: { pull = CGFloat($0) }, settle: { withAnimation(motion) { pull = 0 } },
                                      back: goBack))
        #if DEBUG
        .onChange(of: held) { _, held in if let held { pull = held } else { goBack() } }
        #endif
    }

    /// A page comes in from the trailing edge and goes out there; let go by a finger that has `drawn` it part of the way, it
    /// goes the rest and no further, so it leaves as the first screen comes to its place.
    private func turning(_ drawn: CGFloat) -> AnyTransition {
        if fades { return .opacity }
        guard drawn > 0 else { return .move(edge: .trailing) }
        return .asymmetric(insertion: .move(edge: .trailing),
                           removal: .modifier(active: Standing(x: width - SettingsMotion.page(width: width, pull: drawn)),
                                              identity: Standing(x: 0)))
    }

    /// The finger's lift past the way back: the page goes on from where the finger left it.
    private func goBack() {
        withAnimation(motion) { pull = 0 }
        back()
    }
}

/// The shadow a page's leading edge casts on the first screen under it, just outside the page: both have the bars' colour, so
/// nothing else would show where one ends. At rest it is off the screen.
private struct PageEdge: View {
    var body: some View {
        LinearGradient(colors: [.black.opacity(0), .black.opacity(0.35)], startPoint: .leading, endPoint: .trailing)
            .frame(width: SettingsMotion.edge)
            .ignoresSafeArea(edges: .vertical)
            .flipsForRightToLeftLayoutDirection(true)
            .padding(.leading, -SettingsMotion.edge)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private extension View {
    /// Nothing inside is animated by what moves it: the controls are UIKit's, and SwiftUI would otherwise move and grow each
    /// from where it starts to its place with the slide (as in the Apps list, AppDrawer). A control's own motion, a switch's
    /// thumb or a segment's, is its own and stays.
    func still() -> some View { transaction { $0.animation = nil } }

    func standing(at x: CGFloat) -> some View { modifier(Standing(x: x)) }
}

/// A view `x` from its place toward the trailing edge, its size kept; measured from the leading edge, so right to left
/// mirrors it.
private struct Standing: ViewModifier {
    let x: CGFloat
    func body(content: Content) -> some View { content.padding(.leading, x).padding(.trailing, -x) }
}

// MARK: - The place the rows are left at

/// How the pane is laid out, and which opening of Settings it is: a change is a new layout to SettingsPlaceMemory.
struct SettingsPaneKey: Hashable {
    let opening: UUID
    let width: CGFloat
    let height: CGFloat
    let arrangement: SettingsPane.Layout.Arrangement

    init(opening: UUID, _ layout: SettingsPane.Layout) {
        self.opening = opening
        width = layout.size.width
        height = layout.size.height
        arrangement = layout.arrangement
    }
}

/// Where the person left a screen's rows (SettingsPlaceMemory), kept through a turn, a fold and, for the first screen, a
/// closing of Settings while this device stays connected. An object, not state: nothing is drawn from it, so a scroll
/// redraws nothing.
@MainActor final class SettingsPlaceKeeper {
    /// The rows' own space, from the first one's top.
    nonisolated static let rows = "Sill.settings.rows"

    private var memory = SettingsPlaceMemory()

    func stands(_ mark: SettingsPlace.Mark, _ seen: SettingsPlace.Seen, in layout: SettingsPaneKey) {
        memory.stands(mark, seen, layout: layout, at: ProcessInfo.processInfo.systemUptime)
    }

    func opens(_ page: SettingsMenus.Page) { memory.opens(page) }

    func forget() { memory.forget() }

    /// The rows laid out as `layout`: back to where they were left.
    func restore(_ reader: ScrollViewProxy, in layout: SettingsPaneKey) {
        memory.laidOut(layout, at: ProcessInfo.processInfo.systemUptime)
        guard let place = memory.place else { return }
        let anchor = place.share.map { UnitPoint(x: 0.5, y: $0) }
        switch place.mark {
        case .menu(let page): reader.scrollTo(page, anchor: anchor)
        case .row(let row): reader.scrollTo(row, anchor: anchor)
        }
        #if DEBUG
        print("settings: back to \(place)")
        #endif
    }

    /// The first screen's of each window's client, one a connection: a new one begins at its top.
    private static var sessions: [ObjectIdentifier: (connected: Date?, keeper: SettingsPlaceKeeper)] = [:]
    static func first(of client: StreamClient) -> SettingsPlaceKeeper {
        let id = ObjectIdentifier(client)
        if let kept = sessions[id], kept.connected == client.connectedAt { return kept.keeper }
        let keeper = SettingsPlaceKeeper()
        sessions[id] = (client.connectedAt, keeper)
        return keeper
    }
}

/// Whose rows these are: where their screen is left (the first screen's or the open page's) and how it is laid out. In the
/// environment of each scroll view's rows (HostSettingsPanel's `part`), for their marks.
struct SettingsScreen {
    let place: SettingsPlaceKeeper
    let layout: SettingsPaneKey
}

private struct SettingsScreenKey: EnvironmentKey {
    static let defaultValue: SettingsScreen? = nil
}

extension EnvironmentValues {
    var settingsScreen: SettingsScreen? {
        get { self[SettingsScreenKey.self] }
        set { self[SettingsScreenKey.self] = newValue }
    }
}

/// Tells its screen where this row stands, as it moves (SettingsPlace); nil tells nothing. Where the rows fit there is no
/// scroll view, and nothing to tell.
struct SettingsMark: ViewModifier {
    let mark: SettingsPlace.Mark?
    @Environment(\.settingsScreen) private var screen

    init(_ mark: SettingsPlace.Mark?) { self.mark = mark }

    func body(content: Content) -> some View {
        content.onGeometryChange(for: SettingsPlace.Seen.self) { geo in
            SettingsPlace.Seen(top: geo.frame(in: .scrollView).minY, from: geo.frame(in: .named(SettingsPlaceKeeper.rows)).minY,
                               height: geo.size.height, room: geo.bounds(of: .scrollView)?.height ?? 0)
        } action: { seen in
            if let mark, let screen { screen.place.stands(mark, seen, in: screen.layout) }
        }
    }
}

extension View {
    /// This scroll view's rows go back to where the person left them whenever they are laid out again: made anew (a fold's
    /// halves, Settings opened again) or in another size.
    func settingsPlace(_ screen: SettingsScreen, _ reader: ScrollViewProxy) -> some View {
        onAppear { screen.place.restore(reader, in: screen.layout) }
            .onChange(of: screen.layout) { _, layout in screen.place.restore(reader, in: layout) }
    }
}

// MARK: - A page's header

/// A menu's page's header: the way back and Done on one line, the page's name under them on a line of its own, `SettingsPane.
/// titleGap` clear, so the name never lies in the way back's 44 pt and has the column's whole width whatever its length
/// (Noah, 2026-12-22: "in sub menus the titles are close to the return to main settings button"). The first line is as tall
/// as the first screen's, whose name is larger, so Done stays where it was as a page comes over it. Or, in the looks that say
/// so (`SettingsLook.titleBesideBack`), the way back as an arrow alone with the name beside it, where the first screen has
/// the Mac's, in its size.
struct SettingsPageHeader<Done: View>: View {
    let title: String
    /// How wide the name may be (the book pose: the leading page's column); nil: the header's.
    let words: CGFloat?
    let beside: Bool
    let focus: AccessibilityFocusState<HostSettingsPanel.HeaderFocus?>.Binding
    let back: () -> Void
    @ViewBuilder let done: () -> Done

    /// Grows with the text, as the lines it is between do.
    @ScaledMetric(relativeTo: .title3) private var gap = SettingsPane.titleGap

    var body: some View {
        if beside {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Button(action: back) {
                        Image(systemName: "chevron.left").font(.title3.weight(.semibold))
                            .padding(.vertical, 11)
                            .padding(.leading, 20)
                            .padding(.trailing, 9)
                            .contentShape(Rectangle())
                    }
                    .padding(.vertical, -11)
                    .padding(.leading, -20)
                    .padding(.trailing, -9)
                    .modifier(WayBack())
                    name
                }
                .frame(maxWidth: words, alignment: .leading)
                Spacer(minLength: 8)
                done()
            }
        } else {
            VStack(alignment: .leading, spacing: gap) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    ZStack(alignment: .leadingFirstTextBaseline) {
                        // The first screen's line, unseen: its height and its baseline.
                        Text(verbatim: "\u{200B}").font(.title3.weight(.semibold)).accessibilityHidden(true)
                        // A 44 pt tall tap area without moving the words, as Done's.
                        Button(action: back) {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left").font(.body.weight(.semibold))
                                Text(SettingsMenus.back)
                            }
                            .padding(.vertical, 11)
                            .padding(.horizontal, 4)
                            .contentShape(Rectangle())
                        }
                        .padding(.vertical, -11)
                        .padding(.horizontal, -4)
                        .font(.body)
                        .modifier(WayBack())
                    }
                    Spacer(minLength: 8)
                    done()
                }
                name.frame(maxWidth: words, alignment: .leading)
            }
        }
    }

    /// Two lines where it needs them (the largest type on the narrowest screens), never cut.
    private var name: some View {
        Text(title)
            .font(.title3.weight(.semibold))
            .foregroundStyle(Palette.text)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused(focus, equals: .page)
    }

    /// What the way back is, however it looks. ⌘[ goes back, as in a browser or Files.
    private struct WayBack: ViewModifier {
        func body(content: Content) -> some View {
            content
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accent)
                .accessibilityLabel(SettingsMenus.back)
                .accessibilityHint(SettingsMenus.backHint)
                .keyboardShortcut("[", modifiers: .command)
        }
    }
}

// MARK: - The menus as buttons (look `c`)

/// The menus as the stream screen's own buttons (BarButton's colours, corner and type): a symbol over a short name, five to a
/// row, six where there are eleven (an iPad's Apple Pencil). Each is known to the first screen's place, as a menu's row is.
struct SettingsMenuButtons: View {
    let menus: [SettingsMenus.Page]
    let focus: AccessibilityFocusState<HostSettingsPanel.HeaderFocus?>.Binding
    let open: (SettingsMenus.Page) -> Void

    private var columns: Int { menus.count > 10 ? 6 : 5 }

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(stride(from: 0, to: menus.count, by: columns)), id: \.self) { start in
                HStack(spacing: 8) {
                    ForEach(0..<columns, id: \.self) { place in
                        if start + place < menus.count {
                            button(menus[start + place])
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 0)      // a short last row keeps its buttons' width
                        }
                    }
                }
            }
        }
    }

    private func button(_ page: SettingsMenus.Page) -> some View {
        Button { open(page) } label: {
            VStack(spacing: 4) {
                Image(systemName: page.symbol)
                    .font(.system(size: 22))
                    .foregroundStyle(Palette.text)
                    .frame(height: 26)
                Text(page.shortTitle)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Palette.barLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(page.title)
        .accessibilityInputLabels([page.shortTitle, page.title])
        .accessibilityHint(SettingsMenus.menuHint)
        .accessibilityFocused(focus, equals: .menu(page))
        .id(page)
        .modifier(SettingsMark(.menu(page)))
    }
}

#if DEBUG
/// DEBUG `-SillSettingsRulers 1`: each group of rows outlined, with where it stands and how large it is ("x 16 · 350 × 132"),
/// so a photo measures the pane; a group that asks for more than its column shows it.
struct SettingsRuler: ViewModifier {
    private static let shown = UserDefaults.standard.bool(forKey: "SillSettingsRulers")

    func body(content: Content) -> some View {
        if Self.shown {
            content.overlay {
                GeometryReader { geo in
                    let f = geo.frame(in: .global)
                    Rectangle().strokeBorder(Color.orange, lineWidth: 0.5)
                        .overlay(alignment: .topTrailing) {
                            Text(verbatim: String(format: "x %.1f · %.1f × %.1f", f.minX, f.width, f.height))
                                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 3)
                                .background(Color.orange)
                        }
                }
                .allowsHitTesting(false)
            }
        } else {
            content
        }
    }
}
#endif
