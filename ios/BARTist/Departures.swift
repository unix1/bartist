import Foundation

enum ArrivalText {
    static func display(_ minutes: String) -> String {
        minutes == "Leaving" ? "leaving now" : "in \(minutes) min"
    }

    static func compact(_ minutes: String) -> String {
        minutes == "Leaving" ? "now" : "\(minutes) min"
    }
}

struct DeparturePage: Equatable {
    var items: [Departure]
    var offset: Int
    var hasPrev: Bool
    var hasNext: Bool
}

extension Array where Element == Departure {
    func filtered(byColors colors: Set<String>) -> [Departure] {
        let sorted = sortedByArrival()
        let wanted = Set(colors.map { $0.uppercased() }.filter { !$0.isEmpty })
        guard !wanted.isEmpty else { return sorted }
        return sorted.filter { wanted.contains($0.color.uppercased()) }
    }

    func page(offset: Int, count: Int) -> DeparturePage {
        let count = Swift.max(1, count)
        let total = self.count
        guard total > 0 else {
            return DeparturePage(items: [], offset: 0, hasPrev: false, hasNext: false)
        }
        let lastStart = total <= count ? 0 : count * ((total - 1) / count)
        let start = Swift.min(Swift.max(0, offset), lastStart)
        let end = Swift.min(start + count, total)
        return DeparturePage(
            items: Array(self[start..<end]),
            offset: start,
            hasPrev: start > 0,
            hasNext: end < total
        )
    }

    func sortedByArrival() -> [Departure] {
        var seen: Set<Departure> = []
        return sorted { arrivalMinutes($0.minutes) < arrivalMinutes($1.minutes) }
            .filter { seen.insert($0).inserted }
    }
}

private func arrivalMinutes(_ minutes: String) -> Int {
    minutes == "Leaving" ? 0 : Int(minutes) ?? Int.max
}
