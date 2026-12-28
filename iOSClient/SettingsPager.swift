import SwiftUI

/// Settings in one list: its first screen with a menu's page over it (two pages side by side are SettingsBook's; Noah, 2026-12-22: "When entering menus, text size shifts and it looks
/// unnatural"; docs/settings-pane-plan.md, "Menus"), and what the two screens need of their own beside HostSettingsPanel's
/// rows: the place the first screen is left at (`SettingsPlaceKeeper`) and a page's header (`SettingsPageHeader`).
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
    let page: AnyHashable?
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
    /// `over` is a pager itself, with a page of its own over this page (`Deep`): it moves its own, so only what it holds is still.
    var nests = false
    /// A page lies over this pager's page now: a swipe back is that one's.
    var covered = false
    /// `first` is SettingsBook, whose pages move by themselves.
    var moves = false

    /// How far a finger has drawn the page back, 0…1 of the width.
    @State private var pull: CGFloat = 0

    var body: some View {
        let open = page != nil
        let drawn = fades ? 0 : pull
        ZStack(alignment: .topLeading) {
            first
                .still(!moves)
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
                    .still(!nests)
                    .background { Palette.bar.ignoresSafeArea(edges: .vertical) }
                    .background(alignment: .leading) { PageEdge() }
                    .standing(at: SettingsMotion.page(width: width, pull: drawn))
                    .id(page)
                    .transition(turning(drawn))
                    .zIndex(1)
            }
        }
        .frame(width: width, alignment: .topLeading)
        // A swipe in from the leading edge goes back a page (SettingsBackSwipe, SettingsBackDrag), before anything else a stroke there might do.
        .background(SettingsBackSwipe(active: open && !covered, moved: { pull = CGFloat($0) }, settle: settle, back: back))
        // Gone, by the finger or any other way while it held the page: the next page opens in its place.
        .onChange(of: open) { _, open in if !open { pull = 0 } }
        #if DEBUG
        // The page on top alone, as the swipe itself (`active`).
        .onChange(of: held) { _, held in
            guard open, !covered else { return }
            if let held { pull = held } else { back() }
        }
        #endif
    }

    /// Let go too soon: the page goes back to its place.
    private func settle() {
        withAnimation(motion) { pull = 0 }
    }

    /// A page comes in from the trailing edge and goes out there; let go by a finger that has `drawn` it part of the way, it
    /// goes the rest and no further, so it leaves as the first screen comes to its place.
    private func turning(_ drawn: CGFloat) -> AnyTransition {
        if fades { return .opacity.lettingGo }
        return .asymmetric(insertion: .modifier(active: Standing(x: width), identity: Standing(x: 0)),
                           removal: .modifier(active: Standing(x: width - SettingsMotion.page(width: width, pull: drawn)),
                                              identity: Standing(x: 0))).lettingGo
    }
}

extension Animation {
    /// Settings' pane coming up, a menu's page coming in, and going back.
    static var settingsMove: Animation {
        #if DEBUG
        if SettingsTry.spring { return .spring(duration: 0.35, bounce: 0) }
        #endif
        return .settling(duration: SettingsPane.openSeconds)
    }
}

extension AnyTransition {
    /// This transition, and what leaves by it takes no touch from the moment it is told to go. SwiftUI keeps a view that leaves
    /// until its animation is wholly over, touches and all, and takes them where the view stood (`ignoredByLayout`): a menu's page
    /// gone back from kept every touch from Settings' first screen for a second (Noah, 2026-12-24, on his iPhone Duo: "touch takes
    /// a second to start working when switching panels … Only when switching to the main settings"). For everything that can be
    /// touched and goes; Tests/checks/full-rate looks at each `.transition` in the app.
    var lettingGo: AnyTransition { combined(with: .modifier(active: TakesTouches(on: false), identity: TakesTouches(on: true))) }
}

private struct TakesTouches: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { content.allowsHitTesting(on) }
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

extension View {
    /// Nothing inside is animated by what moves it: the controls are UIKit's, and SwiftUI would otherwise move and grow each
    /// from where it starts to its place with the slide (as in the Apps list, AppDrawer). A control's own motion, a switch's
    /// thumb or a segment's, is its own and stays.
    func still(_ on: Bool = true) -> some View {
        #if DEBUG
        let on = on && !SettingsTry.animated
        #endif
        return transaction { if on { $0.animation = nil } }
    }

    func standing(at x: CGFloat) -> some View { modifier(Standing(x: x)) }
}

/// A view `x` from its place toward the trailing edge, its size kept. Moved as it is drawn, not as it is laid out (`MovedWhole`).
/// SwiftUI turns the move round itself, right to left: turned here too, a page came in from the wrong side (photos, 2026-12-25).
struct Standing: ViewModifier {
    let x: CGFloat
    func body(content: Content) -> some View {
        content.modifier(MovedWhole(x: x, y: 0).ignoredByLayout())
    }
}

/// A view and all that is in it drawn `x` and `y` from its place, as one picture; used with `ignoredByLayout()`, so everything
/// in it is laid out where it comes to rest, the ground under the status bar and beside the camera too, and the pane is not laid
/// out again at each frame. Settings opens and closes with it (StreamScreen's `settingsTransition`), and its pages come and go.
///
/// A place that is laid out (`.move`, `.offset`, padding) does not move a view whole: SwiftUI hands the new place down and each
/// view in it that draws something goes there with its own animation. Settings' screens have none (`still`), so their words and
/// cards stood in their places at the first frame while the ground, outside `still`, came up behind them for 0.35 s (Noah,
/// 2026-12-23, on his iPhone Duo: "The background loads in too slowly when accessing Settings").
struct MovedWhole: GeometryEffect {
    var x: CGFloat
    var y: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(x, y) }
        set { x = newValue.first; y = newValue.second }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: x, y: y))
    }

    /// Up from under the screen's bottom edge, and back down there: `travel` is SettingsPane's.
    static func rising(_ travel: CGFloat) -> AnyTransition {
        .modifier(active: MovedWhole(x: 0, y: travel).ignoredByLayout(), identity: MovedWhole(x: 0, y: 0).ignoredByLayout())
    }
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

    /// The layout alone, whichever opening it is of.
    var shape: [AnyHashable] { [width, height, arrangement] }
}

/// Where the person left a screen's rows (SettingsPlaceMemory), kept through a turn, a fold and, for the first screen, a
/// closing of Settings while this device stays connected. An object, not state: nothing is drawn from it, so a scroll
/// redraws nothing.
@MainActor final class SettingsPlaceKeeper {
    /// The rows' own space, from the first one's top.
    nonisolated static let rows = "Sill.settings.rows"

    private var memory = SettingsPlaceMemory()
    private var starts = SettingsStarts()

    func stands(_ mark: SettingsPlace.Mark, _ seen: SettingsPlace.Seen, in screen: SettingsScreen) {
        memory.stands(mark, seen, layout: screen.layout, at: ProcessInfo.processInfo.systemUptime)
        guard seen.room > 0, starts.isNow(screen.layout.opening, screen.layout.shape) else { return }
        starts.stands(screen.part, scrolled: seen.scrolled)
    }

    /// The rows of `screen`'s scroll view go so far down.
    func goes(_ furthest: CGFloat, in screen: SettingsScreen) {
        guard starts.isNow(screen.layout.opening, screen.layout.shape) else { return }
        starts.goes(screen.part, furthest: furthest)
    }

    /// Where `screen`'s scroll view begins, and whether its rows are known to scroll (SettingsStarts).
    func start(_ screen: SettingsScreen) -> (at: CGFloat?, scrolls: Bool) {
        guard Self.canBegin else { return (nil, false) }
        starts.laidOut(screen.layout.opening, screen.layout.shape)
        return (starts.start(screen.part), starts.scrolls(screen.part))
    }

    /// A scroll view can be made at a place since iOS 18; before, its rows are scrolled there.
    private static let canBegin: Bool = {
        #if DEBUG
        if SettingsTry.scrolled { return false }
        #endif
        if #available(iOS 18.0, *) { return true } else { return false }
    }()

    func opens(_ page: SettingsMenus.Page) { memory.opens(page) }
    func gone(_ mark: SettingsPlace.Mark) { memory.gone(mark) }

    func forget() { memory.forget() }

    /// The next opening begins at the top, wherever the rows were left (the offer of the Settings Tour stands there).
    func startOver() {
        memory.forget()
        starts = SettingsStarts()
    }

    /// The rows laid out as `layout`: back to where they were left, unless their scroll view was made there.
    func restore(_ reader: ScrollViewProxy, in layout: SettingsPaneKey) {
        memory.laidOut(layout, at: ProcessInfo.processInfo.systemUptime)
        starts.laidOut(layout.opening, layout.shape)
        if Self.canBegin, starts.begins { return }
        guard let place = memory.place else { return }
        let anchor = place.share.map { UnitPoint(x: 0.5, y: $0) }
        switch place.mark {
        case .menu(let page): reader.scrollTo(page, anchor: anchor)
        case .row(let row): reader.scrollTo(row, anchor: anchor)
        case .favorite: reader.scrollTo(place.mark, anchor: anchor)
        }
        #if DEBUG
        print("settings: back to \(place)")
        Moves.step("rows scrolled to their place")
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
    /// Which of the screen's scroll views, by where it stands: one, or the two around a fold.
    var part: [CGFloat] = []
    /// Two pages side by side: where its scroll view stood as it opened, which it is known by wherever it stands since.
    var opened: CGRect? = nil

    func scrolling(_ scroll: CGRect) -> SettingsScreen {
        let at = opened ?? scroll
        return SettingsScreen(place: place, layout: layout, part: [at.minX, at.minY], opened: opened)
    }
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
            if let mark, let screen {
                screen.place.stands(mark, seen, in: screen)
            }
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

    /// This scroll view is made where its rows stood when Settings was closed (SettingsStarts), and says how far they go.
    @ViewBuilder func settingsStart(_ screen: SettingsScreen) -> some View {
        if #available(iOS 18.0, *) {
            defaultScrollAnchor(screen.place.start(screen).at.map { UnitPoint(x: 0.5, y: $0) }, for: .initialOffset)
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height - $0.containerSize.height } action: { _, furthest in
                    screen.place.goes(furthest, in: screen)
                }
        } else {
            self
        }
    }
}

// MARK: - A page's header

/// A menu's page's header, on every screen: the way back and Done on one line, the page's name under them on a line of its
/// own, `SettingsPane.titleGap` clear, so the name never lies in the way back's 44 pt and has the column's whole width
/// (Noah, 2026-12-22, on the cover: "in sub menus the titles are close to the return to main settings button"; and on the
/// inner screen: "Settings back button is still too close to the titles though"). "Sound, Camera and Microphone", the longest
/// name, is one line there on the narrowest screen, the cover upright. The first line is as tall as the first screen's, whose
/// name is larger, so Done stays where it was as a page comes over it.
///
/// On two pages side by side (SettingsBook) the first line is pinned over both, without a name, and each page has its name under
/// that line's room, without a way back: one header, so a page's name stands alike in both.
struct SettingsPageHeader<Done: View>: View {
    /// Nil: no name, the first line alone.
    let title: String?
    /// The way back, by the page it goes to (nil: none, its line stands empty), and VoiceOver's hint on it.
    var way: String? = SettingsMenus.back
    var hint = SettingsMenus.backHint
    /// How much of the way back shows, 0…1: on two pages it fades in as the first menu opens, and with a finger.
    var shows: CGFloat = 1
    /// How wide the name may be (two pages side by side: a page's column); nil: the header's.
    let words: CGFloat?
    let focus: AccessibilityFocusState<HostSettingsPanel.HeaderFocus?>.Binding
    /// What VoiceOver's focus knows the name by.
    var name = HostSettingsPanel.HeaderFocus.page
    let back: () -> Void
    @ViewBuilder let done: () -> Done

    /// Grows with the text, as the lines it is between do.
    @ScaledMetric(relativeTo: .title3) private var gap = SettingsPane.titleGap

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                ZStack(alignment: .leadingFirstTextBaseline) {
                    // The first screen's line, unseen: its height and its baseline.
                    Text(verbatim: "\u{200B}").font(.title3.weight(.semibold)).accessibilityHidden(true)
                    if let way { wayBack(way) }
                }
                Spacer(minLength: 8)
                done()
            }
            // Two lines where it needs them (the largest type on the narrowest screens), never cut.
            if let title {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: words, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focus, equals: name)
            }
        }
    }

    private func wayBack(_ way: String) -> some View {
        // A 44 pt tall tap area without moving the words, as Done's.
        Button(action: back) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.backward").font(.body.weight(.semibold))
                Text(way)
            }
            .padding(.vertical, 11)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .padding(.vertical, -11)
        .padding(.horizontal, -4)
        .buttonStyle(.plain)
        .foregroundStyle(Palette.accent)
        .font(.body)
        .accessibilityLabel(way)
        .accessibilityHint(hint)
        // ⌘[ goes back, as in a browser or Files.
        .keyboardShortcut("[", modifiers: .command)
        // Another page's name in it comes at once; only its coming and going fades, coming once the Mac's name has slid from under it.
        .still()
        .opacity(shows)
        .animation(shows > 0 ? .easeOut(duration: 0.16).delay(0.14) : .easeOut(duration: 0.1), value: shows > 0)
        .disabled(shows == 0)
        .accessibilityHidden(shows == 0)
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

// MARK: - What Settings covers

/// Tells the client that Settings covers the stream screen, from its opening until it has gone: nothing under it is drawn again
/// while Settings moves or is used (StreamClient.underSettings), which would be a late frame in what is.
struct SettingsCovers: ViewModifier {
    let client: StreamClient
    let open: Bool
    /// A quick launch on the Mac that streams (`StreamClient.quickOpenTaps`): whatever is open over the picture goes.
    let quickOpened: () -> Void

    /// Going, Settings has left the screen well within this many of its seconds.
    static let gone = 2.0

    func body(content: Content) -> some View {
        content
            .onChange(of: open, initial: true) { _, open in covers(open) }
            .onChange(of: client.quickOpenTaps) { _, _ in quickOpened() }
            .onDisappear { client.underSettings = false }
    }

    private func covers(_ open: Bool) {
        #if DEBUG
        Moves.step("the stream screen under it")
        // `-SillFullRate 0` compares with everything published, as before 2026-12-23.
        let hides = MoveCount.asks, after = SettingsPane.closeSeconds * Self.gone * SlowMotion.factor
        PublishNoise.shared.watch(client, open: open)
        #else
        let hides = true, after = SettingsPane.closeSeconds * Self.gone
        #endif
        opening &+= open ? 1 : 0
        if open {
            client.underSettings = hides
        } else if client.underSettings {
            let left = opening
            DispatchQueue.main.asyncAfter(deadline: .now() + after) { if opening == left { client.underSettings = false } }
        }
    }

    /// How often it opened: opened again before it was gone, the client stays told.
    @State private var opening = 0
}

#if DEBUG
/// `-SillSettingsNoise 1`: while Settings shows, a window's picture comes every quarter second, as while a Mac streams.
@MainActor private final class PublishNoise {
    static let shared = PublishNoise()
    private var timer: Timer?

    func watch(_ client: StreamClient, open: Bool) {
        timer?.invalidate()
        timer = nil
        guard open, UserDefaults.standard.bool(forKey: "SillSettingsNoise") else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak client] _ in
            MainActor.assumeIsolated {
                guard let client, let (id, image) = client.thumbnails.first else { return }
                client.showThumbnail(image, of: id)
            }
        }
    }
}
#endif
