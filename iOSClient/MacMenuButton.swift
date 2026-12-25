import SwiftUI
import UIKit

/// The bars' Menus button (docs/menu-bar-plan.md §7.5): the Mac's menus of the streamed app (the
/// Desktop's: the frontmost app's) as a pull-down, whenever the Mac sent menus
/// (`MacMenuState.hasMenus`): in the landscape bar and an iPad's portrait window bar right after the
/// thumbnails, which give way to it in a narrow window (DuoPosture.barRoom), and on a phone held
/// upright at the end of the thumbnails' row
/// (`PhonePortraitLayout.menus`). The iPad's own menu bar shows the same menus on iPadOS 26
/// (SillAppDelegate); this is the way in everywhere else, on iPhone, on the Duo's outer display,
/// before iPadOS 26, and with the bar hidden.
///
/// The look is the bar's own BarButton, only drawn; the touch, the menu and VoiceOver belong to a
/// clear UIKit button over it (`MacMenuTrigger`). UIKit rather than SwiftUI's `Menu`, which has no
/// lazy element and no callback when a submenu opens: every Mac menu would have to be fetched ahead,
/// each validated by the app on the Mac, a round trip each, at every change of the tree. The UIKit
/// pull-down runs the same deferred elements as the iPad's bar (MacMenuElements).
struct MacMenuButton: View {
    @ObservedObject var client: StreamClient
    let width: CGFloat
    let height: CGFloat
    var radius: CGFloat = 16
    var iconSize: CGFloat = 22
    var spacing: CGFloat = 4
    /// The symbol in a box this tall, as the bar's other buttons draw theirs, so the words are level.
    var iconBox: CGFloat? = nil
    /// Opening the pull-down puts the drawer, the Settings panel and a thumbnail's lights away: one
    /// thing open at a time. (While the Aa ruler is open the button is faded out and takes no touch.)
    let onOpen: () -> Void
    /// The pull-down went: what opening it put away comes back (the keyboard the Settings panel had
    /// taken down, StreamScreen's `menusClosed`).
    var onClose: () -> Void = {}
    /// The landscape bar's Spotlight where the bar has no room for its own button (DuoPosture.spotlightPlace `.menus`):
    /// the pull-down's first item, ⌘Space on the Mac; nil for none.
    var spotlight: (() -> Void)? = nil

    /// The pull-down shows: the button is drawn open (the accent), as the bar's buttons are.
    @State private var open = false

    /// The SF Symbol, where the system has it (SF Symbols 4); the plain menu glyph otherwise.
    static let symbol: String = UIImage(systemName: "filemenu.and.selection") != nil ? "filemenu.and.selection" : "menubar.rectangle"

    var body: some View {
        BarButton(open: open, width: width, height: height, radius: radius, accessibilityLabel: "", action: {}) {
            VStack(spacing: spacing) {
                Image(systemName: Self.symbol)
                    .font(.system(size: iconSize))
                    .foregroundStyle(open ? Palette.accent : Palette.text)
                    .frame(height: iconBox)
                Text("Menus")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(open ? Palette.accent : Palette.barLabel)
                    .lineLimit(1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .overlay {
            MacMenuTrigger(client: client, open: $open, onOpen: onOpen, onClose: onClose, spotlight: spotlight)
                .frame(width: width, height: height)
        }
        // The first-run tour's bar card lights it wherever it is drawn, and only then (TourPolicy):
        // nothing drawn, nothing hit-tested.
        .tourTarget(.menus)
    }
}

/// The clear UIKit button over the Menus button's look: `showsMenuAsPrimaryAction`, its menu the
/// Mac's top level (MacMenuElements, without the bar's identifiers), replaced whenever the top level
/// changes, and the accessible element, "‹App› menus".
struct MacMenuTrigger: UIViewRepresentable {
    @ObservedObject var client: StreamClient
    @Binding var open: Bool
    let onOpen: () -> Void
    let onClose: () -> Void
    var spotlight: (() -> Void)? = nil

    final class Coordinator {
        /// The top level the button's menu was last built from, and whether Spotlight led it.
        var built: MacMenuState.Top?
        var builtSpotlight = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MacMenuTriggerButton {
        let button = MacMenuTriggerButton(type: .custom)
        button.showsMenuAsPrimaryAction = true
        // The Mac's order, top to bottom, whichever way the menu opens: UIKit's automatic order
        // turns a menu that opens upward (the portrait bars, low on the screen) upside down, which
        // would put Help first and a File menu's Quit before its New.
        button.preferredMenuElementOrder = .fixed
        button.backgroundColor = .clear
        button.isAccessibilityElement = true
        button.accessibilityTraits = .button
        update(button, context: context)
        #if DEBUG
        button.openFromLaunchArguments(client: client)
        #endif
        return button
    }

    func updateUIView(_ button: MacMenuTriggerButton, context: Context) {
        update(button, context: context)
    }

    private func update(_ button: MacMenuTriggerButton, context: Context) {
        let binding = $open
        let onOpen = self.onOpen, onClose = self.onClose
        button.onOpenChange = { isOpen in
            // After the view update that UIKit's callback may land in.
            DispatchQueue.main.async {
                binding.wrappedValue = isOpen
                if isOpen { onOpen() } else { onClose() }
            }
        }
        button.accessibilityLabel = String(localized: "\(client.menus.app ?? String(localized: "Mac")) menus")
        let top = client.menus.top
        guard context.coordinator.built != top || context.coordinator.builtSpotlight != (spotlight != nil) else { return }
        context.coordinator.built = top
        context.coordinator.builtSpotlight = spotlight != nil
        button.menu = UIMenu(children: Self.spotlightSection(spotlight) + MacMenuElements.topMenus(client, barIdentifiers: false))
    }

    /// Spotlight as the pull-down's first item, in a section of its own above the Mac's menus; nothing without it.
    static func spotlightSection(_ spotlight: (() -> Void)?) -> [UIMenuElement] {
        guard let spotlight else { return [] }
        let item = UIAction(title: String(localized: "Spotlight"), image: UIImage(systemName: Spotlight.symbol)) { _ in spotlight() }
        return [UIMenu(options: .displayInline, children: [item])]
    }
}

/// Reports when its pull-down shows and goes (UIButton is its own context-menu interaction's
/// delegate).
final class MacMenuTriggerButton: UIButton {
    var onOpenChange: ((Bool) -> Void)?

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                         willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                         animator: UIContextMenuInteractionAnimating?) {
        super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
        onOpenChange?(true)
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                         willEndFor configuration: UIContextMenuConfiguration,
                                         animator: UIContextMenuInteractionAnimating?) {
        super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
        onOpenChange?(false)
    }

    #if DEBUG
    /// The harness opens the pull-down once per launch, on the Menus button showing by then: a
    /// layout change (a rotation, the harness's fake screen turning upright under the keyboard) makes
    /// the bar, and its button, anew.
    private static var opened = false
    private static weak var current: MacMenuTriggerButton?

    /// `-SillMenusOpen 1`: the pull-down opens after launch, as a tap would open it
    /// (`performPrimaryAction`, iOS 17.4). `-SillMenusOpen 'File'` or `'Code/Settings'`: it opens on
    /// that menu's own items instead, each level fetched on the way as a tap on it would, so a
    /// photo shows what a tap on File shows (a headless run cannot tap); only on the mock's menus or
    /// the test app's through a test host (`StreamClient.menuHarnessRefusal`). `-SillMenusAt <s>`
    /// opens it `s` seconds after the button first shows instead of 0.8, and `-SillMenusCloseAfter
    /// <s>` dismisses it `s` seconds after it opened, as a tap outside it would.
    func openFromLaunchArguments(client: StreamClient) {
        let defaults = UserDefaults.standard
        Self.current = self
        guard !Self.opened, let raw = defaults.string(forKey: "SillMenusOpen"), !raw.isEmpty, raw != "0" else { return }
        Self.opened = true
        let at = defaults.double(forKey: "SillMenusAt") > 0 ? defaults.double(forKey: "SillMenusAt") : 0.8
        let closeAfter = defaults.double(forKey: "SillMenusCloseAfter")
        func dismissLater() {
            guard closeAfter > 0 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + closeAfter) {
                print("menus: harness: the pull-down dismissed")
                Self.current?.contextMenuInteraction?.dismissMenu()
            }
        }
        let path = raw == "1" ? [] : raw.split(separator: "/").map { String($0) }
        func open(after delay: Double) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak client] in
                guard let client else { return }
                guard let button = Self.current, let window = button.window, client.menus.version != nil else { open(after: 0.25); return }
                guard #available(iOS 17.4, *) else { print("menus: harness: -SillMenusOpen needs iOS 17.4"); return }
                // What a finger on the button's centre would reach: this button, unless something
                // drawn over it takes the touch (the harness cannot tap; this is the hit test a tap runs).
                let centre = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: window)
                let hit = window.hitTest(centre, with: nil)
                print("menus: harness: a tap on the Menus button's centre reaches "
                      + (hit === button ? "the button" : hit.map { "a \(type(of: $0))" } ?? "nothing"))
                if path.isEmpty {
                    print("menus: harness: opening the pull-down")
                    button.performPrimaryAction()
                    dismissLater()
                    return
                }
                if let why = client.menuHarnessRefusal {
                    print("menus: harness: -SillMenusOpen \(path.joined(separator: "/")) refused: \(why)")
                    return
                }
                client.resolveMenuPath(path) { [weak button, weak client] found in
                    guard let button, let client else { return }
                    guard let found, found.row.kind == .submenu else { print("menus: harness: no menu at \(path.joined(separator: " › "))"); return }
                    print("menus: harness: opening the pull-down on \(path.joined(separator: " › "))")
                    button.menu = UIMenu(title: found.row.title,
                                         children: [MacMenuElements.deferred(for: found.row, topLevelVersion: found.topLevelVersion, client: client)])
                    button.performPrimaryAction()
                    dismissLater()
                }
            }
        }
        open(after: at)
    }
    #endif
}
