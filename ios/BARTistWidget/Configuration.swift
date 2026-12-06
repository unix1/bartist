import AppIntents
import SwiftUI
import WidgetKit

struct DeparturesConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Departures"
    static var description = IntentDescription("Upcoming trains for one station and direction.")

    @Parameter(title: "Station")
    var station: StationEntity?

    @Parameter(title: "Direction")
    var direction: DirectionEntity?

    @Parameter(title: "Lines")
    var lines: [LineEntity]?

    @Parameter(title: "Appearance", default: .system)
    var appearance: WidgetAppearance

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$station) \(\.$direction)") {
            \.$lines
            \.$appearance
        }
    }

    var stationCode: String {
        station?.id ?? BartAPI.defaultStation
    }

    var stationName: String {
        station?.name ?? stationCode
    }

    var travelDirection: TravelDirection {
        direction.flatMap { TravelDirection(rawValue: $0.id) } ?? .south
    }

    var selectedColors: Set<String> {
        Set((lines ?? []).map { $0.id.uppercased() })
    }

    var pageKey: String {
        let colors = selectedColors.sorted().joined(separator: ",")
        return "\(stationCode)|\(travelDirection.rawValue)|\(colors)"
    }
}

enum WidgetAppearance: String, AppEnum {
    case system
    case light
    case dark

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Appearance"

    static var caseDisplayRepresentations: [WidgetAppearance: DisplayRepresentation] = [
        .system: "System",
        .light: "Light",
        .dark: "Dark",
    ]

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct StationEntity: AppEntity, Identifiable, Hashable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Station"
    static var defaultQuery = StationEntityQuery()

    var id: String
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(id)")
    }

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    init(_ station: Station) {
        id = station.code
        name = station.name
    }
}

struct StationEntityQuery: EntityStringQuery {
    func entities(for identifiers: [StationEntity.ID]) async throws -> [StationEntity] {
        let stations = (try? await BartAPI.loadStations()) ?? []
        let byCode = Dictionary(uniqueKeysWithValues: stations.map { ($0.code, StationEntity($0)) })
        return identifiers.map { id in
            byCode[id] ?? StationEntity(id: id, name: id)
        }
    }

    func suggestedEntities() async throws -> [StationEntity] {
        try await BartAPI.loadStations().map(StationEntity.init)
    }

    func entities(matching string: String) async throws -> [StationEntity] {
        let needle = string.lowercased()
        return try await suggestedEntities().filter {
            $0.name.lowercased().contains(needle) || $0.id.lowercased().contains(needle)
        }
    }

    func defaultResult() async -> StationEntity? {
        let stations = (try? await suggestedEntities()) ?? []
        return stations.first { $0.id == BartAPI.defaultStation } ?? stations.first
    }
}

struct DirectionEntity: AppEntity, Identifiable, Hashable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Direction"
    static var defaultQuery = DirectionEntityQuery()

    var id: String
    var title: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }

    static let north = DirectionEntity(id: TravelDirection.north.rawValue, title: TravelDirection.north.title)
    static let south = DirectionEntity(id: TravelDirection.south.rawValue, title: TravelDirection.south.title)

    static func entity(for direction: TravelDirection) -> DirectionEntity {
        direction == .north ? .north : .south
    }
}

struct DirectionEntityQuery: EntityQuery {
    @IntentParameterDependency<DeparturesConfigurationIntent>(\.$station)
    var configuration

    func entities(for identifiers: [DirectionEntity.ID]) async throws -> [DirectionEntity] {
        [DirectionEntity.north, DirectionEntity.south].filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [DirectionEntity] {
        let all = [DirectionEntity.north, DirectionEntity.south]
        guard let code = configuration?.station.id else { return all }
        let available = (try? await BartAPI.loadDirections(code: code)) ?? TravelDirection.allCases
        return all.filter { entity in
            available.contains { $0.rawValue == entity.id }
        }
    }

    func defaultResult() async -> DirectionEntity? {
        let suggested = (try? await suggestedEntities()) ?? []
        return suggested.first { $0.id == TravelDirection.south.rawValue } ?? suggested.first ?? .south
    }
}

struct LineEntity: AppEntity, Identifiable, Hashable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Line"
    static var defaultQuery = LineEntityQuery()

    var id: String
    var title: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }

    init(id: String, title: String) {
        self.id = id
        self.title = title
    }

    init(_ line: BartLine) {
        id = line.color
        title = line.title
    }
}

struct LineEntityQuery: EntityQuery {
    @IntentParameterDependency<DeparturesConfigurationIntent>(\.$station, \.$direction)
    var configuration

    func entities(for identifiers: [LineEntity.ID]) async throws -> [LineEntity] {
        identifiers.map { LineEntity(BartLine(color: $0.uppercased())) }
    }

    func suggestedEntities() async throws -> [LineEntity] {
        guard let configuration else {
            return BartAPI.allLines.map(LineEntity.init)
        }
        let direction = TravelDirection(rawValue: configuration.direction.id) ?? .south
        let lines = (try? await BartAPI.loadLines(code: configuration.station.id, direction: direction)) ?? BartAPI.allLines
        return lines.map(LineEntity.init)
    }
}
