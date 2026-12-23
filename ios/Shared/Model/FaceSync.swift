import Foundation

// Synk af urskiver mellem appen og uret, uden om hvordan bytes'ene kommer frem (testes i Tests/main.swift).
// Uret henter selv: det melder, hvad det har, og appen svarer med det første, der mangler, i bidder.

/// En bid af en pakke (FacePack som JSON)
struct FacePart: Equatable {
    var id: String
    var rev: Double
    var index: Int
    var count: Int
    var data: Data

    var dict: [String: Any] { ["id": id, "rev": rev, "i": index, "n": count, "d": data] }

    init(id: String, rev: Double, index: Int, count: Int, data: Data) {
        self.id = id; self.rev = rev; self.index = index; self.count = count; self.data = data
    }

    init?(_ d: [String: Any]) {
        guard let id = d["id"] as? String, let rev = d["rev"] as? Double, let i = d["i"] as? Int, let n = d["n"] as? Int,
              let data = d["d"] as? Data, i >= 0, i < n else { return nil }
        self.init(id: id, rev: rev, index: i, count: n, data: data)
    }
}

enum FaceSync {
    /// Et svar i WatchConnectivity må højst fylde 64 KB
    static let directChunk = 40_000
    /// Relæet tager højst 16.000 tegn ad gangen (krypteret og som base64 fylder en bid 4/3)
    static let relayChunk = 10_500
    /// Et rum i relæet har plads til 32 felter
    static let perRoom = 28

    static func split(_ d: Data, _ size: Int) -> [Data] {
        guard !d.isEmpty else { return [] }
        return stride(from: 0, to: d.count, by: size).map { d.subdata(in: $0..<min(d.count, $0 + size)) }
    }

    /// Den skive, uret skal have nu, og hvilken bid. Den valgte skive først. `resume` = det, uret er i gang med.
    static func next(_ designs: [FaceDesign], have: [String: Double], current: String,
                     resume: (id: String, rev: Double, index: Int)?) -> (design: FaceDesign, index: Int)? {
        let missing = FaceID.missing(designs, have: have)
        if let r = resume, let d = missing.first(where: { $0.id == r.id && $0.rev == r.rev }) { return (d, r.index) }
        return (missing.first { $0.id == current } ?? missing.first).map { ($0, 0) }
    }

    /// Navnet på det rum i relæet, bid nr. `index` ligger i (efter forbindelsens eget navn)
    static func roomSuffix(_ id: String, _ index: Int) -> String { "-\(id)-\(index / perRoom)" }
}

/// Samler bidderne på uret
struct FaceAssembler {
    private(set) var id = ""
    private(set) var rev = 0.0
    private var parts: [Data] = []

    /// Det næste, der mangler af den pakke, der er i gang
    var resume: (id: String, rev: Double, index: Int)? { id.isEmpty ? nil : (id, rev, parts.count) }

    /// Svarer med hele pakken, når den sidste bid er kommet
    mutating func add(_ p: FacePart) -> Data? {
        if p.id != id || p.rev != rev || p.index == 0 {
            reset()
            guard p.index == 0 else { return nil }
            id = p.id
            rev = p.rev
        }
        guard p.index == parts.count else { return nil }
        parts.append(p.data)
        guard parts.count == p.count else { return nil }
        let all = parts.reduce(into: Data()) { $0.append($1) }
        reset()
        return all
    }

    mutating func reset() { id = ""; rev = 0; parts = [] }
}

/// Det, appen lægger i relæet til uret (krypteret)
struct FaceManifest: Codable, Equatable {
    struct Pack: Codable, Equatable { var id: String, rev: Double, count: Int }
    var at: Double                  // sekunder
    var room: String
    var relay: String
    var face: String
    var faceAt: Double
    var designs: [String]
    var packs: [Pack] = []
    var live = false

    /// Samme form som svaret, uret får direkte fra iPhonen
    var context: [String: Any] {
        ["at": at, "room": room, "relay": relay, "face": face, "faceAt": faceAt, "designs": designs, "live": live]
    }
}

/// Urets melding til appen
struct FaceReport: Codable, Equatable {
    var have: [String: Double] = [:]
    var images: [String] = []
    var w = 0.0, h = 0.0
    var face = "activity"
    var faceAt = 0.0
    var at = 0.0                    // sekunder
    /// Nøglen til den private forbindelse i relæet. Sendes kun direkte fra uret til iPhonen.
    var secret: String?
    var version = 0

    var dict: [String: Any] {
        var d: [String: Any] = ["have": have, "images": images, "w": w, "h": h, "face": face, "faceAt": faceAt, "at": at, "v": version]
        if let secret { d["secret"] = secret }
        return d
    }

    init() {}

    init?(_ d: [String: Any]) {
        guard let h = d["have"] as? [String: Double] else { return nil }
        have = h
        images = d["images"] as? [String] ?? []
        w = d["w"] as? Double ?? 0
        self.h = d["h"] as? Double ?? 0
        face = d["face"] as? String ?? "activity"
        faceAt = d["faceAt"] as? Double ?? 0
        at = d["at"] as? Double ?? 0
        secret = d["secret"] as? String
        version = d["v"] as? Int ?? 0
    }

    /// Udgaven af synk. 2.0 havde ingen (0) og kan ikke hente selv.
    static let current = 1
}
