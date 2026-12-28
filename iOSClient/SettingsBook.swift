import SwiftUI

/// Settings on two pages side by side (Noah, 2026-12-25: "when you open a menu, that menu on the right side moves to the left and
/// the new window opens on the right, and then when you go in reverse, it's vice versa"; docs/settings-pane-plan.md, "Two pages"):
/// the iPhone Duo half open like a book or flat on its side, and an iPad on its side (`SettingsPane.sideBySide`). Everywhere else
/// Settings is one list with a menu's page over it (SettingsPager).
///
/// The pages stand in a row (`SettingsMenus.leaves`): the important settings, the list of menus, the menu opened, what opened from
/// there. The screen shows the last two. Opening one moves the row on by a page and going back moves it the other way, all of it
/// together across the whole screen, with nothing over the middle: around the book pose's fold the pages rest 40 pt apart and pass
/// through that band as they go (Noah: "there is a gray bar in the center of the screen … you should just remove it so that things
/// just flow naturally through the screen"). The way back and Done stay where they are, over the pages.
///
/// How it moves: each page is laid out at once where it comes to rest, so it takes touches there and its controls, which are
/// UIKit's, never move by themselves (SettingsPager's `still`); `Turned` draws it from where it was. A page stays in the row, and at
/// its scroll place, for as long as what opened from it is open.
struct SettingsBook: View {
    struct Page: Identifiable {
        let id: SettingsMenus.Leaf
        /// Its leading edge from the pane's, where it rests now (`SettingsPane.Layout.stands`).
        let x: CGFloat
        /// Its type erased, as SettingsPager's screens.
        let view: AnyView
    }

    /// The row, two pages at least.
    let pages: [Page]
    /// The pane's width, its side insets in it, and how far the row goes for a page (`SettingsPane.Layout.turn`).
    let width: CGFloat
    let turn: CGFloat
    /// How many pages the last opening went on by: 2 for Connection Test from the first page's warning, else 1.
    let jump: Int
    /// Reduce Motion: a page fades in and out where it stands, and nothing slides.
    let fades: Bool
    let motion: Animation
    /// DEBUG `-SillSettingsGo`'s `swipe`: a finger holding the pages drawn back this far, 0…1 of the width; nil again, it lifts and
    /// they go back.
    var held: CGFloat? = nil
    /// A screen lies over both pages now (the key row's editor): a swipe back is that one's.
    var covered = false
    /// Back a page, with `motion`.
    let back: () -> Void
    /// The way back and Done, given how much of the way back shows.
    let bar: (CGFloat) -> AnyView

    /// How far a finger has drawn the row back, 0…1 of a page, and from which level: gone from there, it is nothing, in the very
    /// change that goes back, so the row goes on from under the finger.
    private struct Pull: Equatable {
        var level = 0
        var share: CGFloat = 0
    }
    @State private var pull = Pull()

    /// How many menus are open, one in another: 0, the important settings and the list of menus.
    private var level: Int { pages.count - 2 }

    var body: some View {
        let level = self.level
        let drawn = pull.level == level ? pull.share : 0
        ZStack(alignment: .topLeading) {
            ForEach(Array(pages.enumerated()), id: \.element.id) { i, page in
                page.view
                    // The rows stay put under a finger that draws the pages back.
                    .scrollDisabled(drawn > 0)
                    // Toward the trailing edge, as the slide: SwiftUI turns offsets and effects round itself, right to left.
                    .offset(x: page.x)
                    .still()
                    .modifier(Turned(at: CGFloat(level) - drawn, level: CGFloat(level), turn: fades ? 0 : turn).ignoredByLayout())
                    .allowsHitTesting(i >= level)
                    .accessibilityHidden(i < level)
                    .transition(turning(drawn))
                    .zIndex(Double(i))
            }
            bar(level > 0 ? 1 - (level == 1 ? drawn : 0) : 0)
                .zIndex(100)
                // The way back is read first, then the left page, then the right.
                .accessibilitySortPriority(1)
        }
        .frame(width: width, alignment: .topLeading)
        .environment(\.settingsMarks, true)
        // A swipe in from the leading edge goes back a page, as in one list; the pages stay under the finger.
        .background(SettingsBackSwipe(active: level > 0 && !covered, moved: { draw(CGFloat($0)) }, settle: settle, back: back))
        .onChange(of: level) { _, level in pull = Pull(level: level) }
        #if DEBUG
        .onChange(of: held) { _, held in guard !covered else { return }; if let held { draw(held) } else { back() } }
        #endif
    }

    /// A finger has gone `share` of the pane's width.
    private func draw(_ share: CGFloat) {
        guard !fades else { return }
        pull = Pull(level: level, share: SettingsMotion.strip(pull: share, width: width, turn: turn))
    }

    /// Let go too soon: the pages go back to their places.
    private func settle() {
        withAnimation(motion) { pull = Pull(level: level) }
    }

    /// A page comes in with the row, from as far past the trailing page as the row goes on, and goes out there, the rest of the way
    /// from under a finger.
    private func turning(_ drawn: CGFloat) -> AnyTransition {
        if fades { return .opacity.lettingGo }
        return .asymmetric(insertion: .modifier(active: Standing(x: CGFloat(jump) * turn), identity: Standing(x: 0)),
                           removal: .modifier(active: Standing(x: (1 - drawn) * turn), identity: Standing(x: 0))).lettingGo
    }
}

/// The row of pages drawn on its way from one level to the next, laid out for the one it goes to: at a move's first frame `level` is
/// already the new one and `at` still the old, so every page is drawn where it was, and `at` goes the way with the move's curve.
private struct Turned: GeometryEffect {
    var at: CGFloat
    let level: CGFloat
    let turn: CGFloat

    var animatableData: CGFloat {
        get { at }
        set { at = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: SettingsMotion.strip(level: level, at: at, turn: turn), y: 0))
    }
}

// MARK: - The row that is open

private struct SettingsMarksKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Settings has two pages side by side, so a row whose page is open beside it says so (`OpenRow`).
    var settingsMarks: Bool {
        get { self[SettingsMarksKey.self] }
        set { self[SettingsMarksKey.self] = newValue }
    }
}

/// A row whose page is open on the right, in the colour of a bar's button whose thing is showing; for VoiceOver, selected. `first`
/// and `last` in its card, whose corners it then has.
struct OpenRow: ViewModifier {
    let open: Bool
    var first = true
    var last = true
    @Environment(\.settingsMarks) private var marks

    func body(content: Content) -> some View {
        let shown = open && marks
        content
            .background {
                if shown {
                    UnevenRoundedRectangle(topLeadingRadius: first ? 12 : 0, bottomLeadingRadius: last ? 12 : 0,
                                           bottomTrailingRadius: last ? 12 : 0, topTrailingRadius: first ? 12 : 0, style: .continuous)
                        .fill(Palette.controlOpen)
                }
            }
            .accessibilityAddTraits(shown ? .isSelected : [])
    }
}

/// The line between two rows, away while either is marked open.
struct BesideOpenRow: ViewModifier {
    let open: Bool
    @Environment(\.settingsMarks) private var marks

    func body(content: Content) -> some View { content.opacity(open && marks ? 0 : 1) }
}
