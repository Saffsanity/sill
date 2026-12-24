import AppIntents
import SwiftUI
import WidgetKit

// MARK: - One Mac: Home Screen small, Lock Screen circular, rectangular and inline

struct MacWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Mac"
    static var description = IntentDescription("Opens Sill straight to a Mac you paired.")

    @Parameter(title: "Mac")
    var mac: MacEntity?

    @Parameter(title: "Open", default: .desktop)
    var open: OpenChoice
}

struct MacEntry: TimelineEntry {
    var date = Date()
    var tile: MacTile
}

struct MacProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> MacEntry {
        MacEntry(tile: MacTile(id: nil, name: "Mac", open: .desktop))
    }

    func snapshot(for configuration: MacWidgetIntent, in context: Context) async -> MacEntry {
        entry(configuration)
    }

    /// One entry, never refreshed on a clock: the app reloads the widgets when its saved Macs change.
    func timeline(for configuration: MacWidgetIntent, in context: Context) async -> Timeline<MacEntry> {
        Timeline(entries: [entry(configuration)], policy: .never)
    }

    private func entry(_ configuration: MacWidgetIntent) -> MacEntry {
        MacEntry(tile: MacTile.resolve(configuration.mac, open: configuration.open, saved: SharedMacs.read()) ?? .none)
    }
}

struct MacWidget: Widget {
    static let kind = "me.saffer.sill.mac"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: MacWidgetIntent.self, provider: MacProvider()) { entry in
            MacWidgetView(tile: entry.tile)
        }
        .configurationDisplayName("Mac")
        .description("Opens Sill straight to a Mac you paired.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct MacWidgetView: View {
    var tile: MacTile
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(tile.url)
            .containerBackground(for: .widget) { SillBackground() }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: tile.id == nil ? "plus" : tile.open.symbol)
                        .font(.system(size: 17, weight: .semibold))
                    Text(tile.name).font(.system(size: 9, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 4)
                }
            }
            .accessibilityElement(children: .combine)
        case .accessoryRectangular:
            HStack(spacing: 6) {
                Image(systemName: tile.id == nil ? "plus" : tile.open.symbol).font(.title3)
                VStack(alignment: .leading, spacing: 0) {
                    Text(tile.name).font(.headline).lineLimit(1)
                    Text(tile.id == nil ? "Sill" : tile.open.choice.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
        case .accessoryInline:
            Label(tile.name, systemImage: tile.id == nil ? "plus" : tile.open.symbol)
        default:
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: tile.id == nil ? "plus" : tile.open.symbol)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(.tint)
                Spacer(minLength: 0)
                Text(tile.name).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                Text(tile.id == nil ? "Sill" : tile.open.choice.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Several Macs: Home Screen medium

struct MacsWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Macs"
    static var description = IntentDescription("Opens Sill straight to one of the Macs you paired.")

    @Parameter(title: "Macs", size: 4)
    var macs: [MacEntity]?

    @Parameter(title: "Open", default: .desktop)
    var open: OpenChoice
}

struct MacsEntry: TimelineEntry {
    var date = Date()
    var tiles: [MacTile]
}

struct MacsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> MacsEntry {
        MacsEntry(tiles: [MacTile(id: nil, name: "Mac", open: .desktop)])
    }

    func snapshot(for configuration: MacsWidgetIntent, in context: Context) async -> MacsEntry {
        entry(configuration)
    }

    func timeline(for configuration: MacsWidgetIntent, in context: Context) async -> Timeline<MacsEntry> {
        Timeline(entries: [entry(configuration)], policy: .never)
    }

    /// The chosen Macs, at most four, under their current names; none chosen: the first four saved.
    private func entry(_ configuration: MacsWidgetIntent) -> MacsEntry {
        let saved = SharedMacs.read()
        let chosen = configuration.macs ?? []
        let tiles: [MacTile] = chosen.isEmpty
            ? saved.prefix(4).map { MacTile(id: $0.id, name: $0.name, open: configuration.open) }
            : chosen.prefix(4).compactMap { MacTile.resolve($0, open: configuration.open, saved: saved) }
        return MacsEntry(tiles: tiles.isEmpty ? [.none] : tiles)
    }
}

struct MacsWidget: Widget {
    static let kind = "me.saffer.sill.macs"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: MacsWidgetIntent.self, provider: MacsProvider()) { entry in
            MacsWidgetView(tiles: entry.tiles)
        }
        .configurationDisplayName("Macs")
        .description("Opens Sill straight to one of the Macs you paired.")
        .supportedFamilies([.systemMedium])
    }
}

struct MacsWidgetView: View {
    var tiles: [MacTile]

    var body: some View {
        let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(tiles, id: \.self) { tile in
                Link(destination: tile.url) {
                    HStack(spacing: 8) {
                        Image(systemName: tile.id == nil ? "plus" : tile.open.symbol)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(.tint)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(tile.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(tile.id == nil ? "Sill" : tile.open.choice.title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxHeight: .infinity)
        .widgetURL(tiles.first?.url ?? QuickOpen.appURL)
        .containerBackground(for: .widget) { SillBackground() }
    }
}

/// Sill's look behind a widget: the system's own grouped background, as Sill's screens use.
struct SillBackground: View {
    var body: some View { Color(uiColor: .secondarySystemBackground) }
}
