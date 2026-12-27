import SwiftUI
import WidgetKit
import AppIntents

// Widget-paletten: selvstændige widgets ved siden af "Bilens batteri". Kun information: et tryk åbner appen.

struct EVHomeWidgetBundle: WidgetBundle {
    var body: some Widget {
        EVHomeWidget()
        EVNextChargeWidget()
        EVPriceWidget()
        EVRangeWidget()
        EVAllCarsWidget()
    }
}

struct EVLockWidgetBundle: WidgetBundle {
    var body: some Widget {
        EVLockScreenWidget()
        EVPriceLockWidget()
    }
}

private let evOpenURL = URL(string: "evledger://overview")

// MARK: - Hjemmeskærm

struct EVNextChargeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: EVShared.nextChargeWidgetKind, intent: SelectEVVehicleIntent.self, provider: EVWidgetProvider()) { entry in
            EVNextChargeEntryView(entry: entry)
                .containerBackground(for: .widget) { EVRoomBackground(design: entry.design) }
        }
        .configurationDisplayName("Næste ladning")
        .description("Hvornår bilen lader, hvor meget og til hvilken pris.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

struct EVPriceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: EVShared.priceWidgetKind, intent: SelectEVVehicleIntent.self, provider: EVWidgetProvider()) { entry in
            EVPriceEntryView(entry: entry)
                .containerBackground(for: .widget) { EVRoomBackground(design: entry.design) }
        }
        .configurationDisplayName("Elpriser")
        .description("Prisen nu, de billigste timer og planlagt ladning.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct EVRangeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: EVShared.rangeWidgetKind, intent: SelectEVVehicleIntent.self, provider: EVWidgetProvider()) { entry in
            EVRangeEntryView(entry: entry)
                .containerBackground(for: .widget) { EVRoomBackground(design: entry.design) }
        }
        .configurationDisplayName("Rækkevidde")
        .description("Hvor langt bilen kan køre, og batteriet.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

struct SelectEVDesignIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Design"
    static let description = IntentDescription("Vælg design til widgetten.")

    @Parameter(title: "Design", default: .app) var design: EVDesignChoice

    init() {}
}

struct EVAllCarsProvider: AppIntentTimelineProvider {
    private let cars = EVWidgetProvider()

    func placeholder(in context: Context) -> EVWidgetEntry { cars.placeholder(in: context) }

    func snapshot(for configuration: SelectEVDesignIntent, in context: Context) async -> EVWidgetEntry {
        var entry = await cars.snapshot(for: SelectEVVehicleIntent(), in: context)
        entry.design = configuration.design.design
        return entry
    }

    func timeline(for configuration: SelectEVDesignIntent, in context: Context) async -> Timeline<EVWidgetEntry> {
        var intent = SelectEVVehicleIntent()
        intent.design = configuration.design
        return await cars.timeline(for: intent, in: context)
    }
}

struct EVAllCarsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: EVShared.allCarsWidgetKind, intent: SelectEVDesignIntent.self, provider: EVAllCarsProvider()) { entry in
            EVAllCarsEntryView(entry: entry)
                .containerBackground(for: .widget) { EVRoomBackground(design: entry.design) }
        }
        .configurationDisplayName("Alle biler")
        .description("Batteri og status for alle biler på kontoen.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

// MARK: - Låseskærm

struct EVPriceLockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: EVShared.priceLockWidgetKind, intent: SelectEVVehicleIntent.self, provider: EVWidgetProvider()) { entry in
            EVPriceLockEntryView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Elpris nu")
        .description("Elprisen lige nu på låseskærmen.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Fra tidslinjen til visningerne

extension EVWidgetEntry {
    /// "Næste ladning" følger den bil, der lader eller skal i gang, hvis der ikke er valgt en
    var chargeData: EVCarWidgetData? {
        guard let snapshot,
              let v = EVWidgetData.vehicle(in: snapshot.state, chosen: vehicleID, preferred: EVSharedSettings.widgetVehicleID,
                                           preferCharge: true, now: date)
        else { return nil }
        return EVWidgetData.car(snapshot, vehicle: v, design: design, now: date)
    }

    var priceOutlook: EVPriceOutlook? {
        snapshot.flatMap { EVPriceOutlook(snapshot: $0, car: chargeData, design: design, now: date) }
    }

    /// Ærlig forklaring, når der ikke er noget at vise
    var missing: EVMissing {
        guard let snapshot else { return EVSharedSettings.isConfigured ? .noConnection : .signedOut }
        return snapshot.state.vehicles.isEmpty ? .noCar : .noPrices
    }
}

private struct EVNextChargeEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EVWidgetEntry

    var body: some View {
        Group {
            if let data = entry.chargeData {
                if family == .systemSmall { EVNextChargeSmallView(data: data, now: entry.date) }
                else { EVNextChargeMediumView(data: data, now: entry.date) }
            } else {
                EVEmptyView(missing: entry.missing, design: entry.design)
            }
        }
        .widgetURL(evOpenURL)
    }
}

private struct EVPriceEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EVWidgetEntry

    var body: some View {
        Group {
            if let outlook = entry.priceOutlook {
                switch family {
                case .systemSmall: EVPriceSmallView(outlook: outlook)
                case .systemMedium: EVPriceMediumView(outlook: outlook)
                default: EVPriceLargeView(outlook: outlook, now: entry.date)
                }
            } else {
                EVEmptyView(missing: entry.snapshot == nil ? entry.missing : .noPrices, design: entry.design)
            }
        }
        .widgetURL(evOpenURL)
    }
}

private struct EVRangeEntryView: View {
    let entry: EVWidgetEntry

    var body: some View {
        Group {
            if let data = entry.data {
                EVRangeSmallView(data: data)
            } else {
                EVEmptyView(missing: entry.missing, design: entry.design)
            }
        }
        .widgetURL(evOpenURL)
    }
}

private struct EVAllCarsEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EVWidgetEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, !snapshot.state.vehicles.isEmpty {
                let cars = snapshot.state.sortedVehicles.map {
                    EVWidgetData.car(snapshot, vehicle: $0, design: entry.design, now: entry.date)
                }
                if family == .systemMedium { EVAllCarsMediumView(cars: cars, design: entry.design) }
                else { EVAllCarsLargeView(cars: cars, design: entry.design) }
            } else {
                EVEmptyView(missing: entry.missing, design: entry.design)
            }
        }
        .widgetURL(evOpenURL)
    }
}

private struct EVPriceLockEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EVWidgetEntry

    var body: some View {
        Group {
            if let outlook = entry.priceOutlook {
                switch family {
                case .accessoryCircular: EVPriceCircularView(outlook: outlook)
                case .accessoryRectangular: EVPriceRectangularView(outlook: outlook)
                default: EVPriceInlineView(outlook: outlook)
                }
            } else {
                switch family {
                case .accessoryCircular: Image(systemName: "bolt.slash.fill").font(.title2)
                default: Label("Ingen elpris", systemImage: "bolt.slash.fill")
                }
            }
        }
        .privacySensitive(!EVSharedSettings.showOnLockScreen)
        .widgetURL(evOpenURL)
    }
}
