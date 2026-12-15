import Foundation

/// Læser App Group-navnene fra den indlejrede signatur-profil (embedded.mobileprovision).
/// WatchBridge og andre signerings-værktøjer kan give gruppen et nyt navn uden at skrive det i Info.plist
/// (som SideStore gør med `ALTAppGroups`), så vi læser navnet dér, hvor iOS selv har det.
enum Provision {
    /// Profilen er en signeret pakke med en almindelig XML-plist indeni.
    static func groups(in data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return [] }
        let xml = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: xml, format: nil) as? [String: Any],
              let ent = plist["Entitlements"] as? [String: Any] else { return [] }
        return ent["com.apple.security.application-groups"] as? [String] ?? []
    }

    /// Grupperne i denne bundles profil (appen eller tastaturet)
    static func bundleGroups(_ bundle: Bundle = .main) -> [String] {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [] }
        return groups(in: data)
    }
}
