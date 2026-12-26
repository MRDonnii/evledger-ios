import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Hjemmeskærm-widget visninger (Small / Medium / Large)

struct EVHomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EVWidgetEntry

    var body: some View {
        Group {
            if let v = entry.vehicle {
                let ch = entry.charger
                let activity = v.activity(charger: ch)
                let priceNow = entry.snapshot?.state.priceNow
                let currency = entry.snapshot?.state.currency ?? "DKK"

                switch family {
                case .systemSmall:
                    smallView(v: v, activity: activity, priceNow: priceNow, currency: currency)
                case .systemMedium:
                    mediumView(v: v, ch: ch, activity: activity, priceNow: priceNow, currency: currency)
                default:
                    largeView(v: v, ch: ch, activity: activity, priceNow: priceNow, currency: currency)
                }
            } else {
                unconfiguredView
            }
        }
        .foregroundStyle(.white)
        .widgetURL(URL(string: "evledger://overview"))
    }

    private var unconfiguredView: some View {
        VStack(spacing: 8) {
            Image(systemName: "bolt.car.fill")
                .font(.title2)
                .foregroundStyle(EVColors.emerald)
            Text("EV Ledger")
                .font(.headline)
            Text("Åbn appen for at forbinde")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Small

    private func smallView(v: EVVehicle, activity: EVVehicleActivity, priceNow: Double?, currency: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(v.name)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                Spacer()
                Button(intent: RefreshEVWidgetIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                EVBatteryRing(soc: v.displaySoc, targetSoc: nil, rangeKm: nil, isCharging: v.charging, size: 58, lineWidth: 5.5, showLabels: false)
                VStack(alignment: .leading, spacing: 2) {
                    if let km = v.rangeKm, km > 0 {
                        Text("\(Int(km.rounded())) km")
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                    }
                    Text("Mål \(v.displayTargetSoc)%")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 5) {
                Circle().fill(activity.tint).frame(width: 6, height: 6)
                Text(activity.shortLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(activity.tint)
                    .lineLimit(1)
                Spacer(minLength: 2)
                if let p = priceNow {
                    Text(EVFormat.shortPrice(p))
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
    }

    // MARK: - Medium

    private func mediumView(v: EVVehicle, ch: EVCharger?, activity: EVVehicleActivity, priceNow: Double?, currency: String) -> some View {
        let hourly = entry.snapshot?.prices?.hourlySlots(hours: 18) ?? []

        return HStack(spacing: 14) {
            // Venstre: bil + batteri + status
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(v.name)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                    Spacer()
                }

                HStack(spacing: 10) {
                    EVBatteryRing(soc: v.displaySoc, targetSoc: nil, rangeKm: nil, isCharging: v.charging, size: 60, lineWidth: 6, showLabels: false)
                    VStack(alignment: .leading, spacing: 2) {
                        if let km = v.rangeKm, km > 0 {
                            Text("\(Int(km.rounded())) km")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                        }
                        Text("Mål \(v.displayTargetSoc)% · \(v.readyBy)")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.65))
                        if let p = priceNow {
                            Text(EVFormat.price(p, currency: currency))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(EVColors.emerald)
                        }
                    }
                }

                Spacer(minLength: 0)

                HStack(spacing: 5) {
                    Circle().fill(activity.tint).frame(width: 6, height: 6)
                    Text(activity.shortLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(activity.tint)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Højre: minigraf + hurtige knapper
            VStack(alignment: .trailing, spacing: 8) {
                HStack(spacing: 6) {
                    Text("ELPRIS 18T")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Button(intent: RefreshEVWidgetIntent()) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .buttonStyle(.plain)
                }

                EVWidgetPriceBars(slots: hourly, blocks: v.blocks)
                    .frame(height: 52)

                HStack(spacing: 6) {
                    widgetPillButton(
                        title: "Smart",
                        active: v.chargeMode == "smart",
                        tint: EVColors.emerald,
                        intent: SetChargeModeIntent(vehicleID: v.id, mode: "smart")
                    )
                    widgetPillButton(
                        title: "Lad nu",
                        active: v.chargeMode == "now",
                        tint: EVColors.amber,
                        intent: SetChargeModeIntent(vehicleID: v.id, mode: "now")
                    )
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Large

    private func largeView(v: EVVehicle, ch: EVCharger?, activity: EVVehicleActivity, priceNow: Double?, currency: String) -> some View {
        let hourly = entry.snapshot?.prices?.hourlySlots(hours: 24) ?? []
        let climateOn = v.telemetry?.climateOn ?? false

        return VStack(alignment: .leading, spacing: 12) {
            // Top
            HStack(alignment: .center, spacing: 12) {
                EVBatteryRing(soc: v.displaySoc, targetSoc: v.displayTargetSoc, rangeKm: v.rangeKm, isCharging: v.charging, size: 78, lineWidth: 6.5)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(v.name)
                            .font(.headline.weight(.bold))
                            .lineLimit(1)
                        Spacer()
                        Button(intent: RefreshEVWidgetIntent()) {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 5) {
                        Circle().fill(activity.tint).frame(width: 7, height: 7)
                        Text(activity.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(activity.tint)
                            .lineLimit(1)
                    }

                    HStack(spacing: 10) {
                        if let p = priceNow {
                            Text("Nu: \(EVFormat.price(p, currency: currency))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        if let cost = v.plannedCost, v.plannedKwh > 0 {
                            Text("Plan: \(EVFormat.money(cost, currency: currency))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(EVColors.cyan)
                        }
                    }
                }
            }

            // 24t Elprisgraf
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("ELPRIS NÆSTE 24 TIMER")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    if let minSlot = hourly.min(by: { $0.price < $1.price }), let d = minSlot.startDate {
                        Text("Lavest kl. \(EVFormat.time(d)) · \(EVFormat.shortPrice(minSlot.price))")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(EVColors.emerald)
                    }
                }
                EVWidgetPriceBars(slots: hourly, blocks: v.blocks)
                    .frame(height: 82)
            }
            .padding(10)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            // Næste ladeblok / forklaring
            if let nextStart = EVJSON.parseDate(v.nextStart), let nextEnd = EVJSON.parseDate(v.nextEnd), !v.blocks.isEmpty {
                HStack {
                    Image(systemName: "clock.fill")
                        .foregroundStyle(EVColors.cyan)
                    Text("Planlagt: \(EVFormat.time(nextStart))–\(EVFormat.time(nextEnd)) (\(EVFormat.kwh(v.plannedKwh)))")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                }
            } else if let explain = ch?.statusExplain, !explain.isEmpty {
                Text(explain)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            // Interaktive bundknapper
            HStack(spacing: 8) {
                widgetPillButton(title: "Smart", active: v.chargeMode == "smart", tint: EVColors.emerald, intent: SetChargeModeIntent(vehicleID: v.id, mode: "smart"))
                widgetPillButton(title: "Lad nu", active: v.chargeMode == "now", tint: EVColors.amber, intent: SetChargeModeIntent(vehicleID: v.id, mode: "now"))
                widgetPillButton(title: "Pause", active: v.chargeMode == "pause", tint: EVColors.muted, intent: SetChargeModeIntent(vehicleID: v.id, mode: "pause"))
                if v.supportsCommands {
                    widgetPillButton(title: climateOn ? "Klima til" : "Klima", active: climateOn, tint: EVColors.cyan, intent: ToggleClimateIntent(vehicleID: v.id, turnOn: !climateOn))
                }
            }
        }
    }

    private func widgetPillButton<I: AppIntent>(title: String, active: Bool, tint: Color, intent: I) -> some View {
        Button(intent: intent) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 28)
                .foregroundStyle(active ? .white : .white.opacity(0.85))
                .background(active ? tint : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Kompakt søjlegraf uden tung overhead til WidgetKit.
struct EVWidgetPriceBars: View {
    let slots: [EVPriceSlot]
    let blocks: [EVPlanBlock]

    var body: some View {
        let prices = slots.map(\.price)
        let maxP = max(prices.max() ?? 1, 0.5)
        let plannedHours: Set<Date> = Set(blocks.flatMap { blk -> [Date] in
            guard let s = blk.startDate, let e = blk.endDate else { return [] }
            var out: [Date] = []
            var cur = Calendar.current.dateInterval(of: .hour, for: s)?.start ?? s
            while cur < e {
                out.append(cur)
                cur = Calendar.current.date(byAdding: .hour, value: 1, to: cur) ?? e
            }
            return out
        })

        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(slots) { slot in
                    let hFrac = max(0.10, min(1.0, slot.price / maxP))
                    let isPlanned = slot.startDate.map { plannedHours.contains($0) } ?? false
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(isPlanned ? EVColors.cyan : EVFormat.priceColor(slot.price, among: prices).opacity(slot.estimated ? 0.55 : 0.92))
                        .frame(height: max(4, geo.size.height * hFrac))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }
}

// MARK: - Låseskærm-widget visninger

struct EVLockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EVWidgetEntry

    var body: some View {
        let content = lockContent
        if EVSharedSettings.showOnLockScreen {
            content
        } else {
            content.privacySensitive()
        }
    }

    @ViewBuilder
    private var lockContent: some View {
        if let v = entry.vehicle {
            let activity = v.activity(charger: entry.charger)
            let priceNow = entry.snapshot?.state.priceNow

            switch family {
            case .accessoryCircular:
                Gauge(value: Double(v.displaySoc), in: 0...100) {
                    Image(systemName: v.charging ? "bolt.fill" : "car.side.fill")
                } currentValueLabel: {
                    Text("\(v.displaySoc)")
                        .font(.system(.body, design: .rounded).weight(.bold))
                }
                .gaugeStyle(.accessoryCircular)

            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: activity.symbol)
                            .font(.caption2.weight(.bold))
                        Text("\(v.name) · \(v.displaySoc)%")
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                    }
                    Text(activity.shortLabel)
                        .font(.caption2)
                        .lineLimit(1)
                    if let p = priceNow {
                        Text("El nu: \(EVFormat.price(p))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

            case .accessoryInline:
                if let p = priceNow {
                    Label("\(v.name) \(v.displaySoc)% · \(EVFormat.shortPrice(p))", systemImage: v.charging ? "bolt.fill" : "car.side.fill")
                } else {
                    Label("\(v.name) \(v.displaySoc)%", systemImage: v.charging ? "bolt.fill" : "car.side.fill")
                }

            default:
                Text("\(v.displaySoc)%")
            }
        } else {
            Label("EV Ledger", systemImage: "bolt.car.fill")
        }
    }
}
