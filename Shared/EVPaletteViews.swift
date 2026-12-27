import SwiftUI
import WidgetKit

// Visningerne til widget-paletten. Bygger på temaet og byggeklodserne i EVCarViews.

extension EVFormat {
    /// Prisen uden enhed: "1,18"
    static func amount(_ value: Double) -> String { String(shortPrice(value).dropLast(3)) }
}

// MARK: - Når der ikke er noget at vise

enum EVMissing {
    case signedOut, noConnection, noCar, noPrices

    var title: String {
        switch self {
        case .signedOut: "Ikke logget ind"
        case .noConnection: "Ingen tal endnu"
        case .noCar: "Ingen bil endnu"
        case .noPrices: "Ingen elpriser"
        }
    }

    var text: String {
        switch self {
        case .signedOut: "Åbn EV Ledger og log ind"
        case .noConnection: "Serveren kan ikke nås lige nu"
        case .noCar: "Tilføj en bil i EV Ledger"
        case .noPrices: "Der er ingen priser for denne time"
        }
    }

    var symbol: String {
        switch self {
        case .signedOut: "person.crop.circle.badge.questionmark"
        case .noConnection: "wifi.slash"
        case .noCar: "car.side.fill"
        case .noPrices: "bolt.slash.fill"
        }
    }
}

struct EVEmptyView: View {
    let missing: EVMissing
    let design: EVWidgetDesign

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: missing.symbol).font(.system(size: 26, weight: .light)).opacity(0.7)
            Spacer(minLength: 0)
            Text(missing.title).font(.evThin(22)).minimumScaleFactor(0.7).lineLimit(1)
            Text(missing.text).font(.evLabel(12)).opacity(0.75).lineLimit(2)
        }
        .foregroundStyle(EVTheme(design: design).ink)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Næste ladning

/// Det, "Næste ladning" siger: overskrift, stort tal og linjerne under
private struct EVChargeSummary {
    let data: EVCarWidgetData
    let now: Date

    var story: EVChargeStory { data.story }
    var windows: [EVChargeWindow] { EVChargeWindow.upcoming(data.blocks, now: now) }

    var title: String {
        switch story.phase {
        case .planned: data.overdue ? "Skulle lade nu" : "Næste ladning"
        case .charging: "Lader nu"
        case .finished: "Færdigladet"
        case .driving: "Ude at køre"
        case .fault: "Fejl på laderen"
        case .idle: story.isLow ? "Lavt batteri" : "Ingen ladning"
        }
    }

    /// Det store tal
    var big: String {
        switch story.phase {
        case .planned: story.start.map { EVFormat.time($0) } ?? "Venter"
        case .charging: story.end.map { EVFormat.time($0) } ?? "Lader"
        case .finished: "\(story.socText) %"
        default: "\(story.socText) %"
        }
    }

    var under: String {
        switch story.phase {
        case .planned:
            guard story.start != nil else { return "på billig strøm" }
            return story.end.map { story.hasGaps ? "færdig ca. \(EVFormat.time($0))" : "til \(EVFormat.time($0))" } ?? "ladestart"
        case .charging: return story.end == nil ? "mål \(story.target) %" : "færdig ca."
        case .finished: return story.end.map { "kl. \(EVFormat.time($0))" } ?? "på batteriet"
        case .driving: return "ladning ikke planlagt"
        case .fault: return "se i appen"
        case .idle: return "ikke planlagt"
        }
    }

    /// "14,2 kWh · 16,80 kr"
    var amounts: String {
        let kwh = story.kwh.map { EVFormat.kwh($0) }
        let money = story.cost.map { EVFormat.money($0, currency: story.currency) }
        switch story.phase {
        case .planned, .finished:
            let line = [kwh, money].compactMap { $0 }.joined(separator: " · ")
            return line.isEmpty ? "Mål \(story.target) %" : line
        case .charging:
            return kwh.map { "\($0) ladet" } ?? "\(story.socText) % nu"
        default:
            return data.priceNow.map { "Strøm \(EVFormat.shortPrice($0)) nu" } ?? "Mål \(story.target) %"
        }
    }

    /// Nederste linje: hvornår tallene er fra, ellers det næste man vil vide
    var footer: String {
        if let since = data.staleSince { return EVFormat.seenCapital(since) }
        switch story.phase {
        case .charging:
            if let money = story.cost.map({ EVFormat.money($0, currency: story.currency) }) { return "Resten ca. \(money)" }
            return "\(story.socText) % · mål \(story.target) %"
        case .planned: return "\(story.socText) % → \(story.target) %"
        case .finished: return data.rangeText ?? "Mål \(story.target) %"
        default: return data.costText ?? data.rangeText ?? ""
        }
    }

    /// Kun når der lades: restladetiden, der selv tæller ned på telefonen
    var countdown: Text? {
        guard story.phase == .charging, data.staleSince == nil, let end = story.end, end > now else { return nil }
        return Text(timerInterval: now...end, countsDown: true)
    }
}

private struct EVChargeHeadline: View {
    let summary: EVChargeSummary
    let size: CGFloat
    /// Skriv "færdig om 1:36" under tallet i stedet for "færdig ca."
    var counting = false

    var body: some View {
        let theme = summary.data.theme
        VStack(alignment: .leading, spacing: 0) {
            Text(summary.title).font(.evLabel(13)).foregroundStyle(theme.accent(summary.story))
            Text(summary.big).font(.evThin(size)).tracking(-size * 0.04).monospacedDigit()
                .minimumScaleFactor(0.6)
            if counting, let countdown = summary.countdown {
                HStack(spacing: 4) { Text("færdig om"); countdown.monospacedDigit() }.font(.evLabel(13)).opacity(0.75)
            } else {
                Text(summary.under).font(.evLabel(13)).opacity(0.75)
            }
        }
    }
}

struct EVNextChargeSmallView: View {
    let data: EVCarWidgetData
    let now: Date

    var body: some View {
        let summary = EVChargeSummary(data: data, now: now)
        let theme = data.theme
        VStack(alignment: .leading, spacing: 0) {
            EVChargeHeadline(summary: summary, size: 46, counting: true)
            Spacer(minLength: 4)
            Text(summary.amounts).font(.evLabel(12))
            Text(summary.footer).font(.evLabel(11)).opacity(0.65).padding(.top, 2)
            EVChargeBar(story: data.story, accent: theme.accent(data.story), ink: theme.ink, design: data.design).padding(.top, 8)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(theme.ink)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct EVNextChargeMediumView: View {
    let data: EVCarWidgetData
    let now: Date

    var body: some View {
        let summary = EVChargeSummary(data: data, now: now)
        let theme = data.theme
        let accent = theme.accent(data.story)
        GeometryReader { geo in
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    EVChargeHeadline(summary: summary, size: 48)
                    Spacer(minLength: 2)
                    Text(summary.amounts).font(.evLabel(12))
                    Text(summary.footer).font(.evLabel(11)).opacity(0.65).padding(.top, 2)
                }
                .frame(width: geo.size.width * 0.4, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(data.name)
                        Spacer(minLength: 4)
                        if let countdown = summary.countdown {
                            // Uden fast bredde skubber nedtællingen sig selv ud til venstre
                            HStack(spacing: 2) {
                                Text("om")
                                countdown.monospacedDigit().multilineTextAlignment(.trailing).frame(width: 50)
                            }
                        } else {
                            Text("Klar til \(data.readyBy)").opacity(0.7)
                        }
                    }
                    .font(.evLabel(12))
                    detail(summary, accent: accent)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(theme.ink)
        .padding(16)
    }

    /// Planens pauser skrives ud. Ellers bilen, og priserne med ladetimerne markeret.
    @ViewBuilder
    private func detail(_ summary: EVChargeSummary, accent: Color) -> some View {
        let windows = summary.windows
        if windows.count > 1 {
            VStack(spacing: 3) {
                ForEach(windows.prefix(3)) { window in
                    HStack {
                        Circle().fill(accent).frame(width: 6, height: 6).widgetAccentable()
                        Text(window.text).monospacedDigit()
                        Spacer(minLength: 4)
                        Text(EVFormat.kwh(window.kwh)).opacity(0.65)
                    }
                }
                if windows.count > 3 {
                    Text("+ \(windows.count - 3) perioder mere").opacity(0.65).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.evLabel(12))
            .padding(.top, 8)
            Spacer(minLength: 4)
            EVPriceBars(slots: data.slots, blocks: data.blocks, ink: data.theme.ink, accent: accent).frame(height: 34)
        } else {
            EVCarImage(story: data.story, design: data.design)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 4)
            if data.slots.isEmpty {
                EVChargeBar(story: data.story, accent: accent, ink: data.theme.ink, design: data.design)
            } else {
                EVPriceBars(slots: data.slots, blocks: data.blocks, ink: data.theme.ink, accent: accent).frame(height: 34)
            }
        }
    }
}

// MARK: - Elpriser

/// Stort pristal med enhed
private struct EVBigPrice: View {
    let value: Double
    let unit: String
    let size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(EVFormat.amount(value)).font(.evThin(size)).tracking(-size * 0.04).monospacedDigit()
            Text(unit).font(.evLabel(12)).opacity(0.7)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// Søjlerne med klokkeslæt under
private struct EVHourChart: View {
    let outlook: EVPriceOutlook
    let slots: [EVPriceSlot]
    let every: Int

    var body: some View {
        let theme = EVTheme(design: outlook.design)
        VStack(spacing: 4) {
            EVPriceBars(slots: slots, blocks: outlook.car?.blocks ?? [], ink: theme.ink,
                        accent: outlook.car.map { theme.accent($0.story) } ?? theme.ink)
            HStack(spacing: 0) {
                ForEach(Array(stride(from: 0, to: slots.count, by: every)), id: \.self) { i in
                    Text(slots[i].startDate.map { EVFormat.hour($0) } ?? "")
                        .fixedSize()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                // Sidste gruppe kan være kortere: hold tallene ud for deres søjler
                if slots.count % every != 0 {
                    ForEach(0..<(every - slots.count % every), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
            .font(.evLabel(10))
            .opacity(0.65)
        }
    }
}

struct EVPriceSmallView: View {
    let outlook: EVPriceOutlook

    var body: some View {
        let theme = EVTheme(design: outlook.design)
        VStack(alignment: .leading, spacing: 0) {
            Text(outlook.staleSince.map { EVFormat.seenCapital($0) } ?? "Elpris nu").font(.evLabel(12)).opacity(0.75)
            EVBigPrice(value: outlook.priceNow, unit: "kr", size: 46)
            EVHourChart(outlook: outlook, slots: Array(outlook.slots.prefix(12)), every: 4)
                .padding(.top, 4)
            if let low = outlook.cheapest, let at = low.startDate {
                Text("Billigst \(EVFormat.time(at)) · \(EVFormat.amount(low.price))")
                    .font(.evLabel(12)).padding(.top, 6)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(theme.ink)
        .padding(14)
    }
}

/// "Billigst 03:00   0,88"
private struct EVExtremeRow: View {
    let title: String
    let slot: EVPriceSlot?

    var body: some View {
        if let slot, let at = slot.startDate {
            HStack(spacing: 8) {
                Text(title).opacity(0.65)
                Text(EVFormat.time(at)).monospacedDigit()
                Text(EVFormat.shortPrice(slot.price)).monospacedDigit().frame(minWidth: 52, alignment: .trailing)
            }
            .font(.evLabel(12))
            .fixedSize()
        }
    }
}

private struct EVPriceHeader: View {
    let outlook: EVPriceOutlook
    let size: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(outlook.staleSince.map { "Elpris · \(EVFormat.seen($0))" } ?? "Elpris nu").font(.evLabel(12)).opacity(0.75)
                EVBigPrice(value: outlook.priceNow, unit: outlook.unit, size: size)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 5) {
                EVExtremeRow(title: "Billigst", slot: outlook.cheapest)
                EVExtremeRow(title: "Dyrest", slot: outlook.dearest)
            }
            .padding(.top, 8)
        }
    }
}

struct EVPriceMediumView: View {
    let outlook: EVPriceOutlook

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            EVPriceHeader(outlook: outlook, size: 38)
            EVHourChart(outlook: outlook, slots: outlook.slots, every: 4)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(EVTheme(design: outlook.design).ink)
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
    }
}

struct EVPriceLargeView: View {
    let outlook: EVPriceOutlook
    let now: Date

    var body: some View {
        let theme = EVTheme(design: outlook.design)
        VStack(alignment: .leading, spacing: 0) {
            EVPriceHeader(outlook: outlook, size: 50)
            EVHourChart(outlook: outlook, slots: outlook.slots, every: 4)
                .padding(.top, 10)
            Text("Billigste timer").font(.evLabel(12)).opacity(0.65).padding(.top, 14)
            HStack(spacing: 8) {
                ForEach(outlook.cheapestHours(3)) { slot in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(slot.startDate.map { EVFormat.time($0) } ?? "–").font(.evThin(26)).monospacedDigit()
                        Text(EVFormat.shortPrice(slot.price)).font(.evLabel(12)).opacity(0.75)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(theme.ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(.top, 5)
            charge(theme).padding(.top, 14)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(theme.ink)
        .padding(16)
    }

    @ViewBuilder
    private func charge(_ theme: EVTheme) -> some View {
        if let car = outlook.car {
            let story = car.story
            let windows = EVChargeWindow.upcoming(car.blocks, now: now)
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: story.symbol).font(.system(size: 20))
                    .foregroundStyle(theme.accent(story)).widgetAccentable()
                VStack(alignment: .leading, spacing: 1) {
                    Text(chargeTitle(car)).font(.evLabel(13))
                    Text(chargeDetail(car, windows: windows)).font(.evLabel(12)).opacity(0.7)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func chargeTitle(_ car: EVCarWidgetData) -> String {
        car.story.sentence(name: car.name, overdue: car.overdue)
    }

    private func chargeDetail(_ car: EVCarWidgetData, windows: [EVChargeWindow]) -> String {
        let story = car.story
        guard story.isChargeEvent else { return "Ingen planlagt ladning · \(story.socText) %" }
        var parts = windows.prefix(2).map(\.text)
        if windows.count > 2 { parts.append("+\(windows.count - 2)") }
        if story.phase == .planned, let cost = story.cost { parts.append(EVFormat.money(cost, currency: story.currency)) }
        return parts.isEmpty ? car.timeText : parts.joined(separator: " · ")
    }
}

// MARK: - Rækkevidde

struct EVRangeSmallView: View {
    let data: EVCarWidgetData

    var body: some View {
        let story = data.story
        let theme = data.theme
        let accent = theme.accent(story)
        let range = data.rangeText.map { String($0.dropLast(3)) }
        VStack(alignment: .leading, spacing: 0) {
            Text(data.staleSince.map { EVFormat.seenCapital($0) } ?? "Rækkevidde").font(.evLabel(12)).opacity(0.75)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(range ?? "–").font(.evThin(58)).tracking(-2.5).monospacedDigit()
                Text("km").font(.evThin(22))
            }
            .minimumScaleFactor(0.6)
            EVCarImage(story: story, design: data.design)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 2)
            HStack {
                Text("\(story.socText) %").font(.evLabel(13)).monospacedDigit()
                Spacer(minLength: 4)
                Text(data.overdue ? "Skulle lade nu" : short(story)).font(.evLabel(11)).foregroundStyle(accent)
            }
            EVChargeBar(story: story, accent: accent, ink: theme.ink, design: data.design).padding(.top, 6)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(theme.ink)
        .padding(14)
    }

    private func short(_ story: EVChargeStory) -> String {
        switch story.phase {
        case .planned: story.start.map { "Lader \(EVFormat.time($0))" } ?? "Venter"
        case .charging: "Lader"
        default: story.headline
        }
    }
}

// MARK: - Alle biler

/// Status på én linje, kort nok til en smal spalte
private func evShortStatus(_ car: EVCarWidgetData) -> String {
    if car.overdue { return "Skulle lade nu" }
    let story = car.story
    switch story.phase {
    case .planned: return story.start.map { "Lader \(EVFormat.time($0))" } ?? "Venter"
    case .charging: return story.end.map { "Færdig \(EVFormat.time($0))" } ?? "Lader"
    default: return story.headline
    }
}

private func evStaleText(_ cars: [EVCarWidgetData]) -> String? {
    cars.first?.staleSince.map { EVFormat.seenCapital($0) }
}

struct EVAllCarsMediumView: View {
    let cars: [EVCarWidgetData]
    let design: EVWidgetDesign

    var body: some View {
        let theme = EVTheme(design: design)
        // Er der ikke plads til alle, kommer dem, der lader eller skal i gang, først
        let ordered = cars.count > 3 ? cars.filter { $0.story.isChargeEvent } + cars.filter { !$0.story.isChargeEvent } : cars
        let shown = Array(ordered.prefix(3))
        Group {
            if let only = shown.first, shown.count == 1 {
                single(only)
            } else {
                VStack(spacing: 4) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(Array(shown.enumerated()), id: \.offset) { _, car in column(car, count: shown.count) }
                    }
                    if let note { Text(note).font(.evLabel(10)).opacity(0.65) }
                }
                .padding(EdgeInsets(top: 10, leading: 16, bottom: 12, trailing: 16))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(theme.ink)
    }

    private var note: String? {
        let more = cars.count > 3 ? "+ \(cars.count - 3) flere i appen" : nil
        let line = [evStaleText(cars), more].compactMap { $0 }.joined(separator: " · ")
        return line.isEmpty ? nil : line
    }

    private func column(_ car: EVCarWidgetData, count: Int) -> some View {
        let theme = car.theme
        let accent = theme.accent(car.story)
        return VStack(alignment: .leading, spacing: 0) {
            Text(car.name).font(.evLabel(12)).opacity(0.75)
            EVThinPercent(text: car.story.socText, size: count == 2 ? 40 : 34)
            EVCarImage(story: car.story, design: design)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 2)
            Text(evShortStatus(car)).font(.evLabel(12)).foregroundStyle(accent)
            EVChargeBar(story: car.story, accent: accent, ink: theme.ink, design: design).padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func single(_ car: EVCarWidgetData) -> some View {
        let theme = car.theme
        let accent = theme.accent(car.story)
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(car.name).font(.evLabel(13)).opacity(0.75)
                    EVThinPercent(text: car.story.socText, size: 56)
                    Text(evShortStatus(car)).font(.evLabel(13)).foregroundStyle(accent)
                    Text(car.caption).font(.evLabel(12)).opacity(0.75)
                }
                .frame(width: 122, alignment: .leading)
                EVCarImage(story: car.story, design: design)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            EVChargeBar(story: car.story, accent: accent, ink: theme.ink, design: design).padding(.top, 8)
        }
        .padding(EdgeInsets(top: 12, leading: 17, bottom: 15, trailing: 17))
    }
}

struct EVAllCarsLargeView: View {
    let cars: [EVCarWidgetData]
    let design: EVWidgetDesign

    var body: some View {
        let theme = EVTheme(design: design)
        // Flere end tre biler: tætte rækker
        let shown = Array(cars.prefix(cars.count > 5 ? 4 : 5))
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(cars.count == 1 ? "Din bil" : "Alle biler").font(.evLabel(13))
                Spacer()
                Text(evStaleText(cars) ?? "").font(.evLabel(12)).opacity(0.7)
            }
            if let only = shown.first, shown.count == 1 {
                single(only)
            } else {
                ForEach(Array(shown.enumerated()), id: \.offset) { index, car in
                    if index > 0 { Rectangle().fill(theme.ink.opacity(0.14)).frame(height: 1) }
                    row(car, count: shown.count).frame(maxHeight: .infinity)
                }
            }
            if cars.count > shown.count {
                Text("+ \(cars.count - shown.count) flere i appen").font(.evLabel(11)).opacity(0.65)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(theme.ink)
        .padding(16)
    }

    private func row(_ car: EVCarWidgetData, count: Int) -> some View {
        let theme = car.theme
        let accent = theme.accent(car.story)
        let tight = count > 3
        return HStack(spacing: 12) {
            // Symbolet for andre mærker fylder mere end studiebillederne
            EVCarImage(story: car.story, design: design)
                .padding(car.story.isTesla || tight ? 0 : 12)
                .frame(width: tight ? 72 : (count == 2 ? 140 : 118))
                .frame(maxHeight: .infinity)
                .padding(.vertical, 4)
            VStack(alignment: .leading, spacing: tight ? 1 : 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(car.name).font(.evLabel(14))
                    Spacer(minLength: 4)
                    EVThinPercent(text: car.story.socText, size: tight ? 24 : (count == 2 ? 44 : 34))
                }
                HStack {
                    Text(evShortStatus(car)).foregroundStyle(accent)
                    Spacer(minLength: 4)
                    Text(car.rangeText ?? "").opacity(0.7)
                }
                .font(.evLabel(12))
                EVChargeBar(story: car.story, accent: accent, ink: theme.ink, design: design).padding(.top, tight ? 2 : 4)
            }
        }
    }

    private func single(_ car: EVCarWidgetData) -> some View {
        let theme = car.theme
        let accent = theme.accent(car.story)
        return VStack(alignment: .leading, spacing: 0) {
            Text(car.name).font(.evThin(24)).padding(.top, 6)
            Text(evShortStatus(car)).font(.evLabel(14)).foregroundStyle(accent)
            EVCarImage(story: car.story, design: design)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 8)
            HStack(alignment: .lastTextBaseline) {
                EVThinPercent(text: car.story.socText, size: 72)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(car.rangeText ?? "").font(.evThin(28))
                    Text("Mål \(car.story.target) % · klar til \(car.readyBy)").font(.evLabel(12)).opacity(0.7)
                }
            }
            EVChargeBar(story: car.story, accent: accent, ink: theme.ink, height: 5, design: design).padding(.top, 8)
        }
    }
}

// MARK: - Elpris på låseskærmen (iOS tegner i én farve)

struct EVPriceCircularView: View {
    let outlook: EVPriceOutlook

    var body: some View {
        // Ringen viser, hvor prisen ligger mellem døgnets laveste og højeste
        Gauge(value: outlook.level) {
            Image(systemName: outlook.staleSince == nil ? "bolt.fill" : "clock.fill")
        } currentValueLabel: {
            Text(EVFormat.amount(outlook.priceNow)).font(.system(size: 17, weight: .semibold)).monospacedDigit()
                .minimumScaleFactor(0.6)
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel("Elpris nu \(EVFormat.shortPrice(outlook.priceNow))")
    }
}

struct EVPriceRectangularView: View {
    let outlook: EVPriceOutlook

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(EVFormat.amount(outlook.priceNow)).font(.evThin(24)).monospacedDigit()
                Text("kr nu").font(.system(size: 13, weight: .semibold))
            }
            Text(detail).font(.system(size: 12, weight: .medium)).opacity(0.8)
            EVPriceBars(slots: Array(outlook.slots.prefix(24)), blocks: outlook.car?.blocks ?? [], ink: .white, accent: .white)
                .frame(maxHeight: .infinity)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        if let since = outlook.staleSince { return EVFormat.seenCapital(since) }
        guard let low = outlook.cheapest, let at = low.startDate else { return outlook.levelText }
        return "Billigst \(EVFormat.time(at)) · \(EVFormat.shortPrice(low.price))"
    }
}

struct EVPriceInlineView: View {
    let outlook: EVPriceOutlook

    var body: some View {
        Label(text, systemImage: "bolt.fill")
    }

    var text: String {
        let now = "\(EVFormat.shortPrice(outlook.priceNow)) nu"
        if let since = outlook.staleSince { return "\(now) · \(EVFormat.seen(since))" }
        guard let at = outlook.cheapest?.startDate else { return now }
        return "\(now) · billigst \(EVFormat.hour(at))"
    }
}
