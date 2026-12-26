import Foundation
import AppIntents
import WidgetKit

// MARK: - Bil-entitet til widget-konfiguration (vælg bil pr. widget)

struct EVVehicleEntity: AppEntity, Identifiable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Elbil"
    static let defaultQuery = EVVehicleQuery()

    var id: String
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: "car.side.fill"))
    }
}

struct EVVehicleQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [EVVehicleEntity] {
        let all = await allVehicles()
        return all.filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [EVVehicleEntity] {
        await allVehicles()
    }

    func defaultResult() async -> EVVehicleEntity? {
        let all = await allVehicles()
        if let saved = EVSharedSettings.widgetVehicleID, let match = all.first(where: { $0.id == saved }) {
            return match
        }
        return all.first
    }

    private func allVehicles() async -> [EVVehicleEntity] {
        let snap = EVWidgetStore.loadCached()
        let vehicles = snap?.state.sortedVehicles ?? []
        return vehicles.map { EVVehicleEntity(id: $0.id, name: $0.name) }
    }
}

// MARK: - Interaktive Widget & Kontrolcenter Intents

struct RefreshEVWidgetIntent: AppIntent {
    static let title: LocalizedStringResource = "Opdatér EV Ledger"
    static let description = IntentDescription("Henter frisk batteri-, lade- og elprisstatus fra din EV Ledger-server.")

    func perform() async throws -> some IntentResult {
        _ = await EVWidgetStore.fetchFresh(timeout: 6)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct SetChargeModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Skift lademodus"
    static let description = IntentDescription("Skifter bilens lademodus til Smart, Lad nu, Pause eller Fra.")

    @Parameter(title: "Bil-ID") var vehicleID: String
    @Parameter(title: "Tilstand") var mode: String

    init() {
        self.vehicleID = ""
        self.mode = "smart"
    }

    init(vehicleID: String, mode: String) {
        self.vehicleID = vehicleID
        self.mode = mode
    }

    func perform() async throws -> some IntentResult {
        guard let resolved = await EVWidgetStore.resolveClient(timeout: 5) else {
            return .result()
        }
        var targetID = vehicleID
        if targetID.isEmpty {
            targetID = EVSharedSettings.widgetVehicleID
                ?? EVWidgetStore.loadCached()?.state.sortedVehicles.first?.id
                ?? ""
        }
        guard !targetID.isEmpty else { return .result() }
        try await resolved.client.patchVehicle(targetID, fields: ["charge_mode": mode])
        _ = await EVWidgetStore.fetchFresh(timeout: 6)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct ToggleClimateIntent: AppIntent {
    static let title: LocalizedStringResource = "Kabinevarme til/fra"
    static let description = IntentDescription("Tænder eller slukker bilens kabinevarme/klimaanlæg.")

    @Parameter(title: "Bil-ID") var vehicleID: String
    @Parameter(title: "Tænd") var turnOn: Bool

    init() {
        self.vehicleID = ""
        self.turnOn = true
    }

    init(vehicleID: String, turnOn: Bool) {
        self.vehicleID = vehicleID
        self.turnOn = turnOn
    }

    func perform() async throws -> some IntentResult {
        guard let resolved = await EVWidgetStore.resolveClient(timeout: 5) else {
            return .result()
        }
        var targetID = vehicleID
        if targetID.isEmpty {
            targetID = EVSharedSettings.widgetVehicleID
                ?? EVWidgetStore.loadCached()?.state.sortedVehicles.first?.id
                ?? ""
        }
        guard !targetID.isEmpty else { return .result() }
        try await resolved.client.sendVehicleCommand(targetID, command: turnOn ? "climate_on" : "climate_off")
        _ = await EVWidgetStore.fetchFresh(timeout: 6)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct OpenEVTabIntent: AppIntent {
    static let title: LocalizedStringResource = "Åbn EV Ledger"
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Fane") var tab: String

    init() { self.tab = EVTab.overview.rawValue }
    init(tab: EVTab) { self.tab = tab.rawValue }

    func perform() async throws -> some IntentResult {
        EVSharedSettings.pendingTab = tab
        return .result()
    }
}
