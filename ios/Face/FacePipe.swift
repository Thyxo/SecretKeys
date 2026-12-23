// Reservevejen mellem app og ur: et privat, krypteret rum i relæet, når iPhone og ur ikke kan tale direkte sammen.
// Relæets status viser alle rum, og en skive kan indeholde egne billeder. Derfor er alt krypteret (AES-GCM) med en nøgle,
// som uret laver, og som kun sendes direkte til iPhonen.
import CryptoKit
import Foundation

final class FacePipe {
    let secret: String
    let relay: String
    private let base: String
    private let key: SymmetricKey
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 8
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    init?(relay: String, secret: String) {
        guard let k = Data(base64Encoded: secret), k.count == 32 else { return nil }
        var r = relay.trimmingCharacters(in: .whitespaces)
        while r.hasSuffix("/") { r.removeLast() }
        guard r.hasPrefix("http") else { return nil }
        self.secret = secret
        self.relay = relay
        key = SymmetricKey(data: k)
        let name = SHA256.hash(data: Data("rum".utf8) + k).prefix(9).map { String(format: "%02x", $0) }.joined()
        base = r + "/r/ur-" + name
    }

    static func newSecret() -> String {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.base64EncodedString()
    }

    /// Skriv ét felt. `at` er i relæets enhed (ms): en ældre værdi overskriver ikke en nyere.
    func post(_ suffix: String = "", field: String, at: Double, _ data: Data) async -> Bool {
        guard let u = URL(string: base + suffix), let box = try? AES.GCM.seal(data, using: key).combined,
              let body = try? JSONSerialization.data(withJSONObject: [field: ["at": at, "d": box.base64EncodedString()] as [String: Any]]) else { return false }
        var r = URLRequest(url: u)
        r.httpMethod = "POST"
        r.setValue("text/plain", forHTTPHeaderField: "Content-Type")
        r.httpBody = body
        guard let (_, resp) = try? await session.data(for: r) else { return false }
        return ((resp as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2
    }

    /// Alle felter i rummet. nil = intet svar.
    func get(_ suffix: String = "") async -> [String: (at: Double, data: Data)]? {
        guard let u = URL(string: base + suffix), let (d, resp) = try? await session.data(from: u),
              ((resp as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2,
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let st = o["state"] as? [String: Any] else { return nil }
        var out: [String: (at: Double, data: Data)] = [:]
        for (k, v) in st {
            guard let f = v as? [String: Any], let at = RelayCodec.num(f["at"]), let s = f["d"] as? String, let raw = Data(base64Encoded: s),
                  let box = try? AES.GCM.SealedBox(combined: raw), let plain = try? AES.GCM.open(box, using: key) else { continue }
            out[k] = (at, plain)
        }
        return out
    }

    func delete(_ suffix: String) async {
        guard let u = URL(string: base + suffix) else { return }
        var r = URLRequest(url: u)
        r.httpMethod = "DELETE"
        _ = try? await session.data(for: r)
    }
}
