import Foundation
import Security

/// Fælles konstanter og lagring delt mellem hovedappen og WidgetKit-udvidelsen.
enum EVShared {
    /// Kommer fra build-indstillingen APP_GROUP (via Info.plist), så den kun står ét sted.
    static let appGroup: String = {
        if let group = Bundle.main.object(forInfoDictionaryKey: "EVAppGroup") as? String,
           !group.isEmpty, !group.hasPrefix("$(") {
            return group
        }
        return "group.dk.evledger.app.ev7x2q"
    }()
    static let homeWidgetKind = "EVLedgerHomeWidget"
    static let lockWidgetKind = "EVLedgerLockWidget"
    static let nextChargeWidgetKind = "EVLedgerNextChargeWidget"
    static let priceWidgetKind = "EVLedgerPriceWidget"
    static let rangeWidgetKind = "EVLedgerRangeWidget"
    static let allCarsWidgetKind = "EVLedgerAllCarsWidget"
    static let priceLockWidgetKind = "EVLedgerPriceLockWidget"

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

/// Fælles brugerindstillinger i App Group UserDefaults. Det, widgets skal bruge, spejles også i den
/// delte Keychain, så de virker uden App Group.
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
        static let widgetDesign = "ev.widgetDesign"
        static let liveActivityEnabled = "ev.liveActivityEnabled"
        static let pendingTab = "ev.pendingTab"
        static let onboardingDone = "ev.onboardingDone"
        static let username = "ev.username"
        static let userRole = "ev.userRole"
    }

    private static func mirrored(_ key: String, _ keychain: EVKeychain.Key) -> String? {
        d.string(forKey: key) ?? EVKeychain.get(keychain)
    }

    private static func storeMirrored(_ value: String?, _ key: String, _ keychain: EVKeychain.Key) {
        if let value, !value.isEmpty {
            d.set(value, forKey: key)
        } else {
            d.removeObject(forKey: key)
        }
        EVKeychain.set(value, for: keychain)
    }

    /// Ved opgradering fra 1.0.1/2 ligger adresser og widgetvalg kun i appens egne indstillinger.
    /// Kør fra hovedappen efter login. Bevar eksisterende valg, når der ikke er en lokal værdi.
    static func mirrorExistingWidgetSettings() {
        let keys: [EVKeychain.Key] = [.homeURL, .outsideURL, .connectionMode, .widgetVehicleID, .showOnLockScreen, .widgetDesign]
        for key in keys {
            guard d.object(forKey: key.rawValue) != nil else { continue }
            let desired: String?
            if key == .showOnLockScreen {
                desired = d.bool(forKey: key.rawValue) ? "1" : "0"
            } else {
                desired = d.string(forKey: key.rawValue).flatMap { $0.isEmpty ? nil : $0 }
            }
            if EVKeychain.get(key) != desired {
                EVKeychain.set(desired, for: key)
            }
        }
    }

    static var homeURL: String {
        get { mirrored(K.homeURL, .homeURL) ?? "" }
        set { storeMirrored(normalizeURL(newValue), K.homeURL, .homeURL) }
    }

    static var outsideURL: String {
        get { mirrored(K.outsideURL, .outsideURL) ?? "" }
        set { storeMirrored(normalizeURL(newValue), K.outsideURL, .outsideURL) }
    }

    static var connectionMode: EVConnectionMode {
        get { EVConnectionMode(rawValue: mirrored(K.connectionMode, .connectionMode) ?? "auto") ?? .auto }
        set { storeMirrored(newValue.rawValue, K.connectionMode, .connectionMode) }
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
        get { mirrored(K.widgetVehicleID, .widgetVehicleID) }
        set { storeMirrored(newValue, K.widgetVehicleID, .widgetVehicleID) }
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
        get {
            if d.object(forKey: K.showOnLockScreen) != nil { return d.bool(forKey: K.showOnLockScreen) }
            return EVKeychain.get(.showOnLockScreen) != "0"
        }
        set {
            d.set(newValue, forKey: K.showOnLockScreen)
            EVKeychain.set(newValue ? "1" : "0", for: .showOnLockScreen)
        }
    }

    static var widgetDesign: EVWidgetDesign {
        get { mirrored(K.widgetDesign, .widgetDesign).flatMap(EVWidgetDesign.init(rawValue:)) ?? .garage }
        set { storeMirrored(newValue.rawValue, K.widgetDesign, .widgetDesign) }
    }

    static var liveActivityEnabled: Bool {
        get { d.object(forKey: K.liveActivityEnabled) == nil ? true : d.bool(forKey: K.liveActivityEnabled) }
        set { d.set(newValue, forKey: K.liveActivityEnabled) }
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
        // Spejling af indstillinger, så widgets kan læse dem uden App Group
        case homeURL = "ev.homeURL"
        case outsideURL = "ev.outsideURL"
        case connectionMode = "ev.connectionMode"
        case widgetVehicleID = "ev.widgetVehicleID"
        case widgetDesign = "ev.widgetDesign"
        case showOnLockScreen = "ev.showOnLockScreen"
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
