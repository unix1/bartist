import Foundation

enum BartAPI {
    static let defaultStation = "12TH"
    static let widgetKind = "BARTistDepartures"
    static let urlScheme = "bartist"
    static let appGroupID = "group.app.bartist"
    static let colorTrainsKey = "bartist.colorTrains"
    static let sharedDefaults = UserDefaults(suiteName: appGroupID) ?? .standard

    static var colorTrains: Bool {
        if sharedDefaults.object(forKey: colorTrainsKey) == nil { return true }
        return sharedDefaults.bool(forKey: colorTrainsKey)
    }

    private static let apiKey = "MW9S-E7SL-26DU-VV8V"
    private static let apiBase = URL(string: "https://api.bart.gov/api/")!
    private static let stationKey = "bartist.station"
    private static let stationsCacheKey = "bartist.stations"
    private static let routesCacheKey = "bartist.routes"
    private static let stationRoutesCacheKey = "bartist.stationRoutes"
    private static let stationsCacheMs: TimeInterval = 24 * 60 * 60
    static let allLines: [BartLine] = [
        "BLUE", "GREEN", "ORANGE", "RED", "YELLOW", "BEIGE", "PURPLE",
    ].map { BartLine(color: $0) }

    static func formatArrival(_ minutes: String) -> String {
        minutes == "Leaving" ? "leaving now" : "in \(minutes) min"
    }

    static func formatCompactArrival(_ minutes: String) -> String {
        minutes == "Leaving" ? "now" : "\(minutes) min"
    }

    static func loadSelectedStation() -> String {
        let arguments = ProcessInfo.processInfo.arguments
        if let flag = arguments.firstIndex(of: "-bartist.station"),
           arguments.indices.contains(flag + 1) {
            return arguments[flag + 1]
        }
        return UserDefaults.standard.string(forKey: stationKey) ?? defaultStation
    }

    static func saveSelectedStation(_ code: String) {
        UserDefaults.standard.set(code, forKey: stationKey)
    }

    static func migrateSharedSettings() {
        #if WIDGET_EXTENSION
        return
        #else
        if sharedDefaults.object(forKey: colorTrainsKey) == nil,
           UserDefaults.standard.object(forKey: colorTrainsKey) != nil {
            sharedDefaults.set(UserDefaults.standard.bool(forKey: colorTrainsKey), forKey: colorTrainsKey)
        }
        #endif
    }

    static func stationURL(code: String) -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = "station"
        components.path = "/\(code.uppercased())"
        return components.url!
    }

    static func stationCode(from url: URL) -> String? {
        guard url.scheme == urlScheme, url.host == "station" else { return nil }
        let code = url.path.split(separator: "/").first.map(String.init)?.uppercased() ?? ""
        return code.isEmpty ? nil : code
    }

    static func loadStations() async throws -> [Station] {
        if let cache = readStationsCache(),
           Date().timeIntervalSince1970 - cache.fetchedAt < stationsCacheMs {
            return cache.stations
        }

        do {
            let data = try await bartGet("stn.aspx", ["cmd": "stns"])
            let stations = try parseStations(from: data)
            writeStationsCache(stations)
            return stations
        } catch {
            if let cache = readStationsCache(), !cache.stations.isEmpty {
                return cache.stations
            }
            throw error
        }
    }

    static func loadDepartures(code: String) async throws -> [Destination] {
        let data = try await bartGet("etd.aspx", ["cmd": "etd", "orig": code])
        return try parseDepartures(from: data)
    }

    static func loadAllDepartures(code: String, direction: TravelDirection) async throws -> [Departure] {
        let data = try await bartGet("etd.aspx", [
            "cmd": "etd",
            "orig": code,
            "dir": direction.apiValue,
        ])
        return try parseAllDepartures(from: data)
    }

    static func loadDirections(code: String) async throws -> [TravelDirection] {
        let routes = try await loadStationRoutes(code: code)
        return directions(from: routes)
    }

    static func loadLines(code: String, direction: TravelDirection) async throws -> [BartLine] {
        let catalog = try await loadRouteColors()
        let routes = try await loadStationRoutes(code: code)
        let ids = direction == .north ? routes.north : routes.south
        let lines = lines(forRouteIDs: ids, colorsByRouteID: catalog)
        return lines.isEmpty ? allLines : lines
    }

    static func parseStations(from data: Data) throws -> [Station] {
        let decoded = try JSONDecoder().decode(StationsResponse.self, from: data)
        return decoded.root.stations.station.map {
            Station(name: $0.name, code: $0.abbr)
        }
    }

    static func parseDepartures(from data: Data) throws -> [Destination] {
        let decoded = try JSONDecoder().decode(DeparturesResponse.self, from: data)
        let station = decoded.root.station.first
        // BART sometimes repeats the same destination abbreviation in `etd`.
        // Group those rows so ForEach ids stay unique.
        var order: [String] = []
        var grouped: [String: Destination] = [:]
        for etd in station?.etd ?? [] {
            let code = etd.abbreviation
            if grouped[code] == nil {
                order.append(code)
                grouped[code] = Destination(name: etd.destination, code: code, trains: [])
            }
            grouped[code]!.trains.append(
                contentsOf: etd.estimate.map {
                    Train(
                        minutes: $0.minutes,
                        length: $0.length,
                        color: $0.color ?? "",
                        direction: $0.direction ?? ""
                    )
                }
            )
        }
        return order.compactMap { code in
            guard var destination = grouped[code] else { return nil }
            destination.trains = soonestTrains(destination.trains)
            return destination
        }
    }

    static func parseAllDepartures(from data: Data) throws -> [Departure] {
        let decoded = try JSONDecoder().decode(DeparturesResponse.self, from: data)
        let station = decoded.root.station.first
        var items: [Departure] = []
        for etd in station?.etd ?? [] {
            for estimate in etd.estimate {
                items.append(
                    Departure(
                        destinationCode: etd.abbreviation,
                        minutes: estimate.minutes,
                        length: estimate.length,
                        color: estimate.color ?? "",
                        direction: estimate.direction ?? ""
                    )
                )
            }
        }
        return uniqueSorted(items)
    }

    static func parseRouteColors(from data: Data) throws -> [String: String] {
        let decoded = try JSONDecoder().decode(RoutesResponse.self, from: data)
        var catalog: [String: String] = [:]
        for route in decoded.root.routes.route {
            let color = route.color.uppercased()
            catalog[route.routeID] = color
            catalog[route.number] = color
        }
        return catalog
    }

    static func parseStationRoutes(from data: Data) throws -> StationRoutes {
        let decoded = try JSONDecoder().decode(StationInfoResponse.self, from: data)
        let station = decoded.root.stations.station.first
        return StationRoutes(
            north: station?.north_routes?.route ?? [],
            south: station?.south_routes?.route ?? []
        )
    }

    static func directions(from routes: StationRoutes) -> [TravelDirection] {
        var dirs: [TravelDirection] = []
        if !routes.north.isEmpty { dirs.append(.north) }
        if !routes.south.isEmpty { dirs.append(.south) }
        return dirs.isEmpty ? TravelDirection.allCases : dirs
    }

    static func lines(forRouteIDs ids: [String], colorsByRouteID: [String: String]) -> [BartLine] {
        var seen: Set<String> = []
        var result: [BartLine] = []
        for id in ids {
            let stripped = id.replacingOccurrences(of: "ROUTE ", with: "", options: .caseInsensitive)
            guard let color = colorsByRouteID[id] ?? colorsByRouteID[stripped] else { continue }
            let key = color.uppercased()
            if seen.insert(key).inserted {
                result.append(BartLine(color: key))
            }
        }
        return result
    }

    static func filterDepartures(_ items: [Departure], colors: Set<String>) -> [Departure] {
        let sorted = uniqueSorted(items)
        let wanted = Set(colors.map { $0.uppercased() }.filter { !$0.isEmpty })
        guard !wanted.isEmpty else { return sorted }
        return sorted.filter { wanted.contains($0.color.uppercased()) }
    }

    static func page(_ items: [Departure], offset: Int, count: Int) -> DeparturePage {
        let count = max(1, count)
        let total = items.count
        guard total > 0 else {
            return DeparturePage(items: [], offset: 0, hasPrev: false, hasNext: false)
        }
        let lastStart = total <= count ? 0 : count * ((total - 1) / count)
        let start = min(max(0, offset), lastStart)
        let end = min(start + count, total)
        return DeparturePage(
            items: Array(items[start..<end]),
            offset: start,
            hasPrev: start > 0,
            hasNext: end < total
        )
    }

    // Merged duplicates arrive out of order (and can exceed BART’s usual 3 estimates).
    private static func soonestTrains(_ trains: [Train]) -> [Train] {
        var seen: Set<Train> = []
        return trains
            .sorted { arrivalMinutes($0.minutes) < arrivalMinutes($1.minutes) }
            .filter { seen.insert($0).inserted }
            .prefix(3)
            .map { $0 }
    }

    private static func uniqueSorted(_ items: [Departure]) -> [Departure] {
        var seen: Set<Departure> = []
        return items
            .sorted { arrivalMinutes($0.minutes) < arrivalMinutes($1.minutes) }
            .filter { seen.insert($0).inserted }
    }

    private static func arrivalMinutes(_ minutes: String) -> Int {
        minutes == "Leaving" ? 0 : Int(minutes) ?? Int.max
    }

    private static func loadRouteColors() async throws -> [String: String] {
        if let cache = readRoutesCache(),
           Date().timeIntervalSince1970 - cache.fetchedAt < stationsCacheMs {
            return cache.colors
        }
        do {
            let data = try await bartGet("route.aspx", ["cmd": "routes"])
            let colors = try parseRouteColors(from: data)
            writeRoutesCache(colors)
            return colors
        } catch {
            if let cache = readRoutesCache(), !cache.colors.isEmpty {
                return cache.colors
            }
            throw error
        }
    }

    private static func loadStationRoutes(code: String) async throws -> StationRoutes {
        if let cache = readStationRoutesCache()?[code],
           Date().timeIntervalSince1970 - cache.fetchedAt < stationsCacheMs {
            return cache.routes
        }
        do {
            let data = try await bartGet("stn.aspx", ["cmd": "stninfo", "orig": code])
            let routes = try parseStationRoutes(from: data)
            writeStationRoutesCache(code: code, routes: routes)
            return routes
        } catch {
            if let cache = readStationRoutesCache()?[code] {
                return cache.routes
            }
            throw error
        }
    }

    private static func bartGet(_ path: String, _ params: [String: String]) async throws -> Data {
        var components = URLComponents(url: apiBase.appending(path: path), resolvingAgainstBaseURL: false)!
        var items = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "json", value: "y"),
        ]
        items.append(contentsOf: params.map { URLQueryItem(name: $0.key, value: $0.value) })
        components.queryItems = items

        guard let url = components.url else {
            throw URLError(.badURL)
        }

        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private static func readStationsCache() -> StationsCache? {
        guard let data = UserDefaults.standard.data(forKey: stationsCacheKey) else {
            return nil
        }
        return try? JSONDecoder().decode(StationsCache.self, from: data)
    }

    private static func writeStationsCache(_ stations: [Station]) {
        let cache = StationsCache(fetchedAt: Date().timeIntervalSince1970, stations: stations)
        if let data = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(data, forKey: stationsCacheKey)
        }
    }

    private static func readRoutesCache() -> RoutesCache? {
        guard let data = UserDefaults.standard.data(forKey: routesCacheKey) else {
            return nil
        }
        return try? JSONDecoder().decode(RoutesCache.self, from: data)
    }

    private static func writeRoutesCache(_ colors: [String: String]) {
        let cache = RoutesCache(fetchedAt: Date().timeIntervalSince1970, colors: colors)
        if let data = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(data, forKey: routesCacheKey)
        }
    }

    private static func readStationRoutesCache() -> [String: StationRoutesEntry]? {
        guard let data = UserDefaults.standard.data(forKey: stationRoutesCacheKey) else {
            return nil
        }
        return try? JSONDecoder().decode([String: StationRoutesEntry].self, from: data)
    }

    private static func writeStationRoutesCache(code: String, routes: StationRoutes) {
        var all = readStationRoutesCache() ?? [:]
        all[code] = StationRoutesEntry(fetchedAt: Date().timeIntervalSince1970, routes: routes)
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: stationRoutesCacheKey)
        }
    }
}

enum TravelDirection: String, CaseIterable, Codable, Hashable {
    case north
    case south

    var apiValue: String { self == .north ? "n" : "s" }

    var title: String {
        switch self {
        case .north: "North"
        case .south: "South"
        }
    }

    var abbreviation: String {
        switch self {
        case .north: "N"
        case .south: "S"
        }
    }
}

struct BartLine: Hashable, Identifiable, Codable {
    var color: String
    var id: String { color }

    var title: String {
        switch color.uppercased() {
        case "WHITE", "BEIGE": "Beige"
        case "GRAY", "GREY": "Grey"
        default: color.capitalized
        }
    }
}

struct Station: Codable, Hashable, Identifiable {
    var name: String
    var code: String
    var id: String { code }
}

struct Destination: Hashable, Identifiable {
    var name: String
    var code: String
    var trains: [Train]
    var id: String { code }
}

struct Train: Hashable {
    var minutes: String
    var length: String
    var color: String = ""
    var direction: String = ""
}

struct Departure: Hashable, Codable {
    var destinationCode: String
    var minutes: String
    var length: String
    var color: String
    var direction: String
}

struct DeparturePage: Equatable {
    var items: [Departure]
    var offset: Int
    var hasPrev: Bool
    var hasNext: Bool
}

struct StationRoutes: Codable, Equatable {
    var north: [String]
    var south: [String]
}

private struct StationsCache: Codable {
    var fetchedAt: TimeInterval
    var stations: [Station]
}

private struct RoutesCache: Codable {
    var fetchedAt: TimeInterval
    var colors: [String: String]
}

private struct StationRoutesEntry: Codable {
    var fetchedAt: TimeInterval
    var routes: StationRoutes
}

private struct FlexibleArray<T: Decodable>: Decodable {
    var values: [T]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            values = []
        } else if let one = try? container.decode(T.self) {
            values = [one]
        } else {
            values = try container.decode([T].self)
        }
    }
}

private struct StationsResponse: Decodable {
    var root: Root
    struct Root: Decodable {
        var stations: Stations
    }
    struct Stations: Decodable {
        var station: [StationDTO]
        enum CodingKeys: String, CodingKey { case station }
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            station = try container.decode(FlexibleArray<StationDTO>.self, forKey: .station).values
        }
    }
    struct StationDTO: Decodable {
        var name: String
        var abbr: String
    }
}

private struct DeparturesResponse: Decodable {
    var root: Root
    struct Root: Decodable {
        var station: [StationETD]
        enum CodingKeys: String, CodingKey { case station }
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            station = try container.decodeIfPresent(FlexibleArray<StationETD>.self, forKey: .station)?.values ?? []
        }
    }
    struct StationETD: Decodable {
        var etd: [ETD]
        enum CodingKeys: String, CodingKey { case etd }
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            etd = try container.decodeIfPresent(FlexibleArray<ETD>.self, forKey: .etd)?.values ?? []
        }
    }
    struct ETD: Decodable {
        var destination: String
        var abbreviation: String
        var estimate: [Estimate]
        enum CodingKeys: String, CodingKey { case destination, abbreviation, estimate }
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            destination = try container.decode(String.self, forKey: .destination)
            abbreviation = try container.decode(String.self, forKey: .abbreviation)
            estimate = try container.decodeIfPresent(FlexibleArray<Estimate>.self, forKey: .estimate)?.values ?? []
        }
    }
    struct Estimate: Decodable {
        var minutes: String
        var length: String
        var color: String?
        var direction: String?
    }
}

private struct RoutesResponse: Decodable {
    var root: Root
    struct Root: Decodable {
        var routes: Routes
    }
    struct Routes: Decodable {
        var route: [RouteDTO]
        enum CodingKeys: String, CodingKey { case route }
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            route = try container.decodeIfPresent(FlexibleArray<RouteDTO>.self, forKey: .route)?.values ?? []
        }
    }
    struct RouteDTO: Decodable {
        var routeID: String
        var number: String
        var color: String
    }
}

private struct StationInfoResponse: Decodable {
    var root: Root
    struct Root: Decodable {
        var stations: Stations
    }
    struct Stations: Decodable {
        var station: [StationInfoDTO]
        enum CodingKeys: String, CodingKey { case station }
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            station = try container.decodeIfPresent(FlexibleArray<StationInfoDTO>.self, forKey: .station)?.values ?? []
        }
    }
    struct StationInfoDTO: Decodable {
        var north_routes: RouteList?
        var south_routes: RouteList?
    }
    struct RouteList: Decodable {
        var route: [String]
        enum CodingKeys: String, CodingKey { case route }
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            route = try container.decodeIfPresent(FlexibleArray<String>.self, forKey: .route)?.values ?? []
        }
    }
}
