import Foundation

/// Relæ-klient (samme kontrakt som Fake Google/Peek): GET /r/{rum}/events (SSE), POST /r/{rum} (patch).
/// SSE læses byte for byte, fordi `bytes.lines` springer de tomme linjer over, som er SSE's dispatch-signal.
final class KeysRelay {
    enum Status: String { case off, connecting, online, offline }

    var onState: (([String: Any]) -> Void)?
    var onStatus: ((Status) -> Void)?

    private var task: Task<Void, Never>?
    private(set) var base: URL?
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 60
        c.timeoutIntervalForResource = 24 * 3600
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    static func roomURL(relay: String, room: String) -> URL? {
        let rm = KeysConfig.clean(room)
        guard rm.count >= 3 else { return nil }
        var r = relay.trimmingCharacters(in: .whitespaces)
        while r.hasSuffix("/") { r.removeLast() }
        return URL(string: r + "/r/" + rm)
    }

    func configure(relay: String, room: String) {
        base = Self.roomURL(relay: relay, room: room)
    }

    /// Start lytning (SSE). Kald `configure` først.
    func listen() {
        stop()
        guard let base else { emit(.off); return }
        task = Task { [weak self] in await self?.loop(base) }
    }

    func stop() { task?.cancel(); task = nil }

    private func emit(_ s: Status) {
        DispatchQueue.main.async { self.onStatus?(s) }
    }

    private func loop(_ base: URL) async {
        let delays: [Double] = [0.5, 1, 2, 5]
        var attempt = 0
        while !Task.isCancelled {
            if attempt == 0 { emit(.connecting) }
            do {
                var req = URLRequest(url: base.appendingPathComponent("events"))
                req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                let (bytes, resp) = try await session.bytes(for: req)
                guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                emit(.online)
                attempt = 0
                let parser = SSEParser()
                var buf: [UInt8] = []
                for try await b in bytes {
                    if b == 0x0A {
                        var line = String(decoding: buf, as: UTF8.self)
                        if line.hasSuffix("\r") { line.removeLast() }
                        buf.removeAll(keepingCapacity: true)
                        if let ev = parser.feedLine(line),
                           let d = ev.data.data(using: .utf8),
                           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                            let st = obj["state"] as? [String: Any] ?? [:]
                            DispatchQueue.main.async { self.onState?(st) }
                        }
                    } else {
                        buf.append(b)
                    }
                }
            } catch {
                if Task.isCancelled { return }
            }
            if Task.isCancelled { return }
            emit(.offline)
            let d = delays[min(attempt, delays.count - 1)]
            attempt += 1
            try? await Task.sleep(nanoseconds: UInt64(d * 1_000_000_000))
        }
    }

    /// POST et patch (felter merges i rummet, NSNull sletter). Fejl ignoreres stille (aldrig synligt for tilskueren).
    /// `urgent`: tastaturet er ved at lukke. Bed iOS om lidt tid, så beskeden når ud, før udvidelsen fryses.
    func send(_ patch: [String: Any], urgent: Bool = false, done: ((Bool) -> Void)? = nil) {
        guard let base, let body = try? JSONSerialization.data(withJSONObject: patch) else { done?(false); return }
        var finished: DispatchSemaphore?
        if urgent {
            let sem = DispatchSemaphore(value: 0)
            finished = sem
            ProcessInfo.processInfo.performExpiringActivity(withReason: "send") { expired in
                if !expired { _ = sem.wait(timeout: .now() + 6) }
            }
        }
        var req = URLRequest(url: base, timeoutInterval: 6)
        req.httpMethod = "POST"
        req.setValue("text/plain", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        session.dataTask(with: req) { _, resp, err in
            let ok = err == nil && ((resp as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2
            finished?.signal()
            if let done { DispatchQueue.main.async { done(ok) } }
        }.resume()
    }

    /// Hent rummets state én gang. nil = intet svar (net, relæ eller rum).
    func fetchState(_ done: @escaping ([String: Any]?) -> Void) {
        guard let base else { done(nil); return }
        session.dataTask(with: URLRequest(url: base, timeoutInterval: 6)) { data, resp, _ in
            var st: [String: Any]?
            if ((resp as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2, let data,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                st = obj["state"] as? [String: Any] ?? obj
            }
            DispatchQueue.main.async { done(st) }
        }.resume()
    }

    /// Hent rummets state én gang (bruges når tastaturet åbner, før SSE er forbundet)
    func fetch(_ done: @escaping ([String: Any]) -> Void) {
        guard let base else { return }
        session.dataTask(with: URLRequest(url: base, timeoutInterval: 6)) { data, _, _ in
            guard let data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            let st = obj["state"] as? [String: Any] ?? obj
            DispatchQueue.main.async { done(st) }
        }.resume()
    }

    /// Push-notifikation via ntfy (til din anden telefon og dens ur). `done` får true ved HTTP 2xx. Fejl er tavse.
    static func notify(_ cfg: KeysConfig, text: String, done: ((Bool) -> Void)? = nil) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let s = cfg.notifyURL, let url = URL(string: s) else { done?(false); return }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.httpMethod = "POST"
        req.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data(t.prefix(1000).utf8)
        URLSession.shared.dataTask(with: req) { _, resp, err in
            let ok = err == nil && ((resp as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2
            DispatchQueue.main.async { done?(ok) }
        }.resume()
    }
}
