import AppIntents
import SwiftUI
import WidgetKit

// The four widgets' forms, what each asks QuickWidget for, and which view draws it. Every timeline is one entry that never
// ends: the app asks for another when something changed. Only while the shelf cannot be read yet, after a restart of the
// device and before its first unlock, does one ask again by itself.

struct QuickEntry<Content>: TimelineEntry {
    let date = Date()
    var content: Content
    var shelf: QuickOpen.Shelf?
    var icons: [String: UIImage] = [:]

    func timeline(waits: Bool) -> Timeline<Self> { Timeline(entries: [self], policy: waits ? .after(date.addingTimeInterval(15 * 60)) : .never) }
}

/// The look iOS gives now, handed to QuickWidgetViews.
private struct Painted<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode
    let shelf: QuickOpen.Shelf?
    let icons: [String: UIImage]
    @ViewBuilder let content: (QuickWidgetPaint) -> Content

    var body: some View {
        let paint = QuickWidgetPaint(dark: scheme == .dark, own: mode == .fullColor, icons: icons, link: { QuickWidget.link($0, on: shelf) })
        content(paint).containerBackground(for: .widget) { paint.colours.background }
    }
}

// MARK: - One Mac: the square one, and the Lock Screen's

struct MacWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Mac"
    static let description = IntentDescription("Opens Sill straight to a Mac you paired.")

    @Parameter(title: "Mac") var mac: MacEntity?
    @Parameter(title: "Open", optionsProvider: Places()) var place: PlaceEntity?

    /// What there is to open on the Mac chosen above.
    struct Places: DynamicOptionsProvider {
        @IntentParameterDependency<MacWidgetIntent>(\.$mac) var form
        func results() async throws -> [PlaceEntity] { PlaceEntity.offered(on: form?.mac.id) }
        func defaultResult() async -> PlaceEntity? { PlaceEntity(place: .desktop) }
    }
}

struct MacProvider: AppIntentTimelineProvider {
    typealias Entry = QuickEntry<QuickWidget.Face>

    func placeholder(in context: Context) -> Entry { Entry(content: QuickWidget.waiting) }
    func snapshot(for form: MacWidgetIntent, in context: Context) async -> Entry { entry(form).0 }
    func timeline(for form: MacWidgetIntent, in context: Context) async -> Timeline<Entry> {
        let (entry, waits) = entry(form)
        return entry.timeline(waits: waits)
    }

    private func entry(_ form: MacWidgetIntent) -> (Entry, waits: Bool) {
        let (shelf, waits) = Shelf.read()
        let face = waits ? QuickWidget.waiting : QuickWidget.face(QuickWidget.mac(form.mac?.id, on: shelf), form.place?.place ?? .desktop)
        var apps: [QuickOpen.App] = []
        if case .app(let app) = face.mark { apps = [app] }
        return (Entry(content: face, shelf: shelf, icons: Shelf.icons(apps)), waits)
    }
}

struct MacWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: QuickWidget.Kind.mac, intent: MacWidgetIntent.self, provider: MacProvider()) { entry in
            Painted(shelf: entry.shelf, icons: entry.icons) { MacWidgetView(face: entry.content, paint: $0) }
        }
        .configurationDisplayName("Mac")
        .description("Opens Sill straight to a Mac you paired.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct MacWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let face: QuickWidget.Face
    let paint: QuickWidgetPaint

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: QuickRound(face: face)
            case .accessoryRectangular: QuickLine(face: face)
            case .accessoryInline: Label(face.name, systemImage: face.symbol).privacySensitive()
            default: QuickSquare(face: face, paint: paint)
            }
        }
        .widgetURL(paint.link(face.request))
    }
}

// MARK: - A Mac and its apps, and places first

struct MacAppsIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "A Mac and Its Apps"
    static let description = IntentDescription("Four apps on a Mac, each one tap.")

    @Parameter(title: "Mac") var mac: MacEntity?
    @Parameter(title: "Apps", default: .favorites) var apps: AppsChoice
}

struct MacPlacesIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Places First"
    static let description = IntentDescription("The Desktop, the Virtual Desktop and two apps, each one tap.")

    @Parameter(title: "Mac") var mac: MacEntity?
    @Parameter(title: "Apps", default: .favorites) var apps: AppsChoice
}

/// The same form for both, read for either's row.
private func rowEntry(_ row: (QuickOpen.Shelf?) -> QuickWidget.Row) -> (QuickEntry<QuickWidget.Row>, waits: Bool) {
    let (shelf, waits) = Shelf.read()
    let content = waits ? QuickWidget.Row(head: QuickWidget.waiting, tiles: [], hint: String(localized: "Tap to open Sill.")) : row(shelf)
    let apps = content.tiles.compactMap { tile -> QuickOpen.App? in if case .app(let app) = tile.picture { return app } else { return nil } }
    return (QuickEntry(content: content, shelf: shelf, icons: Shelf.icons(apps)), waits)
}

private let rowPlaceholder = QuickEntry(content: QuickWidget.Row(head: QuickWidget.waiting, tiles: [], hint: " "))

struct MacAppsProvider: AppIntentTimelineProvider {
    typealias Entry = QuickEntry<QuickWidget.Row>

    func placeholder(in context: Context) -> Entry { rowPlaceholder }
    func snapshot(for form: MacAppsIntent, in context: Context) async -> Entry { entry(form).0 }
    func timeline(for form: MacAppsIntent, in context: Context) async -> Timeline<Entry> {
        let (entry, waits) = entry(form)
        return entry.timeline(waits: waits)
    }
    private func entry(_ form: MacAppsIntent) -> (Entry, waits: Bool) {
        rowEntry { QuickWidget.apps(on: QuickWidget.mac(form.mac?.id, on: $0), form.apps.choice) }
    }
}

struct MacPlacesProvider: AppIntentTimelineProvider {
    typealias Entry = QuickEntry<QuickWidget.Row>

    func placeholder(in context: Context) -> Entry { rowPlaceholder }
    func snapshot(for form: MacPlacesIntent, in context: Context) async -> Entry { entry(form).0 }
    func timeline(for form: MacPlacesIntent, in context: Context) async -> Timeline<Entry> {
        let (entry, waits) = entry(form)
        return entry.timeline(waits: waits)
    }
    private func entry(_ form: MacPlacesIntent) -> (Entry, waits: Bool) {
        rowEntry { QuickWidget.places(on: QuickWidget.mac(form.mac?.id, on: $0), form.apps.choice) }
    }
}

struct MacAppsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: QuickWidget.Kind.apps, intent: MacAppsIntent.self, provider: MacAppsProvider()) { entry in
            Painted(shelf: entry.shelf, icons: entry.icons) { QuickRow(row: entry.content, paint: $0).widgetURL($0.link(entry.content.head.request)) }
        }
        .configurationDisplayName("A Mac and Its Apps")
        .description("Four apps on a Mac, each one tap.")
        .supportedFamilies([.systemMedium])
    }
}

struct MacPlacesWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: QuickWidget.Kind.places, intent: MacPlacesIntent.self, provider: MacPlacesProvider()) { entry in
            Painted(shelf: entry.shelf, icons: entry.icons) { QuickRow(row: entry.content, paint: $0).widgetURL($0.link(entry.content.head.request)) }
        }
        .configurationDisplayName("Places First")
        .description("The Desktop, the Virtual Desktop and two apps, each one tap.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: - Several Macs

struct MacsIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Several Macs"
    static let description = IntentDescription("Up to four Macs, each one tap.")

    @Parameter(title: "Macs", size: 4) var macs: [MacEntity]?
}

struct MacsProvider: AppIntentTimelineProvider {
    typealias Entry = QuickEntry<[QuickWidget.Face]>

    func placeholder(in context: Context) -> Entry { Entry(content: [QuickWidget.waiting]) }
    func snapshot(for form: MacsIntent, in context: Context) async -> Entry { entry(form).0 }
    func timeline(for form: MacsIntent, in context: Context) async -> Timeline<Entry> {
        let (entry, waits) = entry(form)
        return entry.timeline(waits: waits)
    }
    private func entry(_ form: MacsIntent) -> (Entry, waits: Bool) {
        let (shelf, waits) = Shelf.read()
        return (Entry(content: waits ? [QuickWidget.waiting] : QuickWidget.macs((form.macs ?? []).map(\.id), on: shelf), shelf: shelf), waits)
    }
}

struct MacsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: QuickWidget.Kind.macs, intent: MacsIntent.self, provider: MacsProvider()) { entry in
            Painted(shelf: entry.shelf, icons: [:]) { paint in
                Group {
                    if entry.content.isEmpty {
                        QuickRow(row: QuickWidget.apps(on: nil, .favorites), paint: paint).padding(16)
                    } else {
                        QuickMacs(faces: entry.content, paint: paint).padding(12)
                    }
                }
                // Between the Macs: the first of them.
                .widgetURL(paint.link(entry.content.first?.request))
            }
        }
        .configurationDisplayName("Several Macs")
        .description("Up to four Macs, each one tap.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}
