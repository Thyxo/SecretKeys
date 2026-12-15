import UIKit

/// Farver målt på ref/*.png (iOS 26). Alle taster har samme farve i iOS 26 (også shift/slet/retur).
struct Theme {
    /// Næsten usynlig fyldfarve. iOS ignorerer tryk på helt gennemsigtige punkter i et tastatur
    /// (død plads mellem tasterne), så baggrunden må aldrig være .clear.
    // Sort, ikke grå: iOS blander i lineært lys, så selv 1 % grå ses som en lys bar oven på mørkt glas.
    static let touchable = UIColor(white: 0, alpha: 0.012)

    let dark: Bool

    private static func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a)
    }

    // Mørk: iOS 26 tegner tasterne som hvidt med lav dækning oven på glasset, så de følger baggrunden.
    // Målt: 60 på Noters sorte baggrund (22) og 67 på glas over et tapet (27) → hvid 17,5 %.
    var key: UIColor { dark ? UIColor(white: 1, alpha: 0.175) : .white }
    /// Popup-boblen skal være uigennemsigtig (den dækker tasten)
    var popupFill: UIColor { dark ? Self.rgb(64, 64, 64) : .white }
    var keyPressed: UIColor { dark ? Self.rgb(112, 112, 112) : Self.rgb(188, 191, 197) }
    var specialPressed: UIColor { dark ? Self.rgb(172, 172, 172) : Self.rgb(178, 181, 188) }
    var text: UIColor { dark ? .white : .black }
    var barText: UIColor { dark ? Self.rgb(171, 171, 172) : Self.rgb(37, 37, 41) }
    var separator: UIColor { dark ? Self.rgb(64, 64, 66) : Self.rgb(186, 188, 192) }
    // Forslags-pillen: målt 115 på glas (27) i iOS 26 → hvid 38,6 %
    var pill: UIColor { dark ? UIColor(white: 1, alpha: 0.386) : .white }
    var lang: UIColor { dark ? Self.rgb(125, 125, 125) : Self.rgb(140, 140, 144) }
    var background: UIColor { dark ? Self.rgb(22, 22, 23) : Self.rgb(222, 223, 226) }
    var blue: UIColor { Self.rgb(10, 132, 255) }
    var panel: UIColor { dark ? Self.rgb(28, 28, 30) : Self.rgb(242, 242, 247) }
    var panelRow: UIColor { dark ? Self.rgb(44, 44, 46) : .white }
    var orange: UIColor { Self.rgb(255, 159, 10) }
    var green: UIColor { dark ? Self.rgb(48, 209, 88) : Self.rgb(52, 199, 89) }
}
