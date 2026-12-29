import Foundation
import SwiftUI
import Observation
import WidgetKit
import UIKit

/// Central live-tilstand for EV Ledger iOS-appen: netværk, data, SSE-strøm, bilbilleder og kommandoer.
@MainActor @Observable
final class EVStore {
    let connection = EVConnectionManager()
    let lock = LockController()

    var selectedTab: EVTab = .overview
    var isConfigured: Bool = EVSharedSettings.isConfigured

    private(set) var state: EVState?
    private(set) var prices: EVPricesResponse?
    private(set) var sessions: [EVSession] = []
    private(set) var trips: [EVTrip] = []
    private(set) var historySummary: EVHistorySummary?
    private(set) var checks: [EVCheckItem] = []
    private(set) var mapStations: [EVMapStation] = []
    private(set) var mapTotalInRadius: Int = 0
    private(set) var mapError: String?
    /// Ture til kortet. Nil, indtil de er hentet første gang.
    private(set) var mapTrips: [EVTrip]?
    private(set) var mapTripsFailed = false
    private(set) var updateCheck: EVUpdateCheckResponse?

    var selectedVehicleID: String? = EVSharedSettings.selectedVehicleID

    private(set) var isLoading = false
    private(set) var isBusyCommand = false
    private(set) var lastError: String?
    private(set) var toastMessage: String?
    private(set) var toastIsError = false
    private(set) var vehicleImages: [String: UIImage] = [:]
    @ObservationIgnored private var vehicleImagePaths: [String: String] = [:]

    var themeSetting: EVThemeSetting = EVSharedSettings.themeSetting {
        didSet { EVSharedSettings.themeSetting = themeSetting }
    }

    @ObservationIgnored private var sseTask: Task<Void, Never>?
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var activeClient: EVAPIClient?
    @ObservationIgnored private var lastRefreshAt = Date.distantPast
    @ObservationIgnored private var lastWidgetReloadAt = Date.distantPast

    init() {
        if let cached = EVWidgetStore.loadCached() {
            self.state = cached.state
            self.prices = cached.prices
        }
        connection.onNetworkChange = { [weak self] in
            Task { await self?.connectAndRefresh(full: false) }
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch themeSetting {
        case .dark: .dark
        case .light: .light
        case .auto: nil
        }
    }

    var vehicles: [EVVehicle] { state?.sortedVehicles ?? [] }
    var chargers: [EVCharger] { state?.sortedChargers ?? [] }

    var activeVehicle: EVVehicle? {
        if let id = selectedVehicleID, let match = vehicles.first(where: { $0.id == id }) {
            return match
        }
        return vehicles.first
    }

    var activeCharger: EVCharger? {
        guard let v = activeVehicle else { return chargers.first }
        return state?.charger(for: v)
    }

    var currentBaseURL: String? {
        connection.activeURL ?? EVSharedSettings.lastGoodURL ?? (EVSharedSettings.homeURL.isEmpty ? EVSharedSettings.outsideURL : EVSharedSettings.homeURL)
    }

    func selectVehicle(_ id: String) {
        selectedVehicleID = id
        EVSharedSettings.selectedVehicleID = id
    }

    func showToast(_ msg: String, isError: Bool = false) {
        toastTask?.cancel()
        toastMessage = msg
        toastIsError = isError
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(isError ? .error : .success)
        toastTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            self.toastMessage = nil
        }
    }

    func consumePendingTab() {
        if let raw = EVSharedSettings.pendingTab, let tab = EVTab(rawValue: raw) {
            selectedTab = tab
            EVSharedSettings.pendingTab = nil
        }
    }

    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "evledger" else { return }
        let host = (url.host ?? "").lowercased()
        if let tab = EVTab(rawValue: host) {
            selectedTab = tab
        } else if host == "kort" {
            selectedTab = .map
        } else if host == "regnskab" {
            selectedTab = .ledger
        } else if host == "biler" {
            selectedTab = .devices
        } else if host == "indstillinger" {
            selectedTab = .settings
        } else {
            selectedTab = .overview
        }
    }

    // MARK: - Livscyklus & forbindelse

    func start() {
        isConfigured = EVSharedSettings.isConfigured
        consumePendingTab()
        guard isConfigured else { return }
        EVSharedSettings.mirrorExistingWidgetSettings()
        Task { await connectAndRefresh(full: true) }
    }

    func stopLiveStreams() {
        sseTask?.cancel()
        pollTask?.cancel()
        sseTask = nil
        pollTask = nil
    }

    func connectAndRefresh(full: Bool) async {
        guard EVSharedSettings.isConfigured else {
            isConfigured = false
            return
        }
        isConfigured = true
        isLoading = true
        defer { isLoading = false }

        let choice = await connection.resolve(
            home: EVSharedSettings.homeURL,
            outside: EVSharedSettings.outsideURL,
            mode: EVSharedSettings.connectionMode
        ) { [weak self] lateHome in
            guard let self else { return }
            self.activeClient = EVAPIClient(baseURL: lateHome.url)
            self.restartSSE()
        }

        guard let choice else {
            lastError = "Kunne ikke forbinde til EV Ledger (hjemme eller udefra)."
            return
        }

        lastError = nil
        activeClient = EVAPIClient(baseURL: choice.url)
        await refreshData(full: full)
        restartSSE()
        restartPolling()
    }

    func refreshData(full: Bool = false) async {
        guard let client = activeClient else {
            await connectAndRefresh(full: full)
            return
        }
        lastRefreshAt = Date()
        do {
            async let stTask = client.fetchState()
            async let prTask = try? client.fetchPrices()
            async let ckTask = try? client.fetchChecks()

            let st = try await stTask
            let pr = await prTask
            let ck = await ckTask

            guard client === activeClient, EVSharedSettings.isConfigured else { return }
            self.state = st
            if let pr { self.prices = pr }
            if let ck { self.checks = ck }
            self.lastError = nil

            if self.selectedVehicleID == nil || st.vehicles[self.selectedVehicleID ?? ""] == nil {
                self.selectedVehicleID = st.sortedVehicles.first?.id
                EVSharedSettings.selectedVehicleID = self.selectedVehicleID
            }

            let snap = EVWidgetSnapshot(
                fetchedAt: Date(),
                sourceLabel: connection.activeKind?.rawValue ?? "Live",
                state: st,
                prices: self.prices
            )
            EVWidgetStore.save(snap)
            // Under live kørsel kommer der nye data hvert 5. sekund; widgets behøver ikke følge det tempo
            if !wantsLiveMap || Date().timeIntervalSince(lastWidgetReloadAt) >= 30 {
                lastWidgetReloadAt = Date()
                WidgetCenter.shared.reloadAllTimelines()
            }
            syncChargeActivity(st)

            Task { await self.loadVehicleImages(for: st.sortedVehicles, using: client) }

            if full {
                await refreshHistory()
            }
        } catch let err as EVAPIError {
            self.lastError = err.localizedDescription
        } catch {
            self.lastError = error.localizedDescription
        }
    }

    func refreshHistory() async {
        guard let client = activeClient else { return }
        async let sTask = try? client.fetchSessions(limit: 250)
        async let tTask = try? client.fetchTrips(limit: 250)
        async let sumTask = try? client.fetchHistorySummary()
        if let s = await sTask { self.sessions = s }
        if let t = await tTask { self.trips = t }
        if let sum = await sumTask { self.historySummary = sum }
    }

    func refreshMapTrips() async {
        // Åbnes appen direkte på kortet, er der ikke forbindelse endnu
        if activeClient == nil { await connectAndRefresh(full: false) }
        guard let client = activeClient else {
            mapTripsFailed = true
            return
        }
        do {
            mapTrips = try await client.fetchMapTrips()
            mapTripsFailed = false
        } catch is CancellationError {
            return
        } catch {
            mapTripsFailed = true
        }
    }

    @discardableResult
    func refreshMapChargers(lat: Double, lon: Double, radiusKm: Int = 25, kind: EVStationKind = .all, fastOnly: Bool = false, query: String = "") async -> EVMapChargersResponse? {
        guard let client = activeClient else {
            await connectAndRefresh(full: false)
            guard let retryClient = activeClient else { return nil }
            return try? await performMapFetch(client: retryClient, lat: lat, lon: lon, radiusKm: radiusKm, kind: kind, fastOnly: fastOnly, query: query)
        }
        return try? await performMapFetch(client: client, lat: lat, lon: lon, radiusKm: radiusKm, kind: kind, fastOnly: fastOnly, query: query)
    }

    private func performMapFetch(client: EVAPIClient, lat: Double, lon: Double, radiusKm: Int, kind: EVStationKind, fastOnly: Bool, query: String) async throws -> EVMapChargersResponse {
        do {
            let res = try await client.fetchMapChargersResponse(lat: lat, lon: lon, radiusKm: radiusKm, kind: kind, fastOnly: fastOnly, query: query)
            // Et nyere opslag har afløst dette, så svaret må ikke overskrive kortet
            try Task.checkCancellation()
            self.mapStations = res.stations
            self.mapTotalInRadius = res.totalInRadius ?? res.stations.count
            self.mapError = nil
            return res
        } catch {
            if Task.isCancelled { throw error }
            self.mapError = error.localizedDescription
            throw error
        }
    }

    func runUpdateCheck() async {
        guard let client = activeClient else { return }
        if let res = try? await client.checkServerUpdate() {
            self.updateCheck = res
        }
    }

    private func loadVehicleImages(for list: [EVVehicle], using client: EVAPIClient) async {
        for v in list {
            let path = v.resolvedImageURL ?? v.defaultImageURL
            guard let path, !path.isEmpty, !path.lowercased().hasSuffix(".svg") else { continue }
            if vehicleImages[v.id] != nil && vehicleImagePaths[v.id] == path { continue }
            if let data = await client.fetchImageData(path: path), let img = UIImage(data: data) {
                self.vehicleImages[v.id] = img
                self.vehicleImagePaths[v.id] = path
            }
        }
    }

    /// Kortet er fremme, og den valgte bil kører lige nu.
    private var wantsLiveMap: Bool {
        selectedTab == .map && activeVehicle?.telemetry?.isDriving == true
    }

    /// Sikkerhedsnet under SSE-strømmen: hvert 5. sekund på kortet når bilen kører, ellers hvert 30.
    /// Har strømmen lige leveret friske data, springes opslaget over.
    private func restartPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self else { break }
                let interval: TimeInterval = self.wantsLiveMap ? 4.5 : 29.5
                if Date().timeIntervalSince(self.lastRefreshAt) >= interval {
                    await self.refreshData(full: false)
                }
            }
        }
    }

    private func restartSSE() {
        sseTask?.cancel()
        guard let client = activeClient, let url = URL(string: client.baseURL + "/api/events") else { return }
        let apiKey = client.apiKey
        let sessionToken = client.sessionToken

        sseTask = Task.detached(priority: .utility) { [weak self] in
            var req = URLRequest(url: url, timeoutInterval: 90)
            req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
            if let apiKey, !apiKey.isEmpty {
                req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            } else if let sessionToken, !sessionToken.isEmpty {
                req.setValue("evledger_session=\(sessionToken); evledger_v2_session=\(sessionToken)", forHTTPHeaderField: "Cookie")
            }
            while !Task.isCancelled {
                do {
                    let (bytes, resp) = try await URLSession.shared.bytes(for: req)
                    guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                        try? await Task.sleep(for: .seconds(8))
                        continue
                    }
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        if line.hasPrefix("data:") {
                            await self?.refreshData(full: false)
                        }
                    }
                } catch {
                    try? await Task.sleep(for: .seconds(6))
                }
            }
        }
    }

    /// Ladning på låseskærmen og i Dynamic Island. Nye visninger må kun startes, mens appen er fremme.
    private func syncChargeActivity(_ st: EVState) {
        guard isConfigured else { return }
        let isActive = UIApplication.shared.applicationState == .active
        Task { await ChargeActivityController.shared.sync(st, canStart: isActive) }
    }

    func setWidgetDesign(_ design: EVWidgetDesign) {
        EVSharedSettings.widgetDesign = design
        WidgetCenter.shared.reloadAllTimelines()
        Task { await refreshData(full: false) }
    }

    func setLiveActivityEnabled(_ enabled: Bool) {
        EVSharedSettings.liveActivityEnabled = enabled
        if enabled {
            Task { await refreshData(full: false) }
        } else {
            Task { await ChargeActivityController.shared.endAll() }
        }
    }

    // MARK: - Bil- & ladehandlinger

    func setChargeMode(_ mode: EVChargeMode, for vehicle: EVVehicle) async {
        guard let client = activeClient else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        let value = mode == .smart
            ? EVChargeRules.smartValue(currentMode: vehicle.chargeMode, defaultMode: vehicle.defaultChargeMode)
            : mode.rawValue
        do {
            try await client.patchVehicle(vehicle.id, fields: ["charge_mode": value])
            await refreshData(full: false)
            showToast("\(vehicle.name): \(mode.title)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func updateVehiclePlan(
        _ vehicle: EVVehicle,
        targetSoc: Int? = nil,
        readyBy: String,
        weekPlanEnabled: Bool? = nil,
        oneTimeDeadline: String? = nil,
        oneTimeTargetSoc: Int? = nil,
        clearOneTime: Bool = false,
        sessionTargetSoc: Int? = nil
    ) async {
        guard let client = activeClient else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        var fields: [String: Any] = [
            "ready_by": readyBy,
        ]
        if let targetSoc { fields["target_soc"] = targetSoc }
        if let weekPlanEnabled { fields["week_plan_enabled"] = weekPlanEnabled }
        if clearOneTime {
            fields["clear_one_time"] = true
        } else if let oneTimeDeadline, let oneTimeTargetSoc {
            fields["one_time_deadline"] = oneTimeDeadline
            fields["one_time_target_soc"] = oneTimeTargetSoc
        }
        if let sessionTargetSoc {
            fields["session_target_soc"] = sessionTargetSoc
        }
        do {
            try await client.patchVehicle(vehicle.id, fields: fields)
            await refreshData(full: false)
            showToast("Ladeplan gemt for \(vehicle.name)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func sendVehicleCommand(
        _ command: String,
        params: [String: Any] = [:],
        for vehicle: EVVehicle,
        sensitiveReason: String? = nil,
        successLabel: String
    ) async {
        guard let client = activeClient else { return }
        if let reason = sensitiveReason {
            let ok = await lock.authenticateSensitive(reason: reason)
            guard ok else { return }
        }
        isBusyCommand = true
        defer { isBusyCommand = false }
        do {
            try await client.sendVehicleCommand(vehicle.id, command: command, params: params)
            await refreshData(full: false)
            showToast(successLabel)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func syncVehicle(_ vehicle: EVVehicle, wake: Bool) async {
        guard let client = activeClient else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        do {
            try await client.syncVehicle(vehicle.id, wake: wake)
            await refreshData(full: false)
            showToast(wake ? "\(vehicle.name) vækket og opdateret" : "\(vehicle.name) opdateret")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func updateClimatePlan(for vehicle: EVVehicle, fields: [String: Any], successLabel: String) async {
        guard let client = activeClient else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        do {
            try await client.updateClimatePlan(vehicle.id, fields: fields)
            await refreshData(full: false)
            showToast(successLabel)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func answerCheapFill(for vehicle: EVVehicle, night: String, yes: Bool) async {
        guard let client = activeClient else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        do {
            try await client.answerCheapFill(vehicle.id, night: night, yes: yes)
            await refreshData(full: false)
            showToast(yes ? "Planlagt til billig nat" : "Beholder standardplanen")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func applySkipExpensive(for vehicle: EVVehicle, targetSoc: Int) async {
        guard let client = activeClient else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        do {
            try await client.patchVehicle(vehicle.id, fields: ["session_target_soc": targetSoc])
            await refreshData(full: false)
            showToast("Nøjes med \(targetSoc) % denne gang")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func fixCheck(_ check: EVCheckItem) async {
        guard let client = activeClient else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        do {
            try await client.fixCheck(check.id)
            await refreshData(full: false)
            showToast("Rettelse udført: \(check.title)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func sendZaptecCommand(_ command: String, value: Any? = nil, charger: EVCharger, reason: String) async {
        guard let client = activeClient else { return }
        let ok = await lock.authenticateSensitive(reason: reason)
        guard ok else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        do {
            try await client.sendZaptecCommand(charger.id, command: command, value: value)
            await refreshData(full: false)
            showToast("Kommando sendt til \(charger.name)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func toggleTripBusiness(_ trip: EVTrip) async {
        guard let client = activeClient else { return }
        do {
            try await client.updateTripBusiness(trip.id, business: !trip.business)
            await refreshHistory()
            showToast(!trip.business ? "Markeret som erhverv" : "Markeret som privat")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func startGuestCharge(
        chargerID: String?,
        guestName: String,
        amps: Int,
        maxKwh: Double?,
        priceOverride: Double?,
        autoStopOnUnplug: Bool
    ) async {
        guard let client = activeClient else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        do {
            try await client.startGuestCharge(
                chargerID: chargerID,
                guestName: guestName,
                amps: amps,
                maxKwh: maxKwh,
                priceOverride: priceOverride,
                autoStopOnUnplug: autoStopOnUnplug
            )
            await refreshData(full: false)
            showToast("Gæsteladning startet (\(amps) A)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func stopGuestCharge() async {
        guard let client = activeClient else { return }
        isBusyCommand = true
        defer { isBusyCommand = false }
        do {
            try await client.stopGuestCharge()
            await refreshData(full: false)
            showToast("Gæsteladning afsluttet")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func signOut() {
        stopLiveStreams()
        Task { await ChargeActivityController.shared.endAll() }
        EVKeychain.clearAll()
        EVWidgetStore.clear()
        EVSharedSettings.onboardingDone = false
        state = nil
        prices = nil
        sessions = []
        trips = []
        historySummary = nil
        checks = []
        activeClient = nil
        isConfigured = false
        WidgetCenter.shared.reloadAllTimelines()
    }
}
