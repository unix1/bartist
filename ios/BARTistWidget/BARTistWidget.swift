import AppIntents
import SwiftUI
import WidgetKit

@main
struct BARTistWidgetBundle: WidgetBundle {
    var body: some Widget {
        DeparturesWidget()
    }
}

struct DeparturesWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: BartAPI.widgetKind,
            intent: DeparturesConfigurationIntent.self,
            provider: DeparturesProvider()
        ) { entry in
            DeparturesWidgetView(entry: entry)
        }
        .configurationDisplayName("Departures")
        .description("Trains for one station and direction.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .promptsForUserConfigurationIfAvailable()
        .containerBackgroundLocked()
    }
}

private extension WidgetConfiguration {
    func promptsForUserConfigurationIfAvailable() -> some WidgetConfiguration {
        if #available(iOS 18.0, *) {
            return promptsForUserConfiguration()
        } else {
            return self
        }
    }

    func containerBackgroundLocked() -> some WidgetConfiguration {
        if #available(iOS 18.0, *) {
            return containerBackgroundRemovable(false)
        } else {
            return self
        }
    }
}

struct DeparturesEntry: TimelineEntry {
    var date: Date
    var fetchedAt: Date
    var stationName: String
    var stationCode: String
    var direction: TravelDirection
    var trains: [Departure]
    var pageKey: String
    var status: String
    var appearance: WidgetAppearance = .system

    static let placeholder = DeparturesEntry(
        date: Date(),
        fetchedAt: Date(),
        stationName: "12th St. Oakland City Center",
        stationCode: "12TH",
        direction: .south,
        trains: [
            Departure(destinationCode: "DALY", minutes: "5", length: "10", color: "GREEN", direction: "South"),
            Departure(destinationCode: "SFIA", minutes: "8", length: "8", color: "YELLOW", direction: "South"),
            Departure(destinationCode: "DUBL", minutes: "12", length: "10", color: "BLUE", direction: "South"),
            Departure(destinationCode: "MLBR", minutes: "15", length: "8", color: "RED", direction: "South"),
            Departure(destinationCode: "DALY", minutes: "20", length: "10", color: "GREEN", direction: "South"),
            Departure(destinationCode: "RICH", minutes: "24", length: "8", color: "ORANGE", direction: "South"),
            Departure(destinationCode: "SFIA", minutes: "28", length: "10", color: "YELLOW", direction: "South"),
            Departure(destinationCode: "DUBL", minutes: "32", length: "10", color: "BLUE", direction: "South"),
            Departure(destinationCode: "MLBR", minutes: "36", length: "8", color: "RED", direction: "South"),
            Departure(destinationCode: "DALY", minutes: "40", length: "10", color: "GREEN", direction: "South"),
        ],
        pageKey: "placeholder",
        status: ""
    )
}

struct DeparturesProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> DeparturesEntry {
        .placeholder
    }

    func snapshot(for configuration: DeparturesConfigurationIntent, in context: Context) async -> DeparturesEntry {
        if context.isPreview {
            return .placeholder
        }
        return await loadEntry(for: configuration, allowCache: false)
    }

    func timeline(for configuration: DeparturesConfigurationIntent, in context: Context) async -> Timeline<DeparturesEntry> {
        let entry = await loadEntry(for: configuration, allowCache: true)
        let next = Date().addingTimeInterval(15 * 60)
        return Timeline(entries: [entry], policy: .after(next))
    }

    private func loadEntry(
        for configuration: DeparturesConfigurationIntent,
        allowCache: Bool
    ) async -> DeparturesEntry {
        let pageKey = configuration.pageKey
        if allowCache, WidgetTimelineCache.consumeSkipFetch(for: pageKey),
           var cached = WidgetTimelineCache.entry(for: pageKey) {
            cached.appearance = configuration.appearance
            return cached
        }

        do {
            let trains = BartAPI.filterDepartures(
                try await BartAPI.loadAllDepartures(
                    code: configuration.stationCode,
                    direction: configuration.travelDirection
                ),
                colors: configuration.selectedColors
            )
            var entry = DeparturesEntry(
                date: Date(),
                fetchedAt: Date(),
                stationName: configuration.stationName,
                stationCode: configuration.stationCode,
                direction: configuration.travelDirection,
                trains: trains,
                pageKey: pageKey,
                status: trains.isEmpty ? "No trains at this time." : ""
            )
            WidgetTimelineCache.save(entry)
            entry.appearance = configuration.appearance
            return entry
        } catch {
            if var cached = WidgetTimelineCache.entry(for: pageKey) {
                cached.appearance = configuration.appearance
                return cached
            }
            return DeparturesEntry(
                date: Date(),
                fetchedAt: Date(),
                stationName: configuration.stationName,
                stationCode: configuration.stationCode,
                direction: configuration.travelDirection,
                trains: [],
                pageKey: pageKey,
                status: "Could not load departures.",
                appearance: configuration.appearance
            )
        }
    }
}

struct DeparturesWidgetView: View {
    var entry: DeparturesEntry
    @Environment(\.widgetFamily) private var family
    private var scheme: ColorScheme? { entry.appearance.colorScheme }

    private var columns: Int {
        family == .systemSmall ? 2 : 5
    }

    private var pageSize: Int {
        columns * 2
    }

    private var chipRows: [[Departure]] {
        let items = slice.items
        guard !items.isEmpty else { return [] }
        return stride(from: 0, to: items.count, by: columns).map { start in
            Array(items[start..<min(start + columns, items.count)])
        }
    }

    private var slice: DeparturePage {
        BartAPI.page(
            entry.trains,
            offset: WidgetPageStore.offset(for: entry.pageKey),
            count: pageSize
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 4 : 8) {
            Link(destination: BartAPI.stationURL(code: entry.stationCode)) {
                header
            }
            .buttonStyle(.plain)
            trainRow
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.background(for: scheme))
        .containerBackground(Palette.background(for: scheme), for: .widget)
        .widgetURL(BartAPI.stationURL(code: entry.stationCode))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.stationName)
                .font(family == .systemSmall ? .subheadline.weight(.semibold) : .headline)
                .foregroundStyle(Palette.text(for: scheme))
                .lineLimit(1)
                .truncationMode(.tail)
            Text("\(entry.direction.title) as of \(entry.fetchedAt, style: .time)")
                .font(.caption)
                .foregroundStyle(Palette.muted(for: scheme))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.stationName), \(entry.direction.title), as of \(entry.fetchedAt, style: .time)")
        .accessibilityHint("Opens BARTist")
    }

    private var trainRow: some View {
        HStack(alignment: .center, spacing: 6) {
            Button(intent: RefreshDeparturesIntent()) {
                if slice.items.isEmpty {
                    Text(entry.status.isEmpty ? "No trains at this time." : entry.status)
                        .font(.caption)
                        .foregroundStyle(Palette.muted(for: scheme))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(chipRows.enumerated()), id: \.offset) { _, row in
                            HStack(spacing: 6) {
                                ForEach(Array(row.enumerated()), id: \.offset) { _, train in
                                    WidgetTrainChip(train: train, compact: true, scheme: scheme)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Refresh departures")

            if entry.trains.count > pageSize {
                VStack(spacing: 0) {
                    pageButton(
                        systemName: "chevron.up",
                        label: "Previous trains",
                        offset: slice.offset - pageSize,
                        enabled: slice.hasPrev
                    )
                    pageButton(
                        systemName: "chevron.down",
                        label: "Next trains",
                        offset: slice.offset + pageSize,
                        enabled: slice.hasNext
                    )
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func pageButton(systemName: String, label: String, offset: Int, enabled: Bool) -> some View {
        if enabled {
            Button(intent: PageDeparturesIntent(key: entry.pageKey, offset: offset)) {
                pageChevron(systemName, enabled: true)
            }
            .buttonStyle(.plain)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .accessibilityLabel(label)
        } else {
            pageChevron(systemName, enabled: false)
                .accessibilityHidden(true)
        }
    }

    private func pageChevron(_ systemName: String, enabled: Bool) -> some View {
        Image(systemName: systemName)
            .font(.caption.weight(.bold))
            .foregroundStyle(enabled ? Palette.blueDark(for: scheme) : Palette.muted(for: scheme).opacity(0.45))
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
    }
}

private struct WidgetTrainChip: View {
    let train: Departure
    var compact = false
    var scheme: ColorScheme?

    var body: some View {
        let showColor = BartAPI.colorTrains && !train.color.isEmpty
        let line = Palette.bartLine(train.color)
        HStack(spacing: 0) {
            if showColor {
                line.frame(width: 4)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(train.destinationCode)
                    .foregroundStyle(Palette.text(for: scheme))
                Text(BartAPI.formatCompactArrival(train.minutes))
                    .foregroundStyle(Palette.muted(for: scheme))
            }
            .font(compact ? .caption2 : .subheadline)
            .padding(.horizontal, compact ? 5 : 8)
            .padding(.vertical, compact ? 2 : 6)
        }
        .frame(maxHeight: .infinity)
        .background(Palette.card(for: scheme).overlay(showColor ? line.opacity(0.14) : Color.clear))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(train.destinationCode) \(BartAPI.formatArrival(train.minutes))")
    }
}

struct RefreshDeparturesIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh departures"
    static var isDiscoverable = false

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct PageDeparturesIntent: AppIntent {
    static var title: LocalizedStringResource = "More trains"
    static var isDiscoverable = false

    @Parameter(title: "Key")
    var key: String

    @Parameter(title: "Offset")
    var offset: Int

    init() {
        key = ""
        offset = 0
    }

    init(key: String, offset: Int) {
        self.key = key
        self.offset = offset
    }

    func perform() async throws -> some IntentResult {
        WidgetPageStore.setOffset(offset, for: key)
        WidgetTimelineCache.skipNextFetch(for: key)
        return .result()
    }
}

enum WidgetPageStore {
    private static func defaultsKey(_ key: String) -> String {
        "bartist.widget.page.\(key)"
    }

    static func offset(for key: String) -> Int {
        UserDefaults.standard.integer(forKey: defaultsKey(key))
    }

    static func setOffset(_ offset: Int, for key: String) {
        UserDefaults.standard.set(offset, forKey: defaultsKey(key))
    }
}

enum WidgetTimelineCache {
    private static func skipKey(_ key: String) -> String {
        "bartist.widget.skip.\(key)"
    }

    private static func payloadKey(_ key: String) -> String {
        "bartist.widget.payload.\(key)"
    }

    static func skipNextFetch(for key: String) {
        UserDefaults.standard.set(true, forKey: skipKey(key))
    }

    static func consumeSkipFetch(for key: String) -> Bool {
        let skip = UserDefaults.standard.bool(forKey: skipKey(key))
        UserDefaults.standard.set(false, forKey: skipKey(key))
        return skip
    }

    static func save(_ entry: DeparturesEntry) {
        let payload = CachedDepartures(entry: entry)
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: payloadKey(entry.pageKey))
        }
    }

    static func entry(for key: String) -> DeparturesEntry? {
        guard let data = UserDefaults.standard.data(forKey: payloadKey(key)),
              let payload = try? JSONDecoder().decode(CachedDepartures.self, from: data) else {
            return nil
        }
        return payload.entry(date: Date())
    }
}

private struct CachedDepartures: Codable {
    var fetchedAt: Date
    var stationName: String
    var stationCode: String
    var direction: String
    var trains: [Departure]
    var pageKey: String
    var status: String

    init(entry: DeparturesEntry) {
        fetchedAt = entry.fetchedAt
        stationName = entry.stationName
        stationCode = entry.stationCode
        direction = entry.direction.rawValue
        trains = entry.trains
        pageKey = entry.pageKey
        status = entry.status
    }

    func entry(date: Date) -> DeparturesEntry {
        DeparturesEntry(
            date: date,
            fetchedAt: fetchedAt,
            stationName: stationName,
            stationCode: stationCode,
            direction: TravelDirection(rawValue: direction) ?? .south,
            trains: trains,
            pageKey: pageKey,
            status: status
        )
    }
}
