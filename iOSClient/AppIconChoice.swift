import Foundation

/// The Home Screen icon of Sill for iPhone and iPad, the person's choice in Settings, beside the app's version
/// (Noah, 2026-11-18; docs/app-icons-plan.md). Every icon is compiled into the app, an Icon Composer document
/// in Packaging/ that the system draws in Liquid Glass: iOS changes an app's icon only to one its bundle
/// declares (`UIApplication.setAlternateIconName`), so a choice is one of these cases, never a picture from
/// anywhere else. Settings shows them in categories (Noah, 2026-11-18: "when we eventually have a UI for
/// selecting icons, let's have categories that you scroll through ideally"), `Category`'s, in its order, and
/// each category's icons in this enum's order:
///
/// - Sill: `original`, design/AppIcon.svg's iMac with the iPad tilted in front, `Packaging/AppIcon.icon`, the
///   app's primary icon (ASSETCATALOG_COMPILER_APPICON_NAME, Sill for Mac's too): what a new install shows,
///   and first in Settings, one tap away in any session. Settings is a session's, so with no Mac to connect to
///   the icon stays as it is, the way back included (docs/app-icons-plan.md, "Defaults taken for Noah to
///   confirm").
/// - Community, each credited to its author by GitHub login: `community`, grub-basket's first design from
///   pull request #386, a window lifted out of a Mac into an iPhone on its side; `community2`, their second
///   from #386, an iPhone held open with a Mac and its keyboard on its screen; `windowsill`, joannou's from
///   #430, a Mac's window lit green at night with a cat sitting on its sill, looking in.
/// - Devices, Retro and Playful, Sill's own (Noah, 2026-11-18: "Love the other icons"; the design closest to
///   Apple's own left out of this release, by his word): `ipadDesktop`, an iPad whose screen is a Mac's menu
///   bar and Dock; `laptopFold`, the iPhone Duo half open with the window above the fold and keys below;
///   `glassPhone`, a phone of clear glass with the window inside; `retroBlue` and `retroSunshine`, a computer
///   of the late 1990s with a pocket player in front, in Sill's periwinkle and in yellow (the computer redrawn
///   and the player kept, as he asked of the first pair); `houseplant`, the window on a sill beside a potted
///   plant; `pointAndTouch`, a pointer and a touch landing on the window.
///
/// Each is an alternate icon (ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES lists them in this order) but the
/// original. A later icon is one more case, its category, its document, its preview (Scripts/app-icon-previews.sh)
/// and its name in the project's alternates; Tests/checks/app-icon says which of
/// them is missing. Sill for Mac keeps the original alone: macOS has no alternate icons for an app like it,
/// and a signed app's own icon changes only by writing into its bundle. Its menu bar icon matches this choice (issue
/// #495): a Mac hears the raw value (`AppIconNow`), so a case's name never changes, and a later icon needs its drawing
/// there (MenuBarIcon and StatusGlyph; Tests/checks/menu-bar-icon says when it is missing).
///
/// iOS keeps the alternate's name across launches and updates (`UIApplication.alternateIconName`). A name this
/// build does not ship reads as the original, which iOS shows then, and choosing the original clears it. Each
/// change is the person's own tap, which iOS confirms with its alert; nothing here changes the icon by itself.
/// App Review: the rule is the last sentence of guideline 2.3.8 (an app's icons, alternate ones included, alike
/// enough not to confuse), with the Human Interface Guidelines' alternate app icons (each one closely related to
/// the app, with its dark, clear and tinted looks); 4.6, which had a rule for alternate icons, is omitted from
/// the guidelines now, so the tap and the way back are good practice kept, not a rule (docs/app-icons-plan.md,
/// "App Review").
///
/// Pure: Foundation only, checked in Tests/checks/app-icon.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case original
    case community
    case community2
    case windowsill
    case ipadDesktop
    case laptopFold
    case glassPhone
    case retroBlue
    case retroSunshine
    case houseplant
    case pointAndTouch

    var id: String { rawValue }

    /// What a new install shows, and what a name this build does not know reads as: the primary icon.
    static let standard = AppIconChoice.original

    /// Settings' categories, in their order, each a row of its icons that scrolls sideways when they do not fit.
    enum Category: String, CaseIterable, Identifiable {
        case sill
        case community
        case devices
        case retro
        case playful

        var id: String { rawValue }

        /// The category's word, over its icons.
        var title: String {
            switch self {
            case .sill: return "Sill"
            case .community: return String(localized: "Community")
            case .devices: return String(localized: "Devices")
            case .retro: return String(localized: "Retro")
            case .playful: return String(localized: "Playful")
            }
        }

        /// Its icons, in Settings' order.
        var choices: [AppIconChoice] { AppIconChoice.allCases.filter { $0.category == self } }
    }

    /// The category it shows in.
    var category: Category {
        switch self {
        case .original: return .sill
        case .community, .community2, .windowsill: return .community
        case .ipadDesktop, .laptopFold, .glassPhone: return .devices
        case .retroBlue, .retroSunshine: return .retro
        case .houseplant, .pointAndTouch: return .playful
        }
    }

    /// The icon's name in the build, its document's in Packaging (`<iconName>.icon`) and the name iOS knows it by.
    var iconName: String {
        switch self {
        case .original: return "AppIcon"
        case .community: return "AppIconCommunity"
        case .community2: return "AppIconCommunity2"
        case .windowsill: return "AppIconWindowsill"
        case .ipadDesktop: return "AppIconIPadDesktop"
        case .laptopFold: return "AppIconLaptopFold"
        case .glassPhone: return "AppIconGlassPhone"
        case .retroBlue: return "AppIconRetroBlue"
        case .retroSunshine: return "AppIconRetroSunshine"
        case .houseplant: return "AppIconHouseplant"
        case .pointAndTouch: return "AppIconPointAndTouch"
        }
    }

    /// What `UIApplication.setAlternateIconName` takes for it: nil for the primary icon (the original), the
    /// icon's name for an alternate.
    var alternateIconName: String? { self == Self.standard ? nil : iconName }

    /// The alternates, in Settings' order: exactly what the project's ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES
    /// lists (Tests/checks/app-icon reads it), so each one can be set and none ships unseen.
    static var alternateIconNames: [String] { allCases.compactMap(\.alternateIconName) }

    /// The image set in Assets.xcassets that Settings shows it with: its document as the system draws it in its
    /// Default look, rendered by Scripts/app-icon-previews.sh. Only the Default look: an app cannot read the Home
    /// Screen's look, nor, while Sill's own screens are dark, whether the device is in Dark Mode (the screen's traits
    /// stayed light and the window scene's dark in both modes: the harness's photos of 2026-11-29).
    var previewImageName: String { iconName + "Preview" }

    /// Who made it, by GitHub login, for its credit; nil for Sill's own.
    var author: String? {
        switch self {
        case .community, .community2: return "grub-basket"
        case .windowsill: return "joannou"
        case .original, .ipadDesktop, .laptopFold, .glassPhone, .retroBlue, .retroSunshine, .houseplant,
             .pointAndTouch: return nil
        }
    }

    /// Settings' word for it, under its picture.
    var title: String {
        switch self {
        case .original: return String(localized: "Original")
        case .community: return String(localized: "Lifted")
        case .community2: return String(localized: "Mac in Hand")
        case .windowsill: return String(localized: "Windowsill")
        case .ipadDesktop: return String(localized: "iPad Desktop")
        case .laptopFold: return String(localized: "Laptop Fold")
        case .glassPhone: return String(localized: "Glass Phone")
        case .retroBlue: return String(localized: "Sill Blue")
        case .retroSunshine: return String(localized: "Sunshine")
        case .houseplant: return String(localized: "Houseplant")
        case .pointAndTouch: return String(localized: "Point and Touch")
        }
    }

    /// The credit under its word, "by grub-basket"; nil for Sill's own.
    var credit: String? { author.map { String(localized: "by \($0)") } }

    /// VoiceOver's words for it: "Original icon", "Lifted icon, by grub-basket".
    var spoken: String {
        author.map { String(localized: "\(title) icon, by \($0)") } ?? String(localized: "\(title) icon")
    }

    // MARK: Which icon shows, and what a tap asks of iOS

    /// The choice the Home Screen shows, from iOS's alternate icon name (nil: the primary). A name none of these
    /// choices has (an icon a later build added and this one lacks, or a test build's) reads as the original:
    /// iOS shows the primary icon when the alternate is not in the bundle.
    static func current(alternateIconName name: String?) -> AppIconChoice {
        guard let name else { return standard }
        return allCases.first { $0.alternateIconName == name } ?? standard
    }

    /// What a tap on a choice asks of iOS.
    enum Request: Equatable {
        /// Nothing: that icon is set already (no call, no alert).
        case none
        /// `setAlternateIconName` with this name (nil: the primary icon).
        case set(String?)
    }

    /// What a tap on `choice` asks of iOS while its alternate icon name is `name`: nothing when that very icon is
    /// set, else its name. Judged against the name itself, not the choice it reads as, so Original clears a name
    /// this build does not ship.
    static func request(_ choice: AppIconChoice, from name: String?) -> Request {
        choice.alternateIconName == name ? .none : .set(choice.alternateIconName)
    }

    /// Whether Settings shows the App Icon group: only where iOS can change this app's icon
    /// (`UIApplication.supportsAlternateIcons`, false when the bundle declares no alternate) and there is more
    /// than one icon to choose from.
    static func offered(supportsAlternateIcons: Bool) -> Bool {
        supportsAlternateIcons && allCases.count > 1
    }

    // MARK: Words

    enum Copy {
        /// The group's title, over the categories.
        static let title = String(localized: "App Icon")

        /// Under the categories: what the choice changes, and the way back, here while a Mac is connected
        /// (Settings is a session's), never "always".
        static func footnote(device: String) -> String {
            String(localized: "The icon Sill shows on this \(device)’s Home Screen. You can switch back to \(AppIconChoice.standard.title) here whenever you’re connected to a Mac.")
        }

        /// A tile's hint for VoiceOver: what choosing it does, or that it shows already.
        static func hint(selected: Bool) -> String {
            selected ? String(localized: "Sill’s icon now.") : String(localized: "Changes Sill’s icon on the Home Screen to this one.")
        }

        /// Under the categories, orange, when iOS did not change the icon.
        static let failed = String(localized: "Sill’s icon didn’t change. Try again in a moment.")
    }
}
