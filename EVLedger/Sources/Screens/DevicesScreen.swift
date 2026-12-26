import SwiftUI

/// Biler, Ladebokse (inkl. sikker Zaptec-styring med dobbelt-bekræftelse + Face ID), Sol/Sikringer og Sundhedstjek.
struct DevicesScreen: View {
    let store: EVStore

    @State private var confirmCharger: EVCharger?
    @State private var pendingZaptecAction: (cmd: String, title: String)?

    var body: some View {
        NavigationStack {
            ZStack {
                EVBackgroundView()
                ScrollView {
                    VStack(spacing: 18) {
                        chargersSection
                        vehiclesSection
                        if let site = store.state?.site, (site.hasSolar || site.hasBattery) {
                            solarSection(site)
                        }
                        checksSection
                    }
                    .padding(16)
                }
                .refreshable {
                    await store.refreshData(full: false)
                }
            }
            .navigationTitle("Biler & Ladere")
            .navigationBarTitleDisplayMode(.large)
            .confirmationDialog(
                pendingZaptecAction?.title ?? "Bekræft ladeboks-kommando",
                isPresented: Binding(
                    get: { pendingZaptecAction != nil },
                    set: { if !$0 { pendingZaptecAction = nil; confirmCharger = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let ch = confirmCharger, let act = pendingZaptecAction {
                    Button("Ja, udfør (\(act.title))", role: .destructive) {
                        let cmd = act.cmd
                        let title = act.title
                        pendingZaptecAction = nil
                        confirmCharger = nil
                        Task {
                            await store.sendZaptecCommand(cmd, charger: ch, reason: "\(title) på \(ch.name)")
                        }
                    }
                }
                Button("Annullér", role: .cancel) {
                    pendingZaptecAction = nil
                    confirmCharger = nil
                }
            } message: {
                Text("Kommandoen sendes gennem EV Ledgers sikkerheds-governor og kræver \(EVBiometry.name).")
            }
        }
    }

    // MARK: - Ladebokse

    private var chargersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ladebokse")
                .font(.headline)

            if store.chargers.isEmpty {
                Text("Ingen ladebokse konfigureret")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .evCard(cornerRadius: 18)
            } else {
                ForEach(store.chargers) { ch in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "ev.charger.fill")
                                .font(.title3)
                                .foregroundStyle(ch.online ? EVColors.emerald : EVColors.danger)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ch.name)
                                    .font(.headline)
                                Text("\(ch.driver.uppercased()) · \(ch.activePhases) faser · maks \(Int(ch.maxCurrent)) A")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(ch.online ? "Online" : "Offline")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .foregroundStyle(ch.online ? EVColors.emerald : EVColors.danger)
                                .background((ch.online ? EVColors.emerald : EVColors.danger).opacity(0.15), in: Capsule())
                        }

                        HStack(spacing: 14) {
                            miniMetric("Effekt", EVFormat.kw(ch.powerW / 1000.0))
                            miniMetric("Strøm", "\(EVFormat.oneDecimal(ch.currentA)) A")
                            miniMetric("Session", EVFormat.kwh(ch.energyKwh))
                        }

                        if !ch.statusExplain.isEmpty {
                            Text(ch.statusExplain)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let fault = ch.fault, let msg = fault.message, !msg.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(EVColors.danger)
                                Text(msg)
                                    .font(.caption)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(EVColors.danger.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                        }

                        if ch.driver.lowercased() == "zaptec" && ch.online {
                            HStack(spacing: 8) {
                                Button("Genoptag") {
                                    confirmCharger = ch
                                    pendingZaptecAction = ("resume", "Genoptag ladning")
                                }
                                .buttonStyle(.bordered)
                                .font(.caption.weight(.semibold))

                                Button("Stop") {
                                    confirmCharger = ch
                                    pendingZaptecAction = ("stop", "Stop ladning")
                                }
                                .buttonStyle(.bordered)
                                .font(.caption.weight(.semibold))

                                Spacer()

                                Button("Genstart", role: .destructive) {
                                    confirmCharger = ch
                                    pendingZaptecAction = ("restart", "Genstart ladeboks")
                                }
                                .buttonStyle(.bordered)
                                .font(.caption.weight(.semibold))
                            }
                        }
                    }
                    .padding(16)
                    .evCard(cornerRadius: 20, accent: ch.online ? nil : EVColors.danger)
                }
            }
        }
    }

    private func miniMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
    }

    // MARK: - Biler

    private var vehiclesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Biler")
                .font(.headline)

            ForEach(store.vehicles) { v in
                let activity = v.activity(charger: store.state?.charger(for: v))
                HStack(spacing: 12) {
                    EVBatteryRing(soc: v.displaySoc, targetSoc: nil, rangeKm: nil, isCharging: v.charging, size: 52, lineWidth: 5, showLabels: false)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(v.name)
                            .font(.headline)
                        Text(activity.label)
                            .font(.caption)
                            .foregroundStyle(activity.tint)
                        Text(v.subtitleText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Task { await store.syncVehicle(v, wake: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .frame(width: 36, height: 36)
                            .background(Color.primary.opacity(0.07), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .evCard(cornerRadius: 18)
                .onTapGesture {
                    store.selectVehicle(v.id)
                    store.selectedTab = .overview
                }
            }
        }
    }

    // MARK: - Solceller & Husbatteri

    private func solarSection(_ site: EVSiteState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Solceller & Hus")
                .font(.headline)
            HStack(spacing: 10) {
                miniMetric("Sol", EVFormat.kw((site.pvW ?? 0) / 1000.0))
                miniMetric("Net", EVFormat.kw((site.gridW ?? 0) / 1000.0))
                if let bat = site.batterySoc {
                    miniMetric("Batteri", "\(Int(bat.rounded())) %")
                }
            }
            .padding(14)
            .evCard(cornerRadius: 18)
        }
    }

    // MARK: - Sundhedstjek

    private var checksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sundhedstjek")
                .font(.headline)

            if store.checks.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(EVColors.emerald)
                    Text("Alt ser godt ud – ingen advarsler.")
                        .font(.subheadline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .evCard(cornerRadius: 18)
            } else {
                ForEach(store.checks) { item in
                    let sevColor: Color = item.severity == "error" ? EVColors.danger : (item.severity == "warning" ? EVColors.amber : EVColors.cyan)
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.severity == "error" ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(sevColor)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                            if let d = item.detail, !d.isEmpty {
                                Text(d)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if item.canFix {
                            Button("Ret") {
                                Task { await store.fixCheck(item) }
                            }
                            .font(.caption.weight(.bold))
                            .buttonStyle(.borderedProminent)
                            .tint(EVColors.emerald)
                        }
                    }
                    .padding(14)
                    .evCard(cornerRadius: 18, accent: sevColor)
                }
            }
        }
    }
}
