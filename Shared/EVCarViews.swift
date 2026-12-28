import SwiftUI
import WidgetKit

// MARK: - De fire designs

/// Farver og flader for et design. Tilstanden giver accentfarven: blå = sat til at lade, grøn = lader.
struct EVTheme {
    let design: EVWidgetDesign

    var ink: Color {
        switch design {
        case .garage, .port: .white
        case .showroom: Color(evHex: 0x15171A)
        case .screen: Color(evHex: 0x1B1D20)
        }
    }

    func accent(_ story: EVChargeStory) -> Color {
        let dark = design.isDark
        switch story.mood {
        case .planned: return Color(evHex: dark ? 0x4AA3FF : 0x1F6FD6)
        case .charging: return Color(evHex: dark ? 0x35D76B : 0x16803C)
        case .alert: return Color(evHex: dark ? 0xFF6B5E : 0xC8281C)
        case .calm: return ink
        }
    }

    /// Glødfarve ved stikket i Ladeporten-designet
    func portGlow(_ story: EVChargeStory) -> Color {
        switch story.mood {
        case .planned: Color(evHex: 0x4AA3FF)
        case .charging: Color(evHex: 0x35D76B)
        case .alert: Color(evHex: 0xFF6B5E)
        case .calm: Color(evHex: 0xDCE3EC, opacity: 0.72)
        }
    }

    /// Batterifyld-gradient til Bilens skærm
    func batteryGradient(_ story: EVChargeStory) -> LinearGradient {
        let colors: [Color]
        switch story.mood {
        case .planned: colors = [Color(evHex: 0x2B7FE0), Color(evHex: 0x62B4FF)]
        case .charging: colors = [Color(evHex: 0x1FAE50), Color(evHex: 0x4AE682)]
        case .alert: colors = [Color(evHex: 0xD9382C), Color(evHex: 0xFF6B5E)]
        case .calm: colors = [Color(evHex: 0x4A505A), Color(evHex: 0x767E8A)]
        }
        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }

    /// Halvgennemsigtig mål-zone i Bilens skærm
    func batteryTargetTint(_ story: EVChargeStory) -> Color {
        switch story.mood {
        case .planned: Color(evHex: 0x4AA3FF, opacity: 0.28)
        case .charging: Color(evHex: 0x35D76B, opacity: 0.28)
        case .alert: Color(evHex: 0xFF6B5E, opacity: 0.26)
        case .calm: Color(evHex: 0x6A727E, opacity: 0.22)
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
    var paper: Color {
        switch design {
        case .garage: Color(evHex: 0x17181B)
        case .showroom: Color(evHex: 0xF1F3F5)
        case .port: Color(evHex: 0x08090B)
        case .screen: Color(evHex: 0xECEEF1)
        }
    }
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
        case .port:
            EllipticalGradient(
                colors: [Color(evHex: 0x2C3037), Color(evHex: 0x08090B)],
                center: UnitPoint(x: 0.7, y: 0.4),
                startRadiusFraction: 0,
                endRadiusFraction: 0.78
            )
        case .screen:
            LinearGradient(
                colors: [Color(evHex: 0xF3F4F6), Color(evHex: 0xE4E6E9)],
                startPoint: .top,
                endPoint: .bottom
            )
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
                .shadow(color: .black.opacity(size == .mini ? 0 : (design.isDark ? 0.6 : 0.28)), radius: 5, y: 5)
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
        let base = story.isPlugged ? "car_charging" : "car_front"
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

/// Batteriet som en streg med mærke ved målet (eller tyk Tesla-skærm-bar i Bilens skærm)
struct EVChargeBar: View {
    let story: EVChargeStory
    let accent: Color
    let ink: Color
    var height: CGFloat = 4
    var design: EVWidgetDesign? = nil

    var body: some View {
        if design == .screen {
            EVScreenBatteryBar(story: story, height: max(height + 5, 11))
        } else {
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
}

/// Design 11 (Ladeporten): tæt på Model 3-stikket med farvet glød og mørk tekstfade.
/// Ikke-Tesla-biler falder tilbage til standard-bilvisningen i samme mørke rum.
struct EVChargePortBackdrop: View {
    enum Layout { case square, wide, card }

    let story: EVChargeStory
    let layout: Layout
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let glow = EVTheme(design: .port).portGlow(story)
            let spot = glowPoint
            ZStack {
                portPicture
                    .frame(width: w, height: h)
                    .clipped()
                if renderingMode == .fullColor {
                    RadialGradient(
                        stops: [
                            .init(color: glow, location: 0),
                            .init(color: glow.opacity(0.45), location: 0.24),
                            .init(color: .clear, location: 0.68),
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: layout == .square ? min(w, h) * 0.42 : min(w, h) * 0.48
                    )
                    .frame(width: min(w, h) * 0.96, height: min(w, h) * 0.96)
                    .blendMode(.screen)
                    .position(x: w * spot.x, y: h * spot.y)
                    fadeOverlay
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .accessibilityHidden(true)
    }

    private var assetName: String {
        switch layout {
        case .square: "car_port_square"
        case .wide: "car_port_wide"
        case .card: "car_port_card"
        }
    }

    /// Ladestikkets relative centrum i de beskårne car_port_*-billeder
    private var glowPoint: UnitPoint {
        switch layout {
        case .square: UnitPoint(x: 0.266, y: 0.176)
        case .wide: UnitPoint(x: 0.627, y: 0.229)
        case .card: UnitPoint(x: 0.640, y: 0.250)
        }
    }

    @ViewBuilder
    private var portPicture: some View {
        let img = Image(assetName).resizable()
        if #available(iOS 18.0, *) {
            img.widgetAccentedRenderingMode(.fullColor).scaledToFill()
        } else {
            img.scaledToFill()
        }
    }

    @ViewBuilder
    private var fadeOverlay: some View {
        switch layout {
        case .square:
            LinearGradient(stops: [
                .init(color: Color(evHex: 0x050607), location: 0),
                .init(color: Color(evHex: 0x050607, opacity: 0.85), location: 0.34),
                .init(color: Color(evHex: 0x050607, opacity: 0.35), location: 0.56),
                .init(color: .clear, location: 0.78),
            ], startPoint: .bottom, endPoint: .top)
        case .wide, .card:
            LinearGradient(stops: [
                .init(color: Color(evHex: 0x050607), location: 0),
                .init(color: Color(evHex: 0x050607, opacity: 0.92), location: 0.28),
                .init(color: Color(evHex: 0x050607, opacity: 0.52), location: 0.48),
                .init(color: .clear, location: 0.72),
            ], startPoint: .leading, endPoint: .trailing)
        }
    }
}

/// Lysende ladeport-prik til Dynamic Island i Ladeporten-designet
struct EVPortGlowDot: View {
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.45))
                .frame(width: 20, height: 20)
                .blur(radius: 4)
            Circle()
                .fill(color)
                .frame(width: 11, height: 11)
                .widgetAccentable()
        }
        .frame(width: 24, height: 20)
        .accessibilityHidden(true)
    }
}

/// Design 12 (Bilens skærm): P R N D gearindikator øverst til højre
struct EVScreenGearStrip: View {
    let isDriving: Bool

    var body: some View {
        HStack(spacing: 5) {
            gear("P", active: !isDriving)
            gear("R", active: false)
            gear("N", active: false)
            gear("D", active: isDriving)
        }
        .font(.system(size: 11, weight: .semibold))
        .accessibilityHidden(true)
    }

    private func gear(_ letter: String, active: Bool) -> some View {
        Text(letter)
            .fontWeight(active ? .bold : .semibold)
            .foregroundStyle(active ? Color(evHex: 0x1B1D20) : Color(evHex: 0xA4A9B0))
    }
}

/// Design 12 (Bilens skærm): stort Tesla-batteri med farvegradient, mål-zone og mørk grænsestreg
struct EVScreenBatteryBar: View {
    let story: EVChargeStory
    var height: CGFloat = 30
    var cornerRadius: CGFloat? = nil
    var darkTrack = false

    var body: some View {
        let theme = EVTheme(design: .screen)
        let radius = cornerRadius ?? max(4, height * 0.22)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let level = CGFloat(min(100, max(0, story.soc ?? 0))) / 100
            let goal = CGFloat(min(100, max(0, story.target))) / 100
            let markerW: CGFloat = height <= 16 ? 2 : 3
            let markerX = min(max(0, w * goal - markerW / 2), max(0, w - markerW))
            ZStack(alignment: .leading) {
                shape.fill(darkTrack ? Color(evHex: 0x2F3339) : Color(evHex: 0xCFD3D8))
                if goal > level {
                    Rectangle()
                        .fill(theme.batteryTargetTint(story))
                        .frame(width: w * goal, height: h)
                }
                Rectangle()
                    .fill(theme.batteryGradient(story))
                    .frame(width: w * level, height: h)
                    .widgetAccentable()
                if story.target > 0 && story.target <= 100 {
                    Rectangle()
                        .fill(darkTrack ? Color.white.opacity(0.92) : Color(evHex: 0x1B1D20))
                        .frame(width: markerW, height: h)
                        .offset(x: markerX)
                }
            }
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(Color.black.opacity(darkTrack ? 0.25 : 0.1), lineWidth: 0.75)
            )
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
    /// Live bil-telemetri til widgetten (låst/ulåst, Sentry, klima, temperatur, adresse, åbninger)
    var locked: Bool? = nil
    var sentryMode: Bool? = nil
    var climateOn: Bool? = nil
    var defrostOn: Bool? = nil
    var insideTempC: Double? = nil
    var outsideTempC: Double? = nil
    var isHome: Bool? = nil
    var locationName: String? = nil
    var openLabels: [String] = []
    var telemetryUpdatedAt: Date? = nil

    var theme: EVTheme { EVTheme(design: design) }
    var rangeText: String? { rangeKm.flatMap { $0 > 0 ? EVFormat.km($0) : nil } }
    var status: String { overdue ? "Skulle lade nu" : story.headline }
    var isParkedCalm: Bool { story.phase == .idle && !story.isLow }

    /// Bilens aktuelle adresse/placering (fx "Hovedgaden 12" eller "Hjemme")
    var locationText: String? {
        if let raw = locationName?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            return raw
        }
        if isHome == true { return "Hjemme" }
        return nil
    }

    /// Kabinetemperatur afrundet (fx "10°C")
    var insideTempText: String? {
        insideTempC.map { "\(Int($0.rounded()))°C" }
    }

    /// Rækkevidde + kabinetemperatur samlet (fx "392 km · 10°C")
    var rangeAndTempText: String {
        let parts = [rangeText, insideTempText].compactMap { $0 }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        return "Mål \(story.target) %"
    }

    /// Advarselstekst hvis en dør, frunk, bagklap eller rude står åben
    var openWarningText: String? {
        guard !openLabels.isEmpty else { return nil }
        return openLabels.count == 1 ? "\(openLabels[0]) åben" : "\(openLabels.count) åbninger"
    }

    /// Klokkeslæt for seneste bil-telemetri
    var updatedLabel: String {
        EVFormat.time(telemetryUpdatedAt ?? story.updatedAt)
    }

    /// Rækkevidde, eller hvornår tallene er fra, når de er gamle
    var caption: String {
        staleSince.map { EVFormat.seenCapital($0) } ?? rangeText ?? "Mål \(story.target) %"
    }

    /// Primær underlinje under batteriprocenten på mellem/stor widget
    var detailLine: String {
        if let staleSince { return EVFormat.seenCapital(staleSince) }
        if let openWarn = openWarningText { return openWarn }
        return locationText ?? rangeAndTempText
    }

    /// Sekundær underlinje når der vises en adresse eller åben-advarsel over den
    var secondaryDetailLine: String? {
        if staleSince != nil { return nil }
        if openWarningText != nil || locationText != nil {
            return rangeAndTempText
        }
        return nil
    }

    /// Tidspunktet eller placeringen, der betyder mest lige nu
    var timeText: String {
        switch story.phase {
        case .planned: story.windowText ?? "Venter"
        case .charging: story.end.map { "Færdig \(EVFormat.time($0))" } ?? "Lader"
        case .finished: story.kwh.map { "\(EVFormat.kwh($0)) ladet" } ?? "Færdig"
        case .driving: priceText ?? "Ude at køre"
        default: locationText ?? priceText ?? "Parkeret"
        }
    }

    var priceText: String? { priceNow.map { "\(EVFormat.shortPrice($0)) nu" } }

    var costText: String? {
        if story.phase == .idle || story.phase == .driving {
            return cheapestText
        }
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

/// Kompakte Tesla-statusikoner i øverste højre hjørne af widgetten: åbning, klima/afrimning, Sentry Mode og lås/ulåst.
struct EVCarStatusBadges: View {
    let data: EVCarWidgetData
    var compact = false
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let iconSize: CGFloat = compact ? 10.5 : 12.5
        let dotSize: CGFloat = compact ? 11 : 13
        let theme = data.theme
        let hasAny = !data.openLabels.isEmpty || data.defrostOn == true || data.climateOn == true || data.sentryMode == true || data.locked != nil

        if hasAny {
            HStack(spacing: compact ? 5 : 6) {
                if !data.openLabels.isEmpty {
                    Image(systemName: "door.left.hand.open")
                        .font(.system(size: iconSize, weight: .semibold))
                        .foregroundStyle(Color(evHex: 0xF59E0B))
                        .accessibilityLabel(data.openWarningText ?? "Åben")
                }

                if data.defrostOn == true {
                    Image(systemName: "windshield.front.and.heat.waves")
                        .font(.system(size: iconSize, weight: .semibold))
                        .foregroundStyle(Color(evHex: 0xF59E0B))
                        .accessibilityLabel("Afrimning aktiv")
                } else if data.climateOn == true {
                    Image(systemName: "fan.fill")
                        .font(.system(size: iconSize, weight: .semibold))
                        .foregroundStyle(Color(evHex: 0x38BDF8))
                        .accessibilityLabel("Klima aktiv")
                }

                if data.sentryMode == true {
                    ZStack {
                        Circle()
                            .stroke(renderingMode == .fullColor ? Color(evHex: 0xEF4444).opacity(0.68) : theme.ink.opacity(0.7), lineWidth: compact ? 1.3 : 1.5)
                            .frame(width: dotSize, height: dotSize)
                        Circle()
                            .fill(renderingMode == .fullColor ? Color(evHex: 0xEF4444) : theme.ink)
                            .frame(width: dotSize * 0.54, height: dotSize * 0.54)
                    }
                    .accessibilityLabel("Sentry Mode aktiv")
                }

                if let locked = data.locked {
                    Image(systemName: locked ? "lock.fill" : "lock.open.fill")
                        .font(.system(size: iconSize, weight: .semibold))
                        .foregroundStyle(
                            locked
                                ? theme.ink.opacity(0.55)
                                : (renderingMode == .fullColor ? Color(evHex: 0xF59E0B) : theme.ink)
                        )
                        .accessibilityLabel(locked ? "Låst" : "Ulåst")
                }
            }
            .widgetAccentable(false)
        }
    }
}

struct EVCarSmallView: View {
    let data: EVCarWidgetData

    var body: some View {
        let story = data.story
        let theme = data.theme
        let accent = theme.accent(story)
        let smallFooter = data.openWarningText ?? (data.isParkedCalm ? (data.locationText ?? data.rangeAndTempText) : data.status)
        let smallFooterColor: Color = data.openWarningText != nil ? Color(evHex: 0xF59E0B) : (data.isParkedCalm ? theme.ink.opacity(0.85) : accent)
        GeometryReader { geo in
            switch data.design {
            case .garage:
                ZStack(alignment: .topLeading) {
                    EVCarImage(story: story, design: .garage)
                        .frame(width: geo.size.width * 0.84)
                        .position(x: geo.size.width * 0.57, y: geo.size.height * 0.56)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top, spacing: 4) {
                            EVThinPercent(text: story.socText, size: 36)
                            Spacer(minLength: 2)
                            VStack(alignment: .trailing, spacing: 3) {
                                EVCarStatusBadges(data: data, compact: true)
                                Text(data.staleSince.map { EVFormat.seenCapital($0) } ?? data.rangeAndTempText)
                                    .font(.evLabel(10))
                                    .opacity(0.75)
                            }
                            .padding(.top, 5)
                        }
                        Spacer(minLength: 0)
                        Text(smallFooter).font(.evLabel(11.5)).foregroundStyle(smallFooterColor)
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
                        HStack(alignment: .center, spacing: 4) {
                            Text(data.isParkedCalm ? data.name : data.status)
                                .font(.evLabel(12))
                                .foregroundStyle(data.isParkedCalm ? theme.ink : accent)
                            Spacer(minLength: 2)
                            EVCarStatusBadges(data: data, compact: true)
                        }
                        Spacer(minLength: 0)
                        Text(data.staleSince.map { EVFormat.seenCapital($0) } ?? (data.openWarningText ?? data.locationText ?? data.rangeAndTempText))
                            .font(.evLabel(11.5))
                            .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : theme.ink)
                    }
                    .padding(EdgeInsets(top: 13, leading: 14, bottom: 13, trailing: 14))
                }
            case .port:
                if story.isTesla {
                    ZStack(alignment: .topLeading) {
                        EVChargePortBackdrop(story: story, layout: .square)
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Spacer(minLength: 0)
                                EVCarStatusBadges(data: data, compact: true)
                            }
                            Spacer(minLength: 0)
                            EVThinPercent(text: story.socText, size: 42)
                            Text(smallFooter).font(.evLabel(11.5)).foregroundStyle(smallFooterColor).padding(.top, 2)
                        }
                        .padding(EdgeInsets(top: 12, leading: 14, bottom: 13, trailing: 14))
                    }
                } else {
                    ZStack(alignment: .topLeading) {
                        EVCarImage(story: story, design: .port)
                            .frame(width: geo.size.width * 0.84)
                            .position(x: geo.size.width * 0.57, y: geo.size.height * 0.56)
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .top, spacing: 4) {
                                EVThinPercent(text: story.socText, size: 36)
                                Spacer(minLength: 2)
                                VStack(alignment: .trailing, spacing: 3) {
                                    EVCarStatusBadges(data: data, compact: true)
                                    Text(data.caption).font(.evLabel(10)).opacity(0.8)
                                }
                                .padding(.top, 5)
                            }
                            Spacer(minLength: 0)
                            Text(smallFooter).font(.evLabel(11.5)).foregroundStyle(smallFooterColor)
                            EVChargeBar(story: story, accent: accent, ink: theme.ink).padding(.top, 6)
                        }
                        .padding(EdgeInsets(top: 10, leading: 14, bottom: 14, trailing: 14))
                    }
                }
            case .screen:
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 4) {
                        Text("\(story.socText) %").font(.evLabel(13)).monospacedDigit()
                        Spacer(minLength: 2)
                        EVCarStatusBadges(data: data, compact: true)
                        EVScreenGearStrip(isDriving: story.phase == .driving)
                    }
                    EVCarImage(story: story, design: .screen)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.vertical, 3)
                    EVScreenBatteryBar(story: story, height: 28)
                    Text(data.staleSince.map { EVFormat.seenCapital($0) } ?? smallFooter)
                        .font(.evLabel(11.5))
                        .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : (story.mood == .alert ? accent : theme.ink))
                        .padding(.top, 8)
                }
                .padding(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(theme.ink)
    }
}

struct EVCarMediumView: View {
    let data: EVCarWidgetData

    private var footerLeft: String {
        let story = data.story
        if story.isChargeEvent || story.phase == .finished {
            return data.timeText
        }
        return data.priceText ?? data.status
    }

    private var footerRight: String {
        let story = data.story
        if story.isChargeEvent || story.phase == .finished {
            return data.costText ?? data.priceText ?? ""
        }
        if let stale = data.staleSince {
            return EVFormat.seenCapital(stale)
        }
        return "Opdateret \(data.updatedLabel)"
    }

    private var topTitle: String {
        data.isParkedCalm ? data.name : data.status
    }

    private var topTitleColor: Color {
        data.isParkedCalm ? data.theme.ink.opacity(0.94) : data.theme.accent(data.story)
    }

    var body: some View {
        let story = data.story
        let theme = data.theme
        let accent = theme.accent(story)
        GeometryReader { geo in
            switch data.design {
            case .garage:
                mediumGarageBody(width: geo.size.width, height: geo.size.height, story: story, theme: theme, accent: accent)
            case .showroom:
                ZStack(alignment: .topLeading) {
                    EVWallNumber(story: story, size: geo.size.height * 0.80)
                        .position(x: geo.size.width * 0.69, y: geo.size.height * 0.42)
                    EVCarImage(story: story, design: .showroom)
                        .frame(width: geo.size.width * 0.48)
                        .position(x: geo.size.width * 0.75, y: geo.size.height * 0.70)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .center, spacing: 6) {
                            Text(topTitle).font(.evLabel(13)).foregroundStyle(topTitleColor)
                            Spacer(minLength: 4)
                            EVCarStatusBadges(data: data)
                        }
                        if story.isChargeEvent || story.phase == .finished {
                            EVBigTime(data: data, size: 36)
                        } else {
                            EVThinPercent(text: story.socText, size: 42)
                        }
                        Spacer(minLength: 0)
                        Text(data.detailLine)
                            .font(.evLabel(11.5))
                            .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : theme.ink)
                            .frame(maxWidth: geo.size.width * 0.47, alignment: .leading)
                        Text(story.isChargeEvent || story.phase == .finished ? (data.costText ?? data.priceText ?? "") : (data.secondaryDetailLine ?? data.priceText ?? ""))
                            .font(.evLabel(11.5))
                            .opacity(0.65)
                            .frame(maxWidth: geo.size.width * 0.47, alignment: .leading)
                    }
                    .padding(EdgeInsets(top: 12, leading: 17, bottom: 14, trailing: 15))
                }
            case .port:
                if story.isTesla {
                    ZStack(alignment: .topLeading) {
                        EVChargePortBackdrop(story: story, layout: .wide)
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .center, spacing: 6) {
                                Text(topTitle).font(.evLabel(13)).foregroundStyle(topTitleColor)
                                Spacer(minLength: 4)
                                EVCarStatusBadges(data: data)
                            }
                            EVThinPercent(text: story.socText, size: 54)
                            if let sec = data.secondaryDetailLine {
                                Text(data.detailLine)
                                    .font(.evLabel(11.5))
                                    .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : theme.ink.opacity(0.88))
                                    .frame(maxWidth: geo.size.width * 0.56, alignment: .leading)
                                Text(sec)
                                    .font(.evLabel(11))
                                    .opacity(0.70)
                            } else {
                                Text(data.detailLine)
                                    .font(.evLabel(11.5))
                                    .opacity(0.78)
                            }
                            Spacer(minLength: 0)
                            HStack {
                                Text(footerLeft)
                                Spacer(minLength: 6)
                                Text(footerRight).opacity(0.72)
                            }
                            .font(.evLabel(11.5))
                        }
                        .padding(EdgeInsets(top: 12, leading: 17, bottom: 14, trailing: 15))
                    }
                } else {
                    mediumGarageBody(width: geo.size.width, height: geo.size.height, story: story, theme: theme, accent: accent)
                }
            case .screen:
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 8) {
                        EVCarImage(story: story, design: .screen)
                            .frame(width: geo.size.width * 0.4, height: geo.size.height * 0.46)
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 2) {
                            HStack(spacing: 6) {
                                EVCarStatusBadges(data: data, compact: true)
                                EVScreenGearStrip(isDriving: story.phase == .driving)
                            }
                            EVThinPercent(text: story.socText, size: 44)
                        }
                    }
                    Spacer(minLength: 4)
                    EVScreenBatteryBar(story: story, height: 30)
                    HStack {
                        Text(story.isChargeEvent || story.phase == .finished ? data.timeText : (data.openWarningText ?? data.locationText ?? data.status))
                            .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : theme.ink)
                        Spacer(minLength: 8)
                        Text(story.isChargeEvent || story.phase == .finished ? (data.costText ?? data.priceText ?? "") : data.rangeAndTempText)
                            .opacity(0.66)
                    }
                    .font(.evLabel(11.5))
                    .padding(.top, 8)
                }
                .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.72)
        .foregroundStyle(theme.ink)
    }

    private func mediumGarageBody(width: CGFloat, height: CGFloat, story: EVChargeStory, theme: EVTheme, accent: Color) -> some View {
        ZStack(alignment: .topLeading) {
            EVCarImage(story: story, design: data.design)
                .frame(width: width * 0.50)
                .position(x: width * 0.72, y: height * 0.50)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 6) {
                    Text(topTitle)
                        .font(.evLabel(13))
                        .foregroundStyle(topTitleColor)
                    Spacer(minLength: 6)
                    EVCarStatusBadges(data: data)
                }

                EVThinPercent(text: story.socText, size: 48)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(data.detailLine)
                        .font(.evLabel(11.5))
                        .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : theme.ink.opacity(0.86))
                    if let sec = data.secondaryDetailLine {
                        Text(sec)
                            .font(.evLabel(11))
                            .opacity(0.68)
                    }
                }
                .frame(maxWidth: width * 0.49, alignment: .leading)

                Spacer(minLength: 2)

                HStack {
                    Text(footerLeft)
                    Spacer(minLength: 6)
                    Text(footerRight).opacity(0.72)
                }
                .font(.evLabel(11.5))

                EVChargeBar(story: story, accent: accent, ink: theme.ink)
                    .padding(.top, 6)
            }
            .padding(EdgeInsets(top: 12, leading: 17, bottom: 14, trailing: 16))
        }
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
            let carWidth = min(w * (data.design.isDark ? 0.62 : 0.56), h * 1.2)
            ZStack(alignment: .topLeading) {
                EVRoomBackground(design: data.design, spot: UnitPoint(x: 0.6, y: 0.6))
                switch data.design {
                case .garage:
                    EVCarImage(story: story, design: .garage)
                        .frame(width: carWidth)
                        .position(x: w - carWidth / 2 - 8, y: h * 0.6)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .center, spacing: 6) {
                            Text(story.sentence(name: data.name, overdue: data.overdue)).font(.evLabel(14)).foregroundStyle(accent)
                            Spacer(minLength: 6)
                            EVCarStatusBadges(data: data)
                        }
                        EVThinPercent(text: story.socText, size: min(72, h * 0.36))
                        Spacer(minLength: 0)
                        Text(data.detailLine)
                            .font(.evLabel(13))
                            .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : theme.ink)
                        Text(data.secondaryDetailLine ?? "Mål \(story.target) %").font(.evLabel(12)).opacity(0.7)
                    }
                    .padding(16)
                case .showroom:
                    EVWallNumber(story: story, size: min(h * 0.74, w * 0.46))
                        .position(x: w * 0.7, y: h * 0.43)
                    EVCarImage(story: story, design: .showroom)
                        .frame(width: carWidth)
                        .position(x: w - carWidth / 2 - 12, y: h * 0.7)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .center, spacing: 6) {
                            Text(story.sentence(name: data.name, overdue: data.overdue)).font(.evLabel(14)).foregroundStyle(accent)
                            Spacer(minLength: 6)
                            EVCarStatusBadges(data: data)
                        }
                        Spacer(minLength: 0)
                        Text(data.detailLine)
                            .font(.evLabel(13))
                            .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : theme.ink)
                        Text(data.secondaryDetailLine ?? "Mål \(story.target) %").font(.evLabel(12)).opacity(0.65)
                    }
                    .padding(16)
                case .port:
                    if story.isTesla {
                        EVChargePortBackdrop(story: story, layout: .wide)
                    } else {
                        EVCarImage(story: story, design: .port)
                            .frame(width: carWidth)
                            .position(x: w - carWidth / 2 - 8, y: h * 0.6)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .center, spacing: 6) {
                            Text(story.sentence(name: data.name, overdue: data.overdue)).font(.evLabel(14)).foregroundStyle(accent)
                            Spacer(minLength: 6)
                            EVCarStatusBadges(data: data)
                        }
                        EVThinPercent(text: story.socText, size: min(72, h * 0.36))
                        Spacer(minLength: 0)
                        Text(data.detailLine)
                            .font(.evLabel(13))
                            .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : theme.ink)
                        Text(data.secondaryDetailLine ?? "Mål \(story.target) %").font(.evLabel(12)).opacity(0.72)
                    }
                    .padding(16)
                case .screen:
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(story.sentence(name: data.name, overdue: data.overdue))
                                .font(.evLabel(14))
                                .foregroundStyle(story.mood == .alert ? accent : theme.ink)
                            Spacer(minLength: 6)
                            EVCarStatusBadges(data: data, compact: true)
                            EVScreenGearStrip(isDriving: story.phase == .driving)
                        }
                        HStack(alignment: .center, spacing: 8) {
                            EVCarImage(story: story, design: .screen)
                                .frame(maxWidth: w * 0.54, maxHeight: h * 0.48)
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 2) {
                                EVThinPercent(text: story.socText, size: min(62, h * 0.3))
                                Text(data.detailLine)
                                    .font(.evLabel(12))
                                    .foregroundStyle(data.openWarningText != nil ? Color(evHex: 0xF59E0B) : theme.ink.opacity(0.72))
                                Text(data.secondaryDetailLine ?? "Mål \(story.target) %").font(.evLabel(11)).opacity(0.6)
                            }
                        }
                        .frame(maxHeight: .infinity)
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
            if data.design == .screen {
                EVScreenBatteryBar(story: data.story, height: 18)
            } else {
                EVChargeBar(story: data.story, accent: accent, ink: theme.ink, height: 5)
            }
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
        if renderingMode == .fullColor {
            switch design {
            case .garage: Color(evHex: 0x1C1D20)
            case .showroom: Color(evHex: 0xEDEFF1)
            case .port: Color(evHex: 0x0B0C0F)
            case .screen: Color(evHex: 0xE6E8EC)
            }
        }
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
            switch design {
            case .garage:
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    EVCarImage(story: story, design: design, size: .card)
                        .frame(width: min(w * 0.48, 178))
                        .position(x: w * 0.74, y: h * 0.4)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(story.sentence(name: name, overdue: overdue)).font(.evLabel(14)).foregroundStyle(accent)
                    EVThinPercent(text: story.socText, size: 48)
                    Spacer(minLength: 0)
                    HStack {
                        Text(story.facts(isStale: isStale))
                        Spacer(minLength: 6)
                        EVChargeClock(story: story, isStale: isStale)
                    }
                    .font(.evLabel(12))
                    EVChargeBar(story: story, accent: accent, ink: theme.ink).padding(.top, 8)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(EdgeInsets(top: 13, leading: 18, bottom: 15, trailing: 18))
            case .showroom:
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    EVWallNumber(story: story, size: h * 0.8)
                        .position(x: w * 0.68, y: h * 0.4)
                    EVCarImage(story: story, design: design, size: .card)
                        .frame(width: min(w * 0.41, 154))
                        .position(x: w * 0.76, y: h * 0.67)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(story.sentence(name: name, overdue: overdue)).font(.evLabel(14)).foregroundStyle(accent)
                    EVChargeClock(story: story, isStale: isStale, stackedSize: 42)
                    Spacer(minLength: 0)
                    Text(story.facts(isStale: isStale)).font(.evLabel(12))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(EdgeInsets(top: 13, leading: 18, bottom: 15, trailing: 18))
            case .port:
                if story.isTesla {
                    let hasClock = (story.phase == .planned && story.start != nil) || ((story.phase == .charging || story.phase == .finished) && story.end != nil)
                    EVChargePortBackdrop(story: story, layout: .card)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(story.sentence(name: name, overdue: overdue)).font(.evLabel(14)).foregroundStyle(accent)
                        if hasClock {
                            EVChargeClock(story: story, isStale: isStale, stackedSize: 44)
                        } else {
                            EVThinPercent(text: story.socText, size: 46)
                        }
                        Spacer(minLength: 0)
                        Text("\(story.socText) % · mål \(story.target) %").font(.evLabel(12))
                        Text(story.facts(isStale: isStale)).font(.evLabel(12)).opacity(0.72)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(EdgeInsets(top: 13, leading: 18, bottom: 13, trailing: 18))
                } else {
                    GeometryReader { geo in
                        let w = geo.size.width, h = geo.size.height
                        EVCarImage(story: story, design: design, size: .card)
                            .frame(width: min(w * 0.48, 178))
                            .position(x: w * 0.74, y: h * 0.4)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(story.sentence(name: name, overdue: overdue)).font(.evLabel(14)).foregroundStyle(accent)
                        EVThinPercent(text: story.socText, size: 48)
                        Spacer(minLength: 0)
                        HStack {
                            Text(story.facts(isStale: isStale))
                            Spacer(minLength: 6)
                            EVChargeClock(story: story, isStale: isStale)
                        }
                        .font(.evLabel(12))
                        EVChargeBar(story: story, accent: accent, ink: theme.ink).padding(.top, 8)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(EdgeInsets(top: 13, leading: 18, bottom: 15, trailing: 18))
                }
            case .screen:
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 10) {
                        EVCarImage(story: story, design: .screen, size: .card)
                            .frame(width: 96, height: 54)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(story.sentence(name: name, overdue: overdue)).font(.evLabel(14))
                            Text(story.facts(isStale: isStale)).font(.evLabel(12)).opacity(0.62)
                        }
                        Spacer(minLength: 4)
                        EVThinPercent(text: story.socText, size: 34)
                    }
                    Spacer(minLength: 6)
                    EVScreenBatteryBar(story: story, height: 26)
                    HStack {
                        Text("Mål \(story.target) %").opacity(0.62)
                        Spacer(minLength: 6)
                        EVChargeClock(story: story, isStale: isStale)
                    }
                    .font(.evLabel(12))
                    .padding(.top, 8)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(EdgeInsets(top: 12, leading: 16, bottom: 13, trailing: 16))
            }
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
