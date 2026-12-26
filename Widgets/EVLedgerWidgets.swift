import SwiftUI
import WidgetKit
import AppIntents

@main
struct EVLedgerWidgetBundle: WidgetBundle {
    var body: some Widget {
        EVHomeWidget()
        EVLockScreenWidget()
        if #available(iOS 18.0, *) {
            EVSmartChargeControl()
            EVClimateControl()
            EVOpenAppControl()
        }
    }
}

// MARK: - Widget Configuration Intent (vælg specifik bil pr. widget)

struct SelectEVVehicleIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Vælg elbil"
    static let description = IntentDescription("Vælg hvilken bil der skal vises i widgetten.")

    @Parameter(title: "Bil") var vehicle: EVVehicleEntity?

    init() {}
}

// MARK: - Timeline Entry & Provider

struct EVWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: EVWidgetSnapshot?
    let vehicleID: String?
    let isPlaceholder: Bool

    var vehicle: EVVehicle? {
        guard let vehicles = snapshot?.state.sortedVehicles, !vehicles.isEmpty else { return nil }
        if let id = vehicleID ?? EVSharedSettings.widgetVehicleID,
           let match = vehicles.first(where: { $0.id == id }) {
            return match
        }
        return vehicles.first
    }

    var charger: EVCharger? {
        guard let v = vehicle else { return nil }
        return snapshot?.state.charger(for: v)
    }

    var relevance: TimelineEntryRelevance? {
        guard let v = vehicle else { return nil }
        let ch = charger
        if ch?.fault != nil { return TimelineEntryRelevance(score: 95, duration: 1800) }
        if v.charging || ch?.state == "charging" { return TimelineEntryRelevance(score: 85, duration: 1800) }
        if v.telemetry?.isDriving == true { return TimelineEntryRelevance(score: 75, duration: 900) }
        if v.cheapFill != nil && v.cheapFill?.answer == nil { return TimelineEntryRelevance(score: 65, duration: 3600) }
        return TimelineEntryRelevance(score: 30, duration: 3600)
    }
}

struct EVWidgetProvider: AppIntentTimelineProvider {
    typealias Entry = EVWidgetEntry
    typealias Intent = SelectEVVehicleIntent

    func placeholder(in context: Context) -> EVWidgetEntry {
        EVWidgetEntry(date: Date(), snapshot: EVWidgetSample.snapshot(), vehicleID: nil, isPlaceholder: true)
    }

    func snapshot(for configuration: SelectEVVehicleIntent, in context: Context) async -> EVWidgetEntry {
        if context.isPreview, let cached = EVWidgetStore.loadCached() {
            return EVWidgetEntry(date: Date(), snapshot: cached, vehicleID: configuration.vehicle?.id, isPlaceholder: false)
        }
        let fresh = await EVWidgetStore.fetchFresh(timeout: 5) ?? EVWidgetSample.snapshot()
        return EVWidgetEntry(date: Date(), snapshot: fresh, vehicleID: configuration.vehicle?.id, isPlaceholder: false)
    }

    func timeline(for configuration: SelectEVVehicleIntent, in context: Context) async -> Timeline<EVWidgetEntry> {
        let now = Date()
        let snap = await EVWidgetStore.fetchFresh(timeout: 6) ?? EVWidgetStore.loadCached()
        let entry = EVWidgetEntry(date: now, snapshot: snap, vehicleID: configuration.vehicle?.id, isPlaceholder: false)

        // Opdatér oftere under aktiv ladning eller kørsel (5 min), ellers ved næste hele time eller om 15 min
        let v = entry.vehicle
        let active = (v?.charging == true) || (v?.telemetry?.isDriving == true)
        let intervalMin = active ? 5 : 15
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: intervalMin, to: now) ?? now.addingTimeInterval(900)
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }
}

// MARK: - Hjemmeskærm-widget (Small / Medium / Large)

struct EVHomeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: EVShared.homeWidgetKind, intent: SelectEVVehicleIntent.self, provider: EVWidgetProvider()) { entry in
            EVHomeWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [Color(red: 0.043, green: 0.067, blue: 0.105), Color(red: 0.075, green: 0.115, blue: 0.175)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName("EV Ledger – Smart Charge")
        .description("Live batteri, kørsel/ladning, 24t elprisgraf og hurtige ladeknapper.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Låseskærm-widget (Circular / Rectangular / Inline)

struct EVLockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: EVShared.lockWidgetKind, intent: SelectEVVehicleIntent.self, provider: EVWidgetProvider()) { entry in
            EVLockWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("EV Ledger · Låseskærm")
        .description("Batteriprocent, ladestatus og elpris direkte på låseskærmen.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Eksempeldata til widget-galleri / forhåndsvisning

enum EVWidgetSample {
    static func snapshot() -> EVWidgetSnapshot? {
        let now = Date()
        let cal = Calendar.current
        let hourStart = cal.dateInterval(of: .hour, for: now)?.start ?? now
        let slots: [EVPriceSlot] = (0..<24).map { i in
            let s = cal.date(byAdding: .hour, value: i, to: hourStart) ?? now
            let e = cal.date(byAdding: .hour, value: 1, to: s) ?? now
            let p = [1.45, 1.32, 1.18, 0.94, 0.88, 0.92, 1.48, 1.95, 2.35, 2.15, 1.75, 1.62,
                     1.55, 1.49, 1.68, 2.12, 2.68, 2.89, 2.74, 2.31, 1.82, 1.44, 1.21, 1.05][i % 24]
            return EVPriceSlot(start: EVJSON.isoStandard.string(from: s), end: EVJSON.isoStandard.string(from: e), price: p)
        }
        let sampleJSON = """
        {
          "updated_at": "\(EVJSON.isoStandard.string(from: now))",
          "price_now": 1.18,
          "currency": "DKK",
          "dry_run": false,
          "refund_enabled": false,
          "refund_rate_kr": 0,
          "chargers": {
            "ch1": {
              "id": "ch1", "name": "Hjemmelader", "driver": "zaptec", "max_current": 16, "min_current": 6,
              "phases": 3, "active_phases": 3, "active_vehicle_id": "v1", "enabled": true,
              "state": "ready", "power_w": 0, "energy_kwh": 0, "current_a": 0, "online": true,
              "status": "waiting_cheap", "status_explain": "Venter på billigste timer i nat",
              "dry_run": false, "fuse_throttled": false, "solar_power_w": 0, "grid_power_w": 0
            }
          },
          "vehicles": {
            "v1": {
              "id": "v1", "name": "Min Elbil", "model_key": "ev_sedan", "model_name": "EV Sedan",
              "capacity_kwh": 60, "chemistry": "lfp", "charge_mode": "smart", "target_soc": 80,
              "effective_target_soc": 80, "min_soc": 20, "ready_by": "06:30", "price_cap": 2.0,
              "soc": 64, "range_km": 276, "plugged": true, "charging": false, "supports_commands": true,
              "active_trip_route": [], "one_time_active": false, "charge_now": false,
              "planned_kwh": 14.2, "planned_cost": 16.8, "plan_if_plugged": false, "week_plan_enabled": false,
              "blocks": [
                {
                  "start": "\(EVJSON.isoStandard.string(from: cal.date(byAdding: .hour, value: 3, to: hourStart) ?? now))",
                  "end": "\(EVJSON.isoStandard.string(from: cal.date(byAdding: .hour, value: 5, to: hourStart) ?? now))",
                  "kwh": 14.2, "cost": 16.8, "kw": 11.0, "amps": 16, "throttled": false
                }
              ]
            }
          },
          "circuits": [],
          "ocpp_connected": []
        }
        """
        guard let data = sampleJSON.data(using: .utf8),
              let state = try? JSONDecoder().decode(EVState.self, from: data) else {
            return nil
        }
        return EVWidgetSnapshot(
            fetchedAt: now,
            sourceLabel: "Eksempel",
            state: state,
            prices: EVPricesResponse(source: "Strømligning", currency: "DKK", slots: slots)
        )
    }
}
