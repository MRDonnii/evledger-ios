import CoreLocation
import XCTest
@testable import EVLedger

final class EVMapTripsTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
        return c
    }()

    private func trips(_ rows: String) throws -> [EVTrip] {
        try JSONDecoder().decode([EVTrip].self, from: Data("[\(rows)]".utf8))
    }

    private func trip(_ id: String, _ start: String, car: String = "v1", route: String = "", ends: Bool = true) -> String {
        let pos = ends ? #""start_lat":56.15,"start_lon":10.2,"end_lat":56.12,"end_lon":10.19,"# : ""
        return #"{"id":"\#(id)","vehicle_id":"\#(car)","vehicle_name":"Bil","started_at":"\#(start)","ended_at":"\#(start)",\#(pos)\#(route)"distance_km":5.5,"business":false}"#
    }

    func testDaysAreNewestFirstAndTripsInDrivenOrder() throws {
        let all = try trips([
            trip("sen", "2026-12-28T15:00:00Z"), trip("tidlig", "2026-12-28T06:00:00Z"),
            trip("midnat", "2026-12-27T23:30:00Z"), // 00:30 dansk tid den 28.
            trip("før", "2026-12-26T09:00:00Z"), trip("anden bil", "2026-12-28T09:00:00Z", car: "v2"),
            trip("uden position", "2026-12-25T09:00:00Z", ends: false),
        ].joined(separator: ","))
        let days = EVTripDay.group(all, vehicleID: "v1", calendar: calendar)
        XCTAssertEqual(days.map { $0.trips.map(\.id) }, [["midnat", "tidlig", "sen"], ["før"]])
        XCTAssertEqual(days[0].kilometers, 16.5, accuracy: 0.01)

        let now = try XCTUnwrap(EVJSON.parseDate("2026-12-29T07:00:00Z"))
        XCTAssertEqual(days[0].label(now: now, calendar: calendar), "I går")
        XCTAssertTrue(days[1].label(now: now, calendar: calendar).contains("26"))
    }

    func testRouteIsUsedWhenSavedAndBadPointsAreIgnored() throws {
        let t = try trips(trip("a", "2026-12-28T06:00:00Z", route: #""route":[[56.1,10.1],[56.2],[56.3,10.3]],"#)
            + "," + trip("b", "2026-12-28T06:00:00Z") + "," + trip("c", "2026-12-28T06:00:00Z", route: #""route":null,"#))
        XCTAssertTrue(t[0].hasRoute)
        XCTAssertEqual(t[0].mapPoints.map(\.latitude), [56.1, 56.3])
        XCTAssertFalse(t[1].hasRoute)
        XCTAssertEqual(t[1].mapPoints.count, 2)
        XCTAssertEqual(t[2].mapPoints.count, 2)
    }

    /// Turen skal ligge mellem fanerne øverst og listen nederst, også på en aflang telefon og en bred iPad.
    func testTripFitsBetweenTabsAndList() throws {
        let points = [CLLocationCoordinate2D(latitude: 56.10, longitude: 10.05), CLLocationCoordinate2D(latitude: 56.20, longitude: 10.25)]
        for aspect in [0.7, 1.7, 2.1] {
            let r = try XCTUnwrap(EVTripFraming.region(for: points, aspect: aspect))
            for p in points {
                let y = (r.center.latitude + r.span.latitudeDelta / 2 - p.latitude) / r.span.latitudeDelta
                let x = (p.longitude - (r.center.longitude - r.span.longitudeDelta / 2)) / r.span.longitudeDelta
                XCTAssertTrue((0.13...0.53).contains(y), "y \(y) ved \(aspect)")
                XCTAssertTrue((0.1...0.9).contains(x), "x \(x) ved \(aspect)")
            }
        }
        XCTAssertNil(EVTripFraming.region(for: [], aspect: 1.7))
    }
}
