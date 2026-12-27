import SwiftUI
import WidgetKit

/// Hjemmeskærm. Kun information: et tryk hvor som helst åbner appen.
struct EVHomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EVWidgetEntry

    var body: some View {
        Group {
            if let data = entry.data {
                switch family {
                case .systemSmall: EVCarSmallView(data: data)
                case .systemMedium: EVCarMediumView(data: data)
                case .systemExtraLarge: EVCarExtraLargeView(data: data)
                default: EVCarLargeView(data: data)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("EV Ledger").font(.evThin(28))
                    Text("Åbn appen for at forbinde").font(.evLabel(13)).opacity(0.8)
                }
                .foregroundStyle(EVTheme(design: entry.design).ink)
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .widgetURL(URL(string: "evledger://overview"))
    }
}

/// Låseskærm: rund, bred og linjen over uret.
struct EVLockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EVWidgetEntry

    var body: some View {
        Group {
            if EVSharedSettings.showOnLockScreen {
                content
            } else {
                content.privacySensitive()
            }
        }
        .widgetURL(URL(string: "evledger://overview"))
    }

    @ViewBuilder
    private var content: some View {
        if let data = entry.data {
            let story = data.story
            switch family {
            case .accessoryCircular: EVLockCircularView(story: story, stale: data.staleSince != nil)
            case .accessoryRectangular: EVLockRectangularView(story: story, staleSince: data.staleSince, overdue: data.overdue)
            default: Label("\(story.socText) % · \(data.staleSince.map { EVFormat.seen($0) } ?? data.status)", systemImage: data.staleSince == nil ? story.symbol : "clock")
            }
        } else {
            Label("EV Ledger", systemImage: "bolt.car.fill")
        }
    }
}
