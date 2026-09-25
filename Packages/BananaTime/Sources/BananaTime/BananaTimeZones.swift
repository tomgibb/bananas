import Foundation

struct BananaTimeZone: Equatable {
    let title: String
    /// Empty string means Local (`TimeZone.current`).
    let identifier: String
    let tag: Int

    var timeZone: TimeZone {
        if identifier.isEmpty {
            return .current
        }
        return TimeZone(identifier: identifier) ?? .current
    }
}

enum BananaTimeZones {
    static let all: [BananaTimeZone] = [
        BananaTimeZone(title: "Local", identifier: "", tag: 0),
        BananaTimeZone(title: "Honolulu", identifier: "Pacific/Honolulu", tag: 1),
        BananaTimeZone(title: "Anchorage", identifier: "America/Anchorage", tag: 2),
        BananaTimeZone(title: "Los Angeles", identifier: "America/Los_Angeles", tag: 3),
        BananaTimeZone(title: "Denver", identifier: "America/Denver", tag: 4),
        BananaTimeZone(title: "Chicago", identifier: "America/Chicago", tag: 5),
        BananaTimeZone(title: "New York", identifier: "America/New_York", tag: 6),
        BananaTimeZone(title: "London", identifier: "Europe/London", tag: 7),
        BananaTimeZone(title: "Paris", identifier: "Europe/Paris", tag: 8),
        BananaTimeZone(title: "Berlin", identifier: "Europe/Berlin", tag: 9),
        BananaTimeZone(title: "Cairo", identifier: "Africa/Cairo", tag: 10),
        BananaTimeZone(title: "Dubai", identifier: "Asia/Dubai", tag: 11),
        BananaTimeZone(title: "Mumbai", identifier: "Asia/Kolkata", tag: 12),
        BananaTimeZone(title: "Singapore", identifier: "Asia/Singapore", tag: 13),
        BananaTimeZone(title: "Tokyo", identifier: "Asia/Tokyo", tag: 14),
        BananaTimeZone(title: "Sydney", identifier: "Australia/Sydney", tag: 15),
        BananaTimeZone(title: "Auckland", identifier: "Pacific/Auckland", tag: 16),
    ]

    static func zone(forIdentifier identifier: String?) -> BananaTimeZone {
        let id = identifier ?? ""
        return all.first { $0.identifier == id } ?? all[0]
    }

    static func zone(forTag tag: Int) -> BananaTimeZone {
        all.first { $0.tag == tag } ?? all[0]
    }
}
