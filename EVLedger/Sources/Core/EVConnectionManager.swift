import Foundation
import Network
import Observation

enum EVConnKind: String, Sendable {
    case home = "Hjemme"
    case outside = "Udefra"
}

/// Overvåger netværksskift (Wi-Fi ↔ mobildata) og vælger automatisk hurtigste EV Ledger-adresse.
@MainActor @Observable
final class EVConnectionManager {
    struct Choice: Sendable {
        let url: String
        let kind: EVConnKind
        let health: EVHealthResult
    }

    private(set) var activeKind: EVConnKind?
    private(set) var activeURL: String?
    private(set) var latencyMs: Int?
    private(set) var serverVersion: String?
    private(set) var pathName: String = "Netværk"
    private(set) var pathOK: Bool = true
    private(set) var lastChecks: [EVHealthResult] = []

    var onNetworkChange: (() -> Void)?

    private let monitor = NWPathMonitor()
    private var lastSignature = ""
    private var debounceTask: Task<Void, Never>?

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let sig = Self.signature(path)
            let name = Self.interfaceName(path)
            let ok = path.status == .satisfied
            Task { @MainActor in
                self?.handlePathChange(sig: sig, name: name, ok: ok)
            }
        }
        monitor.start(queue: DispatchQueue(label: "dk.evledger.netpath"))
    }

    private nonisolated static func signature(_ p: NWPath) -> String {
        let ifs = p.availableInterfaces.map { "\($0.type)" }.joined(separator: ",")
        let gws = p.gateways.map { "\($0)" }.joined(separator: ",")
        return "\(p.status)|\(ifs)|\(gws)|\(p.isExpensive)"
    }

    private nonisolated static func interfaceName(_ p: NWPath) -> String {
        if p.status != .satisfied { return "Ingen forbindelse" }
        if p.usesInterfaceType(.wifi) { return "Wi-Fi" }
        if p.usesInterfaceType(.cellular) { return "Mobildata" }
        if p.usesInterfaceType(.wiredEthernet) { return "Kabel" }
        return "Netværk"
    }

    private func handlePathChange(sig: String, name: String, ok: Bool) {
        pathName = name
        pathOK = ok
        let isFirst = lastSignature.isEmpty
        guard sig != lastSignature else { return }
        lastSignature = sig
        if isFirst { return }
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.onNetworkChange?()
        }
    }

    /// Automatisk valg: prøver hjemme (hurtigt 2s) og udefra parallelt. Hvis hjemme svarer lidt senere,
    /// kaldes `onLateHome` så appen kan skifte stille til lokal LAN-forbindelse.
    func resolve(
        home: String,
        outside: String,
        mode: EVConnectionMode,
        onLateHome: (@MainActor (Choice) -> Void)? = nil
    ) async -> Choice? {
        let cleanHome = EVSharedSettings.normalizeURL(home)
        let cleanOut = EVSharedSettings.normalizeURL(outside)
        lastChecks = []

        switch mode {
        case .home:
            guard !cleanHome.isEmpty else { return clear() }
            let h = await EVAPIClient.healthCheck(cleanHome, timeout: 5)
            lastChecks = [h]
            return h.ok ? accept(Choice(url: cleanHome, kind: .home, health: h)) : clear()
        case .outside:
            guard !cleanOut.isEmpty else { return clear() }
            let o = await EVAPIClient.healthCheck(cleanOut, timeout: 7)
            lastChecks = [o]
            return o.ok ? accept(Choice(url: cleanOut, kind: .outside, health: o)) : clear()
        case .auto:
            break
        }

        if cleanHome.isEmpty && !cleanOut.isEmpty {
            let o = await EVAPIClient.healthCheck(cleanOut, timeout: 7)
            lastChecks = [o]
            return o.ok ? accept(Choice(url: cleanOut, kind: .outside, health: o)) : clear()
        }
        if !cleanHome.isEmpty && cleanOut.isEmpty {
            let h = await EVAPIClient.healthCheck(cleanHome, timeout: 5)
            lastChecks = [h]
            return h.ok ? accept(Choice(url: cleanHome, kind: .home, health: h)) : clear()
        }
        guard !cleanHome.isEmpty else { return clear() }

        let homeTask = Task { await EVAPIClient.healthCheck(cleanHome, timeout: 5.5) }
        let outTask = Task { await EVAPIClient.healthCheck(cleanOut, timeout: 7.5) }

        let quickHome = await withTaskGroup(of: EVHealthResult?.self) { group -> EVHealthResult? in
            group.addTask { await homeTask.value }
            group.addTask {
                try? await Task.sleep(for: .seconds(2))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }

        if let h = quickHome, h.ok {
            outTask.cancel()
            lastChecks = [h]
            return accept(Choice(url: cleanHome, kind: .home, health: h))
        }

        let o = await outTask.value
        if o.ok {
            lastChecks = [quickHome ?? EVHealthResult(ok: false, ms: 2000, version: nil, url: cleanHome, message: "Ingen lokalt svar inden for 2 s"), o]
            if quickHome == nil, let onLateHome {
                Task { @MainActor [weak self] in
                    let late = await homeTask.value
                    guard late.ok else { return }
                    let choice = Choice(url: cleanHome, kind: .home, health: late)
                    self?.lastChecks = [late]
                    _ = self?.accept(choice)
                    onLateHome(choice)
                }
            }
            return accept(Choice(url: cleanOut, kind: .outside, health: o))
        }

        let h = await homeTask.value
        lastChecks = [h, o]
        if h.ok {
            return accept(Choice(url: cleanHome, kind: .home, health: h))
        }
        return clear()
    }

    private func accept(_ c: Choice) -> Choice {
        activeURL = c.url
        activeKind = c.kind
        latencyMs = c.health.ms
        serverVersion = c.health.version
        EVSharedSettings.lastGoodURL = c.url
        return c
    }

    private func clear() -> Choice? {
        latencyMs = nil
        return nil
    }
}
