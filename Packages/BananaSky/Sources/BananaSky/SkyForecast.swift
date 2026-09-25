import Foundation

public struct SkyPlace: Equatable, Sendable {
    public var name: String
    public var latitude: Double
    public var longitude: Double
}

public struct SkyForecast: Equatable, Sendable {
    public var place: String
    public var temperatureFahrenheit: Double
    public var condition: SkyCondition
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
              let temperature = current["temperature_2m"] as? Double,
              let code = current["weather_code"] as? Int
        else {
            throw SkyServiceError.badResponse
        }
        return SkyForecast(
            place: place,
            temperatureFahrenheit: temperature,
            condition: SkyCondition.from(wmo: code)
        )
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
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "temperature_unit", value: "fahrenheit"),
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
