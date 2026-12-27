import SwiftUI

/// EV Ledger – Smart Charge designsystem (mørkt natblå + emerald/cyan accent + fuld Light Mode & Liquid Glass).
enum EVColors {
    static let emerald = Color(red: 0.06, green: 0.73, blue: 0.51)   // #10B981
    static let cyan = Color(red: 0.22, green: 0.74, blue: 0.97)      // #38BDF8
    static let amber = Color(red: 0.96, green: 0.62, blue: 0.04)     // #F59E0B
    static let danger = Color(red: 0.94, green: 0.27, blue: 0.27)    // #EF4444
    static let muted = Color(red: 0.58, green: 0.64, blue: 0.72)     // #94A3B8

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.043, green: 0.067, blue: 0.102) : Color(red: 0.945, green: 0.961, blue: 0.976)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.075, green: 0.110, blue: 0.165) : Color.white
    }

    static func cardElevated(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.102, green: 0.149, blue: 0.220) : Color(red: 0.965, green: 0.976, blue: 0.988)
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.085) : Color.black.opacity(0.08)
    }

    static func primaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white : Color(red: 0.06, green: 0.09, blue: 0.16)
    }

    static func secondaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.64) : Color(red: 0.32, green: 0.39, blue: 0.48)
    }
}

struct EVBackgroundView: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            EVColors.background(scheme).ignoresSafeArea()
            if scheme == .dark {
                RadialGradient(
                    colors: [EVColors.cyan.opacity(0.11), EVColors.emerald.opacity(0.05), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 420
                )
                .ignoresSafeArea()
            }
        }
    }
}

struct EVCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var cornerRadius: CGFloat = 22
    var accent: Color? = nil

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(EVColors.card(scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(accent?.opacity(0.45) ?? EVColors.border(scheme), lineWidth: accent != nil ? 1.2 : 1)
                    )
                    .shadow(color: scheme == .dark ? .black.opacity(0.28) : .black.opacity(0.05), radius: 14, y: 6)
            )
    }
}

extension View {
    func evCard(cornerRadius: CGFloat = 22, accent: Color? = nil) -> some View {
        modifier(EVCardModifier(cornerRadius: cornerRadius, accent: accent))
    }
}

/// Responsiv knapstil med 100 % trykflade (også i ScrollView) og tydelig tryk-feedback.
struct EVPressButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 15

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.975 : 1.0)
            .opacity(configuration.isPressed ? 0.84 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Genbrugelig animeret batteriring til både Overblik og Widgets.
struct EVBatteryRing: View {
    let soc: Int
    let targetSoc: Int?
    let rangeKm: Double?
    let isCharging: Bool
    var size: CGFloat = 92
    var lineWidth: CGFloat = 7.5
    var showLabels: Bool = true

    private var progress: Double { min(1, max(0, Double(soc) / 100.0)) }
    private var ringColor: Color {
        if isCharging { return EVColors.emerald }
        if soc <= 15 { return EVColors.danger }
        if soc <= 30 { return EVColors.amber }
        return EVColors.cyan
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(ringColor.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [ringColor.opacity(0.75), ringColor]),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.45), value: progress)

            if showLabels {
                VStack(spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        if isCharging {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: size * 0.14, weight: .bold))
                                .foregroundStyle(EVColors.emerald)
                        }
                        Text("\(soc)")
                            .font(.system(size: size * 0.27, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("%")
                            .font(.system(size: size * 0.13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    if let rangeKm, rangeKm > 0 {
                        Text("\(Int(rangeKm.rounded())) km")
                            .font(.system(size: size * 0.13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    if let targetSoc {
                        Text("Mål \(targetSoc) %")
                            .font(.system(size: size * 0.115, weight: .semibold))
                            .foregroundStyle(ringColor)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    if isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: size * 0.17, weight: .bold))
                            .foregroundStyle(EVColors.emerald)
                    }
                    Text("\(soc)%")
                        .font(.system(size: size * 0.25, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
            }
        }
        .frame(width: size, height: size)
    }
}
