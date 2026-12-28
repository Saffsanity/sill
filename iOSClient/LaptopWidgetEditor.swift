import SwiftUI
import StreamProtocol

// MARK: - Laptop Widget Layout editor (Settings → Touch and Trackpad, iPhone Duo only)

/// A card under a finger: which, and how far it has gone.
private struct WidgetDrag: Equatable {
    let kind: String
    var offset: CGSize
}

private struct WidgetResize: Equatable {
    let kind: String
    let width: Int
    let height: Int
}

/// Builds the laptop-pose 5 × 3 widget grid: move/swap widgets (tap or drag), resize with the
/// selected widget's corner handle, add shortcut / Volume / Spotify widgets from the catalog, and
/// see a live preview of the whole laptop screen (header, deck, key row, hinge taskbar, trackpad).
/// Saved only on this phone (`LaptopWidgetLayout.storageKey`); falls back to the Mac's Trackpad
/// Shortcuts until edited. Shown only on an iPhone Duo and applied only in laptop pose.
struct LaptopWidgetEditor: View {
    @ObservedObject var client: StreamClient
    let back: () -> Void
    let done: () -> Void

    /// The home indicator's inset: the stream screens ignore the bottom edge, so no reader in here reports it.
    var bottomInset: CGFloat = 0

    @Environment(\.duoFold) private var duoFold
    @AppStorage(LaptopWidgetLayout.storageKey) private var layoutRaw = ""
    @State private var selected: String?
    @State private var hint: String?
    /// SwiftUI resets both however the drag ends. Set by hand, a cancelled one (a call, the fold) left its card lifted and
    /// the page unable to scroll.
    @GestureState private var drag: WidgetDrag?
    @GestureState private var resizing: WidgetResize?

    private let catalog = TrackpadShortcut.all
    private let extraKinds = [LaptopWidgetLayout.volumeKind, LaptopWidgetLayout.spotifyKind]

    private var validKinds: Set<String> { Set(catalog.map(\.id) + extraKinds) }

    private var fallback: [String] {
        TrackpadShortcut.resolved(client.settings.host?.trackpadDeck).map(\.id)
    }

    /// The Mac's shortcuts past the grid's last cell, named under it instead of missing without a word.
    private var leftOut: [String] { LaptopWidgetLayout.leftOut(fallback) }

    private var layout: LaptopWidgetLayout {
        let base = LaptopWidgetLayout.decoded(layoutRaw) ?? LaptopWidgetLayout.filled(fallback)
        return base.resolved(valid: validKinds)
    }

    /// The layout as shown while a corner resize drag is under way (last valid size).
    private var displayedLayout: LaptopWidgetLayout {
        guard let r = resizing else { return layout }
        var next = layout
        return next.resize(r.kind, width: r.width, height: r.height) ? next : layout
    }

    private var previewLayout: TrackpadOnlyLayout {
        TrackpadOnlyLayout(
            size: CGSize(width: 669, height: 951),
            fold: .known(CGRect(x: 0, y: 455.5, width: 669, height: 40)),
            keyRowVisible: true
        )
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let pages = LaptopEditorPages(size: size, fold: duoFold, minPage: SettingsPane.minPage, minColumn: SettingsPane.minColumn)
            ZStack(alignment: .topLeading) {
                Palette.bar.ignoresSafeArea()
                if let editor = pages.editor {
                    headPage(pages.head)
                    editorPage(editor)
                } else {
                    singleBody(size: size)
                }
            }
        }
        .background(Palette.bar.ignoresSafeArea())
        .tint(Palette.accent)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { back() }
        // The preview shows the real widgets in any pose, so the Mac sends their state while this is open too.
        .onChange(of: LaptopWidgetFeed.kinds(of: layout.widgets), initial: true) { _, kinds in
            LaptopWidgetFeed.want(kinds, for: .editor, from: client)
        }
        .onDisappear { LaptopWidgetFeed.want([], for: .editor, from: client) }
    }

    // MARK: Layout around the Duo's fold

    /// How wide a page's content is, and the margin beside it.
    private func columns(_ width: CGFloat) -> (content: CGFloat, margin: CGFloat) {
        let content = min(max(0, width - 2 * SettingsPane.margin), 600)
        return (content, max(SettingsPane.margin, (width - content) / 2))
    }

    /// The header and the preview, above the fold or on the leading page.
    private func headPage(_ page: CGRect) -> some View {
        let margin = columns(page.width).margin
        return VStack(spacing: 0) {
            header(margin: margin + SettingsPane.Layout.headerInset)
            preview
                .padding(.horizontal, margin)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: page.width, height: page.height, alignment: .top)
        .offset(x: page.minX, y: page.minY)
    }

    /// The grid and the catalog, past the fold.
    private func editorPage(_ page: CGRect) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            editorContent(width: columns(page.width).content)
                .frame(maxWidth: .infinity, alignment: .top)
                .padding(.top, 16)
                .padding(.bottom, max(16, bottomInset))
        }
        .scrollDisabled(drag != nil || resizing != nil)
        .frame(width: page.width, height: page.height)
        .offset(x: page.minX, y: page.minY)
    }

    private func singleBody(size: CGSize) -> some View {
        let (content, pageMargin) = columns(size.width)
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                header(margin: pageMargin + SettingsPane.Layout.headerInset)
                preview
                    .padding(.horizontal, pageMargin)
                    .frame(maxWidth: .infinity)
                    .frame(height: min(430, max(220, size.height * 0.42)))
                editorContent(width: content)
                    .frame(maxWidth: .infinity)
            }
            .padding(.bottom, max(16, bottomInset))
        }
        .scrollDisabled(drag != nil || resizing != nil)
    }

    // MARK: Header

    private func header(margin: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Button(action: back) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.body.weight(.semibold))
                        Text("Touch and Trackpad")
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
                .accessibilityLabel("Touch and Trackpad")
                .accessibilityHint(SettingsMenus.backHint)
                .keyboardShortcut("[", modifiers: .command)

                Spacer(minLength: 8)

                Button(action: done) {
                    Text("Done")
                        .font(.body.weight(.semibold))
                        .padding(.vertical, 11)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                }
                .padding(.vertical, -11)
                .padding(.horizontal, -4)
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accent)
                .keyboardShortcut(.cancelAction)
            }
            Text("Laptop Widget Layout")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Palette.text)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, margin)
        .padding(.top, 16)
        .padding(.bottom, 4)
    }

    // MARK: Live preview

    private var preview: some View {
        let base = CGSize(width: 669, height: 951)
        return GeometryReader { geo in
            let scale = min(geo.size.width / base.width, geo.size.height / base.height)
            LaptopWidgetPreview(client: client, layout: previewLayout, widgets: displayedLayout.widgets)
                .frame(width: base.width, height: base.height)
                .scaleEffect(scale, anchor: .center)
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
        .aspectRatio(base.width / base.height, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of Trackpad Only in laptop pose")
        .accessibilityValue("\(displayedLayout.widgets.count) widgets placed")
    }

    // MARK: Editor

    private func editorContent(width: CGFloat) -> some View {
        // Same horizontal inset as Settings' rows (`rowFrame`'s 14 pt) so the text lines up with the
        // rest of the settings pages.
        let inner = max(0, width - 28)
        return VStack(alignment: .leading, spacing: 14) {
            editorGrid(width: inner)
            catalogSection
            footnote
            Button { resetDefaults() } label: {
                Text("Reset to Mac Shortcuts")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(Palette.control, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Uses the shortcuts chosen in Sill for Mac")
        }
        .frame(width: inner, alignment: .leading)
        .padding(.horizontal, 14)
        .frame(width: width, alignment: .leading)
    }

    private func editorGrid(width: CGFloat) -> some View {
        let across = CGFloat(LaptopWidgetLayout.columns), down = CGFloat(LaptopWidgetLayout.rows)
        let spacing = TrackpadOnlyLayout.laptopDeckSpacing
        let cellW = max(40, (width - (across - 1) * spacing) / across)
        let size = CGSize(width: across * cellW + (across - 1) * spacing, height: down * max(40, cellW * 0.8) + (down - 1) * spacing)
        let grid = LaptopWidgetGrid(size: size)
        let shown = displayedLayout
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Widgets")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if selected != nil {
                    Button("Remove") { removeSelected() }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .buttonStyle(.plain)
                }
            }
            ZStack(alignment: .topLeading) {
                ForEach(0..<LaptopWidgetLayout.slotCount, id: \.self) { index in
                    let col = index % LaptopWidgetLayout.columns
                    let row = index / LaptopWidgetLayout.columns
                    let frame = grid.frame(LaptopWidget(kind: "", column: col, row: row, width: 1, height: 1))
                    Button { tapEmptyCell(column: col, row: row) } label: {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Palette.bar.opacity(0.55))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Palette.muted.opacity(0.16), lineWidth: 1))
                            .frame(width: frame.width, height: frame.height)
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Empty cell, row \(row + 1), column \(col + 1)")
                    .accessibilityHint(selected == nil ? "Select a widget first" : "Moves the selected widget here")
                    .accessibilityHidden(shown.isTaken(column: col, row: row))
                    .position(x: frame.midX, y: frame.midY)
                }
                ForEach(shown.widgets) { widget in
                    editorCard(widget, grid: grid)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .coordinateSpace(name: "widgetGrid")

            if let hint {
                Text(hint)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(selected == nil
                     ? "Tap a widget to select it, drag to move it, or tap an empty cell after selecting to move it there."
                     : "Drag the blue corner to resize. Tap an empty cell to move, tap another widget to swap, or tap this widget again to remove it.")
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: width, alignment: .leading)
    }

    private func editorCard(_ widget: LaptopWidget, grid: LaptopWidgetGrid) -> some View {
        let frame = grid.frame(widget)
        let isSelected = selected == widget.kind
        let offset = drag?.kind == widget.kind ? drag?.offset : nil
        let lifted = offset != nil
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return LaptopWidgetContent(client: client, widget: widget, size: frame.size, onShortcut: { _ in })
            .allowsHitTesting(false)
            .frame(width: frame.width, height: frame.height)
            .clipShape(shape)
            .overlay {
                if isSelected { shape.strokeBorder(Palette.accent.opacity(0.7), lineWidth: 2) }
            }
            .overlay {
                if isSelected {
                    // A thick stroke following the card's own corner radius, masked to the bottom-right
                    // so it sits exactly on the widget's edge (half its width extends outside it).
                    shape.stroke(Palette.accent, lineWidth: 8)
                        .mask(alignment: .bottomTrailing) { Rectangle().frame(width: 48, height: 48) }
                        .allowsHitTesting(false)
                }
            }
            .contentShape(shape)
            .gesture(cardGesture(widget, grid: grid))
            // Everything about the card is attached before `.position`, which takes the whole grid as its frame: after it,
            // the corner sat at the grid's, the lifted card grew away from the finger, and VoiceOver's frame was the grid.
            .overlay(alignment: .topLeading) {
                if isSelected { resizeHandle(widget, grid: grid, size: frame.size) }
            }
            .scaleEffect(lifted ? 1.04 : 1)
            .shadow(color: .black.opacity(lifted ? 0.35 : 0), radius: lifted ? 10 : 0, y: lifted ? 4 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(widgetName(widget.kind)), row \(widget.row + 1), column \(widget.column + 1), \(widget.width) by \(widget.height) cells")
            .accessibilityHint(isSelected ? "Selected. Activate an empty cell to move it there." : "Selects it, to move or resize.")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { selected = isSelected ? nil : widget.kind; hint = nil }
            .accessibilityActions {
                // The corner takes a drag, which VoiceOver has none of: one cell at a time, where there is room.
                ForEach(Self.steps, id: \.name) { step in
                    if takes(widget, step) {
                        Button(step.name) { resize(widget.kind, width: widget.width + step.width, height: widget.height + step.height) }
                    }
                }
                Button("Remove") { selected = widget.kind; removeSelected() }
            }
            .position(x: frame.midX, y: frame.midY)
            .offset(offset ?? .zero)
            .zIndex(lifted || resizing?.kind == widget.kind ? 2 : (isSelected ? 1 : 0))
    }

    /// VoiceOver's resizing, a cell at a time.
    private struct Step { let name: String, width: Int, height: Int }
    private static let steps = [Step(name: "Wider", width: 1, height: 0), Step(name: "Narrower", width: -1, height: 0),
                                Step(name: "Taller", width: 0, height: 1), Step(name: "Shorter", width: 0, height: -1)]

    private func takes(_ widget: LaptopWidget, _ step: Step) -> Bool {
        let wanted = (widget.width + step.width, widget.height + step.height)
        return layout.fitting(widget.kind, width: wanted.0, height: wanted.1).map { $0 == wanted } == true
    }

    private func resizeHandle(_ widget: LaptopWidget, grid: LaptopWidgetGrid, size: CGSize) -> some View {
        let area = LaptopWidgetGrid.handle(on: size)
        return Color.clear
            .frame(width: area.width, height: area.height)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named("widgetGrid"))
                    .updating($resizing) { value, state, _ in
                        guard let fit = dragged(widget.kind, by: value.translation, grid: grid) else { return }
                        state = WidgetResize(kind: widget.kind, width: fit.width, height: fit.height)
                    }
                    .onEnded { value in
                        guard let fit = dragged(widget.kind, by: value.translation, grid: grid) else { return }
                        resize(widget.kind, width: fit.width, height: fit.height)
                    }
            )
            .offset(x: area.minX, y: area.minY)
    }

    /// The size a drag of the corner gives, from the stored layout: the largest up to the finger that fits.
    private func dragged(_ kind: String, by translation: CGSize, grid: LaptopWidgetGrid) -> (width: Int, height: Int)? {
        guard let base = layout.widget(kind) else { return nil }
        let by = grid.cells(for: translation)
        return layout.fitting(kind, width: base.width + by.columns, height: base.height + by.rows)
    }

    private func resize(_ kind: String, width: Int, height: Int) {
        var next = layout
        if next.resize(kind, width: width, height: height), next != layout { commit(next, select: kind) }
    }

    /// Tap selects or moves; drag moves in the named grid space (stable, so it neither fights the
    /// scroll view nor feeds its own offset back into the translation).
    private func cardGesture(_ widget: LaptopWidget, grid: LaptopWidgetGrid) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named("widgetGrid"))
            .updating($drag) { value, state, _ in
                state = WidgetDrag(kind: widget.kind, offset: value.translation)
            }
            .onEnded { value in
                guard let base = layout.widget(widget.kind) else { return }
                let by = grid.cells(for: value.translation)
                let col = min(max(0, base.column + by.columns), LaptopWidgetLayout.columns - base.width)
                let row = min(max(0, base.row + by.rows), LaptopWidgetLayout.rows - base.height)
                guard col != base.column || row != base.row else { return }
                var next = layout
                if next.move(widget.kind, toColumn: col, row: row) {
                    commit(next, select: widget.kind)
                } else {
                    hint = "No room there — move or shrink what is in the way."
                }
            }
            .exclusively(before: TapGesture().onEnded { tapWidget(widget.kind) })
    }

    // MARK: Catalog and footnotes

    private var catalogSection: some View {
        let placed = Set(layout.widgets.map(\.kind))
        return VStack(alignment: .leading, spacing: 12) {
            catalogGroup(title: "Widgets", kinds: extraKinds, placed: placed)
            catalogGroup(title: "Shortcuts", kinds: catalog.map(\.id), placed: placed)
        }
    }

    private func catalogGroup(title: String, kinds: [String], placed: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.muted)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(kinds, id: \.self) { kind in
                    let on = placed.contains(kind)
                    Button { addWidget(kind) } label: {
                        HStack(spacing: 7) {
                            Image(systemName: widgetIcon(kind))
                                .foregroundStyle(Palette.accent)
                            Text(widgetName(kind))
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            if on {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Palette.accent)
                                    .accessibilityHidden(true)
                            }
                        }
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 40)
                        .background(on ? Palette.controlOpen : Palette.control,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(widgetName(kind))
                    .accessibilityValue(on ? "Placed" : "")
                    .accessibilityHint(on ? "Selects its cell" : "Adds it to the grid")
                }
            }
        }
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Saved on this device only, so each phone keeps its own layout. Applies only to Trackpad Only in laptop pose on this iPhone Duo.")
            Text("Reset returns to the shortcuts chosen in Sill for Mac → Settings → General → Trackpad Shortcuts.")
            if layoutRaw.isEmpty, !leftOut.isEmpty {
                Text("The grid holds \(LaptopWidgetLayout.slotCount), so \(leftOut.map(widgetName).formatted(.list(type: .and))) from the Mac did not fit.")
            }
        }
        .font(.footnote)
        .foregroundStyle(Palette.muted)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func widgetName(_ kind: String) -> String {
        switch kind {
        case LaptopWidgetLayout.volumeKind: return "Volume"
        case LaptopWidgetLayout.spotifyKind: return "Spotify"
        default: return catalog.first { $0.id == kind }?.label ?? kind
        }
    }

    private func widgetIcon(_ kind: String) -> String {
        switch kind {
        case LaptopWidgetLayout.volumeKind: return "speaker.wave.2.fill"
        case LaptopWidgetLayout.spotifyKind: return "music.note"
        default: return catalog.first { $0.id == kind }?.systemImage ?? "questionmark"
        }
    }

    // MARK: Actions

    private func commit(_ next: LaptopWidgetLayout, select: String?) {
        layoutRaw = next.encoded() ?? ""
        selected = select
        hint = nil
        client.noteAction()
    }

    private func tapWidget(_ kind: String) {
        guard layout.widget(kind) != nil else { return }
        // Tapping the selected widget again deselects it, and deselecting removes it as asked.
        if selected == kind {
            var next = layout
            next.remove(kind)
            commit(next, select: nil)
            return
        }
        guard let held = selected, let target = layout.widget(kind) else {
            selected = kind
            hint = nil
            return
        }
        var next = layout
        if next.move(held, toColumn: target.column, row: target.row) {
            commit(next, select: held)
        } else {
            hint = "No room to move \(widgetName(held)) onto \(widgetName(kind)). Drag to move it, or make room first."
            selected = kind
        }
    }

    private func tapEmptyCell(column: Int, row: Int) {
        guard let held = selected, let widget = layout.widget(held) else { return }
        let col = min(max(0, column), LaptopWidgetLayout.columns - widget.width)
        let dr = min(max(0, row), LaptopWidgetLayout.rows - widget.height)
        if col == widget.column && dr == widget.row { return }
        var next = layout
        if next.move(held, toColumn: col, row: dr) {
            commit(next, select: held)
        } else {
            hint = "No room there — move or shrink what is in the way."
        }
    }

    private func addWidget(_ kind: String) {
        if let existing = layout.widget(kind) {
            selected = kind
            hint = "\(widgetName(kind)) is already on the grid, at row \(existing.row + 1), column \(existing.column + 1)."
            return
        }
        var next = layout
        if let index = next.add(kind) {
            commit(next, select: next.widgets[index].kind)
            if kind == LaptopWidgetLayout.spotifyKind, let added = next.widgets.first(where: { $0.kind == kind }), added.width < 3 {
                hint = "No 3-cell run was free, so Spotify went in \(added.width) × \(added.height). Drag it or resize it for the full bar."
            }
        } else {
            hint = "The \(LaptopWidgetLayout.columns) × \(LaptopWidgetLayout.rows) grid is full. Remove or shrink a widget first."
        }
    }

    private func removeSelected() {
        guard let held = selected else { return }
        var next = layout
        next.remove(held)
        commit(next, select: nil)
    }

    private func resetDefaults() {
        layoutRaw = ""
        selected = nil
        hint = nil
        client.noteAction()
    }
}

/// A scaled-down, read-only rendering of the whole laptop-pose screen so the editor shows how the
/// arrangement will look, trackpad included. Geometry comes from `TrackpadOnlyLayout` with the
/// Duo's 669 × 951 laptop-pose size and fold band; widgets render through the real widget views,
/// disabled for hit testing.
private struct LaptopWidgetPreview: View {
    @ObservedObject var client: StreamClient
    let layout: TrackpadOnlyLayout
    let widgets: [LaptopWidget]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Palette.trackpad

            headerMock
                .frame(width: layout.header.width, height: layout.header.height, alignment: .leading)
                .position(x: layout.header.midX, y: layout.header.midY)

            if let deck = layout.shortcutDeck {
                let grid = LaptopWidgetGrid(size: deck.size)
                ForEach(widgets) { widget in
                    let frame = grid.frame(widget)
                    LaptopWidgetContent(client: client, widget: widget, size: frame.size, onShortcut: { _ in })
                        .allowsHitTesting(false)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: deck.minX + frame.midX, y: deck.minY + frame.midY)
                }
            }

            if let key = layout.keyRow {
                keyRowMock
                    .frame(width: key.width, height: key.height)
                    .position(x: key.midX, y: key.midY)
            }

            if let taskbar = layout.hingeTaskbar {
                taskbarMock
                    .frame(width: taskbar.width, height: taskbar.height)
                    .position(x: taskbar.midX, y: taskbar.midY)
            }

            let trackpad = layout.trackpad
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Palette.trackpad)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                .frame(width: trackpad.width, height: trackpad.height)
                .position(x: trackpad.midX, y: trackpad.midY)

            Text(TrackpadOnlyMode.hint)
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted.opacity(0.8))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: layout.hintFrame.width, height: layout.hintFrame.height)
                .position(x: layout.hintFrame.midX, y: layout.hintFrame.midY)
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }

    private var headerMock: some View {
        HStack(spacing: 6) {
            Circle().fill(Color.green).frame(width: 5, height: 5)
            Capsule().fill(Palette.text.opacity(0.85)).frame(width: 70, height: 7)
            Spacer(minLength: 2)
            ForEach(0..<3, id: \.self) { _ in
                Circle().fill(Palette.control).frame(width: 20, height: 20)
            }
            Capsule().fill(Palette.control).frame(width: 52, height: 20)
        }
    }

    private var keyRowMock: some View {
        HStack(spacing: 4) {
            ForEach(0..<8, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Palette.control)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(Palette.bar.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var taskbarMock: some View {
        HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { index in
                Capsule()
                    .fill(Palette.control)
                    .frame(width: index == 0 ? 70 : 54, height: 26)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.bar.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }
}
