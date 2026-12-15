import AppIntents
import SwiftUI
import WidgetKit

// The Control Center control (iOS 18 and later; absent on iOS 17): one button that opens Sill straight to a saved
// Mac. From Control Center it also goes on the Action button and the Lock Screen's corners.

@available(iOS 18.0, *)
struct OpenMacControlConfiguration: ControlConfigurationIntent {
    static var title: LocalizedStringResource = "Open a Mac"

    @Parameter(title: "Mac")
    var mac: MacEntity?

    @Parameter(title: "Open", default: .desktop)
    var open: OpenChoice
}

/// The button's action: Sill opened at the Mac's link (QuickOpen.url), through the system's own URL intent.
@available(iOS 18.0, *)
struct OpenMacIntent: AppIntent {
    static var title: LocalizedStringResource = "Open a Mac in Sill"
    static var isDiscoverable = false

    @Parameter(title: "Mac")
    var mac: MacEntity?

    @Parameter(title: "Open", default: .desktop)
    var open: OpenChoice

    init() {}

    init(mac: MacEntity?, open: OpenChoice) {
        self.mac = mac
        self.open = open
    }

    func perform() async throws -> some IntentResult & OpensIntent {
        let tile = MacTile.resolve(mac, open: open, saved: SharedMacs.read()) ?? .none
        return .result(opensIntent: OpenURLIntent(tile.url))
    }
}

@available(iOS 18.0, *)
struct OpenMacControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: OpenMacControlConfiguration) -> MacTile {
        MacTile.resolve(configuration.mac, open: configuration.open, saved: SharedMacs.read())
            ?? MacTile(id: nil, name: "Mac", open: configuration.open)
    }

    func currentValue(configuration: OpenMacControlConfiguration) async throws -> MacTile {
        MacTile.resolve(configuration.mac, open: configuration.open, saved: SharedMacs.read()) ?? .none
    }
}

@available(iOS 18.0, *)
struct OpenMacControl: ControlWidget {
    static let kind = "me.saffer.sill.open-mac"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: OpenMacControlProvider()) { tile in
            ControlWidgetButton(action: OpenMacIntent(mac: tile.id.map { MacEntity(id: $0, name: tile.name) }, open: tile.open)) {
                Label(tile.name, systemImage: tile.id == nil ? "plus" : tile.open.symbol)
            }
        }
        .displayName("Open a Mac")
        .description("Opens Sill straight to a Mac you paired.")
        .promptsForUserConfiguration()
    }
}
