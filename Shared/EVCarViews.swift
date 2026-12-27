import SwiftUI
import WidgetKit

// MARK: - De to designs

/// Farver og flader for et design. Tilstanden giver accentfarven: blå = sat til at lade, grøn = lader.
struct EVTheme {
    let design: EVWidgetDesign

    var ink: Color { design == .garage ? .white : Color(evHex: 0x15171A) }

    func accent(_ story: EVChargeStory) -> Color {
        let dark = design == .garage
        switch story.mood {
        case .planned: return Color(evHex: dark ? 0x4AA3FF : 0x1F6FD6)
        case .charging: return Color(evHex: dark ? 0x35D76B : 0x16803C)
        case .alert: return Color(evHex: dark ? 0xFF6B5E : 0xC8281C)
        case .calm: return ink
        }
    }

    /// Showroom: det store tal på væggen bag bilen
    func wall(_ story: EVChargeStory) -> Color {
        switch story.mood {
        case .planned: Color(evHex: 0xA3BDE0)
        case .charging: Color(evHex: 0x84CB9C)
        case .alert: Color(evHex: 0xEBA49C)
        case .calm: Color(evHex: 0xB9BFC8)
        }
    }

    /// Hovedfarven, til flader hvor iOS kun tager én farve
    var paper: Color { Color(evHex: design == .garage ? 0x17181B : 0xF1F3F5) }
}

extension Color {
    init(evHex hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Rummet bag bilen. `spot` er dér, bilen står.
struct EVRoomBackground: View {
    let design: EVWidgetDesign
    var spot = UnitPoint(x: 0.6, y: 0.55)
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        // Tonede og gennemsigtige widgets har ingen baggrund: her ville rummet blive en massiv flade
        if renderingMode == .fullColor { room }
    }

    @ViewBuilder
    private var room: some View {
        switch design {
        case .garage:
            ZStack {
                LinearGradient(stops: [
                    .init(color: Color(evHex: 0x17181B), location: 0),
                    .init(color: Color(evHex: 0x26282C), location: 0.62),
                    .init(color: Color(evHex: 0x0F1012), location: 0.63),
                    .init(color: Color(evHex: 0x1C1D20), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                EllipticalGradient(stops: [
                    .init(color: Color(evHex: 0x8B9199), location: 0),
                    .init(color: Color(evHex: 0x4A4E55, opacity: 0.9), location: 0.42),
                    .init(color: Color(evHex: 0x26282C, opacity: 0), location: 1),
                ], center: spot, startRadiusFraction: 0, endRadiusFraction: 0.62)
            }
        case .showroom:
            ZStack {
                LinearGradient(stops: [
                    .init(color: Color(evHex: 0xFBFCFD), location: 0),
                    .init(color: Color(evHex: 0xDFE2E6), location: 0.72),
                    .init(color: Color(evHex: 0xEDEFF1), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                EllipticalGradient(
                    colors: [Color(evHex: 0xB2B7BF, opacity: 0.8), Color(evHex: 0xDFE2E6, opacity: 0)],
                    center: UnitPoint(x: spot.x, y: 0.88), startRadiusFraction: 0, endRadiusFraction: 0.45
                )
            }
        }
    }
}

extension Color {
    init(evHex hex: UInt32, opacity: Double) {
        self = Color(evHex: hex).opacity(opacity)
    }
}

/// Bilen. Teslaer har studiebilleder, ved laderen når den er i gang. Andre biler vises som symbol.
struct EVCarImage: View {
    enum Size { case full, card, mini }

    let story: EVChargeStory
    let design: EVWidgetDesign
    var size: Size = .full
    var assumeStarted = false

    var body: some View {
        if story.isTesla {
            picture
                .shadow(color: .black.opacity(size == .mini ? 0 : (design == .garage ? 0.6 : 0.3)), radius: 5, y: 5)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "car.side.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(size == .mini ? .white : EVTheme(design: design).ink.opacity(0.8))
                .padding(size == .mini ? 0 : 10)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var picture: some View {
        let image = Image(name).resizable()
        if #available(iOS 18.0, *) {
            // Bilen beholder sine farver i tonede og gennemsigtige widgets
            image.widgetAccentedRenderingMode(.fullColor).scaledToFit()
        } else {
            image.scaledToFit()
        }
    }

    private var name: String {
        let plugged = story.phase == .charging || story.phase == .finished || (assumeStarted && story.phase == .planned)
        let base = plugged ? "car_charging" : "car_front"
        switch size {
        case .full: return base
        // Låseskærm og Dynamic Island viser ikke billeder, der er større end pladsen
        case .card: return base + "_card"
        case .mini: return base + "_mini"
        }
    }
}

// MARK: - Byggesten

extension Font {
    static func evLabel(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    static func evThin(_ size: CGFloat) -> Font { .system(size: size, weight: .light) }
}

/// Stort, tyndt procenttal
struct EVThinPercent: View {
    let text: String
    let size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.08) {
            Text(text).font(.evThin(size)).tracking(-size * 0.04)
            Text("%").font(.evThin(size * 0.42))
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Batteri \(text) procent")
    }
}

/// Tallet på væggen i Showroom
struct EVWallNumber: View {
    let story: EVChargeStory
    let size: CGFloat

    var body: some View {
        Text(story.socText)
            .font(.system(size: fitted, weight: .semibold))
            .tracking(-fitted * 0.07)
            .foregroundStyle(EVTheme(design: .showroom).wall(story))
            .lineLimit(1)
            .fixedSize()
            // Skriftens egen luft over og under tallet
            .padding(.vertical, -fitted * 0.18)
            .accessibilityLabel("Batteri \(story.socText) procent")
    }

    /// 100 fylder tre cifre
    private var fitted: CGFloat { story.socText.count > 2 ? size * 0.8 : size }
}

/// Batteriet som en streg med mærke ved målet
struct EVChargeBar: View {
    let story: EVChargeStory
    let accent: Color
    let ink: Color
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            let level = CGFloat(min(100, max(0, story.soc ?? 0))) / 100
            let goal = CGFloat(min(100, max(0, story.target))) / 100
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.18))
                Capsule().fill(accent).frame(width: geo.size.width * level).widgetAccentable()
            }
            .overlay(alignment: .leading) {
                if story.isChargeEvent {
                    Capsule().fill(ink)
                        .frame(width: 2, height: height + 6)
                        .offset(x: geo.size.width * goal - 2)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Elpriser

/// Én søjle pr. time. Timerne, bilen lader i, har tilstandens farve.
struct EVPriceBars: View {
    let slots: [EVPriceSlot]
    let blocks: [EVPlanBlock]
    let ink: Color
    let accent: Color

    var body: some View {
        let top = max(slots.map(\.price).max() ?? 1, 0.5)
        let planned = blocks.compactMap { b in b.startDate.flatMap { s in b.endDate.map { (s, $0) } } }
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(slots) { slot in
                let on = Self.isPlanned(slot, planned)
                GeometryReader { geo in
                    Capsule()
                        .fill(on ? accent : ink.opacity(slot.estimated ? 0.16 : 0.28))
                        .frame(width: max(2, geo.size.width - 3),
                               height: max(4, geo.size.height * CGFloat(min(1, max(0.06, slot.price / top)))))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// Timen tæller med, når bilen lader mindst en fjerdedel af den.
    static func isPlanned(_ slot: EVPriceSlot, _ planned: [(Date, Date)]) -> Bool {
        guard let s = slot.startDate else { return false }
        let e = slot.endDate ?? s.addingTimeInterval(3600)
        return planned.contains { min(e, $0.1).timeIntervalSince(max(s, $0.0)) >= 15 * 60 }
    }
}

// MARK: - Hjemmeskærm

/// Alt det, widgetterne skal bruge. Ingen knapper: et tryk åbner appen.
struct EVCarWidgetData {
    let name: String
    let story: EVChargeStory
    let design: EVWidgetDesign
    let rangeKm: Double?
    let readyBy: String
    let priceNow: Double?
    let slots: [EVPriceSlot]
    let blocks: [EVPlanBlock]
    /// Sat, når tallene er gamle, fordi serveren ikke er spurgt for nylig
    let staleSince: Date?
    /// Planens start er passeret, uden at serveren har bekræftet, at bilen lader
    var overdue = false

    var theme: EVTheme { EVTheme(design: design) }
    var rangeText: String? { rangeKm.flatMap { $0 > 0 ? EVFormat.km($0) : nil } }
    var status: String { overdue ? "Skulle lade nu" : story.headline }

    /// Rækkevidde, eller hvornår tallene er fra, når de er gamle
    var caption: String {
        staleSince.map { EVFormat.seenCapital($0) } ?? rangeText ?? "Mål \(story.target) %"
    }

    /// Tidspunktet, der betyder mest lige nu
    var timeText: String {
        switch story.phase {
        case .planned: story.windowText ?? "Venter"
        case .charging: story.end.map { "Færdig \(EVFormat.time($0))" } ?? "Lader"
        case .finished: story.kwh.map { "\(EVFormat.kwh($0)) ladet" } ?? "Færdig"
        default: priceNow.map { "\(EVFormat.shortPrice($0)) nu" } ?? "–"
        }
    }

    var priceText: String? { priceNow.map { "\(EVFormat.shortPrice($0)) nu" } }

    var costText: String? {
        guard let cost = story.cost else { return cheapestText }
        let money = EVFormat.money(cost, currency: story.currency)
        switch story.phase {
        case .planned, .finished: return "I alt \(money)"
        case .charging: return "Resten ca. \(money)"
        default: return cheapestText
        }
    }

    private var cheapestText: String? {
        guard let low = slots.min(by: { $0.price < $1.price }), let at = low.startDate else { return nil }
        return "Billigst kl. \(EVFormat.time(at))"
    }
}

struct EVCarSmallView: View {
    let data: EVCarWidgetData

    var body: some View {
        let story = data.story
        let theme = data.theme
        let accent = theme.accent(story)
        GeometryReader { geo in
            switch data.design {
            case .garage:
                ZStack(alignment: .topLeading) {
                    EVCarImage(story: story, design: .garage)
                        .frame(width: geo.size.width * 0.84)
                        .position(x: geo.size.width * 0.57, y: geo.size.height * 0.56)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            EVThinPercent(text: story.socText, size: 38)
                            Spacer(minLength: 2)
                            Text(data.caption).font(.evLabel(11)).opacity(0.8).padding(.top, 6)
                        }
                        Spacer(minLength: 0)
                        Text(data.status).font(.evLabel(12)).foregroundStyle(accent)
                        EVChargeBar(story: story, accent: accent, ink: theme.ink).padding(.top, 6)
                    }
                    .padding(EdgeInsets(top: 10, leading: 14, bottom: 14, trailing: 14))
                }
            case .showroom:
                ZStack(alignment: .topLeading) {
                    EVWallNumber(story: story, size: geo.size.width * 0.58)
                        .padding(.leading, 13)
                        .padding(.top, 38)
                    EVCarImage(story: story, design: .showroom)
                        .frame(width: geo.size.width * 0.68)
                        .position(x: geo.size.width * 0.62, y: geo.size.height * 0.65)
                    VStack(alignment: .leading) {
                        Text(data.status).font(.evLabel(12)).foregroundStyle(accent)
                        Spacer(minLength: 0)
                        Text(data.caption).font(.evLabel(12))
                    }
                    .padding(EdgeInsets(top: 13, leading: 14, bottom: 13, trailing: 14))
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(theme.ink)
    }
}

struct EVCarMediumView: View {
    let data: EVCarWidgetData

    var body: some View {
        let story = data.story
        let theme = data.theme
        let accent = theme.accent(story)
        GeometryReader { geo in
            switch data.design {
            case .garage:
                ZStack(alignment: .topLeading) {
                    EVCarImage(story: story, design: .garage)
                        .frame(width: geo.size.width * 0.54)
                        .position(x: geo.size.width * 0.69, y: geo.size.height * 0.47)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(data.status).font(.evLabel(13)).foregroundStyle(accent)
                        EVThinPercent(text: story.socText, size: 56)
                        Text(data.caption).font(.evLabel(12)).opacity(0.8)
                        Spacer(minLength: 0)
                        HStack {
                            Text(data.timeText)
                            Spacer(minLength: 6)
                            Text(data.costText ?? data.priceText ?? "").opacity(0.8)
                        }
                        .font(.evLabel(12))
                        EVChargeBar(story: story, accent: accent, ink: theme.ink).padding(.top, 7)
                    }
                    .padding(EdgeInsets(top: 13, leading: 17, bottom: 15, trailing: 17))
                }
            case .showroom:
                ZStack(alignment: .topLeading) {
                    EVWallNumber(story: story, size: geo.size.height * 0.82)
                        .position(x: geo.size.width * 0.68, y: geo.size.height * 0.4)
                    EVCarImage(story: story, design: .showroom)
                        .frame(width: geo.size.width * 0.48)
                        .position(x: geo.size.width * 0.74, y: geo.size.height * 0.69)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(data.status).font(.evLabel(13)).foregroundStyle(accent)
                        EVBigTime(data: data, size: 38)
                        Spacer(minLength: 0)
                        Text(data.caption).font(.evLabel(12))
                        Text(data.costText ?? data.priceText ?? "").font(.evLabel(12)).opacity(0.65)
                    }
                    .frame(width: geo.size.width * 0.44, alignment: .leading)
                    .padding(EdgeInsets(top: 13, leading: 17, bottom: 14, trailing: 0))
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(theme.ink)
    }
}

/// Klokkeslættet med stort og forklaringen under
struct EVBigTime: View {
    let data: EVCarWidgetData
    let size: CGFloat

    var body: some View {
        let (big, small) = parts
        VStack(alignment: .leading, spacing: 0) {
            Text(big).font(.evThin(size)).tracking(-size * 0.03).monospacedDigit()
            Text(small).font(.evLabel(12)).opacity(0.65)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private var parts: (String, String) {
        let story = data.story
        switch story.phase {
        case .planned:
            guard let start = story.start else { return ("Venter", "på billig strøm") }
            return (EVFormat.time(start), story.end.map { story.hasGaps ? "færdig ca. \(EVFormat.time($0))" : "til \(EVFormat.time($0))" } ?? "ladestart")
        case .charging:
            return story.end.map { (EVFormat.time($0), "færdig") } ?? ("Lader", "mål \(story.target) %")
        case .finished:
            return story.kwh.map { (EVFormat.kwh($0), "ladet") } ?? ("Færdig", "mål \(story.target) %")
        default:
            return (data.priceNow.map { EVFormat.shortPrice($0) } ?? "–", "elpris nu")
        }
    }
}

/// Bilen og procenten: øverste halvdel af den store, venstre side af den ekstra store
struct EVCarHero: View {
    let data: EVCarWidgetData

    var body: some View {
        let story = data.story
        let theme = data.theme
        let accent = theme.accent(story)
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let carWidth = min(w * (data.design == .garage ? 0.62 : 0.56), h * 1.2)
            ZStack(alignment: .topLeading) {
                EVRoomBackground(design: data.design, spot: UnitPoint(x: 0.6, y: 0.6))
                switch data.design {
                case .garage:
                    EVCarImage(story: story, design: .garage)
                        .frame(width: carWidth)
                        .position(x: w - carWidth / 2 - 8, y: h * 0.6)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(story.sentence(name: data.name, overdue: data.overdue)).font(.evLabel(14)).foregroundStyle(accent)
                        EVThinPercent(text: story.socText, size: min(76, h * 0.38))
                        Spacer(minLength: 0)
                        Text(data.caption).font(.evLabel(13))
                        Text("Mål \(story.target) %").font(.evLabel(12)).opacity(0.7)
                    }
                    .padding(16)
                case .showroom:
                    EVWallNumber(story: story, size: min(h * 0.74, w * 0.46))
                        .position(x: w * 0.7, y: h * 0.43)
                    EVCarImage(story: story, design: .showroom)
                        .frame(width: carWidth)
                        .position(x: w - carWidth / 2 - 12, y: h * 0.7)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(story.sentence(name: data.name, overdue: data.overdue)).font(.evLabel(14)).foregroundStyle(accent)
                        Spacer(minLength: 0)
                        Text(data.caption).font(.evLabel(13))
                        Text("Mål \(story.target) %").font(.evLabel(12)).opacity(0.65)
                    }
                    .padding(16)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(theme.ink)
        .clipped()
    }
}

/// Ladetid og elpriser: nederste halvdel af den store, højre side af den ekstra store
struct EVPlanPanel: View {
    let data: EVCarWidgetData
    let timeSize: CGFloat

    var body: some View {
        let theme = data.theme
        let accent = theme.accent(data.story)
        VStack(alignment: .leading, spacing: 0) {
            EVChargeBar(story: data.story, accent: accent, ink: theme.ink, height: 5)
            HStack(alignment: .firstTextBaseline) {
                Text(data.timeText).font(.evThin(timeSize)).tracking(-timeSize * 0.03).minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                Text("Klar til \(data.readyBy)").font(.evLabel(12)).opacity(0.7)
            }
            .padding(.top, 8)
            EVPriceBars(slots: data.slots, blocks: data.blocks, ink: theme.ink, accent: accent)
                .padding(.top, 8)
            HStack(spacing: 0) {
                // Ét tal for hver sjette time, venstrestillet ved sin søjle
                ForEach(Array(data.slots.enumerated().filter { $0.offset % 6 == 0 }), id: \.offset) { _, slot in
                    Text(slot.startDate.map { EVFormat.hour($0) } ?? "")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.evLabel(10))
            .opacity(0.6)
            .padding(.top, 4)
            HStack {
                Text(data.priceText ?? "")
                Spacer(minLength: 4)
                Text(data.costText ?? "")
            }
            .font(.evLabel(12))
            .opacity(0.85)
            .padding(.top, 8)
        }
        .lineLimit(1)
        .foregroundStyle(theme.ink)
        .padding(16)
    }
}

/// Ensfarvet flade under pris og ladetid, så rummet kun er bag bilen
private struct EVPanelBackground: View {
    let design: EVWidgetDesign
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if renderingMode == .fullColor { Color(evHex: design == .garage ? 0x1C1D20 : 0xEDEFF1) }
    }
}

struct EVCarLargeView: View {
    let data: EVCarWidgetData

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                EVCarHero(data: data).frame(height: geo.size.height * 0.52)
                EVPlanPanel(data: data, timeSize: 30).background(EVPanelBackground(design: data.design))
            }
        }
    }
}

/// iPad: samme historie, bredt opslag
struct EVCarExtraLargeView: View {
    let data: EVCarWidgetData

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                EVCarHero(data: data).frame(width: geo.size.width * 0.5)
                EVPlanPanel(data: data, timeSize: 46).padding(8).background(EVPanelBackground(design: data.design))
            }
        }
    }
}

// MARK: - Små flader på låseskærmen (iOS tegner dem i én farve)

struct EVLockCircularView: View {
    let story: EVChargeStory
    var stale = false

    var body: some View {
        Gauge(value: Double(min(100, max(0, story.soc ?? 0))), in: 0...100) {
            Image(systemName: stale ? "clock.fill" : story.symbol)
        } currentValueLabel: {
            Text(story.socText).font(.system(size: 20, weight: .medium)).monospacedDigit()
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel("Batteri \(story.socText) procent. \(story.headline)")
    }
}

struct EVLockRectangularView: View {
    let story: EVChargeStory
    let staleSince: Date?
    let overdue: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                EVThinPercent(text: story.socText, size: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(overdue ? "Skulle lade nu" : story.headline).font(.system(size: 14, weight: .semibold))
                    Text(detail).font(.system(size: 12, weight: .medium)).opacity(0.8)
                }
                .minimumScaleFactor(0.75)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            EVChargeBar(story: story, accent: .white, ink: .white, height: 5)
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        if let staleSince { return EVFormat.seenCapital(staleSince) }
        switch story.phase {
        case .planned: return story.end.map { "Færdig ca. \(EVFormat.time($0))" } ?? "Mål \(story.target) %"
        case .charging: return story.end.map { "Færdig \(EVFormat.time($0))" } ?? "Mål \(story.target) %"
        case .finished: return story.kwh.map { "\(EVFormat.kwh($0)) ladet" } ?? "Mål \(story.target) %"
        default: return "Mål \(story.target) %"
        }
    }
}

// MARK: - Kortet på låseskærmen

struct EVChargeCardView: View {
    let name: String
    let story: EVChargeStory
    /// iOS siger, at indholdet er forældet: der er ikke kommet nyt fra serveren
    let isStale: Bool

    var body: some View {
        let design = story.design
        let theme = EVTheme(design: design)
        let overdue = isStale && story.phase == .planned
        let accent = theme.accent(story)
        ZStack(alignment: .topLeading) {
            EVRoomBackground(design: design, spot: UnitPoint(x: 0.72, y: 0.48))
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                switch design {
                case .garage:
                    EVCarImage(story: story, design: design, size: .card)
                        .frame(width: min(w * 0.48, 178))
                        .position(x: w * 0.74, y: h * 0.4)
                case .showroom:
                    EVWallNumber(story: story, size: h * 0.8)
                        .position(x: w * 0.68, y: h * 0.4)
                    EVCarImage(story: story, design: design, size: .card)
                        .frame(width: min(w * 0.41, 154))
                        .position(x: w * 0.76, y: h * 0.67)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(story.sentence(name: name, overdue: overdue)).font(.evLabel(14)).foregroundStyle(accent)
                switch design {
                case .garage:
                    EVThinPercent(text: story.socText, size: 48)
                    Spacer(minLength: 0)
                    HStack {
                        Text(story.facts(isStale: isStale))
                        Spacer(minLength: 6)
                        EVChargeClock(story: story, isStale: isStale)
                    }
                    .font(.evLabel(12))
                    EVChargeBar(story: story, accent: accent, ink: theme.ink).padding(.top, 8)
                case .showroom:
                    EVChargeClock(story: story, isStale: isStale, stackedSize: 42)
                    Spacer(minLength: 0)
                    Text(story.facts(isStale: isStale)).font(.evLabel(12))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(EdgeInsets(top: 13, leading: 18, bottom: 15, trailing: 18))
        }
        .foregroundStyle(theme.ink)
        .frame(height: 146)
    }
}

/// Start- eller sluttid. Nedtællingen kører selv på telefonen, også når appen er lukket.
struct EVChargeClock: View {
    let story: EVChargeStory
    let isStale: Bool
    /// nil = på én linje ("Færdig 05:12"), ellers stort tal med forklaring under
    var stackedSize: CGFloat?
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        if let (label, value) = content {
            if let size = stackedSize {
                VStack(alignment: alignment, spacing: 0) {
                    value.font(.evThin(size)).tracking(-size * 0.03).monospacedDigit()
                        .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
                    Text(label).font(.evLabel(12)).opacity(0.7)
                }
            } else {
                HStack(spacing: 4) {
                    Text(label)
                    value.monospacedDigit()
                }
                .fixedSize()
            }
        }
    }

    private var content: (String, Text)? {
        switch story.phase {
        case .planned:
            guard let start = story.start else { return nil }
            if isStale || start <= story.updatedAt { return ("Planlagt start", Text(EVFormat.time(start))) }
            return ("Starter om", Text(timerInterval: story.updatedAt...start, countsDown: true))
        case .charging:
            return story.end.map { (isStale ? "Færdig ca." : "Færdig", Text(EVFormat.time($0))) }
        case .finished:
            return story.end.map { ("Færdig", Text(EVFormat.time($0))) }
        default:
            return nil
        }
    }
}

// MARK: - Tekster

extension EVChargeStory {
    enum Mood { case planned, charging, alert, calm }

    var mood: Mood {
        switch phase {
        case .planned: .planned
        case .charging, .finished: .charging
        case .fault: .alert
        case .driving: .calm
        case .idle: isLow ? .alert : .calm
        }
    }

    var socText: String { soc.map(String.init) ?? "–" }

    /// Kort overskrift til de små flader
    var headline: String {
        switch phase {
        case .planned: start.map { "Lader kl. \(EVFormat.time($0))" } ?? "Venter på billig strøm"
        case .charging: kw >= 0.2 ? "Lader \(EVFormat.kw(kw))" : "Lader"
        case .finished: "Færdigladet"
        case .driving: "Ude at køre"
        case .fault: "Fejl på laderen"
        case .idle: isLow ? "Lavt batteri" : "Parkeret"
        }
    }

    /// Hele sætninger til de store flader. `overdue`: planen er gået i gang, men serveren har ikke bekræftet det.
    func sentence(name: String, overdue: Bool = false) -> String {
        switch phase {
        case .planned: overdue ? "\(name) skulle lade nu" : "\(name) er sat til at lade"
        case .charging: "\(name) lader"
        case .finished: "\(name) er ladet færdig"
        case .driving: "\(name) er ude at køre"
        case .fault: "\(name): fejl på laderen"
        case .idle: isLow ? "\(name) har lavt batteri" : "\(name) er parkeret"
        }
    }

    /// Den lille linje på kortet
    func facts(isStale: Bool) -> String {
        if isStale { return "Opdateret kl. \(EVFormat.time(updatedAt))" }
        let parts: [String?]
        switch phase {
        case .planned:
            parts = [windowText, cost.map { EVFormat.money($0, currency: currency) }]
        case .charging:
            parts = [kw >= 0.2 ? EVFormat.kw(kw) : nil, kwh.map { "\(EVFormat.kwh($0)) ladet" }]
        default:
            parts = [kwh.map { EVFormat.kwh($0) }, cost.map { EVFormat.money($0, currency: currency) }]
        }
        let line = parts.compactMap { $0 }.joined(separator: " · ")
        return line.isEmpty ? "Mål \(target) %" : line
    }

    /// Den korte tekst i Dynamic Island: starttid, mens den venter, ellers procent
    func islandText(isStale: Bool) -> String {
        if phase == .planned, !isStale, let start { return EVFormat.time(start) }
        return "\(socText) %"
    }

    var symbol: String {
        switch phase {
        case .planned: "clock.fill"
        case .charging: "bolt.fill"
        case .finished: "checkmark"
        case .fault: "exclamationmark.triangle.fill"
        case .driving, .idle: "car.side.fill"
        }
    }
}
