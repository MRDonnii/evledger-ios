import SwiftUI
import UIKit
import LocalAuthentication
import Observation

/// Face ID-lås og privatlivsdække i et eget UIWindow over alt andet (sheets, webvisninger og app-skifteren).
@MainActor @Observable
final class LockController {
    private(set) var machine: LockMachine
    var message: String?

    @ObservationIgnored private var window: UIWindow?

    init() {
        self.machine = LockMachine(
            enabled: EVSharedSettings.faceIDLock,
            hideInSwitcher: EVSharedSettings.hideInSwitcher,
            lockAfter: TimeInterval(EVSharedSettings.lockAfter)
        )
    }

    var locked: Bool { machine.locked }
    var authenticating: Bool { machine.authenticating }
    var lockEnabled: Bool { machine.enabled }

    func reloadSettings() {
        machine.hideInSwitcher = EVSharedSettings.hideInSwitcher
        machine.lockAfter = TimeInterval(EVSharedSettings.lockAfter)
        if EVSharedSettings.faceIDLock {
            machine.enabled = true
        } else {
            machine.disable()
        }
        updateWindow()
    }

    func start() {
        machine.launch()
        updateWindow()
        promptIfNeeded()
    }

    func scenePhase(_ phase: ScenePhase) {
        switch phase {
        case .inactive: machine.scene(.inactive)
        case .background: machine.scene(.background)
        case .active: machine.scene(.active)
        @unknown default: return
        }
        updateWindow()
        promptIfNeeded()
    }

    func lockNow() {
        machine.lockNow()
        updateWindow()
    }

    private func promptIfNeeded() {
        guard machine.shouldPrompt, UIApplication.shared.applicationState == .active else { return }
        machine.promptHandled()
        Task { await unlock() }
    }

    var canAuthenticate: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func unlock() async {
        let ctx = LAContext()
        ctx.localizedCancelTitle = "Annullér"
        ctx.localizedFallbackTitle = "Brug kode"
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            message = "Telefonen har ingen kode, så Face ID-låsen er slået fra."
            EVSharedSettings.faceIDLock = false
            machine.disable()
            updateWindow()
            return
        }
        machine.beginAuth()
        updateWindow()
        var ok = false
        do {
            ok = try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Lås EV Ledger op")
            message = nil
        } catch let e as LAError {
            message = Self.errorText(for: e)
        } catch {
            message = error.localizedDescription
        }
        machine.endAuth(success: ok)
        updateWindow()
    }

    /// Bruges før følsomme handlinger (fx lås bil op, åbn bagagerum/frunk, genstart ladeboks).
    func authenticateSensitive(reason: String) async -> Bool {
        guard EVSharedSettings.requireAuthForSensitive else { return true }
        let ctx = LAContext()
        ctx.localizedCancelTitle = "Annullér"
        ctx.localizedFallbackTitle = "Brug kode"
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        machine.beginAuth()
        defer {
            machine.endAuth(success: false)
            updateWindow()
        }
        do {
            return try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }

    static func errorText(for e: LAError) -> String? {
        switch e.code {
        case .userCancel, .appCancel, .systemCancel, .userFallback: return nil
        case .biometryLockout: return "\(EVBiometry.name) er spærret – brug din iPhone-kode."
        case .biometryNotEnrolled: return "\(EVBiometry.name) er ikke sat op på enheden."
        case .biometryNotAvailable: return "\(EVBiometry.name) er ikke tilgængelig."
        case .passcodeNotSet: return "Enheden har ingen kode."
        case .authenticationFailed: return "Godkendelse mislykkedes – prøv igen."
        default: return e.localizedDescription
        }
    }

    private func updateWindow() {
        if machine.showsWindow {
            if window == nil, let scene = Self.activeScene() {
                let w = UIWindow(windowScene: scene)
                w.windowLevel = .alert + 1
                let host = UIHostingController(rootView: EVLockOverlayView(lock: self))
                host.view.backgroundColor = .clear
                host.view.accessibilityViewIsModal = true
                w.rootViewController = host
                window = w
            }
            window?.isHidden = false
            if machine.locked { window?.makeKey() }
        } else if let w = window {
            w.isHidden = true
            window = nil
            Self.activeScene()?.windows.first { $0.windowLevel == .normal }?.makeKey()
        }
    }

    static func activeScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }
}

struct EVLockOverlayView: View {
    let lock: LockController

    var body: some View {
        ZStack {
            EVBackgroundView()
            VStack(spacing: 22) {
                Spacer()
                Image("LaunchGlyph")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: EVColors.emerald.opacity(0.35), radius: 22, y: 8)

                if lock.locked {
                    VStack(spacing: 16) {
                        VStack(spacing: 4) {
                            Text("EV Ledger er låst")
                                .font(.title3.weight(.bold))
                            Text("Bekræft med \(EVBiometry.name) for at fortsætte")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Button {
                            Task { await lock.unlock() }
                        } label: {
                            Label("Lås op med \(EVBiometry.name)", systemImage: EVBiometry.symbol)
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(maxWidth: 280, minHeight: 52)
                                .background(
                                    LinearGradient(colors: [EVColors.emerald, EVColors.cyan], startPoint: .leading, endPoint: .trailing),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(EVPressButtonStyle(cornerRadius: 16))
                        .disabled(lock.authenticating)

                        if let msg = lock.message {
                            Text(msg)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 280)
                        }
                    }
                    .padding(24)
                    .evCard(cornerRadius: 26, accent: EVColors.emerald)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                Spacer()
                Spacer()
            }
            .padding(.horizontal, 24)
        }
        .preferredColorScheme(.dark)
        .animation(.easeOut(duration: 0.2), value: lock.locked)
    }
}

enum EVBiometry {
    private static var type: LABiometryType {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return ctx.biometryType
    }

    static var hasBiometry: Bool { type != .none }

    static var name: String {
        switch type {
        case .faceID: "Face ID"
        case .touchID: "Touch ID"
        case .opticID: "Optic ID"
        default: "kode"
        }
    }

    static var symbol: String {
        switch type {
        case .faceID: "faceid"
        case .touchID: "touchid"
        case .opticID: "opticid"
        default: "lock.fill"
        }
    }
}
