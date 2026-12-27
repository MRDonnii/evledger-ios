import ActivityKit
import SwiftUI
import WidgetKit

/// Ladning på låseskærmen og i Dynamic Island. Kun information: et tryk åbner appen.
struct EVChargeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: EVChargeAttributes.self) { context in
            let theme = EVTheme(design: context.state.design)
            EVChargeCardView(name: context.attributes.vehicleName, story: context.state, isStale: context.isStale)
                .activityBackgroundTint(theme.paper)
                .activitySystemActionForegroundColor(theme.ink)
                .widgetURL(Self.url)
        } dynamicIsland: { context in
            let story = context.state
            let overdue = context.isStale && story.phase == .planned
            // Dynamic Island er altid sort, så her bruges de lyse farver uanset design
            let accent = EVTheme(design: .garage).accent(story)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    EVThinPercent(text: story.socText, size: 44)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    EVChargeClock(story: story, isStale: context.isStale, stackedSize: 32, alignment: .trailing)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text(story.sentence(name: context.attributes.vehicleName, overdue: overdue)).foregroundStyle(accent)
                            Spacer(minLength: 6)
                            Text(story.facts(isStale: context.isStale)).opacity(0.8)
                        }
                        .font(.evLabel(12))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        if story.design == .screen {
                            EVScreenBatteryBar(story: story, height: 10, cornerRadius: 3, darkTrack: true)
                        } else {
                            EVChargeBar(story: story, accent: accent, ink: .white, height: 6)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                }
            } compactLeading: {
                switch story.design {
                case .port:
                    EVPortGlowDot(color: accent)
                case .screen:
                    EVScreenBatteryBar(story: story, height: 14, cornerRadius: 3.5, darkTrack: true)
                        .frame(width: 40, height: 14)
                case .garage, .showroom:
                    EVCarImage(story: story, design: .garage, size: .mini)
                        .frame(width: 34, height: 20)
                }
            } compactTrailing: {
                Text(story.islandText(isStale: context.isStale))
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(accent)
            } minimal: {
                Text(story.socText)
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(accent)
            }
            .keylineTint(accent)
            .widgetURL(Self.url)
        }
    }

    private static let url = URL(string: "evledger://overview")
}
