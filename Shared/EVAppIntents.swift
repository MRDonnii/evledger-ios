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

    /// Ingen bil på forhånd: så følger widgetten standardbilen, og "Næste ladning" den bil, der lader
    func defaultResult() async -> EVVehicleEntity? { nil }

    private func allVehicles() async -> [EVVehicleEntity] {
        // Uden App Group har udvidelsen sin egen cache, som kan være tom: hent så fra serveren
        var snap = EVWidgetStore.loadCached()
        if snap == nil { snap = await EVWidgetStore.fetchFresh(timeout: 5) }
        let vehicles = snap?.state.sortedVehicles ?? []
        return vehicles.map { EVVehicleEntity(id: $0.id, name: $0.name) }
    }
}

// MARK: - Interaktive Widget & Kontrolcenter Intents

enum EVIntentError: Error, CustomLocalizedStringResourceConvertible {
    case noServer
    case noVehicle
    case unknownMode

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noServer: "Kan ikke nå din EV Ledger-server. Åbn appen, og tjek forbindelsen."
        case .noVehicle: "Ingen bil fundet. Åbn EV Ledger, og tjek at der er en bil."
        case .unknownMode: "Den tilstand kender EV Ledger ikke. Skriv Smart, Lad nu eller Stop."
        }
    }
}

/// Kontrolcenter-knapperne sender intet bil-id: brug den valgte bil, ellers den første.
/// Uden App Group har udvidelsen sin egen cache, som kan være tom: hent så fra serveren.
private func resolveVehicleID(_ requested: String) async throws -> String {
    if !requested.isEmpty { return requested }
    if let saved = EVSharedSettings.widgetVehicleID, !saved.isEmpty { return saved }
    var snap = EVWidgetStore.loadCached()
    if snap == nil { snap = await EVWidgetStore.fetchFresh(timeout: 5) }
    guard let first = snap?.state.sortedVehicles.first?.id else { throw EVIntentError.noVehicle }
    return first
}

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
    static let description = IntentDescription("Skifter bilens lademodus til Smart, Lad nu eller Stop.")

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
        guard var value = EVChargeRules.shortcutMode(mode, currentMode: nil, defaultMode: nil) else {
            throw EVIntentError.unknownMode
        }
        guard let resolved = await EVWidgetStore.resolveClient(timeout: 5) else {
            throw EVIntentError.noServer
        }
        let targetID = try await resolveVehicleID(vehicleID)
        if value == EVChargeMode.smart.rawValue {
            // Smart må ikke slette bilens prisgrænse, så bilens valg hentes først
            let snap = await EVWidgetStore.fetchFresh(timeout: 6)
            if let car = snap?.state.vehicles[targetID] {
                value = EVChargeRules.smartValue(currentMode: car.chargeMode, defaultMode: car.defaultChargeMode)
            }
        }
        try await resolved.client.patchVehicle(targetID, fields: ["charge_mode": value])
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
            throw EVIntentError.noServer
        }
        let targetID = try await resolveVehicleID(vehicleID)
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
