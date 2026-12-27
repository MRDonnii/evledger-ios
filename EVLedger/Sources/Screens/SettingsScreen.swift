import SwiftUI
import WebKit
import WidgetKit

/// Indstillinger: Forbindelse, Face ID & Sikkerhed, Widgets, Udseende, Server-status og fuld Web-portal.
struct SettingsScreen: View {
    @Bindable var store: EVStore

    @State private var homeURL = EVSharedSettings.homeURL
    @State private var outsideURL = EVSharedSettings.outsideURL
    @State private var connectionMode = EVSharedSettings.connectionMode
    @State private var faceIDLock = EVSharedSettings.faceIDLock
    @State private var hideInSwitcher = EVSharedSettings.hideInSwitcher
    @State private var lockAfter = EVSharedSettings.lockAfter
    @State private var requireAuthSensitive = EVSharedSettings.requireAuthForSensitive
    @State private var widgetDesign = EVSharedSettings.widgetDesign
    @State private var liveActivityEnabled = EVSharedSettings.liveActivityEnabled
    @State private var showOnLockScreen = EVSharedSettings.showOnLockScreen
    @State private var widgetVehicleID = EVSharedSettings.widgetVehicleID ?? ""

    @State private var showWebPortal = false
    @State private var webPortalPath = "/"
    @State private var showSignOutConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Forbindelse") {
                    HStack {
                        Text("Status")
                        Spacer()
                        HStack(spacing: 6) {
                            Circle()
                                .fill(store.connection.activeKind != nil ? EVColors.emerald : EVColors.amber)
                                .frame(width: 8, height: 8)
                            Text(store.connection.activeKind.map { "\($0.rawValue) (\(store.connection.latencyMs ?? 0) ms)" } ?? "Ikke forbundet")
                                .foregroundStyle(.secondary)
                        }
                    }

                    TextField("Hjemme-URL (LAN)", text: $homeURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                    TextField("Udefra-URL (Tailscale / HTTPS)", text: $outsideURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                    Picker("Forbindelsestilstand", selection: $connectionMode) {
                        ForEach(EVConnectionMode.allCases) { m in
                            Text(m.title).tag(m)
                        }
                    }

                    Button("Gem adresser og test nu") {
                        EVSharedSettings.homeURL = homeURL
                        EVSharedSettings.outsideURL = outsideURL
                        EVSharedSettings.connectionMode = connectionMode
                        Task {
                            await store.connectAndRefresh(full: false)
                            store.showToast(store.connection.activeKind != nil ? "Forbundet (\(store.connection.activeKind!.rawValue))" : "Kunne ikke forbinde", isError: store.connection.activeKind == nil)
                        }
                    }
                    .foregroundStyle(EVColors.emerald)
                }

                Section("Sikkerhed & \(EVBiometry.name)") {
                    Toggle("Lås appen med \(EVBiometry.name)", isOn: $faceIDLock)
                        .tint(EVColors.emerald)
                        .onChange(of: faceIDLock) { _, val in
                            EVSharedSettings.faceIDLock = val
                            store.lock.reloadSettings()
                        }

                    if faceIDLock {
                        Picker("Lås efter", selection: $lockAfter) {
                            Text("Straks").tag(0)
                            Text("1 minut").tag(60)
                            Text("5 minutter").tag(300)
                            Text("15 minutter").tag(900)
                        }
                        .onChange(of: lockAfter) { _, val in
                            EVSharedSettings.lockAfter = val
                            store.lock.reloadSettings()
                        }

                        Button("Lås EV Ledger nu") {
                            store.lock.lockNow()
                        }
                    }

                    Toggle("Skjul indhold i app-skifteren", isOn: $hideInSwitcher)
                        .tint(EVColors.emerald)
                        .onChange(of: hideInSwitcher) { _, val in
                            EVSharedSettings.hideInSwitcher = val
                            store.lock.reloadSettings()
                        }

                    Toggle("Kræv \(EVBiometry.name) til følsomme handlinger", isOn: $requireAuthSensitive)
                        .tint(EVColors.emerald)
                        .onChange(of: requireAuthSensitive) { _, val in
                            EVSharedSettings.requireAuthForSensitive = val
                        }
                }

                Section {
                    EVDesignPicker(design: $widgetDesign, vehicle: store.activeVehicle, charger: store.activeCharger, state: store.state)
                        .onChange(of: widgetDesign) { _, val in
                            store.setWidgetDesign(val)
                        }
                } header: {
                    Text("Widget-design")
                } footer: {
                    Text("Gælder også låseskærmen. Hold fingeren på en widget, og vælg Rediger widget, hvis netop den skal have et andet design.")
                }

                Section("Widgets & Udseende") {
                    Picker("Tema", selection: $store.themeSetting) {
                        ForEach(EVThemeSetting.allCases) { t in
                            Text(t.title).tag(t)
                        }
                    }

                    if !store.vehicles.isEmpty {
                        Picker("Standardbil i widgets", selection: $widgetVehicleID) {
                            Text("Første bil").tag("")
                            ForEach(store.vehicles) { v in
                                Text(v.name).tag(v.id)
                            }
                        }
                        .onChange(of: widgetVehicleID) { _, val in
                            EVSharedSettings.widgetVehicleID = val.isEmpty ? nil : val
                            WidgetCenter.shared.reloadAllTimelines()
                        }
                    }

                    Toggle("Vis batteri & pris på låst låseskærm", isOn: $showOnLockScreen)
                        .tint(EVColors.emerald)
                        .onChange(of: showOnLockScreen) { _, val in
                            EVSharedSettings.showOnLockScreen = val
                            WidgetCenter.shared.reloadAllTimelines()
                        }

                    Toggle("Vis ladning på låseskærm og i Dynamic Island", isOn: $liveActivityEnabled)
                        .tint(EVColors.emerald)
                        .onChange(of: liveActivityEnabled) { _, val in
                            store.setLiveActivityEnabled(val)
                        }

                    Button("Opdatér alle widgets nu") {
                        WidgetCenter.shared.reloadAllTimelines()
                        store.showToast("Widgets opdateret")
                    }
                }

                Section("Avanceret (Fuld web-portal)") {
                    Button {
                        webPortalPath = "/"
                        showWebPortal = true
                    } label: {
                        Label("Åbn fuld EV Ledger web-UI (Katalog, Brugere, Backup)", systemImage: "safari")
                    }
                    Button {
                        webPortalPath = "/log"
                        showWebPortal = true
                    } label: {
                        Label("Se hændelseslog", systemImage: "doc.text.magnifyingglass")
                    }
                    Button {
                        webPortalPath = "/zaptec"
                        showWebPortal = true
                    } label: {
                        Label("Zaptec-værktøjer", systemImage: "wrench.and.screwdriver")
                    }
                }

                Section("Server & Konto") {
                    LabeledContent("Bruger", value: "\(EVSharedSettings.username) (\(EVSharedSettings.userRole))")
                    LabeledContent("App-version", value: "\(EVAppInfo.version) (build \(EVAppInfo.build))")
                    if let ver = store.connection.serverVersion {
                        LabeledContent("Server-version", value: "v\(ver)")
                    }
                    if let upd = store.updateCheck {
                        LabeledContent("Opdatering", value: upd.updateAvailable ? "Ny version: \(upd.latestVersion ?? "?")" : "Opdateret")
                    }
                    Button("Tjek for server-opdatering") {
                        Task {
                            await store.runUpdateCheck()
                            if let u = store.updateCheck {
                                store.showToast(u.updateAvailable ? "Ny serverversion tilgængelig (\(u.latestVersion ?? ""))" : "Serveren er opdateret")
                            }
                        }
                    }
                    Button("Log ud", role: .destructive) {
                        showSignOutConfirm = true
                    }
                }
            }
            .navigationTitle("Indstillinger")
            .navigationBarTitleDisplayMode(.large)
            .confirmationDialog("Log ud af EV Ledger?", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
                Button("Log ud", role: .destructive) { store.signOut() }
                Button("Annullér", role: .cancel) {}
            }
            .sheet(isPresented: $showWebPortal) {
                if let base = store.currentBaseURL, let url = URL(string: base + webPortalPath) {
                    WebPortalSheet(url: url, sessionToken: EVKeychain.get(.sessionToken), apiKey: EVKeychain.get(.apiKey))
                }
            }
        }
    }
}

/// Integreret autentificeret WKWebView til avanceret admin (Katalog, Brugerstyring, Backup, Hændelseslog).
struct WebPortalSheet: View {
    let url: URL
    let sessionToken: String?
    let apiKey: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            EVWebViewRepresentable(url: url, sessionToken: sessionToken, apiKey: apiKey)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("EV Ledger Web")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Luk") { dismiss() }
                    }
                }
        }
    }
}

private struct EVWebViewRepresentable: UIViewRepresentable {
    let url: URL
    let sessionToken: String?
    let apiKey: String?

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.043, green: 0.067, blue: 0.102, alpha: 1)

        var req = URLRequest(url: url)
        if let apiKey, !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        if let sessionToken, !sessionToken.isEmpty, let host = url.host {
            var cookieProps: [HTTPCookiePropertyKey: Any] = [
                .domain: host,
                .path: "/",
                .name: "evledger_session",
                .value: sessionToken,
            ]
            if url.scheme?.lowercased() == "https" {
                cookieProps[.secure] = "TRUE"
            }
            if let cookie = HTTPCookie(properties: cookieProps) {
                web.configuration.websiteDataStore.httpCookieStore.setCookie(cookie) {
                    Task { @MainActor in web.load(req) }
                }
                return web
            }
        }
        web.load(req)
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
