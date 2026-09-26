import XCTest
@testable import BananaSky

final class SkyParserTests: XCTestCase {
    func testZippopotamPlace() throws {
        let json = """
        {"places":[{"place name":"Beverly Hills","latitude":"34.0901","longitude":"-118.4065"}]}
        """.data(using: .utf8)!
        let place = try SkyParser.place(fromZippopotam: json)
        XCTAssertEqual(place.name, "Beverly Hills")
        XCTAssertEqual(place.latitude, 34.0901, accuracy: 0.0001)
        XCTAssertEqual(place.longitude, -118.4065, accuracy: 0.0001)
    }

    func testOpenMeteoWeek() throws {
        let json = """
        {
          "timezone": "America/Los_Angeles",
          "current": {
            "temperature_2m": 61.4,
            "apparent_temperature": 59.0,
            "precipitation": 0.12,
            "rain": 0.10,
            "showers": 0.02,
            "snowfall": 0,
            "weather_code": 63,
            "cloud_cover": 80,
            "is_day": 1,
            "relative_humidity_2m": 70,
            "wind_speed_10m": 8.5
          },
          "daily": {
            "time": ["2026-09-24", "2026-09-25"],
            "weather_code": [63, 0],
            "temperature_2m_max": [68.2, 75],
            "temperature_2m_min": [55.1, 60.4],
            "precipitation_sum": [0.4, 0],
            "precipitation_probability_max": [80, null],
            "sunrise": ["2026-09-24T06:42", "2026-09-25T06:43"],
            "sunset": ["2026-09-24T18:51", "2026-09-25T18:49"]
          }
        }
        """.data(using: .utf8)!
        let forecast = try SkyParser.forecast(fromOpenMeteo: json, place: "Beverly Hills")
        XCTAssertEqual(forecast.place, "Beverly Hills")
        XCTAssertEqual(forecast.now.condition, .rain)
        XCTAssertEqual(forecast.now.temperatureFahrenheit, 61.4, accuracy: 0.01)
        XCTAssertEqual(forecast.now.precipitationInches, 0.12, accuracy: 0.001)
        XCTAssertTrue(forecast.now.isDay)
        XCTAssertEqual(forecast.days.count, 2)
        XCTAssertEqual(forecast.days[0].condition, .rain)
        XCTAssertEqual(forecast.days[0].precipChancePercent, 80)
        XCTAssertEqual(forecast.days[1].condition, .clear)
        XCTAssertNil(forecast.days[1].precipChancePercent)
        XCTAssertNotNil(forecast.days[0].sunrise)
        XCTAssertEqual(forecast.timeZone.identifier, "America/Los_Angeles")
        let data = try JSONEncoder().encode(forecast)
        let cached = try JSONDecoder().decode(SkyForecast.self, from: data)
        XCTAssertEqual(cached, forecast)
    }

    func testWeatherCodes() {
        XCTAssertEqual(SkyCondition.from(wmo: 0), .clear)
        XCTAssertEqual(SkyCondition.from(wmo: 2), .partlyCloudy)
        XCTAssertEqual(SkyCondition.from(wmo: 3), .cloudy)
        XCTAssertEqual(SkyCondition.from(wmo: 45), .fog)
        XCTAssertEqual(SkyCondition.from(wmo: 71), .snow)
        XCTAssertEqual(SkyCondition.from(wmo: 95), .storm)
        XCTAssertEqual(SkyCondition.from(wmo: 200), .unknown)
    }
}
