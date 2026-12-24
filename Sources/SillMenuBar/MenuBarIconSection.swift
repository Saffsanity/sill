import AppKit
import SwiftUI

/// The menu bar icon (issue #495, MenuBarIcon): a switch, on by default, that matches it to the app icon of the iPhone or
/// iPad that connected last, with the drawing on show and whose it is under it; off, the picker of every drawing in its
/// place. Drawn alone in the previews in each state.
struct MenuBarIconSection: View {
    @Binding var follows: Bool
    @Binding var chosen: MenuBarIcon?
    let shown: MenuBarIcon
    /// The name the last device said, and its name on this Mac.
    let said: String?
    let device: String?

    var body: some View {
        Section {
            Toggle(MenuBarIcon.Copy.follows, isOn: $follows)
            if follows {
                LabeledContent(MenuBarIcon.Copy.now) {
                    HStack(spacing: 6) {
                        Self.picture(shown)
                        // Whose it is only while the drawing is the device's own.
                        Text(MenuBarIcon.Copy.showing(shown, from: said.flatMap(MenuBarIcon.init(rawValue:)) == nil ? nil : device))
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                Picker(MenuBarIcon.Copy.choose, selection: Binding(get: { shown }, set: { chosen = $0 })) {
                    ForEach(MenuBarIcon.allCases) { icon in
                        Label { Text(icon.title) } icon: { Self.picture(icon) }.tag(icon)
                    }
                }
            }
        } footer: {
            Footnote(MenuBarIcon.Copy.footnote(follows: follows, said: said))
        }
    }

    /// The drawing as the menu bar has it while nothing is connected, in the words' own colour.
    private static func picture(_ icon: MenuBarIcon) -> some View {
        Image(nsImage: StatusGlyph.image(.idle, icon: icon))
            .renderingMode(.template)
            .accessibilityHidden(true)
    }
}
