import Foundation

/// Serverens bud på, hvilken knap der lyser (beta.24). Ældre servere sender ikke feltet.
/// Uden `button` kan objektet ikke læses, og så bruges bilens lademodus i stedet.
struct EVVehicleStatus: Codable, Sendable, Equatable {
    let code: String?
    let button: String

    enum CodingKeys: String, CodingKey {
        case code, button
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        button = try c.decode(String.self, forKey: .button)
        code = try? c.decodeIfPresent(String.self, forKey: .code)
    }
}

enum EVLitButton: String, Sendable {
    case smart, now, stop
}

/// Reglerne for knapperne, samlet så app, genveje og prøver bruger de samme.
enum EVChargeRules {
    /// Smart er vejen tilbage til bilens normale plan, så en valgt prisgrænse ikke går tabt.
    static func smartValue(currentMode: String?, defaultMode: String?) -> String {
        let priceCap = EVChargeMode.priceCap.rawValue
        if currentMode == priceCap || defaultMode == priceCap { return priceCap }
        return EVChargeMode.smart.rawValue
    }

    /// Serveren bestemmer, når den sender status. "" og "manual" tænder ingen knap.
    static func litButton(status: EVVehicleStatus?, chargeMode: String) -> EVLitButton? {
        if let status { return EVLitButton(rawValue: status.button) }
        switch EVChargeMode(rawValue: chargeMode) ?? .smart {
        case .smart, .priceCap, .schedule, .solar: return EVLitButton.smart
        case .now: return EVLitButton.now
        case .pause, .off: return EVLitButton.stop
        case .manual: return nil
        }
    }

    /// Teksten fra en genvej oversat til serverens værdi. nil betyder ukendt tekst.
    static func shortcutMode(_ text: String, currentMode: String?, defaultMode: String?) -> String? {
        switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "smart": return smartValue(currentMode: currentMode, defaultMode: defaultMode)
        case "price_cap": return EVChargeMode.priceCap.rawValue
        case "now", "lad nu": return EVChargeMode.now.rawValue
        case "stop", "pause", "off": return EVChargeMode.pause.rawValue
        default: return nil
        }
    }

    /// Rækken under ladekortet. Hjemme er Stop-knappen den eneste måde at stoppe på,
    /// så rækken er væk, mens der lades. Ude kan opladningen stadig stoppes her.
    static func portRowCommand(away: Bool, carCharging: Bool, anyCharging: Bool) -> String? {
        if away { return carCharging ? "charge_stop" : "open_charge_port" }
        return anyCharging ? nil : "open_charge_port"
    }

    /// Målet sendes kun, når det er ændret; ellers sletter serveren "kun denne gang"-målet.
    static func changedTarget(chosen: Double, opened: Double) -> Int? {
        let value = Int(chosen.rounded())
        return value == Int(opened.rounded()) ? nil : value
    }
}
