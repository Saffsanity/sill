import SwiftUI

/// What Settings' searches draw (SettingsSearch has the rule): the field and the marked words, which the menu favorites are added from
/// has too (SettingsFavoritesView), and what the search over the list of menus finds (Noah, 2026-12-25: "can we also add a search bar
/// that actually surfaces the toggle instead of just a link to the toggle?"; docs/settings-pane-plan.md, "The search").

// MARK: - What is found

/// The settings that match, by menu: the menu's name, which opens it at the first of them; under it their own rows, which
/// HostSettingsPanel gives, with their controls; and under a row the sentence that matched, where only that did. The first
/// screen's own are under the Mac's name, which opens nothing.
struct SettingsFound: View {
    typealias Setting = SettingsMenus.Setting

    /// What the page scrolls to at every change of what is typed.
    static let top = "Sill.settings.found"

    let groups: [SettingsSearch.Group]
    let typed: String
    let mac: String
    /// The menu that is open, beside them on two pages.
    let opened: SettingsMenus.Page?
    let row: (Setting) -> AnyView
    let open: (SettingsMenus.Page, Setting?) -> Void
    @Environment(\.settingsMarks) private var marks

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if groups.isEmpty {
                Rows {
                    Text(SettingsFavorites.Copy.none(typed))
                        .font(.subheadline)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            }
            ForEach(groups, id: \.menu) { group in
                name(group)
                Rows {
                    ForEach(group.hits, id: \.setting) { hit in
                        VStack(alignment: .leading, spacing: 0) {
                            row(hit.setting)
                            if let line = hit.line {
                                MarkedText(text: SettingsSearch.excerpt(line, typed), typed: typed, once: true)
                                    .font(.footnote)
                                    .foregroundStyle(Palette.muted)
                                    .lineLimit(1)
                                    .padding(.horizontal, 14)
                                    .padding(.bottom, 10)
                                    .accessibilityLabel(SettingsSearch.shown(line))
                            }
                        }
                        .overlay(alignment: .top) { if hit != group.hits.first { RowDivider() } }
                    }
                }
                .padding(.bottom, 12)
            }
        }
    }

    @ViewBuilder private func name(_ group: SettingsSearch.Group) -> some View {
        if let menu = group.menu {
            let here = marks && opened == menu
            Button { open(menu, group.hits.first?.setting) } label: {
                HStack(spacing: 7) {
                    MarkedText(text: menu.title, typed: typed)
                    Image(systemName: "chevron.forward").font(.caption2.weight(.semibold)).accessibilityHidden(true)
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(here ? Palette.accent : Palette.muted)
                // 44 pt tall to a finger; what is over the first row's top stays the row's.
                .padding(EdgeInsets(top: 16, leading: 14, bottom: 6, trailing: 14))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, -10)
            .accessibilityLabel(menu.title)
            .accessibilityHint(SettingsMenus.menuHint)
            .accessibilityAddTraits(here ? [.isHeader, .isSelected] : .isHeader)
        } else {
            Text(mac)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.muted)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// What a search found last. The settings' words are split once and not at every letter typed; and while the same is typed and the
/// same settings are here, the same rows stand, so none goes from under the finger that turns its switch.
final class SettingsSearchKept {
    private var search: SettingsSearch?
    private var last: (typed: String, settings: [SettingsMenus.Setting], hits: [SettingsSearch.Hit], groups: [SettingsSearch.Group])?

    func hits(_ entries: [SettingsSearch.Entry], typed: String) -> [SettingsSearch.Hit] { look(entries, typed).hits }
    func groups(_ entries: [SettingsSearch.Entry], typed: String) -> [SettingsSearch.Group] { look(entries, typed).groups }

    private func look(_ entries: [SettingsSearch.Entry], _ typed: String) -> (hits: [SettingsSearch.Hit], groups: [SettingsSearch.Group]) {
        let settings = entries.map(\.setting)
        if let last, last.typed == typed, last.settings == settings { return (last.hits, last.groups) }
        if search?.entries != entries { search = SettingsSearch(entries) }
        let hits = search?.hits(typed) ?? [], groups = search?.groups(typed) ?? []
        last = (typed, settings, hits, groups)
        return (hits, groups)
    }
}

// MARK: - A row's name

/// What is typed in the search over the list of menus, for the rows it finds.
struct SettingsSought: Equatable {
    let typed: String
    /// The names of the settings found that have the Mac's name in them, as they are read: each with that name's marks
    /// (SettingsSearch.naming).
    let named: [String: String]

    init(typed: String, found: [SettingsSearch.Group]) {
        self.typed = typed
        named = Dictionary(found.flatMap(\.hits).filter { $0.entry.shown != $0.entry.title }.map { ($0.entry.shown, $0.entry.title) }) { $1 }
    }
}

private struct SettingsSoughtKey: EnvironmentKey {
    static let defaultValue: SettingsSought? = nil
}

extension EnvironmentValues {
    var settingsSought: SettingsSought? {
        get { self[SettingsSoughtKey.self] }
        set { self[SettingsSoughtKey.self] = newValue }
    }
}

/// A setting's name in its row, what was typed marked in it where the search found the row.
struct RowName: View {
    let text: String
    @Environment(\.settingsSought) private var sought

    init(_ text: String) { self.text = text }

    var body: some View {
        if let sought { MarkedText(text: sought.named[text] ?? text, typed: sought.typed) } else { Text(text) }
    }
}

// MARK: - The field and the marks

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
                .typedOnLaptopKeyboard()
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

/// Words with what was typed marked in them (SettingsSearch.marks), the marks round the Mac's name left out.
struct MarkedText: View {
    let text: String
    let typed: String
    /// The first alone, in a line that may be cut: its "…" is drawn as what it stands for, and was marked with a word out of sight.
    var once = false

    var body: some View { Text(marked) }

    private var marked: AttributedString {
        var out = AttributedString(), at = text.startIndex
        for range in SettingsSearch.marks(text, typed).prefix(once ? 1 : .max) {
            var found = AttributedString(SettingsSearch.shown(text[range]))
            found.backgroundColor = Palette.accent.opacity(0.26)
            out += AttributedString(SettingsSearch.shown(text[at..<range.lowerBound])) + found
            at = range.upperBound
        }
        return out + AttributedString(SettingsSearch.shown(text[at...]))
    }
}
