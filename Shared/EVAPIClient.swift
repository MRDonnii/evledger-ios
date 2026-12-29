import Foundation

enum EVAPIError: LocalizedError, Sendable {
    case notConfigured
    case invalidURL(String)
    case unauthorized(String)
    case mfaRequired(ticket: String)
    case serverError(Int, String)
    case network(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "EV Ledger er ikke forbundet endnu."
        case .invalidURL(let u): "Ugyldig serveradresse: \(u)"
        case .unauthorized(let m): m.isEmpty ? "Login eller API-nøgle afvist." : m
        case .mfaRequired: "Indtast 6-cifret tofaktor-kode."
        case .serverError(let code, let msg): msg.isEmpty ? "Serverfejl (\(code))" : msg
        case .network(let msg): msg
        case .decoding(let msg): "Kunne ikke læse svar fra serveren: \(msg)"
        }
    }
}

struct EVHealthResult: Sendable, Equatable {
    let ok: Bool
    let ms: Int
    let version: String?
    let url: String
    let message: String
}

/// Fælles HTTP-klient til EV Ledger – Smart Charge (bruges af både appen og WidgetKit).
final class EVAPIClient: Sendable {
    let baseURL: String
    let apiKey: String?
    let sessionToken: String?

    init(baseURL: String, apiKey: String? = EVKeychain.get(.apiKey), sessionToken: String? = EVKeychain.get(.sessionToken)) {
        self.baseURL = EVSharedSettings.normalizeURL(baseURL)
        self.apiKey = apiKey
        self.sessionToken = sessionToken
    }

    static func healthCheck(_ rawURL: String, timeout: TimeInterval = 4.0) async -> EVHealthResult {
        let base = EVSharedSettings.normalizeURL(rawURL)
        guard let url = URL(string: "\(base)/api/health") else {
            return EVHealthResult(ok: false, ms: 0, version: nil, url: base, message: "Ugyldig adresse")
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = timeout
        cfg.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: cfg)
        let started = Date()
        do {
            let (data, resp) = try await session.data(from: url)
            let ms = max(1, Int(Date().timeIntervalSince(started) * 1000))
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return EVHealthResult(ok: false, ms: ms, version: nil, url: base, message: "Uventet svar")
            }
            let h = try? JSONDecoder().decode(EVHealthResponse.self, from: data)
            return EVHealthResult(ok: h?.status == "ok", ms: ms, version: h?.version, url: base, message: "OK")
        } catch {
            let ms = max(1, Int(Date().timeIntervalSince(started) * 1000))
            return EVHealthResult(ok: false, ms: ms, version: nil, url: base, message: error.localizedDescription)
        }
    }

    private func makeRequest(_ path: String, method: String = "GET", body: [String: Any]? = nil, timeout: TimeInterval = 12) throws -> URLRequest {
        guard let url = URL(string: baseURL + path) else { throw EVAPIError.invalidURL(baseURL + path) }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("EVLedgerApp/\(EVAppInfo.version) (iOS)", forHTTPHeaderField: "User-Agent")
        if let apiKey, !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        } else if let sessionToken, !sessionToken.isEmpty {
            req.setValue("evledger_session=\(sessionToken); evledger_v2_session=\(sessionToken)", forHTTPHeaderField: "Cookie")
        }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return req
    }

    private func execute(_ req: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = req.timeoutInterval
        cfg.timeoutIntervalForResource = max(req.timeoutInterval, 20)
        cfg.httpShouldSetCookies = false
        let session = URLSession(configuration: cfg)
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await session.data(for: req)
        } catch {
            throw EVAPIError.network(error.localizedDescription)
        }
        guard let http = resp as? HTTPURLResponse else {
            throw EVAPIError.network("Ugyldigt HTTP-svar")
        }
        if http.statusCode == 401 {
            let detail = Self.extractErrorDetail(data)
            throw EVAPIError.unauthorized(detail)
        }
        if !(200..<300).contains(http.statusCode) {
            throw EVAPIError.serverError(http.statusCode, Self.extractErrorDetail(data))
        }
        return (data, http)
    }

    private static func extractErrorDetail(_ data: Data) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let d = obj["detail"] as? String { return d }
            if let d = obj["detail"] as? [String: Any], let m = d["message"] as? String { return m }
            if let e = obj["error"] as? String { return e }
        }
        return String(data: data.prefix(200), encoding: .utf8) ?? ""
    }

    private func decode<T: Decodable>(_ type: T.Type, path: String, method: String = "GET", body: [String: Any]? = nil, timeout: TimeInterval = 12) async throws -> T {
        let req = try makeRequest(path, method: method, body: body, timeout: timeout)
        let (data, _) = try await execute(req)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw EVAPIError.decoding(error.localizedDescription)
        }
    }

    // MARK: - Auth

    func authMe() async throws -> EVAuthMeResponse {
        try await decode(EVAuthMeResponse.self, path: "/api/auth/me", timeout: 8)
    }

    /// Logger ind med brugernavn + kodeord og udtrækker session-cookien.
    /// Hvis brugeren er admin, forsøger vi desuden at oprette en dedikeret API-nøgle til telefon & widgets.
    func login(username: String, password: String) async throws -> (sessionCookie: String?, apiKey: String?, user: EVUser?) {
        let req = try makeRequest("/api/auth/login", method: "POST", body: ["username": username, "password": password], timeout: 12)
        let (data, http) = try await execute(req)
        let res = try JSONDecoder().decode(EVLoginResponse.self, from: data)
        if res.mfaRequired == true, let ticket = res.ticket {
            throw EVAPIError.mfaRequired(ticket: ticket)
        }
        let cookie = Self.extractSessionCookie(from: http)
        return try await finishLogin(cookie: cookie, fallbackUser: res.user)
    }

    func verifyLoginCode(ticket: String, code: String) async throws -> (sessionCookie: String?, apiKey: String?, user: EVUser?) {
        let req = try makeRequest("/api/auth/login/code", method: "POST", body: ["ticket": ticket, "code": code], timeout: 12)
        let (data, http) = try await execute(req)
        let res = try JSONDecoder().decode(EVLoginResponse.self, from: data)
        let cookie = Self.extractSessionCookie(from: http)
        return try await finishLogin(cookie: cookie, fallbackUser: res.user)
    }

    private func finishLogin(cookie: String?, fallbackUser: EVUser?) async throws -> (sessionCookie: String?, apiKey: String?, user: EVUser?) {
        let tempClient = EVAPIClient(baseURL: baseURL, apiKey: nil, sessionToken: cookie)
        let me = try? await tempClient.authMe()
        let user = me?.user ?? fallbackUser
        var createdKey: String? = nil
        if let user, user.role == "admin" {
            let keyName = "iOS App (\(EVAppInfo.version))"
            if let keyResp: EVCreatedAPIKey = try? await tempClient.decode(
                EVCreatedAPIKey.self,
                path: "/api/api-keys",
                method: "POST",
                body: ["name": keyName, "role": "admin"],
                timeout: 10
            ) {
                createdKey = keyResp.apiKey
            }
        }
        return (cookie, createdKey, user)
    }

    private static func extractSessionCookie(from http: HTTPURLResponse) -> String? {
        guard let url = http.url else { return nil }
        var headers: [String: String] = [:]
        for (k, v) in http.allHeaderFields {
            if let ks = k as? String, let vs = v as? String { headers[ks] = vs }
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: headers, for: url)
        if let c = cookies.first(where: { $0.name == "evledger_session" || $0.name == "evledger_v2_session" }) {
            return c.value
        }
        return nil
    }

    // MARK: - Læse-endpoints

    func fetchState(timeout: TimeInterval = 10) async throws -> EVState {
        try await decode(EVState.self, path: "/api/state", timeout: timeout)
    }

    func fetchPrices(timeout: TimeInterval = 10) async throws -> EVPricesResponse {
        try await decode(EVPricesResponse.self, path: "/api/prices", timeout: timeout)
    }

    func fetchSessions(limit: Int = 200) async throws -> [EVSession] {
        try await decode([EVSession].self, path: "/api/sessions?limit=\(limit)", timeout: 14)
    }

    func fetchTrips(limit: Int = 200) async throws -> [EVTrip] {
        try await decode([EVTrip].self, path: "/api/trips?limit=\(limit)", timeout: 14)
    }

    /// Ture med den kørte vej til kortet.
    func fetchMapTrips(limit: Int = 300) async throws -> [EVTrip] {
        struct Response: Decodable { let trips: [EVTrip]? }
        return try await decode(Response.self, path: "/api/v2/map/trips?limit=\(limit)", timeout: 14).trips ?? []
    }

    func fetchHistorySummary() async throws -> EVHistorySummary {
        try await decode(EVHistorySummary.self, path: "/api/history/summary", timeout: 12)
    }

    func fetchChecks() async throws -> [EVCheckItem] {
        let res = try await decode(EVChecksResponse.self, path: "/api/checks", timeout: 10)
        return res.checks
    }

    func fetchMapChargersResponse(lat: Double, lon: Double, radiusKm: Int = 25, kind: EVStationKind = .all, fastOnly: Bool = false, query: String = "") async throws -> EVMapChargersResponse {
        guard var comps = URLComponents(string: baseURL + "/api/map/chargers") else {
            throw EVAPIError.invalidURL(baseURL + "/api/map/chargers")
        }
        comps.queryItems = [
            URLQueryItem(name: "lat", value: String(format: "%.5f", lat)),
            URLQueryItem(name: "lon", value: String(format: "%.5f", lon)),
            URLQueryItem(name: "radius_km", value: "\(radiusKm)"),
            URLQueryItem(name: "kind", value: kind.rawValue),
            URLQueryItem(name: "min_kw", value: fastOnly ? "\(Int(EVMapStation.fastKw))" : "0"),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "200"),
        ]
        guard let pathWithQuery = comps.url?.absoluteString.replacingOccurrences(of: baseURL, with: "") else {
            throw EVAPIError.invalidURL(baseURL + "/api/map/chargers")
        }
        return try await decode(EVMapChargersResponse.self, path: pathWithQuery, timeout: 15)
    }

    func checkServerUpdate() async throws -> EVUpdateCheckResponse {
        try await decode(EVUpdateCheckResponse.self, path: "/api/system/update/check", timeout: 12)
    }

    func fetchImageData(path: String) async -> Data? {
        let fullPath = path.hasPrefix("http") ? path : (baseURL + (path.hasPrefix("/") ? path : "/\(path)"))
        guard let url = URL(string: fullPath) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        if let apiKey, !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        } else if let sessionToken, !sessionToken.isEmpty {
            req.setValue("evledger_session=\(sessionToken); evledger_v2_session=\(sessionToken)", forHTTPHeaderField: "Cookie")
        }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              !data.isEmpty else {
            return nil
        }
        return data
    }

    func exportSessionsCSVURL() -> URL? {
        URL(string: baseURL + "/api/export/sessions.csv")
    }

    // MARK: - Styrings-endpoints

    func patchVehicle(_ vehicleID: String, fields: [String: Any]) async throws {
        let req = try makeRequest("/api/vehicles/\(vehicleID)", method: "PATCH", body: fields, timeout: 14)
        _ = try await execute(req)
    }

    func updateClimatePlan(_ vehicleID: String, fields: [String: Any]) async throws {
        let req = try makeRequest("/api/vehicles/\(vehicleID)/climate-plan", method: "POST", body: fields, timeout: 16)
        _ = try await execute(req)
    }

    func sendVehicleCommand(_ vehicleID: String, command: String, params: [String: Any] = [:]) async throws {
        var payload: [String: Any] = ["command": command]
        if !params.isEmpty { payload["params"] = params }
        let req = try makeRequest("/api/vehicles/\(vehicleID)/command", method: "POST", body: payload, timeout: 20)
        _ = try await execute(req)
    }

    func syncVehicle(_ vehicleID: String, wake: Bool = false) async throws {
        let req = try makeRequest("/api/vehicles/\(vehicleID)/sync?wake=\(wake ? "true" : "false")", method: "POST", body: [:], timeout: 25)
        _ = try await execute(req)
    }

    func answerCheapFill(_ vehicleID: String, night: String, yes: Bool) async throws {
        let req = try makeRequest("/api/vehicles/\(vehicleID)/cheap-fill", method: "POST", body: [
            "night": night,
            "answer": yes ? "yes" : "no",
        ], timeout: 12)
        _ = try await execute(req)
    }

    func fixCheck(_ checkID: String) async throws {
        let req = try makeRequest("/api/checks/\(checkID)/fix", method: "POST", body: [:], timeout: 15)
        _ = try await execute(req)
    }

    func sendZaptecCommand(_ chargerID: String, command: String, value: Any? = nil) async throws {
        var body: [String: Any] = ["command": command]
        if let value { body["value"] = value }
        let req = try makeRequest("/api/chargers/\(chargerID)/zaptec/command", method: "POST", body: body, timeout: 18)
        _ = try await execute(req)
    }

    func updateTripBusiness(_ tripID: String, business: Bool, purpose: String? = nil) async throws {
        var body: [String: Any] = ["business": business]
        if let purpose { body["purpose"] = purpose }
        let req = try makeRequest("/api/trips/\(tripID)", method: "PATCH", body: body, timeout: 12)
        _ = try await execute(req)
    }

    func startGuestCharge(
        chargerID: String?,
        guestName: String,
        amps: Int,
        maxKwh: Double?,
        priceOverride: Double?,
        autoStopOnUnplug: Bool
    ) async throws {
        var body: [String: Any] = [
            "guest_name": guestName,
            "amps": amps,
            "auto_stop_on_unplug": autoStopOnUnplug,
        ]
        if let chargerID, !chargerID.isEmpty { body["charger_id"] = chargerID }
        if let maxKwh, maxKwh > 0 { body["max_kwh"] = maxKwh }
        if let priceOverride, priceOverride >= 0 { body["price_override"] = priceOverride }
        let req = try makeRequest("/api/guest/start", method: "POST", body: body, timeout: 20)
        _ = try await execute(req)
    }

    func stopGuestCharge() async throws {
        let req = try makeRequest("/api/guest/stop", method: "POST", body: [:], timeout: 20)
        _ = try await execute(req)
    }
}

// MARK: - Fælles Widget Cache & Fetcher (bruges i både app og WidgetKit)

enum EVWidgetStore {
    private static var snapshotFile: URL {
        EVShared.cacheDir.appendingPathComponent("ev-snapshot.json")
    }

    static func save(_ snapshot: EVWidgetSnapshot) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(snapshot) {
            try? data.write(to: snapshotFile, options: .atomic)
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: snapshotFile)
    }

    static func loadCached() -> EVWidgetSnapshot? {
        guard let data = try? Data(contentsOf: snapshotFile) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(EVWidgetSnapshot.self, from: data)
    }

    /// Finder den hurtigste nåbare server (hjemme eller udefra) for widgets og intents.
    static func resolveClient(timeout: TimeInterval = 4.0) async -> (client: EVAPIClient, label: String)? {
        let home = EVSharedSettings.homeURL
        let outside = EVSharedSettings.outsideURL
        let mode = EVSharedSettings.connectionMode

        var candidates: [(url: String, label: String, timeout: TimeInterval)] = []
        switch mode {
        case .home:
            if !home.isEmpty { candidates.append((home, "Hjemme", timeout)) }
        case .outside:
            if !outside.isEmpty { candidates.append((outside, "Udefra", timeout)) }
        case .auto:
            if let last = EVSharedSettings.lastGoodURL, !last.isEmpty, last == home || last == outside {
                let lbl = (last == home) ? "Hjemme" : "Udefra"
                candidates.append((last, lbl, min(2.2, timeout)))
            }
            if !home.isEmpty && home != EVSharedSettings.lastGoodURL {
                candidates.append((home, "Hjemme", min(2.0, timeout)))
            }
            if !outside.isEmpty && outside != EVSharedSettings.lastGoodURL {
                candidates.append((outside, "Udefra", timeout))
            }
        }

        for cand in candidates {
            let h = await EVAPIClient.healthCheck(cand.url, timeout: cand.timeout)
            if h.ok {
                EVSharedSettings.lastGoodURL = cand.url
                return (EVAPIClient(baseURL: cand.url), cand.label)
            }
        }
        return nil
    }

    static func fetchFresh(timeout: TimeInterval = 6.0) async -> EVWidgetSnapshot? {
        // Uden App Group har udvidelsen sit eget lager, som appen ikke kan rydde ved log ud
        guard EVSharedSettings.isConfigured else {
            clear()
            return nil
        }
        guard let resolved = await resolveClient(timeout: min(4.0, timeout)) else {
            return loadCached()
        }
        do {
            async let stateTask = resolved.client.fetchState(timeout: timeout)
            async let pricesTask = try? resolved.client.fetchPrices(timeout: timeout)
            let state = try await stateTask
            // Fejler kun priserne, er de gemte stadig rigtige for de timer, de dækker
            let prices = await pricesTask ?? loadCached()?.prices
            let snap = EVWidgetSnapshot(fetchedAt: Date(), sourceLabel: resolved.label, state: state, prices: prices)
            guard EVSharedSettings.isConfigured else {
                clear()
                return nil
            }
            save(snap)
            return snap
        } catch EVAPIError.unauthorized {
            // Logget ud eller nøglen er trukket tilbage: gamle biloplysninger må ikke blive stående.
            clear()
            return nil
        } catch {
            return loadCached()
        }
    }
}
