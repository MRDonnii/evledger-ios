import ActivityKit
import SwiftUI
import XCTest
@testable import EVLedger

final class EVChargeStoryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_300_800)

    private func iso(_ hours: Double) -> String {
        EVJSON.isoStandard.string(from: now.addingTimeInterval(hours * 3600))
    }

    private func block(_ from: Double, _ to: Double) -> String {
        #"{"start":"\#(iso(from))","end":"\#(iso(to))","kwh":5,"cost":6,"throttled":false}"#
    }

    private func vehicle(_ id: String = "v1", soc: String = "64", plugged: Bool = true, charging: Bool = false,
                         blocks: [String] = [], extra: String = "") -> String {
        let next = blocks.isEmpty ? "" : #""next_start":"\#(blocks[0].components(separatedBy: "\"")[3])","#
        return #""\#(id)":{"id":"\#(id)","name":"Bil \#(id)","soc":\#(soc),"target_soc":80,"default_image_url":"/static/cars/tesla_model_3.webp","range_km":276,"plugged":\#(plugged),"charging":\#(charging),\#(next)\#(extra)"planned_kwh":14.2,"planned_cost":16.8,"ready_by":"06:30","blocks":[\#(blocks.joined(separator: ","))]}"#
    }

    private func charger(_ active: String = "v1", state: String = "ready", extra: String = "") -> String {
        #""c1":{"id":"c1","name":"Lader","active_vehicle_id":"\#(active)","state":"\#(state)",\#(extra)"online":true}"#
    }

    private func state(_ vehicles: [String], _ chargers: [String] = []) throws -> EVState {
        let json = #"{"currency":"DKK","price_now":1.45,"vehicles":{\#(vehicles.joined(separator: ","))},"chargers":{\#(chargers.joined(separator: ","))}}"#
        return try JSONDecoder().decode(EVState.self, from: Data(json.utf8))
    }

    private func story(_ st: EVState, _ id: String = "v1") throws -> EVChargeStory {
        let v = try XCTUnwrap(st.vehicles[id])
        return EVChargeStory(vehicle: v, charger: st.charger(for: v), currency: st.currency, now: now)
    }

    func testPlannedWithPauses() throws {
        let s = try story(state([vehicle(blocks: [block(3, 4), block(5, 6)])], [charger()]))
        XCTAssertEqual(s.phase, .planned)
        XCTAssertEqual(s.start, now.addingTimeInterval(3 * 3600))
        XCTAssertEqual(s.end, now.addingTimeInterval(6 * 3600))
        XCTAssertTrue(s.hasGaps)
        XCTAssertTrue(try XCTUnwrap(s.windowText).hasPrefix("Fra "))
        XCTAssertEqual(s.cost, 16.8)
    }

    func testChargingUsesMeasuredFinishUnlessPlanHasPauses() throws {
        let measured = #""power_w":11000,"energy_kwh":8.4,"estimated_finish_at":"\#(iso(2))","#
        let straight = try story(state([vehicle(charging: true, blocks: [block(-1, 3)])], [charger(state: "charging", extra: measured)]))
        XCTAssertEqual(straight.phase, .charging)
        XCTAssertEqual(straight.end, now.addingTimeInterval(2 * 3600))
        XCTAssertEqual(straight.kwh, 8.4)
        XCTAssertEqual(straight.kw, 11)

        let paused = try story(state([vehicle(charging: true, blocks: [block(-1, 1), block(4, 5)])], [charger(state: "charging", extra: measured)]))
        XCTAssertEqual(paused.end, now.addingTimeInterval(5 * 3600))
    }

    func testOtherCarDoesNotInheritChargerFault() throws {
        let fault = #""fault":{"code":"1","message":"Fejl"},"#
        let st = try state([vehicle("v1"), vehicle("v2", plugged: false)], [charger("v1", extra: fault)])
        XCTAssertEqual(try story(st, "v1").phase, .fault)
        XCTAssertEqual(try story(st, "v2").phase, .idle)
    }

    func testFaultDoesNotHideOngoingCharge() throws {
        let fault = #""power_w":7000,"fault":{"code":"1","message":"Holder igen"},"#
        XCTAssertEqual(try story(state([vehicle(charging: true)], [charger(state: "charging", extra: fault)])).phase, .charging)
    }

    func testRemainingCostShrinksDuringBlock() throws {
        let s = try story(state([vehicle(charging: true, blocks: [block(-1, 1), block(2, 3)])], [charger(state: "charging")]))
        XCTAssertEqual(try XCTUnwrap(s.cost), 9, accuracy: 0.01)
    }

    func testUnknownBatteryIsNotShownAsEmpty() throws {
        let s = try story(state([vehicle(soc: "null", plugged: false)]))
        XCTAssertNil(s.soc)
        XCTAssertFalse(s.isLow)
        XCTAssertEqual(s.socText, "–")
    }

    func testChargingCarWinsAndParkedCarShowsNothing() throws {
        let planned = vehicle("v1", blocks: [block(3, 4)])
        let charging = vehicle("v2", charging: true)
        XCTAssertEqual(EVChargePresence.current(in: try state([planned, charging]), now: now)?.vehicleID, "v2")
        XCTAssertEqual(EVChargePresence.current(in: try state([planned]), now: now)?.vehicleID, "v1")
        XCTAssertNil(EVChargePresence.current(in: try state([vehicle(plugged: false, blocks: [block(3, 4)])]), now: now))
    }

    func testDismissedActivityStaysAwayUntilSomethingChanges() throws {
        let item = try XCTUnwrap(EVChargePresence.current(in: state([vehicle(blocks: [block(3, 4)])]), now: now))
        let shown = EVChargePresence.Shown(vehicleID: "v1", phase: .planned, at: now.addingTimeInterval(-600))
        XCTAssertTrue(EVChargePresence.mayShow(item, last: nil, now: now))
        XCTAssertFalse(EVChargePresence.mayShow(item, last: shown, now: now))
        XCTAssertTrue(EVChargePresence.mayShow(item, last: shown, now: now.addingTimeInterval(8 * 3600)))
        let charging = try XCTUnwrap(EVChargePresence.current(in: state([vehicle(charging: true)]), now: now))
        XCTAssertTrue(EVChargePresence.mayShow(charging, last: shown, now: now))
        // Pause midt i ladningen: en fjernet visning må ikke komme igen
        let whileCharging = EVChargePresence.Shown(vehicleID: "v1", phase: .charging, at: now.addingTimeInterval(-600))
        XCTAssertFalse(EVChargePresence.mayShow(item, last: whileCharging, now: now))
    }

    func testLateStartIsScheduledAndStaleAtStart() throws {
        let soon = try story(state([vehicle(blocks: [block(3, 4)])]))
        let late = try story(state([vehicle(blocks: [block(9, 11)])]))
        XCTAssertFalse(EVChargePresence.needsScheduledStart(soon, visibleSince: now, now: now))
        XCTAssertTrue(EVChargePresence.needsScheduledStart(late, visibleSince: now, now: now))
        // Den synlige kom frem for 5 timer siden og dør, før bilen skal lade om 3 timer
        XCTAssertTrue(EVChargePresence.needsScheduledStart(soon, visibleSince: now.addingTimeInterval(-5 * 3600), now: now))
        // Brugeren har fjernet den synlige: den skal stadig poppe op ved start
        XCTAssertTrue(EVChargePresence.needsScheduledStart(soon, visibleSince: nil, now: now))
        XCTAssertEqual(EVChargePresence.staleDate(soon, now: now), soon.start)
        XCTAssertEqual(EVChargePresence.nextBackgroundRefresh(late, now: now), now.addingTimeInterval(20 * 60))
    }

    func testLongNightChargeIsScheduledSoItDoesNotVanishHalfway() throws {
        let night = try story(state([vehicle(blocks: [block(7, 12)])]))
        XCTAssertTrue(EVChargePresence.needsScheduledStart(night, visibleSince: now, now: now))
    }

    func testSecondCarKeepsItsPlanWhileFirstCharges() throws {
        let st = try state([vehicle("v1", charging: true), vehicle("v2", blocks: [block(6, 8)])])
        XCTAssertEqual(EVChargePresence.current(in: st, now: now)?.vehicleID, "v1")
        XCTAssertEqual(EVChargePresence.nextPlanned(in: st, now: now)?.vehicleID, "v2")
    }

    func testOldNumbersStayTrueLaterInTheTimeline() throws {
        let later = now.addingTimeInterval(6 * 3600)
        let plan = try XCTUnwrap(state([vehicle(blocks: [block(2, 5)])]).vehicles["v1"])
        let s = EVChargeStory(vehicle: plan, charger: nil, currency: "DKK", now: later, fetchedAt: now)
        XCTAssertEqual(s.start, now.addingTimeInterval(2 * 3600))
        XCTAssertTrue(s.startHasPassed(at: later))
        let away = try XCTUnwrap(state([vehicle(charging: true, extra: #""telemetry":{"time_to_full_hours":3},"#)]).vehicles["v1"])
        XCTAssertEqual(EVChargeStory(vehicle: away, charger: nil, currency: "DKK", now: now.addingTimeInterval(3600), fetchedAt: now).end,
                       now.addingTimeInterval(3 * 3600))
    }

    func testPlannedHoursInBars() {
        let slot = EVPriceSlot(start: iso(3), end: iso(4), price: 1)
        XCTAssertTrue(EVPriceBars.isPlanned(slot, [(now.addingTimeInterval(3.7 * 3600), now.addingTimeInterval(5 * 3600))]))
        XCTAssertFalse(EVPriceBars.isPlanned(slot, [(now.addingTimeInterval(3.9 * 3600), now.addingTimeInterval(5 * 3600))]))
        XCTAssertFalse(EVPriceBars.isPlanned(slot, [(now.addingTimeInterval(4 * 3600), now.addingTimeInterval(5 * 3600))]))
    }

    func testContentFitsActivityLimit() throws {
        let s = try story(state([vehicle(blocks: [block(3, 4), block(5, 6)])], [charger()]))
        XCTAssertLessThan(try JSONEncoder().encode(s).count, 3500)
    }

    func testUnpluggedTeslaWithEngagedLatchIsNotPluggedAndShowsNoPlan() throws {
        let tel = #""telemetry":{"awake":true,"locked":true,"sentry_mode":true,"inside_temp_c":9.9,"is_home":false,"location_name":"Hovedgaden 12","details":{"charge_port_open":false,"charge_port_latch":"Engaged"}},"#
        let st = try state([vehicle(soc: "95", plugged: false, charging: false, blocks: [block(3, 4)], extra: tel)], [charger()])
        let v = try XCTUnwrap(st.vehicles["v1"])
        XCTAssertFalse(v.isEffectivelyPlugged)

        let snap = EVWidgetSnapshot(fetchedAt: now, sourceLabel: "Test", state: st, prices: nil)
        let data = EVWidgetData.car(snap, vehicle: v, design: .garage, now: now)
        XCTAssertFalse(data.story.isPlugged)
        XCTAssertEqual(data.story.phase, .idle)
        XCTAssertTrue(data.blocks.isEmpty)
        XCTAssertEqual(data.locked, true)
        XCTAssertEqual(data.sentryMode, true)
        XCTAssertEqual(data.locationText, "Hovedgaden 12")
        XCTAssertEqual(data.insideTempText, "10°C")
        XCTAssertFalse((data.costText ?? "").hasPrefix("I alt "))
    }

    /// Kablet er taget ud, mens bilen sover: dens egen gamle melding siger stadig åben port og låst stik.
    func testServerDecidesCableNotTheSleepingCar() throws {
        let tel = #""telemetry":{"awake":false,"is_home":true,"details":{"charge_port_open":true,"charge_port_latch":"Engaged"}},"#
        let st = try state([vehicle(soc: "100", plugged: false, charging: false, extra: tel)], [charger(state: "disconnected")])
        XCTAssertFalse(try XCTUnwrap(st.vehicles["v1"]).isEffectivelyPlugged)
        XCTAssertFalse(try story(st).isPlugged)
    }

    func testCableInHomeChargerIsPlugged() throws {
        let tel = #""telemetry":{"awake":true,"locked":true,"is_home":true,"details":{"charge_port_open":true,"charge_port_latch":"Engaged"}},"#
        let st = try state([vehicle(soc: "64", plugged: false, charging: false, blocks: [block(3, 4)], extra: tel)], [charger()])
        let s = try story(st)
        XCTAssertTrue(s.isPlugged)
        XCTAssertEqual(s.phase, .planned)
    }

    /// Starter en rigtig visning i simulatoren, så Dynamic Island kan ses. Kun når EV_LIVE er sat.
    @MainActor
    func testStartLiveActivity() async throws {
        guard ProcessInfo.processInfo.environment["EV_LIVE"] != nil else { throw XCTSkip("EV_LIVE er ikke sat") }
        for old in Activity<EVChargeAttributes>.activities { await old.end(nil, dismissalPolicy: .immediate) }
        let real = Date()
        var s = EVChargeStory(phase: .charging, soc: 71, target: 80, end: real.addingTimeInterval(9000), kw: 11, kwh: 8.4, updatedAt: real, isTesla: true)
        let visible = try Activity.request(attributes: EVChargeAttributes(vehicleID: "v1", vehicleName: "Model 3", startedAt: real),
                                           content: .init(state: s, staleDate: real.addingTimeInterval(1800)), pushType: nil)
        XCTAssertEqual(visible.activityState, .active)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            s.phase = .planned
            s.start = real.addingTimeInterval(9 * 3600)
            let later = try Activity.request(attributes: EVChargeAttributes(vehicleID: "v2", vehicleName: "Bil 2", startedAt: real),
                                             content: .init(state: s, staleDate: s.start), pushType: nil, style: .standard,
                                             alertConfiguration: .init(title: "Planlagt ladestart", body: "Test", sound: .default),
                                             start: real.addingTimeInterval(9 * 3600))
            XCTAssertEqual(later.activityState, .pending)
            await later.end(nil, dismissalPolicy: .immediate)
            XCTAssertFalse(Activity<EVChargeAttributes>.activities.contains { $0.activityState == .pending })
        }
        #endif
        // Hold appen i live, så der kan tages et billede af Dynamic Island fra en anden app. Planlægningen ovenfor
        // skal ske før ventetiden: iOS afviser den, når appen ligger i baggrunden.
        if ProcessInfo.processInfo.environment["EV_LIVE"] == "hold" { try await Task.sleep(for: .seconds(60)) }
    }

    // MARK: - Billeder af alle størrelser (kun når EV_SHOTS er sat)

    @MainActor
    func testRenderGallery() throws {
        guard let dir = ProcessInfo.processInfo.environment["EV_SHOTS"] else { throw XCTSkip("EV_SHOTS er ikke sat") }
        let prices = [1.45, 1.32, 1.18, 0.94, 0.88, 0.92, 1.48, 1.95, 2.35, 2.15, 1.75, 1.62,
                      1.55, 1.49, 1.68, 2.12, 2.68, 2.89, 2.74, 2.31, 1.82, 1.44, 1.21, 1.05]
        let slots = prices.enumerated().map { EVPriceSlot(start: iso(Double($0.offset)), end: iso(Double($0.offset) + 1), price: $0.element) }
        let night = try state([vehicle(blocks: [block(3, 6)])], [charger()])
        let live = try state([vehicle(soc: "71", charging: true, blocks: [block(0, 3)])],
                             [charger(state: "charging", extra: #""power_w":11000,"energy_kwh":8.4,"estimated_finish_at":"\#(iso(2.7))","#)])
        let done = try state([vehicle(soc: "80")])
        let cases: [(String, EVState)] = [
            ("planlagt", night), ("lader", live), ("faerdig", done),
            ("parkeret", try state([vehicle(soc: "57", plugged: false)])),
            ("koerer", try state([vehicle(soc: "47", plugged: false, extra: #""telemetry":{"shift_state":"D","speed_kmh":84},"#)])),
            ("lav", try state([vehicle(soc: "12", plugged: false)])),
            ("fuld", try state([vehicle(soc: "100", plugged: false)])),
        ]
        for design in EVWidgetDesign.allCases {
            for (name, st) in cases {
                var s = try story(st)
                s.design = design
                let v = try XCTUnwrap(st.vehicles["v1"])
                let data = EVCarWidgetData(name: "Model 3", story: s, design: design, rangeKm: v.rangeKm, readyBy: v.readyBy, priceNow: st.priceNow,
                                           slots: slots, blocks: s.isChargeEvent ? v.blocks : [], staleSince: nil)
                let base = "\(dir)/\(design.rawValue)-\(name)"
                try shoot(EVCarSmallView(data: data), 164, 164, 25, design, "\(base)-lille.png")
                try shoot(EVCarMediumView(data: data), 348, 164, 25, design, "\(base)-mellem.png")
                try shoot(EVCarLargeView(data: data), 348, 366, 25, design, "\(base)-stor.png")
                try shoot(EVCarExtraLargeView(data: data), 715, 330, 25, design, "\(base)-ekstra.png")
                try shoot(EVChargeCardView(name: "Model 3", story: s, isStale: false), 372, 146, 28, design, "\(base)-kort.png")
                try shoot(EVLockRectangularView(story: s, staleSince: nil, overdue: false).foregroundStyle(.white), 172, 76, 0, .garage, "\(base)-bred.png")
            }
            var planned = try story(night)
            planned.design = design
            try shoot(EVChargeCardView(name: "Model 3", story: planned, isStale: true), 372, 146, 28, design, "\(dir)/\(design.rawValue)-forsinket-kort.png")
        }
    }

    @MainActor
    private func shoot(_ view: some View, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ design: EVWidgetDesign, _ path: String) throws {
        let renderer = ImageRenderer(content: view.frame(width: w, height: h).background(EVRoomBackground(design: design))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)))
        renderer.scale = 3
        try XCTUnwrap(renderer.uiImage?.pngData()).write(to: URL(fileURLWithPath: path))
    }
}
