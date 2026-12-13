import Foundation

/// Hemmelige swipes på forslagsbjælken. Tilskueren ser intet ske. Hvilket greb der gør hvad, vælges i appen.
enum BarGesture: String, CaseIterable {
    case down1, down2, down3, right, left

    var label: String {
        switch self {
        case .down1: return "Swipe ned på 1. ord"
        case .down2: return "Swipe ned på 2. ord"
        case .down3: return "Swipe ned på 3. ord"
        case .right: return "Swipe mod højre på bjælken"
        case .left: return "Swipe mod venstre på bjælken"
        }
    }

    /// Klassificér en bevægelse (pt) fra start til slut. `slot` = 0, 1, 2 (hvilket ord den startede på).
    static func classify(dx: Double, dy: Double, slot: Int) -> BarGesture? {
        let ax = abs(dx), ay = abs(dy)
        if dy > 18, ay > ax * 1.2 {
            return [.down1, .down2, .down3][max(0, min(2, slot))]
        }
        if ax > 45, ax > ay * 1.5 {
            return dx > 0 ? .right : .left
        }
        return nil
    }
}

enum GestureAction: String, CaseIterable {
    case none, force, nextWord, peek, cursor, ghost, toolbar, info, shortcut, panic

    var label: String {
        switch self {
        case .none: return "Ingenting"
        case .force: return "Force til/fra"
        case .nextWord: return "Næste force-ord"
        case .peek: return "Peek til/fra"
        case .cursor: return "Markør-peek til/fra"
        case .ghost: return "Spøgelse skriver"
        case .toolbar: return "Åbn hemmelig værktøjslinje"
        case .info: return "Åbn info-menu"
        case .shortcut: return "Kør genvej"
        case .panic: return "Panik (alt fra)"
        }
    }

    static let defaults: [BarGesture: GestureAction] = [
        .down1: .force, .down2: .toolbar, .down3: .ghost, .right: .nextWord, .left: .panic,
    ]
}
