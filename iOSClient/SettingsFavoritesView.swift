import SwiftUI
import UIKit

/// Favorites on Settings' first screen, and the menu they are added from (SettingsFavorites has the rules and the words; Noah,
/// 2026-12-25; docs/settings-pane-plan.md, "Favorites"). HostSettingsPanel gives the settings' own rows, so a favorite is the row
/// its menu has, with the same control.
///
/// Its own changes move by themselves (`motion`): the pane keeps still everything in it that something else moves (`still`), so
/// each names what it goes by.

// MARK: - The section

/// "Favorites", with Edit beside it once there is something to edit; the rows; and Add a Favorite last, alone while there are
/// none. While Edit is on, each row is its name between a red minus, which asks before it deletes, and a handle to drag it by.
///
/// The drag is not a `List`'s own: a List scrolls itself, so in the pane's scroll view it could neither go along at the page's
/// ends nor leave the heading in sight. The handle is UIKit's long press, begun as the finger lands (`FavoriteGrip`), the sums
/// are FavoriteDrag's.
struct FavoritesSection: View {
    typealias Setting = SettingsMenus.Setting

    /// What the rows' motion goes by.
    struct Look: Equatable {
        let shown: [Setting]
        let editing: Bool
    }

    /// DEBUG (SettingsHarness): a minus tapped, or a row held by its handle this far from its place, for a photo.
    enum Held: Equatable {
        case asked(Setting)
        case carried(Setting, CGFloat)
    }

    /// The room under the rows, which the page is scrolled to as one is added.
    static let foot = "Sill.settings.favorites.foot"
    private nonisolated static let space = "Sill.settings.favorites"

    let shown: [Setting]
    /// The menu to add from is open: Edit waits, and Add a Favorite is lit.
    let adding: Bool
    @Binding var editing: Bool
    let held: Held?
    let title: (Setting) -> String
    let row: (Setting) -> AnyView
    /// Nil under Reduce Motion.
    let motion: Animation?
    let add: () -> Void
    let delete: (Setting) -> Void
    let order: ([Setting]) -> Void

    /// The row whose minus was tapped: Delete stands at its end.
    @State private var asked: Setting?
    /// The row a finger has by its handle, or that goes to its new place (`lands`).
    @State private var taken: Setting?
    @State private var drag: FavoriteDrag?
    @State private var lands = false
    /// The list the row was taken from, and what waits for it to have landed.
    @State private var takenFrom: [Setting] = []
    @State private var landing: Task<Void, Never>?
    @State private var heights = Heights()

    /// How tall each row stands now, and how far down the page the heading reaches while it stays in sight; an object, so that
    /// nothing is drawn again for it.
    private final class Heights {
        var of: [Setting: CGFloat] = [:]
        var heading = FavoriteDrag.heading
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            Rows {
                ForEach(Array(shown.enumerated()), id: \.element) { i, setting in cell(i, setting) }
                if !editing { addRow }
            }
            Color.clear.frame(height: 12).id(Self.foot)
        }
        .coordinateSpace(.named(Self.space))
        .animation(motion, value: Look(shown: shown, editing: editing))
        .onChange(of: editing) {
            // Done tapped as a row lands: it is in its new place.
            landed()
            letGo()
        }
        .onChange(of: shown) { _, now in if drag != nil, !lands, now != takenFrom { letGo() } }
        #if DEBUG
        .onChange(of: held) { _, held in hold(held) }
        #endif
    }

    // MARK: The heading

    private var heading: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(SettingsFavorites.Copy.title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.muted)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !shown.isEmpty {
                // A 44 pt tall tap area without moving the words, as the pane's Done; none of it over the first row.
                Button { editing.toggle() } label: {
                    Text(editing ? SettingsFavorites.Copy.done : SettingsFavorites.Copy.edit)
                        .font(.subheadline.weight(editing ? .semibold : .medium))
                        .foregroundStyle(Palette.accent)
                        .padding(Self.reach)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(Self.unreach)
                .disabled(adding)
                .opacity(adding ? 0.35 : 1)
                .accessibilityLabel(editing ? SettingsFavorites.Copy.doneSpoken : SettingsFavorites.Copy.editSpoken)
                .accessibilityInputLabels([editing ? SettingsFavorites.Copy.done : SettingsFavorites.Copy.edit])
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.heading = Self.under + $0 }
        // The rows pass under it while it stands at the page's top.
        .background { Palette.bar.padding(.top, -Self.under).opacity(editing ? 1 : 0) }
        .visualEffect { [editing] heading, place in heading.offset(y: editing ? Self.stuck(place) : 0) }
        .zIndex(2)
    }

    private static let reach = EdgeInsets(top: 20, leading: 24, bottom: 6, trailing: 14)
    private static let unreach = EdgeInsets(top: -20, leading: -24, bottom: -6, trailing: -14)

    /// The page's top edge fades over this much, so the heading stops under it.
    private nonisolated static let under: CGFloat = 12

    /// While Edit is on the heading stays in sight for as long as any of the list is.
    private nonisolated static func stuck(_ place: GeometryProxy) -> CGFloat {
        let past = under - place.frame(in: .scrollView).minY
        guard past > 0 else { return 0 }
        let below = place.bounds(of: .named(space)).map { $0.maxY - place.size.height } ?? past
        return min(past, max(0, below))
    }

    // MARK: The rows

    private func cell(_ i: Int, _ setting: Setting) -> some View {
        let mine = taken == setting
        let offset = drag.map { mine ? (lands ? $0.landing : $0.offset) : $0.aside(i) } ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            if editing {
                editRow(i, setting).transition(.opacity.lettingGo)
            } else {
                row(setting).transition(.opacity.lettingGo)
            }
        }
        .overlay(alignment: .top) { if i > 0 { RowDivider().opacity(drag?.line(over: i) ?? true ? 1 : 0) } }
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(hex: 0x31353D))
                .shadow(color: .black.opacity(0.5), radius: 13, y: 10)
                .opacity(mine && !lands ? 1 : 0)
        }
        .offset(y: offset)
        // Under a finger the row is where the finger is; the others make room, and it lands, in a moment.
        .animation(mine && !lands ? nil : motion.map { _ in .easeOut(duration: Self.lands) }, value: offset)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.of[setting] = $0 }
        .id(SettingsPlace.Mark.favorite(setting))
        .modifier(SettingsMark(.favorite(setting)))
        .transition(.opacity.lettingGo)
        .zIndex(mine ? 1 : 0)
    }

    private var addRow: some View {
        Button(action: add) {
            Label(SettingsFavorites.Copy.add, systemImage: "plus")
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(SettingsFavorites.Copy.addHint)
        .rowFrame()
        .background {
            UnevenRoundedRectangle(topLeadingRadius: shown.isEmpty ? 12 : 0, bottomLeadingRadius: 12, bottomTrailingRadius: 12,
                                   topTrailingRadius: shown.isEmpty ? 12 : 0, style: .continuous)
                .fill(Palette.controlOpen)
                .opacity(adding ? 1 : 0)
                .animation(motion, value: adding)
        }
        .overlay(alignment: .top) { if !shown.isEmpty { RowDivider() } }
        .transition(.opacity.lettingGo)
    }

    // MARK: Edit

    private func editRow(_ i: Int, _ setting: Setting) -> some View {
        let name = title(setting), asks = asked == setting
        return HStack(spacing: 0) {
            Button { asked = asks ? nil : setting } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 22))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.white, Color.red)
                    .frame(width: 50, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 8) {
                Text(name).foregroundStyle(Palette.text).lineLimit(1)
                if setting.beta { BetaTag() }
            }
            .padding(.vertical, 6)
            .padding(.trailing, asks ? 60 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { asked = nil }
            FavoriteGrip(setting: setting, taken: { take(setting) }, moved: { if taken == setting, !lands { drag?.by = $0 } },
                         goes: { drag?.way($0, at: $1, taken: $2, grab: $3, room: $4, top: heights.heading) ?? 0 },
                         dropped: { if taken == setting { drop($0) } })
                .frame(width: 54, height: 44)
                .overlay {
                    Image(systemName: "line.3.horizontal").foregroundStyle(Palette.muted).allowsHitTesting(false)
                }
                .opacity(asks ? 0 : 1)
                .allowsHitTesting(!asks)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .overlay(alignment: .trailing) {
            if asks {
                Button { asked = nil; delete(setting) } label: {
                    Text(SettingsFavorites.Copy.delete)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 17)
                        .frame(maxHeight: .infinity)
                        .background(Capsule().fill(Color.red))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, 4)
                .padding(.trailing, 6)
                .transition(.opacity.combined(with: .move(edge: .trailing)).lettingGo)
            }
        }
        .animation(motion, value: asks)
        // One element, with what a list being edited offers: delete it, and a place up or down.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(setting.beta ? name + ", beta" : name)
        .accessibilityActions {
            Button(SettingsFavorites.Copy.delete) { delete(setting) }
            if i > 0 { Button(SettingsFavorites.Copy.up) { step(i, -1) } }
            if i < shown.count - 1 { Button(SettingsFavorites.Copy.down) { step(i, 1) } }
        }
    }

    /// VoiceOver's Move Up and Move Down, and where that put it.
    private func step(_ i: Int, _ by: Int) {
        guard shown.indices.contains(i), shown.indices.contains(i + by) else { return }
        order(SettingsFavorites.moved(shown, from: i, to: i + by))
        AccessibilityNotification.Announcement(SettingsFavorites.Copy.place(title(shown[i]), i + by + 1, of: shown.count)).post()
    }

    /// How long a row takes to make room, and to land.
    private static let lands = 0.2

    /// The handle has the finger. A row still landing is in its place at once, so one moved a place at a time, quickly, is taken
    /// each time; while a finger carries one, a second takes none.
    private func take(_ setting: Setting) {
        guard drag == nil || lands else { return }
        let shown = landed()
        guard let i = shown.firstIndex(of: setting) else { return }
        asked = nil
        taken = setting
        takenFrom = shown
        drag = FavoriteDrag(from: i, heights: shown.map { heights.of[$0] ?? 44 })
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Let go (`kept`), or the touch taken away: the row goes to the place it is over, or back, and once there the list has the new
    /// order, in which nothing stands anywhere else than it was drawn.
    private func drop(_ kept: Bool) {
        guard var last = drag, !lands else { return }
        if !kept { last.by = 0 }
        drag = last
        lands = true
        landing = Task { @MainActor in
            if motion != nil { try? await Task.sleep(for: .seconds(Self.lands)) }
            guard !Task.isCancelled else { return }
            landed()
        }
    }

    /// The row that lands, if one does, is in its place in the list; the list as it is then.
    @discardableResult private func landed() -> [Setting] {
        guard lands, let last = drag else { return shown }
        let list = SettingsFavorites.moved(takenFrom, from: last.from, to: last.to)
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            if list != takenFrom { order(list) }
            letGo()
        }
        return list
    }

    private func letGo() {
        landing?.cancel()
        landing = nil
        asked = nil
        taken = nil
        drag = nil
        lands = false
    }

    #if DEBUG
    private func hold(_ held: Held?) {
        switch held {
        case .asked(let setting): asked = setting
        case .carried(let setting, let by):
            take(setting)
            drag?.by = by
        case nil: letGo()
        }
    }
    #endif
}

/// A row's handle: the drag begins as the finger lands, so the page under it never scrolls with that finger, and goes on while the
/// finger rests near the page's top or foot, which then scrolls along (FavoriteDrag's sums). `moved` says how far the finger has gone
/// among the rows from where it took one, down positive, whatever the page has scrolled in the meantime.
struct FavoriteGrip: UIViewRepresentable {
    /// Whose row it is, for the harness.
    let setting: SettingsMenus.Setting
    let taken: () -> Void
    let moved: (CGFloat) -> Void
    /// How far the page goes along (FavoriteDrag.way).
    let goes: (_ seconds: CGFloat, _ at: CGFloat, _ taken: CGFloat, _ grab: CGFloat, _ room: CGFloat) -> CGFloat
    /// True, the finger lifted; false, the touch was taken away.
    let dropped: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        let press = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pressed(_:)))
        press.minimumPressDuration = 0
        press.allowableMovement = .greatestFiniteMagnitude
        press.delegate = context.coordinator
        view.addGestureRecognizer(press)
        #if DEBUG
        context.coordinator.view = view
        Coordinator.all.add(context.coordinator)
        #endif
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.parent = self }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) { coordinator.stop() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: FavoriteGrip
        private weak var page: UIScrollView?
        /// The finger, in the window; where among the rows it took one, how high in the page's room and how far below the row's middle.
        private var finger = CGPoint.zero
        private var start: CGFloat = 0
        private var taken: CGFloat = 0
        private var grab: CGFloat = 0
        private var link: CADisplayLink?

        init(_ parent: FavoriteGrip) { self.parent = parent }

        /// The page's own scroll waits to see whether the handle has the finger, which it has at once.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView
        }

        @objc func pressed(_ press: UILongPressGestureRecognizer) {
            guard let view = press.view else { return }
            touched(press.state, at: press.location(in: nil), on: view)
        }

        /// The finger at `at` in the window.
        private func touched(_ state: UIGestureRecognizer.State, at: CGPoint, on view: UIView) {
            finger = at
            switch state {
            case .began:
                var up = view.superview
                while let view = up, !(view is UIScrollView) { up = view.superview }
                page = up as? UIScrollView
                // The page's own scroll has had this finger, by UIKit's own way of ending one: off and on.
                page?.panGestureRecognizer.isEnabled = false
                page?.panGestureRecognizer.isEnabled = true
                start = among
                taken = high
                grab = view.convert(at, from: nil).y - view.bounds.midY
                parent.taken()
            case .changed:
                follow()
                near()
            case .ended:
                stop()
                parent.dropped(true)
            case .cancelled, .failed:
                stop()
                parent.dropped(false)
            default:
                break
            }
        }

        /// Where the finger is among the rows, in the page's own space: that goes along with what the page scrolls.
        private var among: CGFloat { page?.convert(finger, from: nil).y ?? finger.y }
        /// And in the part of the page in sight, from its top.
        private var high: CGFloat { among - (page?.bounds.minY ?? 0) }

        private func follow() {
            Moves.moved()
            parent.moved(among - start)
        }

        /// How far the page goes along in this many seconds: only near an end of it, and only for a row that has places left there.
        private func way(_ seconds: CGFloat) -> CGFloat {
            guard let page, page.window != nil else { return 0 }
            return parent.goes(seconds, high, taken, grab, page.bounds.height)
        }

        /// A display link only while the page has somewhere to go: a finger that rests in the middle costs nothing.
        private func near() {
            guard way(1) != 0 else { stop(); return }
            guard link == nil else { return }
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFrameRateRange = ScreenPace.full
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc private func tick(_ link: CADisplayLink) {
            guard let page else { stop(); return }
            let top = -page.adjustedContentInset.top
            let foot = max(top, page.contentSize.height + page.adjustedContentInset.bottom - page.bounds.height)
            let next = min(max(page.contentOffset.y + way(CGFloat(link.targetTimestamp - link.timestamp)), top), foot)
            guard next != page.contentOffset.y else { stop(); return }
            page.contentOffset.y = next
            follow()
        }

        func stop() {
            link?.invalidate()
            link = nil
        }

        #if DEBUG
        /// `-SillSettingsGo`'s `finger` and `up` (SettingsHarness): this handle's own code under a finger that nobody has, put on it,
        /// moved 3 pt a refresh by each of `ways` and left to rest half a second after each; and what it did, on the console.
        static let all = NSHashTable<Coordinator>.weakObjects()
        weak var view: UIView?

        static func finger(on setting: SettingsMenus.Setting, _ ways: [CGFloat]) async {
            guard let one = all.allObjects.first(where: { $0.parent.setting == setting && $0.view?.window != nil }), let view = one.view else {
                print("finger: no handle of \(setting)")
                return
            }
            func middle(_ down: CGFloat = 0) -> CGPoint { view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY + down), to: nil) }
            var at = middle()
            // Down the pane, which an iPad's sideways photo has a quarter turn round.
            let down = CGPoint(x: middle(1).x - at.x, y: middle(1).y - at.y)
            one.touched(.began, at: at, on: view)
            func say() {
                let row = middle(), its = row.x * down.x + row.y * down.y, own = at.x * down.x + at.y * down.y
                print(String(format: "finger: %@: finger %.1f, its row %.1f, %.1f apart; its place %@", setting.rawValue, own, its, its - own,
                             one.page.map { String(format: "%.1f with the page at %.1f", $0.convert(at, from: nil).y - one.start, $0.contentOffset.y) } ?? "on a page that stands"))
            }
            for way in ways {
                let steps = max(1, Int(abs(way) / 3))
                for _ in 0..<steps {
                    at.x += down.x * way / CGFloat(steps)
                    at.y += down.y * way / CGFloat(steps)
                    one.touched(.changed, at: at, on: view)
                    try? await Task.sleep(for: .milliseconds(16))
                }
                say()
                try? await Task.sleep(for: .milliseconds(500))
                say()
            }
        }

        static func up() {
            for one in all.allObjects where one.view?.window != nil {
                if let view = one.view { one.touched(.ended, at: one.finger, on: view) }
            }
        }
        #endif
    }
}

// MARK: - The menu they are added from

/// "Add Favorites": every setting there is here under its menu's name, with what it is set to now, and a search field that has the
/// keyboard as it opens (Noah, 2026-12-25: "Yes, since the menu is used to search."). Typing narrows it (SettingsSearch), and each
/// line then says its menu. A tap puts a setting in Favorites with a checkmark, a second takes it out, and the menu stays open for
/// more until Done, or until it is pulled down by its title.
struct FavoritePicker: View {
    typealias Setting = SettingsMenus.Setting

    /// Where it stands, from the pane's leading edge and top: floating over the right page of two, or up from the foot of the
    /// screen over one list, its rows in the pane's own column.
    struct Place: Equatable {
        let floats: Bool
        let frame: CGRect
        /// Its rows' inset at each side, and the room under the last one.
        let leading: CGFloat
        let trailing: CGFloat
        let foot: CGFloat

        init(_ l: SettingsPane.Layout, topInset: CGFloat) {
            floats = l.arrangement == .twoColumns
            if floats {
                let page = l.page(l.deviceScroll)
                frame = CGRect(x: page.minX - l.span.x, y: 0, width: page.width, height: l.size.height).insetBy(dx: 8, dy: 8)
                leading = 14
                trailing = 14
                foot = 14
            } else {
                // As far under the screen's top as iOS's own sheets where the status bar has room of its own.
                let top = max(10, 42 - topInset)
                frame = CGRect(x: 0, y: top, width: l.span.width, height: max(0, l.size.height - top))
                leading = l.mac.minX - l.span.x
                trailing = l.span.width - leading - l.mac.width
                foot = max(l.bottom, 14)
            }
        }
    }

    let place: Place
    let entries: [SettingsSearch.Entry]
    let mac: String
    let chosen: SettingsFavorites
    /// The keyboard's top edge in the window, while there is one.
    let keyboardTop: CGFloat?
    /// DEBUG (SettingsHarness): what is typed, for a photo.
    let typedByHarness: String?
    let largestRows: DynamicTypeSize
    let largestPinned: DynamicTypeSize
    let state: (Setting) -> String
    let toggle: (Setting) -> Void
    let close: () -> Void

    @State private var typed = ""
    @State private var pull: CGFloat = 0
    @State private var kept = Kept()
    @FocusState private var focused: Bool

    /// The settings' words, split once and not at every letter typed.
    private final class Kept {
        private var search: SettingsSearch?
        private var mac = ""
        func search(_ entries: [SettingsSearch.Entry], mac: String) -> SettingsSearch {
            if let search, search.entries == entries, self.mac == mac { return search }
            let new = SettingsSearch(entries, mac: mac)
            (search, self.mac) = (new, mac)
            return new
        }
    }

    private static let ground = Color(hex: 0x1C1F24), card = Color(hex: 0x2A2D34)
    private var shape: UnevenRoundedRectangle {
        place.floats ? UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 28, bottomTrailingRadius: 28, topTrailingRadius: 28, style: .continuous)
            : UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 34, style: .continuous)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            SettingsSearchField(typed: $typed, focused: $focused, ground: Self.card)
                .padding(.leading, place.leading)
                .padding(.trailing, place.trailing)
                .dynamicTypeSize(...largestPinned)
            list.modifier(ClearOfKeyboard(top: keyboardTop))
        }
        .frame(width: place.frame.width, height: place.frame.height, alignment: .top)
        .background(shape.fill(Self.ground))
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5).allowsHitTesting(false) }
        .modifier(MovedWhole(x: 0, y: pull).ignoredByLayout())
        .padding(.leading, place.frame.minX)
        .padding(.top, place.frame.minY)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(SettingsFavorites.Copy.adding)
        .accessibilityAddTraits(place.floats ? [] : .isModal)
        .accessibilityAction(.escape, close)
        // The next turn of the run loop: set as it is put in, the focus can be dropped (the Apps list's search field has the same).
        .onAppear { DispatchQueue.main.async { focused = true } }
        #if DEBUG
        .onChange(of: typedByHarness, initial: true) { _, words in if let words { typed = words } }
        #endif
    }

    // MARK: Its title

    private var header: some View {
        ZStack {
            Text(SettingsFavorites.Copy.adding)
                .font(.headline)
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 76)
                .accessibilityAddTraits(.isHeader)
            Button(action: close) {
                Text(SettingsFavorites.Copy.done)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, max(6, place.trailing - 12))
        }
        .frame(maxWidth: .infinity, minHeight: place.floats ? 56 : 60)
        .overlay(alignment: .top) {
            if !place.floats { Capsule().fill(Color(hex: 0x5C6067)).frame(width: 36, height: 5).padding(.top, 6).accessibilityHidden(true) }
        }
        .contentShape(Rectangle())
        .gesture(pulling)
        .dynamicTypeSize(...largestPinned)
    }

    /// Pulled down by its title it goes with the finger, and closes if let go far enough or fast enough.
    private var pulling: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged {
                Moves.moved()
                pull = SettingsFavorites.pull($0.translation.height)
            }
            .onEnded {
                if SettingsFavorites.pulledAway(by: $0.translation.height, speed: $0.velocity.height) {
                    close()
                } else {
                    withAnimation(.settingsMove) { pull = 0 }
                }
            }
    }

    // MARK: The settings

    private var list: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if SettingsSearch.words(typed).isEmpty { every } else { found }
                }
                .padding(.top, 12)
                .id(Self.top)
            }
            .scrollIndicatorsFlash(onAppear: true)
            // The keyboard is for the field: scrolling puts it away.
            .scrollDismissesKeyboard(.immediately)
            .contentMargins([.leading, .bottom, .trailing], EdgeInsets(top: 0, leading: place.leading, bottom: place.foot, trailing: place.trailing), for: .scrollContent)
            .onChange(of: typed) { reader.scrollTo(Self.top, anchor: .top) }
        }
        .dynamicTypeSize(...largestRows)
    }
    private static let top = "Sill.settings.favorites.pick"

    private var able: [SettingsSearch.Entry] { entries.filter(\.setting.canBeFavorite) }

    @ViewBuilder private var every: some View {
        ForEach(SettingsMenus.Page.allCases, id: \.self) { menu in
            let its = able.filter { $0.setting.menu == menu }
            if !its.isEmpty {
                Text(menu.title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .accessibilityAddTraits(.isHeader)
                card { ForEach(its, id: \.setting) { line($0, last: $0 == its.last) } }
                    .padding(.bottom, 12)
            }
        }
    }

    @ViewBuilder private var found: some View {
        let all = kept.search(entries, mac: mac).hits(typed), hits = all.filter(\.setting.canBeFavorite)
        // One of the first page's own, by its name: always there, so never added.
        let always = all.first { !$0.setting.canBeFavorite && $0.place == .title }.map { SettingsFavorites.Copy.always($0.entry.title) }
        if hits.isEmpty {
            card { words(always ?? SettingsFavorites.Copy.none(typed)).font(.subheadline).padding(14) }
        } else {
            card { ForEach(hits, id: \.setting) { line($0.entry, hit: $0, last: $0 == hits.last) } }
            if let always { words(always).font(.footnote).padding(.horizontal, 14).padding(.vertical, 6) }
        }
    }

    private func words(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Self.card))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// A setting: its name; under it what it is set to now, after its menu's name while something is typed; and the sentence that
    /// matched, where only that did.
    private func line(_ entry: SettingsSearch.Entry, hit: SettingsSearch.Hit? = nil, last: Bool) -> some View {
        let setting = entry.setting, on = chosen.contains(setting)
        // Connection Test's is a sentence: beside its menu's name there is no room for it.
        let now = hit != nil && setting == .connectionTest ? "" : state(setting)
        let under = ([hit == nil ? nil : setting.menu?.title, now.isEmpty ? nil : now] as [String?]).compactMap { $0 }.joined(separator: " · ")
        return Button { toggle(setting) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        MarkedText(text: entry.title, typed: hit == nil ? "" : typed, mac: mac).foregroundStyle(Palette.text)
                        if setting.beta { BetaTag() }
                    }
                    if !under.isEmpty {
                        Text(under).font(.footnote).foregroundStyle(Palette.muted)
                    }
                    if let line = hit?.line {
                        MarkedText(text: SettingsSearch.excerpt(line, typed, mac: mac), typed: typed, mac: mac, once: true)
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .opacity(on ? 1 : 0)
                    .scaleEffect(on ? 1 : 0.6)
                    .animation(.easeOut(duration: 0.2), value: on)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PickStyle())
        .hoverEffect(.highlight)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? SettingsFavorites.Copy.pickedHint : SettingsFavorites.Copy.pickHint)
        .overlay(alignment: .bottom) { if !last { RowDivider() } }
    }

    private struct PickStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.background(configuration.isPressed ? Color(hex: 0x353942) : .clear)
        }
    }
}

// MARK: - What both searches have

/// A search field as the Apps list has it, with the clear button of iOS's own.
struct SettingsSearchField: View {
    @Binding var typed: String
    let focused: FocusState<Bool>.Binding
    var ground = Palette.control

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            TextField("", text: $typed, prompt: Text(SettingsFavorites.Copy.search).foregroundColor(Palette.muted))
                .font(.subheadline)
                .foregroundStyle(Palette.text)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused(focused)
                .accessibilityLabel(SettingsFavorites.Copy.search)
            if !typed.isEmpty {
                Button {
                    typed = ""
                    focused.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -14)
                .accessibilityLabel(SettingsFavorites.Copy.clear)
            }
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(ground))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.accent.opacity(0.55), lineWidth: 1.5)
                .opacity(focused.wrappedValue ? 1 : 0)
                .allowsHitTesting(false)
        }
        // The whole box gives the field the keyboard, as the Apps list's.
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { focused.wrappedValue = true }
    }
}

/// Words with what was typed marked in them (SettingsSearch.marks).
struct MarkedText: View {
    let text: String
    let typed: String
    let mac: String
    /// The first alone, in a line that may be cut: its "…" is drawn as what it stands for, and was marked with a word out of sight.
    var once = false

    var body: some View { Text(marked) }

    private var marked: AttributedString {
        var out = AttributedString(text)
        for range in SettingsSearch.marks(text, typed, mac: mac).prefix(once ? 1 : .max) {
            if let from = AttributedString.Index(range.lowerBound, within: out), let to = AttributedString.Index(range.upperBound, within: out) {
                out[from..<to].backgroundColor = Palette.accent.opacity(0.26)
            }
        }
        return out
    }
}

// MARK: - The keyboard

/// Where the keyboard is. The pane is laid out as though there were none (StreamScreen ignores the room it takes), so what must
/// stay above it asks here.
enum KeyboardEdge {
    /// Its top edge in the window it is over, from its frame's coming change; nil, none on the screen, or one that floats
    /// (SettingsFavorites.keyboardTop).
    @MainActor static func top(_ note: Notification) -> CGFloat? {
        guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let window = UIApplication.shared.connectedScenes.flatMap({ ($0 as? UIWindowScene)?.windows ?? [] }).first(where: \.isKeyWindow) else { return nil }
        let here = window.convert(frame, from: window.screen.coordinateSpace)
        return SettingsFavorites.keyboardTop(here, in: window.bounds)
    }
}

/// This view ends where the keyboard begins (`top`, in the window; nil, none), whatever room it was given.
struct ClearOfKeyboard: ViewModifier {
    let top: CGFloat?
    @State private var foot: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.bottom, top.map { max(0, foot - $0) } ?? 0)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { foot = $0 }
    }
}

/// How tall the first page's rows are; an object, so that only what asks is drawn again.
final class RowsRoom: ObservableObject {
    @Published var height: CGFloat = .infinity
}

/// The rows' scroll view no taller than its rows, so what is under it stands right under them.
struct HugsRows: ViewModifier {
    let on: Bool
    @ObservedObject var room: RowsRoom

    func body(content: Content) -> some View {
        content
            .frame(maxHeight: on ? room.height : nil)
            .layoutPriority(on ? 1 : 0)
    }
}
