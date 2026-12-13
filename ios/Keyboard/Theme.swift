import UIKit

/// Farver målt på ref/*.png (iOS 26). Alle taster har samme farve i iOS 26 (også shift/slet/retur).
struct Theme {
    let dark: Bool

    private static func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a)
    }

    var key: UIColor { dark ? Self.rgb(60, 60, 60) : .white }
    var keyPressed: UIColor { dark ? Self.rgb(112, 112, 112) : Self.rgb(188, 191, 197) }
    var specialPressed: UIColor { dark ? Self.rgb(172, 172, 172) : Self.rgb(178, 181, 188) }
    var text: UIColor { dark ? .white : .black }
    var barText: UIColor { dark ? Self.rgb(171, 171, 172) : Self.rgb(37, 37, 41) }
    var separator: UIColor { dark ? Self.rgb(64, 64, 66) : Self.rgb(186, 188, 192) }
    var pill: UIColor { dark ? Self.rgb(99, 99, 102) : .white }
    var lang: UIColor { dark ? Self.rgb(125, 125, 125) : Self.rgb(140, 140, 144) }
    var background: UIColor { dark ? Self.rgb(22, 22, 23) : Self.rgb(222, 223, 226) }
    var blue: UIColor { Self.rgb(10, 132, 255) }
    var panel: UIColor { dark ? Self.rgb(28, 28, 30) : Self.rgb(242, 242, 247) }
    var panelRow: UIColor { dark ? Self.rgb(44, 44, 46) : .white }
    var orange: UIColor { Self.rgb(255, 159, 10) }
    var green: UIColor { dark ? Self.rgb(48, 209, 88) : Self.rgb(52, 199, 89) }
}
