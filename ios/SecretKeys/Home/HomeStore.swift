// Den falske hjemmeskærm: opsætningen (geometri + ikon-strimler pr. side) i Application Support/FakeHome.
// Samme filformat som RePhoto og webapps, så en "hjemmeskaerm.json" kan importeres.
import SwiftUI
import UIKit

@MainActor
final class HomeStore: ObservableObject {
    @Published private(set) var geo: HomeGeo?
    @Published private(set) var pages: [UIImage] = []
    @Published private(set) var bottoms: [UIImage] = []

    var ready: Bool { geo != nil && pages.count == 3 && bottoms.count == 3 }

    nonisolated static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("FakeHome", isDirectory: true)
    }

    init() { load() }

    struct Stored {
        var geo: HomeGeo
        var pages: [Data]
        var bottoms: [Data]
    }

    func load() {
        guard let s = Self.read() else { geo = nil; pages = []; bottoms = []; return }
        geo = s.geo
        pages = s.pages.compactMap { UIImage(data: $0) }
        bottoms = s.bottoms.compactMap { UIImage(data: $0) }
    }

    nonisolated static func read() -> Stored? {
        let d = dir
        guard let gd = try? Data(contentsOf: d.appendingPathComponent("geo.json")),
              let geo = try? JSONDecoder().decode(HomeGeo.self, from: gd) else { return nil }
        let pages = (0..<3).compactMap { try? Data(contentsOf: d.appendingPathComponent("page\($0)")) }
        let bottoms = (0..<3).compactMap { try? Data(contentsOf: d.appendingPathComponent("bottom\($0)")) }
        guard pages.count == 3, bottoms.count == 3 else { return nil }
        return Stored(geo: geo, pages: pages, bottoms: bottoms)
    }

    func save(_ s: Stored) throws {
        let d = Self.dir
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        try JSONEncoder().encode(s.geo).write(to: d.appendingPathComponent("geo.json"))
        for i in 0..<3 {
            try s.pages[i].write(to: d.appendingPathComponent("page\(i)"))
            try s.bottoms[i].write(to: d.appendingPathComponent("bottom\(i)"))
        }
        load()
    }

    func remove() {
        try? FileManager.default.removeItem(at: Self.dir)
        load()
    }

    /// Opsætningen som fil (samme format som webapps og RePhoto)
    func exportFile() -> URL? {
        guard let s = Self.read(),
              let data = try? HomeSetupFile.make(geo: s.geo, pages: s.pages, bottoms: s.bottoms, icon: Data()) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hjemmeskaerm.json")
        try? data.write(to: url)
        return url
    }

    // MARK: Billeder

    /// App-ikonerne på de tre sider, klippet ud (til notifikationer)
    func icons() -> [UIImage] {
        guard let g = geo, ready else { return [] }
        var out: [UIImage] = []
        for (p, img) in pages.enumerated() {
            for (r, y) in g.rows.enumerated() {
                for (c, x) in g.cols.enumerated() where g.hasIcon(page: p, HomeGeo.Cell(row: r, col: c)) {
                    if let d = Self.crop(img, CGRect(x: x, y: y - g.pagesTop, width: g.icon, height: g.icon)), let i = UIImage(data: d) { out.append(i) }
                }
            }
        }
        return out
    }

    /// Hele skærmbilledet af en side (baggrund + ikoner + bund)
    nonisolated static func composite(geo: HomeGeo, page: UIImage, bottom: UIImage) -> UIImage {
        let f = UIGraphicsImageRendererFormat.default()
        f.scale = 1
        let size = CGSize(width: geo.W, height: geo.H)
        let (r, g, b) = geo.bgRGB
        return UIGraphicsImageRenderer(size: size, format: f).image { ctx in
            UIColor(red: r, green: g, blue: b, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            page.draw(in: CGRect(x: 0, y: geo.pagesTop, width: geo.W, height: geo.pagesH))
            bottom.draw(in: CGRect(x: 0, y: geo.dotsTop, width: geo.W, height: geo.dotsH))
        }
    }

    /// Billedet i sin pixelstørrelse, retning rettet og skala 1 (alt måles i screenshot-pixels)
    nonisolated static func normalized(_ img: UIImage) -> UIImage {
        if img.imageOrientation == .up && img.scale == 1 { return img }
        let f = UIGraphicsImageRendererFormat.default()
        f.scale = 1
        let size = CGSize(width: (img.size.width * img.scale).rounded(), height: (img.size.height * img.scale).rounded())
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// Et udsnit som PNG (screenshot-pixels)
    nonisolated static func crop(_ img: UIImage, _ rect: CGRect) -> Data? {
        let f = UIGraphicsImageRendererFormat.default()
        f.scale = 1
        let sx = img.size.width * img.scale, sy = img.size.height * img.scale
        return UIGraphicsImageRenderer(size: rect.size, format: f).pngData { _ in
            img.draw(in: CGRect(x: -rect.minX, y: -rect.minY, width: sx, height: sy))
        }
    }

    /// RGBA-pixels (sort bag gennemsigtigt)
    nonisolated static func pixels(_ cg: CGImage) -> RGBA8? {
        let w = cg.width, h = cg.height
        guard w > 0, h > 0 else { return nil }
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ok = data.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? RGBA8(w: w, h: h, px: data) : nil
    }
}
