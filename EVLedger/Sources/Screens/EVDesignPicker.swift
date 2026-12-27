import SwiftUI

/// Vælg mellem de fire widget-designs ved at trykke på dem. Viser din egen bil, hvis der er data.
struct EVDesignPicker: View {
    @Binding var design: EVWidgetDesign
    let vehicle: EVVehicle?
    let charger: EVCharger?
    let state: EVState?

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(EVWidgetDesign.allCases) { option in
                Button {
                    design = option
                } label: {
                    VStack(spacing: 8) {
                        EVCarSmallView(data: data(option))
                            .background(EVRoomBackground(design: option))
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .strokeBorder(design == option ? EVColors.emerald : Color.primary.opacity(0.15), lineWidth: design == option ? 3 : 1)
                            )
                        Label(option.title, systemImage: design == option ? "checkmark.circle.fill" : "circle")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .foregroundStyle(design == option ? EVColors.emerald : Color.secondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Design: \(option.title)")
                .accessibilityAddTraits(design == option ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.vertical, 6)
    }

    private func data(_ option: EVWidgetDesign) -> EVCarWidgetData {
        let now = Date()
        var story = EVChargeStory(phase: .charging, soc: 71, target: 80, end: now.addingTimeInterval(9000), kw: 11, updatedAt: now, isTesla: true)
        if let vehicle, let state {
            story = EVChargeStory(vehicle: vehicle, charger: charger, currency: state.currency, now: now)
        }
        story.design = option
        return EVCarWidgetData(name: vehicle?.name ?? "Bilen", story: story, design: option, rangeKm: vehicle?.rangeKm ?? 306,
                               readyBy: vehicle?.readyBy ?? "06:30", priceNow: state?.priceNow, slots: [], blocks: [], staleSince: nil)
    }
}
