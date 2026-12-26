import SwiftUI
import WidgetKit
import AppIntents

// MARK: - iOS 18+ Kontrolcenter & Låseskærm-handlingsknapper

@available(iOS 18.0, *)
struct EVSmartChargeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "dk.evledger.control.chargenow") {
            ControlWidgetButton(action: SetChargeModeIntent(vehicleID: "", mode: "now")) {
                Label("Lad nu", systemImage: "bolt.car.fill")
            }
        }
        .displayName("EV Ledger · Lad nu")
        .description("Starter øjeblikkelig opladning på din primære elbil.")
    }
}

@available(iOS 18.0, *)
struct EVClimateControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "dk.evledger.control.climate") {
            ControlWidgetButton(action: ToggleClimateIntent(vehicleID: "", turnOn: true)) {
                Label("Kabinevarme", systemImage: "fan.fill")
            }
        }
        .displayName("EV Ledger · Kabinevarme")
        .description("Starter kabinevarme/klimaanlæg på din elbil.")
    }
}

@available(iOS 18.0, *)
struct EVOpenAppControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "dk.evledger.control.open") {
            ControlWidgetButton(action: OpenEVTabIntent(tab: .overview)) {
                Label("EV Ledger", systemImage: "ev.charger.fill")
            }
        }
        .displayName("Åbn EV Ledger")
        .description("Åbner EV Ledger – Smart Charge direkte på Overblik.")
    }
}
