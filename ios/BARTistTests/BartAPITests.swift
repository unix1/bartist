import XCTest
@testable import BARTist

final class BartAPITests: XCTestCase {
    func testFormatArrival() {
        XCTAssertEqual(BartAPI.formatArrival("Leaving"), "leaving now")
        XCTAssertEqual(BartAPI.formatArrival("5"), "in 5 min")
        XCTAssertEqual(BartAPI.formatArrival("0"), "in 0 min")
    }

    func testParseStationsArray() throws {
        let stations = try BartAPI.parseStations(from: json("""
            {
              "root": {
                "stations": {
                  "station": [
                    { "name": "12th St. Oakland City Center", "abbr": "12TH" },
                    { "name": "Embarcadero", "abbr": "EMBR" }
                  ]
                }
              }
            }
            """))
        XCTAssertEqual(stations, [
            Station(name: "12th St. Oakland City Center", code: "12TH"),
            Station(name: "Embarcadero", code: "EMBR"),
        ])
    }

    func testParseStationsSingleObject() throws {
        let stations = try BartAPI.parseStations(from: json("""
            {
              "root": {
                "stations": {
                  "station": { "name": "Embarcadero", "abbr": "EMBR" }
                }
              }
            }
            """))
        XCTAssertEqual(stations, [Station(name: "Embarcadero", code: "EMBR")])
    }

    func testParseDeparturesGroupsSortsAndCapsTrains() throws {
        let destinations = try BartAPI.parseDepartures(from: json("""
            {
              "root": {
                "station": {
                  "etd": [
                    {
                      "destination": "Daly City",
                      "abbreviation": "DALY",
                      "estimate": [
                        { "minutes": "12", "length": "10", "color": "GREEN" },
                        { "minutes": "8", "length": "8", "color": "BLUE" }
                      ]
                    },
                    {
                      "destination": "Daly City",
                      "abbreviation": "DALY",
                      "estimate": [
                        { "minutes": "Leaving", "length": "10", "color": "GREEN" },
                        { "minutes": "8", "length": "8", "color": "BLUE" },
                        { "minutes": "20", "length": "9", "color": "GREEN" }
                      ]
                    },
                    {
                      "destination": "Richmond",
                      "abbreviation": "RICH",
                      "estimate": { "minutes": "4", "length": "8", "color": "RED" }
                    }
                  ]
                }
              }
            }
            """))
        XCTAssertEqual(destinations, [
            Destination(name: "Daly City", code: "DALY", trains: [
                Train(minutes: "Leaving", length: "10", color: "GREEN"),
                Train(minutes: "8", length: "8", color: "BLUE"),
                Train(minutes: "12", length: "10", color: "GREEN"),
            ]),
            Destination(name: "Richmond", code: "RICH", trains: [
                Train(minutes: "4", length: "8", color: "RED"),
            ]),
        ])
    }

    func testParseDeparturesKeepsSameArrivalOnDifferentLines() throws {
        let destinations = try BartAPI.parseDepartures(from: json("""
            {
              "root": {
                "station": {
                  "etd": {
                    "destination": "Daly City",
                    "abbreviation": "DALY",
                    "estimate": [
                      { "minutes": "8", "length": "8", "color": "BLUE" },
                      { "minutes": "8", "length": "8", "color": "GREEN" }
                    ]
                  }
                }
              }
            }
            """))
        XCTAssertEqual(destinations, [
            Destination(name: "Daly City", code: "DALY", trains: [
                Train(minutes: "8", length: "8", color: "BLUE"),
                Train(minutes: "8", length: "8", color: "GREEN"),
            ]),
        ])
    }

    func testParseDeparturesSingleObjectsAndEmptyEtd() throws {
        let one = try BartAPI.parseDepartures(from: json("""
            {
              "root": {
                "station": {
                  "etd": {
                    "destination": "Daly City",
                    "abbreviation": "DALY",
                    "estimate": { "minutes": "Leaving", "length": "10" }
                  }
                }
              }
            }
            """))
        XCTAssertEqual(one, [
            Destination(name: "Daly City", code: "DALY", trains: [
                Train(minutes: "Leaving", length: "10"),
            ]),
        ])

        let empty = try BartAPI.parseDepartures(from: json("""
            { "root": { "station": {} } }
            """))
        XCTAssertEqual(empty, [])
    }

    func testParseDeparturesRejectsInvalidJSON() {
        XCTAssertThrowsError(try BartAPI.parseDepartures(from: json(#"{ "nope": true }"#)))
        XCTAssertThrowsError(try BartAPI.parseStations(from: json(#"{ "nope": true }"#)))
    }

    func testFormatCompactArrival() {
        XCTAssertEqual(BartAPI.formatCompactArrival("Leaving"), "now")
        XCTAssertEqual(BartAPI.formatCompactArrival("5"), "5 min")
    }

    func testStationURLRoundTrip() {
        let url = BartAPI.stationURL(code: "embr")
        XCTAssertEqual(url.scheme, "bartist")
        XCTAssertEqual(BartAPI.stationCode(from: url), "EMBR")
        XCTAssertNil(BartAPI.stationCode(from: URL(string: "https://bartist.app")!))
        XCTAssertNil(BartAPI.stationCode(from: URL(string: "bartist://other/EMBR")!))
    }

    func testParseAllDeparturesFlattensSortsAndDoesNotCap() throws {
        let trains = try BartAPI.parseAllDepartures(from: json("""
            {
              "root": {
                "station": {
                  "etd": [
                    {
                      "destination": "Daly City",
                      "abbreviation": "DALY",
                      "estimate": [
                        { "minutes": "20", "length": "9", "color": "GREEN", "direction": "South" },
                        { "minutes": "12", "length": "10", "color": "GREEN", "direction": "South" },
                        { "minutes": "8", "length": "8", "color": "BLUE", "direction": "South" },
                        { "minutes": "Leaving", "length": "10", "color": "GREEN", "direction": "South" }
                      ]
                    },
                    {
                      "destination": "Richmond",
                      "abbreviation": "RICH",
                      "estimate": { "minutes": "4", "length": "8", "color": "RED", "direction": "North" }
                    }
                  ]
                }
              }
            }
            """))
        XCTAssertEqual(trains, [
            Departure(destinationCode: "DALY", minutes: "Leaving", length: "10", color: "GREEN", direction: "South"),
            Departure(destinationCode: "RICH", minutes: "4", length: "8", color: "RED", direction: "North"),
            Departure(destinationCode: "DALY", minutes: "8", length: "8", color: "BLUE", direction: "South"),
            Departure(destinationCode: "DALY", minutes: "12", length: "10", color: "GREEN", direction: "South"),
            Departure(destinationCode: "DALY", minutes: "20", length: "9", color: "GREEN", direction: "South"),
        ])
    }

    func testFilterDeparturesEmptyColorsKeepsAll() {
        let trains = [
            Departure(destinationCode: "DALY", minutes: "5", length: "10", color: "GREEN", direction: "South"),
            Departure(destinationCode: "RICH", minutes: "2", length: "8", color: "RED", direction: "North"),
        ]
        XCTAssertEqual(
            BartAPI.filterDepartures(trains, colors: []).map(\.destinationCode),
            ["RICH", "DALY"]
        )
        XCTAssertEqual(
            BartAPI.filterDepartures(trains, colors: ["green"]).map(\.destinationCode),
            ["DALY"]
        )
    }

    func testPageClampsAndReportsNeighbors() {
        let trains = (0..<4).map {
            Departure(destinationCode: "DALY", minutes: "\($0)", length: "8", color: "BLUE", direction: "South")
        }
        let first = BartAPI.page(trains, offset: 0, count: 3)
        XCTAssertEqual(first.items.map(\.minutes), ["0", "1", "2"])
        XCTAssertEqual(first.offset, 0)
        XCTAssertFalse(first.hasPrev)
        XCTAssertTrue(first.hasNext)

        let last = BartAPI.page(trains, offset: 3, count: 3)
        XCTAssertEqual(last.items.map(\.minutes), ["3"])
        XCTAssertEqual(last.offset, 3)
        XCTAssertTrue(last.hasPrev)
        XCTAssertFalse(last.hasNext)

        let clamped = BartAPI.page(trains, offset: 99, count: 3)
        XCTAssertEqual(clamped.offset, 3)
        XCTAssertEqual(BartAPI.page([], offset: 0, count: 3).items, [])
    }

    func testParseRouteColorsAndStationLines() throws {
        let catalog = try BartAPI.parseRouteColors(from: json("""
            {
              "root": {
                "routes": {
                  "route": [
                    { "routeID": "ROUTE 1", "number": "1", "color": "YELLOW" },
                    { "routeID": "ROUTE 2", "number": "2", "color": "YELLOW" },
                    { "routeID": "ROUTE 7", "number": "7", "color": "RED" }
                  ]
                }
              }
            }
            """))
        XCTAssertEqual(catalog["ROUTE 1"], "YELLOW")
        XCTAssertEqual(catalog["7"], "RED")

        let routes = try BartAPI.parseStationRoutes(from: json("""
            {
              "root": {
                "stations": {
                  "station": {
                    "north_routes": { "route": ["ROUTE 2", "ROUTE 7"] },
                    "south_routes": { "route": "ROUTE 1" }
                  }
                }
              }
            }
            """))
        XCTAssertEqual(routes, StationRoutes(north: ["ROUTE 2", "ROUTE 7"], south: ["ROUTE 1"]))
        XCTAssertEqual(BartAPI.directions(from: routes), [.north, .south])
        XCTAssertEqual(
            BartAPI.lines(forRouteIDs: routes.north, colorsByRouteID: catalog).map(\.color),
            ["YELLOW", "RED"]
        )
        XCTAssertEqual(
            BartAPI.directions(from: StationRoutes(north: [], south: ["ROUTE 1"])),
            [.south]
        )
        XCTAssertEqual(
            BartAPI.directions(from: StationRoutes(north: [], south: [])),
            [.north, .south]
        )
    }
}

private func json(_ string: String) -> Data {
    Data(string.utf8)
}
