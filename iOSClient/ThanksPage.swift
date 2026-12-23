import SwiftUI

/// The thank-you page (issue #154), from Settings' Sponsors and Contributors row: the sponsors by the name they show on
/// GitHub and how many more sponsor privately, then Sill's maker (`Thanks.maker`) and the contributors with what each
/// brought, every name opening the person's GitHub page in the browser. The list is `Thanks`
/// (Sources/SillMenuBar/Thanks.swift), built in, the same as the site's contribute page (Tests/checks/thanks), the maker
/// apart: nothing is fetched. No tip link (docs/LAYOUT.md: tip links never in the
/// iOS app). A sheet of its own over the Settings pane, dark as the app, closed by Done or a swipe down.
struct ThanksPage: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                List {
                    Section {
                        Text(Thanks.Copy.intro)
                            .foregroundStyle(Palette.text)
                    }
                    Section {
                        ForEach(Thanks.sponsors, id: \.login) { person in
                            name(person)
                        }
                        if let line = Thanks.Copy.privateLine(Thanks.privateSponsors) {
                            Text(line).foregroundStyle(Palette.muted)
                        }
                    } header: {
                        Text(Thanks.Copy.sponsorsHeader)
                    } footer: {
                        Text(Thanks.Copy.sponsorsFootnote(asOf: Thanks.asOf))
                    }
                    Section {
                        // Sill's maker first, with his one line (Noah, 2026-12-21).
                        name(Thanks.maker, under: Thanks.Copy.makerLine)
                            .id(Self.makerRowID)
                        ForEach(Thanks.contributors, id: \.person.login) { contributor in
                            name(contributor.person, under: Thanks.workLine(contributor.work))
                        }
                    } header: {
                        Text(Thanks.Copy.contributorsHeader)
                    } footer: {
                        Text(Thanks.Copy.contributorsFootnote)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .background(Palette.bar)
                .navigationTitle(Thanks.Copy.pageTitle)
                .navigationBarTitleDisplayMode(.inline)
                #if DEBUG
                // DEBUG `-SillThanks 2`: the page opens at the Contributors, Sill's maker first, for a harness photo.
                .onAppear { if UserDefaults.standard.integer(forKey: "SillThanks") == 2 { reader.scrollTo(Self.makerRowID, anchor: .top) } }
                #endif
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Palette.accent)
        .preferredColorScheme(.dark)
    }

    /// The maker's row, where `-SillThanks 2` scrolls.
    private static let makerRowID = "maker"

    /// A name that opens the person's GitHub page (the browser, through the environment's openURL), with what they
    /// brought under it for a contributor. As plain text if the account could not make a page (`Thanks.profile`).
    @ViewBuilder private func name(_ person: Thanks.Person, under: String? = nil) -> some View {
        let label = VStack(alignment: .leading, spacing: 2) {
            Text(person.name)
                .foregroundStyle(Thanks.profile(person.login) == nil ? Palette.text : Palette.accent)
            if let under {
                Text(under)
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        if let url = Thanks.profile(person.login) {
            Link(destination: url) { label }
                .accessibilityHint("Opens \(person.name)’s GitHub page")
        } else {
            label
        }
    }
}
