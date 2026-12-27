import SwiftUI
import UIKit

/// 3-trins førstegangsopsætning: Serverforbindelse → Login / API-nøgle → Face ID.
struct OnboardingView: View {
    let store: EVStore

    @State private var step = 1
    @State private var homeURL = EVSharedSettings.homeURL
    @State private var outsideURL = EVSharedSettings.outsideURL
    @State private var testStatus: String?
    @State private var testOK = false
    @State private var isTesting = false
    @State private var activeTestURL = ""

    @State private var authTab = 0 // 0 = login, 1 = API-nøgle
    @State private var username = EVSharedSettings.username
    @State private var password = ""
    @State private var mfaTicket: String?
    @State private var mfaCode = ""
    @State private var manualApiKey = ""
    @State private var authError: String?
    @State private var isSigningIn = false

    @State private var enableFaceID = true
    @State private var enableSensitiveFaceID = true
    @State private var finishError: String?

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                EVBackgroundView()
                ScrollView {
                    VStack(spacing: 22) {
                        header
                        stepIndicator

                        Group {
                            if step == 1 {
                                serverStep
                            } else if step == 2 {
                                loginStep
                            } else {
                                faceIDStep
                            }
                        }
                        .padding(20)
                        .evCard(cornerRadius: 24)
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationBarHidden(true)
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image("LaunchGlyph")
                .resizable()
                .scaledToFit()
                .frame(width: 78, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: EVColors.emerald.opacity(0.35), radius: 18, y: 6)

            VStack(spacing: 2) {
                Text("EV Ledger")
                    .font(.title.weight(.bold))
                Text("Smart Charge")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(EVColors.emerald)
            }
        }
        .padding(.top, 12)
    }

    private var stepIndicator: some View {
        HStack(spacing: 8) {
            ForEach(1...3, id: \.self) { i in
                Capsule()
                    .fill(i <= step ? EVColors.emerald : Color.secondary.opacity(0.25))
                    .frame(height: 5)
            }
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Trin 1: Server

    private var serverStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("1. Forbind til din server")
                .font(.headline)
            Text("Angiv adressen til din EV Ledger-server hjemme på LAN og eventuelt udefra (Tailscale eller domæne). Appen skifter automatisk.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("Hjemme-adresse (LAN)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("http://192.168.1.10:8780", text: $homeURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(12)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Udefra-adresse (valgfri)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("https://evledger.dit-domaene.ts.net", text: $outsideURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(12)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            }

            if let testStatus {
                HStack(spacing: 8) {
                    Image(systemName: testOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(testOK ? EVColors.emerald : EVColors.amber)
                    Text(testStatus)
                        .font(.footnote)
                }
            }

            Button {
                dismissKeyboard()
                Task { await testConnection() }
            } label: {
                HStack(spacing: 8) {
                    if isTesting { ProgressView().tint(.white) }
                    Text(isTesting ? "Tester forbindelse..." : "Test og fortsæt")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(EVColors.emerald, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            .buttonStyle(EVPressButtonStyle())
            .disabled(isTesting || (homeURL.trimmingCharacters(in: .whitespaces).isEmpty && outsideURL.trimmingCharacters(in: .whitespaces).isEmpty))
        }
    }

    private func testConnection() async {
        isTesting = true
        testStatus = nil
        testOK = false
        defer { isTesting = false }

        let h = EVSharedSettings.normalizeURL(homeURL)
        let o = EVSharedSettings.normalizeURL(outsideURL)

        if !h.isEmpty {
            let res = await EVAPIClient.healthCheck(h, timeout: 4)
            if res.ok {
                EVSharedSettings.homeURL = h
                EVSharedSettings.outsideURL = o
                activeTestURL = h
                testOK = true
                testStatus = "Forbundet hjemme (\(res.ms) ms · v\(res.version ?? "?"))"
                step = 2
                return
            }
        }
        if !o.isEmpty {
            let res = await EVAPIClient.healthCheck(o, timeout: 6)
            if res.ok {
                EVSharedSettings.homeURL = h
                EVSharedSettings.outsideURL = o
                activeTestURL = o
                testOK = true
                testStatus = "Forbundet udefra (\(res.ms) ms · v\(res.version ?? "?"))"
                step = 2
                return
            }
        }
        testStatus = "Kunne ikke nå serveren. Tjek adressen og at telefonen har adgang."
    }

    // MARK: - Trin 2: Login eller API-nøgle

    private var loginStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("2. Log ind")
                .font(.headline)

            Picker("Metode", selection: $authTab) {
                Text("Brugernavn & kode").tag(0)
                Text("API-nøgle").tag(1)
            }
            .pickerStyle(.segmented)

            if authTab == 0 {
                Text("Ved login opretter appen automatisk en dedikeret nøgle i din iPhones Keychain, så både appen og dine widgets altid kan opdatere sikkert.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                TextField("Brugernavn", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.username)
                    .padding(12)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))

                SecureField("Adgangskode", text: $password)
                    .textContentType(.password)
                    .padding(12)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))

                if mfaTicket != nil {
                    TextField("6-cifret tofaktor-kode", text: $mfaCode)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .padding(12)
                        .background(EVColors.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }
            } else {
                Text("Indsæt en API-nøgle oprettet under Indstillinger → API-nøgler i EV Ledger.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                SecureField("evl_...", text: $manualApiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            }

            if let authError {
                Text(authError)
                    .font(.footnote)
                    .foregroundStyle(EVColors.danger)
            }

            HStack(spacing: 12) {
                Button {
                    dismissKeyboard()
                    step = 1
                } label: {
                    Text("Tilbage")
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 84, minHeight: 52)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(EVPressButtonStyle())

                Button {
                    dismissKeyboard()
                    Task { await signIn() }
                } label: {
                    HStack(spacing: 8) {
                        if isSigningIn { ProgressView().tint(.white) }
                        Text(mfaTicket != nil ? "Bekræft kode" : (isSigningIn ? "Logger ind..." : "Log ind"))
                            .font(.headline)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(EVColors.emerald, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(EVPressButtonStyle())
                .disabled(isSigningIn)
            }
        }
    }

    private func signIn() async {
        isSigningIn = true
        authError = nil
        defer { isSigningIn = false }

        let url = activeTestURL.isEmpty ? (EVSharedSettings.homeURL.isEmpty ? EVSharedSettings.outsideURL : EVSharedSettings.homeURL) : activeTestURL

        do {
            if authTab == 1 {
                let key = manualApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty else { authError = "Indtast en API-nøgle."; return }
                let client = EVAPIClient(baseURL: url, apiKey: key, sessionToken: nil)
                let me = try await client.authMe()
                guard let user = me.user else { authError = "API-nøglen blev ikke godkendt."; return }
                EVKeychain.set(key, for: .apiKey)
                EVSharedSettings.username = user.username
                EVSharedSettings.userRole = user.role
                step = 3
            } else {
                let client = EVAPIClient(baseURL: url, apiKey: nil, sessionToken: nil)
                let result: (sessionCookie: String?, apiKey: String?, user: EVUser?)
                if let ticket = mfaTicket {
                    result = try await client.verifyLoginCode(ticket: ticket, code: mfaCode.trimmingCharacters(in: .whitespaces))
                } else {
                    result = try await client.login(username: username.trimmingCharacters(in: .whitespaces), password: password)
                }
                let savedKey = (result.apiKey != nil) ? EVKeychain.set(result.apiKey, for: .apiKey) : false
                let savedCookie = (result.sessionCookie != nil) ? EVKeychain.set(result.sessionCookie, for: .sessionToken) : false
                guard savedKey || savedCookie else {
                    authError = "Login godkendt, men serveren returnerede ingen session eller API-nøgle. Prøv igen eller brug en API-nøgle."
                    return
                }
                EVSharedSettings.username = result.user?.username ?? username
                EVSharedSettings.userRole = result.user?.role ?? "family"
                mfaTicket = nil
                finishError = nil
                step = 3
            }
        } catch EVAPIError.mfaRequired(let ticket) {
            mfaTicket = ticket
            authError = nil
        } catch {
            authError = error.localizedDescription
        }
    }

    // MARK: - Trin 3: Face ID

    private var faceIDStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: EVBiometry.symbol)
                    .font(.system(size: 36))
                    .foregroundStyle(EVColors.emerald)
                VStack(alignment: .leading, spacing: 2) {
                    Text("3. Beskyt med \(EVBiometry.name)")
                        .font(.headline)
                    Text("Kan altid ændres under Indstillinger.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Toggle("Lås EV Ledger med \(EVBiometry.name)", isOn: $enableFaceID)
                .tint(EVColors.emerald)

            Toggle("Kræv \(EVBiometry.name) til følsomme handlinger (lås bil op, genstart ladeboks)", isOn: $enableSensitiveFaceID)
                .tint(EVColors.emerald)

            if let finishError {
                Text(finishError)
                    .font(.footnote)
                    .foregroundStyle(EVColors.danger)
            }

            HStack(spacing: 12) {
                Button {
                    step = 2
                } label: {
                    Text("Tilbage")
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 84, minHeight: 52)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(EVPressButtonStyle())

                Button {
                    dismissKeyboard()
                    if EVSharedSettings.homeURL.isEmpty && !homeURL.trimmingCharacters(in: .whitespaces).isEmpty {
                        EVSharedSettings.homeURL = homeURL
                    }
                    if EVSharedSettings.outsideURL.isEmpty && !outsideURL.trimmingCharacters(in: .whitespaces).isEmpty {
                        EVSharedSettings.outsideURL = outsideURL
                    }
                    guard EVSharedSettings.isConfigured else {
                        finishError = "Login eller serveradresse mangler i Keychain — gå et trin tilbage og log ind igen."
                        return
                    }
                    EVSharedSettings.faceIDLock = enableFaceID
                    EVSharedSettings.requireAuthForSensitive = enableSensitiveFaceID
                    EVSharedSettings.hideInSwitcher = true
                    EVSharedSettings.onboardingDone = true
                    store.lock.reloadSettings()
                    store.start()
                } label: {
                    Text("Færdig · Åbn EV Ledger")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            LinearGradient(colors: [EVColors.emerald, EVColors.cyan], startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(EVPressButtonStyle())
            }
        }
    }
}
