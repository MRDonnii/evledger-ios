import Foundation
import Security

/// Fælles konstanter og lagring delt mellem hovedappen og WidgetKit-udvidelsen.
enum EVShared {
    static let appGroup = "group.dk.evledger.app.ev7x2q"
    static let bundleID = "dk.evledger.app.ev7x2q"
    static let homeWidgetKind = "EVLedgerHomeWidget"
    static let lockWidgetKind = "EVLedgerLockWidget"

    static var hasAppGroup: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) != nil
    }

    static let defaults: UserDefaults = hasAppGroup ? (UserDefaults(suiteName: appGroup) ?? .standard) : .standard

    static var containerURL: URL {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            return url
        }
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }

    static var cacheDir: URL {
        let dir = containerURL.appendingPathComponent("evledger-cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

enum EVConnectionMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case auto = "auto"
    case home = "home"
    case outside = "outside"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "Automatisk"
        case .home: "Kun hjemme (LAN)"
        case .outside: "Kun udefra"
        }
    }
}

enum EVThemeSetting: String, CaseIterable, Identifiable, Codable, Sendable {
    case dark = "dark"
    case auto = "auto"
    case light = "light"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .dark: "Mørk"
        case .auto: "Følg iOS"
        case .light: "Lys"
        }
    }
}

enum EVTab: String, CaseIterable, Identifiable, Sendable {
    case overview
    case map
    case ledger
    case devices
    case settings

    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: "Overblik"
        case .map: "Kort"
        case .ledger: "Regnskab"
        case .devices: "Biler"
        case .settings: "Indstillinger"
        }
    }
    var symbol: String {
        switch self {
        case .overview: "bolt.car.fill"
        case .map: "map.fill"
        case .ledger: "chart.bar.doc.horizontal.fill"
        case .devices: "ev.charger.fill"
        case .settings: "gearshape.fill"
        }
    }
}

/// Fælles brugerindstillinger i App Group UserDefaults.
enum EVSharedSettings {
    private static var d: UserDefaults { EVShared.defaults }

    private enum K {
        static let homeURL = "ev.homeURL"
        static let outsideURL = "ev.outsideURL"
        static let connectionMode = "ev.connectionMode"
        static let lastGoodURL = "ev.lastGoodURL"
        static let selectedVehicleID = "ev.selectedVehicleID"
        static let widgetVehicleID = "ev.widgetVehicleID"
        static let faceIDLock = "ev.faceIDLock"
        static let hideInSwitcher = "ev.hideInSwitcher"
        static let lockAfter = "ev.lockAfter"
        static let requireAuthSensitive = "ev.requireAuthSensitive"
        static let showOnLockScreen = "ev.showOnLockScreen"
        static let themeSetting = "ev.themeSetting"
        static let pendingTab = "ev.pendingTab"
        static let onboardingDone = "ev.onboardingDone"
        static let username = "ev.username"
        static let userRole = "ev.userRole"
    }

    static var homeURL: String {
        get { d.string(forKey: K.homeURL) ?? "" }
        set { d.set(normalizeURL(newValue), forKey: K.homeURL) }
    }

    static var outsideURL: String {
        get { d.string(forKey: K.outsideURL) ?? "" }
        set { d.set(normalizeURL(newValue), forKey: K.outsideURL) }
    }

    static var connectionMode: EVConnectionMode {
        get { EVConnectionMode(rawValue: d.string(forKey: K.connectionMode) ?? "auto") ?? .auto }
        set { d.set(newValue.rawValue, forKey: K.connectionMode) }
    }

    static var lastGoodURL: String? {
        get { d.string(forKey: K.lastGoodURL) }
        set { d.set(newValue, forKey: K.lastGoodURL) }
    }

    static var selectedVehicleID: String? {
        get { d.string(forKey: K.selectedVehicleID) }
        set { d.set(newValue, forKey: K.selectedVehicleID) }
    }

    static var widgetVehicleID: String? {
        get { d.string(forKey: K.widgetVehicleID) }
        set { d.set(newValue, forKey: K.widgetVehicleID) }
    }

    static var faceIDLock: Bool {
        get { d.bool(forKey: K.faceIDLock) }
        set { d.set(newValue, forKey: K.faceIDLock) }
    }

    static var hideInSwitcher: Bool {
        get { d.object(forKey: K.hideInSwitcher) == nil ? true : d.bool(forKey: K.hideInSwitcher) }
        set { d.set(newValue, forKey: K.hideInSwitcher) }
    }

    /// Sekunder i baggrunden før lås slår til (0, 60, 300, 900)
    static var lockAfter: Int {
        get { d.object(forKey: K.lockAfter) == nil ? 0 : d.integer(forKey: K.lockAfter) }
        set { d.set(newValue, forKey: K.lockAfter) }
    }

    static var requireAuthForSensitive: Bool {
        get { d.object(forKey: K.requireAuthSensitive) == nil ? true : d.bool(forKey: K.requireAuthSensitive) }
        set { d.set(newValue, forKey: K.requireAuthSensitive) }
    }

    static var showOnLockScreen: Bool {
        get { d.object(forKey: K.showOnLockScreen) == nil ? true : d.bool(forKey: K.showOnLockScreen) }
        set { d.set(newValue, forKey: K.showOnLockScreen) }
    }

    static var themeSetting: EVThemeSetting {
        get { EVThemeSetting(rawValue: d.string(forKey: K.themeSetting) ?? "dark") ?? .dark }
        set { d.set(newValue.rawValue, forKey: K.themeSetting) }
    }

    static var pendingTab: String? {
        get { d.string(forKey: K.pendingTab) }
        set { d.set(newValue, forKey: K.pendingTab) }
    }

    static var onboardingDone: Bool {
        get { d.bool(forKey: K.onboardingDone) }
        set { d.set(newValue, forKey: K.onboardingDone) }
    }

    static var username: String {
        get { d.string(forKey: K.username) ?? "" }
        set { d.set(newValue, forKey: K.username) }
    }

    static var userRole: String {
        get { d.string(forKey: K.userRole) ?? "admin" }
        set { d.set(newValue, forKey: K.userRole) }
    }

    static var isConfigured: Bool {
        (!homeURL.isEmpty || !outsideURL.isEmpty) && (EVKeychain.get(.apiKey) != nil || EVKeychain.get(.sessionToken) != nil)
    }

    static func normalizeURL(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        if !s.isEmpty && !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") {
            let isLocal = s.hasPrefix("10.") || s.hasPrefix("192.168.") || s.hasPrefix("172.") || s.hasPrefix("localhost") || s.contains(".local")
            s = (isLocal ? "http://" : "https://") + s
        }
        return s
    }
}

/// Delt iOS Keychain mellem hovedapp og WidgetKit-udvidelsen.
/// Læsbar efter første oplåsning (så widgets kan opdatere mens telefonen er låst) og aldrig i cloud-backup.
enum EVKeychain {
    enum Key: String {
        case apiKey = "ev.apiKey"
        case sessionToken = "ev.sessionToken"
    }

    static var accessGroup: String? {
        guard let prefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String,
              !prefix.isEmpty, !prefix.hasPrefix("$(") else {
            return nil
        }
        return prefix + "dk.evledger.shared"
    }

    private static func baseQuery(_ key: Key, group: String?) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "dk.evledger",
            kSecAttrAccount as String: key.rawValue,
        ]
        if let group { q[kSecAttrAccessGroup as String] = group }
        return q
    }

    static func get(_ key: Key) -> String? {
        for group in [accessGroup, nil] {
            var q = baseQuery(key, group: group)
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
            var out: AnyObject?
            if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
               let data = out as? Data,
               let str = String(data: data, encoding: .utf8), !str.isEmpty {
                return str
            }
            if group == nil { break }
        }
        return nil
    }

    @discardableResult
    static func set(_ value: String?, for key: Key) -> Bool {
        for group in [accessGroup, nil] {
            SecItemDelete(baseQuery(key, group: group) as CFDictionary)
            if group == nil { break }
        }
        guard let value, !value.isEmpty else { return true }
        for group in [accessGroup, nil] {
            var q = baseQuery(key, group: group)
            q[kSecValueData as String] = Data(value.utf8)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            if SecItemAdd(q as CFDictionary, nil) == errSecSuccess {
                return true
            }
            if group == nil { break }
        }
        return false
    }

    static func clearAll() {
        set(nil, for: .apiKey)
        set(nil, for: .sessionToken)
    }
}

enum EVAppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }
    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
