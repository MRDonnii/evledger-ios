import SwiftUI
import Charts

/// Hovedskærm: Live bilstatus, batteriring, bilkommandoer, kontekstbevidst ladestyring,
/// "Bilen er færdig"-rapport, Lade-assistent og interaktiv 24t/48t elpris-graf.
struct OverviewScreen: View {
    let store: EVStore

    @State private var showPlanSheet = false
    @State private var showOneTimeSheet = false
    @State private var showChargeLimitSheet = false
    @State private var showClimateTempSheet = false
    @State private var showMoreControlsSheet = false
    @State private var showGuestSheet = false
    @State private var showUnpluggedControls = false
    @State private var selectedPriceSlot: EVPriceSlot?
    @State private var armedKey: String?
    @State private var armedSeconds: Int = 0
    @State private var armedTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ZStack {
                EVBackgroundView()

                ScrollView {
                    VStack(spacing: 16) {
                        topStatusBar

                        if let err = store.lastError {
                            errorBanner(err)
                        }

                        if store.vehicles.count > 1 || !(store.state?.sortedChargers.isEmpty ?? true) {
                            vehicleAndGuestBar
                        }

                        if let guest = store.state?.guest, guest.active {
                            activeGuestCard(guest: guest)
                        }

                        if let vehicle = store.activeVehicle {
                            let charger = store.activeCharger
                            let activity = vehicle.activity(charger: charger)

                            heroVehicleCard(vehicle: vehicle, charger: charger, activity: activity)

                            if vehicle.supportsCommands {
                                quickCommandsBar(vehicle: vehicle)
                            }

                            chargingControlSection(vehicle: vehicle, charger: charger)

                            if let report = vehicle.chargeReport {
                                finishedChargeReportCard(report: report)
                            }

                            if let cheapFill = vehicle.cheapFill {
                                cheapFillCard(vehicle: vehicle, suggestion: cheapFill)
                            } else if let advice = vehicle.commuteAdvice, let text = advice.summaryText ?? advice.recommendation, !text.isEmpty {
                                commuteAdviceCard(advice: advice, text: text)
                            }

                            if let prices = store.prices, !prices.slots.isEmpty {
                                priceChartCard(prices: prices, vehicle: vehicle)
                            }
                        } else if store.isLoading {
                            ProgressView("Henter live bil- og ladedata...")
                                .padding(.vertical, 60)
                        } else {
                            emptyStateCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .refreshable {
                    await store.refreshData(full: false)
                }
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showPlanSheet) {
                if let v = store.activeVehicle {
                    PlanEditorSheet(store: store, vehicle: v)
                }
            }
            .sheet(isPresented: $showOneTimeSheet) {
                if let v = store.activeVehicle {
                    OneTimeTripSheet(store: store, vehicle: v)
                }
            }
            .sheet(isPresented: $showChargeLimitSheet) {
                if let v = store.activeVehicle {
                    ChargeLimitSheet(store: store, vehicle: v)
                }
            }
            .sheet(isPresented: $showClimateTempSheet) {
                if let v = store.activeVehicle {
                    ClimateTempSheet(store: store, vehicle: v)
                }
            }
            .sheet(isPresented: $showMoreControlsSheet) {
                if let v = store.activeVehicle {
                    MoreControlsSheet(
                        store: store,
                        vehicle: v,
                        onOpenTemp: {
                            showMoreControlsSheet = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showClimateTempSheet = true }
                        },
                        onOpenLimit: {
                            showMoreControlsSheet = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { showChargeLimitSheet = true }
                        }
                    )
                }
            }
            .sheet(isPresented: $showGuestSheet) {
                GuestChargeSheet(store: store)
            }
        }
    }

    // MARK: - Top Status Bar

    private var topStatusBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 9) {
                Image("AppGlyph")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: -1) {
                    Text("EV Ledger")
                        .font(.subheadline.weight(.bold))
                    Text("Smart Charge")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(EVColors.emerald)
                }
            }

            Spacer()

            if let priceNow = store.state?.priceNow {
                Text(EVFormat.price(priceNow, currency: store.state?.currency ?? "DKK"))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.08), in: Capsule())
            }

            HStack(spacing: 5) {
                Circle()
                    .fill(store.connection.activeKind != nil ? EVColors.emerald : EVColors.amber)
                    .frame(width: 7, height: 7)
                Text(connectionLabel)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.08), in: Capsule())
        }
    }

    private var connectionLabel: String {
        if let kind = store.connection.activeKind {
            if let ms = store.connection.latencyMs {
                return "\(kind.rawValue) \(ms) ms"
            }
            return kind.rawValue
        }
        return "Forbinder"
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(EVColors.amber)
            Text(message)
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Prøv igen") {
                Task { await store.connectAndRefresh(full: false) }
            }
            .font(.footnote.weight(.semibold))
        }
        .padding(14)
        .evCard(cornerRadius: 16, accent: EVColors.amber)
    }

    private var vehicleAndGuestBar: some View {
        let guestActive = store.state?.guest?.active == true
        return HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.vehicles) { v in
                        let selected = v.id == store.activeVehicle?.id
                        Button {
                            store.selectVehicle(v.id)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "car.side.fill")
                                    .font(.caption)
                                Text(v.name)
                                    .font(.subheadline.weight(.semibold))
                                if let soc = v.soc {
                                    Text("\(Int(soc.rounded()))%")
                                        .font(.caption.weight(.bold))
                                        .monospacedDigit()
                                        .foregroundStyle(selected ? .white.opacity(0.9) : EVColors.emerald)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .foregroundStyle(selected ? .white : .primary)
                            .background(
                                selected ? AnyShapeStyle(EVColors.emerald) : AnyShapeStyle(Color.primary.opacity(0.07)),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !(store.state?.sortedChargers.isEmpty ?? true) {
                Button {
                    if !guestActive {
                        showGuestSheet = true
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "person.2.fill")
                            .font(.caption)
                        Text(guestActive ? "Gæst aktiv" : "Gæst")
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .foregroundStyle(guestActive ? EVColors.emerald : .primary)
                    .background(
                        guestActive ? EVColors.emerald.opacity(0.18) : Color.primary.opacity(0.07),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule().strokeBorder(guestActive ? EVColors.emerald.opacity(0.6) : Color.primary.opacity(0.12), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func activeGuestCard(guest: EVGuestChargeState) -> some View {
        let isArmed = armedKey == "guest_stop"
        let currency = guest.currency ?? store.state?.currency ?? "DKK"
        let titleName: String = {
            if let g = guest.guestName, !g.isEmpty, g.lowercased() != "gæst" {
                return "Gæsteladning · \(g)"
            }
            return "Gæsteladning"
        }()

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "person.2.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(EVColors.emerald, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleName)
                        .font(.subheadline.weight(.bold))
                    Text("\(guest.chargerName ?? "Ladeboks") · \(guest.amps ?? 16) A")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    armOrRun(key: "guest_stop") {
                        Task { await store.stopGuestCharge() }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isArmed ? "checkmark.circle.fill" : "stop.fill")
                            .font(.caption)
                        Text(isArmed ? "Bekræft \(armedSeconds)s" : "Stop")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .foregroundStyle(isArmed ? EVColors.amber : EVColors.danger)
                    .background(
                        (isArmed ? EVColors.amber : EVColors.danger).opacity(0.16),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule().strokeBorder((isArmed ? EVColors.amber : EVColors.danger).opacity(0.55), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                guestMetric(label: "Effekt", value: EVFormat.kw(guest.powerKw), tint: EVColors.emerald)
                guestMetric(
                    label: "Leveret",
                    value: EVFormat.kwh(guest.kwhDelivered),
                    tint: .primary
                )
                guestMetric(label: "Beløb", value: EVFormat.money(guest.costAccrued, currency: currency), tint: EVColors.cyan)
            }

            if let maxK = guest.maxKwh, maxK > 0 {
                let pct = min(1.0, max(0.0, guest.kwhDelivered / maxK))
                ProgressView(value: pct)
                    .tint(EVColors.emerald)
            }
        }
        .padding(14)
        .evCard(cornerRadius: 20, accent: EVColors.emerald)
    }

    private func guestMetric(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Hero Bilkort

    private func heroVehicleCard(vehicle: EVVehicle, charger: EVCharger?, activity: EVVehicleActivity) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Top: Navn + status-pill + batteriring
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(vehicle.name)
                            .font(.title2.weight(.bold))
                            .lineLimit(1)
                        statusPill(activity: activity)
                    }
                    Text(vehicle.subtitleText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if let updated = EVJSON.parseDate(vehicle.lastApiSync ?? store.state?.updatedAt) {
                        Text("Sidst opdateret \(EVFormat.time(updated))")
                            .font(.caption2)
                            .foregroundStyle(.secondary.opacity(0.85))
                    }
                }
                Spacer(minLength: 4)

                EVBatteryRing(
                    soc: vehicle.displaySoc,
                    targetSoc: vehicle.displayTargetSoc,
                    rangeKm: vehicle.rangeKm,
                    isCharging: vehicle.charging || charger?.state == "charging",
                    size: 92,
                    lineWidth: 7.5
                )
            }

            // Bilbillede med subtil glød efter aktivitet
            ZStack {
                Ellipse()
                    .fill(activity.tint.opacity(0.22))
                    .frame(height: 32)
                    .blur(radius: 22)
                    .offset(y: 44)

                if let img = store.vehicleImages[vehicle.id] {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 148)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else {
                    Image(systemName: "car.side.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 82)
                        .foregroundStyle(LinearGradient(colors: [activity.tint, .secondary], startPoint: .leading, endPoint: .trailing))
                        .padding(.vertical, 20)
                }
            }
            .frame(maxWidth: .infinity)

            // Nøgletal
            VStack(spacing: 10) {
                if let odo = vehicle.telemetry?.odometerKm, odo > 0 {
                    metricRow(label: "Kilometerstand", value: EVFormat.km(odo))
                }
                if vehicle.isEffectivelyPlugged || (charger?.powerW ?? 0) > 10 {
                    let kw = max(vehicle.telemetry?.chargerPowerKw ?? 0, (charger?.powerW ?? 0) / 1000.0)
                    metricRow(label: "Ladeeffekt", value: EVFormat.kw(kw), accent: kw > 0.2 ? EVColors.emerald : nil)
                }
                if let nextStart = EVJSON.parseDate(vehicle.nextStart), !vehicle.blocks.isEmpty {
                    let endTxt = EVJSON.parseDate(vehicle.nextEnd).map { "–\(EVFormat.time($0))" } ?? ""
                    metricRow(
                        label: vehicle.isEffectivelyPlugged ? "Næste ladeblok" : "Hvis sat til nu",
                        value: "\(EVFormat.time(nextStart))\(endTxt)",
                        accent: EVColors.cyan
                    )
                }
                metricRow(label: "Klar senest", value: vehicle.readyBy)
                if let inside = vehicle.telemetry?.insideTempC, let outside = vehicle.telemetry?.outsideTempC {
                    metricRow(label: "Temperatur", value: "Kabine \(Int(inside.rounded()))° · Ude \(Int(outside.rounded()))°")
                }
                if let explain = charger?.statusExplain, !explain.isEmpty, vehicle.isEffectivelyPlugged {
                    Text(explain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 2)
                }
            }
        }
        .padding(18)
        .evCard(cornerRadius: 24, accent: vehicle.charging ? EVColors.emerald : nil)
    }

    private func statusPill(activity: EVVehicleActivity) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(activity.tint)
                .frame(width: 7, height: 7)
            Text(activity.shortLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(activity.tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(activity.tint.opacity(0.15), in: Capsule())
        .overlay(Capsule().strokeBorder(activity.tint.opacity(0.35), lineWidth: 1))
    }

    private func metricRow(label: String, value: String, accent: Color? = nil) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(accent ?? .primary)
            }
            Divider().opacity(0.35)
        }
    }

    // MARK: - Original Tesla-app kommandolinje (Lås · Klima · Ladeport · Frunk · Bagklap · Mere) med 2-trins 5s bekræftelse

    private func armOrRun(key: String, action: @escaping () -> Void) {
        if armedKey == key {
            armedTask?.cancel()
            armedKey = nil
            armedSeconds = 0
            action()
            return
        }
        armedTask?.cancel()
        armedKey = key
        armedSeconds = 5
        armedTask = Task { @MainActor in
            for sec in stride(from: 4, through: 0, by: -1) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, armedKey == key else { return }
                if sec == 0 {
                    armedKey = nil
                    armedSeconds = 0
                } else {
                    armedSeconds = sec
                }
            }
        }
    }

    private func quickCommandsBar(vehicle: EVVehicle) -> some View {
        let locked = vehicle.telemetry?.locked ?? true
        let climateOn = vehicle.telemetry?.climateOn ?? false
        let defrostOn = vehicle.telemetry?.defrostOn ?? false

        return HStack(spacing: 4) {
            commandCircle(
                key: "lock",
                symbol: locked ? "lock.fill" : "lock.open.fill",
                label: locked ? "Låst" : "Ulåst",
                active: !locked,
                tint: locked ? EVColors.emerald : EVColors.amber
            ) {
                armOrRun(key: "lock") {
                    Task {
                        if locked {
                            await store.sendVehicleCommand(
                                "unlock",
                                for: vehicle,
                                sensitiveReason: "Lås \(vehicle.name) op",
                                successLabel: "\(vehicle.name) låst op"
                            )
                        } else {
                            await store.sendVehicleCommand(
                                "lock",
                                for: vehicle,
                                successLabel: "\(vehicle.name) låst"
                            )
                        }
                    }
                }
            }

            commandCircle(
                key: "climate",
                symbol: defrostOn ? "flame.fill" : "fan.fill",
                label: climateOn ? "Klima" : "Klima",
                active: climateOn,
                tint: defrostOn ? EVColors.amber : EVColors.cyan
            ) {
                armOrRun(key: "climate") {
                    Task {
                        await store.sendVehicleCommand(
                            climateOn ? "climate_off" : "climate_on",
                            for: vehicle,
                            successLabel: climateOn ? "Klima slukket" : "Klima startet"
                        )
                    }
                }
            }

            commandCircle(
                key: "port",
                symbol: "bolt.car.fill",
                label: "Ladeport",
                active: vehicle.isEffectivelyPlugged,
                tint: EVColors.emerald
            ) {
                armOrRun(key: "port") {
                    Task {
                        await store.sendVehicleCommand(
                            "open_charge_port",
                            for: vehicle,
                            successLabel: "Ladeport åbnet"
                        )
                    }
                }
            }

            commandCircle(
                key: "frunk",
                symbol: "car.side.fill",
                label: "Frunk",
                active: false,
                tint: EVColors.amber
            ) {
                armOrRun(key: "frunk") {
                    Task {
                        await store.sendVehicleCommand(
                            "open_frunk",
                            for: vehicle,
                            sensitiveReason: "Åbn frunk på \(vehicle.name)",
                            successLabel: "Frunk åbnet"
                        )
                    }
                }
            }

            commandCircle(
                key: "trunk",
                symbol: "car.rear.fill",
                label: "Bagklap",
                active: false,
                tint: EVColors.amber
            ) {
                armOrRun(key: "trunk") {
                    Task {
                        await store.sendVehicleCommand(
                            "open_trunk",
                            for: vehicle,
                            successLabel: "Bagagerum aktiveret"
                        )
                    }
                }
            }

            commandCircle(
                key: "more",
                symbol: "ellipsis",
                label: "Mere",
                active: showMoreControlsSheet,
                tint: EVColors.cyan
            ) {
                showMoreControlsSheet = true
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .evCard(cornerRadius: 24)
        .disabled(store.isBusyCommand)
    }

    private func commandCircle(key: String, symbol: String, label: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        let isArmed = armedKey == key
        return Button(action: action) {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: isArmed ? "checkmark" : symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isArmed ? EVColors.amber : (active ? tint : .primary.opacity(0.84)))
                        .frame(width: 42, height: 42)
                        .background(
                            isArmed ? EVColors.amber.opacity(0.2) : (active ? tint.opacity(0.18) : Color.primary.opacity(0.06)),
                            in: Circle()
                        )
                        .overlay(
                            Circle().strokeBorder(
                                isArmed ? EVColors.amber : (active ? tint.opacity(0.6) : Color.clear),
                                lineWidth: isArmed ? 1.8 : 1.2
                            )
                        )

                    if isArmed && armedSeconds > 0 {
                        Text("\(armedSeconds)s")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.black)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(EVColors.amber, in: Capsule())
                            .offset(x: 4, y: -3)
                    }
                }
                Text(isArmed ? "Bekræft" : label)
                    .font(.system(size: 10, weight: isArmed ? .bold : .medium))
                    .foregroundStyle(isArmed ? EVColors.amber : (active ? tint : .secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(EVPressButtonStyle(cornerRadius: 12))
    }

    // MARK: - Kontekstbevidst ladestyring (skjuler støj når bilen ikke er tilsluttet)

    private func chargingControlSection(vehicle: EVVehicle, charger: EVCharger?) -> some View {
        let isPlugged = vehicle.isEffectivelyPlugged || (charger?.activeVehicleID == vehicle.id && charger?.isPlugged == true)
        let currentMode = EVChargeMode(rawValue: vehicle.chargeMode) ?? .smart

        return VStack(alignment: .leading, spacing: 14) {
            if !isPlugged {
                HStack(spacing: 12) {
                    Image(systemName: "powerplug")
                        .font(.title3)
                        .foregroundStyle(EVColors.muted)
                        .frame(width: 40, height: 40)
                        .background(Color.primary.opacity(0.06), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ikke tilsluttet lader")
                            .font(.subheadline.weight(.semibold))
                        Text("Aktiv tilstand når den sættes til: \(currentMode.title) · Mål \(vehicle.displayTargetSoc) % kl. \(vehicle.readyBy)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                HStack(spacing: 10) {
                    Button {
                        showPlanSheet = true
                    } label: {
                        Label("Skema & Mål", systemImage: "calendar")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        showOneTimeSheet = true
                    } label: {
                        Label("Engangstur", systemImage: "map")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.bordered)
                }

                DisclosureGroup("Skift standard-tilstand (\(currentMode.shortTitle))", isExpanded: $showUnpluggedControls) {
                    modeGrid(vehicle: vehicle, currentMode: currentMode, isPlugged: false)
                        .padding(.top, 10)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            } else {
                HStack {
                    Text("Ladestyring")
                        .font(.headline)
                    Spacer()
                    if let cost = vehicle.plannedCost, vehicle.plannedKwh > 0 {
                        Text("Est. \(EVFormat.money(cost, currency: store.state?.currency ?? "DKK")) · \(EVFormat.kwh(vehicle.plannedKwh))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(EVColors.emerald)
                    }
                }

                modeGrid(vehicle: vehicle, currentMode: currentMode, isPlugged: true)

                if !vehicle.blocks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Planlagte ladeblokke")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(vehicle.blocks) { blk in
                            HStack {
                                Image(systemName: "bolt.circle.fill")
                                    .foregroundStyle(EVColors.emerald)
                                if let s = blk.startDate, let e = blk.endDate {
                                    Text("\(EVFormat.time(s)) – \(EVFormat.time(e))")
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                }
                                Spacer()
                                Text("\(EVFormat.kwh(blk.kwh)) · \(EVFormat.money(blk.cost))")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }

                if let skip = vehicle.skipExpensiveAdvice {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(skip.text)
                            .font(.caption)
                        Button {
                            Task { await store.applySkipExpensive(for: vehicle, targetSoc: skip.skipTargetSoc) }
                        } label: {
                            Text("Nøjes med \(skip.skipTargetSoc) % i nat (spar \(EVFormat.oneDecimal(skip.savedKr)) kr)")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(EVColors.amber)
                    }
                    .padding(12)
                    .background(EVColors.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .padding(16)
        .evCard(cornerRadius: 22)
    }

    private func modeGrid(vehicle: EVVehicle, currentMode: EVChargeMode, isPlugged: Bool) -> some View {
        let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: cols, spacing: 10) {
            modeTile(
                title: "Smart",
                subtitle: currentMode == .smart ? "Aktiv nu" : "Billigst",
                symbol: "bolt.fill",
                active: currentMode == .smart,
                tint: EVColors.emerald
            ) {
                Task { await store.setChargeMode(.smart, for: vehicle) }
            }

            modeTile(
                title: "Skema",
                subtitle: vehicle.weekPlanEnabled ? "Aktiv ugeplan" : "Ugeplan",
                symbol: "calendar",
                active: currentMode == .schedule,
                tint: EVColors.cyan
            ) {
                showPlanSheet = true
            }

            modeTile(
                title: "Engangstur",
                subtitle: vehicle.oneTimeActive ? "Planlagt" : "Enkelt tur",
                symbol: "map.fill",
                active: vehicle.oneTimeActive,
                tint: EVColors.cyan
            ) {
                showOneTimeSheet = true
            }

            if isPlugged {
                modeTile(
                    title: "Lad nu",
                    subtitle: "Fuld styrke",
                    symbol: "flame.fill",
                    active: currentMode == .now,
                    tint: EVColors.amber
                ) {
                    Task { await store.setChargeMode(.now, for: vehicle) }
                }

                modeTile(
                    title: "Pause",
                    subtitle: "Sæt på hold",
                    symbol: "pause.fill",
                    active: currentMode == .pause,
                    tint: EVColors.muted
                ) {
                    Task { await store.setChargeMode(.pause, for: vehicle) }
                }

                modeTile(
                    title: "Fra",
                    subtitle: "Ingen ladning",
                    symbol: "stop.fill",
                    active: currentMode == .off,
                    tint: EVColors.danger
                ) {
                    Task { await store.setChargeMode(.off, for: vehicle) }
                }
            }
        }
    }

    private func modeTile(title: String, subtitle: String, symbol: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(active ? tint : .primary.opacity(0.8))
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(active ? tint : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 74)
            .padding(.horizontal, 6)
            .background(active ? tint.opacity(0.16) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(active ? tint.opacity(0.7) : Color.primary.opacity(0.07), lineWidth: active ? 1.4 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(EVPressButtonStyle(cornerRadius: 15))
        .disabled(store.isBusyCommand)
    }

    // MARK: - "Bilen er færdig" rapport

    private func finishedChargeReportCard(report: EVChargeReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Bilen er færdig", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(EVColors.emerald)
                Spacer()
                if let saved = report.saved, saved >= 1 {
                    Text("Sparet \(EVFormat.money(saved, currency: report.currency))")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(EVColors.emerald)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(EVColors.emerald.opacity(0.15), in: Capsule())
                }
            }

            HStack(spacing: 12) {
                if let s0 = report.socStart, let s1 = report.socEnd {
                    reportStat(title: "Batteri", value: "\(Int(s0.rounded()))% → \(Int(s1.rounded()))%")
                }
                reportStat(title: "Energi", value: EVFormat.kwh(report.kwh))
                reportStat(title: "Pris", value: EVFormat.money(report.cost, currency: report.currency))
            }

            if let avg = report.avgPrice {
                Text("Gns. \(EVFormat.price(avg, currency: report.currency))\(report.finishedAt.flatMap(EVJSON.parseDate).map { " · Færdig kl. \(EVFormat.time($0))" } ?? "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .evCard(cornerRadius: 22, accent: EVColors.emerald)
    }

    private func reportStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Lade-assistent / Billig opfyldning

    private func cheapFillCard(vehicle: EVVehicle, suggestion: EVCheapFill) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Lade-assistent", systemImage: "sparkles")
                    .font(.headline)
                    .foregroundStyle(EVColors.cyan)
                Spacer()
                Text("Spar ca. \(Int(suggestion.savingKr.rounded())) kr")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(EVColors.emerald)
            }

            Text(suggestion.text)
                .font(.subheadline)
                .foregroundStyle(.primary.opacity(0.92))

            if suggestion.answer == nil {
                HStack(spacing: 10) {
                    Button {
                        Task { await store.answerCheapFill(for: vehicle, night: suggestion.night, yes: true) }
                    } label: {
                        Label("Ja, udnyt billig nat", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(EVColors.emerald, in: RoundedRectangle(cornerRadius: 12))
                            .contentShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(EVPressButtonStyle(cornerRadius: 12))

                    Button {
                        Task { await store.answerCheapFill(for: vehicle, night: suggestion.night, yes: false) }
                    } label: {
                        Text("Nej tak")
                            .font(.subheadline.weight(.semibold))
                            .frame(minWidth: 88, minHeight: 42)
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                Text(suggestion.answer == "yes" ? "Planlagt til den billige nat." : "Du valgte standardplanen.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .evCard(cornerRadius: 22, accent: EVColors.cyan)
    }

    private func commuteAdviceCard(advice: EVCommuteAdvice, text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Lade-assistent", systemImage: "lightbulb.fill")
                    .font(.headline)
                    .foregroundStyle(EVColors.cyan)
                Spacer()
                if let days = advice.canWaitDays, days > 0 {
                    Text("Kan vente \(days) dage")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            Text(text)
                .font(.subheadline)
            if let lfp = advice.lfpTip, !lfp.isEmpty {
                Text(lfp)
                    .font(.caption)
                    .foregroundStyle(EVColors.emerald)
            }
        }
        .padding(16)
        .evCard(cornerRadius: 22, accent: EVColors.cyan)
    }

    // MARK: - 24t / 36t Elpris-graf

    private func priceChartCard(prices: EVPricesResponse, vehicle: EVVehicle) -> some View {
        let hourly = prices.hourlySlots(hours: 30)
        let values = hourly.map(\.price)
        let plannedHours: Set<Date> = Set(vehicle.blocks.flatMap { blk -> [Date] in
            guard let s = blk.startDate, let e = blk.endDate else { return [] }
            var out: [Date] = []
            var cur = Calendar.current.dateInterval(of: .hour, for: s)?.start ?? s
            while cur < e {
                out.append(cur)
                cur = Calendar.current.date(byAdding: .hour, value: 1, to: cur) ?? e
            }
            return out
        })

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Elpriser")
                        .font(.headline)
                    if let sel = selectedPriceSlot, let d = sel.startDate {
                        Text("Kl. \(EVFormat.time(d)): \(EVFormat.price(sel.price, currency: prices.currency))\(sel.estimated ? " (prognose)" : "")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(EVColors.cyan)
                    } else if let minSlot = hourly.min(by: { $0.price < $1.price }), let d = minSlot.startDate {
                        Text("Billigst kl. \(EVFormat.time(d)) · \(EVFormat.price(minSlot.price, currency: prices.currency))")
                            .font(.caption)
                            .foregroundStyle(EVColors.emerald)
                    }
                }
                Spacer()
                if !plannedHours.isEmpty {
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(EVColors.cyan).frame(width: 10, height: 10)
                        Text("Planlagt")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Chart(hourly) { slot in
                if let d = slot.startDate {
                    let isPlanned = plannedHours.contains(d)
                    BarMark(
                        x: .value("Tid", d, unit: .hour),
                        y: .value("Pris", slot.price)
                    )
                    .foregroundStyle(isPlanned ? EVColors.cyan : EVFormat.priceColor(slot.price, among: values).opacity(slot.estimated ? 0.55 : 0.9))
                    .cornerRadius(3)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 6)) { value in
                    AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)))
                        .font(.caption2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(EVFormat.oneDecimal(v))
                                .font(.caption2)
                        }
                    }
                }
            }
            .frame(height: 150)
            .chartOverlay { proxy in
                GeometryReader { geo in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    guard let plotFrame = proxy.plotFrame else { return }
                                    let x = val.location.x - geo[plotFrame].origin.x
                                    if let date: Date = proxy.value(atX: x) {
                                        selectedPriceSlot = hourly.min { abs(($0.startDate ?? .distantPast).timeIntervalSince(date)) < abs(($1.startDate ?? .distantPast).timeIntervalSince(date)) }
                                    }
                                }
                                .onEnded { _ in
                                    selectedPriceSlot = nil
                                }
                        )
                }
            }
        }
        .padding(16)
        .evCard(cornerRadius: 22)
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "car.side")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Ingen biler fundet endnu")
                .font(.headline)
            Button("Opdatér") {
                Task { await store.refreshData(full: true) }
            }
            .buttonStyle(.borderedProminent)
            .tint(EVColors.emerald)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .evCard(cornerRadius: 22)
    }
}

// MARK: - Native Sheets til Skema, Engangstur, Ladeloft & Kabinetemperatur

struct PlanEditorSheet: View {
    let store: EVStore
    let vehicle: EVVehicle
    @Environment(\.dismiss) private var dismiss

    @State private var targetSoc: Double
    @State private var readyDate: Date
    @State private var weekPlanEnabled: Bool

    init(store: EVStore, vehicle: EVVehicle) {
        self.store = store
        self.vehicle = vehicle
        _targetSoc = State(initialValue: vehicle.targetSoc)
        _weekPlanEnabled = State(initialValue: vehicle.weekPlanEnabled)

        let parts = vehicle.readyBy.split(separator: ":").compactMap { Int($0) }
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = parts.first ?? 7
        comps.minute = parts.count > 1 ? parts[1] : 0
        _readyDate = State(initialValue: Calendar.current.date(from: comps) ?? Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Standard ladeplan for \(vehicle.name)") {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Mål-batteri")
                            Spacer()
                            Text("\(Int(targetSoc.rounded())) %")
                                .font(.headline)
                                .foregroundStyle(EVColors.emerald)
                        }
                        Slider(value: $targetSoc, in: 50...100, step: 5)
                            .tint(EVColors.emerald)
                    }
                    DatePicker("Klar senest", selection: $readyDate, displayedComponents: .hourAndMinute)
                    Toggle("Brug ugeplan (Skema)", isOn: $weekPlanEnabled)
                        .tint(EVColors.emerald)
                }
            }
            .navigationTitle("Skema & Mål")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annullér") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gem") {
                        let readyStr = EVFormat.time(readyDate)
                        Task {
                            await store.updateVehiclePlan(
                                vehicle,
                                targetSoc: Int(targetSoc.rounded()),
                                readyBy: readyStr,
                                weekPlanEnabled: weekPlanEnabled
                            )
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}

struct OneTimeTripSheet: View {
    let store: EVStore
    let vehicle: EVVehicle
    @Environment(\.dismiss) private var dismiss

    @State private var departure: Date
    @State private var targetSoc: Double

    init(store: EVStore, vehicle: EVVehicle) {
        self.store = store
        self.vehicle = vehicle
        let fallback = Calendar.current.date(byAdding: .hour, value: 14, to: Date()) ?? Date()
        _departure = State(initialValue: EVJSON.parseDate(vehicle.oneTimeDeadline) ?? fallback)
        _targetSoc = State(initialValue: vehicle.oneTimeTargetSoc ?? 100)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Engangstur") {
                    DatePicker("Afgangstidspunkt", selection: $departure, in: Date()...)
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Ønsket batteri")
                            Spacer()
                            Text("\(Int(targetSoc.rounded())) %")
                                .font(.headline)
                                .foregroundStyle(EVColors.cyan)
                        }
                        Slider(value: $targetSoc, in: 50...100, step: 5)
                            .tint(EVColors.cyan)
                    }
                }
                if vehicle.oneTimeActive {
                    Section {
                        Button("Annullér aktiv engangstur", role: .destructive) {
                            Task {
                                await store.updateVehiclePlan(vehicle, targetSoc: Int(vehicle.targetSoc), readyBy: vehicle.readyBy, clearOneTime: true)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Engangstur")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Luk") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gem tur") {
                        let iso = EVJSON.isoStandard.string(from: departure)
                        Task {
                            await store.updateVehiclePlan(
                                vehicle,
                                targetSoc: Int(vehicle.targetSoc),
                                readyBy: vehicle.readyBy,
                                oneTimeDeadline: iso,
                                oneTimeTargetSoc: Int(targetSoc.rounded())
                            )
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}

struct ChargeLimitSheet: View {
    let store: EVStore
    let vehicle: EVVehicle
    @Environment(\.dismiss) private var dismiss
    @State private var limit: Double

    init(store: EVStore, vehicle: EVVehicle) {
        self.store = store
        self.vehicle = vehicle
        _limit = State(initialValue: vehicle.telemetry?.chargeLimitSoc ?? vehicle.targetSoc)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("\(Int(limit.rounded())) %")
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundStyle(EVColors.emerald)
                Slider(value: $limit, in: 50...100, step: 1)
                    .tint(EVColors.emerald)
                    .padding(.horizontal)
                Text("Sætter bilens egen ladegrænse direkte via bil-API'et.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(24)
            .navigationTitle("Bilens ladeloft")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annullér") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        let pct = Int(limit.rounded())
                        Task {
                            await store.sendVehicleCommand(
                                "set_charge_limit",
                                params: ["percent": pct],
                                for: vehicle,
                                successLabel: "Ladeloft sat til \(pct) %"
                            )
                            dismiss()
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}


struct ClimateTempSheet: View {
    let store: EVStore
    let vehicle: EVVehicle
    @Environment(\.dismiss) private var dismiss
    @State private var tempC: Double

    init(store: EVStore, vehicle: EVVehicle) {
        self.store = store
        self.vehicle = vehicle
        _tempC = State(initialValue: vehicle.telemetry?.driverTempC ?? 21.0)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("\(EVFormat.oneDecimal(tempC)) °C")
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundStyle(EVColors.cyan)
                Slider(value: $tempC, in: 16...28, step: 0.5)
                    .tint(EVColors.cyan)
                    .padding(.horizontal)
                Spacer()
            }
            .padding(24)
            .navigationTitle("Kabinetemperatur")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annullér") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sæt") {
                        Task {
                            await store.sendVehicleCommand(
                                "set_temps",
                                params: ["temp": tempC],
                                for: vehicle,
                                successLabel: "Temperatur sat til \(EVFormat.oneDecimal(tempC)) °C"
                            )
                            dismiss()
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Mere bilkontrol-sheet (med 2-trins 5s bekræftelse)

struct MoreControlsSheet: View {
    let store: EVStore
    let vehicle: EVVehicle
    let onOpenTemp: () -> Void
    let onOpenLimit: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var armedKey: String?
    @State private var armedSeconds: Int = 0
    @State private var armedTask: Task<Void, Never>?

    private func armOrRun(key: String, action: @escaping () -> Void) {
        if armedKey == key {
            armedTask?.cancel()
            armedKey = nil
            armedSeconds = 0
            action()
            return
        }
        armedTask?.cancel()
        armedKey = key
        armedSeconds = 5
        armedTask = Task { @MainActor in
            for sec in stride(from: 4, through: 0, by: -1) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, armedKey == key else { return }
                if sec == 0 {
                    armedKey = nil
                    armedSeconds = 0
                } else {
                    armedSeconds = sec
                }
            }
        }
    }

    var body: some View {
        let defrostOn = vehicle.telemetry?.defrostOn ?? false
        let sentryOn = vehicle.telemetry?.sentryMode ?? false
        let chargeLimit = Int((vehicle.telemetry?.chargeLimitSoc ?? vehicle.targetSoc).rounded())

        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    moreTile(
                        key: "defrost",
                        symbol: "windshield.front.and.heat.waves",
                        title: "Max Afrimning",
                        subtitle: defrostOn ? "Aktiv" : "Fra",
                        active: defrostOn,
                        tint: EVColors.amber
                    ) {
                        armOrRun(key: "defrost") {
                            Task {
                                await store.sendVehicleCommand(
                                    defrostOn ? "defrost_off" : "defrost_on",
                                    for: vehicle,
                                    successLabel: defrostOn ? "Afrimning slukket" : "Afrimning startet"
                                )
                            }
                        }
                    }

                    moreTile(
                        key: "sentry",
                        symbol: "shield.lefthalf.filled",
                        title: "Sentry Mode",
                        subtitle: sentryOn ? "Aktiv" : "Fra",
                        active: sentryOn,
                        tint: EVColors.danger
                    ) {
                        armOrRun(key: "sentry") {
                            Task {
                                await store.sendVehicleCommand(
                                    sentryOn ? "sentry_off" : "sentry_on",
                                    for: vehicle,
                                    successLabel: sentryOn ? "Sentry slukket" : "Sentry aktiveret"
                                )
                            }
                        }
                    }

                    moreTile(
                        key: "flash",
                        symbol: "sun.max.fill",
                        title: "Blink lys",
                        subtitle: "Find bil",
                        active: false,
                        tint: EVColors.amber
                    ) {
                        armOrRun(key: "flash") {
                            Task {
                                await store.sendVehicleCommand("flash", for: vehicle, successLabel: "Blinkede med lygter")
                            }
                        }
                    }

                    moreTile(
                        key: "honk",
                        symbol: "speaker.wave.3.fill",
                        title: "Dyt horn",
                        subtitle: "Lydsignal",
                        active: false,
                        tint: EVColors.amber
                    ) {
                        armOrRun(key: "honk") {
                            Task {
                                await store.sendVehicleCommand("honk", for: vehicle, successLabel: "Dyttede")
                            }
                        }
                    }

                    moreTile(
                        key: "vent",
                        symbol: "wind",
                        title: "Luft vinduer",
                        subtitle: "Åbn på klem",
                        active: false,
                        tint: EVColors.cyan
                    ) {
                        armOrRun(key: "vent") {
                            Task {
                                await store.sendVehicleCommand("vent_windows", for: vehicle, successLabel: "Vinduer sat på klem")
                            }
                        }
                    }

                    moreTile(
                        key: "close_win",
                        symbol: "rectangle.portrait.and.arrow.right",
                        title: "Luk vinduer",
                        subtitle: "Luk alle ruder",
                        active: false,
                        tint: EVColors.emerald
                    ) {
                        armOrRun(key: "close_win") {
                            Task {
                                await store.sendVehicleCommand("close_windows", for: vehicle, successLabel: "Vinduer lukkes")
                            }
                        }
                    }

                    moreTile(
                        key: "temp",
                        symbol: "thermometer.medium",
                        title: "Temperatur",
                        subtitle: "\(Int((vehicle.telemetry?.driverTempC ?? 21).rounded())) °C",
                        active: false,
                        tint: EVColors.cyan,
                        action: onOpenTemp
                    )

                    moreTile(
                        key: "limit",
                        symbol: "gauge.with.needle",
                        title: "Ladeloft",
                        subtitle: "\(chargeLimit) %",
                        active: chargeLimit >= 95,
                        tint: EVColors.emerald,
                        action: onOpenLimit
                    )

                    moreTile(
                        key: "sync",
                        symbol: "arrow.clockwise",
                        title: "Væk & opdatér",
                        subtitle: "Frisk status",
                        active: false,
                        tint: EVColors.emerald
                    ) {
                        armOrRun(key: "sync") {
                            Task {
                                await store.syncVehicle(vehicle, wake: true)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Mere · \(vehicle.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Luk") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func moreTile(
        key: String,
        symbol: String,
        title: String,
        subtitle: String,
        active: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        let isArmed = armedKey == key
        return Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: isArmed ? "checkmark.circle.fill" : symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(isArmed ? EVColors.amber : (active ? tint : .primary))
                    Spacer()
                    if isArmed && armedSeconds > 0 {
                        Text("\(armedSeconds)s")
                            .font(.caption2.weight(.heavy))
                            .monospacedDigit()
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(EVColors.amber, in: Capsule())
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(isArmed ? "Bekræft \(title.lowercased())" : title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isArmed ? EVColors.amber : .primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isArmed ? EVColors.amber.opacity(0.16) : (active ? tint.opacity(0.14) : Color.primary.opacity(0.06)),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isArmed ? EVColors.amber : (active ? tint.opacity(0.55) : Color.primary.opacity(0.1)), lineWidth: isArmed ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Gæsteladning Sheet

struct GuestChargeSheet: View {
    let store: EVStore
    @Environment(\.dismiss) private var dismiss

    @State private var guestName: String = "Gæst"
    @State private var selectedChargerID: String = ""
    @State private var amps: Double = 16
    @State private var maxKwh: Double? = nil
    @State private var useFixedPrice: Bool = false
    @State private var fixedPriceText: String = "2.50"
    @State private var autoStopOnUnplug: Bool = true
    @State private var submitting: Bool = false

    private let quickNames = ["Gæst", "Familie", "Besøg", "Håndværker"]
    private let quickLimits: [(String, Double?)] = [
        ("Ubegrænset", nil),
        ("10 kWh", 10),
        ("20 kWh", 20),
        ("30 kWh", 30),
        ("50 kWh", 50),
    ]

    var body: some View {
        let chargers = store.state?.sortedChargers ?? []
        let activeCh = chargers.first(where: { $0.id == selectedChargerID }) ?? chargers.first
        let minA = max(6.0, activeCh?.minCurrent ?? 6.0)
        let maxA = max(minA, activeCh?.maxCurrent ?? 16.0)

        NavigationStack {
            Form {
                Section("Hvem lader?") {
                    TextField("Gæstens navn", text: $guestName)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickNames, id: \.self) { name in
                                Button(name) { guestName = name }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        guestName == name ? EVColors.cyan.opacity(0.2) : Color.primary.opacity(0.07),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(guestName == name ? EVColors.cyan : .secondary)
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if chargers.count > 1 {
                    Section("Ladeboks") {
                        Picker("Ladeboks", selection: $selectedChargerID) {
                            ForEach(chargers) { ch in
                                Text(ch.name).tag(ch.id)
                            }
                        }
                    }
                }

                Section("Ladestrøm & loft") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Strømstyrke")
                            Spacer()
                            Text("\(Int(amps.rounded())) A")
                                .font(.headline)
                                .monospacedDigit()
                                .foregroundStyle(EVColors.emerald)
                        }
                        Slider(value: $amps, in: minA...maxA, step: 1)
                            .tint(EVColors.emerald)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickLimits, id: \.0) { item in
                                let selected = maxKwh == item.1
                                Button(item.0) { maxKwh = item.1 }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        selected ? EVColors.emerald.opacity(0.2) : Color.primary.opacity(0.07),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(selected ? EVColors.emerald : .secondary)
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section("Afregningspris") {
                    Toggle("Fast kr/kWh-pris", isOn: $useFixedPrice)
                    if useFixedPrice {
                        HStack {
                            Text("Pris pr. kWh")
                            Spacer()
                            TextField("2.50", text: $fixedPriceText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                            Text(store.state?.currency ?? "DKK")
                                .foregroundStyle(.secondary)
                        }
                    } else if let now = store.state?.priceNow {
                        HStack {
                            Text("Følger aktuel elpris")
                            Spacer()
                            Text(EVFormat.price(now, currency: store.state?.currency ?? "DKK"))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Stop automatisk når kablet tages ud", isOn: $autoStopOnUnplug)
                }
            }
            .navigationTitle("Start gæsteladning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annullér") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(submitting ? "Starter…" : "Start nu") {
                        submitting = true
                        let priceVal: Double? = useFixedPrice ? Double(fixedPriceText.replacingOccurrences(of: ",", with: ".")) : nil
                        Task {
                            await store.startGuestCharge(
                                chargerID: selectedChargerID.isEmpty ? activeCh?.id : selectedChargerID,
                                guestName: guestName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Gæst" : guestName,
                                amps: Int(amps.rounded()),
                                maxKwh: maxKwh,
                                priceOverride: priceVal,
                                autoStopOnUnplug: autoStopOnUnplug
                            )
                            submitting = false
                            dismiss()
                        }
                    }
                    .disabled(submitting || chargers.isEmpty)
                }
            }
            .onAppear {
                if selectedChargerID.isEmpty, let first = chargers.first {
                    selectedChargerID = first.id
                    amps = max(6.0, first.maxCurrent ?? 16.0)
                }
            }
        }
    }
}
