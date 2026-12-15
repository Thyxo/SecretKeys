import Foundation

/// Henter relæ-rummet hvert sekund (GET /r/{rum}) og melder, hvad tilskueren skriver.
/// Almindelige korte forespørgsler i stedet for SSE: det er det, uret håndterer mest stabilt.
final class UrPoller {
    var onPeek: ((UrPeek) -> Void)?
    var onOnline: ((Bool) -> Void)?

    private var timer: Timer?
    private var url: URL?
    private var busy = false
    private var fails = 0
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 5
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    static let defaultRelay = KeysConfig().relay

    static func roomURL(relay: String, room: String) -> URL? {
        let rm = KeysConfig.clean(room)
        guard rm.count >= 3 else { return nil }
        var r = relay.trimmingCharacters(in: .whitespaces)
        if r.isEmpty { r = defaultRelay }
        while r.hasSuffix("/") { r.removeLast() }
        return URL(string: r + "/r/" + rm)
    }

    /// Start (eller skift rum). Kaldes igen ved nyt rum.
    func start(relay: String, room: String, every: TimeInterval = 1.0) {
        stop()
        url = Self.roomURL(relay: relay, room: room)
        guard url != nil else { onOnline?(false); return }
        tick()
        let t = Timer(timeInterval: every, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let url, !busy else { return }
        busy = true
        session.dataTask(with: URLRequest(url: url, timeoutInterval: 5)) { [weak self] data, resp, _ in
            var st: [String: Any]?
            if ((resp as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2, let data,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                st = obj["state"] as? [String: Any] ?? obj
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                if let st {
                    self.fails = 0
                    self.onOnline?(true)
                    self.onPeek?(UrPeek.read(st))
                } else {
                    self.fails += 1
                    if self.fails >= 3 { self.onOnline?(false) }   // et enkelt tabt svar er ikke "offline"
                }
            }
        }.resume()
    }

    static func nowMs() -> Double { (Date().timeIntervalSince1970 * 1000).rounded() }
}
