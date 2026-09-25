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

    func testOpenMeteoRain() throws {
        let json = """
        {"current":{"temperature_2m":61.4,"weather_code":63}}
        """.data(using: .utf8)!
        let forecast = try SkyParser.forecast(fromOpenMeteo: json, place: "Beverly Hills")
        XCTAssertEqual(forecast.condition, .rain)
        XCTAssertEqual(forecast.temperatureFahrenheit, 61.4, accuracy: 0.01)
        XCTAssertEqual(forecast.place, "Beverly Hills")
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
