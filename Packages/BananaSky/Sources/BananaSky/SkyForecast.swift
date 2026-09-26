import Foundation

public struct SkyPlace: Equatable, Sendable {
    public var name: String
    public var latitude: Double
    public var longitude: Double
}

public struct SkyNow: Equatable, Codable, Sendable {
    public var temperatureFahrenheit: Double
    public var feelsLikeFahrenheit: Double
    public var precipitationInches: Double
    public var rainInches: Double
    public var showersInches: Double
    public var snowfallInches: Double
    public var cloudCoverPercent: Int
    public var humidityPercent: Int
    public var windMph: Double
    public var isDay: Bool
    public var condition: SkyCondition
}

public struct SkyDay: Equatable, Codable, Sendable {
    public var date: Date
    public var highFahrenheit: Double
    public var lowFahrenheit: Double
    public var precipitationInches: Double
    public var precipChancePercent: Int?
    public var sunrise: Date?
    public var sunset: Date?
    public var condition: SkyCondition
}

public struct SkyForecast: Equatable, Codable, Sendable {
    public var place: String
    public var timeZone: TimeZone
    public var now: SkyNow
    public var days: [SkyDay]
}

public enum SkyServiceError: Error, Equatable {
    case invalidZip
    case unknownZip
    case badResponse
}

enum SkyParser {
    static func place(fromZippopotam data: Data) throws -> SkyPlace {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let places = json["places"] as? [[String: Any]],
              let first = places.first,
              let name = first["place name"] as? String,
              let latRaw = first["latitude"] as? String,
              let lonRaw = first["longitude"] as? String,
              let latitude = Double(latRaw),
              let longitude = Double(lonRaw)
        else {
            throw SkyServiceError.unknownZip
        }
        return SkyPlace(name: name, latitude: latitude, longitude: longitude)
    }

    static func forecast(fromOpenMeteo data: Data, place: String) throws -> SkyForecast {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = json["current"] as? [String: Any],
              let daily = json["daily"] as? [String: Any],
              let temperature = number(current["temperature_2m"]),
              let feels = number(current["apparent_temperature"]),
              let precipitation = number(current["precipitation"]),
              let rain = number(current["rain"]),
              let showers = number(current["showers"]),
              let snowfall = number(current["snowfall"]),
              let code = integer(current["weather_code"]),
              let clouds = integer(current["cloud_cover"]),
              let humidity = integer(current["relative_humidity_2m"]),
              let wind = number(current["wind_speed_10m"]),
              let isDay = integer(current["is_day"])
        else {
            throw SkyServiceError.badResponse
        }

        let timeZone = (json["timezone"] as? String).flatMap(TimeZone.init(identifier:)) ?? .current
        let days = try days(from: daily, timeZone: timeZone)
        guard !days.isEmpty else { throw SkyServiceError.badResponse }

        return SkyForecast(
            place: place,
            timeZone: timeZone,
            now: SkyNow(
                temperatureFahrenheit: temperature,
                feelsLikeFahrenheit: feels,
                precipitationInches: precipitation,
                rainInches: rain,
                showersInches: showers,
                snowfallInches: snowfall,
                cloudCoverPercent: clouds,
                humidityPercent: humidity,
                windMph: wind,
                isDay: isDay == 1,
                condition: SkyCondition.from(wmo: code)
            ),
            days: days
        )
    }

    private static func days(from daily: [String: Any], timeZone: TimeZone) throws -> [SkyDay] {
        guard let times = daily["time"] as? [String],
              let codes = daily["weather_code"] as? [Any],
              let highs = daily["temperature_2m_max"] as? [Any],
              let lows = daily["temperature_2m_min"] as? [Any],
              let precip = daily["precipitation_sum"] as? [Any]
        else {
            throw SkyServiceError.badResponse
        }
        let chances = daily["precipitation_probability_max"] as? [Any]
        let sunrises = daily["sunrise"] as? [Any]
        let sunsets = daily["sunset"] as? [Any]
        let count = min(times.count, codes.count, highs.count, lows.count, precip.count, 7)
        let dayParser = DateFormatter()
        dayParser.calendar = Calendar(identifier: .gregorian)
        dayParser.locale = Locale(identifier: "en_US_POSIX")
        dayParser.timeZone = timeZone
        dayParser.dateFormat = "yyyy-MM-dd"
        let clockParser = DateFormatter()
        clockParser.calendar = dayParser.calendar
        clockParser.locale = dayParser.locale
        clockParser.timeZone = timeZone
        clockParser.dateFormat = "yyyy-MM-dd'T'HH:mm"

        var days: [SkyDay] = []
        for index in 0..<count {
            guard let date = dayParser.date(from: times[index]),
                  let code = integer(codes[index]),
                  let high = number(highs[index]),
                  let low = number(lows[index]),
                  let precipitation = number(precip[index])
            else { continue }
            days.append(SkyDay(
                date: date,
                highFahrenheit: high,
                lowFahrenheit: low,
                precipitationInches: precipitation,
                precipChancePercent: optional(chances, index).flatMap(integer),
                sunrise: optional(sunrises, index).flatMap(string).flatMap { clockParser.date(from: $0) },
                sunset: optional(sunsets, index).flatMap(string).flatMap { clockParser.date(from: $0) },
                condition: SkyCondition.from(wmo: code)
            ))
        }
        return days
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber: return number.doubleValue
        case let text as String: return Double(text)
        default: return nil
        }
    }

    private static func integer(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber: return number.intValue
        case let text as String: return Int(text)
        default: return nil
        }
    }

    private static func optional(_ values: [Any]?, _ index: Int) -> Any? {
        guard let values, values.indices.contains(index) else { return nil }
        return values[index]
    }

    private static func string(_ value: Any?) -> String? {
        value as? String
    }
}

public struct SkyClient: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func forecast(zip: String) async throws -> SkyForecast {
        let digits = zip.filter(\.isNumber)
        guard digits.count == 5 else { throw SkyServiceError.invalidZip }

        let zipURL = URL(string: "https://api.zippopotam.us/us/\(digits)")!
        let (zipData, zipResponse) = try await session.data(from: zipURL)
        guard let http = zipResponse as? HTTPURLResponse, http.statusCode == 200 else {
            throw SkyServiceError.unknownZip
        }
        let place = try SkyParser.place(fromZippopotam: zipData)

        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(place.latitude)),
            URLQueryItem(name: "longitude", value: String(place.longitude)),
            URLQueryItem(
                name: "current",
                value: "temperature_2m,apparent_temperature,precipitation,rain,showers,snowfall,weather_code,cloud_cover,is_day,relative_humidity_2m,wind_speed_10m"
            ),
            URLQueryItem(
                name: "daily",
                value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,precipitation_probability_max,sunrise,sunset"
            ),
            URLQueryItem(name: "forecast_days", value: "7"),
            URLQueryItem(name: "temperature_unit", value: "fahrenheit"),
            URLQueryItem(name: "precipitation_unit", value: "inch"),
            URLQueryItem(name: "wind_speed_unit", value: "mph"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        guard let forecastURL = components.url else { throw SkyServiceError.badResponse }
        let (forecastData, forecastResponse) = try await session.data(from: forecastURL)
        guard let forecastHTTP = forecastResponse as? HTTPURLResponse, forecastHTTP.statusCode == 200 else {
            throw SkyServiceError.badResponse
        }
        return try SkyParser.forecast(fromOpenMeteo: forecastData, place: place.name)
    }
}
