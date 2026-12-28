import Foundation

/// De fire Tesla-designs, brugeren kan vælge imellem
enum EVWidgetDesign: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Mørk: bilen under lyset i garagen
    case garage
    /// Lys: procenten på væggen bag bilen
    case showroom
    /// Mørk: helt tæt på stikket med farvet glød på ladeporten
    case port
    /// Lys: som ladeskærmen inde i bilen med P R N D og stort batteri
    case screen

    var id: String { rawValue }
    var isDark: Bool { self == .garage || self == .port }
    var title: String {
        switch self {
        case .garage: "Garagen"
        case .showroom: "Showroom"
        case .port: "Ladeporten"
        case .screen: "Bilens skærm"
        }
    }
}

/// Det, widgets, låseskærm og Dynamic Island fortæller om én bil. Rene data, så alle flader siger det samme.
struct EVChargeStory: Codable, Hashable, Sendable {
    enum Phase: String, Codable, Sendable {
        /// Sat i stikket og planlagt, men lader ikke endnu
        case planned
        case charging
        case finished
        case driving
        case idle
        case fault
    }

    var phase: Phase
    /// nil = serveren kender ikke batteriniveauet
    var soc: Int?
    var target: Int
    var start: Date?
    var end: Date?
    /// Planen har pauser mellem start og slut
    var hasGaps: Bool = false
    var kw: Double = 0
    /// Planlagt: hele planen. Lader: ladet indtil nu. Færdig: ladet i alt.
    var kwh: Double?
    /// Planlagt: hele planen. Lader: resten af planen. Færdig: i alt.
    var cost: Double?
    var currency: String = "DKK"
    var updatedAt: Date
    var design: EVWidgetDesign = .garage
    /// Der er kun studiebilleder af Tesla
    var isTesla: Bool = false
    /// Om ladekablet fysisk sidder i bilen (også når den venter på billig strøm eller er færdig/sat på pause)
    var isPlugged: Bool = false

    /// Skal vises på låseskærmen og i Dynamic Island
    var isChargeEvent: Bool { phase == .planned || phase == .charging }
}

extension EVChargeStory {
    init(vehicle v: EVVehicle, charger: EVCharger?, currency: String, now: Date, fetchedAt: Date? = nil) {
        // Tidslinjen i widgets regner frem i tiden: restladetiden gælder fra det øjeblik, tallene blev hentet
        let asOf = fetchedAt ?? now
        // Er der kun én lader, får alle biler den: brug kun dens tal, når det er denne bil, der sidder i den.
        let own = charger?.activeVehicleID == v.id ? charger : nil
        let allBlocks = v.blocks
            .compactMap { b in b.startDate.flatMap { s in b.endDate.map { (start: s, end: $0) } } }
            .sorted { $0.start < $1.start }
        let blocks = allBlocks.filter { $0.end > now }
        let planEnd = blocks.last?.end
        let gaps = zip(blocks, blocks.dropFirst()).contains { $1.start.timeIntervalSince($0.end) > 60 }

        let isTesla = v.isTeslaVehicle
        let homeChargerPlugged = (v.telemetry?.isHome != false) && (own?.isPlugged == true)
        let pluggedNow = v.isEffectivelyPlugged || homeChargerPlugged
        self.init(phase: .idle, soc: v.soc.map { Int($0.rounded()) }, target: v.displayTargetSoc, currency: currency, updatedAt: asOf,
                  design: EVSharedSettings.widgetDesign, isTesla: isTesla, isPlugged: pluggedNow)

        switch v.activity(charger: charger) {
        case .driving:
            phase = .driving
        case .charging(let power):
            phase = .charging
            kw = (power * 10).rounded() / 10
            hasGaps = gaps
            let away = v.telemetry?.timeToFullHours.flatMap { $0 > 0 ? asOf.addingTimeInterval($0 * 3600) : nil }
            let measured = own == nil ? away : EVJSON.parseDate(own?.estimatedFinishAt)
            // Serverens måling regner med, at der lades uden stop. Har planen pauser, er planens slut den rigtige.
            end = (gaps ? [planEnd, measured] : [measured, planEnd]).compactMap { $0 }.first { $0 > now }
            if let energy = own?.energyKwh, energy > 0 { kwh = energy }
            if own != nil { cost = Self.remainingCost(v.blocks, now: now) }
        case .waitingCheap(let next):
            phase = .planned
            start = [next, blocks.first?.start].compactMap { $0 }.first { $0 > now } ?? blocks.first?.start ?? allBlocks.last?.start
            end = planEnd ?? allBlocks.last?.end
            hasGaps = gaps
            if v.plannedKwh > 0 {
                kwh = v.plannedKwh
                cost = v.plannedCost
            }
        case .finished:
            phase = .finished
            if let report = v.chargeReport, report.kwh > 0 {
                kwh = report.kwh
                cost = report.cost
                end = EVJSON.parseDate(report.finishedAt)
            }
        default:
            phase = .idle
        }
        // Serveren melder også "fejl", når den kun holder igen. Lader bilen, så er det dét, der er vigtigt.
        if own?.fault != nil, phase != .driving, phase != .charging { phase = .fault }
    }

    /// Serveren beholder prisen for hele blokken, til den er slut. Den del, der er gået, trækkes fra her.
    static func remainingCost(_ blocks: [EVPlanBlock], now: Date) -> Double? {
        let parts = blocks.compactMap { b -> Double? in
            guard let start = b.startDate, let end = b.endDate, end > now, end > start else { return nil }
            return b.cost * end.timeIntervalSince(max(start, now)) / end.timeIntervalSince(start)
        }
        return parts.isEmpty ? nil : parts.reduce(0, +)
    }

    /// Sand, når planens starttid er nået, uden at appen har kunnet spørge serveren.
    func startHasPassed(at now: Date) -> Bool {
        phase == .planned && (start.map { $0 <= now } ?? false)
    }

    var isLow: Bool { phase == .idle && (soc.map { $0 <= 20 } ?? false) }

    /// "02:00–05:15", eller "Fra 02:00" når planen har pauser
    var windowText: String? {
        guard let start else { return nil }
        guard let end, !hasGaps else { return "Fra \(EVFormat.time(start))" }
        return "\(EVFormat.time(start))–\(EVFormat.time(end))"
    }
}

/// Bilen og ladningen, som låseskærmen og Dynamic Island skal vise lige nu. Rene regler uden ActivityKit.
enum EVChargePresence {
    struct Item: Equatable {
        let vehicleID: String
        let vehicleName: String
        let story: EVChargeStory
    }

    private static func items(in state: EVState, now: Date) -> [Item] {
        state.sortedVehicles.map { v in
            Item(vehicleID: v.id, vehicleName: v.name,
                 story: EVChargeStory(vehicle: v, charger: state.charger(for: v), currency: state.currency, now: now))
        }
    }

    /// Højst én bil ad gangen: den der lader, ellers den der først skal i gang.
    static func current(in state: EVState, now: Date) -> Item? {
        items(in: state, now: now).first { $0.story.phase == .charging } ?? nextPlanned(in: state, now: now)
    }

    /// Den næste bil, der skal i gang, også mens en anden lader
    static func nextPlanned(in state: EVState, now: Date) -> Item? {
        items(in: state, now: now)
            .filter { $0.story.phase == .planned }
            .min { ($0.story.start ?? .distantFuture) < ($1.story.start ?? .distantFuture) }
    }

    /// iOS lukker en visning efter 8 timer. Når den synlige ikke lever til ladestart, eller der ingen er,
    /// bestilles en, der popper op ved start.
    static func needsScheduledStart(_ story: EVChargeStory, visibleSince: Date?, now: Date) -> Bool {
        guard story.phase == .planned, let start = story.start, start > now.addingTimeInterval(60) else { return false }
        guard let visibleSince else { return true }
        // Den synlige skal holde hele vejen: dør den midt i ladningen, tager den bestilte over ved start
        return max(start, story.end ?? start).timeIntervalSince(visibleSince) > maxVisible
    }

    static let maxVisible: TimeInterval = 7.5 * 3600
    /// Er appen åben, og er visningen ældre end det, startes en frisk, så de 8 timer begynder forfra
    static let renewAfter: TimeInterval = 2 * 3600

    /// Har brugeren selv fjernet visningen, må den ikke dukke op igen, før der sker noget nyt.
    static func mayShow(_ item: Item, last: Shown?, now: Date) -> Bool {
        guard let last, last.vehicleID == item.vehicleID else { return true }
        // En pause midt i en ladning er ikke noget nyt. At ladningen går i gang, er.
        if last.phase == .planned, item.story.phase == .charging { return true }
        return now.timeIntervalSince(last.at) > maxVisible || last.at > now
    }

    struct Shown: Codable, Equatable {
        let vehicleID: String
        let phase: EVChargeStory.Phase
        let at: Date
    }

    /// Hvornår visningen selv skal sige, at tallene er gamle: ved planlagt start, og efter en halv time under ladning.
    static func staleDate(_ story: EVChargeStory, now: Date) -> Date {
        let soon = now.addingTimeInterval(30 * 60)
        if story.phase == .planned { return story.start.flatMap { $0 > now ? $0 : nil } ?? soon }
        return story.end.map { $0 > now ? min($0, soon) : soon } ?? soon
    }

    /// Næste gang appen beder iOS om at måtte opdatere i baggrunden. Også før start: kablet kan være taget ud.
    static func nextBackgroundRefresh(_ story: EVChargeStory, now: Date) -> Date {
        let soon = now.addingTimeInterval(20 * 60)
        guard story.phase == .planned, let start = story.start, start > now else { return soon }
        return min(soon, start.addingTimeInterval(60))
    }
}
