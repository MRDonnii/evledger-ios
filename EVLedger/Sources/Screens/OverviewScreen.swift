import SwiftUI
import Charts

/// Hovedskærm i originalt mørkt Tesla-app design:
/// Bilnavn + horisontalt batteri (% / km), fuldskærms koksgrå Model 3 med live ladestander & grønt kabel når tilsluttet,
/// kantløs Tesla-ikonrække med 5s 2-trins bekræftelse, Tesla-menurækker, Smart Ladestyring, Gæstemode og Elpris-graf.
struct OverviewScreen: View {
    let store: EVStore

    @State private var showPlanSheet = false
    @State private var showOneTimeSheet = false
    @State private var showChargeLimitSheet = false
    @State private var showClimateTempSheet = false
    @State private var showMoreControlsSheet = false
    @State private var showReleaseNotesSheet = false
    @State private var showSecuritySheet = false
    @State private var showServiceSheet = false
    @State private var showGuestSheet = false
    @State private var showUnpluggedControls = false
    @State private var showBatteryInKm = false
    @State private var inlineLimitDraft: Double?
    @State private var inlineAmpsDraft: Int?
    @State private var selectedPriceSlot: EVPriceSlot?
    @State private var armedKey: String?
    @State private var armedLabel: String?
    @State private var armedSeconds: Int = 0
    @State private var armedTask: Task<Void, Never>?
    @State private var optFrunkOpen: Bool?
    @State private var optTrunkOpen: Bool?
    @State private var optClimateOn: Bool?
    @State private var optTask: Task<Void, Never>?

    private let showroomTop = Color(red: 0.075, green: 0.078, blue: 0.090)   // #131417
    private let showroomBase = Color(red: 0.067, green: 0.071, blue: 0.082)  // #111215
    private let cardSurface = Color(red: 0.125, green: 0.129, blue: 0.149)   // #202126

    var body: some View {
        NavigationStack {
            ZStack {
                showroomBase.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        if let vehicle = store.activeVehicle {
                            let charger = store.activeCharger
                            let activity = vehicle.activity(charger: charger)
                            let guestOnChg = store.state?.guest?.active == true && store.state?.guest?.chargerID == charger?.id
                            let isPluggedNow = vehicle.isEffectivelyPlugged || (!guestOnChg && charger?.activeVehicleID == vehicle.id && charger?.isPlugged == true)

                            // Top: Ægte mørkt Tesla-app showroom med live ladestander når bilen er sat til
                            teslaShowroomTop(vehicle: vehicle, charger: charger, activity: activity)

                            VStack(spacing: 14) {
                                if let err = store.lastError {
                                    errorBanner(err)
                                }

                                if let guest = store.state?.guest, guest.active {
                                    activeGuestCard(guest: guest)
                                }

                                // Originalt Tesla Opladnings-kort direkte under ikonrækken når bilen er sat til lader (1:1 som IMG_3337)
                                if isPluggedNow {
                                    teslaInlineChargingCard(vehicle: vehicle, charger: charger)
                                }

                                // Versionsnoter / Softwareversion-kort (1:1 som i Tesla-appen)
                                if let ver = vehicle.telemetry?.details?.carVersion, !ver.isEmpty {
                                    softwareVersionCard(version: ver)
                                }

                                // Originale Tesla-menurækker (Betjening, Klima, Placering, Opladning, Indstil tidsplaner)
                                teslaMenuSection(vehicle: vehicle, charger: charger)

                                // EV Ledger Smart Ladestyring & ladeblokke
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
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 10)
                            .padding(.bottom, 30)
                        } else if store.isLoading {
                            VStack(spacing: 14) {
                                ProgressView()
                                    .tint(.white)
                                Text("Henter bil- og ladedata…")
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                            .padding(.vertical, 100)
                        } else {
                            emptyStateCard
                                .padding(16)
                        }
                    }
                }
                .refreshable {
                    await store.refreshData(full: false)
                }
            }
            .preferredColorScheme(.dark)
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
            .fullScreenCover(isPresented: $showMoreControlsSheet) {
                if let v = store.activeVehicle {
                    MoreControlsSheet(store: store, vehicle: v)
                }
            }
            .sheet(isPresented: $showGuestSheet) {
                GuestChargeSheet(store: store)
            }
            .sheet(isPresented: $showSecuritySheet) {
                if let v = store.activeVehicle {
                    TeslaSecuritySheet(store: store, vehicle: v)
                }
            }
            .sheet(isPresented: $showServiceSheet) {
                if let v = store.activeVehicle {
                    TeslaServiceSheet(store: store, vehicle: v)
                }
            }
            .sheet(isPresented: $showReleaseNotesSheet) {
                if let v = store.activeVehicle {
                    TeslaReleaseNotesSheet(store: store, vehicle: v)
                }
            }
        }
    }

    // MARK: - Originalt Tesla-app Showroom Top-område

    private func teslaShowroomTop(vehicle: EVVehicle, charger: EVCharger?, activity: EVVehicleActivity) -> some View {
        let guestOnCharger = store.state?.guest?.active == true && store.state?.guest?.chargerID == charger?.id
        let isPlugged = vehicle.isEffectivelyPlugged || (!guestOnCharger && charger?.activeVehicleID == vehicle.id && charger?.isPlugged == true)
        let liveKw = guestOnCharger
            ? (vehicle.telemetry?.chargerPowerKw ?? 0)
            : max(vehicle.telemetry?.chargerPowerKw ?? 0, (charger?.powerW ?? 0) / 1000.0)
        let isCharging = vehicle.charging || (!guestOnCharger && charger?.state == "charging") || liveKw > 0.35
        let openItems = vehicle.telemetry?.details?.openLabels ?? []

        return VStack(spacing: 0) {
            // Top Header: Bilnavn + chevron, horisontalt batteri + %, rolig statuslinje, samt pris & Gæst øverst til højre
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    if store.vehicles.count > 1 {
                        Menu {
                            ForEach(store.vehicles) { item in
                                Button {
                                    store.selectVehicle(item.id)
                                } label: {
                                    HStack {
                                        Text(item.name)
                                        if let s = item.soc {
                                            Text("\(Int(s.rounded()))%")
                                        }
                                        if item.id == vehicle.id {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            vehicleTitleLabel(name: vehicle.name)
                        }
                        .buttonStyle(.plain)
                    } else {
                        vehicleTitleLabel(name: vehicle.name)
                    }

                    // Horisontalt Tesla-batteri + % / km (tryk skifter mellem % og km ligesom i Tesla-appen)
                    HStack(spacing: 9) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                showBatteryInKm.toggle()
                            }
                        } label: {
                            HStack(spacing: 8) {
                                TeslaBatteryGlyph(
                                    soc: vehicle.displaySoc,
                                    isCharging: isCharging
                                )
                                Text(batteryValueText(vehicle: vehicle))
                                    .font(.system(size: 15, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(isCharging ? EVColors.emerald : Color.white.opacity(0.62))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if vehicle.displayTargetSoc < 100 {
                            Button {
                                showChargeLimitSheet = true
                            } label: {
                                Text("· Mål \(vehicle.displayTargetSoc)%")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.white.opacity(0.42))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Rolig Tesla-statuslinje
                    Text(teslaStatusSubtitle(vehicle: vehicle, charger: charger, isPlugged: isPlugged, isCharging: isCharging, liveKw: liveKw, activity: activity))
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(isCharging ? EVColors.emerald.opacity(0.92) : Color.white.opacity(0.54))
                        .lineLimit(1)

                    // Live badges ved aktivt klima, Sentry eller åbne døre/klapper
                    if !openItems.isEmpty || vehicle.telemetry?.climateOn == true || vehicle.telemetry?.sentryMode == true {
                        HStack(spacing: 6) {
                            if !openItems.isEmpty {
                                statusMicroChip(
                                    icon: "exclamationmark.triangle.fill",
                                    text: "\(openItems.joined(separator: " · ")) åben",
                                    tint: EVColors.amber
                                )
                            }
                            if vehicle.telemetry?.climateOn == true {
                                let inside = vehicle.telemetry?.insideTempC.map { "\(Int($0.rounded()))°" } ?? ""
                                let target = vehicle.telemetry?.driverTempC.map { "\(Int($0.rounded()))°" } ?? ""
                                statusMicroChip(
                                    icon: vehicle.telemetry?.defrostOn == true ? "flame.fill" : "fan.fill",
                                    text: inside.isEmpty ? "Klima tændt" : "Klima \(inside) → \(target)",
                                    tint: vehicle.telemetry?.defrostOn == true ? EVColors.amber : EVColors.cyan
                                )
                            }
                            if vehicle.telemetry?.sentryMode == true {
                                statusMicroChip(icon: "record.circle", text: "Sentry", tint: EVColors.danger)
                            }
                        }
                        .padding(.top, 2)
                    }
                }

                Spacer(minLength: 6)

                // Øverste højre hjørne: kompakt elpris + Gæst-knap
                VStack(alignment: .trailing, spacing: 7) {
                    HStack(spacing: 7) {
                        if let priceNow = store.state?.priceNow {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(store.connection.activeKind != nil ? EVColors.emerald : EVColors.amber)
                                    .frame(width: 6, height: 6)
                                Text(EVFormat.shortPrice(priceNow))
                                    .font(.system(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.white.opacity(0.82))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.07), in: Capsule())
                        }

                        if !(store.state?.sortedChargers.isEmpty ?? true) {
                            let guestActive = store.state?.guest?.active == true
                            Button {
                                if !guestActive { showGuestSheet = true }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "person.2.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text("Gæst")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .foregroundStyle(guestActive ? EVColors.emerald : Color.white.opacity(0.85))
                                .background(
                                    guestActive ? EVColors.emerald.opacity(0.2) : Color.white.opacity(0.08),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule().strokeBorder(
                                        guestActive ? EVColors.emerald.opacity(0.55) : Color.white.opacity(0.1),
                                        lineWidth: 1
                                    )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            // Fuldskærms koksgrå Model 3 på mørkt showroom-gulv — skifter LIVE til 3D-ladestander + grønt kabel når bilen er sat til!
            ZStack {
                EllipticalGradient(
                    colors: [
                        Color(red: 0.16, green: 0.175, blue: 0.205).opacity(0.75),
                        showroomBase.opacity(0.0)
                    ],
                    center: UnitPoint(x: 0.50, y: 0.56),
                    startRadiusFraction: 0.02,
                    endRadiusFraction: 0.54
                )
                .frame(height: 238)

                if vehicle.isTeslaVehicle {
                    let heroAsset = activeTeslaHeroAsset(vehicle: vehicle, isPlugged: isPlugged)
                    let effClimate = optClimateOn ?? (vehicle.telemetry?.climateOn == true)
                    let effDefrost = vehicle.telemetry?.defrostOn == true || vehicle.telemetry?.details?.frontDefrost == true || vehicle.telemetry?.details?.rearDefrost == true
                    let insideC = vehicle.telemetry?.insideTempC ?? 14.0
                    let targetC = vehicle.telemetry?.driverTempC ?? 21.0
                    let isCooling = effClimate && !effDefrost && targetC < insideC - 0.6

                    ZStack {
                        Image(heroAsset)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .mask(
                                LinearGradient(
                                    stops: [
                                        .init(color: .clear, location: 0.0),
                                        .init(color: .black, location: 0.07),
                                        .init(color: .black, location: 0.91),
                                        .init(color: .clear, location: 1.0),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .animation(.easeInOut(duration: 0.32), value: heroAsset)

                        // Live animationer direkte på bilen: varme-/køle-luftstrømme i kabinen, orange afrimningsrude, lade-puls & Sentry
                        if effClimate || effDefrost || isCharging || vehicle.telemetry?.sentryMode == true {
                            TeslaLiveClimateOverlay(
                                climateOn: effClimate,
                                defrostOn: effDefrost,
                                isCooling: isCooling,
                                isCharging: isCharging,
                                sentryOn: vehicle.telemetry?.sentryMode == true
                            )
                            .allowsHitTesting(false)
                        }
                    }
                } else if let img = store.vehicleImages[vehicle.id] {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 185)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 14)
                } else {
                    Image(systemName: "car.side.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 86)
                        .foregroundStyle(Color.white.opacity(0.5))
                        .padding(.vertical, 48)
                }
            }
            .padding(.top, 2)

            // Bekræftelses-banner hvis brugeren har trykket 1. gang på en bilkommando (5s nedtælling)
            if armedKey != nil, armedKey != "guest_stop", let lbl = armedLabel, armedSeconds > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "hand.tap.fill")
                        .font(.caption.weight(.bold))
                    Text("Tryk igen for at bekræfte: \(lbl)")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text("\(armedSeconds)s")
                        .font(.caption.weight(.heavy))
                        .monospacedDigit()
                        .foregroundStyle(.black)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(EVColors.amber, in: Capsule())
                }
                .foregroundStyle(EVColors.amber)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(EVColors.amber.opacity(0.14), in: Capsule())
                .overlay(Capsule().strokeBorder(EVColors.amber.opacity(0.45), lineWidth: 1))
                .padding(.horizontal, 20)
                .padding(.bottom, 6)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Kantløs, svævende Tesla-ikonrække direkte under bilen (Lås · Klima · Ladeport · Frunk · Bagklap · Mere)
            if vehicle.supportsCommands {
                teslaFloatingIconRow(vehicle: vehicle, isPlugged: isPlugged, isCharging: isCharging)
                    .padding(.horizontal, 12)
                    .padding(.top, 2)
                    .padding(.bottom, 12)
            }
        }
        .background(
            LinearGradient(
                colors: [showroomTop, showroomBase],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func setOptimisticPose(frunk: Bool? = nil, trunk: Bool? = nil, climate: Bool? = nil) {
        optTask?.cancel()
        withAnimation(.easeInOut(duration: 0.28)) {
            if let frunk { optFrunkOpen = frunk }
            if let trunk { optTrunkOpen = trunk }
            if let climate { optClimateOn = climate }
        }
        optTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(12))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.28)) {
                optFrunkOpen = nil
                optTrunkOpen = nil
                optClimateOn = nil
            }
        }
    }

    /// Vælger det nøjagtige 3D-render af den koksgrå Model 3 ud fra åbne døre, frunk, bagklap og om laderen sidder i.
    private func activeTeslaHeroAsset(vehicle: EVVehicle, isPlugged: Bool) -> String {
        let det = vehicle.telemetry?.details
        let anyDoor = det?.doorFL == true || det?.doorFR == true || det?.doorRL == true || det?.doorRR == true
        let frunk = optFrunkOpen ?? (det?.frunkOpen == true)
        let trunk = optTrunkOpen ?? (det?.trunkOpen == true)
        let openGroups = (anyDoor ? 1 : 0) + (frunk ? 1 : 0) + (trunk ? 1 : 0)

        if openGroups >= 2 {
            return "tesla_hero_all_open"
        }
        if trunk {
            return isPlugged ? "tesla_hero_trunk_plugged" : "tesla_hero_trunk"
        }
        if frunk {
            return isPlugged ? "tesla_hero_frunk_plugged" : "tesla_hero_frunk"
        }
        if anyDoor {
            return isPlugged ? "tesla_hero_doors_plugged" : "tesla_hero_doors"
        }
        return isPlugged ? "tesla_hero_plugged" : "tesla_hero_unplugged"
    }

    private func vehicleTitleLabel(name: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(name)
                .font(.system(size: 28, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(.white)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.45))
        }
    }

    private func batteryValueText(vehicle: EVVehicle) -> String {
        if showBatteryInKm, let km = vehicle.rangeKm, km > 0 {
            return "\(Int(km.rounded())) km"
        }
        return "\(vehicle.displaySoc)%"
    }

    private func teslaStatusSubtitle(
        vehicle: EVVehicle,
        charger: EVCharger?,
        isPlugged: Bool,
        isCharging: Bool,
        liveKw: Double,
        activity: EVVehicleActivity
    ) -> String {
        var parts: [String] = []
        if isCharging {
            parts.append(liveKw >= 0.2 ? "Lader · \(EVFormat.kw(liveKw))" : "Lader nu")
            if let endStr = charger?.estimatedFinishAt, let end = EVJSON.parseDate(endStr) {
                parts.append("Klar kl. \(EVFormat.time(end))")
            }
        } else if isPlugged {
            if vehicle.displaySoc >= max(1, vehicle.displayTargetSoc - 1) || charger?.status == "target_reached" {
                parts.append("Tilsluttet · Færdigladet")
            } else if let next = EVJSON.parseDate(vehicle.nextStart), !vehicle.blocks.isEmpty {
                parts.append("Tilsluttet · Starter kl. \(EVFormat.time(next))")
            } else {
                parts.append("Tilsluttet lader")
            }
        } else {
            switch activity {
            case .driving(let kmh):
                if let kmh, kmh >= 2 {
                    parts.append("Kører · \(Int(kmh.rounded())) km/t")
                } else {
                    parts.append("Ude at køre")
                }
            case .parkedAway(let loc):
                parts.append(loc?.isEmpty == false ? "Parkeret · \(loc!)" : "Parkeret ude")
            default:
                if vehicle.telemetry?.awake == false {
                    parts.append("I dvale")
                } else {
                    parts.append("Parkeret")
                }
            }
        }

        if vehicle.telemetry?.awake == false && !parts.contains("I dvale") && !isCharging {
            parts.append("I dvale")
        } else if let updated = EVJSON.parseDate(vehicle.lastApiSync ?? store.state?.updatedAt), parts.count == 1 {
            parts.append("kl. \(EVFormat.time(updated))")
        }
        return parts.joined(separator: " · ")
    }

    private func statusMicroChip(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(tint.opacity(0.16), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.38), lineWidth: 0.8))
    }

    // MARK: - Kantløs Tesla-app ikonrække (med 2-trins 5s bekræftelse)

    private func armOrRun(key: String, label: String, action: @escaping () -> Void) {
        if armedKey == key {
            armedTask?.cancel()
            withAnimation(.easeInOut(duration: 0.18)) {
                armedKey = nil
                armedLabel = nil
                armedSeconds = 0
            }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            action()
            return
        }
        armedTask?.cancel()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeInOut(duration: 0.18)) {
            armedKey = key
            armedLabel = label
            armedSeconds = 5
        }
        armedTask = Task { @MainActor in
            for sec in stride(from: 4, through: 0, by: -1) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, armedKey == key else { return }
                if sec == 0 {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        armedKey = nil
                        armedLabel = nil
                        armedSeconds = 0
                    }
                } else {
                    armedSeconds = sec
                }
            }
        }
    }

    private func teslaFloatingIconRow(vehicle: EVVehicle, isPlugged: Bool, isCharging: Bool) -> some View {
        let locked = vehicle.telemetry?.locked ?? true
        let climateOn = optClimateOn ?? (vehicle.telemetry?.climateOn ?? false)
        let defrostOn = vehicle.telemetry?.defrostOn ?? false
        let frunkOpen = optFrunkOpen ?? (vehicle.telemetry?.details?.frunkOpen == true)
        let trunkOpen = optTrunkOpen ?? (vehicle.telemetry?.details?.trunkOpen == true)
        let portOpen = vehicle.telemetry?.chargePortOpen == true || vehicle.telemetry?.details?.chargePortOpen == true || isPlugged

        return HStack(spacing: 0) {
            // 1. Lås / Lås op
            teslaIconButton(
                key: "lock",
                active: !locked,
                activeColor: EVColors.amber,
                accessibility: locked ? "Lås bilen op" : "Lås bilen"
            ) {
                Image(systemName: locked ? "lock.fill" : "lock.open.fill")
                    .font(.system(size: 20, weight: .medium))
            } action: {
                armOrRun(key: "lock", label: locked ? "Lås bilen op" : "Lås bilen") {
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

            // 2. Klima
            teslaIconButton(
                key: "climate",
                active: climateOn,
                activeColor: defrostOn ? EVColors.amber : EVColors.cyan,
                accessibility: climateOn ? "Sluk klima" : "Start klima"
            ) {
                Image(systemName: defrostOn ? "flame.fill" : "fan.fill")
                    .font(.system(size: 20, weight: .medium))
            } action: {
                armOrRun(key: "climate", label: climateOn ? "Sluk klima" : "Start klima") {
                    let nextClimate = !climateOn
                    setOptimisticPose(climate: nextClimate)
                    Task {
                        await store.sendVehicleCommand(
                            nextClimate ? "climate_on" : "climate_off",
                            for: vehicle,
                            successLabel: nextClimate ? "Klima startet" : "Klima slukket"
                        )
                    }
                }
            }

            // 3. Ladeport (Lyn-ikon som i Tesla-appen — grøn når sat i lader)
            teslaIconButton(
                key: "port",
                active: portOpen || isCharging,
                activeColor: EVColors.emerald,
                accessibility: "Ladeport"
            ) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 20, weight: .medium))
            } action: {
                armOrRun(key: "port", label: portOpen && !isPlugged ? "Luk ladeport" : "Åbn/frigør ladeport") {
                    Task {
                        await store.sendVehicleCommand(
                            portOpen && !isPlugged ? "close_charge_port" : "open_charge_port",
                            for: vehicle,
                            successLabel: portOpen && !isPlugged ? "Ladeport lukket" : "Ladeport åbnet"
                        )
                    }
                }
            }

            // 4. Frunk (Originalt Tesla Frunk-omrids med åben hjelm)
            teslaIconButton(
                key: "frunk",
                active: frunkOpen,
                activeColor: EVColors.amber,
                accessibility: "Åbn frunk"
            ) {
                TeslaFrunkGlyph()
                    .stroke(style: StrokeStyle(lineWidth: 1.85, lineCap: .round, lineJoin: .round))
                    .frame(width: 25, height: 22)
            } action: {
                armOrRun(key: "frunk", label: "Åbn frunk") {
                    setOptimisticPose(frunk: true)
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

            // 5. Bagklap (Originalt Tesla Bagklap-omrids med åben klap)
            teslaIconButton(
                key: "trunk",
                active: trunkOpen,
                activeColor: EVColors.amber,
                accessibility: "Bagklap"
            ) {
                TeslaTrunkGlyph()
                    .stroke(style: StrokeStyle(lineWidth: 1.85, lineCap: .round, lineJoin: .round))
                    .frame(width: 25, height: 22)
            } action: {
                armOrRun(key: "trunk", label: trunkOpen ? "Luk bagklap" : "Åbn bagklap") {
                    setOptimisticPose(trunk: !trunkOpen)
                    Task {
                        await store.sendVehicleCommand(
                            "open_trunk",
                            for: vehicle,
                            successLabel: "Bagklap aktiveret"
                        )
                    }
                }
            }

            // 6. Mere (åbner alle øvrige Tesla-kontroller)
            teslaIconButton(
                key: "more",
                active: showMoreControlsSheet,
                activeColor: .white,
                accessibility: "Flere bilkontroller"
            ) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .semibold))
            } action: {
                showMoreControlsSheet = true
            }
        }
        .disabled(store.isBusyCommand)
    }

    private func teslaIconButton<Glyph: View>(
        key: String,
        active: Bool,
        activeColor: Color,
        accessibility: String,
        @ViewBuilder glyph: () -> Glyph,
        action: @escaping () -> Void
    ) -> some View {
        let isArmed = armedKey == key
        let fg: Color = isArmed
            ? EVColors.amber
            : (active ? activeColor : Color(white: 0.58))

        return Button(action: action) {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    if isArmed {
                        Circle()
                            .fill(EVColors.amber.opacity(0.18))
                            .frame(width: 46, height: 46)
                        Circle()
                            .strokeBorder(EVColors.amber, lineWidth: 1.8)
                            .frame(width: 46, height: 46)
                        Image(systemName: "checkmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(EVColors.amber)
                    } else {
                        if active {
                            Circle()
                                .fill(activeColor.opacity(0.14))
                                .frame(width: 46, height: 46)
                        }
                        glyph()
                            .foregroundStyle(fg)
                    }
                }
                .frame(width: 50, height: 48)

                if isArmed && armedSeconds > 0 {
                    Text("\(armedSeconds)s")
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.black)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(EVColors.amber, in: Capsule())
                        .offset(x: 3, y: -2)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(EVPressButtonStyle(cornerRadius: 14))
        .accessibilityLabel(accessibility)
    }

    // MARK: - Originalt Inline Tesla Opladnings-kort (IMG_3337) + Versionsnoter & Menurækker (IMG_3338)

    private func teslaInlineChargingCard(vehicle: EVVehicle, charger: EVCharger?) -> some View {
        let serverLimit = Double(Int((vehicle.telemetry?.chargeLimitSoc ?? vehicle.targetSoc).rounded()))
        let limitBinding = Binding<Double>(
            get: { inlineLimitDraft ?? serverLimit },
            set: { inlineLimitDraft = $0 }
        )
        let currentLimitInt = Int((inlineLimitDraft ?? serverLimit).rounded())
        let maxAmps = max(6, vehicle.telemetry?.details?.chargingAmpsMax ?? Int((charger?.maxCurrent ?? 16).rounded()))
        let currentAmps = inlineAmpsDraft ?? vehicle.telemetry?.details?.chargingAmps ?? maxAmps
        let liveKw = max(vehicle.telemetry?.chargerPowerKw ?? 0, (charger?.powerW ?? 0) / 1000.0)
        let isCharging = vehicle.charging || charger?.state == "charging" || liveKw > 0.35

        let statusText: String = {
            if isCharging {
                return liveKw >= 0.2 ? "Lader · \(EVFormat.kw(liveKw))" : "Lader nu"
            }
            if vehicle.displaySoc >= max(1, currentLimitInt - 1) || charger?.status == "target_reached" {
                return "Opladning fuldført"
            }
            if let next = EVJSON.parseDate(vehicle.nextStart), !vehicle.blocks.isEmpty {
                return "Starter kl. \(EVFormat.time(next))"
            }
            return "Tilsluttet"
        }()

        let addedKwhVal = vehicle.telemetry?.details?.chargeEnergyAdded ?? vehicle.chargeReport?.kwh ?? 0
        let unlockArmed = armedKey == "inline_unlock_port"
        let prepArmed = armedKey == "inline_precondition"

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text("Opladningsgrænse: \(currentLimitInt)%")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                        Text("·")
                            .foregroundStyle(Color(white: 0.5))
                        Text(statusText)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(isCharging ? EVColors.emerald : Color(white: 0.58))
                            .lineLimit(1)
                    }

                    if addedKwhVal >= 0.1 {
                        Text("\(Int(addedKwhVal.rounded())) kWh tilføjet under sidste opladning")
                            .font(.system(size: 13.5, weight: .regular))
                            .foregroundStyle(Color(white: 0.55))
                    }
                }

                // Direkte grøn Tesla ladegrænse-slider (50–100 %)
                Slider(value: limitBinding, in: 50...100, step: 1) { editing in
                    if !editing, let draft = inlineLimitDraft {
                        let pct = Int(draft.rounded())
                        Task {
                            await store.sendVehicleCommand(
                                "set_charge_limit",
                                params: ["percent": pct],
                                for: vehicle,
                                successLabel: "Opladningsgrænse sat til \(pct)%"
                            )
                            inlineLimitDraft = nil
                        }
                    }
                }
                .tint(Color(red: 0.13, green: 0.78, blue: 0.36))

                // <  16 A  > Tesla Ampere-vælger
                HStack {
                    Button {
                        let next = max(5, currentAmps - 1)
                        inlineAmpsDraft = next
                        Task {
                            await store.sendVehicleCommand(
                                "set_charging_amps",
                                params: ["amps": next],
                                for: vehicle,
                                successLabel: "Ladestrøm sat til \(next) A"
                            )
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(currentAmps > 5 ? Color(white: 0.68) : Color(white: 0.28))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(currentAmps <= 5 || store.isBusyCommand)

                    Spacer()

                    Text("\(currentAmps) A")
                        .font(.system(size: 15.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)

                    Spacer()

                    Button {
                        let next = min(maxAmps, currentAmps + 1)
                        inlineAmpsDraft = next
                        Task {
                            await store.sendVehicleCommand(
                                "set_charging_amps",
                                params: ["amps": next],
                                for: vehicle,
                                successLabel: "Ladestrøm sat til \(next) A"
                            )
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(currentAmps < maxAmps ? Color(white: 0.68) : Color(white: 0.28))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(currentAmps >= maxAmps || store.isBusyCommand)
                }
                .padding(.horizontal, 4)
                .background(Color(white: 0.19), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(16)

            Divider().overlay(Color.white.opacity(0.08))

            // Lås ladeport op / Stop opladning (med 2-trins 5s bekræftelse)
            Button {
                let title = isCharging ? "Stop opladning" : "Lås ladeport op"
                armOrRun(key: "inline_unlock_port", label: title) {
                    Task {
                        await store.sendVehicleCommand(
                            isCharging ? "charge_stop" : "open_charge_port",
                            for: vehicle,
                            successLabel: isCharging ? "Opladning stoppet" : "Ladeport låst op"
                        )
                    }
                }
            } label: {
                Text(unlockArmed ? "Bekræft (\(armedSeconds)s)" : (isCharging ? "Stop opladning" : "Lås ladeport op"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(unlockArmed ? EVColors.amber : Color(white: 0.65))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Divider().overlay(Color.white.opacity(0.08))

            // Klargør batteri / kabine (med 2-trins 5s bekræftelse)
            Button {
                armOrRun(key: "inline_precondition", label: "Klargør bil og batteri") {
                    setOptimisticPose(climate: true)
                    Task {
                        await store.sendVehicleCommand(
                            "climate_on",
                            for: vehicle,
                            successLabel: "Klargøring af bil og batteri startet"
                        )
                    }
                }
            } label: {
                Text(prepArmed ? "Bekræft klargøring (\(armedSeconds)s)" : "Klargør til hurtig opladning")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(prepArmed ? EVColors.amber : Color(white: 0.65))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func softwareVersionCard(version: String) -> some View {
        let cleanVer = version.split(separator: " ").first.map(String.init) ?? version
        let pendingVer = vehicleHasPendingUpdate(store.activeVehicle)
        return Button {
            showReleaseNotesSheet = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(pendingVer ? EVColors.emerald : Color(white: 0.62))
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Versionsnoter")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(cleanVer)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(white: 0.56))
                        .monospacedDigit()
                }

                Spacer()

                if pendingVer {
                    Text("Ny opdatering")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(EVColors.emerald)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(EVColors.emerald.opacity(0.16), in: Capsule())
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(white: 0.38))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func vehicleHasPendingUpdate(_ vehicle: EVVehicle?) -> Bool {
        guard let st = vehicle?.telemetry?.details?.swUpdateStatus?.trimmingCharacters(in: .whitespacesAndNewlines),
              !st.isEmpty else { return false }
        return true
    }

    private func teslaMenuSection(vehicle: EVVehicle, charger: EVCharger?) -> some View {
        let locked = vehicle.telemetry?.locked ?? true
        let sentry = vehicle.telemetry?.sentryMode == true
        let climateActive = optClimateOn ?? (vehicle.telemetry?.climateOn == true)
        let insideTxt = vehicle.telemetry?.insideTempC.map { "Interiør \(Int($0.rounded()))°C" }
        let planGoalTxt: String? = {
            if let onceD = vehicle.climatePlan?.onceDate {
                let isTomorrow = Calendar.current.isDateInTomorrow(onceD)
                let isToday = Calendar.current.isDateInToday(onceD)
                let prefix = isToday ? "Klar kl." : (isTomorrow ? "Klar i morgen" : "Klar")
                return "\(prefix) \(EVFormat.time(onceD))"
            }
            if vehicle.climatePlan?.weeklyEnabled == true, let goalD = vehicle.climatePlan?.nextGoalDate {
                return "Ugeplan kl. \(EVFormat.time(goalD))"
            }
            return nil
        }()
        let climateSub = [
            climateActive ? "Tændt" : nil,
            insideTxt,
            planGoalTxt,
        ].compactMap { $0 }.joined(separator: " · ")

        let locParts: [String] = [
            vehicle.telemetry?.locationName ?? (vehicle.telemetry?.isHome == true ? "Hjemme · I nærheden" : nil),
        ].compactMap { $0 }

        let currentMode = EVChargeMode(rawValue: vehicle.chargeMode) ?? .smart
        let isPlugged = vehicle.isEffectivelyPlugged || (charger?.activeVehicleID == vehicle.id && charger?.isPlugged == true)
        let chargeSub = isPlugged
            ? "Tilsluttet · \(currentMode.shortTitle) · Loft \(vehicle.displayTargetSoc)%"
            : "\(currentMode.shortTitle) · Loft \(vehicle.displayTargetSoc)%"

        let scheduleSub = vehicle.oneTimeActive
            ? "Engangstur aktiv · Mål \(Int((vehicle.oneTimeTargetSoc ?? 100).rounded()))%"
            : "Klar senest kl. \(vehicle.readyBy)\(vehicle.weekPlanEnabled ? " · Ugeplan" : "")"

        let det = vehicle.telemetry?.details
        let securitySub = [
            sentry ? "Sentry aktiv" : "Sentry fra",
            det?.valetMode == true ? "Valet aktiv" : nil,
            det?.speedLimitActive == true ? "Hastighedslås" : nil,
        ].compactMap { $0 }.joined(separator: " · ")

        let serviceSub = [
            det?.tpmsFL.map { String(format: "Dæk %.1f bar", $0).replacingOccurrences(of: ".", with: ",") },
            vehicle.telemetry?.odometerKm.flatMap { $0 > 0 ? EVFormat.km($0) : nil },
        ].compactMap { $0 }.joined(separator: " · ")

        return VStack(spacing: 2) {
            teslaMenuRow(
                icon: "car.fill",
                title: "Betjening",
                subtitle: locked ? nil : "Ulåst"
            ) {
                showMoreControlsSheet = true
            }

            teslaMenuRow(
                icon: "fan.fill",
                title: "Klima",
                subtitle: climateSub.isEmpty ? nil : climateSub,
                iconTint: climateActive ? EVColors.cyan : nil
            ) {
                showClimateTempSheet = true
            }

            teslaMenuRow(
                icon: "location.north.fill",
                title: "Placering",
                subtitle: locParts.isEmpty ? "Kort & offentlige ladestandere" : locParts.joined(separator: " · ")
            ) {
                store.selectedTab = .map
            }

            teslaMenuRow(
                icon: "bolt.fill",
                title: "Opladning",
                subtitle: chargeSub,
                iconTint: isPlugged ? EVColors.emerald : nil
            ) {
                showChargeLimitSheet = true
            }

            teslaMenuRow(
                icon: "alarm.fill",
                title: "Indstil tidsplaner",
                subtitle: scheduleSub
            ) {
                showPlanSheet = true
            }

            teslaMenuRow(
                icon: "checkmark.shield.fill",
                title: "Sikkerhed og førere",
                subtitle: securitySub,
                iconTint: sentry ? EVColors.danger : nil
            ) {
                showSecuritySheet = true
            }

            teslaMenuRow(
                icon: "wrench.and.screwdriver.fill",
                title: "Service",
                subtitle: serviceSub.isEmpty ? "Dæktryk & sundhedstjek" : serviceSub
            ) {
                showServiceSheet = true
            }
        }
        .padding(.vertical, 4)
    }

    private func teslaMenuRow(
        icon: String,
        title: String,
        subtitle: String?,
        iconTint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(iconTint ?? Color(white: 0.56))
                    .frame(width: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16.5, weight: .semibold))
                        .foregroundStyle(.white)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(Color(white: 0.54))
                            .lineLimit(1)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(white: 0.36))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(EVPressButtonStyle(cornerRadius: 12))
    }

    // MARK: - Fejl- og Gæstebannere

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(EVColors.amber)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Prøv igen") {
                Task { await store.connectAndRefresh(full: false) }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(EVColors.amber)
        }
        .padding(14)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(EVColors.amber.opacity(0.45), lineWidth: 1)
        )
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
                        .foregroundStyle(.white)
                    Text("\(guest.chargerName ?? "Ladeboks") · \(guest.amps ?? 16) A")
                        .font(.caption)
                        .foregroundStyle(Color(white: 0.6))
                }
                Spacer()
                Button {
                    armOrRun(key: "guest_stop", label: "Stop gæsteladning") {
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
                guestMetric(label: "Leveret", value: EVFormat.kwh(guest.kwhDelivered), tint: .white)
                guestMetric(label: "Beløb", value: EVFormat.money(guest.costAccrued, currency: currency), tint: EVColors.cyan)
            }

            if let maxK = guest.maxKwh, maxK > 0 {
                let pct = min(1.0, max(0.0, guest.kwhDelivered / maxK))
                ProgressView(value: pct)
                    .tint(EVColors.emerald)
            }
        }
        .padding(14)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(EVColors.emerald.opacity(0.45), lineWidth: 1)
        )
    }

    private func guestMetric(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(Color(white: 0.56))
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
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Kontekstbevidst EV Ledger Smart Ladestyring

    private func chargingControlSection(vehicle: EVVehicle, charger: EVCharger?) -> some View {
        let isPlugged = vehicle.isEffectivelyPlugged || (charger?.activeVehicleID == vehicle.id && charger?.isPlugged == true)
        let currentMode = EVChargeMode(rawValue: vehicle.chargeMode) ?? .smart

        return VStack(alignment: .leading, spacing: 14) {
            if !isPlugged {
                HStack(spacing: 12) {
                    Image(systemName: "powerplug")
                        .font(.title3)
                        .foregroundStyle(Color(white: 0.6))
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.06), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Smart Ladestyring · Klar til kabel")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text("\(currentMode.title) · Mål \(vehicle.displayTargetSoc)% kl. \(vehicle.readyBy)")
                            .font(.caption)
                            .foregroundStyle(Color(white: 0.56))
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
                    .tint(.white)

                    Button {
                        showOneTimeSheet = true
                    } label: {
                        Label("Engangstur", systemImage: "map")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                }

                DisclosureGroup("Skift standard-tilstand (\(currentMode.shortTitle))", isExpanded: $showUnpluggedControls) {
                    modeGrid(vehicle: vehicle, currentMode: currentMode, isPlugged: false)
                        .padding(.top, 10)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(white: 0.6))
            } else {
                HStack {
                    Text("Smart Ladestyring")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    if let cost = vehicle.plannedCost, vehicle.plannedKwh > 0 {
                        Text("Est. \(EVFormat.money(cost, currency: store.state?.currency ?? "DKK")) · \(EVFormat.kwh(vehicle.plannedKwh))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(EVColors.emerald)
                    } else if let explain = charger?.statusExplain, !explain.isEmpty {
                        Text(explain)
                            .font(.caption)
                            .foregroundStyle(Color(white: 0.56))
                            .lineLimit(1)
                    }
                }

                modeGrid(vehicle: vehicle, currentMode: currentMode, isPlugged: true)

                if !vehicle.blocks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Planlagte ladeblokke")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(white: 0.58))
                        ForEach(vehicle.blocks) { blk in
                            HStack {
                                Image(systemName: "bolt.circle.fill")
                                    .foregroundStyle(EVColors.emerald)
                                if let s = blk.startDate, let e = blk.endDate {
                                    Text("\(EVFormat.time(s)) – \(EVFormat.time(e))")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .monospacedDigit()
                                }
                                Spacer()
                                Text("\(EVFormat.kwh(blk.kwh)) · \(EVFormat.money(blk.cost))")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Color(white: 0.6))
                                    .monospacedDigit()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }

                if let skip = vehicle.skipExpensiveAdvice {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(skip.text)
                            .font(.caption)
                            .foregroundStyle(.white)
                        Button {
                            Task { await store.applySkipExpensive(for: vehicle, targetSoc: skip.skipTargetSoc) }
                        } label: {
                            Text("Nøjes med \(skip.skipTargetSoc)% i nat (spar \(EVFormat.oneDecimal(skip.savedKr)) kr)")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(EVColors.amber)
                    }
                    .padding(12)
                    .background(EVColors.amber.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .padding(16)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(active ? tint : Color.white.opacity(0.8))
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(active ? tint : Color(white: 0.56))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .padding(.horizontal, 6)
            .background(active ? tint.opacity(0.18) : Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(active ? tint.opacity(0.7) : Color.white.opacity(0.07), lineWidth: active ? 1.4 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(EVPressButtonStyle(cornerRadius: 14))
        .disabled(store.isBusyCommand)
    }

    // MARK: - "Bilen er færdig" rapport & Lade-assistent

    private func finishedChargeReportCard(report: EVChargeReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Seneste opladning færdig", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EVColors.emerald)
                Spacer()
                if let saved = report.saved, saved >= 1 {
                    Text("Sparet \(EVFormat.money(saved, currency: report.currency))")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(EVColors.emerald)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(EVColors.emerald.opacity(0.16), in: Capsule())
                }
            }

            HStack(spacing: 10) {
                if let s0 = report.socStart, let s1 = report.socEnd {
                    reportStat(title: "Batteri", value: "\(Int(s0.rounded()))% → \(Int(s1.rounded()))%")
                }
                reportStat(title: "Energi", value: EVFormat.kwh(report.kwh))
                reportStat(title: "Pris", value: EVFormat.money(report.cost, currency: report.currency))
            }

            if let avg = report.avgPrice {
                Text("Gns. \(EVFormat.price(avg, currency: report.currency))\(report.finishedAt.flatMap(EVJSON.parseDate).map { " · Færdig kl. \(EVFormat.time($0))" } ?? "")")
                    .font(.caption)
                    .foregroundStyle(Color(white: 0.56))
            }
        }
        .padding(16)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func reportStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Color(white: 0.56))
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    private func cheapFillCard(vehicle: EVVehicle, suggestion: EVCheapFill) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Lade-assistent", systemImage: "sparkles")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EVColors.cyan)
                Spacer()
                Text("Spar ca. \(Int(suggestion.savingKr.rounded())) kr")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(EVColors.emerald)
            }

            Text(suggestion.text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))

            if suggestion.answer == nil {
                HStack(spacing: 10) {
                    Button {
                        Task { await store.answerCheapFill(for: vehicle, night: suggestion.night, yes: true) }
                    } label: {
                        Label("Ja, udnyt billig nat", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .background(EVColors.emerald, in: RoundedRectangle(cornerRadius: 12))
                            .contentShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(EVPressButtonStyle(cornerRadius: 12))

                    Button {
                        Task { await store.answerCheapFill(for: vehicle, night: suggestion.night, yes: false) }
                    } label: {
                        Text("Nej tak")
                            .font(.subheadline.weight(.semibold))
                            .frame(minWidth: 86, minHeight: 42)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                }
            } else {
                Text(suggestion.answer == "yes" ? "Planlagt til den billige nat." : "Du valgte standardplanen.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(white: 0.58))
            }
        }
        .padding(16)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func commuteAdviceCard(advice: EVCommuteAdvice, text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Lade-assistent", systemImage: "lightbulb.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EVColors.cyan)
                Spacer()
                if let days = advice.canWaitDays, days > 0 {
                    Text("Kan vente \(days) dage")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(white: 0.58))
                }
            }
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
            if let lfp = advice.lfpTip, !lfp.isEmpty {
                Text(lfp)
                    .font(.caption)
                    .foregroundStyle(EVColors.emerald)
            }
        }
        .padding(16)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Elpris-graf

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
                        .foregroundStyle(.white)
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
                            .foregroundStyle(Color(white: 0.58))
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
                AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                    AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)))
                        .font(.caption2)
                        .foregroundStyle(Color(white: 0.56))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine().foregroundStyle(Color.white.opacity(0.08))
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(EVFormat.oneDecimal(v))
                                .font(.caption2)
                                .foregroundStyle(Color(white: 0.56))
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
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "car.side")
                .font(.largeTitle)
                .foregroundStyle(Color(white: 0.58))
            Text("Ingen biler fundet endnu")
                .font(.headline)
                .foregroundStyle(.white)
            Button("Opdatér") {
                Task { await store.refreshData(full: true) }
            }
            .buttonStyle(.borderedProminent)
            .tint(EVColors.emerald)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Live Tesla Varme-, Afrimnings-, Køle-, Lade- & Sentry-animation på Hero-bilen

private struct TeslaLiveClimateOverlay: View {
    let climateOn: Bool
    let defrostOn: Bool
    let isCooling: Bool
    let isCharging: Bool
    let sentryOn: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let w = size.width
                let h = size.height

                // 1. Afrimning: varm orange glød på forrude og bagrude (ligesom Teslas opvarmede ruder)
                if defrostOn {
                    let pulse = 0.24 + 0.10 * sin(t * 3.4)
                    let windshieldRect = CGRect(x: w * 0.23, y: h * 0.24, width: w * 0.24, height: h * 0.24)
                    ctx.drawLayer { layer in
                        layer.addFilter(.blur(radius: 16))
                        layer.fill(
                            Path(ellipseIn: windshieldRect),
                            with: .color(Color(red: 1.0, green: 0.42, blue: 0.08).opacity(pulse))
                        )
                    }
                }

                // 2. Kabinevarme / køling: 5 bløde, bølgende luftstrømme der stiger op gennem kabinen og glastaget
                if climateOn || defrostOn {
                    let streamColor = defrostOn
                        ? Color(red: 1.0, green: 0.38, blue: 0.08)
                        : (isCooling ? Color(red: 0.22, green: 0.74, blue: 0.98) : Color(red: 1.0, green: 0.54, blue: 0.16))

                    // Subtil kabineglød under glastaget
                    let cabinGlow = CGRect(x: w * 0.28, y: h * 0.22, width: w * 0.34, height: h * 0.24)
                    ctx.drawLayer { layer in
                        layer.addFilter(.blur(radius: 18))
                        layer.fill(Path(ellipseIn: cabinGlow), with: .color(streamColor.opacity(0.18)))
                    }

                    ctx.drawLayer { layer in
                        layer.addFilter(.blur(radius: 1.8))
                        for i in 0..<5 {
                            let fi = Double(i)
                            let phase = (t * (defrostOn ? 0.85 : 0.62) + fi * 0.21).truncatingRemainder(dividingBy: 1.0)
                            let alpha = sin(phase * .pi) * (defrostOn ? 0.72 : 0.56)
                            let baseX = w * (0.31 + fi * 0.062)
                            let startY = h * 0.44 - CGFloat(phase) * (h * 0.10)
                            let endY = startY - h * 0.17
                            let sway1 = CGFloat(sin(t * 2.8 + fi * 1.3)) * 7.0
                            let sway2 = CGFloat(cos(t * 2.5 + fi * 1.1)) * 7.0

                            var wave = Path()
                            wave.move(to: CGPoint(x: baseX, y: startY))
                            wave.addCurve(
                                to: CGPoint(x: baseX + sway2 * 0.4, y: endY),
                                control1: CGPoint(x: baseX + sway1, y: startY - h * 0.055),
                                control2: CGPoint(x: baseX - sway1, y: startY - h * 0.115)
                            )
                            layer.stroke(
                                wave,
                                with: .color(streamColor.opacity(alpha)),
                                style: StrokeStyle(lineWidth: defrostOn ? 3.0 : 2.4, lineCap: .round)
                            )
                        }
                    }
                }

                // 3. Aktiv opladning: pulserende grøn energiglød omkring ladeporten og kablet
                if isCharging {
                    let cPulse = 0.16 + 0.14 * (0.5 + 0.5 * sin(t * 3.8))
                    let portRect = CGRect(x: w * 0.66, y: h * 0.26, width: w * 0.16, height: h * 0.22)
                    ctx.drawLayer { layer in
                        layer.addFilter(.blur(radius: 14))
                        layer.fill(Path(ellipseIn: portRect), with: .color(EVColors.emerald.opacity(cPulse)))
                    }
                }

                // 4. Sentry Mode: rolig rød kamera-puls ved bakspejlet i forruden
                if sentryOn {
                    let sPulse = 0.35 + 0.55 * (0.5 + 0.5 * sin(t * 3.0))
                    let dotCenter = CGPoint(x: w * 0.39, y: h * 0.27)
                    let halo = CGRect(x: dotCenter.x - 10, y: dotCenter.y - 10, width: 20, height: 20)
                    ctx.drawLayer { layer in
                        layer.addFilter(.blur(radius: 5))
                        layer.fill(Path(ellipseIn: halo), with: .color(EVColors.danger.opacity(sPulse * 0.55)))
                    }
                    let core = CGRect(x: dotCenter.x - 2.6, y: dotCenter.y - 2.6, width: 5.2, height: 5.2)
                    ctx.fill(Path(ellipseIn: core), with: .color(EVColors.danger.opacity(0.75 + sPulse * 0.25)))
                }
            }
        }
    }
}

// MARK: - Tesla-app Horisontalt Batteri & Frunk/Bagklap Vektor-ikoner

private struct TeslaBatteryGlyph: View {
    let soc: Int
    let isCharging: Bool

    private var clamped: CGFloat {
        CGFloat(max(5, min(100, soc))) / 100.0
    }

    private var fillColor: Color {
        if isCharging { return EVColors.emerald }
        if soc <= 18 { return EVColors.danger }
        return Color(white: 0.55)
    }

    var body: some View {
        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
                    )

                RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                    .fill(fillColor)
                    .padding(2)
                    .frame(width: max(6, 33 * clamped))
            }
            .frame(width: 33, height: 14.5)

            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(Color.white.opacity(0.32))
                .frame(width: 2, height: 5.5)
        }
    }
}

/// Originalt Tesla Frunk-omrids (bilens front i profil med åben motorhjelm)
private struct TeslaFrunkGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

        // Karrosseri front + forrude
        p.move(to: CGPoint(x: w * 0.94, y: h * 0.42))
        p.addLine(to: CGPoint(x: w * 0.68, y: h * 0.42))
        p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.50))
        p.addQuadCurve(
            to: CGPoint(x: w * 0.12, y: h * 0.62),
            control: CGPoint(x: w * 0.22, y: h * 0.52)
        )
        p.addQuadCurve(
            to: CGPoint(x: w * 0.20, y: h * 0.74),
            control: CGPoint(x: w * 0.10, y: h * 0.74)
        )
        p.addLine(to: CGPoint(x: w * 0.30, y: h * 0.74))
        p.move(to: CGPoint(x: w * 0.56, y: h * 0.74))
        p.addLine(to: CGPoint(x: w * 0.94, y: h * 0.74))

        // Åben frontklap (frunk) løftet skråt op
        p.move(to: CGPoint(x: w * 0.52, y: h * 0.46))
        p.addLine(to: CGPoint(x: w * 0.20, y: h * 0.24))

        // Forhjul
        let r = min(w, h) * 0.145
        let cx = w * 0.43
        let cy = h * 0.74
        p.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        return p
    }
}

/// Originalt Tesla Bagklap-omrids (bilens bagende i profil med åben bagklap)
private struct TeslaTrunkGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

        // Karrosseri bagende + taglinje
        p.move(to: CGPoint(x: w * 0.06, y: h * 0.42))
        p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.42))
        p.addLine(to: CGPoint(x: w * 0.54, y: h * 0.52))
        p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.56))
        p.addQuadCurve(
            to: CGPoint(x: w * 0.82, y: h * 0.74),
            control: CGPoint(x: w * 0.91, y: h * 0.72)
        )
        p.addLine(to: CGPoint(x: w * 0.70, y: h * 0.74))
        p.move(to: CGPoint(x: w * 0.44, y: h * 0.74))
        p.addLine(to: CGPoint(x: w * 0.06, y: h * 0.74))

        // Åben bagklap løftet skråt op
        p.move(to: CGPoint(x: w * 0.48, y: h * 0.47))
        p.addLine(to: CGPoint(x: w * 0.80, y: h * 0.23))

        // Baghjul
        let r = min(w, h) * 0.145
        let cx = w * 0.57
        let cy = h * 0.74
        p.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        return p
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
            VStack(spacing: 22) {
                Text("\(Int(limit.rounded())) %")
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundStyle(EVColors.emerald)
                Slider(value: $limit, in: 50...100, step: 1)
                    .tint(EVColors.emerald)
                    .padding(.horizontal)

                HStack(spacing: 10) {
                    ForEach([60, 80, 90, 100], id: \.self) { preset in
                        Button("\(preset)%") {
                            limit = Double(preset)
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(
                            Int(limit.rounded()) == preset ? EVColors.emerald.opacity(0.22) : Color.primary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .foregroundStyle(Int(limit.rounded()) == preset ? EVColors.emerald : .primary)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)

                Text("Sætter bilens indbyggede ladegrænse direkte via Tesla Fleet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .padding(24)
            .navigationTitle("Opladning & Ladeloft")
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
    @State private var onceDeparture: Date
    @State private var planTempC: Double
    @State private var leadMinutes: Int
    @State private var stopAfterMin: Int
    @State private var useDefrost: Bool
    @State private var allowAway: Bool
    @State private var holdBattery: Bool
    @State private var weeklyEnabled: Bool
    @State private var weeklyTimeDate: Date
    @State private var weeklyDays: Set<Int>

    @State private var armedKey: String?
    @State private var armedSeconds: Int = 0
    @State private var armedTask: Task<Void, Never>?

    init(store: EVStore, vehicle: EVVehicle) {
        self.store = store
        self.vehicle = vehicle
        let cp = vehicle.climatePlan
        _tempC = State(initialValue: vehicle.telemetry?.driverTempC ?? cp?.tempC ?? 21.0)
        _planTempC = State(initialValue: cp?.tempC ?? vehicle.telemetry?.driverTempC ?? 21.0)
        _leadMinutes = State(initialValue: cp?.leadMinutes ?? 20)
        _stopAfterMin = State(initialValue: cp?.stopAfterMin ?? 15)
        _useDefrost = State(initialValue: cp?.defrost ?? false)
        _allowAway = State(initialValue: cp?.allowAway ?? false)
        _holdBattery = State(initialValue: cp?.holdBattery ?? false)
        _weeklyEnabled = State(initialValue: cp?.weeklyEnabled ?? false)
        _weeklyDays = State(initialValue: Set(cp?.weeklyDays ?? [1, 2, 3, 4, 5]))

        // Standard for engangs-klimaplan: eksisterende engangstid, ellers i morgen tidlig kl. 07:00
        let defaultTomorrow: Date = {
            let cal = Calendar.current
            let base = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
            var comps = cal.dateComponents([.year, .month, .day], from: base)
            let parts = (cp?.weeklyTime ?? vehicle.readyBy).split(separator: ":").compactMap { Int($0) }
            comps.hour = parts.first ?? 7
            comps.minute = parts.count > 1 ? parts[1] : 0
            return cal.date(from: comps) ?? Date().addingTimeInterval(10 * 3600)
        }()
        _onceDeparture = State(initialValue: cp?.onceDate ?? defaultTomorrow)

        let wParts = (cp?.weeklyTime ?? "07:00").split(separator: ":").compactMap { Int($0) }
        var wComps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        wComps.hour = wParts.first ?? 7
        wComps.minute = wParts.count > 1 ? wParts[1] : 0
        _weeklyTimeDate = State(initialValue: Calendar.current.date(from: wComps) ?? Date())
    }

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
        let climateOn = vehicle.telemetry?.climateOn ?? false
        let defrostOn = vehicle.telemetry?.defrostOn ?? false
        let cp = vehicle.climatePlan
        let activeOnce = cp?.onceDate

        NavigationStack {
            Form {
                // 1. Live Kabinestyring nu
                Section {
                    VStack(spacing: 16) {
                        if let inside = vehicle.telemetry?.insideTempC {
                            Text("Interiør \(Int(inside.rounded()))°C\(vehicle.telemetry?.outsideTempC.map { " · Ude \(Int($0.rounded()))°C" } ?? "")")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                        }

                        HStack {
                            Button {
                                tempC = max(16.0, tempC - 0.5)
                                sendLiveTemp(tempC)
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.title3.weight(.bold))
                                    .frame(width: 44, height: 44)
                                    .background(Color.primary.opacity(0.08), in: Circle())
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            Text("\(EVFormat.oneDecimal(tempC))°C")
                                .font(.system(size: 42, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(climateOn ? EVColors.cyan : .primary)

                            Spacer()

                            Button {
                                tempC = min(28.0, tempC + 0.5)
                                sendLiveTemp(tempC)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.title3.weight(.bold))
                                    .frame(width: 44, height: 44)
                                    .background(Color.primary.opacity(0.08), in: Circle())
                            }
                            .buttonStyle(.plain)
                        }

                        Slider(value: $tempC, in: 16...28, step: 0.5) { editing in
                            if !editing {
                                sendLiveTemp(tempC)
                            }
                        }
                        .tint(EVColors.cyan)

                        HStack(spacing: 10) {
                            let isClimArmed = armedKey == "clim_toggle"
                            Button {
                                armOrRun(key: "clim_toggle") {
                                    Task {
                                        await store.sendVehicleCommand(
                                            climateOn ? "climate_off" : "climate_on",
                                            for: vehicle,
                                            successLabel: climateOn ? "Klima slukket" : "Klima startet"
                                        )
                                    }
                                }
                            } label: {
                                Label(
                                    isClimArmed ? "Bekræft (\(armedSeconds)s)" : (climateOn ? "Sluk klima" : "Tænd klima"),
                                    systemImage: isClimArmed ? "checkmark.circle.fill" : "fan.fill"
                                )
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 42)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(isClimArmed ? EVColors.amber : (climateOn ? EVColors.cyan : .gray))

                            let isDefArmed = armedKey == "def_toggle"
                            Button {
                                armOrRun(key: "def_toggle") {
                                    Task {
                                        await store.sendVehicleCommand(
                                            defrostOn ? "defrost_off" : "defrost_on",
                                            for: vehicle,
                                            successLabel: defrostOn ? "Afrimning slukket" : "Max afrimning startet"
                                        )
                                    }
                                }
                            } label: {
                                Label(
                                    isDefArmed ? "Bekræft (\(armedSeconds)s)" : (defrostOn ? "Stop afrim" : "Max afrim"),
                                    systemImage: isDefArmed ? "checkmark.circle.fill" : "flame.fill"
                                )
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 42)
                            }
                            .buttonStyle(.bordered)
                            .tint(EVColors.amber)
                        }
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("Klima nu")
                }

                // 2. Engangs-klimaplan (fx til i morgen tidlig — synkroniseret 2-vejs med Home Assistant!)
                Section {
                    if let activeOnce {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "flame.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(EVColors.emerald)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Aktiv engangs-klimaplan")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(EVColors.emerald)
                                    Text("Klar \(EVFormat.shortDateTime(activeOnce)) · \(EVFormat.oneDecimal(cp?.tempC ?? planTempC))°C")
                                        .font(.caption.weight(.semibold))
                                }
                                Spacer()
                            }

                            if let startStr = cp?.activeStartAt, let startD = EVJSON.parseDate(startStr) {
                                Text("Starter forvarmning kl. \(EVFormat.time(startD)) (\(cp?.leadMinutes ?? leadMinutes) min før)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Button(role: .destructive) {
                                Task {
                                    await store.updateClimatePlan(
                                        for: vehicle,
                                        fields: ["clear_once": true],
                                        successLabel: "Engangs-klimaplan annulleret"
                                    )
                                }
                            } label: {
                                Label("Annullér engangs-klimaplan", systemImage: "xmark.circle.fill")
                                    .font(.caption.weight(.bold))
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    // Hurtigvalg til tidspunkt
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            quickPresetChip("I morgen 06:30") { onceDeparture = makeTomorrow(hour: 6, minute: 30) }
                            quickPresetChip("I morgen 07:00") { onceDeparture = makeTomorrow(hour: 7, minute: 0) }
                            quickPresetChip("I morgen 08:00") { onceDeparture = makeTomorrow(hour: 8, minute: 0) }
                            quickPresetChip("Om 30 min") { onceDeparture = Date().addingTimeInterval(30 * 60) }
                            quickPresetChip("Om 1 time") { onceDeparture = Date().addingTimeInterval(60 * 60) }
                        }
                    }

                    DatePicker("Klar dato & tid", selection: $onceDeparture, in: Date()...)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Ønsket temperatur")
                            Spacer()
                            Text("\(EVFormat.oneDecimal(planTempC)) °C")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(EVColors.cyan)
                        }
                        Slider(value: $planTempC, in: 16...28, step: 0.5)
                            .tint(EVColors.cyan)
                    }

                    Picker("Start forvarmning", selection: $leadMinutes) {
                        ForEach([10, 15, 20, 30, 45], id: \.self) { m in
                            Text("\(m) min før").tag(m)
                        }
                    }

                    Picker("Sluk hvis ingen kører", selection: $stopAfterMin) {
                        ForEach([10, 15, 20, 30], id: \.self) { m in
                            Text("\(m) min efter").tag(m)
                        }
                    }

                    Toggle("Brug Max Afrimning (frost)", isOn: $useDefrost)
                        .tint(EVColors.amber)
                    Toggle("Tillad når bilen ikke er hjemme", isOn: $allowAway)
                        .tint(EVColors.emerald)
                    Toggle("Hold batteri via lader under opvarmning", isOn: $holdBattery)
                        .tint(EVColors.emerald)

                    Button {
                        let unix = Int(onceDeparture.timeIntervalSince1970.rounded())
                        Task {
                            await store.updateClimatePlan(
                                for: vehicle,
                                fields: [
                                    "once_unix": unix,
                                    "temp_c": planTempC,
                                    "lead_minutes": leadMinutes,
                                    "stop_after_minutes": stopAfterMin,
                                    "defrost": useDefrost,
                                    "allow_away": allowAway,
                                    "hold_battery": holdBattery,
                                ],
                                successLabel: "Engangs-klimaplan sat til kl. \(EVFormat.time(onceDeparture))"
                            )
                        }
                    } label: {
                        HStack {
                            Spacer()
                            Label("Gem engangs-klimaplan", systemImage: "calendar.badge.clock")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(EVColors.emerald)
                    .foregroundStyle(.white)
                } header: {
                    HStack {
                        Text("Engangs-klimaplan (fx til i morgen)")
                        Spacer()
                        if cp?.haSynced == true {
                            Text("HA-synk")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(EVColors.emerald)
                        }
                    }
                } footer: {
                    if let status = cp?.statusText, !status.isEmpty {
                        Text("Seneste status: \(status)")
                    } else {
                        Text("Synkroniseres automatisk 2-vejs med din Home Assistant 'klar kl.'-klimaplan og slukker selv igen, hvis ingen kører.")
                    }
                }

                // 3. Fast uge-forvarmning
                Section("Fast uge-forvarmning") {
                    Toggle("Aktivér fast ugeskema", isOn: $weeklyEnabled)
                        .tint(EVColors.emerald)

                    if weeklyEnabled {
                        DatePicker("Klar kl.", selection: $weeklyTimeDate, displayedComponents: .hourAndMinute)

                        HStack(spacing: 6) {
                            ForEach([(1, "M"), (2, "T"), (3, "O"), (4, "T"), (5, "F"), (6, "L"), (7, "S")], id: \.0) { day, lbl in
                                let sel = weeklyDays.contains(day)
                                Button {
                                    if sel && weeklyDays.count > 1 {
                                        weeklyDays.remove(day)
                                    } else {
                                        weeklyDays.insert(day)
                                    }
                                } label: {
                                    Text(lbl)
                                        .font(.caption.weight(.bold))
                                        .frame(maxWidth: .infinity, minHeight: 34)
                                        .foregroundStyle(sel ? .white : .secondary)
                                        .background(sel ? EVColors.cyan : Color.primary.opacity(0.08), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Button("Gem uge-forvarmning") {
                        Task {
                            await store.updateClimatePlan(
                                for: vehicle,
                                fields: [
                                    "weekly_enabled": weeklyEnabled,
                                    "weekly_time": EVFormat.time(weeklyTimeDate),
                                    "weekly_days": Array(weeklyDays).sorted(),
                                    "temp_c": planTempC,
                                    "lead_minutes": leadMinutes,
                                    "stop_after_minutes": stopAfterMin,
                                    "allow_away": allowAway,
                                    "hold_battery": holdBattery,
                                ],
                                successLabel: weeklyEnabled ? "Uge-forvarmning gemt" : "Uge-forvarmning slået fra"
                            )
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(EVColors.cyan)
                }
            }
            .navigationTitle("Klima · \(vehicle.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Luk") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }

    private func sendLiveTemp(_ val: Double) {
        Task {
            await store.sendVehicleCommand(
                "set_temps",
                params: ["temp": val],
                for: vehicle,
                successLabel: "Temperatur sat til \(EVFormat.oneDecimal(val)) °C"
            )
        }
    }

    private func makeTomorrow(hour: Int, minute: Int) -> Date {
        let cal = Calendar.current
        let tom = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        var comps = cal.dateComponents([.year, .month, .day], from: tom)
        comps.hour = hour
        comps.minute = minute
        return cal.date(from: comps) ?? Date()
    }

    private func quickPresetChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(EVColors.cyan.opacity(0.16), in: Capsule())
                .foregroundStyle(EVColors.cyan)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Original Tesla Betjening-skærm i fuldskærms fugleperspektiv (1:1 som IMG_3336)

struct MoreControlsSheet: View {
    let store: EVStore
    let vehicle: EVVehicle

    @Environment(\.dismiss) private var dismiss
    @State private var showTirePressure = false
    @State private var armedKey: String?
    @State private var armedLabel: String?
    @State private var armedSeconds: Int = 0
    @State private var armedTask: Task<Void, Never>?

    private let bg = Color(red: 0.075, green: 0.078, blue: 0.090) // #131417

    private func armOrRun(key: String, label: String, action: @escaping () -> Void) {
        if armedKey == key {
            armedTask?.cancel()
            withAnimation(.easeInOut(duration: 0.16)) {
                armedKey = nil
                armedLabel = nil
                armedSeconds = 0
            }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            action()
            return
        }
        armedTask?.cancel()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeInOut(duration: 0.16)) {
            armedKey = key
            armedLabel = label
            armedSeconds = 5
        }
        armedTask = Task { @MainActor in
            for sec in stride(from: 4, through: 0, by: -1) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, armedKey == key else { return }
                if sec == 0 {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        armedKey = nil
                        armedLabel = nil
                        armedSeconds = 0
                    }
                } else {
                    armedSeconds = sec
                }
            }
        }
    }

    var body: some View {
        let locked = vehicle.telemetry?.locked ?? true
        let det = vehicle.telemetry?.details
        let isPlugged = vehicle.isEffectivelyPlugged || (store.activeCharger?.activeVehicleID == vehicle.id && store.activeCharger?.isPlugged == true)
        let trunkOpen = det?.trunkOpen == true
        let windowsOpen = det?.windowFL == true || det?.windowFR == true || det?.windowRL == true || det?.windowRR == true
        let portOpen = vehicle.telemetry?.chargePortOpen == true || det?.chargePortOpen == true || isPlugged

        ZStack {
            bg.ignoresSafeArea()

            VStack(spacing: 0) {
                // Top-bar: < tilbage · Betjening · Dæktryk (bar) knap
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Text("Betjening")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)

                    Spacer()

                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            showTirePressure.toggle()
                        }
                    } label: {
                        TeslaTireBarIcon(active: showTirePressure)
                            .frame(width: 44, height: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Vis dæktryk i bar")
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)

                // Bekræftelses-chip under top-baren når en kommando tæller ned (5s)
                if let lbl = armedLabel, armedSeconds > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.tap.fill")
                            .font(.caption.weight(.bold))
                        Text("Tryk igen: \(lbl)")
                            .font(.caption.weight(.semibold))
                        Text("\(armedSeconds)s")
                            .font(.caption2.weight(.heavy))
                            .monospacedDigit()
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(EVColors.amber, in: Capsule())
                    }
                    .foregroundStyle(EVColors.amber)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(EVColors.amber.opacity(0.16), in: Capsule())
                    .overlay(Capsule().strokeBorder(EVColors.amber.opacity(0.45), lineWidth: 1))
                    .padding(.top, 4)
                }

                // Midter-scene: Ægte koksgrå Model 3 i lodret fugleperspektiv med interaktive knapper på frunk, tag, bagklap og ladeport
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height

                    ZStack {
                        if vehicle.isTeslaVehicle {
                            Image(isPlugged ? "tesla_topdown_plugged" : "tesla_topdown_unplugged")
                                .resizable()
                                .scaledToFit()
                                .frame(width: min(w * 0.96, 385), height: h * 0.98)
                        } else {
                            Image(systemName: "car.top.door.front.left.and.front.right.open")
                                .resizable()
                                .scaledToFit()
                                .frame(width: w * 0.45)
                                .foregroundStyle(Color.white.opacity(0.35))
                        }

                        // 1. Frunk "Åbn" på motorhjelmen
                        carOverlayPill(
                            key: "ctrl_frunk",
                            label: "Åbn",
                            filled: true
                        ) {
                            armOrRun(key: "ctrl_frunk", label: "Åbn frunk") {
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
                        .position(x: w * 0.50, y: h * 0.21)

                        // 2. Lås / Lås op midt på glastaget
                        Button {
                            armOrRun(key: "ctrl_lock", label: locked ? "Lås bilen op" : "Lås bilen") {
                                Task {
                                    await store.sendVehicleCommand(
                                        locked ? "unlock" : "lock",
                                        for: vehicle,
                                        sensitiveReason: locked ? "Lås \(vehicle.name) op" : nil,
                                        successLabel: locked ? "\(vehicle.name) låst op" : "\(vehicle.name) låst"
                                    )
                                }
                            }
                        } label: {
                            let isArmed = armedKey == "ctrl_lock"
                            ZStack {
                                Circle()
                                    .fill(isArmed ? EVColors.amber.opacity(0.24) : Color.black.opacity(0.35))
                                    .frame(width: 56, height: 56)
                                if isArmed {
                                    Circle()
                                        .strokeBorder(EVColors.amber, lineWidth: 2)
                                        .frame(width: 56, height: 56)
                                }
                                Image(systemName: isArmed ? "checkmark" : (locked ? "lock.fill" : "lock.open.fill"))
                                    .font(.system(size: 25, weight: .semibold))
                                    .foregroundStyle(isArmed ? EVColors.amber : (locked ? Color(white: 0.82) : EVColors.amber))
                            }
                        }
                        .buttonStyle(.plain)
                        .position(x: w * 0.50, y: h * 0.50)

                        // 3. Bagklap "Åbn" / "Luk" nederst på bagruden
                        carOverlayPill(
                            key: "ctrl_trunk",
                            label: trunkOpen ? "Luk" : "Åbn",
                            filled: trunkOpen
                        ) {
                            armOrRun(key: "ctrl_trunk", label: trunkOpen ? "Luk bagklap" : "Åbn bagklap") {
                                Task {
                                    await store.sendVehicleCommand(
                                        "open_trunk",
                                        for: vehicle,
                                        successLabel: "Bagklap aktiveret"
                                    )
                                }
                            }
                        }
                        .position(x: w * 0.50, y: h * 0.79)

                        // 4. Lyn-knap ved ladeporten nederst til venstre
                        Button {
                            armOrRun(key: "ctrl_port", label: portOpen && !isPlugged ? "Luk ladeport" : "Åbn/lås ladeport op") {
                                Task {
                                    await store.sendVehicleCommand(
                                        portOpen && !isPlugged ? "close_charge_port" : "open_charge_port",
                                        for: vehicle,
                                        successLabel: portOpen && !isPlugged ? "Ladeport lukket" : "Ladeport åbnet"
                                    )
                                }
                            }
                        } label: {
                            let isArmed = armedKey == "ctrl_port"
                            ZStack {
                                Circle()
                                    .fill(isArmed ? EVColors.amber.opacity(0.22) : Color.white.opacity(0.05))
                                    .frame(width: 46, height: 46)
                                Image(systemName: isArmed ? "checkmark" : "bolt.fill")
                                    .font(.system(size: 21, weight: .semibold))
                                    .foregroundStyle(isArmed ? EVColors.amber : (isPlugged ? EVColors.emerald : Color(white: 0.58)))
                            }
                        }
                        .buttonStyle(.plain)
                        .position(x: w * 0.12, y: h * 0.83)

                        // 5. Live Dæktryk-bobler ved alle 4 hjul når "bar" øverst til højre er slået til
                        if showTirePressure {
                            tpmsWheelBadge(bar: det?.tpmsFL, alignLeft: true)
                                .position(x: w * 0.15, y: h * 0.28)
                            tpmsWheelBadge(bar: det?.tpmsFR, alignLeft: false)
                                .position(x: w * 0.85, y: h * 0.28)
                            tpmsWheelBadge(bar: det?.tpmsRL, alignLeft: true)
                                .position(x: w * 0.15, y: h * 0.71)
                            tpmsWheelBadge(bar: det?.tpmsRR, alignLeft: false)
                                .position(x: w * 0.85, y: h * 0.71)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // Bundrække: Blink · Dyt · Fjernstart · Ventilere (1:1 som IMG_3336, alle med 2-trins 5s bekræftelse)
                HStack(spacing: 0) {
                    bottomControlButton(key: "ctrl_flash", label: "Blink", active: false) {
                        TeslaHeadlightGlyph()
                            .frame(width: 26, height: 22)
                    } action: {
                        armOrRun(key: "ctrl_flash", label: "Blink med lygter") {
                            Task {
                                await store.sendVehicleCommand("flash", for: vehicle, successLabel: "Blinkede med lygter")
                            }
                        }
                    }

                    bottomControlButton(key: "ctrl_honk", label: "Dyt", active: false) {
                        Image(systemName: "horn.blast.fill")
                            .font(.system(size: 20, weight: .semibold))
                    } action: {
                        armOrRun(key: "ctrl_honk", label: "Dyt med hornet") {
                            Task {
                                await store.sendVehicleCommand("honk", for: vehicle, successLabel: "Dyttede")
                            }
                        }
                    }

                    bottomControlButton(key: "ctrl_remote", label: "Fjernstart", active: false) {
                        TeslaKeyfobGlyph()
                            .frame(width: 22, height: 24)
                    } action: {
                        armOrRun(key: "ctrl_remote", label: "Fjernstart bilen (2 min)") {
                            Task {
                                await store.sendVehicleCommand(
                                    "remote_start",
                                    for: vehicle,
                                    sensitiveReason: "Fjernstart \(vehicle.name)",
                                    successLabel: "Fjernstart aktiveret i 2 minutter"
                                )
                            }
                        }
                    }

                    bottomControlButton(
                        key: "ctrl_vent",
                        label: windowsOpen ? "Luk ruder" : "Ventilere",
                        active: windowsOpen
                    ) {
                        TeslaWindowVentGlyph()
                            .stroke(style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
                            .frame(width: 24, height: 21)
                    } action: {
                        armOrRun(key: "ctrl_vent", label: windowsOpen ? "Luk alle vinduer" : "Ventilér vinduer") {
                            Task {
                                await store.sendVehicleCommand(
                                    windowsOpen ? "close_windows" : "vent_windows",
                                    for: vehicle,
                                    successLabel: windowsOpen ? "Vinduer lukkes" : "Vinduer sat på klem"
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 18)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func carOverlayPill(key: String, label: String, filled: Bool, action: @escaping () -> Void) -> some View {
        let isArmed = armedKey == key
        return Button(action: action) {
            Text(isArmed ? "\(armedSeconds)s" : label)
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(isArmed ? .black : Color(white: 0.90))
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(
                    isArmed
                        ? EVColors.amber
                        : (filled ? Color.black.opacity(0.55) : Color.clear),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isArmed ? EVColors.amber : (filled ? Color.white.opacity(0.12) : Color.clear), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func tpmsWheelBadge(bar: Double?, alignLeft: Bool) -> some View {
        VStack(alignment: alignLeft ? .leading : .trailing, spacing: 1) {
            Text(bar != nil ? String(format: "%.2f", bar!).replacingOccurrences(of: ".", with: ",") : "–")
                .font(.system(size: 15, weight: .bold))
                .monospacedDigit()
                .foregroundStyle((bar ?? 2.9) < 2.5 ? EVColors.amber : .white)
            Text("bar")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(white: 0.56))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(white: 0.15).opacity(0.94), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private func bottomControlButton<Glyph: View>(
        key: String,
        label: String,
        active: Bool,
        @ViewBuilder glyph: () -> Glyph,
        action: @escaping () -> Void
    ) -> some View {
        let isArmed = armedKey == key
        let fg: Color = isArmed ? EVColors.amber : (active ? EVColors.cyan : Color(white: 0.62))

        return Button(action: action) {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        if isArmed {
                            Circle()
                                .fill(EVColors.amber.opacity(0.2))
                                .frame(width: 44, height: 44)
                            Image(systemName: "checkmark")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(EVColors.amber)
                        } else {
                            glyph()
                                .foregroundStyle(fg)
                        }
                    }
                    .frame(width: 46, height: 38)

                    if isArmed && armedSeconds > 0 {
                        Text("\(armedSeconds)s")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.black)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(EVColors.amber, in: Capsule())
                            .offset(x: 4, y: -4)
                    }
                }

                Text(isArmed ? "Bekræft" : label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(isArmed ? EVColors.amber : Color(white: 0.62))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(EVPressButtonStyle(cornerRadius: 12))
    }
}

/// Dæktryk "bar"-ikon øverst til højre på Betjening-skærmen (1:1 som IMG_3336)
private struct TeslaTireBarIcon: View {
    let active: Bool

    var body: some View {
        let col = active ? Color.white : Color(white: 0.62)
        VStack(spacing: -2) {
            Image(systemName: "steeringwheel")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(col)
            Text("bar")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(active ? .black : col)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(
                    active ? Color.white : Color(red: 0.075, green: 0.078, blue: 0.090),
                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(col, lineWidth: 1.2)
                )
        }
    }
}

/// Forlygte-ikon til "Blink" på Betjening-skærmen
private struct TeslaHeadlightGlyph: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let col = Color(white: 0.64)
            // 4 vandrette lysstråler til venstre
            for i in 0..<4 {
                let y = h * (0.20 + CGFloat(i) * 0.20)
                var ray = Path()
                ray.move(to: CGPoint(x: w * 0.06, y: y))
                ray.addLine(to: CGPoint(x: w * 0.36, y: y))
                ctx.stroke(ray, with: .color(col), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
            // D-formet lygtehus til højre
            var lamp = Path()
            lamp.move(to: CGPoint(x: w * 0.48, y: h * 0.14))
            lamp.addLine(to: CGPoint(x: w * 0.48, y: h * 0.86))
            lamp.addQuadCurve(
                to: CGPoint(x: w * 0.48, y: h * 0.14),
                control: CGPoint(x: w * 1.06, y: h * 0.50)
            )
            ctx.fill(lamp, with: .color(col))
        }
    }
}

/// Nøglebrik-ikon med radiobølger til "Fjernstart" på Betjening-skærmen
private struct TeslaKeyfobGlyph: View {
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "wave.3.up")
                .font(.system(size: 8.5, weight: .bold))
            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .frame(width: 12, height: 15)
                .overlay(
                    Circle()
                        .fill(Color(red: 0.075, green: 0.078, blue: 0.090))
                        .frame(width: 3.2, height: 3.2)
                        .offset(y: -2.5)
                )
        }
    }
}

/// Bilrude på klem til "Ventilere" på Betjening-skærmen
private struct TeslaWindowVentGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: w * 0.12, y: h * 0.48))
        p.addLine(to: CGPoint(x: w * 0.36, y: h * 0.16))
        p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.16))
        p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.88))
        p.addLine(to: CGPoint(x: w * 0.12, y: h * 0.88))
        p.closeSubpath()

        // Rude-kant lidt nede (på klem)
        p.move(to: CGPoint(x: w * 0.16, y: h * 0.54))
        p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.54))
        return p
    }
}

// MARK: - Sikkerhed & Service Sheets (IMG_3338)

struct TeslaSecuritySheet: View {
    let store: EVStore
    let vehicle: EVVehicle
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
        let sentryOn = vehicle.telemetry?.sentryMode == true
        let valetOn = vehicle.telemetry?.details?.valetMode == true
        let speedLim = vehicle.telemetry?.details?.speedLimitActive == true

        NavigationStack {
            List {
                Section("Overvågning & adgang (2-trins bekræftelse)") {
                    Button {
                        armOrRun(key: "sec_sentry") {
                            Task {
                                await store.sendVehicleCommand(
                                    sentryOn ? "sentry_off" : "sentry_on",
                                    for: vehicle,
                                    successLabel: sentryOn ? "Sentry Mode slukket" : "Sentry Mode aktiveret"
                                )
                            }
                        }
                    } label: {
                        HStack {
                            Label("Sentry Mode", systemImage: "record.circle")
                                .foregroundStyle(sentryOn ? EVColors.danger : .primary)
                            Spacer()
                            Text(armedKey == "sec_sentry" ? "Bekræft (\(armedSeconds)s)" : (sentryOn ? "Aktiv" : "Fra"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(armedKey == "sec_sentry" ? EVColors.amber : .secondary)
                        }
                    }

                    Button {
                        armOrRun(key: "sec_valet") {
                            Task {
                                await store.sendVehicleCommand(
                                    "set_valet",
                                    params: ["on": !valetOn],
                                    for: vehicle,
                                    successLabel: valetOn ? "Valet Mode slået fra" : "Valet Mode aktiveret"
                                )
                            }
                        }
                    } label: {
                        HStack {
                            Label("Valet Mode", systemImage: "key.fill")
                            Spacer()
                            Text(armedKey == "sec_valet" ? "Bekræft (\(armedSeconds)s)" : (valetOn ? "Aktiv" : "Fra"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(armedKey == "sec_valet" ? EVColors.amber : .secondary)
                        }
                    }

                    Button {
                        armOrRun(key: "sec_speed") {
                            Task {
                                await store.sendVehicleCommand(
                                    speedLim ? "deactivate_speed_limit" : "activate_speed_limit",
                                    for: vehicle,
                                    successLabel: speedLim ? "Hastighedsgrænse slået fra" : "Hastighedsgrænse aktiveret"
                                )
                            }
                        }
                    } label: {
                        HStack {
                            Label("Hastighedsgrænse", systemImage: "speedometer")
                            Spacer()
                            Text(armedKey == "sec_speed" ? "Bekræft (\(armedSeconds)s)" : (speedLim ? "Aktiv" : "Fra"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(armedKey == "sec_speed" ? EVColors.amber : .secondary)
                        }
                    }
                }
            }
            .navigationTitle("Sikkerhed og førere")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Luk") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}

struct TeslaServiceSheet: View {
    let store: EVStore
    let vehicle: EVVehicle
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let det = vehicle.telemetry?.details
        NavigationStack {
            List {
                Section("Dæktryk (TPMS)") {
                    tpmsRow("Forhjul venstre", det?.tpmsFL)
                    tpmsRow("Forhjul højre", det?.tpmsFR)
                    tpmsRow("Baghjul venstre", det?.tpmsRL)
                    tpmsRow("Baghjul højre", det?.tpmsRR)
                }

                Section("Biloplysninger") {
                    if let odo = vehicle.telemetry?.odometerKm, odo > 0 {
                        LabeledContent("Kilometerstand", value: EVFormat.km(odo))
                    }
                    if let ver = det?.carVersion, !ver.isEmpty {
                        LabeledContent("Softwareversion", value: ver)
                    }
                    LabeledContent("Batterikemi", value: "\(vehicle.chemistry.uppercased()) · \(EVFormat.oneDecimal(vehicle.capacityKwh)) kWh")
                }

                if !store.checks.isEmpty {
                    Section("EV Ledger Sundhedstjek") {
                        ForEach(store.checks) { ck in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(ck.title).font(.subheadline.weight(.semibold))
                                if let d = ck.detail, !d.isEmpty {
                                    Text(d).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Service")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Luk") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func tpmsRow(_ title: String, _ bar: Double?) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(bar != nil ? String(format: "%.2f bar", bar!).replacingOccurrences(of: ".", with: ",") : "Ikke målt endnu")
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle((bar ?? 2.9) < 2.5 ? EVColors.amber : EVColors.emerald)
        }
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

// MARK: - Versionsnoter Sheet (Bilens Tesla-firmware + EV Ledger versionsnoter)

private struct TeslaReleaseNotesSheet: View {
    let store: EVStore
    let vehicle: EVVehicle

    @Environment(\.dismiss) private var dismiss
    @State private var armedUpdate = false
    @State private var armedSeconds = 0
    @State private var armedTask: Task<Void, Never>?

    private var rawCarVersion: String {
        vehicle.telemetry?.details?.carVersion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private var cleanCarVersion: String {
        rawCarVersion.split(separator: " ").first.map(String.init) ?? rawCarVersion
    }

    private var carBuildHash: String? {
        let parts = rawCarVersion.split(separator: " ")
        return parts.count > 1 ? String(parts[1]) : nil
    }

    private var appVersion: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.11"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "12"
        return "\(ver) (build \(build))"
    }

    private var officialTeslaNotesURL: URL? {
        guard !cleanCarVersion.isEmpty else { return nil }
        let safe = cleanCarVersion.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanCarVersion
        return URL(string: "https://www.notateslaapp.com/software-updates/version/\(safe)/release-notes")
    }

    private func armOrRunUpdate(_ run: @escaping () -> Void) {
        if armedUpdate {
            armedTask?.cancel()
            armedUpdate = false
            armedSeconds = 0
            EVHaptics.success()
            run()
            return
        }
        EVHaptics.selection()
        armedTask?.cancel()
        armedUpdate = true
        armedSeconds = 5
        armedTask = Task { @MainActor in
            for s in stride(from: 4, through: 0, by: -1) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, armedUpdate else { return }
                if s == 0 {
                    armedUpdate = false
                    armedSeconds = 0
                } else {
                    armedSeconds = s
                }
            }
        }
    }

    var body: some View {
        let det = vehicle.telemetry?.details
        let updStatus = det?.swUpdateStatus?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let updVer = det?.swUpdateVersion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 1. Bilens installerede Tesla-software
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(vehicle.name) · Software")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color(white: 0.6))
                                Text(cleanCarVersion.isEmpty ? "Ukendt version" : "Tesla v\(cleanCarVersion)")
                                    .font(.system(size: 24, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .monospacedDigit()
                                if let hash = carBuildHash {
                                    Text("Build \(hash)")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(Color(white: 0.48))
                                }
                            }

                            Spacer()

                            HStack(spacing: 5) {
                                Circle()
                                    .fill(updStatus.isEmpty ? EVColors.emerald : EVColors.amber)
                                    .frame(width: 7, height: 7)
                                Text(updStatus.isEmpty ? "Opdateret" : "Opdatering klar")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(updStatus.isEmpty ? EVColors.emerald : EVColors.amber)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background((updStatus.isEmpty ? EVColors.emerald : EVColors.amber).opacity(0.15), in: Capsule())
                        }

                        if !updStatus.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(updVer.isEmpty ? "Softwareopdatering (\(updStatus))" : "Ny version: \(updVer) (\(updStatus))")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    if let dl = det?.swUpdateDownloadPct, dl > 0, dl < 100 {
                                        Text("Henter \(dl)%")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(Color(white: 0.65))
                                    } else if let inst = det?.swUpdateInstallPct, inst > 0 {
                                        Text("Installerer \(inst)%")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(EVColors.amber)
                                    }
                                }

                                Button {
                                    let isScheduled = updStatus.lowercased() == "scheduled"
                                    armOrRunUpdate {
                                        Task {
                                            await store.sendVehicleCommand(
                                                isScheduled ? "cancel_software_update" : "schedule_software_update",
                                                for: vehicle,
                                                params: isScheduled ? [:] : ["delay_sec": 120],
                                                sensitiveReason: isScheduled ? "Annullér softwareopdatering" : "Installér softwareopdatering på \(vehicle.name)",
                                                successLabel: isScheduled ? "Opdatering annulleret" : "Softwareopdatering startet"
                                            )
                                        }
                                    }
                                } label: {
                                    let isScheduled = updStatus.lowercased() == "scheduled"
                                    HStack {
                                        Image(systemName: armedUpdate ? "checkmark.circle.fill" : "arrow.down.circle.fill")
                                        Text(
                                            armedUpdate
                                                ? "Tryk igen for at bekræfte (\(armedSeconds)s)"
                                                : (isScheduled ? "Annullér planlagt opdatering" : "Installér softwareopdatering")
                                        )
                                        .font(.subheadline.weight(.bold))
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(armedUpdate ? EVColors.amber : EVColors.emerald, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(.black)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(12)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        if let url = officialTeslaNotesURL {
                            Link(destination: url) {
                                HStack(spacing: 10) {
                                    Image(systemName: "doc.text.magnifyingglass")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(EVColors.cyan)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Læs Teslas fulde versionsnoter for \(cleanCarVersion)")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                        Text("Åbner komplet gennemgang af alle nyheder i bilens firmware")
                                            .font(.caption)
                                            .foregroundStyle(Color(white: 0.55))
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Color(white: 0.45))
                                }
                                .padding(12)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }
                    .padding(16)
                    .background(Color(red: 0.125, green: 0.129, blue: 0.149), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    // 2. EV Ledger iOS & Server versionsnoter
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("EV Ledger iOS")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Text("Version \(appVersion)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(Color(white: 0.55))
                            }
                            Spacer()
                            Image(systemName: "sparkles")
                                .foregroundStyle(EVColors.emerald)
                        }

                        Divider().overlay(Color.white.opacity(0.1))

                        releaseNoteItem(
                            version: "1.0.11 — Versionsnoter & ren menuscroll",
                            points: [
                                "Fjernet fastlåst bil-baggrund bag menulisten ved scroll, så kun bilen i toppen vises rent.",
                                "Ny dedikeret Versionsnoter-skærm med bilens Tesla-firmware, opdateringsstatus og direkte link til Teslas firmware-noter."
                            ]
                        )

                        releaseNoteItem(
                            version: "1.0.9 – 1.0.10 — Engangs-klimaplan & lodret Betjening",
                            points: [
                                "Engangs-klimaplan (Klar kl., fx til dagen efter) og fast uge-forvarmning direkte under Klima med 2-vejs Home Assistant-synk.",
                                "Fuldskærms Betjening i 100 % lodret fugleperspektiv med Åbn frunk/bagklap, lås på glastaget, live dæktryk (bar) og Blink/Dyt/Fjernstart/Ventilere."
                            ]
                        )

                        releaseNoteItem(
                            version: "1.0.6 – 1.0.8 — Tesla Showroom, Ladekort & Live tilstande",
                            points: [
                                "Originalt mørkt Tesla-showroom med koksgrå Model 3, live Wall Connector ladestander, åbne døre/frunk/bagklap og kabinevarme-animation.",
                                "Dansk AFIR + Supercharger ladekort med over 7.100 ladestandere og live kr/kWh-priser samt Gæstemode og alle 4 Tesla-widgets."
                            ]
                        )
                    }
                    .padding(16)
                    .background(Color(red: 0.125, green: 0.129, blue: 0.149), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(16)
            }
            .background(Color(red: 0.067, green: 0.071, blue: 0.082).ignoresSafeArea())
            .navigationTitle("Versionsnoter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Luk") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func releaseNoteItem(version: String, points: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(version)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
            ForEach(points, id: \.self) { pt in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(EVColors.emerald)
                        .frame(width: 5, height: 5)
                        .padding(.top, 6)
                    Text(pt)
                        .font(.caption)
                        .foregroundStyle(Color(white: 0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
