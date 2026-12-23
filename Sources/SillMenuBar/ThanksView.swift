import SwiftUI

/// Settings › General's Sponsors and Contributors… (issue #154): the sponsors by the name they show on GitHub and how
/// many more sponsor privately, then Sill's maker and the contributors with what each brought, every name a link to
/// the person's GitHub page in the browser. The list is `Thanks` (Thanks.swift), built in and the same as the site's contribute
/// page (Tests/checks/thanks): nothing is fetched. A sheet over the Settings window, closed by Done (Return).
struct ThanksView: View {
    /// Closes the sheet (nil in a preview, which shows no Done).
    var done: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            // A sheet on the Mac shows no navigation title: the page's own, over the list.
            Text(Thanks.Copy.pageTitle)
                .font(.title2.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .accessibilityAddTraits(.isHeader)
            Form {
                Section {
                    Text(Thanks.Copy.intro)
                }
                Section {
                    ForEach(Thanks.sponsors, id: \.login) { person in
                        name(person)
                    }
                    if let line = Thanks.Copy.privateLine(Thanks.privateSponsors) {
                        Text(line).foregroundStyle(.secondary)
                    }
                } header: {
                    Text(Thanks.Copy.sponsorsHeader)
                } footer: {
                    Footnote(Thanks.Copy.sponsorsFootnote(asOf: Thanks.asOf))
                }
                Section {
                    // Sill's maker first, with his one line (Noah, 2026-12-21).
                    VStack(alignment: .leading, spacing: 2) {
                        name(Thanks.maker)
                        Text(Thanks.Copy.makerLine)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(Thanks.contributors, id: \.person.login) { contributor in
                        VStack(alignment: .leading, spacing: 2) {
                            name(contributor.person)
                            Text(Thanks.workLine(contributor.work))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } header: {
                    Text(Thanks.Copy.contributorsHeader)
                } footer: {
                    Footnote(Thanks.Copy.contributorsFootnote)
                }
            }
            .formStyle(.grouped)
            if let done {
                Divider()
                HStack {
                    Spacer()
                    Button("Done", action: done).keyboardShortcut(.defaultAction)
                }
                .padding(12)
            }
        }
    }

    /// A name that opens the person's GitHub page, or plain text if the account could not make one (`Thanks.profile`).
    @ViewBuilder private func name(_ person: Thanks.Person) -> some View {
        if let url = Thanks.profile(person.login) {
            Link(person.name, destination: url)
                .help(url.absoluteString)
        } else {
            Text(person.name)
        }
    }
}
