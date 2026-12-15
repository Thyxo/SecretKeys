import Foundation

/// Gemmer indstillingerne. Begge mål (app og tastatur) skriver til deres egen UserDefaults og,
/// hvis den findes, til App Group'en. Ved indlæsning vinder kopien med højest `rev`.
/// SideStore/AltStore omdøber App Groups (tilføjer team-id) og skriver de rigtige navne i Info.plist under `ALTAppGroups`.
enum Store {
    static let defaultGroup = "group.dk.thyxo.secretkeys"
    static let key = "secretkeys.config.v1"
    static let handledKey = "secretkeys.handled.v1"

    static var groupID: String? {
        var ids = (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]) ?? []
        // WatchBridge m.fl.: det rigtige navn står kun i signatur-profilen (vores grupper først)
        let prov = Provision.bundleGroups()
        ids += prov.filter { $0.contains("secretkeys") } + prov
        ids.append(defaultGroup)
        return ids.first { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil }
    }

    static var shared: UserDefaults? { groupID.flatMap { UserDefaults(suiteName: $0) } }
    static var hasSharedGroup: Bool { shared != nil }

    static func read(_ d: UserDefaults?) -> KeysConfig? {
        guard let data = d?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(KeysConfig.self, from: data)
    }

    static func load() -> KeysConfig {
        let a = read(.standard), b = read(shared)
        switch (a, b) {
        case let (x?, y?): return y.rev > x.rev ? y : x
        case let (x?, nil): return x
        case let (nil, y?): return y
        default: return KeysConfig()
        }
    }

    /// Gem. `bump` = sæt rev til nu (en ændring, der skal vinde over andre kopier).
    @discardableResult
    static func save(_ c: KeysConfig, bump: Bool = true) -> KeysConfig {
        var c = c
        if bump { c.rev = max(c.rev + 1, RelayCodec.nowMs()) }
        if let d = try? JSONEncoder().encode(c) {
            UserDefaults.standard.set(d, forKey: key)
            shared?.set(d, forKey: key)
        }
        return c
    }

    // Tastaturet melder sig (via App Group), så appen kan vise "fuld adgang" uden net
    static let seenKey = "secretkeys.keyboard.seen.v1"

    static func reportKeyboard(fullAccess: Bool) {
        shared?.set(["at": RelayCodec.nowMs(), "full": fullAccess], forKey: seenKey)
    }

    static var keyboardReport: (at: Double, full: Bool)? {
        guard let d = shared?.dictionary(forKey: seenKey), let at = RelayCodec.num(d["at"]) else { return nil }
        return (at, d["full"] as? Bool ?? false)
    }

    // Kommandoer der allerede er udført (så de ikke køres igen, når tastaturet genåbnes)
    static var handled: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: handledKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue.suffix(40)), forKey: handledKey) }
    }
}
