import SwiftUI
import Charts

/// Regnskab & Historik: Månedsoverblik, 6-måneders graf, alle ladninger (med batteri % start→slut) og kørebog.
struct LedgerScreen: View {
    let store: EVStore

    @State private var segment = 0 // 0 = Ladninger, 1 = Kørebog
    @State private var selectedSession: EVSession?

    var body: some View {
        NavigationStack {
            ZStack {
                EVBackgroundView()
                ScrollView {
                    VStack(spacing: 16) {
                        if let sum = store.historySummary {
                            summaryHero(sum)
                            if !sum.months.isEmpty {
                                monthlyChart(Array(sum.months.prefix(6).reversed()))
                            }
                        }

                        Picker("Visning", selection: $segment) {
                            Text("Ladninger (\(store.sessions.count))").tag(0)
                            Text("Kørebog (\(store.trips.count))").tag(1)
                        }
                        .pickerStyle(.segmented)

                        if segment == 0 {
                            sessionsList
                        } else {
                            tripsList
                        }
                    }
                    .padding(16)
                }
                .refreshable {
                    await store.refreshHistory()
                }
            }
            .navigationTitle("Regnskab")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if let csvText = buildCSVExport() {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: csvText, preview: SharePreview("EV Ledger Regnskab.csv")) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
            .task {
                if store.sessions.isEmpty || store.historySummary == nil {
                    await store.refreshHistory()
                }
            }
            .sheet(item: $selectedSession) { session in
                SessionDetailSheet(session: session)
            }
        }
    }

    private func summaryHero(_ sum: EVHistorySummary) -> some View {
        let curMonth = sum.months.first
        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                statBox(
                    title: curMonth.map { "Denne måned (\($0.month))" } ?? "Samlet energi",
                    value: EVFormat.kwh(curMonth?.kwh ?? sum.totalKwh),
                    sub: EVFormat.money(curMonth?.cost ?? sum.totalCost),
                    tint: EVColors.emerald
                )
                statBox(
                    title: "Gns. elpris",
                    value: sum.avgPricePerKwh.map { EVFormat.price($0) } ?? "–",
                    sub: "\(sum.sessionsCount) ladninger i alt",
                    tint: EVColors.cyan
                )
            }
            HStack(spacing: 10) {
                statBox(
                    title: "Kørt i alt",
                    value: EVFormat.km(sum.totalKm),
                    sub: "\(sum.tripsCount) ture registreret",
                    tint: EVColors.amber
                )
                statBox(
                    title: "Samlet forbrug",
                    value: EVFormat.kwh(sum.totalKwh),
                    sub: EVFormat.money(sum.totalCost),
                    tint: EVColors.muted
                )
            }
        }
    }

    private func statBox(title: String, value: String, sub: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.headline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(sub)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .evCard(cornerRadius: 18)
    }

    private func monthlyChart(_ months: [EVMonthStat]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Månedligt forbrug (kWh)")
                .font(.headline)
            Chart(months) { m in
                BarMark(
                    x: .value("Måned", String(m.month.suffix(2))),
                    y: .value("kWh", m.kwh)
                )
                .foregroundStyle(LinearGradient(colors: [EVColors.emerald, EVColors.cyan], startPoint: .bottom, endPoint: .top))
                .cornerRadius(6)
            }
            .frame(height: 130)
        }
        .padding(16)
        .evCard(cornerRadius: 20)
    }

    private var sessionsList: some View {
        LazyVStack(spacing: 10) {
            if store.sessions.isEmpty {
                Text("Ingen ladesessioner endnu")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 32)
            } else {
                ForEach(store.sessions) { s in
                    Button { selectedSession = s } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(s.vehicleName)
                                        .font(.subheadline.weight(.semibold))
                                    Text(s.kind == "home" ? "Hjemme" : (s.locationName ?? "Ude"))
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(EVColors.cyan.opacity(0.15), in: Capsule())
                                        .foregroundStyle(EVColors.cyan)
                                }
                                if let d = s.startDate {
                                    let dur = EVFormat.duration(from: s.startDate, to: s.endDate)
                                    Text("\(EVFormat.shortDateTime(d))\(dur.isEmpty ? "" : " · \(dur)")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if let s0 = s.startSoc, let s1 = s.endSoc {
                                    Text("Batteri: \(Int(s0.rounded()))% → \(Int(s1.rounded()))%")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(EVColors.emerald)
                                }
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 3) {
                                Text(EVFormat.money(s.cost, currency: s.currency))
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                Text(EVFormat.kwh(s.kwh))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                if let avg = s.avgPricePerKwh {
                                    Text(EVFormat.price(avg, currency: s.currency))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(14)
                        .evCard(cornerRadius: 16)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var tripsList: some View {
        LazyVStack(spacing: 10) {
            if store.trips.isEmpty {
                Text("Ingen registrerede køreture endnu")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 32)
            } else {
                ForEach(store.trips) { t in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(t.vehicleName)
                                    .font(.subheadline.weight(.semibold))
                                Text(t.business ? "Erhverv" : "Privat")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background((t.business ? EVColors.amber : EVColors.muted).opacity(0.18), in: Capsule())
                                    .foregroundStyle(t.business ? EVColors.amber : EVColors.muted)
                            }
                            if let d = t.startDate {
                                Text(EVFormat.shortDateTime(d))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if let s0 = t.startSoc, let s1 = t.endSoc {
                                Text("\(Int(s0.rounded()))% → \(Int(s1.rounded()))%\(t.outsideTempC.map { " · \(Int($0.rounded()))°C" } ?? "")")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 6) {
                            Text(EVFormat.km(t.distanceKm))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                            Button(t.business ? "Sæt privat" : "Sæt erhverv") {
                                Task { await store.toggleTripBusiness(t) }
                            }
                            .font(.caption2.weight(.semibold))
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(14)
                    .evCard(cornerRadius: 16)
                }
            }
        }
    }

    private func buildCSVExport() -> String? {
        guard !store.sessions.isEmpty else { return nil }
        var lines = ["Dato;Bil;Sted;Start %;Slut %;kWh;Pris;Valuta"]
        for s in store.sessions {
            let s0 = s.startSoc.map { "\(Int($0.rounded()))" } ?? ""
            let s1 = s.endSoc.map { "\(Int($0.rounded()))" } ?? ""
            lines.append("\(s.startedAt);\(s.vehicleName);\(s.locationName ?? s.kind);\(s0);\(s1);\(String(format: "%.2f", s.kwh));\(String(format: "%.2f", s.cost));\(s.currency)")
        }
        return lines.joined(separator: "\n")
    }
}

struct SessionDetailSheet: View {
    let session: EVSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Opladning") {
                    LabeledContent("Bil", value: session.vehicleName)
                    if !session.chargerName.isEmpty { LabeledContent("Lader", value: session.chargerName) }
                    LabeledContent("Sted", value: session.locationName ?? (session.kind == "home" ? "Hjemme" : "Ude"))
                    if let s = session.startDate { LabeledContent("Start", value: EVFormat.shortDateTime(s)) }
                    if let e = session.endDate { LabeledContent("Slut", value: EVFormat.shortDateTime(e)) }
                    let dur = EVFormat.duration(from: session.startDate, to: session.endDate)
                    if !dur.isEmpty { LabeledContent("Varighed", value: dur) }
                }
                Section("Energi & Pris") {
                    if let s0 = session.startSoc, let s1 = session.endSoc {
                        LabeledContent("Batteri", value: "\(Int(s0.rounded())) % → \(Int(s1.rounded())) %")
                    }
                    LabeledContent("Energi", value: EVFormat.kwh(session.kwh))
                    LabeledContent("Pris", value: EVFormat.money(session.cost, currency: session.currency))
                    if let avg = session.avgPricePerKwh {
                        LabeledContent("Gns. pris", value: EVFormat.price(avg, currency: session.currency))
                    }
                    if session.solarSharePct > 0.5 {
                        LabeledContent("Solandel", value: "\(Int(session.solarSharePct.rounded())) %")
                    }
                }
            }
            .navigationTitle("Detaljer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Luk") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
