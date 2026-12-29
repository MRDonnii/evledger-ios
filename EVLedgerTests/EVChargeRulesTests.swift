import XCTest
@testable import EVLedger

final class EVChargeRulesTests: XCTestCase {

    private func vehicle(_ extra: String = "") throws -> EVVehicle {
        let json = #"{"id":"v1","name":"TestEV","charge_mode":"pause","target_soc":80\#(extra)}"#
        return try JSONDecoder().decode(EVVehicle.self, from: Data(json.utf8))
    }

    // MARK: - Afkodning

    func testVehicleWithoutNewFields() throws {
        let v = try vehicle()
        XCTAssertNil(v.status)
        XCTAssertNil(v.defaultChargeMode)
        XCTAssertEqual(v.chargeMode, "pause")
    }

    func testVehicleWithStatusAndDefaultMode() throws {
        let v = try vehicle(#","default_charge_mode":"price_cap","status":{"code":"stopped","text":"Du har stoppet ladningen.","button":"stop"}"#)
        XCTAssertEqual(v.defaultChargeMode, "price_cap")
        XCTAssertEqual(v.status?.code, "stopped")
        XCTAssertEqual(v.status?.button, "stop")

        // Widgettens gemte kopi skal kunne læses igen
        let copy = try JSONDecoder().decode(EVVehicle.self, from: JSONEncoder().encode(v))
        XCTAssertEqual(copy.status, v.status)
        XCTAssertEqual(copy.defaultChargeMode, "price_cap")
    }

    func testUnexpectedShapeDoesNotBreakTheVehicle() throws {
        for extra in [#","status":"stopped""#, #","status":{"button":5}"#, #","status":{"code":"idle"}"#,
                      #","status":null"#, #","default_charge_mode":7"#] {
            let v = try vehicle(extra)
            XCTAssertEqual(v.name, "TestEV", extra)
            XCTAssertNil(v.status, extra)
            XCTAssertNil(v.defaultChargeMode, extra)
        }
    }

    // MARK: - Smart-knappen

    func testSmartKeepsThePriceLimit() {
        XCTAssertEqual(EVChargeRules.smartValue(currentMode: "price_cap", defaultMode: nil), "price_cap")
        XCTAssertEqual(EVChargeRules.smartValue(currentMode: "pause", defaultMode: "price_cap"), "price_cap")
        XCTAssertEqual(EVChargeRules.smartValue(currentMode: "now", defaultMode: "smart"), "smart")
        XCTAssertEqual(EVChargeRules.smartValue(currentMode: "off", defaultMode: nil), "smart")
    }

    func testPriceCapIsShownAsSmart() {
        XCTAssertEqual(EVChargeMode(rawValue: "price_cap"), EVChargeMode.priceCap)
        XCTAssertEqual(EVChargeMode.priceCap.title, "Smart")
        XCTAssertEqual(EVChargeMode.priceCap.shortTitle, "Smart")
    }

    // MARK: - Knappen, der lyser

    func testLitButtonFollowsTheServer() throws {
        func lit(_ button: String) throws -> EVLitButton? {
            let v = try vehicle(#","status":{"button":"\#(button)"}"#)
            return EVChargeRules.litButton(status: v.status, chargeMode: v.chargeMode)
        }
        XCTAssertEqual(try lit("smart"), EVLitButton.smart)
        XCTAssertEqual(try lit("now"), EVLitButton.now)
        XCTAssertEqual(try lit("stop"), EVLitButton.stop)
        XCTAssertNil(try lit(""))
        XCTAssertNil(try lit("manual"))
    }

    func testLitButtonWithoutStatusUsesTheChargeMode() {
        func lit(_ mode: String) -> EVLitButton? {
            EVChargeRules.litButton(status: nil, chargeMode: mode)
        }
        XCTAssertEqual(lit("smart"), EVLitButton.smart)
        XCTAssertEqual(lit("price_cap"), EVLitButton.smart)
        XCTAssertEqual(lit("now"), EVLitButton.now)
        XCTAssertEqual(lit("pause"), EVLitButton.stop)
        XCTAssertEqual(lit("off"), EVLitButton.stop)
        XCTAssertNil(lit("manual"))
    }

    // MARK: - Genvejen

    func testShortcutText() {
        func map(_ text: String, _ defaultMode: String? = nil) -> String? {
            EVChargeRules.shortcutMode(text, currentMode: "pause", defaultMode: defaultMode)
        }
        XCTAssertEqual(map(" Stop "), "pause")
        XCTAssertEqual(map("Lad nu\n"), "now")
        XCTAssertEqual(map("NOW"), "now")
        XCTAssertEqual(map("off"), "pause")
        XCTAssertEqual(map("Smart"), "smart")
        XCTAssertEqual(map("Smart", "price_cap"), "price_cap")
        XCTAssertNil(map("start"))
        XCTAssertNil(map(""))
    }

    // MARK: - Ladeport-rækken og målet

    func testNoStopRowWhenChargingAtHome() {
        XCTAssertNil(EVChargeRules.portRowCommand(away: false, carCharging: true, anyCharging: true))
        XCTAssertNil(EVChargeRules.portRowCommand(away: false, carCharging: false, anyCharging: true))
        XCTAssertEqual(EVChargeRules.portRowCommand(away: false, carCharging: false, anyCharging: false), "open_charge_port")
        XCTAssertEqual(EVChargeRules.portRowCommand(away: true, carCharging: true, anyCharging: true), "charge_stop")
        XCTAssertEqual(EVChargeRules.portRowCommand(away: true, carCharging: false, anyCharging: true), "open_charge_port")
    }

    func testTargetIsOnlySentWhenChanged() {
        XCTAssertNil(EVChargeRules.changedTarget(chosen: 80, opened: 80))
        XCTAssertEqual(EVChargeRules.changedTarget(chosen: 90, opened: 80), 90)
    }
}
