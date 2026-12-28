import StreamProtocol
import SwiftUI
import UniformTypeIdentifiers

/// Key Row, over Settings' Bar and Keys (Noah, 2026-12-27, of the mockup this is drawn from: "Your mock-up for the key
/// row you can touch is really good"): where a row starts (the presets), the pinned keys and each page as they will be, on the
/// row's own black and at its own size where this screen is wide enough, and More Keys. Held and dragged, a key goes where the
/// line stands, by iOS's own drag, which scrolls at the edges; tapped, it says what else it can be. Everything dragging does is in
/// that list too, and among VoiceOver's actions on the key. Every change is the row's at once, and Undo takes it back.
///
/// Across the iPhone Duo's fold the two halves of it keep off the crease: the row on one side, More Keys on the other.
struct KeyRowEditor: View {
    @ObservedObject var client: StreamClient
    /// What this Mac does itself now: its keys come and go here as in the row.
    @ObservedObject var mac: MacKeyLink
    /// The stream screen's fold, as Settings has it (SettingsPane).
    let fold: FoldInfo
    let bottomInset: CGFloat
    /// What lies beside the stream screen in this view's width (the camera's column on the Duo's cover): the words keep off it,
    /// and the card of keys, on its own black, runs through, as the row does.
    let lead: CGFloat, trail: CGFloat
    let back: () -> Void
    let close: () -> Void

    @ObservedObject private var store = KeyRowStore.shared
    @Environment(\.duoEnvironment) private var duo
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @AppStorage(PhoneKeyRow.arrowKeysKey) private var arrowKeys = PhoneKeyRow.arrowKeysDefault
    @AppStorage(PhoneKeyRow.functionKeysKey) private var functionKeys = PhoneKeyRow.functionKeysDefault
    @AppStorage(SoundKey.switchKey) private var soundKey = SoundKey.defaultOn

    /// The Duo's screen whose row it shows; nil: the one it is on.
    @State private var picked: KeyRowLayout.Slot?
    @State private var group: KeyRowKey.Group?
    /// The key whose choices are open, and the one being set up.
    @State private var chosen: Int?
    @State private var settingUp: SetUp?
    @State private var toast: String?
    @State private var toastEnd: Task<Void, Never>?
    @State private var fullEnd: Task<Void, Never>?
    /// Pinned said it is full, for a moment.
    @State private var full = false
    @State private var caret: Caret?
    @State private var drag = Drag()
    @AccessibilityFocusState private var titleFocus: Bool
    /// The hint (KeyRowHint): whether this person has tapped a key once, and where it is now.
    @AppStorage(KeyRowHint.tappedKey) private var tapped = false
    @State private var hint = KeyRowHint.Step.rest

    /// `new`: where a key goes that is not in the row yet, once it is set up; taken back, nothing is added.
    struct SetUp: Identifiable { let id: Int; let key: KeyRowKey; let own: KeyRowLayout.Own?; var new: (to: KeyRowLayout.Source, at: Int)? }
    struct Caret: Equatable { let zone: Int; let at: CGRect }

    /// What is held, and where the keys of each zone are: the drop's to read, drawn from nowhere.
    final class Drag {
        var from: (source: KeyRowLayout.Source, index: Int, id: Int)?
        var new: String?
        /// Zone 0 is Pinned; page n is zone n.
        var frames: [Int: [Int: CGRect]] = [:]
        func end() { from = nil; new = nil }
    }

    // MARK: Whose row

    private var isDuo: Bool { duo.hinge != .unknown }
    private var current: KeyRowLayout.Slot {
        guard DuoLayout.phoneArrangement else { return .halves }
        guard isDuo else { return .phone }
        return duo.hinge == .closed ? .phone : .halves
    }
    private var slot: KeyRowLayout.Slot { isDuo ? picked ?? current : current }
    private var screen: KeyRowCopy.Screen {
        isDuo ? (slot == .phone ? .outer : .inner) : slot == .phone ? .iPhone : .iPad
    }
    private func rowWidth(_ slot: KeyRowLayout.Slot) -> Double {
        if isDuo { return KeyRowLayout.rowWidth(screen: KeyRowLayout.duoScreen(slot)) }
        let bounds = UIScreen.main.bounds
        return KeyRowLayout.rowWidth(screen: min(bounds.width, bounds.height))
    }
    private func here(_ slot: KeyRowLayout.Slot) -> KeyRowKey.Here {
        KeyRowKey.Here(toggles: Set(ShareKeys(client) { _ in }.shown), halves: slot == .halves, macDoes: KeyRowMac.does(mac.offered))
    }
    private func made(_ preset: KeyRowPreset, _ slot: KeyRowLayout.Slot) -> KeyRowLayout {
        preset.layout(across: KeyRowLayout.across(rowWidth(slot)), here: here(slot),
                      switches: .init(arrowKeys: arrowKeys, functionKeys: functionKeys, soundKey: soundKey))
    }
    /// The row being changed: this person's, or Sill's Own as it starts.
    private var layout: KeyRowLayout { store.layouts[slot] ?? made(KeyRowPreset.all[0], slot) }
    private var limit: Int { KeyRowLayout.pinLimit(across: KeyRowLayout.across(rowWidth(slot))) }

    private func change(_ new: KeyRowLayout?) {
        guard let new else { return refuse() }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { store.set(new, for: slot) }
    }

    // MARK: The page

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(maxWidth: flat ? pageWidth + lead + trail : .infinity)
                .frame(maxWidth: .infinity)
            GeometryReader { geo in parts(geo.size, headerHeight: geo.frame(in: .named(Self.space)).minY) }
        }
        .coordinateSpace(name: Self.space)
        .background(Palette.bar.ignoresSafeArea())
        .overlay(alignment: .bottom) { toastView }
        .accessibilityElement(children: .contain)
        .sheet(item: $settingUp) { one in
            KeyRowSetUp(key: one.key, own: one.own, mac: mac, apps: client.apps) { own in
                guard let new = one.new else { return store.set(layout.settingUp(one.id, own), for: slot) }
                put(one.key, own, new.to, new.at, layout)
            }
        }
        .onAppear { titleFocus = true }
        // Started again at each opening, over as the editor closes or a key is tapped.
        .task(id: tapped) { await showHint() }
        #if DEBUG
        .onAppear(perform: harness)
        #endif
    }

    private static let space = "keyRowEditor"
    /// Nothing folded across it: one page, no wider than the card of keys or Settings' column, in the middle of a wider screen
    /// (an iPad on its side), and everything on it from one leading edge.
    private var flat: Bool { fold.horizontalBand == nil && fold.verticalBand == nil }
    private var pageWidth: CGFloat { max(rowWidth(slot) + 28, SettingsPane.maxColumn + 2 * SettingsPane.margin) }

    private func showHint() async {
        hint = .rest
        guard !tapped else { return }
        #if DEBUG
        // `-SillKeyRowHint <step>`: it stands at that one (KeyRowHint.once), for a photo.
        if let at = UserDefaults.standard.string(forKey: "SillKeyRowHint").flatMap(Int.init), KeyRowHint.once.indices.contains(at) { hint = KeyRowHint.once[at].step; return }
        #endif
        if UIAccessibility.isVoiceOverRunning {
            try? await Task.sleep(for: .seconds(1.5))       // after the title it lands on
            if !Task.isCancelled { AccessibilityNotification.Announcement(KeyRowCopy.hint).post() }
            return
        }
        guard KeyRowHint.way(tapped: tapped, reduceMotion: reduceMotion) == .moves else { return }
        for (step, seconds) in KeyRowHint.steps {
            withAnimation(.snappy(duration: 0.3)) { hint = step }
            try? await Task.sleep(for: .seconds(seconds))
            if Task.isCancelled { return }
        }
    }

    /// A key's choices, opened by a person: the hint has said its piece.
    private func choose(_ id: Int) {
        chosen = id
        tapped = true
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: SettingsPane.titleGap) {
            HStack(alignment: .firstTextBaseline) {
                Button(action: back) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.body.weight(.semibold))
                        Text(KeyRowCopy.back)
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .accessibilityHint(KeyRowCopy.backHint)
                .keyboardShortcut("[", modifiers: .command)
                Spacer(minLength: 8)
                Button(action: close) { Text("Done").fontWeight(.semibold).padding(.vertical, 11).contentShape(Rectangle()) }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.accent)
            .padding(.vertical, -11)
            Text(KeyRowCopy.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocus)
        }
        .padding(.horizontal, SettingsPane.margin + SettingsPane.Layout.headerInset)
        .padding(.leading, lead)
        .padding(.trailing, trail)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// Between the fold and what is over and under it.
    private static let foldGap: CGFloat = 12

    /// One scroll view, or one each side of the Duo's fold.
    @ViewBuilder private func parts(_ size: CGSize, headerHeight: CGFloat) -> some View {
        if let band = fold.horizontalBand {
            VStack(spacing: band.height + 2 * Self.foldGap) {
                scroll(size.width) { rowPart(size.width) }.frame(height: max(0, band.minY - headerHeight - Self.foldGap))
                scroll(size.width) { morePart }
            }
        } else if let band = fold.verticalBand {
            HStack(spacing: band.width) {
                // The fold is told in the stream screen's space, from the left.
                let first = direction == .rightToLeft ? size.width - (band.maxX + trail) : band.minX + lead
                scroll(first) { rowPart(first) }.frame(width: first)
                scroll(size.width - first - band.width) { morePart }
            }
        } else {
            let page = min(size.width, pageWidth + lead + trail)
            scroll(size.width) {
                VStack(alignment: .leading, spacing: 0) {
                    rowPart(page)
                    morePart
                }
                .frame(width: page)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func scroll<Content: View>(_ width: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content() }
                .frame(width: width)
                .padding(.bottom, bottomInset + 24)
        }
        // The pane's own fade alone, as everywhere in Settings: iOS's blurred the whole row on an iPad on its side.
        .modifier(SystemEdgeEffect(hidden: .all))
        .modifier(ScrollEdgeFade())
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        #if DEBUG
        // `-SillKeyRowEditor …,more`: at its end, More Keys on a small screen.
        .defaultScrollAnchor((UserDefaults.standard.string(forKey: "SillKeyRowEditor") ?? "").hasSuffix(",more") ? .bottom : nil)
        #endif
    }

    /// Words and controls keep to Settings' column; the card of keys takes the page.
    private func column<Content: View>(_ most: CGFloat = SettingsPane.maxColumn, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: most, alignment: .leading)
            .padding(.horizontal, SettingsPane.margin)
            .padding(.leading, lead)
            .padding(.trailing, trail)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Palette.text)
            .padding(.top, 22)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The row

    @ViewBuilder private func rowPart(_ width: CGFloat) -> some View {
        let layout = layout, rowWidth = rowWidth(slot), here = here(slot)
        column {
            Text(KeyRowCopy.fits(KeyRowLayout.across(rowWidth), limit: limit)).foregroundStyle(Palette.text).padding(.top, 12)
            if isDuo {
                box {
                    line(KeyRowCopy.duoScreen) {
                        Picker(KeyRowCopy.duoScreen, selection: Binding(get: { slot }, set: { picked = $0; chosen = nil })) {
                            Text(KeyRowCopy.outer).tag(KeyRowLayout.Slot.phone)
                            Text(KeyRowCopy.inner).tag(KeyRowLayout.Slot.halves)
                        }
                    }
                }
                .padding(.top, 12)
                note(KeyRowCopy.duoNote(inner: slot == .halves)).padding(.horizontal, 14).padding(.top, 6)
            }
            heading(KeyRowCopy.startFrom)
        }
        presets(layout)
        column {
            note(presetNote(layout)).padding(.top, 8)
            heading(KeyRowCopy.yourKeys)
            note(KeyRowCopy.yourKeysNote).padding(.bottom, 12)
            if KeyRowHint.way(tapped: tapped, reduceMotion: reduceMotion) == .words {
                Text(KeyRowCopy.hint).font(.footnote).foregroundStyle(Palette.accent).fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
            }
        }
        card(layout, rowWidth: rowWidth, width: width, here: here)
            .zIndex(1)      // the hint's options hang over what is under the card
        column {
            // Of a row of one's own alone: in Sill's Own they have always come and gone by themselves.
            let gone = store.layouts[slot] == nil ? [] : layout.all.filter(here.hides).compactMap { KeyRowKeys.byID[$0.key] }
            let off = KeyRowMac.shortcutsAreOff(mac.offered), others = off ? gone.filter { KeyRowMac.key($0) != .shortcut } : gone
            if !others.isEmpty { note(KeyRowCopy.hidden(others.map(\.name))).padding(.top, 10) }
            if others.count < gone.count { note(KeyRowCopy.shortcutsOff).padding(.top, 10) }
            let blank = layout.all.filter { entry in KeyRowKeys.byID[entry.key].map { !here.hides(entry) && $0.waitsForSetUp(entry.own) } ?? false }
            if !blank.isEmpty { note(KeyRowCopy.setUpFirst(blank.map { title($0) })).padding(.top, 10) }
            HStack(spacing: 10) {
                chip(KeyRowCopy.undo, on: false) { withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { store.undo() } }
                    .disabled(store.past.isEmpty)
                    .opacity(store.past.isEmpty ? TextScaleControl.unavailableOpacity : 1)
                    .keyboardShortcut("z", modifiers: .command)
                chip(KeyRowCopy.newPage, on: false) { newPage(layout, here) }
            }
            .padding(.vertical, 14)
            box {
                line(KeyRowCopy.pinnedSide) {
                    Picker(KeyRowCopy.pinnedSide, selection: Binding(get: { layout.side }, set: { change(layout.pinning(on: $0)) })) {
                        Text(KeyRowCopy.left).tag(KeyRowLayout.Side.left)
                        Text(KeyRowCopy.right).tag(KeyRowLayout.Side.right)
                    }
                }
                if isDuo {
                    RowLine()
                    button(KeyRowCopy.carry(to: slot == .phone ? .inner : .outer), Palette.accent) { carry(layout) }
                }
                RowLine()
                button(KeyRowCopy.reset, .red) {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { store.set(nil, for: slot) }
                    say(KeyRowCopy.wasReset)
                }
            }
        }
    }

    private func presetNote(_ layout: KeyRowLayout) -> String {
        let preset = KeyRowPreset.named(layout.preset)
        return store.layouts[slot] != nil && layout.edited ? KeyRowCopy.edited(preset.name) : preset.why
    }

    private func presets(_ layout: KeyRowLayout) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(KeyRowPreset.all) { preset in
                    chip(preset.name, on: !(store.layouts[slot]?.edited ?? false) && KeyRowPreset.named(layout.preset).id == preset.id) {
                        // Sill's Own is the row as Sill draws it by itself: nothing kept, and every switch in Settings as before.
                        guard preset.id != KeyRowPreset.own else { return change(to: nil) }
                        change(to: made(preset, slot).pinning(on: layout.side))
                    }
                }
            }
            .padding(.horizontal, SettingsPane.margin)
            .padding(.leading, lead)
        }
    }
    private func change(to new: KeyRowLayout?) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { store.set(new, for: slot) }
    }

    private func newPage(_ layout: KeyRowLayout, _ here: KeyRowKey.Here) {
        guard !layout.fit(width: rowWidth(slot), hidden: here.hides).emptyEnd else { return say(KeyRowCopy.newPageThere) }
        change(layout.adding(.init(id: 0, key: KeyRowLayout.Entry.pageBreak), to: .list, at: layout.list.count, limit: limit))
        say(KeyRowCopy.newPageMade)
    }

    private func carry(_ layout: KeyRowLayout) {
        let other: KeyRowLayout.Slot = slot == .phone ? .halves : .phone
        store.set(layout.carried(across: KeyRowLayout.across(rowWidth(other)), keyboard: other == .halves, hidden: here(other).hides), for: other)
        say(KeyRowCopy.carried(to: other == .phone ? .outer : .inner))
    }

    // MARK: The card: Pinned, then each page

    private func card(_ layout: KeyRowLayout, rowWidth: Double, width: CGFloat, here: KeyRowKey.Here) -> some View {
        // One line a page, as the row has it; an iPad's small window folds the same keys into two.
        let fit = layout.fit(width: rowWidth, hidden: here.hides), exact = rowWidth + 28 <= width + 0.5
        let lead = (layout.side == .left) != (direction == .rightToLeft)
        return VStack(alignment: .leading, spacing: 0) {
            pinnedZone(layout, fit, exact: exact, lead: lead)
            ForEach(Array(0..<(fit.pages.count + (fit.emptyEnd ? 1 : 0))), id: \.self) { i in
                Rectangle().fill(Palette.text.opacity(0.12)).frame(height: 0.5)
                pageZone(layout, fit, page: i, exact: exact, lead: lead)
            }
        }
        .frame(width: exact ? rowWidth : max(0, width - 28))
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(Color.black)
        .overlayPreferenceValue(HintKey.self) { anchor in
            if hint != .rest, let anchor, let id = KeyRowHint.key(fit), let entry = layout.all.first(where: { $0.id == id }) {
                GeometryReader { geo in HintView(entry: entry, step: hint, at: geo[anchor], width: geo.size.width) }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .environment(\.keyRowHinted, hint == .rest ? nil : KeyRowHint.key(fit))
        .frame(maxWidth: .infinity)
    }

    private func zoneHead<Trailing: View>(_ title: String, @ViewBuilder _ trailing: () -> Trailing) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Palette.text).accessibilityAddTraits(.isHeader)
            Spacer()
            trailing()
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func pinnedZone(_ layout: KeyRowLayout, _ fit: KeyRowLayout.Fit, exact: Bool, lead: Bool) -> some View {
        let room = Double(fit.limit) - fit.pinned, said = full ? KeyRowCopy.full(screen) : fit.kept.isEmpty && fit.out.isEmpty ? KeyRowCopy.pinnedEmpty : nil
        let kept = lead ? fit.kept.reversed() : fit.kept
        // An empty spot for each key that can still be pinned, however many (Noah, 2026-12-27: the Duo's outer screen
        // showed three while it can pin four; a cap of three stood here for an empty Pinned).
        let slots = Int(room.rounded(.down))
        return VStack(alignment: .leading, spacing: 8) {
            zoneHead(KeyRowCopy.pinned) {
                Text(KeyRowCopy.count(fit.pinned, of: fit.limit))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(full || room < 0.5 ? Color.yellow : Palette.muted)
            }
            KeyFlow(spacing: exact ? fit.gap : 9, trailing: !lead) {
                if lead { ForEach(kept, id: \.entry.id) { editorKey($0, layout, fit, zone: 0) } }
                ForEach(0..<max(0, slots), id: \.self) { _ in EmptySlot() }
                if !lead { ForEach(kept, id: \.entry.id) { editorKey($0, layout, fit, zone: 0) } }
            }
            if let said { note(said).foregroundStyle(full ? Color.yellow : Palette.muted) }
            if !fit.out.isEmpty { note(KeyRowCopy.out(fit.out.map { title($0.entry) })) }
        }
        .modifier(zone(0, layout, fit, page: nil, lead: lead))
    }

    private func pageZone(_ layout: KeyRowLayout, _ fit: KeyRowLayout.Fit, page i: Int, exact: Bool, lead: Bool) -> some View {
        // Past the last page: the empty one a person made at the end.
        let page = fit.pages.indices.contains(i) ? fit.pages[i] : nil, items = page?.lines[0] ?? []
        let broken = page.map(\.brokenBy) ?? layout.list.lastIndex(where: \.isBreak)
        let gap = page == nil ? fit.gap : fit.spread(page: i, line: 0)
        return VStack(alignment: .leading, spacing: 8) {
            zoneHead(KeyRowCopy.page(i + 1)) {
                if let broken {
                    Button(page == nil ? KeyRowCopy.removePage : KeyRowCopy.join(i)) { change(layout.removing(.list, broken)) }
                        .buttonStyle(.plain)
                        .font(.footnote)
                        .foregroundStyle(Palette.accent)
                }
            }
            if exact {
                HStack(spacing: 0) {
                    if lead { faint(fit, lead: true).padding(.trailing, fit.kept.isEmpty ? 0 : fit.gap) }
                    HStack(spacing: gap) { ForEach(items, id: \.entry.id) { editorKey($0, layout, fit, zone: i + 1, gap: gap) } }
                    Spacer(minLength: 0)
                    if !lead { faint(fit, lead: false) }
                }
                .frame(height: KeyRowLayout.key)
            } else {
                KeyFlow(spacing: 9, trailing: false) { ForEach(items, id: \.entry.id) { editorKey($0, layout, fit, zone: i + 1) } }
                    .frame(minHeight: KeyRowLayout.key, alignment: .topLeading)
            }
        }
        .modifier(zone(i + 1, layout, fit, page: i, lead: lead))
    }

    /// The pinned keys in their place beside a page, faint.
    private func faint(_ fit: KeyRowLayout.Fit, lead: Bool) -> some View {
        HStack(spacing: fit.gap) {
            ForEach(lead ? fit.kept.reversed() : fit.kept, id: \.entry.id) { EditorKeyFace(entry: $0.entry, width: $0.width, gap: fit.gap) }
        }
        .opacity(0.28)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func title(_ entry: KeyRowLayout.Entry) -> String { KeyRowKeys.byID[entry.key]?.title(entry.own) ?? "" }

    // MARK: One key of it

    private func editorKey(_ item: KeyRowLayout.Item, _ layout: KeyRowLayout, _ fit: KeyRowLayout.Fit, zone: Int, gap: CGFloat = 5) -> some View {
        let entry = item.entry, choices = choices(item, layout, fit), fixed = entry.key == KeyRowLayout.Entry.keyboard
        return Button { choose(entry.id) } label: {
            EditorKeyFace(entry: entry, width: item.width, gap: gap)
                .overlay { if chosen == entry.id { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.accent, lineWidth: 2).padding(-2) } }
        }
        .buttonStyle(.plain)
        .modifier(HintPlace(id: entry.id))
        .overlay(alignment: .topLeading) {
            if !fixed {
                Button { remove(item, layout) } label: {
                    Image(systemName: "minus").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 17, height: 17)
                        .background(Circle().fill(Color.red))
                        .padding(6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: -12, y: -12)
                .accessibilityHidden(true)      // Remove is among the key's own actions
            }
        }
        .popover(isPresented: Binding(get: { chosen == entry.id }, set: { if !$0 && chosen == entry.id { chosen = nil } })) {
            KeyChoices(title: title(entry), does: KeyRowKeys.byID[entry.key]?.does ?? "", choices: choices) { chosen = nil }
                .presentationCompactAdaptation(.popover)
        }
        .onDrag {
            drag.new = nil
            drag.from = (item.source, item.index, entry.id)
            chosen = nil
            return NSItemProvider(object: title(entry) as NSString)
        } preview: { EditorKeyFace(entry: entry, width: item.width, gap: gap) }
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(Self.zoneSpace(zone))) }, action: { drag.frames[zone, default: [:]][entry.id] = $0 })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(KeyRowCopy.spoken(title(entry), item.width, pinned: item.source == .pins))
        .accessibilityHint(KeyRowCopy.opensChoices)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { choose(entry.id) }
        .accessibilityActions {
            ForEach(choices.filter { $0.refused == nil && !$0.on }) { one in Button(one.title, action: one.act) }
        }
    }

    struct Choice: Identifiable {
        let title: String
        var on = false
        /// Why it cannot be taken now.
        var refused: String?
        var ends = false
        var red = false
        let act: () -> Void
        var id: String { title }
    }

    /// Everything a key can be or do, the same for a tap, for VoiceOver and for a keyboard.
    private func choices(_ item: KeyRowLayout.Item, _ layout: KeyRowLayout, _ fit: KeyRowLayout.Fit) -> [Choice] {
        let entry = item.entry, source = item.source, i = item.index, hidden = here(slot).hides
        let free = Double(limit) - KeyRowLayout.size(layout.pins.filter { !hidden($0) }), smallest = fit.caps.min() ?? 0
        var made: [Choice] = KeyRowLayout.Width.allCases.map { width in
            let more = (width.rawValue - entry.width.rawValue) * Double(entry.count)
            let refused: String? = more <= 0 ? nil : source == .pins ? (more > free ? KeyRowCopy.onlyRoom(free) : nil)
                : width.rawValue * Double(entry.count) > smallest ? KeyRowCopy.tooWide : nil
            return Choice(title: KeyRowCopy.width(width), on: width == entry.width, refused: refused, ends: width == .extraWide) {
                change(layout.resizing(source, i, to: width, limit: limit, hidden: hidden))
            }
        }
        if let key = KeyRowKeys.byID[entry.key], key.own { made.append(Choice(title: KeyRowCopy.setUp) { setUp(entry) }) }
        if source == .pins {
            // Beside the pages again, at the front of the first.
            made.append(Choice(title: KeyRowCopy.unpin) { change(layout.moving(.pins, i, to: .list, at: 0, limit: limit)) })
        } else {
            let refused = entry.size > free ? KeyRowCopy.noPin(size: entry.size, arrows: entry.key == KeyRowLayout.Entry.arrows, limit: limit, screen) : nil
            made.append(Choice(title: KeyRowCopy.pin, refused: refused) { change(layout.moving(.list, i, to: .pins, at: 0, limit: limit, hidden: hidden)) })
        }
        let forward = direction == .rightToLeft ? -1 : 1
        for (title, by) in [(KeyRowCopy.moveLeft, -forward), (KeyRowCopy.moveRight, forward)] {
            if let to = layout.step(source, i, by: by, hidden: hidden) {
                made.append(Choice(title: title) { change(layout.moving(source, i, to: source, at: to, limit: limit)) })
            }
        }
        if source == .list, i > 0, !layout.list[i - 1].isBreak {
            made.append(Choice(title: KeyRowCopy.newPageHere) { change(layout.adding(.init(id: 0, key: KeyRowLayout.Entry.pageBreak), to: .list, at: i, limit: limit)) })
        }
        if entry.key != KeyRowLayout.Entry.keyboard {
            made[made.count - 1].ends = true
            made.append(Choice(title: KeyRowCopy.remove, red: true) { remove(item, layout) })
        }
        return made
    }

    private func remove(_ item: KeyRowLayout.Item, _ layout: KeyRowLayout) {
        change(layout.removing(item.source, item.index))
        say(KeyRowCopy.removed(title(item.entry)))
    }

    private func setUp(_ entry: KeyRowLayout.Entry) {
        guard let key = KeyRowKeys.byID[entry.key] else { return }
        // Once its choices have gone: two at a time iOS does not show.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { settingUp = SetUp(id: entry.id, key: key, own: entry.own) }
    }

    // MARK: Dropping

    private static func zoneSpace(_ zone: Int) -> String { "keyRowZone\(zone)" }

    private func zone(_ zone: Int, _ layout: KeyRowLayout, _ fit: KeyRowLayout.Fit, page: Int?, lead: Bool) -> some ViewModifier {
        ZoneDrop(space: Self.zoneSpace(zone), caret: caret?.zone == zone ? caret?.at : nil, lit: zone == 0 && full,
                 drop: Drop(moved: { aim($0, zone: zone, layout, fit, page: page, lead: lead).map { caret = Caret(zone: zone, at: $0.caret) } },
                            left: { if caret?.zone == zone { caret = nil } },
                            dropped: { at in
                                defer { caret = nil; drag.end() }
                                guard let aimed = aim(at, zone: zone, layout, fit, page: page, lead: lead) else { return }
                                put(aimed.at, zone == 0 ? .pins : .list, layout)
                            }))
    }

    /// Where a key let go at `point` goes: before which entry of the list or the pinned ones, and where the line stands.
    private func aim(_ point: CGPoint, zone: Int, _ layout: KeyRowLayout, _ fit: KeyRowLayout.Fit, page: Int?, lead: Bool) -> (at: Int, caret: CGRect)? {
        guard drag.from != nil || drag.new != nil else { return nil }
        let items = page.map { fit.pages.indices.contains($0) ? fit.pages[$0].lines[0] : [] } ?? (lead ? fit.kept.reversed() : fit.kept)
        let frames = drag.frames[zone] ?? [:], placed = items.compactMap { item in frames[item.entry.id].map { (item, $0) } }
        let rtl = direction == .rightToLeft
        let next = placed.firstIndex { point.y < $0.1.minY - 8 || (point.y <= $0.1.maxY + 8 && (rtl ? point.x > $0.1.midX : point.x < $0.1.midX)) } ?? placed.count
        let at = KeyRowAim.index(next: next, items: placed.map(\.0), page: page, lead: lead, list: layout.list.count, pins: layout.pins.count)
        guard !placed.isEmpty else { return (at, CGRect(x: rtl ? 0 : 2, y: 28, width: 3, height: KeyRowLayout.key + 6)) }
        let beside = placed[min(next, placed.count - 1)].1, before = next < placed.count
        let x = before != rtl ? beside.minX - 4.5 : beside.maxX + 1.5
        return (at, CGRect(x: x, y: beside.minY - 3, width: 3, height: beside.height + 6))
    }

    private func put(_ at: Int, _ to: KeyRowLayout.Source, _ layout: KeyRowLayout) {
        let hidden = here(slot).hides
        if let from = drag.from {
            // Still where it was: nothing to undo.
            if from.source == to, at == from.index || at == from.index + 1 { return }
            change(layout.moving(from.source, from.index, to: to, at: at, limit: limit, hidden: hidden))
        } else if let id = drag.new, let key = KeyRowKeys.byID[id] {
            if key.own { settingUp = SetUp(id: 0, key: key, own: nil, new: (to, at)) } else { put(key, nil, to, at, layout) }
        }
    }

    /// A key from More Keys into the row.
    private func put(_ key: KeyRowKey, _ own: KeyRowLayout.Own?, _ to: KeyRowLayout.Source, _ at: Int, _ layout: KeyRowLayout) {
        let hidden = here(slot).hides
        guard let new = layout.adding(.init(id: 0, key: key.id, own: own), to: to, at: at, limit: limit, hidden: hidden) else { return refuse() }
        let entry = new.entries(to)[min(max(0, at), new.entries(to).count - 1)]
        change(new)
        guard to == .list, let page = new.fit(width: rowWidth(slot), hidden: hidden).page(of: entry.id) else { return }
        say(KeyRowCopy.added(key.title(own), page: page + 1, does: key.does))
    }

    private func refuse() {
        full = true
        AccessibilityNotification.Announcement(KeyRowCopy.full(screen)).post()
        fullEnd?.cancel()
        fullEnd = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled { full = false }
        }
    }

    // MARK: More Keys

    @ViewBuilder private var morePart: some View {
        let layout = layout, here = here(slot), offered = KeyRowKeys.offered(layout, here: here, group: group)
        column {
            heading(KeyRowCopy.moreKeys)
            note(KeyRowCopy.moreKeysNote).padding(.bottom, 10)
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(KeyRowCopy.allGroups, on: group == nil) { group = nil }
                ForEach(KeyRowKey.Group.allCases, id: \.self) { one in chip(one.title, on: group == one) { group = one } }
            }
            .padding(.horizontal, SettingsPane.margin)
            .padding(.leading, lead)
        }
        column(.infinity) {
            if offered.isEmpty { note(KeyRowCopy.allUsed).padding(.top, 14) }
            if group == .yours, KeyRowMac.shortcutsAreOff(mac.offered) { note(KeyRowCopy.shortcutsOff).padding(.top, 14) }
            // All of them laid out at once, no lazy grid: one left a group's room empty after the page had grown shorter at its end.
            KeyGrid(least: typeSize.isAccessibilitySize ? 104 : 74) {
                ForEach(offered) { key in moreKey(key, layout, here) }
            }
            .padding(.top, 14)
        }
        // A key dragged down here leaves the row.
        .contentShape(Rectangle())
        .onDrop(of: [.text], delegate: Drop(moved: { _ in }, left: {}, dropped: { _ in
            defer { drag.end() }
            guard let from = drag.from, layout.entries(from.source).indices.contains(from.index) else { return }
            let entry = layout.entries(from.source)[from.index]
            guard entry.key != KeyRowLayout.Entry.keyboard else { return }
            change(layout.removing(from.source, from.index))
            say(KeyRowCopy.removed(title(entry)))
        }))
    }
    @Environment(\.dynamicTypeSize) private var typeSize

    private func moreKey(_ key: KeyRowKey, _ layout: KeyRowLayout, _ here: KeyRowKey.Here) -> some View {
        Button { add(key, layout) } label: {
            VStack(spacing: 5) {
                EditorKeyFace(entry: .init(id: 0, key: key.id), width: .regular, gap: 0, small: true)
                    .overlay(alignment: .topLeading) {
                        Image(systemName: "plus").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                            .frame(width: 17, height: 17)
                            .background(Circle().fill(Color.green))
                            .offset(x: -6, y: -6)
                    }
                if key.group != .symbols {
                    Text(key.name).font(.caption).foregroundStyle(Palette.text).multilineTextAlignment(.center).lineLimit(3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onDrag {
            drag.from = nil
            drag.new = key.id
            return NSItemProvider(object: key.name as NSString)
        } preview: { EditorKeyFace(entry: .init(id: 0, key: key.id), width: .regular, gap: 5) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(KeyRowCopy.addsIt(key.spoken, key.does))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { add(key, layout) }
    }

    private func add(_ key: KeyRowKey, _ layout: KeyRowLayout) {
        if key.own { settingUp = SetUp(id: 0, key: key, own: nil, new: (.list, layout.list.count)) } else { put(key, nil, .list, layout.list.count, layout) }
    }

    // MARK: Small parts

    private func chip(_ title: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(on ? Color.black : Palette.accent)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(Capsule().fill(on ? Palette.accent : Palette.control))
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func box<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }.background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))
    }

    /// A name and its two segments, under it where they do not fit beside it.
    private func line<Content: View>(_ title: String, @ViewBuilder _ control: () -> Content) -> some View {
        let control = control().pickerStyle(.segmented).fixedSize()
        return ViewThatFits(in: .horizontal) {
            HStack { Text(title).foregroundStyle(Palette.text); Spacer(minLength: 12); control }
            VStack(alignment: .leading, spacing: 8) { Text(title).foregroundStyle(Palette.text); control }.padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .padding(.horizontal, 14)
    }

    private func button(_ title: String, _ color: Color, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(title).foregroundStyle(color).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).padding(.horizontal, 14).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func say(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        toastEnd?.cancel()
        toastEnd = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.6))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { toast = nil } }
        }
    }

    @ViewBuilder private var toastView: some View {
        if let toast {
            Text(toast)
                .font(.subheadline)
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.controlOpen))
                .padding(.horizontal, 24)
                .padding(.bottom, bottomInset + 16)
                .accessibilityHidden(true)      // announced
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    #if DEBUG
    /// `-SillKeyRowEditor <preset>[,left][,menu][,setup|shortcut|open|place][,yours|windows|mac][,full][,more][,front|inner]`: the editor as a photo wants it, nothing saved.
    private func harness() {
        let words = (UserDefaults.standard.string(forKey: "SillKeyRowEditor") ?? "").split(separator: ",").map(String.init)
        if words.contains("front") { picked = .phone }
        if words.contains("inner") { picked = .halves }
        DispatchQueue.main.async {
            if let preset = KeyRowPreset.all.first(where: { words.contains($0.id) }), preset.id != KeyRowPreset.own || words.contains("left") {
                store.show(made(preset, slot).pinning(on: words.contains("left") ? .left : .right), for: slot)
            }
            if words.contains("full") { full = true }
            if words.contains("menu") { chosen = layout.list.dropFirst().first?.id }
            if let id = ["setup": "combo", "shortcut": "scut", "open": "open"].first(where: { words.contains($0.key) })?.value, let key = KeyRowKeys.byID[id] {
                settingUp = SetUp(id: 0, key: key, own: nil)
            }
            if words.contains("place"), let key = KeyRowKeys.byID["open"] { settingUp = SetUp(id: 0, key: key, own: .init(name: "", with: "~/Documents")) }
            if words.contains("yours") { group = .yours }
            if words.contains("windows") { group = .windows }
            if words.contains("mac") { group = .mac }
        }
    }
    #endif
}

/// A key in the editor: the same face as on the row, and four for the arrows.
private struct EditorKeyFace: View {
    let entry: KeyRowLayout.Entry
    let width: KeyRowLayout.Width
    let gap: CGFloat
    /// One key for all four arrows, in More Keys.
    var small = false

    var body: some View {
        if entry.key == KeyRowLayout.Entry.arrows, !small {
            HStack(spacing: gap) {
                ForEach(["chevron.left", "chevron.down", "chevron.up", "chevron.right"], id: \.self) { symbol in
                    cap { Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.text) }
                }
            }
        } else if let key = KeyRowKeys.byID[entry.key] {
            cap { KeyRowFace(key: key, own: entry.own) }
        }
    }

    private func cap<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(width: KeyRowLayout.points(width), height: KeyRowLayout.key)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Palette.control))
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

private struct HintKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

private struct KeyRowHintedKey: EnvironmentKey { static let defaultValue: Int? = nil }
private extension EnvironmentValues {
    /// The key the hint has lifted: only while it plays does any key say where it is.
    var keyRowHinted: Int? {
        get { self[KeyRowHintedKey.self] }
        set { self[KeyRowHintedKey.self] = newValue }
    }
}

private struct HintPlace: ViewModifier {
    let id: Int
    @Environment(\.keyRowHinted) private var hinted
    func body(content: Content) -> some View {
        content.anchorPreference(key: HintKey.self, value: .bounds) { id == hinted ? $0 : nil }
    }
}

/// The hint drawn over the card: the key, lifted and as wide as its lit option, and its options under it. `at`: where the key is.
private struct HintView: View {
    let entry: KeyRowLayout.Entry
    let step: KeyRowHint.Step
    let at: CGRect
    let width: CGFloat
    private static let panel: CGFloat = 268

    var body: some View {
        let key = CGFloat(KeyRowLayout.points(step.width)), side = min(Self.panel, width)
        ZStack(alignment: .topLeading) {
            EditorKeyFace(entry: entry, width: step.width, gap: 0)
                .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Palette.accent, lineWidth: 2) }
                .shadow(color: .black.opacity(0.7), radius: 8, y: 4)
                .scaleEffect(1.12)
                .position(x: min(max(at.midX, key * 0.56), width - key * 0.56), y: at.midY - 3)
            if step.shows {
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        ForEach(KeyRowLayout.Width.allCases, id: \.self) { one in word(KeyRowCopy.width(one), lit: one == step.width) }
                    }
                    HStack(spacing: 6) {
                        ForEach([KeyRowCopy.pin, KeyRowCopy.move, KeyRowCopy.remove], id: \.self) { one in word(one, lit: false) }
                    }
                }
                .padding(10)
                .frame(width: side)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.control).shadow(color: .black.opacity(0.6), radius: 12, y: 6))
                .offset(x: min(max(at.midX - side / 2, 0), max(0, width - side)), y: at.maxY + 10)
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
            }
        }
        .environment(\.layoutDirection, .leftToRight)      // placed by where the key is, measured from the left
        .dynamicTypeSize(.large)
    }

    private func word(_ text: String, lit: Bool) -> some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(lit ? Color.black : Palette.text)
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(lit ? Palette.accent : Palette.controlOpen))
    }
}

/// Room for one more pinned key.
private struct EmptySlot: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .strokeBorder(Palette.muted.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .frame(width: KeyRowLayout.key, height: KeyRowLayout.key)
            .accessibilityHidden(true)
    }
}

private struct RowLine: View {
    var body: some View { Rectangle().fill(Palette.text.opacity(0.1)).frame(height: 0.5).padding(.leading, 14) }
}

/// A key's choices, in the order of the mockup's menu: its widths, then what can be done with it, each with why not under it.
private struct KeyChoices: View {
    let title: String
    /// What the key does, under its name at the menu's top (Noah, 2026-12-27: "I can't tell what the window key does": its cap
    /// says Window, its name is Next Window). Empty for what is no key: a page's end.
    let does: String
    let choices: [KeyRowEditor.Choice]
    let done: () -> Void
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !title.isEmpty {
                    // Under the rows' own words, not under their check marks: the same unseen mark and gap in front (Noah, 2026-12-28:
                    // the name and its line stood "too off to the left compared to the rest of the elements in the menu").
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "checkmark").font(.footnote.weight(.semibold)).opacity(0).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(.subheadline.weight(.semibold))
                            if !does.isEmpty { Text(does).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    .padding(.bottom, 8)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    Divider().padding(.horizontal, 14).padding(.bottom, 3)
                }
                ForEach(choices) { one in
                    Button { done(); one.act() } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "checkmark").font(.footnote.weight(.semibold)).opacity(one.on ? 1 : 0).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(one.title)
                                if let why = one.refused { Text(why).font(.footnote).fixedSize(horizontal: false, vertical: true) }
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(one.red ? Color.red : one.refused == nil ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                        .padding(.horizontal, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(one.refused != nil)
                    .accessibilityAddTraits(one.on ? .isSelected : [])
                    if one.ends { Divider().padding(.horizontal, 14).padding(.vertical, 3) }
                }
            }
            .padding(.vertical, 8)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { height = $0 })
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 264)
        .frame(maxHeight: height == 0 ? nil : height)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityLabel(title)
    }
}

/// Key Combo's keys, what a Snippet types, which shortcut the Mac runs or what it opens, and the word on the key.
private struct KeyRowSetUp: View {
    let key: KeyRowKey
    @ObservedObject var mac: MacKeyLink
    let apps: [AppInfo]
    let save: (KeyRowLayout.Own) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var modifiers: KeyModifiers
    @State private var usage: UInt16?
    @State private var typed: String
    @State private var text: String
    @State private var name: String
    /// A shortcut's identifier or an app's, with its whole name.
    @State private var picked: Picked?
    /// Open: a folder or a website, not an app.
    @State private var place: Bool
    @State private var typedPlace: String
    @State private var search = ""
    /// The Mac's shortcuts; nil while they come.
    @State private var list: MacKeyAnswer?
    @State private var failed: String?
    @ObservedObject private var ownFields = OwnFieldBoard.shared
    struct Picked: Equatable { let id: String; let name: String }

    init(key: KeyRowKey, own: KeyRowLayout.Own?, mac: MacKeyLink, apps: [AppInfo], save: @escaping (KeyRowLayout.Own) -> Void) {
        self.key = key
        self.mac = mac
        self.apps = apps
        self.save = save
        _modifiers = State(initialValue: own?.modifiers.map { KeyModifiers(rawValue: $0) } ?? .command)
        _usage = State(initialValue: own?.usage)
        _typed = State(initialValue: own?.usage.map(KeyRowKeys.label) ?? "")
        _text = State(initialValue: own?.text ?? "")
        _name = State(initialValue: own?.name ?? "")
        let id = Self.runs(key) ? own?.with : own?.app
        _picked = State(initialValue: id.map { Picked(id: $0, name: own?.what ?? own?.name ?? "") })
        _place = State(initialValue: own?.with != nil)
        _typedPlace = State(initialValue: own?.app == nil && !Self.runs(key) ? own?.with ?? "" : "")
    }

    private static func runs(_ key: KeyRowKey) -> Bool { KeyRowMac.key(key) == .shortcut }
    private var runs: Bool { Self.runs(key) }
    private var opens: Bool { KeyRowMac.key(key) == .open }

    private var ready: Bool {
        if runs || (opens && !place) { return picked != nil }
        if opens { return KeyRowMac.place(typedPlace) != nil }
        return key.act == .combo ? usage != nil : !text.isEmpty
    }

    /// The word on the key when no name is typed.
    private var unnamed: String {
        if runs || (opens && !place) { return KeyRowMac.name(picked?.name ?? "") }
        if opens { return KeyRowMac.place(typedPlace)?.name ?? "" }
        return key.nameLeftEmpty(modifiers: modifiers, usage: usage, text: text)
    }

    private var made: KeyRowLayout.Own {
        let named = name.trimmingCharacters(in: .whitespaces)
        var own = KeyRowLayout.Own(name: named.isEmpty ? unnamed : named)
        if runs { own.with = picked?.id; own.what = picked?.name }
        else if opens, place { own.with = KeyRowMac.place(typedPlace)?.with }
        else if opens { own.app = picked?.id; own.what = picked?.name }
        else if key.act == .combo { own.modifiers = modifiers.rawValue; own.usage = usage }
        else { own.text = text }
        return own
    }

    var body: some View {
        NavigationStack {
            Form {
                Section { Text(key.does).foregroundStyle(.secondary) }
                if key.act == .combo {
                    Section(KeyRowCopy.holdDown) {
                        ForEach([("⌃ Control", KeyModifiers.control), ("⌥ Option", .option), ("⇧ Shift", .shift), ("⌘ Command", .command)], id: \.0) { title, flag in
                            Toggle(title, isOn: Binding(get: { modifiers.contains(flag) }, set: { if $0 { modifiers.insert(flag) } else { modifiers.remove(flag) } }))
                        }
                    }
                    Section {
                        TextField(KeyRowCopy.thisKey, text: $typed)
                            .typedOnLaptopKeyboard()
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .onChange(of: typed) { _, now in take(now) }
                        Menu(KeyRowCopy.otherKeys) {
                            ForEach(KeyRowKeys.named, id: \.usage) { one in Button(one.name) { usage = one.usage; typed = one.name } }
                        }
                    } header: { Text(KeyRowCopy.thisKey) } footer: { if let usage { Text(KeyRowKeys.words(modifiers, usage)).font(.body) } }
                } else if runs {
                    nameSection     // above the list, which can be long
                    shortcuts
                } else if opens {
                    Section(KeyRowCopy.opens) {
                        Picker(KeyRowCopy.opens, selection: $place) {
                            Text(KeyRowCopy.anApp).tag(false)
                            Text(KeyRowCopy.aPlace).tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    if place {
                        Section {
                            TextField(KeyRowCopy.placeExample, text: $typedPlace)
                                .typedOnLaptopKeyboard()
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                        } footer: { Text(typedPlace.isEmpty || ready ? KeyRowCopy.placeNote : KeyRowCopy.notAPlace) }
                    }
                    nameSection
                    if !place { appList }
                } else {
                    Section(KeyRowCopy.whatItTypes) {
                        TextField(KeyRowCopy.snippetExample, text: $text)
                            .typedOnLaptopKeyboard()
                            .onChange(of: text) { _, now in if now.count > KeyRowKeys.mostText { text = String(now.prefix(KeyRowKeys.mostText)) } }
                    }
                }
                if !runs, !opens { nameSection }
            }
            // iOS ends a sheet's rows over its own keyboard alone.
            .modifier(ClearOfKeyboard(top: ownFields.top))
            .onAppear { if runs, list == nil { read() } }
            .navigationTitle(key.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(KeyRowCopy.cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(KeyRowCopy.done) {
                        save(made)
                        dismiss()
                    }
                    .disabled(!ready)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var nameSection: some View {
        Section(KeyRowCopy.nameOnKey) {
            TextField(ready ? unnamed : key.word(nil) ?? key.name, text: $name)
                .typedOnLaptopKeyboard()
                .onChange(of: name) { _, now in if now.count > KeyRowKeys.mostName { name = String(now.prefix(KeyRowKeys.mostName)) } }
        }
    }

    // MARK: Shortcut, and an app for Open

    /// The Mac's shortcuts by name, as it sends them now.
    @ViewBuilder private var shortcuts: some View {
        Section(KeyRowCopy.pickShortcut) {
            if let items = list?.items {
                if items.isEmpty { Text(KeyRowCopy.noShortcuts).foregroundStyle(.secondary) }
                else { choices(items.map { Picked(id: $0.id, name: $0.name) }, find: KeyRowCopy.findShortcut) }
                if list?.more == true { Text(KeyRowCopy.moreShortcuts).font(.footnote).foregroundStyle(.secondary) }
            } else if let failed {
                Text(failed).foregroundStyle(.secondary)
                Button(KeyRowCopy.tryAgain, action: read)
            } else {
                HStack(spacing: 10) { ProgressView(); Text(KeyRowCopy.readingShortcuts).foregroundStyle(.secondary) }
            }
        }
    }

    private var appList: some View {
        Section(KeyRowCopy.anApp) { choices(apps.map { Picked(id: $0.bundleID, name: $0.name) }, find: KeyRowCopy.findApp) }
    }

    /// Names to pick one from, with a field that finds one where there are more than a screen of them.
    @ViewBuilder private func choices(_ all: [Picked], find: String) -> some View {
        let words = search.trimmingCharacters(in: .whitespaces), found = words.isEmpty ? all : all.filter { $0.name.localizedStandardContains(words) }
        if all.count > 8 {
            TextField(find, text: $search).typedOnLaptopKeyboard().autocorrectionDisabled().textInputAutocapitalization(.never)
        }
        if found.isEmpty, runs { Text(KeyRowCopy.noneFound).foregroundStyle(.secondary) }
        ForEach(found, id: \.id) { one in
            Button { picked = one } label: {
                HStack {
                    Text(one.name).foregroundStyle(Color.primary)
                    Spacer(minLength: 8)
                    if picked?.id == one.id { Image(systemName: "checkmark").foregroundStyle(Palette.accent).fontWeight(.semibold) }
                }
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(picked?.id == one.id ? .isSelected : [])
        }
    }

    private func read() {
        failed = nil
        mac.look(.shortcut) { answer in
            if answer?.items != nil { list = answer } else { failed = answer?.say ?? KeyRowCopy.noList }
        }
    }

    /// The last character typed is the key; one no key types alone brings its Shift, and one no key types is taken away.
    private func take(_ now: String) {
        if let usage, now == KeyRowKeys.label(usage) { return }
        guard !now.isEmpty else { usage = nil; return }
        guard let found = KeyRowKeys.key(typed: now) else { typed = usage.map(KeyRowKeys.label) ?? ""; return }
        usage = found.usage
        modifiers.formUnion(found.modifiers)
        typed = KeyRowKeys.label(found.usage)
    }
}

/// A zone of the card, which takes a dropped key and shows the line where it would go.
private struct ZoneDrop: ViewModifier {
    let space: String
    let caret: CGRect?
    let lit: Bool
    let drop: Drop

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                if let caret {
                    Capsule().fill(Palette.accent).frame(width: caret.width, height: caret.height)
                        .position(x: caret.midX, y: caret.midY)
                        .environment(\.layoutDirection, .leftToRight)       // measured from the left
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(name: space)
            .contentShape(Rectangle())
            .onDrop(of: [.text], delegate: drop)
    }
}

private struct Drop: DropDelegate {
    let moved: (CGPoint) -> Void
    let left: () -> Void
    let dropped: (CGPoint) -> Void

    func dropEntered(info: DropInfo) { moved(info.location) }
    func dropUpdated(info: DropInfo) -> DropProposal? { moved(info.location); return DropProposal(operation: .move) }
    func dropExited(info: DropInfo) { left() }
    func performDrop(info: DropInfo) -> Bool { dropped(info.location); return true }
}

/// More Keys: columns of one width, as many as fit, each line as tall as its tallest name.
private struct KeyGrid: Layout {
    let least: CGFloat
    private static let across: CGFloat = 6, between: CGFloat = 12

    private func columns(_ width: CGFloat) -> (count: Int, width: CGFloat) {
        let n = max(1, Int((width + Self.across) / (least + Self.across)))
        return (n, (width - CGFloat(n - 1) * Self.across) / CGFloat(n))
    }

    private func lines(_ width: CGFloat, _ subviews: Subviews) -> [CGFloat] {
        let columns = columns(width), one = ProposedViewSize(width: columns.width, height: nil)
        return stride(from: 0, to: subviews.count, by: columns.count).map { first in
            subviews[first..<min(first + columns.count, subviews.count)].map { $0.sizeThatFits(one).height }.max() ?? 0
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.map { $0.isFinite ? $0 : least } ?? least, lines = lines(width, subviews)
        return CGSize(width: width, height: lines.reduce(0, +) + CGFloat(max(0, lines.count - 1)) * Self.between)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columns = columns(bounds.width), lines = lines(bounds.width, subviews)
        var y = bounds.minY
        for (i, height) in lines.enumerated() {
            for j in 0..<columns.count where i * columns.count + j < subviews.count {
                subviews[i * columns.count + j].place(at: CGPoint(x: bounds.minX + CGFloat(j) * (columns.width + Self.across), y: y),
                                                      proposal: ProposedViewSize(width: columns.width, height: nil))
            }
            y += height + Self.between
        }
    }
}

/// Keys one after another, on as many lines as they take; from the trailing end where the pinned ones are there.
private struct KeyFlow: Layout {
    let spacing: CGFloat
    let trailing: Bool
    private static let between: CGFloat = 12

    private func lines(_ width: CGFloat, _ subviews: Subviews) -> [[(index: Int, size: CGSize)]] {
        var lines: [[(index: Int, size: CGSize)]] = [[]], used: CGFloat = 0
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified), more = lines[lines.count - 1].isEmpty ? size.width : spacing + size.width
            if used + more > width + 0.5, !lines[lines.count - 1].isEmpty { lines.append([]); used = size.width } else { used += more }
            lines[lines.count - 1].append((i, size))
        }
        return lines
    }

    private func tall(_ line: [(index: Int, size: CGSize)]) -> CGFloat { line.map(\.size.height).max() ?? CGFloat(KeyRowLayout.key) }

    private func wide(_ line: [(index: Int, size: CGSize)]) -> CGFloat {
        var width = CGFloat(max(0, line.count - 1)) * spacing
        for one in line { width += one.size.width }
        return width
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(proposal.width ?? 10_000, subviews)
        var height = CGFloat(lines.count - 1) * Self.between, most: CGFloat = 0
        for line in lines { height += tall(line); most = max(most, wide(line)) }
        return CGSize(width: proposal.width ?? most, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(bounds.width, subviews) {
            var x = trailing ? bounds.maxX - wide(line) : bounds.minX
            for one in line {
                subviews[one.index].place(at: CGPoint(x: x, y: y), proposal: .unspecified)
                x += one.size.width + spacing
            }
            y += tall(line) + Self.between
        }
    }
}
