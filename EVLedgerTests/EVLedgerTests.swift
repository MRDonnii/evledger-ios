import XCTest
@testable import EVLedger

final class EVLedgerTests: XCTestCase {

    // MARK: - LockMachine (Face ID & App Switcher)

    func testLockMachineColdLaunchLocksWhenEnabled() {
        var m = LockMachine(enabled: true, hideInSwitcher: true, lockAfter: 60)
        m.launch()
        XCTAssertTrue(m.locked)
        XCTAssertTrue(m.shouldPrompt)
        XCTAssertTrue(m.showsWindow)
    }

    func testLockMachineDelayRespectsLockAfter() {
        var m = LockMachine(enabled: true, hideInSwitcher: true, lockAfter: 300)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        m.scene(.inactive, at: t0)
        XCTAssertTrue(m.covered)
        XCTAssertFalse(m.locked)

        m.scene(.background, at: t0)
        m.scene(.active, at: t0.addingTimeInterval(120))
        XCTAssertFalse(m.locked)
        XCTAssertFalse(m.covered)

        m.scene(.background, at: t0.addingTimeInterval(200))
        m.scene(.active, at: t0.addingTimeInterval(600))
        XCTAssertTrue(m.locked)
        XCTAssertTrue(m.shouldPrompt)
    }

    func testLockMachineIgnoresInactiveDuringAuthAndUnlocksOnSuccess() {
        var m = LockMachine(enabled: true, hideInSwitcher: true, lockAfter: 0)
        m.launch()
        m.beginAuth()
        m.scene(.inactive)
        XCTAssertFalse(m.covered)
        m.endAuth(success: true)
        XCTAssertFalse(m.locked)
        XCTAssertFalse(m.showsWindow)
    }

    func testLockMachineDisableClearsState() {
        var m = LockMachine(enabled: true, hideInSwitcher: true, lockAfter: 0)
        m.launch()
        m.disable()
        XCTAssertFalse(m.enabled)
        XCTAssertFalse(m.locked)
        XCTAssertFalse(m.showsWindow)
    }

    // MARK: - URL Normalization

    func testNormalizeURL() {
        XCTAssertEqual(EVSharedSettings.normalizeURL("192.168.1.10:8780/"), "http://192.168.1.10:8780")
        XCTAssertEqual(EVSharedSettings.normalizeURL("evledger.example.ts.net///"), "https://evledger.example.ts.net")
        XCTAssertEqual(EVSharedSettings.normalizeURL("https://ev.example.dk/"), "https://ev.example.dk")
    }

    // MARK: - EVModels JSON & Activity Logic

    func testDecodeStateAndVehicleActivities() throws {
        let json = """
        {
          "updated_at": "2026-12-26T10:00:00+01:00",
          "price_now": 1.24,
          "currency": "DKK",
          "dry_run": false,
          "refund_enabled": false,
          "refund_rate_kr": 0,
          "chargers": {
            "c1": {
              "id": "c1", "name": "Wallbox", "driver": "zaptec", "max_current": 16, "min_current": 6,
              "phases": 3, "active_phases": 3, "active_vehicle_id": "v1", "enabled": true,
              "state": "charging", "power_w": 11000, "energy_kwh": 12.5, "current_a": 16, "online": true,
              "status": "scheduled_charging", "status_explain": "Lader i billigste vindue",
              "dry_run": false, "fuse_throttled": false, "solar_power_w": 0, "grid_power_w": 11000
            }
          },
          "vehicles": {
            "v1": {
              "id": "v1", "name": "TestEV", "model_key": "model_3", "capacity_kwh": 60, "chemistry": "lfp",
              "charge_mode": "smart", "target_soc": 100, "effective_target_soc": 100, "min_soc": 20,
              "ready_by": "06:15", "price_cap": 2.0, "soc": 72, "range_km": 310, "plugged": true,
              "charging": true, "supports_commands": true, "active_trip_route": [], "one_time_active": false,
              "charge_now": true, "planned_kwh": 18.0, "planned_cost": 22.4, "plan_if_plugged": false,
              "week_plan_enabled": false, "blocks": [],
              "telemetry": { "awake": true, "locked": true, "shift_state": "P", "charger_power_kw": 11.0 }
            },
            "v2": {
              "id": "v2", "name": "RoadEV", "model_key": "ev6", "capacity_kwh": 77, "chemistry": "nmc",
              "charge_mode": "smart", "target_soc": 80, "min_soc": 20, "ready_by": "07:00", "price_cap": 2.0,
              "soc": 55, "range_km": 240, "plugged": false, "charging": false, "supports_commands": false,
              "active_trip_route": [[56.1, 10.2], [56.2, 10.3]], "one_time_active": false, "charge_now": false,
              "planned_kwh": 0, "plan_if_plugged": false, "week_plan_enabled": false, "blocks": [],
              "telemetry": { "awake": true, "shift_state": "D", "speed_kmh": 84 }
            }
          },
          "circuits": [],
          "ocpp_connected": []
        }
        """
        let state = try JSONDecoder().decode(EVState.self, from: Data(json.utf8))
        XCTAssertEqual(state.sortedVehicles.count, 2)
        let v1 = try XCTUnwrap(state.vehicles["v1"])
        let v2 = try XCTUnwrap(state.vehicles["v2"])
        let c1 = try XCTUnwrap(state.chargers["c1"])

        if case .charging(let kw) = v1.activity(charger: c1) {
            XCTAssertEqual(kw, 11.0, accuracy: 0.1)
        } else {
            XCTFail("Expected charging activity for v1")
        }

        if case .driving(let speed) = v2.activity(charger: nil) {
            XCTAssertEqual(speed ?? 0, 84.0, accuracy: 0.1)
        } else {
            XCTFail("Expected driving activity for v2")
        }
    }

    // MARK: - Live kort

    func testTelemetryDecodesHeadingAndDriving() throws {
        func decode(_ json: String) throws -> EVTelemetry {
            try JSONDecoder().decode(EVTelemetry.self, from: Data(json.utf8))
        }
        let driving = try decode(#"{"shift_state":"D","speed_kmh":62,"heading":271.5}"#)
        XCTAssertEqual(try XCTUnwrap(driving.heading), 271.5, accuracy: 0.001)
        XCTAssertTrue(driving.isDriving)

        XCTAssertEqual(try decode(#"{"heading":"90"}"#).heading, 90)
        XCTAssertNil(try decode(#"{"shift_state":"P","speed_kmh":0}"#).heading)
        XCTAssertFalse(try decode(#"{"shift_state":"P","speed_kmh":0}"#).isDriving)
        XCTAssertTrue(try decode(#"{"speed_kmh":12}"#).isDriving)
    }

    func testStationFilters() throws {
        let json = #"""
        [{"id":"a","kind":"supercharger","name":"SC","operator":"Tesla","lat":55,"lon":10,"max_kw":250},
         {"id":"b","kind":"afir","name":"Lyn","operator":"Test","lat":55,"lon":10,"max_kw":150},
         {"id":"c","kind":"afir","name":"By","operator":"Test","lat":55,"lon":10,"max_kw":22}]
        """#
        let list = try JSONDecoder().decode([EVMapStation].self, from: Data(json.utf8))
        func ids(_ kind: EVStationKind, _ fast: Bool) -> [String] {
            list.filter { $0.matches(kind: kind, fastOnly: fast) }.map(\.id)
        }
        XCTAssertEqual(ids(.all, false), ["a", "b", "c"])
        XCTAssertEqual(ids(.supercharger, false), ["a"])
        XCTAssertEqual(ids(.other, false), ["b", "c"])
        XCTAssertEqual(ids(.all, true), ["a", "b"])
        XCTAssertEqual(ids(.other, true), ["b"])
    }

    func testHeadingTurnsTheShortWay() {
        XCTAssertEqual(LiveMapModel.turned(from: 359, to: 1), 361, accuracy: 0.001)
        XCTAssertEqual(LiveMapModel.turned(from: 1, to: 359), -1, accuracy: 0.001)
        XCTAssertEqual(LiveMapModel.turned(from: 721, to: 90), 810, accuracy: 0.001)
    }

    func testHourlyPriceAggregation() {
        let base = Date(timeIntervalSince1970: 1_766_707_200) // eksakt hel time
        let slots = (0..<8).map { i -> EVPriceSlot in
            let s = base.addingTimeInterval(Double(i) * 900)
            let e = s.addingTimeInterval(900)
            return EVPriceSlot(
                start: EVJSON.isoStandard.string(from: s),
                end: EVJSON.isoStandard.string(from: e),
                price: i < 4 ? 1.0 : 2.0
            )
        }
        let resp = EVPricesResponse(slots: slots)
        let hourly = resp.hourlySlots(from: base, hours: 4)
        XCTAssertEqual(hourly.count, 2)
        XCTAssertEqual(hourly[0].price, 1.0, accuracy: 0.001)
        XCTAssertEqual(hourly[1].price, 2.0, accuracy: 0.001)
    }
}
