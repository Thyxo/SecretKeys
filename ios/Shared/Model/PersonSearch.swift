import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Finder de mest kendte personer ud fra en del af navnet ("de morgan" → Augustus De Morgan, William De Morgan …).
/// Kilder: Wikipedia (dansk + engelsk) og Wikidata (er det et menneske, navn, beskrivelse).
/// Hvor kendt = antal sprog med en Wikipedia-side. (Sidevisninger dur ikke: svaret mangler dem for mange af siderne.)
/// Kun Foundation, og netværket gives med (`fetch`), så det kan testes.
struct PersonSearch {
    typealias Fetch = (URL) async throws -> Data
    let fetch: Fetch

    /// Mod den rigtige Wikipedia (appen og uret)
    static let live = PersonSearch { url in
        var r = URLRequest(url: url, timeoutInterval: 10)
        r.setValue("PeekNames/1", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: r)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    struct Found: Equatable {
        var people: [PersonGuess.Person] = []
        /// Ordet er mere kendt som noget andet (Paris), eller sidste ord er kun begyndt
        var weak = false
    }

    private struct Page { var title: String, item: String }
    private struct Human { var item: String, page: Int }

    // MARK: Regler (rene funktioner)

    /// Små bogstaver uden accenter og tegn: "De Morgan's" → "de morgans"
    static func fold(_ s: String) -> String { words(s).joined(separator: " ") }

    static func words(_ s: String) -> [String] {
        let t = s.lowercased().replacingOccurrences(of: "ø", with: "o").replacingOccurrences(of: "æ", with: "ae")
            .replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        return t.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Kan teksten være (en del af) et navn? 1–5 ord uden tal.
    static func couldBeName(_ s: String) -> Bool {
        let w = words(s)
        return (1...5).contains(w.count) && w.joined().count >= 3 && !s.contains(where: \.isNumber)
    }

    /// 2 = alle ord indgår helt i navnet, 1 = det sidste er kun begyndt, 0 = passer ikke
    static func match(_ q: String, _ name: String) -> Int {
        let ws = words(q), all = words(name)
        guard let last = ws.last else { return 0 }
        func whole(_ k: String) -> Bool { all.contains { $0 == k } }
        if ws.allSatisfy(whole) { return 2 }
        return last.count >= 2 && ws.dropLast().allSatisfy(whole) && all.contains { $0.hasPrefix(last) } ? 1 : 0
    }

    // MARK: Opslag

    /// Kaster kun, hvis intet svarede
    func find(_ q: String) async throws -> Found {
        // Med æ, ø og å, men uden tegn (søgningen har sine egne, fx "-" og ":")
        let term = q.split { !$0.isLetter && $0 != "'" }.joined(separator: " ")
        async let enTask = pages("en", term, 30)
        async let daTask = pages("da", term, 20)
        async let humanTask = humans(term, 20)
        let en = try? await enTask, da = try? await daTask, known = try? await humanTask
        if en == nil && da == nil && known == nil { throw URLError(.cannotConnectToHost) }

        var titles: [String: [String]] = [:], items: [String] = []
        for p in (da ?? []) + (en ?? []) {
            if titles[p.item] == nil { items.append(p.item) }
            let bare = p.title.hasSuffix(")") ? String(p.title.prefix { $0 != "(" }).trimmingCharacters(in: .whitespaces) : p.title
            titles[p.item, default: []].append(bare)
        }
        var human = Set((known ?? []).map(\.item))
        items += (known ?? []).map(\.item).filter { titles[$0] == nil }

        // Wikidata tager højst 50 ad gangen
        var entities: [[String: Any]] = []
        for i in stride(from: 0, to: items.count, by: 50) { entities += try await self.entities(Array(items[i..<min(items.count, i + 50)])) }
        let ask = entities.filter { !human.contains($0["id"] as? String ?? "") }.compactMap { $0["pageid"] as? Int }
        for i in stride(from: 0, to: ask.count, by: 40) {
            let ids = ask[i..<min(ask.count, i + 40)].map(String.init).joined(separator: "|")
            human.formUnion(try await humans("pageid:" + ids, 50).map(\.item))
        }

        // En dansk side tæller lidt ekstra: tilskueren er dansk
        var fame: [String: Double] = [:]
        for e in entities {
            guard let id = e["id"] as? String, let links = e["sitelinks"] as? [String: Any] else { continue }
            fame[id] = Double(links.count) * (links["dawiki"] == nil ? 1 : 1.5)
        }

        var found: [(person: PersonGuess.Person, score: Double, whole: Bool)] = []
        for e in entities {
            guard let id = e["id"] as? String, human.contains(id) else { continue }
            func text(_ key: String, _ lang: String) -> String? { ((e[key] as? [String: Any])?[lang] as? [String: Any])?["value"] as? String }
            func list(_ lang: String) -> [String] {
                (((e["aliases"] as? [String: Any])?[lang] as? [[String: Any]]) ?? []).compactMap { $0["value"] as? String }
            }
            let names = [text("labels", "da")].compactMap { $0 } + (titles[id] ?? []) + [text("labels", "en")].compactMap { $0 }
            guard let name = names.first else { continue }
            let own = names.map { Self.match(q, $0) }.max() ?? 0
            let alias = (list("da") + list("en")).map { Self.match(q, $0) }.max() ?? 0
            let m = max(own, alias)
            guard m > 0 else { continue }
            let score = (1 + (fame[id] ?? 0)) * (m == 2 ? 4 : 1) * (own == m ? 1 : 0.5)
            found.append((PersonGuess.Person(id: id, name: name, desc: text("descriptions", "da") ?? text("descriptions", "en") ?? ""), score, m == 2))
        }
        found.sort { $0.score > $1.score }
        guard let best = found.first else { return Found() }
        let key = Self.fold(q)
        let thing = fame.filter { v in !human.contains(v.key) && (titles[v.key] ?? []).contains { Self.fold($0) == key } }.values.max() ?? 0
        return Found(people: found.prefix(6).map(\.person), weak: !best.whole || thing * 4 > best.score)
    }

    private func pages(_ lang: String, _ term: String, _ limit: Int) async throws -> [Page] {
        let d = try await get("\(lang).wikipedia.org", ["action": "query", "generator": "search", "gsrsearch": term, "gsrlimit": "\(limit)",
                                                        "gsrnamespace": "0", "prop": "pageprops", "ppprop": "wikibase_item"])
        return ((d["query"] as? [String: Any])?["pages"] as? [[String: Any]] ?? []).compactMap {
            guard let title = $0["title"] as? String, let item = ($0["pageprops"] as? [String: Any])?["wikibase_item"] as? String else { return nil }
            return Page(title: title, item: item)
        }
    }

    /// Søg i Wikidata, kun blandt mennesker (P31 = Q5)
    private func humans(_ term: String, _ limit: Int) async throws -> [Human] {
        let d = try await get("www.wikidata.org", ["action": "query", "list": "search", "srsearch": "haswbstatement:P31=Q5 " + term,
                                                   "srlimit": "\(limit)", "srnamespace": "0", "srprop": "", "srinfo": ""])
        return ((d["query"] as? [String: Any])?["search"] as? [[String: Any]] ?? []).compactMap {
            guard let t = $0["title"] as? String else { return nil }
            return Human(item: t, page: $0["pageid"] as? Int ?? 0)
        }
    }

    private func entities(_ ids: [String]) async throws -> [[String: Any]] {
        let d = try await get("www.wikidata.org", ["action": "wbgetentities", "ids": ids.joined(separator: "|"),
                                                   "props": "info|labels|aliases|descriptions|sitelinks", "languages": "da|en"])
        let all = d["entities"] as? [String: Any] ?? [:]
        return ids.compactMap { all[$0] as? [String: Any] }
    }

    private func get(_ host: String, _ params: [String: String]) async throws -> [String: Any] {
        var c = URLComponents()
        c.scheme = "https"; c.host = host; c.path = "/w/api.php"
        c.queryItems = (["format": "json", "formatversion": "2"].merging(params) { $1 }).sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = c.url, let d = try JSONSerialization.jsonObject(with: try await fetch(url)) as? [String: Any],
              d["error"] == nil else { throw URLError(.badServerResponse) }
        return d
    }
}
