import SwiftUI
import XCTest
@testable import EVLedger

final class EVPaletteTests: XCTestCase {
    /// Hel time, så timepriserne flugter
    private let now = Date(timeIntervalSince1970: 1_798_300_800)

    private func iso(_ hours: Double) -> String { EVJSON.isoStandard.string(from: now.addingTimeInterval(hours * 3600)) }

    private func block(_ from: Double, _ to: Double) -> String {
        #"{"start":"\#(iso(from))","end":"\#(iso(to))","kwh":5,"cost":6,"throttled":false}"#
    }

    private func vehicle(_ id: String, _ name: String, soc: Int = 64, plugged: Bool = true, charging: Bool = false,
                         blocks: [String] = [], tesla: Bool = true) -> String {
        let next = blocks.isEmpty ? "" : #""next_start":"\#(blocks[0].components(separatedBy: "\"")[3])","#
        let image = tesla ? #""default_image_url":"/static/cars/tesla_model_3.webp","# : ""
        return #""\#(id)":{"id":"\#(id)","name":"\#(name)","soc":\#(soc),"target_soc":80,\#(image)"range_km":\#(soc * 4 + 20),"plugged":\#(plugged),"charging":\#(charging),\#(next)"planned_kwh":14.2,"planned_cost":16.8,"ready_by":"06:30","blocks":[\#(blocks.joined(separator: ","))]}"#
    }

    private let prices = [1.45, 1.32, 1.18, 0.94, 0.88, 0.92, 1.48, 1.95, 2.35, 2.15, 1.75, 1.62,
                          1.55, 1.49, 1.68, 2.12, 2.68, 2.89, 2.74, 2.31, 1.82, 1.44, 1.21, 1.05]

    private func snapshot(_ vehicles: [String], chargers: String = "", age: TimeInterval = 0, hours: Int = 24) throws -> EVWidgetSnapshot {
        let json = #"{"currency":"DKK","price_now":1.45,"vehicles":{\#(vehicles.joined(separator: ","))},"chargers":{\#(chargers)}}"#
        let state = try JSONDecoder().decode(EVState.self, from: Data(json.utf8))
        let slots = prices.prefix(hours).enumerated().map { EVPriceSlot(start: iso(Double($0.offset)), end: iso(Double($0.offset) + 1), price: $0.element) }
        return EVWidgetSnapshot(fetchedAt: now.addingTimeInterval(-age), sourceLabel: "Test", state: state,
                                prices: EVPricesResponse(slots: slots))
    }

    private func outlook(_ snap: EVWidgetSnapshot, at date: Date, design: EVWidgetDesign = .garage) -> EVPriceOutlook? {
        let car = snap.state.sortedVehicles.first.map { EVWidgetData.car(snap, vehicle: $0, design: design, now: date) }
        return EVPriceOutlook(snapshot: snap, car: car, design: design, now: date)
    }

    func testCheapestAndDearestHours() throws {
        let o = try XCTUnwrap(outlook(snapshot([vehicle("v1", "A")]), at: now))
        XCTAssertEqual(o.cheapest?.price, 0.88)
        XCTAssertEqual(o.dearest?.price, 2.89)
        XCTAssertEqual(o.cheapestHours(3).map(\.price), [0.94, 0.88, 0.92])
        XCTAssertEqual(o.priceNow, 1.45)
    }

    func testPriceFollowsTheClockAndDisappearsWhenPricesRunOut() throws {
        let snap = try snapshot([vehicle("v1", "A")], hours: 6)
        let later = try XCTUnwrap(outlook(snap, at: now.addingTimeInterval(4.5 * 3600)))
        XCTAssertEqual(later.priceNow, 0.88)
        XCTAssertNotNil(later.staleSince)
        XCTAssertNil(outlook(snap, at: now.addingTimeInterval(6.5 * 3600)))
    }

    func testFutureHourIsNotShownAsNow() {
        let slot = EVPriceSlot(start: iso(1), end: iso(2), price: 1)
        XCTAssertNil(EVWidgetData.current([slot], now: now))
        XCTAssertNotNil(EVWidgetData.current([slot], now: now.addingTimeInterval(3600)))
    }

    func testAdjacentBlocksBecomeOneWindowAndPastOnesGo() throws {
        let snap = try snapshot([vehicle("v1", "A", blocks: [block(-3, -2), block(5, 6), block(2, 3), block(3, 4)])])
        let windows = EVChargeWindow.upcoming(try XCTUnwrap(snap.state.vehicles["v1"]).blocks, now: now)
        XCTAssertEqual(windows.map(\.start), [now.addingTimeInterval(2 * 3600), now.addingTimeInterval(5 * 3600)])
        XCTAssertEqual(windows.first?.end, now.addingTimeInterval(4 * 3600))
        XCTAssertEqual(windows.first?.kwh, 10)
    }

    func testWidgetDesignAndV2VehicleWithoutImageURL() throws {
        let tesla = #""t":{"id":"t","model_key":"tesla_model_3_rwd","soc":71}"#
        let other = #""z":{"id":"z","model_name":"Renault Zoe","soc":52}"#
        let snap = try snapshot([tesla, other])
        let first = try XCTUnwrap(snap.state.vehicles["t"])
        let second = try XCTUnwrap(snap.state.vehicles["z"])
        XCTAssertEqual(EVWidgetDesign.allCases.map(\.rawValue), ["garage", "showroom", "port", "screen"])
        XCTAssertEqual(EVWidgetDesign.allCases.map(\.isDark), [true, false, true, false])
        XCTAssertEqual(EVWidgetDesign.allCases.map(\.title), ["Garagen", "Showroom", "Ladeporten", "Bilens skærm"])
        for design in EVWidgetDesign.allCases {
            let data = EVWidgetData.car(snap, vehicle: first, design: design, now: now)
            XCTAssertTrue(data.story.isTesla)
            XCTAssertEqual(data.design, design)
            XCTAssertEqual(data.story.design, design)
            XCTAssertFalse(EVWidgetData.car(snap, vehicle: second, design: design, now: now).story.isTesla)
        }
    }

    func testWhichCarTheWidgetShows() throws {
        let state = try snapshot([vehicle("v1", "A", plugged: false), vehicle("v2", "B", blocks: [block(3, 4)]),
                                  vehicle("v3", "C", charging: true)]).state
        func pick(_ chosen: String?, _ preferred: String?, _ charge: Bool) -> String? {
            EVWidgetData.vehicle(in: state, chosen: chosen, preferred: preferred, preferCharge: charge, now: now)?.id
        }
        XCTAssertEqual(pick(nil, nil, true), "v3")
        XCTAssertEqual(pick("v1", "v2", true), "v1")
        XCTAssertEqual(pick(nil, "v2", false), "v2")
        XCTAssertEqual(pick("væk", nil, false), "v1")
    }

    // MARK: - Billeder af paletten (kun når EV_SHOTS er sat)

    @MainActor
    func testRenderPalette() throws {
        guard let dir = ProcessInfo.processInfo.environment["EV_SHOTS"] else { throw XCTSkip("EV_SHOTS er ikke sat") }
        let charger = #""c1":{"id":"c1","name":"Lader","active_vehicle_id":"v1","state":"charging","power_w":11000,"energy_kwh":8.4,"estimated_finish_at":"\#(iso(2.7))","online":true}"#
        let one = [vehicle("v1", "Model 3", blocks: [block(3, 6)])]
        let gaps = [vehicle("v1", "Model 3", blocks: [block(3, 4), block(5, 6), block(8, 9)])]
        let live = [vehicle("v1", "Model 3", soc: 71, charging: true, blocks: [block(0, 3)])]
        let parked = [vehicle("v1", "Model 3", soc: 57, plugged: false)]
        let two = one + [vehicle("v2", "Lille Zoe", soc: 18, plugged: false, tesla: false)]
        let three = [vehicle("v1", "Model 3", soc: 71, charging: true, blocks: [block(0, 3)]),
                     vehicle("v2", "Model Y", soc: 43, blocks: [block(3, 5)]),
                     vehicle("v3", "Zoe", soc: 100, plugged: false, tesla: false)]
        let five = three + [vehicle("v4", "Ioniq 5", soc: 55, plugged: false, tesla: false), vehicle("v5", "ID.4", soc: 9, plugged: false, tesla: false)]

        for design in EVWidgetDesign.allCases {
            let p = "\(dir)/pal-\(design.rawValue)"
            func car(_ snap: EVWidgetSnapshot, at date: Date? = nil) throws -> EVCarWidgetData {
                EVWidgetData.car(snap, vehicle: try XCTUnwrap(snap.state.sortedVehicles.first), design: design, now: date ?? now)
            }
            let charges: [(String, EVWidgetSnapshot)] = [
                ("planlagt", try snapshot(one)), ("pauser", try snapshot(gaps)), ("lader", try snapshot(live, chargers: charger)),
                ("parkeret", try snapshot(parked)),
            ]
            for (name, snap) in charges {
                let data = try car(snap)
                try shoot(EVNextChargeSmallView(data: data, now: now), 164, 164, design, "\(p)-naeste-lille-\(name).png")
                try shoot(EVNextChargeMediumView(data: data, now: now), 348, 164, design, "\(p)-naeste-mellem-\(name).png")
                try shoot(EVRangeSmallView(data: data), 164, 164, design, "\(p)-raekkevidde-\(name).png")
            }
            for (name, snap) in [("planlagt", try snapshot(gaps)), ("gammel", try snapshot(one, age: 3600))] {
                let o = try XCTUnwrap(outlook(snap, at: now, design: design))
                try shoot(EVPriceSmallView(outlook: o), 164, 164, design, "\(p)-pris-lille-\(name).png")
                try shoot(EVPriceMediumView(outlook: o), 348, 164, design, "\(p)-pris-mellem-\(name).png")
                try shoot(EVPriceLargeView(outlook: o, now: now), 348, 366, design, "\(p)-pris-stor-\(name).png")
            }
            // Mindste iPhone-mål
            let tight = try car(snapshot(live, chargers: charger))
            try shoot(EVNextChargeSmallView(data: tight, now: now), 155, 155, design, "\(p)-smal-naeste.png")
            try shoot(EVRangeSmallView(data: tight), 155, 155, design, "\(p)-smal-raekkevidde.png")
            let tightPrice = try XCTUnwrap(outlook(snapshot(one), at: now, design: design))
            try shoot(EVPriceSmallView(outlook: tightPrice), 155, 155, design, "\(p)-smal-pris.png")

            for (name, list) in [("1", one), ("2", two), ("3", three), ("5", five)] {
                let snap = try snapshot(list, chargers: name == "3" ? charger : "")
                let cars = snap.state.sortedVehicles.map { EVWidgetData.car(snap, vehicle: $0, design: design, now: now) }
                try shoot(EVAllCarsMediumView(cars: cars, design: design), 348, 164, design, "\(p)-alle-mellem-\(name).png")
                try shoot(EVAllCarsLargeView(cars: cars, design: design), 348, 366, design, "\(p)-alle-stor-\(name).png")
            }
            try shoot(EVEmptyView(missing: .signedOut, design: design), 164, 164, design, "\(p)-tom-lille.png")
            try shoot(EVEmptyView(missing: .noPrices, design: design), 348, 164, design, "\(p)-tom-mellem.png")
        }
        for (name, age) in [("frisk", 0.0), ("gammel", 3600.0)] {
            let o = try XCTUnwrap(outlook(snapshot(gaps, age: age), at: now))
            try shoot(EVPriceCircularView(outlook: o).foregroundStyle(.white), 76, 76, .garage, "\(dir)/laas-\(name)-cirkel.png")
            try shoot(EVPriceRectangularView(outlook: o).foregroundStyle(.white), 172, 76, .garage, "\(dir)/laas-\(name)-bred.png")
            try shoot(EVPriceInlineView(outlook: o).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white), 260, 24, .garage, "\(dir)/laas-\(name)-linje.png")
        }
    }

    @MainActor
    private func shoot(_ view: some View, _ w: CGFloat, _ h: CGFloat, _ design: EVWidgetDesign, _ path: String) throws {
        let renderer = ImageRenderer(content: view.frame(width: w, height: h).background(EVRoomBackground(design: design))
            .clipShape(RoundedRectangle(cornerRadius: min(25, h / 3), style: .continuous)))
        renderer.scale = 3
        try XCTUnwrap(renderer.uiImage?.pngData()).write(to: URL(fileURLWithPath: path))
    }

    func testPriceFollowsTheQuarter() throws {
        let start = Date(timeIntervalSince1970: 1_798_300_800)  // hel time
        let slots = [1.0, 2.0, 3.0, 4.0].enumerated().map { i, p in
            EVPriceSlot(start: EVJSON.isoStandard.string(from: start.addingTimeInterval(Double(i) * 900)),
                        end: EVJSON.isoStandard.string(from: start.addingTimeInterval(Double(i + 1) * 900)), price: p)
        }
        let state = try JSONDecoder().decode(EVState.self, from: Data(#"{"price_now":9.0,"currency":"DKK","vehicles":{},"chargers":{}}"#.utf8))
        let snap = EVWidgetSnapshot(fetchedAt: start.addingTimeInterval(840), sourceLabel: "", state: state, prices: EVPricesResponse(slots: slots))
        func now(_ s: Double) -> Double? {
            let d = start.addingTimeInterval(s)
            return EVWidgetData.priceNow(snap, slots: snap.prices!.hourlySlots(from: d), now: d)
        }
        XCTAssertEqual(now(850), 9.0)      // samme kvarter: serverens egen
        XCTAssertEqual(now(901), 2.0)      // et minut senere, men nyt kvarter
        XCTAssertEqual(now(2800), 4.0)
        XCTAssertNil(now(3700))
    }

    func testOldNumbersTellTheDay() {
        let now = Date()
        let noon = Calendar.current.startOfDay(for: now).addingTimeInterval(12 * 3600)
        XCTAssertTrue(EVFormat.seen(noon, now: noon.addingTimeInterval(3600)).hasPrefix("set kl. "))
        XCTAssertTrue(EVFormat.seen(noon, now: noon.addingTimeInterval(86400)).hasPrefix("set i går "))
        XCTAssertFalse(EVFormat.seen(noon, now: noon.addingTimeInterval(3 * 86400)).contains("kl."))
    }
}
