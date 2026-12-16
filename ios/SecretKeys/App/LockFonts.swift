// Ur-skrifterne fra iOS 26.3. Apples skrifter må ikke ligge i det offentlige repo, så de vælges én gang i appen
// (zip-filen eller .otf-filerne fra Filer) og gemmes i Application Support/LockFonts.
// Skrifterne indlæses direkte fra filen (CTFontManagerCreateFontDescriptorFromData), uden at blive registreret,
// og akserne (vægt, bredde, højde …) sættes med CTFontDescriptorCreateCopyWithVariation.
import Compression
import CoreText
import Foundation
import UIKit

enum LockFonts {
    static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("LockFonts", isDirectory: true)
    }

    static func url(_ id: String) -> URL { dir.appendingPathComponent(id + ".otf") }

    /// De skrifter, der er hentet ind
    static func installed() -> Set<String> {
        Set(LockFontInfo.all.map(\.id).filter { FileManager.default.fileExists(atPath: url($0).path) })
    }

    /// Importér en .zip eller en eller flere .otf-filer. Svarer med antal nye skrifter.
    static func importFiles(_ urls: [URL]) -> Int {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var n = 0
        for u in urls {
            let scoped = u.startAccessingSecurityScopedResource()
            defer { if scoped { u.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: u) else { continue }
            if u.pathExtension.lowercased() == "zip" || data.starts(with: [0x50, 0x4B, 0x03, 0x04]) {
                for (name, file) in Zip.entries(data) {
                    if let id = LockFontInfo.id(forFile: name), valid(file) {
                        if (try? file.write(to: url(id))) != nil { n += 1 }
                    }
                }
            } else if let id = LockFontInfo.id(forFile: u.lastPathComponent), valid(data) {
                if (try? data.write(to: url(id))) != nil { n += 1 }
            }
        }
        cache.removeAll()
        return n
    }

    static func removeAll() {
        try? FileManager.default.removeItem(at: dir)
        cache.removeAll()
    }

    private static func valid(_ d: Data) -> Bool { CTFontManagerCreateFontDescriptorFromData(d as CFData) != nil }

    private static var cache: [String: CTFontDescriptor] = [:]

    private static func descriptor(_ id: String) -> CTFontDescriptor? {
        if let d = cache[id] { return d }
        guard let data = try? Data(contentsOf: url(id)),
              let d = CTFontManagerCreateFontDescriptorFromData(data as CFData) else { return nil }
        cache[id] = d
        return d
    }

    static func tag(_ s: String) -> Int {
        s.utf8.reduce(0) { ($0 << 8) | Int($1) }
    }

    /// Skriften med akser. Findes skriften ikke, bruges systemets SF med samme vægt og bredde.
    static func font(_ id: String, size: CGFloat, axes: [String: Double]) -> CTFont {
        if var d = descriptor(id) {
            let base = CTFontCreateWithFontDescriptor(d, size, nil)
            let known = ((CTFontCopyVariationAxes(base) as NSArray?) as? [[String: Any]]) ?? []
            for a in known {
                guard let ident = a[kCTFontVariationAxisIdentifierKey as String] as? NSNumber else { continue }
                let name = axisName(ident.intValue)
                guard let want = axes[name] else { continue }
                let lo = (a[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber)?.doubleValue ?? want
                let hi = (a[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber)?.doubleValue ?? want
                d = CTFontDescriptorCreateCopyWithVariation(d, ident as CFNumber, CGFloat(min(hi, max(lo, want))))
            }
            return CTFontCreateWithFontDescriptor(d, size, nil)
        }
        let w = UIFont.Weight(rawValue: CGFloat(max(-0.8, min(0.62, ((axes["wght"] ?? 400) - 400) / 500))))
        let width = UIFont.Width(rawValue: CGFloat(((axes["wdth"] ?? 100) - 100) / 100))
        return UIFont.systemFont(ofSize: size, weight: w, width: width) as CTFont
    }

    static func axisName(_ v: Int) -> String {
        let bytes = [UInt8((v >> 24) & 255), UInt8((v >> 16) & 255), UInt8((v >> 8) & 255), UInt8(v & 255)]
        return String(decoding: bytes, as: UTF8.self)
    }
}

/// Minimal zip-læser (gemt eller deflate), nok til en zip fra Finder/Filer.
enum Zip {
    static func entries(_ z: Data) -> [(String, Data)] {
        let b = [UInt8](z)
        func u16(_ o: Int) -> Int { o + 1 < b.count ? Int(b[o]) | Int(b[o + 1]) << 8 : 0 }
        func u32(_ o: Int) -> Int { o + 3 < b.count ? u16(o) | u16(o + 2) << 16 : 0 }
        // slutningen af den centrale mappe
        var eocd = -1
        var i = b.count - 22
        while i >= max(0, b.count - 70000) {
            if u32(i) == 0x06054b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { return [] }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        var out: [(String, Data)] = []
        for _ in 0..<count {
            guard u32(p) == 0x02014b50 else { break }
            let method = u16(p + 10)
            let csize = u32(p + 20), usize = u32(p + 24)
            let nlen = u16(p + 28), elen = u16(p + 30), clen = u16(p + 32)
            let local = u32(p + 42)
            let name = String(decoding: b[min(b.count, p + 46)..<min(b.count, p + 46 + nlen)], as: UTF8.self)
            p += 46 + nlen + elen + clen
            guard !name.hasSuffix("/"), u32(local) == 0x04034b50 else { continue }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + csize <= b.count else { continue }
            let raw = Array(b[start..<(start + csize)])
            if method == 0 {
                out.append((name, Data(raw)))
            } else if method == 8, usize > 0, csize > 0 {
                var dst = [UInt8](repeating: 0, count: usize)
                let n = raw.withUnsafeBufferPointer { src in
                    compression_decode_buffer(&dst, usize, src.baseAddress!, csize, nil, COMPRESSION_ZLIB)
                }
                if n == usize { out.append((name, Data(dst))) }
            }
        }
        return out
    }
}
