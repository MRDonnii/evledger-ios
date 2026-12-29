import Foundation
import SwiftUI

// MARK: - Fleksibel JSON-hjælper

/// Afkoder tal, der kan ankomme som Double, Int eller String fra backend.
enum EVJSON {
    static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static let isoStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parseDate(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        if let d = isoWithFractional.date(from: raw) { return d }
        if let d = isoStandard.date(from: raw) { return d }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for fmt in ["yyyy-MM-dd'T'HH:mm:ssXXXXX", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"] {
            df.dateFormat = fmt
            if let d = df.date(from: raw) { return d }
        }
        return nil
    }
}

extension KeyedDecodingContainer {
    func decodeLossyDouble(forKey key: Key) -> Double? {
        if let v = try? decodeIfPresent(Double.self, forKey: key) { return v }
        if let i = try? decodeIfPresent(Int.self, forKey: key) { return Double(i) }
        if let s = try? decodeIfPresent(String.self, forKey: key) {
            return Double(s.replacingOccurrences(of: ",", with: "."))
        }
        return nil
    }

    func decodeLossyInt(forKey key: Key) -> Int? {
        if let i = try? decodeIfPresent(Int.self, forKey: key) { return i }
        if let d = try? decodeIfPresent(Double.self, forKey: key) { return Int(d.rounded()) }
        if let s = try? decodeIfPresent(String.self, forKey: key) { return Int(s) }
        return nil
    }

    func decodeLossyBool(forKey key: Key) -> Bool? {
        if let b = try? decodeIfPresent(Bool.self, forKey: key) { return b }
        if let i = try? decodeIfPresent(Int.self, forKey: key) { return i != 0 }
        if let s = try? decodeIfPresent(String.self, forKey: key) {
            let l = s.lowercased()
            if ["1", "true", "yes", "on"].contains(l) { return true }
            if ["0", "false", "no", "off"].contains(l) { return false }
        }
        return nil
    }
}

// MARK: - Auth & Health

struct EVHealthResponse: Codable, Sendable {
    let status: String
    let version: String?
    let setupRequired: Bool?
    let ocppPort: Int?
    let ocppConnected: Int?
    let haConnected: Bool?
    let priceSource: String?

    enum CodingKeys: String, CodingKey {
        case status, version
        case setupRequired = "setup_required"
        case ocppPort = "ocpp_port"
        case ocppConnected = "ocpp_connected"
        case haConnected = "ha_connected"
        case priceSource = "price_source"
    }
}

struct EVUser: Codable, Sendable, Equatable {
    let id: String
    let username: String
    let role: String
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case id, username, role
        case displayName = "display_name"
    }
}

struct EVAuthMeResponse: Codable, Sendable {
    let setupRequired: Bool?
    let user: EVUser?

    enum CodingKeys: String, CodingKey {
        case setupRequired = "setup_required"
        case user
    }
}

struct EVLoginResponse: Codable, Sendable {
    let ok: Bool?
    let mfaRequired: Bool?
    let ticket: String?
    let user: EVUser?

    enum CodingKeys: String, CodingKey {
        case ok
        case mfaRequired = "mfa_required"
        case ticket, user
    }
}

struct EVCreatedAPIKey: Codable, Sendable {
    let id: String
    let name: String
    let prefix: String
    let role: String
    let apiKey: String

    enum CodingKeys: String, CodingKey {
        case id, name, prefix, role
        case apiKey = "api_key"
    }
}

// MARK: - Live State (/api/state)

struct EVGuestChargeState: Codable, Sendable, Equatable {
    let active: Bool
    let chargerID: String?
    let chargerName: String?
    let guestName: String?
    let startedAt: String?
    let amps: Int?
    let maxKwh: Double?
    let priceOverride: Double?
    let autoStopOnUnplug: Bool
    let kwhDelivered: Double
    let costAccrued: Double
    let currency: String?
    let powerKw: Double

    enum CodingKeys: String, CodingKey {
        case active
        case chargerID = "charger_id"
        case chargerName = "charger_name"
        case guestName = "guest_name"
        case startedAt = "started_at"
        case amps
        case maxKwh = "max_kwh"
        case priceOverride = "price_override"
        case autoStopOnUnplug = "auto_stop_on_unplug"
        case kwhDelivered = "kwh_delivered"
        case costAccrued = "cost_accrued"
        case currency
        case powerKw = "power_kw"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        active = c.decodeLossyBool(forKey: .active) ?? false
        chargerID = try? c.decodeIfPresent(String.self, forKey: .chargerID)
        chargerName = try? c.decodeIfPresent(String.self, forKey: .chargerName)
        guestName = try? c.decodeIfPresent(String.self, forKey: .guestName)
        startedAt = try? c.decodeIfPresent(String.self, forKey: .startedAt)
        amps = c.decodeLossyInt(forKey: .amps)
        maxKwh = c.decodeLossyDouble(forKey: .maxKwh)
        priceOverride = c.decodeLossyDouble(forKey: .priceOverride)
        autoStopOnUnplug = c.decodeLossyBool(forKey: .autoStopOnUnplug) ?? true
        kwhDelivered = c.decodeLossyDouble(forKey: .kwhDelivered) ?? 0
        costAccrued = c.decodeLossyDouble(forKey: .costAccrued) ?? 0
        currency = try? c.decodeIfPresent(String.self, forKey: .currency)
        powerKw = c.decodeLossyDouble(forKey: .powerKw) ?? 0
    }
}

struct EVState: Codable, Sendable {
    let updatedAt: String?
    let priceNow: Double?
    let co2Now: Double?
    let priceSource: String?
    let currency: String
    let site: EVSiteState?
    let guest: EVGuestChargeState?
    let chargers: [String: EVCharger]
    let vehicles: [String: EVVehicle]
    let circuits: [EVCircuit]
    let ocppConnected: [String]
    let dryRun: Bool
    let refundEnabled: Bool
    let refundRateKr: Double

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
        case priceNow = "price_now"
        case co2Now = "co2_now"
        case priceSource = "price_source"
        case currency, site, guest, chargers, vehicles, circuits
        case ocppConnected = "ocpp_connected"
        case dryRun = "dry_run"
        case refundEnabled = "refund_enabled"
        case refundRateKr = "refund_rate_kr"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
        priceNow = c.decodeLossyDouble(forKey: .priceNow)
        co2Now = c.decodeLossyDouble(forKey: .co2Now)
        priceSource = try c.decodeIfPresent(String.self, forKey: .priceSource)
        currency = (try? c.decodeIfPresent(String.self, forKey: .currency)) ?? "DKK"
        site = try? c.decodeIfPresent(EVSiteState.self, forKey: .site)
        guest = try? c.decodeIfPresent(EVGuestChargeState.self, forKey: .guest)
        chargers = (try? c.decodeIfPresent([String: EVCharger].self, forKey: .chargers)) ?? [:]
        vehicles = (try? c.decodeIfPresent([String: EVVehicle].self, forKey: .vehicles)) ?? [:]
        circuits = (try? c.decodeIfPresent([EVCircuit].self, forKey: .circuits)) ?? []
        ocppConnected = (try? c.decodeIfPresent([String].self, forKey: .ocppConnected)) ?? []
        dryRun = c.decodeLossyBool(forKey: .dryRun) ?? false
        refundEnabled = c.decodeLossyBool(forKey: .refundEnabled) ?? false
        refundRateKr = c.decodeLossyDouble(forKey: .refundRateKr) ?? 0
    }

    var sortedVehicles: [EVVehicle] {
        vehicles.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var sortedChargers: [EVCharger] {
        chargers.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func charger(for vehicle: EVVehicle) -> EVCharger? {
        if let exact = chargers.values.first(where: { $0.activeVehicleID == vehicle.id }) {
            return exact
        }
        if chargers.count == 1 { return chargers.values.first }
        return nil
    }
}

struct EVSiteState: Codable, Sendable {
    let gridW: Double?
    let pvW: Double?
    let houseW: Double?
    let batteryW: Double?
    let batterySoc: Double?
    let batteryGridLocked: Bool
    let hasSolar: Bool
    let hasBattery: Bool
    let surplusW: Double?
    let sunToCarW: Double?
    let chargerTotalW: Double?
    let online: Bool

    enum CodingKeys: String, CodingKey {
        case gridW = "grid_w"
        case pvW = "pv_w"
        case houseW = "house_w"
        case batteryW = "battery_w"
        case batterySoc = "battery_soc"
        case batteryGridLocked = "battery_grid_locked"
        case hasSolar = "has_solar"
        case hasBattery = "has_battery"
        case surplusW = "surplus_w"
        case sunToCarW = "sun_to_car_w"
        case chargerTotalW = "charger_total_w"
        case online
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        gridW = c.decodeLossyDouble(forKey: .gridW)
        pvW = c.decodeLossyDouble(forKey: .pvW)
        houseW = c.decodeLossyDouble(forKey: .houseW)
        batteryW = c.decodeLossyDouble(forKey: .batteryW)
        batterySoc = c.decodeLossyDouble(forKey: .batterySoc)
        batteryGridLocked = c.decodeLossyBool(forKey: .batteryGridLocked) ?? false
        hasSolar = c.decodeLossyBool(forKey: .hasSolar) ?? false
        hasBattery = c.decodeLossyBool(forKey: .hasBattery) ?? false
        surplusW = c.decodeLossyDouble(forKey: .surplusW)
        sunToCarW = c.decodeLossyDouble(forKey: .sunToCarW)
        chargerTotalW = c.decodeLossyDouble(forKey: .chargerTotalW)
        online = c.decodeLossyBool(forKey: .online) ?? false
    }
}

struct EVTelemetryDetails: Codable, Sendable, Equatable {
    let doorFL: Bool?
    let doorFR: Bool?
    let doorRL: Bool?
    let doorRR: Bool?
    let frunkOpen: Bool?
    let trunkOpen: Bool?
    let windowFL: Bool?
    let windowFR: Bool?
    let windowRL: Bool?
    let windowRR: Bool?
    let chargePortOpen: Bool?
    let chargePortLatch: String?
    let carVersion: String?
    let climateKeeper: String?
    let frontDefrost: Bool?
    let rearDefrost: Bool?
    let tpmsFL: Double?
    let tpmsFR: Double?
    let tpmsRL: Double?
    let tpmsRR: Double?
    let chargingAmps: Int?
    let chargingAmpsMax: Int?
    let chargeEnergyAdded: Double?
    let preconditioning: Bool?
    let valetMode: Bool?
    let speedLimitActive: Bool?
    let speedLimitKmh: Double?
    let swUpdateStatus: String?
    let swUpdateVersion: String?
    let swUpdateDownloadPct: Int?
    let swUpdateInstallPct: Int?

    enum CodingKeys: String, CodingKey {
        case doorFL = "door_fl"
        case doorFR = "door_fr"
        case doorRL = "door_rl"
        case doorRR = "door_rr"
        case frunkOpen = "frunk_open"
        case trunkOpen = "trunk_open"
        case windowFL = "window_fl"
        case windowFR = "window_fr"
        case windowRL = "window_rl"
        case windowRR = "window_rr"
        case chargePortOpen = "charge_port_open"
        case chargePortLatch = "charge_port_latch"
        case carVersion = "car_version"
        case climateKeeper = "climate_keeper"
        case frontDefrost = "front_defrost"
        case rearDefrost = "rear_defrost"
        case tpmsFL = "tpms_fl"
        case tpmsFR = "tpms_fr"
        case tpmsRL = "tpms_rl"
        case tpmsRR = "tpms_rr"
        case chargingAmps = "charging_amps"
        case chargingAmpsMax = "charging_amps_max"
        case chargeEnergyAdded = "charge_energy_added"
        case preconditioning
        case valetMode = "valet_mode"
        case speedLimitActive = "speed_limit_active"
        case speedLimitKmh = "speed_limit_kmh"
        case swUpdateStatus = "sw_update_status"
        case swUpdateVersion = "sw_update_version"
        case swUpdateDownloadPct = "sw_update_download_pct"
        case swUpdateInstallPct = "sw_update_install_pct"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        doorFL = c.decodeLossyBool(forKey: .doorFL)
        doorFR = c.decodeLossyBool(forKey: .doorFR)
        doorRL = c.decodeLossyBool(forKey: .doorRL)
        doorRR = c.decodeLossyBool(forKey: .doorRR)
        frunkOpen = c.decodeLossyBool(forKey: .frunkOpen)
        trunkOpen = c.decodeLossyBool(forKey: .trunkOpen)
        windowFL = c.decodeLossyBool(forKey: .windowFL)
        windowFR = c.decodeLossyBool(forKey: .windowFR)
        windowRL = c.decodeLossyBool(forKey: .windowRL)
        windowRR = c.decodeLossyBool(forKey: .windowRR)
        chargePortOpen = c.decodeLossyBool(forKey: .chargePortOpen)
        chargePortLatch = try? c.decodeIfPresent(String.self, forKey: .chargePortLatch)
        carVersion = try? c.decodeIfPresent(String.self, forKey: .carVersion)
        climateKeeper = try? c.decodeIfPresent(String.self, forKey: .climateKeeper)
        frontDefrost = c.decodeLossyBool(forKey: .frontDefrost)
        rearDefrost = c.decodeLossyBool(forKey: .rearDefrost)
        tpmsFL = c.decodeLossyDouble(forKey: .tpmsFL)
        tpmsFR = c.decodeLossyDouble(forKey: .tpmsFR)
        tpmsRL = c.decodeLossyDouble(forKey: .tpmsRL)
        tpmsRR = c.decodeLossyDouble(forKey: .tpmsRR)
        chargingAmps = c.decodeLossyInt(forKey: .chargingAmps)
        chargingAmpsMax = c.decodeLossyInt(forKey: .chargingAmpsMax)
        chargeEnergyAdded = c.decodeLossyDouble(forKey: .chargeEnergyAdded)
        preconditioning = c.decodeLossyBool(forKey: .preconditioning)
        valetMode = c.decodeLossyBool(forKey: .valetMode)
        speedLimitActive = c.decodeLossyBool(forKey: .speedLimitActive)
        speedLimitKmh = c.decodeLossyDouble(forKey: .speedLimitKmh)
        swUpdateStatus = try? c.decodeIfPresent(String.self, forKey: .swUpdateStatus)
        swUpdateVersion = try? c.decodeIfPresent(String.self, forKey: .swUpdateVersion)
        swUpdateDownloadPct = c.decodeLossyInt(forKey: .swUpdateDownloadPct)
        swUpdateInstallPct = c.decodeLossyInt(forKey: .swUpdateInstallPct)
    }


    var openLabels: [String] {
        var out: [String] = []
        if doorFL == true { out.append("Førerdør") }
        if doorFR == true { out.append("Passagerdør") }
        if doorRL == true { out.append("Bagdør V") }
        if doorRR == true { out.append("Bagdør H") }
        if frunkOpen == true { out.append("Frunk") }
        if trunkOpen == true { out.append("Bagklap") }
        if windowFL == true || windowFR == true || windowRL == true || windowRR == true {
            out.append("Vinduer")
        }
        return out
    }
}

struct EVTelemetry: Codable, Sendable, Equatable {
    let awake: Bool?
    let locked: Bool?
    let climateOn: Bool?
    let sentryMode: Bool?
    let defrostOn: Bool?
    let insideTempC: Double?
    let outsideTempC: Double?
    let driverTempC: Double?
    let odometerKm: Double?
    let shiftState: String?
    let speedKmh: Double?
    let latitude: Double?
    let longitude: Double?
    /// Kørselsretning i grader (0 = nord, 90 = øst)
    let heading: Double?
    let chargeLimitSoc: Double?
    let chargePortOpen: Bool?
    let chargingState: String?
    let chargerPowerKw: Double?
    let timeToFullHours: Double?
    let isHome: Bool?
    let locationName: String?
    let updatedAt: String?
    let details: EVTelemetryDetails?

    enum CodingKeys: String, CodingKey {
        case awake, locked, details, heading
        case climateOn = "climate_on"
        case sentryMode = "sentry_mode"
        case defrostOn = "defrost_on"
        case insideTempC = "inside_temp_c"
        case outsideTempC = "outside_temp_c"
        case driverTempC = "driver_temp_c"
        case odometerKm = "odometer_km"
        case shiftState = "shift_state"
        case speedKmh = "speed_kmh"
        case latitude, longitude
        case chargeLimitSoc = "charge_limit_soc"
        case chargePortOpen = "charge_port_open"
        case chargingState = "charging_state"
        case chargerPowerKw = "charger_power_kw"
        case timeToFullHours = "time_to_full_hours"
        case isHome = "is_home"
        case locationName = "location_name"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        awake = c.decodeLossyBool(forKey: .awake)
        locked = c.decodeLossyBool(forKey: .locked)
        climateOn = c.decodeLossyBool(forKey: .climateOn)
        sentryMode = c.decodeLossyBool(forKey: .sentryMode)
        defrostOn = c.decodeLossyBool(forKey: .defrostOn)
        insideTempC = c.decodeLossyDouble(forKey: .insideTempC)
        outsideTempC = c.decodeLossyDouble(forKey: .outsideTempC)
        driverTempC = c.decodeLossyDouble(forKey: .driverTempC)
        odometerKm = c.decodeLossyDouble(forKey: .odometerKm)
        shiftState = try? c.decodeIfPresent(String.self, forKey: .shiftState)
        speedKmh = c.decodeLossyDouble(forKey: .speedKmh)
        latitude = c.decodeLossyDouble(forKey: .latitude)
        longitude = c.decodeLossyDouble(forKey: .longitude)
        heading = c.decodeLossyDouble(forKey: .heading)
        chargeLimitSoc = c.decodeLossyDouble(forKey: .chargeLimitSoc)
        chargePortOpen = c.decodeLossyBool(forKey: .chargePortOpen)
        chargingState = try? c.decodeIfPresent(String.self, forKey: .chargingState)
        chargerPowerKw = c.decodeLossyDouble(forKey: .chargerPowerKw)
        timeToFullHours = c.decodeLossyDouble(forKey: .timeToFullHours)
        isHome = c.decodeLossyBool(forKey: .isHome)
        locationName = try? c.decodeIfPresent(String.self, forKey: .locationName)
        updatedAt = try? c.decodeIfPresent(String.self, forKey: .updatedAt)
        details = try? c.decodeIfPresent(EVTelemetryDetails.self, forKey: .details)
    }

    var isDriving: Bool {
        let s = (shiftState ?? "").uppercased()
        return s == "D" || s == "R" || s == "N" || (speedKmh ?? 0) >= 2
    }
}

struct EVPlanBlock: Codable, Sendable, Identifiable, Equatable {
    let start: String
    let end: String
    let kwh: Double
    let cost: Double
    let kw: Double?
    let amps: Int?
    let throttled: Bool

    var id: String { "\(start)-\(end)" }
    var startDate: Date? { EVJSON.parseDate(start) }
    var endDate: Date? { EVJSON.parseDate(end) }

    enum CodingKeys: String, CodingKey {
        case start, end, kwh, cost, kw, amps, throttled
    }

    init(start: String, end: String, kwh: Double, cost: Double, kw: Double?, amps: Int?, throttled: Bool) {
        self.start = start
        self.end = end
        self.kwh = kwh
        self.cost = cost
        self.kw = kw
        self.amps = amps
        self.throttled = throttled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = (try? c.decode(String.self, forKey: .start)) ?? ""
        end = (try? c.decode(String.self, forKey: .end)) ?? ""
        kwh = c.decodeLossyDouble(forKey: .kwh) ?? 0
        cost = c.decodeLossyDouble(forKey: .cost) ?? 0
        kw = c.decodeLossyDouble(forKey: .kw)
        amps = c.decodeLossyInt(forKey: .amps)
        throttled = c.decodeLossyBool(forKey: .throttled) ?? false
    }
}

struct EVSkipAdvice: Codable, Sendable, Equatable {
    let skipTargetSoc: Int
    let savedKr: Double
    let skippedBlocks: Int
    let text: String

    enum CodingKeys: String, CodingKey {
        case skipTargetSoc = "skip_target_soc"
        case savedKr = "saved_kr"
        case skippedBlocks = "skipped_blocks"
        case text
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        skipTargetSoc = c.decodeLossyInt(forKey: .skipTargetSoc) ?? 80
        savedKr = c.decodeLossyDouble(forKey: .savedKr) ?? 0
        skippedBlocks = c.decodeLossyInt(forKey: .skippedBlocks) ?? 1
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
    }
}

struct EVCheapFill: Codable, Sendable, Equatable {
    let night: String
    let tonight: Bool
    let targetSoc: Int
    let normalTargetSoc: Int
    let savingKr: Double
    let savingPct: Int
    let price: Double
    let extraKwh: Double
    let estimated: Bool
    let skipNames: [String]
    let windowStart: String?
    let until: String?
    let text: String
    let answer: String?

    enum CodingKeys: String, CodingKey {
        case night, tonight, price, estimated, until, text, answer
        case targetSoc = "target_soc"
        case normalTargetSoc = "normal_target_soc"
        case savingKr = "saving_kr"
        case savingPct = "saving_pct"
        case extraKwh = "extra_kwh"
        case skipNames = "skip_names"
        case windowStart = "window_start"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        night = (try? c.decode(String.self, forKey: .night)) ?? ""
        tonight = c.decodeLossyBool(forKey: .tonight) ?? false
        targetSoc = c.decodeLossyInt(forKey: .targetSoc) ?? 100
        normalTargetSoc = c.decodeLossyInt(forKey: .normalTargetSoc) ?? 80
        savingKr = c.decodeLossyDouble(forKey: .savingKr) ?? 0
        savingPct = c.decodeLossyInt(forKey: .savingPct) ?? 0
        price = c.decodeLossyDouble(forKey: .price) ?? 0
        extraKwh = c.decodeLossyDouble(forKey: .extraKwh) ?? 0
        estimated = c.decodeLossyBool(forKey: .estimated) ?? false
        skipNames = (try? c.decodeIfPresent([String].self, forKey: .skipNames)) ?? []
        windowStart = try? c.decodeIfPresent(String.self, forKey: .windowStart)
        until = try? c.decodeIfPresent(String.self, forKey: .until)
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        answer = try? c.decodeIfPresent(String.self, forKey: .answer)
    }
}

struct EVChargeReport: Codable, Sendable, Equatable {
    let sessionID: String?
    let phase: String?
    let vehicleName: String?
    let startedAt: String?
    let finishedAt: String?
    let socStart: Double?
    let socEnd: Double?
    let targetSoc: Double?
    let reached: Bool?
    let kwh: Double
    let cost: Double
    let avgPrice: Double?
    let currency: String
    let solarSharePct: Double?
    let saved: Double?
    let avgKw: Double?
    let maxKw: Double?
    let starts: Int?

    enum CodingKeys: String, CodingKey {
        case phase, reached, kwh, cost, currency, saved, starts
        case sessionID = "session_id"
        case vehicleName = "vehicle_name"
        case startedAt = "started_at"
        case finishedAt = "finished_at"
        case socStart = "soc_start"
        case socEnd = "soc_end"
        case targetSoc = "target_soc"
        case avgPrice = "avg_price"
        case solarSharePct = "solar_share_pct"
        case avgKw = "avg_kw"
        case maxKw = "max_kw"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionID = try? c.decodeIfPresent(String.self, forKey: .sessionID)
        phase = try? c.decodeIfPresent(String.self, forKey: .phase)
        vehicleName = try? c.decodeIfPresent(String.self, forKey: .vehicleName)
        startedAt = try? c.decodeIfPresent(String.self, forKey: .startedAt)
        finishedAt = try? c.decodeIfPresent(String.self, forKey: .finishedAt)
        socStart = c.decodeLossyDouble(forKey: .socStart)
        socEnd = c.decodeLossyDouble(forKey: .socEnd)
        targetSoc = c.decodeLossyDouble(forKey: .targetSoc)
        reached = c.decodeLossyBool(forKey: .reached)
        kwh = c.decodeLossyDouble(forKey: .kwh) ?? 0
        cost = c.decodeLossyDouble(forKey: .cost) ?? 0
        avgPrice = c.decodeLossyDouble(forKey: .avgPrice)
        currency = (try? c.decodeIfPresent(String.self, forKey: .currency)) ?? "DKK"
        solarSharePct = c.decodeLossyDouble(forKey: .solarSharePct)
        saved = c.decodeLossyDouble(forKey: .saved)
        avgKw = c.decodeLossyDouble(forKey: .avgKw)
        maxKw = c.decodeLossyDouble(forKey: .maxKw)
        starts = c.decodeLossyInt(forKey: .starts)
    }
}

struct EVCommuteAdvice: Codable, Sendable, Equatable {
    let canWaitDays: Int?
    let summaryText: String?
    let recommendation: String?
    let lfpTip: String?
    let bestDayLabel: String?
    let bestPrice: Double?
    let savingsKr: Double?

    enum CodingKeys: String, CodingKey {
        case canWaitDays = "can_wait_days"
        case summaryText = "summary"
        case recommendation
        case lfpTip = "lfp_tip"
        case bestDayLabel = "best_day_label"
        case bestPrice = "best_price"
        case savingsKr = "savings_kr"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        canWaitDays = c.decodeLossyInt(forKey: .canWaitDays)
        summaryText = try? c.decodeIfPresent(String.self, forKey: .summaryText)
        recommendation = try? c.decodeIfPresent(String.self, forKey: .recommendation)
        lfpTip = try? c.decodeIfPresent(String.self, forKey: .lfpTip)
        bestDayLabel = try? c.decodeIfPresent(String.self, forKey: .bestDayLabel)
        bestPrice = c.decodeLossyDouble(forKey: .bestPrice)
        savingsKr = c.decodeLossyDouble(forKey: .savingsKr)
    }
}

enum EVChargeMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case smart = "smart"
    case priceCap = "price_cap"
    case schedule = "schedule"
    case now = "now"
    case solar = "solar"
    case pause = "pause"
    case off = "off"
    case manual = "manual"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .smart: "Smart"
        case .priceCap: "Smart"
        case .schedule: "Ugeplan"
        case .now: "Lad nu"
        case .solar: "Smart"
        case .pause: "Stop"
        case .off: "Stop"
        case .manual: "Styr selv"
        }
    }
    var shortTitle: String {
        switch self {
        case .smart: "Smart"
        case .priceCap: "Smart"
        case .schedule: "Ugeplan"
        case .now: "Lad nu"
        case .solar: "Smart"
        case .pause: "Stop"
        case .off: "Stop"
        case .manual: "Styr selv"
        }
    }
    var subtitle: String {
        switch self {
        case .smart: "Følger planen"
        case .priceCap: "Følger planen"
        case .schedule: "Ugeplan"
        case .now: "Starter med det samme"
        case .solar: "Følger planen"
        case .pause: "Lader ikke"
        case .off: "Lader ikke"
        case .manual: "EV Ledger gør intet"
        }
    }
    var symbol: String {
        switch self {
        case .smart: "bolt.fill"
        case .priceCap: "bolt.fill"
        case .schedule: "calendar"
        case .now: "flame.fill"
        case .solar: "bolt.fill"
        case .pause: "stop.fill"
        case .off: "stop.fill"
        case .manual: "hand.raised.fill"
        }
    }
}

/// Samlet live-aktivitet for bilen (bruges ens i Overblik, Widgets og Låseskærm).
enum EVVehicleActivity: Equatable, Sendable {
    case driving(speedKmh: Double?)
    case charging(kw: Double)
    case waitingCheap(nextStart: Date?)
    case finished
    case pluggedIdle
    case parkedHome
    case parkedAway(location: String?)
    case sleeping
    case offline

    var label: String {
        switch self {
        case .driving(let speed):
            if let speed, speed >= 2 { return "Ude at køre · \(Int(speed.rounded())) km/t" }
            return "Ude at køre"
        case .charging(let kw):
            if kw >= 0.2 { return "Lader nu · \(EVFormat.kw(kw))" }
            return "Lader nu"
        case .waitingCheap(let next):
            if let next { return "Venter · kl. \(EVFormat.time(next))" }
            return "Venter på billig strøm"
        case .finished:
            return "Færdigladet"
        case .pluggedIdle:
            return "Tilsluttet"
        case .parkedHome:
            return "Hjemme · Parkeret"
        case .parkedAway(let loc):
            if let loc, !loc.isEmpty { return "Parkeret · \(loc)" }
            return "Parkeret ude"
        case .sleeping:
            return "Sover"
        case .offline:
            return "Offline"
        }
    }

    var shortLabel: String {
        switch self {
        case .driving: "Ude at køre"
        case .charging(let kw): kw >= 0.2 ? "Lader \(EVFormat.kw(kw))" : "Lader nu"
        case .waitingCheap(let next):
            if let next { "Kl. \(EVFormat.time(next))" } else { "Venter" }
        case .finished: "Færdig"
        case .pluggedIdle: "Tilsluttet"
        case .parkedHome: "Hjemme"
        case .parkedAway: "Parkeret"
        case .sleeping: "Sover"
        case .offline: "Offline"
        }
    }

    var symbol: String {
        switch self {
        case .driving: "car.side.fill"
        case .charging: "bolt.fill"
        case .waitingCheap: "clock.fill"
        case .finished: "checkmark.circle.fill"
        case .pluggedIdle: "powerplug.fill"
        case .parkedHome: "house.fill"
        case .parkedAway: "mappin.circle.fill"
        case .sleeping: "moon.zzz.fill"
        case .offline: "wifi.slash"
        }
    }

    var tint: Color {
        switch self {
        case .driving: EVColors.cyan
        case .charging: EVColors.emerald
        case .waitingCheap: EVColors.amber
        case .finished: EVColors.emerald
        case .pluggedIdle: EVColors.cyan
        case .parkedHome: EVColors.muted
        case .parkedAway: EVColors.muted
        case .sleeping: EVColors.muted
        case .offline: EVColors.danger
        }
    }
}

struct EVClimatePlan: Codable, Sendable, Equatable {
    let onceAt: String?
    let onceUnix: Int?
    let weeklyEnabled: Bool
    let weeklyTime: String
    let weeklyDays: [Int]
    let tempC: Double
    let leadMinutes: Int
    let stopAfterMin: Int
    let minBatteryPct: Int
    let allowAway: Bool
    let holdBattery: Bool
    let defrost: Bool
    let statusText: String?
    let activeKind: String?
    let activeGoalAt: String?
    let activeStartAt: String?
    let haSynced: Bool

    enum CodingKeys: String, CodingKey {
        case onceAt = "once_at"
        case onceUnix = "once_unix"
        case weeklyEnabled = "weekly_enabled"
        case weeklyTime = "weekly_time"
        case weeklyDays = "weekly_days"
        case tempC = "temp_c"
        case leadMinutes = "lead_minutes"
        case stopAfterMin = "stop_after_minutes"
        case minBatteryPct = "min_battery_pct"
        case allowAway = "allow_away"
        case holdBattery = "hold_battery"
        case defrost
        case statusText = "status_text"
        case activeKind = "active_kind"
        case activeGoalAt = "active_goal_at"
        case activeStartAt = "active_start_at"
        case haSynced = "ha_synced"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onceAt = try? c.decodeIfPresent(String.self, forKey: .onceAt)
        onceUnix = c.decodeLossyInt(forKey: .onceUnix)
        weeklyEnabled = c.decodeLossyBool(forKey: .weeklyEnabled) ?? false
        weeklyTime = (try? c.decodeIfPresent(String.self, forKey: .weeklyTime)) ?? "07:00"
        weeklyDays = (try? c.decodeIfPresent([Int].self, forKey: .weeklyDays)) ?? [1, 2, 3, 4, 5]
        tempC = c.decodeLossyDouble(forKey: .tempC) ?? 21.0
        leadMinutes = c.decodeLossyInt(forKey: .leadMinutes) ?? 20
        stopAfterMin = c.decodeLossyInt(forKey: .stopAfterMin) ?? 15
        minBatteryPct = c.decodeLossyInt(forKey: .minBatteryPct) ?? 30
        allowAway = c.decodeLossyBool(forKey: .allowAway) ?? false
        holdBattery = c.decodeLossyBool(forKey: .holdBattery) ?? false
        defrost = c.decodeLossyBool(forKey: .defrost) ?? false
        statusText = try? c.decodeIfPresent(String.self, forKey: .statusText)
        activeKind = try? c.decodeIfPresent(String.self, forKey: .activeKind)
        activeGoalAt = try? c.decodeIfPresent(String.self, forKey: .activeGoalAt)
        activeStartAt = try? c.decodeIfPresent(String.self, forKey: .activeStartAt)
        haSynced = c.decodeLossyBool(forKey: .haSynced) ?? false
    }

    var onceDate: Date? {
        if let u = onceUnix, u > Int(Date().timeIntervalSince1970) {
            return Date(timeIntervalSince1970: TimeInterval(u))
        }
        if let d = EVJSON.parseDate(onceAt), d > Date() {
            return d
        }
        return nil
    }

    var nextGoalDate: Date? {
        if let d = EVJSON.parseDate(activeGoalAt), d > Date() {
            return d
        }
        return onceDate
    }
}

struct EVVehicle: Codable, Sendable, Identifiable, Equatable {
    let id: String
    let name: String
    let modelKey: String
    let modelName: String?
    let capacityKwh: Double
    let chemistry: String
    let chargeMode: String
    let defaultChargeMode: String?
    let status: EVVehicleStatus?
    let targetSoc: Double
    let effectiveTargetSoc: Double?
    let sessionTargetSoc: Double?
    let minSoc: Double
    let readyBy: String
    let priceCap: Double
    let soc: Double?
    let rangeKm: Double?
    let plugged: Bool
    let charging: Bool
    let lastApiSync: String?
    let resolvedImageURL: String?
    let defaultImageURL: String?
    let supportsCommands: Bool
    let telemetry: EVTelemetry?
    let climatePlan: EVClimatePlan?
    let activeTripRoute: [[Double]]
    let deadline: String?
    let activeScheduleLabel: String?
    let deferredReason: String?
    let oneTimeActive: Bool
    let oneTimeDeadline: String?
    let oneTimeTargetSoc: Double?
    let chargeNow: Bool
    let plannedKwh: Double
    let plannedCost: Double?
    let nextStart: String?
    let nextEnd: String?
    let planIfPlugged: Bool
    let planPowerKw: Double?
    let blocks: [EVPlanBlock]
    let skipExpensiveAdvice: EVSkipAdvice?
    let cheapFill: EVCheapFill?
    let chargeReport: EVChargeReport?
    let commuteAdvice: EVCommuteAdvice?
    let weekPlanEnabled: Bool
    let honestStatus: String?

    enum CodingKeys: String, CodingKey {
        case id, name, chemistry, soc, plugged, charging, telemetry, deadline, blocks
        case modelKey = "model_key"
        case modelName = "model_name"
        case capacityKwh = "capacity_kwh"
        case chargeMode = "charge_mode"
        case defaultChargeMode = "default_charge_mode"
        case status
        case targetSoc = "target_soc"
        case effectiveTargetSoc = "effective_target_soc"
        case sessionTargetSoc = "session_target_soc"
        case minSoc = "min_soc"
        case readyBy = "ready_by"
        case priceCap = "price_cap"
        case rangeKm = "range_km"
        case lastApiSync = "last_api_sync"
        case resolvedImageURL = "resolved_image_url"
        case defaultImageURL = "default_image_url"
        case supportsCommands = "supports_commands"
        case climatePlan = "climate_plan"
        case activeTripRoute = "active_trip_route"
        case activeScheduleLabel = "active_schedule_label"
        case deferredReason = "deferred_reason"
        case oneTimeActive = "one_time_active"
        case oneTimeDeadline = "one_time_deadline"
        case oneTimeTargetSoc = "one_time_target_soc"
        case chargeNow = "charge_now"
        case plannedKwh = "planned_kwh"
        case plannedCost = "planned_cost"
        case nextStart = "next_start"
        case nextEnd = "next_end"
        case planIfPlugged = "plan_if_plugged"
        case planPowerKw = "plan_power_kw"
        case skipExpensiveAdvice = "skip_expensive_advice"
        case cheapFill = "cheap_fill"
        case chargeReport = "charge_report"
        case commuteAdvice = "commute_advice"
        case weekPlanEnabled = "week_plan_enabled"
        case honestStatus = "status_text"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "Elbil"
        modelKey = (try? c.decode(String.self, forKey: .modelKey)) ?? "custom"
        modelName = try? c.decodeIfPresent(String.self, forKey: .modelName)
        capacityKwh = c.decodeLossyDouble(forKey: .capacityKwh) ?? 60
        chemistry = (try? c.decodeIfPresent(String.self, forKey: .chemistry)) ?? "nmc"
        chargeMode = (try? c.decodeIfPresent(String.self, forKey: .chargeMode)) ?? "smart"
        defaultChargeMode = try? c.decodeIfPresent(String.self, forKey: .defaultChargeMode)
        status = try? c.decodeIfPresent(EVVehicleStatus.self, forKey: .status)
        targetSoc = c.decodeLossyDouble(forKey: .targetSoc) ?? 80
        effectiveTargetSoc = c.decodeLossyDouble(forKey: .effectiveTargetSoc)
        sessionTargetSoc = c.decodeLossyDouble(forKey: .sessionTargetSoc)
        minSoc = c.decodeLossyDouble(forKey: .minSoc) ?? 20
        readyBy = (try? c.decodeIfPresent(String.self, forKey: .readyBy)) ?? "07:00"
        priceCap = c.decodeLossyDouble(forKey: .priceCap) ?? 2.0
        soc = c.decodeLossyDouble(forKey: .soc)
        rangeKm = c.decodeLossyDouble(forKey: .rangeKm)
        plugged = c.decodeLossyBool(forKey: .plugged) ?? false
        charging = c.decodeLossyBool(forKey: .charging) ?? false
        lastApiSync = try? c.decodeIfPresent(String.self, forKey: .lastApiSync)
        resolvedImageURL = try? c.decodeIfPresent(String.self, forKey: .resolvedImageURL)
        defaultImageURL = try? c.decodeIfPresent(String.self, forKey: .defaultImageURL)
        supportsCommands = c.decodeLossyBool(forKey: .supportsCommands) ?? false
        telemetry = try? c.decodeIfPresent(EVTelemetry.self, forKey: .telemetry)
        climatePlan = try? c.decodeIfPresent(EVClimatePlan.self, forKey: .climatePlan)
        activeTripRoute = (try? c.decodeIfPresent([[Double]].self, forKey: .activeTripRoute)) ?? []
        deadline = try? c.decodeIfPresent(String.self, forKey: .deadline)
        activeScheduleLabel = try? c.decodeIfPresent(String.self, forKey: .activeScheduleLabel)
        deferredReason = try? c.decodeIfPresent(String.self, forKey: .deferredReason)
        oneTimeActive = c.decodeLossyBool(forKey: .oneTimeActive) ?? false
        oneTimeDeadline = try? c.decodeIfPresent(String.self, forKey: .oneTimeDeadline)
        oneTimeTargetSoc = c.decodeLossyDouble(forKey: .oneTimeTargetSoc)
        chargeNow = c.decodeLossyBool(forKey: .chargeNow) ?? false
        plannedKwh = c.decodeLossyDouble(forKey: .plannedKwh) ?? 0
        plannedCost = c.decodeLossyDouble(forKey: .plannedCost)
        nextStart = try? c.decodeIfPresent(String.self, forKey: .nextStart)
        nextEnd = try? c.decodeIfPresent(String.self, forKey: .nextEnd)
        planIfPlugged = c.decodeLossyBool(forKey: .planIfPlugged) ?? false
        planPowerKw = c.decodeLossyDouble(forKey: .planPowerKw)
        blocks = (try? c.decodeIfPresent([EVPlanBlock].self, forKey: .blocks)) ?? []
        skipExpensiveAdvice = try? c.decodeIfPresent(EVSkipAdvice.self, forKey: .skipExpensiveAdvice)
        cheapFill = try? c.decodeIfPresent(EVCheapFill.self, forKey: .cheapFill)
        chargeReport = try? c.decodeIfPresent(EVChargeReport.self, forKey: .chargeReport)
        commuteAdvice = try? c.decodeIfPresent(EVCommuteAdvice.self, forKey: .commuteAdvice)
        weekPlanEnabled = c.decodeLossyBool(forKey: .weekPlanEnabled) ?? false
        honestStatus = try? c.decodeIfPresent(String.self, forKey: .honestStatus)
    }

    var displayTargetSoc: Int {
        Int((effectiveTargetSoc ?? targetSoc).rounded())
    }

    var displaySoc: Int {
        Int((soc ?? 0).rounded())
    }

    var subtitleText: String {
        let model = (modelName?.isEmpty == false ? modelName! : modelKey.replacingOccurrences(of: "_", with: " ").capitalized)
        let chem = chemistry.uppercased()
        return "\(model) (\(chem)) · \(EVFormat.oneDecimal(capacityKwh)) kWh"
    }

    var isTeslaVehicle: Bool {
        let hay = "\(modelKey) \(modelName ?? "") \(defaultImageURL ?? "")".lowercased()
        return hay.contains("tesla") || hay.contains("model_3") || hay.contains("model 3") || hay.contains("model_y") || hay.contains("model y") || hay.contains("model_s") || hay.contains("model s") || hay.contains("model_x") || hay.contains("model x")
    }

    /// Serveren har allerede sammenholdt bil og ladeboks. En sovende bils egen melding om kablet er gammel og bruges ikke.
    var isEffectivelyPlugged: Bool { plugged || charging }

    func activity(charger: EVCharger?) -> EVVehicleActivity {
        if telemetry?.isDriving == true {
            return .driving(speedKmh: telemetry?.speedKmh)
        }
        let liveKw = max(telemetry?.chargerPowerKw ?? 0, (charger?.powerW ?? 0) / 1000.0)
        if charging || (charger?.activeVehicleID == id && charger?.state == "charging") {
            return .charging(kw: liveKw)
        }
        let homeChargerPlugged = (telemetry?.isHome != false) && (charger?.activeVehicleID == id && charger?.isPlugged == true)
        let pluggedIn = isEffectivelyPlugged || homeChargerPlugged
        if pluggedIn {
            if let soc, soc >= Double(displayTargetSoc) - 0.5 || charger?.status == "target_reached" {
                return .finished
            }
            if !blocks.isEmpty || charger?.status == "waiting_cheap" {
                return .waitingCheap(nextStart: EVJSON.parseDate(nextStart))
            }
            return .pluggedIdle
        }
        if telemetry?.awake == false {
            return .sleeping
        }
        if telemetry?.isHome == true {
            return .parkedHome
        }
        if telemetry?.isHome == false {
            return .parkedAway(location: telemetry?.locationName)
        }
        return .parkedHome
    }
}

struct EVChargerFault: Codable, Sendable, Equatable {
    let code: String?
    let message: String?
    let severity: String?
}

struct EVCharger: Codable, Sendable, Identifiable, Equatable {
    let id: String
    let name: String
    let driver: String
    let maxCurrent: Double
    let minCurrent: Double
    let phases: Int
    let activePhases: Int
    let activeVehicleID: String?
    let activeVehicleName: String?
    let enabled: Bool
    let state: String
    let powerW: Double
    let energyKwh: Double
    let currentA: Double
    let online: Bool
    let status: String
    let statusExplain: String
    let dryRun: Bool
    let fuseThrottled: Bool
    let etaMinutes: Int?
    let estimatedFinishAt: String?
    let solarPowerW: Double
    let gridPowerW: Double
    let fault: EVChargerFault?

    enum CodingKeys: String, CodingKey {
        case id, name, driver, phases, enabled, state, online, status, fault
        case maxCurrent = "max_current"
        case minCurrent = "min_current"
        case activePhases = "active_phases"
        case activeVehicleID = "active_vehicle_id"
        case activeVehicleName = "active_vehicle_name"
        case powerW = "power_w"
        case energyKwh = "energy_kwh"
        case currentA = "current_a"
        case statusExplain = "status_explain"
        case dryRun = "dry_run"
        case fuseThrottled = "fuse_throttled"
        case etaMinutes = "eta_minutes"
        case estimatedFinishAt = "estimated_finish_at"
        case solarPowerW = "solar_power_w"
        case gridPowerW = "grid_power_w"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "Ladeboks"
        driver = (try? c.decode(String.self, forKey: .driver)) ?? ""
        maxCurrent = c.decodeLossyDouble(forKey: .maxCurrent) ?? 16
        minCurrent = c.decodeLossyDouble(forKey: .minCurrent) ?? 6
        phases = c.decodeLossyInt(forKey: .phases) ?? 3
        activePhases = c.decodeLossyInt(forKey: .activePhases) ?? phases
        activeVehicleID = try? c.decodeIfPresent(String.self, forKey: .activeVehicleID)
        activeVehicleName = try? c.decodeIfPresent(String.self, forKey: .activeVehicleName)
        enabled = c.decodeLossyBool(forKey: .enabled) ?? true
        state = (try? c.decodeIfPresent(String.self, forKey: .state)) ?? "unknown"
        powerW = c.decodeLossyDouble(forKey: .powerW) ?? 0
        energyKwh = c.decodeLossyDouble(forKey: .energyKwh) ?? 0
        currentA = c.decodeLossyDouble(forKey: .currentA) ?? 0
        online = c.decodeLossyBool(forKey: .online) ?? false
        status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? ""
        statusExplain = (try? c.decodeIfPresent(String.self, forKey: .statusExplain)) ?? ""
        dryRun = c.decodeLossyBool(forKey: .dryRun) ?? false
        fuseThrottled = c.decodeLossyBool(forKey: .fuseThrottled) ?? false
        etaMinutes = c.decodeLossyInt(forKey: .etaMinutes)
        estimatedFinishAt = try? c.decodeIfPresent(String.self, forKey: .estimatedFinishAt)
        solarPowerW = c.decodeLossyDouble(forKey: .solarPowerW) ?? 0
        gridPowerW = c.decodeLossyDouble(forKey: .gridPowerW) ?? 0
        fault = try? c.decodeIfPresent(EVChargerFault.self, forKey: .fault)
    }

    var isPlugged: Bool {
        !["", "disconnected", "unknown", "offline"].contains(state.lowercased())
    }
}

struct EVCircuit: Codable, Sendable, Identifiable {
    let id: String
    let name: String
    let maxCurrentA: Double
    let maxPowerW: Double

    enum CodingKeys: String, CodingKey {
        case id, name
        case maxCurrentA = "max_current_a"
        case maxPowerW = "max_power_w"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "Sikringsgruppe"
        maxCurrentA = c.decodeLossyDouble(forKey: .maxCurrentA) ?? 25
        maxPowerW = c.decodeLossyDouble(forKey: .maxPowerW) ?? 17250
    }
}

// MARK: - Elpriser (/api/prices)

struct EVPriceSlot: Codable, Sendable, Identifiable, Equatable {
    let start: String
    let end: String
    let price: Double
    let estimated: Bool
    let co2: Double?

    var id: String { start }
    var startDate: Date? { EVJSON.parseDate(start) }
    var endDate: Date? { EVJSON.parseDate(end) }

    enum CodingKeys: String, CodingKey {
        case start, end, price, estimated, co2
        case priceKwh = "price_kwh"
    }

    init(start: String, end: String, price: Double, estimated: Bool = false, co2: Double? = nil) {
        self.start = start
        self.end = end
        self.price = price
        self.estimated = estimated
        self.co2 = co2
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = (try? c.decode(String.self, forKey: .start)) ?? ""
        end = (try? c.decode(String.self, forKey: .end)) ?? ""
        price = c.decodeLossyDouble(forKey: .price) ?? c.decodeLossyDouble(forKey: .priceKwh) ?? 0
        estimated = c.decodeLossyBool(forKey: .estimated) ?? false
        co2 = c.decodeLossyDouble(forKey: .co2)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(start, forKey: .start)
        try c.encode(end, forKey: .end)
        try c.encode(price, forKey: .price)
        try c.encode(estimated, forKey: .estimated)
        try c.encodeIfPresent(co2, forKey: .co2)
    }
}

struct EVPricesResponse: Codable, Sendable {
    let source: String?
    let currency: String
    let slots: [EVPriceSlot]
    let forecast: [EVPriceSlot]

    enum CodingKeys: String, CodingKey {
        case source, currency, slots, forecast
    }

    init(source: String? = nil, currency: String = "DKK", slots: [EVPriceSlot] = [], forecast: [EVPriceSlot] = []) {
        self.source = source
        self.currency = currency
        self.slots = slots
        self.forecast = forecast
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = try? c.decodeIfPresent(String.self, forKey: .source)
        currency = (try? c.decodeIfPresent(String.self, forKey: .currency)) ?? "DKK"
        slots = (try? c.decodeIfPresent([EVPriceSlot].self, forKey: .slots)) ?? []
        forecast = (try? c.decodeIfPresent([EVPriceSlot].self, forKey: .forecast)) ?? []
    }

    /// Prisen på præcis det tidspunkt (kvarter eller time). En rigtig pris går forud for et skøn.
    func price(at date: Date) -> Double? {
        for list in [slots, forecast] {
            let match = list.filter { slot in
                guard let s = slot.startDate, s <= date else { return false }
                return date < (slot.endDate ?? s.addingTimeInterval(900))
            }.max { ($0.startDate ?? .distantPast) < ($1.startDate ?? .distantPast) }
            if let match { return match.price }
        }
        return nil
    }

    /// Samler kvarter-slots til 1-times gennemsnit til pæne søjlegrafer i app og widgets.
    func hourlySlots(from now: Date = Date(), hours: Int = 24) -> [EVPriceSlot] {
        let cal = Calendar.current
        let startOfHour = cal.dateInterval(of: .hour, for: now)?.start ?? now
        let cutoffEnd = cal.date(byAdding: .hour, value: hours, to: startOfHour) ?? now
        let combined = slots + forecast
        var buckets: [Date: (sum: Double, count: Int, est: Bool)] = [:]
        for slot in combined {
            guard let d = slot.startDate, d >= startOfHour, d < cutoffEnd else { continue }
            let h = cal.dateInterval(of: .hour, for: d)?.start ?? d
            var cur = buckets[h] ?? (0, 0, true)
            cur.sum += slot.price
            cur.count += 1
            cur.est = cur.est && slot.estimated
            buckets[h] = cur
        }
        return buckets.keys.sorted().map { h in
            let b = buckets[h]!
            let end = cal.date(byAdding: .hour, value: 1, to: h) ?? h
            return EVPriceSlot(
                start: EVJSON.isoStandard.string(from: h),
                end: EVJSON.isoStandard.string(from: end),
                price: b.sum / Double(max(1, b.count)),
                estimated: b.est
            )
        }
    }
}

// MARK: - Regnskab, Sessioner & Ture

struct EVSession: Codable, Sendable, Identifiable {
    let id: String
    let vehicleID: String?
    let vehicleName: String
    let chargerName: String
    let kind: String
    let startedAt: String
    let endedAt: String?
    let kwh: Double
    let cost: Double
    let currency: String
    let solarSharePct: Double
    let startSoc: Double?
    let endSoc: Double?
    let locationName: String?
    let note: String?

    enum CodingKeys: String, CodingKey {
        case id, kind, kwh, cost, currency, note
        case vehicleID = "vehicle_id"
        case vehicleName = "vehicle_name"
        case chargerName = "charger_name"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case solarSharePct = "solar_share_pct"
        case startSoc = "start_soc"
        case endSoc = "end_soc"
        case startBatteryPct = "start_battery_pct"
        case endBatteryPct = "end_battery_pct"
        case locationName = "location_name"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        vehicleID = try? c.decodeIfPresent(String.self, forKey: .vehicleID)
        vehicleName = (try? c.decodeIfPresent(String.self, forKey: .vehicleName)) ?? "Bil"
        chargerName = (try? c.decodeIfPresent(String.self, forKey: .chargerName)) ?? ""
        kind = (try? c.decodeIfPresent(String.self, forKey: .kind)) ?? "home"
        startedAt = (try? c.decodeIfPresent(String.self, forKey: .startedAt)) ?? ""
        endedAt = try? c.decodeIfPresent(String.self, forKey: .endedAt)
        kwh = c.decodeLossyDouble(forKey: .kwh) ?? 0
        cost = c.decodeLossyDouble(forKey: .cost) ?? 0
        currency = (try? c.decodeIfPresent(String.self, forKey: .currency)) ?? "DKK"
        solarSharePct = c.decodeLossyDouble(forKey: .solarSharePct) ?? 0
        startSoc = c.decodeLossyDouble(forKey: .startSoc) ?? c.decodeLossyDouble(forKey: .startBatteryPct)
        endSoc = c.decodeLossyDouble(forKey: .endSoc) ?? c.decodeLossyDouble(forKey: .endBatteryPct)
        locationName = try? c.decodeIfPresent(String.self, forKey: .locationName)
        note = try? c.decodeIfPresent(String.self, forKey: .note)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(vehicleID, forKey: .vehicleID)
        try c.encode(vehicleName, forKey: .vehicleName)
        try c.encode(chargerName, forKey: .chargerName)
        try c.encode(kind, forKey: .kind)
        try c.encode(startedAt, forKey: .startedAt)
        try c.encodeIfPresent(endedAt, forKey: .endedAt)
        try c.encode(kwh, forKey: .kwh)
        try c.encode(cost, forKey: .cost)
        try c.encode(currency, forKey: .currency)
        try c.encode(solarSharePct, forKey: .solarSharePct)
        try c.encodeIfPresent(startSoc, forKey: .startSoc)
        try c.encodeIfPresent(endSoc, forKey: .endSoc)
        try c.encodeIfPresent(locationName, forKey: .locationName)
        try c.encodeIfPresent(note, forKey: .note)
    }

    var startDate: Date? { EVJSON.parseDate(startedAt) }
    var endDate: Date? { EVJSON.parseDate(endedAt) }
    var avgPricePerKwh: Double? { kwh > 0.05 ? cost / kwh : nil }
}

struct EVTrip: Codable, Sendable, Identifiable {
    let id: String
    let vehicleID: String?
    let vehicleName: String
    let startedAt: String
    let endedAt: String?
    let distanceKm: Double
    let startSoc: Double?
    let endSoc: Double?
    let outsideTempC: Double?
    let business: Bool
    let purpose: String?
    let startLat: Double?
    let startLon: Double?
    let endLat: Double?
    let endLon: Double?
    /// Kørt vej som [bredde, længde]. Tom på ture fra før, vejen blev gemt.
    let route: [[Double]]

    enum CodingKeys: String, CodingKey {
        case id, business, purpose, route
        case vehicleID = "vehicle_id"
        case vehicleName = "vehicle_name"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case distanceKm = "distance_km"
        case startSoc = "start_soc"
        case endSoc = "end_soc"
        case outsideTempC = "outside_temp_c"
        case startLat = "start_lat"
        case startLon = "start_lon"
        case endLat = "end_lat"
        case endLon = "end_lon"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        vehicleID = try? c.decodeIfPresent(String.self, forKey: .vehicleID)
        vehicleName = (try? c.decodeIfPresent(String.self, forKey: .vehicleName)) ?? "Bil"
        startedAt = (try? c.decodeIfPresent(String.self, forKey: .startedAt)) ?? ""
        endedAt = try? c.decodeIfPresent(String.self, forKey: .endedAt)
        distanceKm = c.decodeLossyDouble(forKey: .distanceKm) ?? 0
        startSoc = c.decodeLossyDouble(forKey: .startSoc)
        endSoc = c.decodeLossyDouble(forKey: .endSoc)
        outsideTempC = c.decodeLossyDouble(forKey: .outsideTempC)
        business = c.decodeLossyBool(forKey: .business) ?? false
        purpose = try? c.decodeIfPresent(String.self, forKey: .purpose)
        startLat = c.decodeLossyDouble(forKey: .startLat)
        startLon = c.decodeLossyDouble(forKey: .startLon)
        endLat = c.decodeLossyDouble(forKey: .endLat)
        endLon = c.decodeLossyDouble(forKey: .endLon)
        route = ((try? c.decodeIfPresent([[Double]].self, forKey: .route)) ?? []).filter { $0.count >= 2 }
    }

    var startDate: Date? { EVJSON.parseDate(startedAt) }
    var endDate: Date? { EVJSON.parseDate(endedAt) }
}

struct EVMonthStat: Codable, Sendable, Identifiable {
    let month: String
    let distanceKm: Double
    let kwh: Double
    let cost: Double

    var id: String { month }

    enum CodingKeys: String, CodingKey {
        case month, kwh, cost
        case distanceKm = "distance_km"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        month = (try? c.decode(String.self, forKey: .month)) ?? ""
        distanceKm = c.decodeLossyDouble(forKey: .distanceKm) ?? 0
        kwh = c.decodeLossyDouble(forKey: .kwh) ?? 0
        cost = c.decodeLossyDouble(forKey: .cost) ?? 0
    }
}

struct EVHistorySummary: Codable, Sendable {
    let sessionsCount: Int
    let totalKwh: Double
    let totalCost: Double
    let avgPricePerKwh: Double?
    let tripsCount: Int
    let totalKm: Double
    let distanceTodayKm: Double
    let months: [EVMonthStat]

    enum CodingKeys: String, CodingKey {
        case months
        case sessionsCount = "sessions_count"
        case totalKwh = "total_kwh"
        case totalCost = "total_cost"
        case avgPricePerKwh = "avg_price_per_kwh"
        case tripsCount = "trips_count"
        case totalKm = "total_km"
        case distanceTodayKm = "distance_today_km"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionsCount = c.decodeLossyInt(forKey: .sessionsCount) ?? 0
        totalKwh = c.decodeLossyDouble(forKey: .totalKwh) ?? 0
        totalCost = c.decodeLossyDouble(forKey: .totalCost) ?? 0
        avgPricePerKwh = c.decodeLossyDouble(forKey: .avgPricePerKwh)
        tripsCount = c.decodeLossyInt(forKey: .tripsCount) ?? 0
        totalKm = c.decodeLossyDouble(forKey: .totalKm) ?? 0
        distanceTodayKm = c.decodeLossyDouble(forKey: .distanceTodayKm) ?? 0
        months = (try? c.decodeIfPresent([EVMonthStat].self, forKey: .months)) ?? []
    }
}

// MARK: - Kort & Sundhedstjek

struct EVMapStation: Codable, Sendable, Identifiable {
    let id: String
    let kind: String?
    let name: String
    let operatorName: String?
    let address: String?
    let lat: Double
    let lon: Double
    let maxKw: Double?
    let fast: Bool
    let connectors: Int?
    let plugs: [String]
    let price: Double?
    let distanceKm: Double?

    enum CodingKeys: String, CodingKey {
        case id, kind, name, address, lat, lon, latitude, longitude, connectors, points, plugs, price, fast
        case operatorName = "operator"
        case maxKw = "max_kw"
        case distanceKm = "distance_km"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let latVal = c.decodeLossyDouble(forKey: .lat) ?? c.decodeLossyDouble(forKey: .latitude) ?? 0
        let lonVal = c.decodeLossyDouble(forKey: .lon) ?? c.decodeLossyDouble(forKey: .longitude) ?? 0
        lat = latVal
        lon = lonVal
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? "\(latVal),\(lonVal)"
        kind = try? c.decodeIfPresent(String.self, forKey: .kind)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Ladestander"
        operatorName = try? c.decodeIfPresent(String.self, forKey: .operatorName)
        address = try? c.decodeIfPresent(String.self, forKey: .address)
        let kw = c.decodeLossyDouble(forKey: .maxKw)
        maxKw = kw
        fast = c.decodeLossyBool(forKey: .fast) ?? ((kw ?? 0) > 22.5)
        connectors = c.decodeLossyInt(forKey: .points) ?? c.decodeLossyInt(forKey: .connectors)
        plugs = (try? c.decodeIfPresent([String].self, forKey: .plugs)) ?? []
        price = c.decodeLossyDouble(forKey: .price)
        distanceKm = c.decodeLossyDouble(forKey: .distanceKm)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(kind, forKey: .kind)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(operatorName, forKey: .operatorName)
        try c.encodeIfPresent(address, forKey: .address)
        try c.encode(lat, forKey: .lat)
        try c.encode(lon, forKey: .lon)
        try c.encodeIfPresent(maxKw, forKey: .maxKw)
        try c.encode(fast, forKey: .fast)
        try c.encodeIfPresent(connectors, forKey: .connectors)
        try c.encode(plugs, forKey: .plugs)
        try c.encodeIfPresent(price, forKey: .price)
        try c.encodeIfPresent(distanceKm, forKey: .distanceKm)
    }
}

/// Hvilke ladestandere kortet viser. Råværdierne er serverens `kind`-parameter.
enum EVStationKind: String, CaseIterable, Identifiable, Sendable {
    case all, supercharger, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "Alle"
        case .supercharger: "Supercharger"
        case .other: "Andre"
        }
    }
}

extension EVMapStation {
    static let fastKw = 100.0

    var isSupercharger: Bool {
        kind == "supercharger" || (operatorName ?? "").lowercased().hasPrefix("tesla")
    }

    var isFastCharger: Bool { (maxKw ?? 0) >= Self.fastKw }

    func matches(kind: EVStationKind, fastOnly: Bool) -> Bool {
        if kind != .all && isSupercharger != (kind == .supercharger) { return false }
        return !fastOnly || isFastCharger
    }
}

struct EVMapChargersResponse: Codable, Sendable {
    let stations: [EVMapStation]
    let totalInRadius: Int?
    let centerLat: Double?
    let centerLon: Double?
    let resolvedPlace: String?

    enum CodingKeys: String, CodingKey {
        case stations
        case totalInRadius = "total_in_radius"
        case centerLat = "center_lat"
        case centerLon = "center_lon"
        case resolvedPlace = "resolved_place"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = (try? c.decodeIfPresent([EVMapStation].self, forKey: .stations)) ?? []
        stations = raw.filter { abs($0.lat) > 0.05 || abs($0.lon) > 0.05 }
        totalInRadius = c.decodeLossyInt(forKey: .totalInRadius)
        centerLat = c.decodeLossyDouble(forKey: .centerLat)
        centerLon = c.decodeLossyDouble(forKey: .centerLon)
        resolvedPlace = try? c.decodeIfPresent(String.self, forKey: .resolvedPlace)
    }
}

struct EVCheckItem: Codable, Sendable, Identifiable {
    let id: String
    let title: String
    let detail: String?
    let severity: String
    let canFix: Bool

    enum CodingKeys: String, CodingKey {
        case id, title, detail, severity, message, level
        case canFix = "can_fix"
        case fixLabel = "fix_label"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? "Tjek"
        detail = (try? c.decodeIfPresent(String.self, forKey: .detail)) ?? (try? c.decodeIfPresent(String.self, forKey: .message))
        severity = (try? c.decodeIfPresent(String.self, forKey: .severity)) ?? (try? c.decodeIfPresent(String.self, forKey: .level)) ?? "info"
        let hasFixLabel = (try? c.decodeIfPresent(String.self, forKey: .fixLabel)) != nil
        canFix = c.decodeLossyBool(forKey: .canFix) ?? hasFixLabel
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(detail, forKey: .detail)
        try c.encode(severity, forKey: .severity)
        try c.encode(canFix, forKey: .canFix)
    }
}

struct EVChecksResponse: Codable, Sendable {
    let checks: [EVCheckItem]

    enum CodingKeys: String, CodingKey {
        case checks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        checks = (try? c.decodeIfPresent([EVCheckItem].self, forKey: .checks)) ?? []
    }
}

struct EVUpdateCheckResponse: Codable, Sendable {
    let currentVersion: String?
    let latestVersion: String?
    let updateAvailable: Bool

    enum CodingKeys: String, CodingKey {
        case currentVersion = "current_version"
        case latestVersion = "latest_version"
        case updateAvailable = "update_available"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        currentVersion = try? c.decodeIfPresent(String.self, forKey: .currentVersion)
        latestVersion = try? c.decodeIfPresent(String.self, forKey: .latestVersion)
        updateAvailable = c.decodeLossyBool(forKey: .updateAvailable) ?? false
    }
}

// MARK: - Widget Snapshot

struct EVWidgetSnapshot: Codable, Sendable {
    let fetchedAt: Date
    let sourceLabel: String
    let state: EVState
    let prices: EVPricesResponse?
}

// MARK: - Dansk formatering

enum EVFormat {
    private static let dkLocale = Locale(identifier: "da_DK")

    /// Hvornår gamle tal er fra: "set kl. 08:15", "set i går 08:15" eller "set 24. dec. 08:15"
    static func seen(_ date: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day ?? 0
        if days == 0 { return "set kl. \(time(date))" }
        if days == 1 { return "set i går \(time(date))" }
        return "set \(date.formatted(.dateTime.day().month(.abbreviated).locale(dkLocale))) \(time(date))"
    }
    static func seenCapital(_ date: Date, now: Date = Date()) -> String {
        let text = seen(date, now: now)
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static func price(_ value: Double, currency: String = "DKK") -> String {
        let nf = NumberFormatter()
        nf.locale = dkLocale
        nf.minimumFractionDigits = 2
        nf.maximumFractionDigits = 2
        let num = nf.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
        return currency == "DKK" ? "\(num) kr/kWh" : "\(num) \(currency)/kWh"
    }

    static func shortPrice(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.locale = dkLocale
        nf.minimumFractionDigits = 2
        nf.maximumFractionDigits = 2
        return (nf.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)) + " kr"
    }

    static func money(_ value: Double, currency: String = "DKK") -> String {
        let nf = NumberFormatter()
        nf.locale = dkLocale
        nf.minimumFractionDigits = 2
        nf.maximumFractionDigits = 2
        let num = nf.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
        return currency == "DKK" ? "\(num) kr" : "\(num) \(currency)"
    }

    static func kw(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.locale = dkLocale
        nf.minimumFractionDigits = 1
        nf.maximumFractionDigits = 1
        return (nf.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)) + " kW"
    }

    static func kwh(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.locale = dkLocale
        nf.minimumFractionDigits = 1
        nf.maximumFractionDigits = 2
        return (nf.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)) + " kWh"
    }

    static func oneDecimal(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.locale = dkLocale
        nf.minimumFractionDigits = 0
        nf.maximumFractionDigits = 1
        return nf.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)
    }

    static func km(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.locale = dkLocale
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = 0
        return (nf.string(from: NSNumber(value: value.rounded())) ?? "\(Int(value.rounded()))") + " km"
    }

    static func time(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = dkLocale
        df.dateFormat = "HH:mm"
        return df.string(from: date)
    }

    static func hour(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = dkLocale
        df.dateFormat = "HH"
        return df.string(from: date)
    }

    static func shortDateTime(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = dkLocale
        df.dateFormat = "d. MMM · HH:mm"
        return df.string(from: date)
    }

    static func duration(from start: Date?, to end: Date?) -> String {
        guard let start, let end, end > start else { return "" }
        let mins = Int(end.timeIntervalSince(start) / 60)
        let h = mins / 60
        let m = mins % 60
        if h > 0 { return "\(h)t \(m)m" }
        return "\(m)m"
    }

    static func priceColor(_ price: Double, among prices: [Double]) -> Color {
        guard let minP = prices.min(), let maxP = prices.max(), maxP - minP > 0.15 else {
            return price <= 1.2 ? EVColors.emerald : (price <= 2.2 ? EVColors.amber : EVColors.danger)
        }
        let ratio = (price - minP) / (maxP - minP)
        if ratio < 0.35 { return EVColors.emerald }
        if ratio < 0.72 { return EVColors.amber }
        return EVColors.danger
    }
}
