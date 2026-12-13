import Foundation

/// Én Server-Sent Event.
struct SSEEvent: Equatable {
    var event: String = "message"
    var data: String
    var id: String?
}

/// Minimal SSE-parser (WHATWG-reglerne vi har brug for).
/// - `data:` over flere linjer samles med "\n"
/// - tom linje = dispatch
/// - linjer der starter med ":" er kommentarer
/// - `id:` gemmes, `retry:` ignoreres
/// Fodr enten hele chunks (`feed`) eller enkelte linjer uden linjeskift (`feedLine`).
final class SSEParser {
    private var pending = ""          // ufærdig linje fra sidste chunk
    private var dataLines: [String] = []
    private var eventType = ""
    private var lastId: String?
    private var sawCR = false

    func feed(_ chunk: String) -> [SSEEvent] {
        var out: [SSEEvent] = []
        for ch in chunk.unicodeScalars {
            if ch == "\n" || ch == "\r" {
                // "\r\n" tæller som ét linjeskift
                if ch == "\n" && sawCR { sawCR = false; continue }
                sawCR = (ch == "\r")
                if let e = feedLine(pending) { out.append(e) }
                pending = ""
            } else {
                sawCR = false
                pending.unicodeScalars.append(ch)
            }
        }
        return out
    }

    /// En hel linje uden linjeskift. Returnerer et event, når linjen er tom og der er data.
    func feedLine(_ line: String) -> SSEEvent? {
        if line.isEmpty {
            defer { dataLines = []; eventType = "" }
            guard !dataLines.isEmpty else { return nil }
            return SSEEvent(event: eventType.isEmpty ? "message" : eventType,
                            data: dataLines.joined(separator: "\n"), id: lastId)
        }
        if line.hasPrefix(":") { return nil }
        let field: Substring, value: Substring
        if let i = line.firstIndex(of: ":") {
            field = line[..<i]
            var v = line[line.index(after: i)...]
            if v.hasPrefix(" ") { v = v.dropFirst() }
            value = v
        } else {
            field = Substring(line); value = ""
        }
        switch field {
        case "data": dataLines.append(String(value))
        case "event": eventType = String(value)
        case "id": lastId = String(value)
        default: break   // retry og ukendte felter
        }
        return nil
    }

    func reset() { pending = ""; dataLines = []; eventType = ""; sawCR = false }
}
