import Foundation

/// Rene regler bag widget-paletten: hvilken bil, hvilke ladetider og hvilke elpriser. Ingen visning her.
enum EVWidgetData {
    /// Så gamle må tallene være, før widgetten skriver, hvornår de er fra
    static let staleAfter: TimeInterval = 45 * 60

    static func staleSince(_ fetchedAt: Date, at date: Date) -> Date? {
        date.timeIntervalSince(fetchedAt) >= staleAfter ? fetchedAt : nil
    }

    /// Bilen en widget viser: den valgte, ellers (hvis `preferCharge`) den der lader eller først skal i gang,
    /// ellers bilen valgt i appen, ellers den første.
    static func vehicle(in state: EVState, chosen: String?, preferred: String?, preferCharge: Bool, now: Date) -> EVVehicle? {
        if let chosen, let match = state.vehicles[chosen] { return match }
        if preferCharge, let item = EVChargePresence.current(in: state, now: now), let v = state.vehicles[item.vehicleID] { return v }
        if let preferred, let match = state.vehicles[preferred] { return match }
        return state.sortedVehicles.first
    }

    static func car(_ snapshot: EVWidgetSnapshot, vehicle v: EVVehicle, design: EVWidgetDesign, now: Date) -> EVCarWidgetData {
        var story = EVChargeStory(vehicle: v, charger: snapshot.state.charger(for: v), currency: snapshot.state.currency,
                                  now: now, fetchedAt: snapshot.fetchedAt)
        story.design = design
        let slots = snapshot.prices?.hourlySlots(from: now, hours: 24) ?? []
        let tel = v.telemetry
        return EVCarWidgetData(
            name: v.name,
            story: story,
            design: design,
            rangeKm: v.rangeKm,
            readyBy: v.readyBy,
            priceNow: priceNow(snapshot, slots: slots, now: now),
            slots: slots,
            // Under kørsel eller parkering er blokkene kun, hvad der ville ske, hvis bilen blev sat til nu
            blocks: story.isChargeEvent ? v.blocks : [],
            staleSince: staleSince(snapshot.fetchedAt, at: now),
            overdue: story.startHasPassed(at: now.addingTimeInterval(-90)),
            locked: tel?.locked,
            sentryMode: tel?.sentryMode,
            climateOn: tel?.climateOn,
            defrostOn: tel?.defrostOn,
            insideTempC: tel?.insideTempC,
            outsideTempC: tel?.outsideTempC,
            isHome: tel?.isHome,
            locationName: tel?.locationName,
            openLabels: tel?.details?.openLabels ?? [],
            telemetryUpdatedAt: EVJSON.parseDate(tel?.updatedAt)
        )
    }

    /// Serverens "pris nu" gælder kun det kvarter, den blev hentet i. Senere punkter slår prisen op i listen.
    static func priceNow(_ snapshot: EVWidgetSnapshot, slots: [EVPriceSlot], now: Date) -> Double? {
        func quarter(_ d: Date) -> Int { Int((d.timeIntervalSince1970 / 900).rounded(.down)) }
        if quarter(now) == quarter(snapshot.fetchedAt), let price = snapshot.state.priceNow { return price }
        return snapshot.prices?.price(at: now) ?? current(slots, now: now)?.price
    }

    /// Timen, `now` ligger i. nil hvis listen ikke dækker den: en senere pris må ikke stå som "nu".
    static func current(_ slots: [EVPriceSlot], now: Date) -> EVPriceSlot? {
        slots.first { slot in
            guard let s = slot.startDate else { return false }
            return s <= now && now < (slot.endDate ?? s.addingTimeInterval(3600))
        }
    }
}

/// En sammenhængende ladeperiode i planen
struct EVChargeWindow: Equatable, Identifiable {
    let start: Date
    let end: Date
    let kwh: Double
    let cost: Double

    var id: Date { start }
    var text: String { "\(EVFormat.time(start))–\(EVFormat.time(end))" }

    /// Blokke, der hænger sammen, slås sammen. Overståede udelades.
    static func upcoming(_ blocks: [EVPlanBlock], now: Date) -> [EVChargeWindow] {
        let sorted = blocks
            .compactMap { b -> EVChargeWindow? in
                guard let s = b.startDate, let e = b.endDate, e > now, e > s else { return nil }
                return EVChargeWindow(start: s, end: e, kwh: b.kwh, cost: b.cost)
            }
            .sorted { $0.start < $1.start }
        return sorted.reduce(into: []) { result, next in
            if let last = result.last, next.start.timeIntervalSince(last.end) <= 60 {
                result[result.count - 1] = EVChargeWindow(start: last.start, end: max(last.end, next.end),
                                                          kwh: last.kwh + next.kwh, cost: last.cost + next.cost)
            } else {
                result.append(next)
            }
        }
    }
}

/// Elpriserne fra nu og et døgn frem, set fra én bil (dens plan markeres)
struct EVPriceOutlook {
    let design: EVWidgetDesign
    /// Timepriser fra og med den igangværende time
    let slots: [EVPriceSlot]
    let priceNow: Double
    let currency: String
    let car: EVCarWidgetData?
    let staleSince: Date?

    /// nil = der er ingen pris for den time, vi står i
    init?(snapshot: EVWidgetSnapshot, car: EVCarWidgetData?, design: EVWidgetDesign, now: Date) {
        let slots = snapshot.prices?.hourlySlots(from: now, hours: 24) ?? []
        guard let slot = EVWidgetData.current(slots, now: now) else { return nil }
        self.design = design
        self.slots = slots
        self.priceNow = EVWidgetData.priceNow(snapshot, slots: slots, now: now) ?? slot.price
        self.currency = snapshot.prices?.currency ?? snapshot.state.currency
        self.car = car
        self.staleSince = EVWidgetData.staleSince(snapshot.fetchedAt, at: now)
    }

    var cheapest: EVPriceSlot? { slots.min { $0.price < $1.price } }
    var dearest: EVPriceSlot? { slots.max { $0.price < $1.price } }

    /// De billigste timer, vist i den rækkefølge, de kommer
    func cheapestHours(_ count: Int) -> [EVPriceSlot] {
        slots.sorted { ($0.price, $0.start) < ($1.price, $1.start) }
            .prefix(count)
            .sorted { ($0.startDate ?? .distantPast) < ($1.startDate ?? .distantPast) }
    }

    /// Prisen nu mellem døgnets laveste (0) og højeste (1)
    var level: Double {
        guard let low = cheapest?.price, let high = dearest?.price, high - low > 0.001 else { return 0.5 }
        return min(1, max(0, (priceNow - low) / (high - low)))
    }

    var levelText: String { level < 0.34 ? "Billigt lige nu" : (level < 0.67 ? "Middel lige nu" : "Dyrt lige nu") }

    var unit: String { currency == "DKK" ? "kr/kWh" : "\(currency)/kWh" }
}
