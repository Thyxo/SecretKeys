import Foundation

// Hvad der starter nedtællingen (rul til rigtig tid) på låseskærmen, og hvor på skærmen. Testes i Tests/main.swift.

/// Et område som del af skærmen (0–1)
struct ClockArea: Codable, Equatable {
    var x = 0.3, y = 0.35, w = 0.4, h = 0.2

    /// Mindste side, så fingeren kan ramme
    static let least = 0.15

    /// Holdt inden for skærmen
    var kept: ClockArea {
        var a = self
        a.w = min(1, max(Self.least, w)); a.h = min(1, max(Self.least / 2, h))
        a.x = min(1 - a.w, max(0, x)); a.y = min(1 - a.h, max(0, y))
        return a
    }

    func contains(_ px: Double, _ py: Double) -> Bool { px >= x && px <= x + w && py >= y && py <= y + h }
    func meets(_ o: ClockArea) -> Bool { x < o.x + o.w && o.x < x + w && y < o.y + o.h && o.y < y + h }
}

enum ClockTrigger {
    static let touches: [(id: String, name: String)] = [
        ("double", "2 tryk"), ("single", "1 tryk"), ("triple", "3 tryk"), ("hold", "Hold ½ sek."), ("two", "Tryk med 2 fingre"), ("none", "Ingen berøring"),
    ]
    static let places: [(id: String, name: String)] = [
        ("clock", "Uret"), ("left", "Venstre side"), ("right", "Højre side"), ("bottom", "Nederst"), ("all", "Hele skærmen"), ("own", "Eget område"),
    ]
    static let volumes: [(id: String, name: String)] = [("none", "Fra"), ("down", "Lyd ned"), ("up", "Lyd op"), ("both", "Begge")]

    static func name(_ list: [(id: String, name: String)], _ id: String) -> String { list.first { $0.id == id }?.name ?? "" }

    /// Uret: hele bredden, fra lige over det lave ur til under det valgte
    static func clock(y: Double, size: Double) -> ClockArea {
        let top = min(104, 104 + y), bottom = max(209, 114 + y + size + 10)
        return ClockArea(x: 0, y: top / 852, w: 1, h: (bottom - top) / 852)
    }

    static func area(_ p: ClockPlan, clockY: Double, clockSize: Double) -> ClockArea {
        switch p.rollPlace {
        case "left": return ClockArea(x: 0, y: 0.25, w: 0.3, h: 0.6)
        case "right": return ClockArea(x: 0.7, y: 0.25, w: 0.3, h: 0.6)
        case "bottom": return ClockArea(x: 0, y: 0.7, w: 1, h: 0.3)
        case "all": return ClockArea(x: 0, y: 0, w: 1, h: 1)
        case "own": return p.rollArea.kept
        default: return clock(y: clockY, size: clockSize)
        }
    }
}

extension LockSettings {
    /// Hvor på låseskærmen en berøring starter nedtællingen
    var clockTouchArea: ClockArea { ClockTrigger.area(clock, clockY: Double(clockY), clockSize: Double(clockSize)) }

    /// Et langt tryk på uret kan kun ét: starter det nedtællingen, er det usynlige tastatur fra
    var clockHoldTaken: Bool {
        clock.roll && clock.pad && clock.rollTouch == "hold" && clockTouchArea.meets(ClockTrigger.clock(y: Double(clockY), size: Double(clockSize)))
    }
}

/// Sekunder skrevet frit: "4", "2,5", "0.8". Op til en time.
enum Seconds {
    static func parse(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if t.isEmpty { return 0 }
        guard t.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }), let v = Double(t.hasSuffix(".") ? t + "0" : t) else { return nil }
        return min(3600, v)
    }

    static func text(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        return (r == r.rounded() ? String(Int(r)) : String(r)).replacingOccurrences(of: ".", with: ",")
    }
}
