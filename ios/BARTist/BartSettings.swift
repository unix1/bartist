import Foundation

enum BartSettings {
    static let widgetKind = "BARTistDepartures"
    static let urlScheme = "bartist"
    static let appGroupID = "group.app.bartist"
    static let colorTrainsKey = "bartist.colorTrains"
    static let sharedDefaults = UserDefaults(suiteName: appGroupID) ?? .standard

    private static let stationKey = "bartist.station"

    static var colorTrains: Bool {
        if sharedDefaults.object(forKey: colorTrainsKey) == nil { return true }
        return sharedDefaults.bool(forKey: colorTrainsKey)
    }

    static func loadSelectedStation() -> String {
        let arguments = ProcessInfo.processInfo.arguments
        if let flag = arguments.firstIndex(of: "-bartist.station"),
           arguments.indices.contains(flag + 1) {
            return arguments[flag + 1]
        }
        return UserDefaults.standard.string(forKey: stationKey) ?? BartAPI.defaultStation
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
}
