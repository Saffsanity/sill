import AppIntents
import SwiftUI
import WidgetKit

// The Control Center button (iOS 18 and later): a Mac and what to open on it, one button for each. The same one goes on the
// Action button and in the Lock Screen's corners. What a press does is OpenMacIntent's, inside Sill.

@available(iOS 18.0, *)
struct OpenMacControlIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Open a Mac"
    static let description = IntentDescription("Opens Sill straight to a Mac you paired.")

    @Parameter(title: "Mac") var mac: MacEntity?
    @Parameter(title: "Open", optionsProvider: Places()) var place: PlaceEntity?

    struct Places: DynamicOptionsProvider {
        @IntentParameterDependency<OpenMacControlIntent>(\.$mac) var form
        func results() async throws -> [PlaceEntity] { PlaceEntity.offered(on: form?.mac.id) }
        func defaultResult() async -> PlaceEntity? { PlaceEntity(place: .desktop) }
    }
}

@available(iOS 18.0, *)
struct OpenMacControl: ControlWidget {
    struct Value {
        var face: QuickWidget.Face
        var word: String
    }

    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: OpenMacControlIntent) -> Value { value(configuration) }
        func currentValue(configuration: OpenMacControlIntent) async throws -> Value { value(configuration) }

        private func value(_ form: OpenMacControlIntent) -> Value {
            let (shelf, waits) = Shelf.read()
            let mac = QuickWidget.mac(form.mac?.id, on: shelf), place = form.place?.place ?? .desktop
            return Value(face: waits ? QuickWidget.waiting : QuickWidget.face(mac, place), word: QuickWidget.word(mac.map { ($0.id, place) }))
        }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: QuickWidget.Kind.control, provider: Provider()) { value in
            ControlWidgetButton(action: OpenMacIntent(word: value.word)) {
                Label(value.face.name, systemImage: value.face.symbol)
            } actionLabel: { _ in
                Label(value.face.detail, systemImage: value.face.symbol)
            }
        }
        .displayName("Open a Mac")
        .description("Opens Sill straight to a Mac you paired.")
        .promptsForUserConfiguration()
    }
}
