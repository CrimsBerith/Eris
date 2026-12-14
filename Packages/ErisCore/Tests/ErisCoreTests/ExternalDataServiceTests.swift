import XCTest
@testable import ErisCore

final class ExternalDataServiceTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let name = "eris-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testNoMadeUpNumbersBeforeLiveData() {
        let service = ExternalDataService(defaults: makeDefaults())
        let marine = service.getMarineWeather()
        XCTAssertFalse(marine.isLive)
        XCTAssertEqual(marine.airTempText, "—°C")
        XCTAssertEqual(service.getMarketSummary().map(\.price), ["—", "—", "—"])
        XCTAssertNil(service.marketUpdatedAt)
    }

    func testChosenLocationIsKeptAndResetsWeather() {
        let defaults = makeDefaults()
        let service = ExternalDataService(defaults: defaults)
        XCTAssertEqual(service.weatherLocation, .istanbul)

        let izmir = ErisWeatherLocation(name: "İzmir, Türkiye", latitude: 38.42, longitude: 27.14)
        service.setWeatherLocation(izmir)
        XCTAssertEqual(service.getMarineWeather().location, "İzmir, Türkiye")
        XCTAssertEqual(ExternalDataService(defaults: defaults).weatherLocation, izmir)
    }

    func testGeocodingResultsAreParsed() {
        let json = """
        {"results":[
          {"name":"Bodrum","latitude":37.03,"longitude":27.43,"admin1":"Muğla","country":"Türkiye"},
          {"name":"Eksik"}
        ]}
        """
        let parsed = ExternalDataService.parseGeocodingResults(Data(json.utf8))
        XCTAssertEqual(parsed, [ErisWeatherLocation(name: "Bodrum, Muğla, Türkiye", latitude: 37.03, longitude: 27.43)])
    }
}
