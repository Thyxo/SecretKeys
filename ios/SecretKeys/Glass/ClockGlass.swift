// Glasset i låseskærmens ur. iOS 26's glassEffect er lavet til knapper og ligner ikke Apples eget ur, så det tegnes her
// (ClockGlass.metal). Perform og editoren tegner live (`GlassClockView`), den lille forhåndsvisning får et billede (`image`).
import CoreMotion
import MetalKit
import MetalPerformanceShaders
import SwiftUI
import UIKit

/// Det, glasset skal vide om uret og baggrunden
struct GlassLook: Equatable {
    /// Skifter, når cifrene, skriften eller formen skifter
    var key = ""
    var path: CGPath
    /// Cifrenes top og højde (pt)
    var top: CGFloat
    var height: CGFloat
    var round: Double
    var color: SIMD3<Float>
    var strength: Double
    var tinted: Bool
    var wallpaper: UIImage
    var zoom: Double
    var pan: CGPoint
    var dim: Double
    var noteShade: Double

    static func == (a: GlassLook, b: GlassLook) -> Bool {
        a.key == b.key && a.top == b.top && a.height == b.height && a.round == b.round && a.color == b.color && a.strength == b.strength
            && a.tinted == b.tinted && a.wallpaper === b.wallpaper && a.zoom == b.zoom && a.pan == b.pan && a.dim == b.dim && a.noteShade == b.noteShade
    }
}

/// Samme rækkefølge og størrelse som GlassUniforms i ClockGlass.metal
private struct GlassUniforms {
    var rect = SIMD4<Float>()
    var view = SIMD2<Float>()
    var screen = SIMD2<Float>()
    var wallScale = SIMD2<Float>()
    var wallBias = SIMD2<Float>()
    var color = SIMD4<Float>()
    var light = SIMD2<Float>()
    var shine: Float = 0
    var glow: Float = 0
    var dim: Float = 0
    var noteShade: Float = 0
    var unit: Float = 1
    var fieldScale: Float = 1
    var pixels: Float = 1
    var zone: Float = 1
    var pad = SIMD2<Float>()
}

@MainActor
final class ClockGlass {
    static let shared = ClockGlass()

    let device: MTLDevice
    fileprivate let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    nonisolated private static let worker = DispatchQueue(label: "clockglass", qos: .userInteractive)

    /// Afstandsfeltet for ét klokkeslæt i én størrelse
    final class Field {
        let key: String
        let rect: CGRect
        let texture: MTLTexture
        let scale: Double
        /// Halvdelen af den tykkeste streg (pt)
        let deep: Double
        init(key: String, rect: CGRect, texture: MTLTexture, scale: Double, deep: Double) {
            self.key = key; self.rect = rect; self.texture = texture; self.scale = scale; self.deep = deep
        }
    }

    private struct Raw { var key: String, rect: CGRect, w: Int, h: Int, scale: Double, deep: Double, data: [Float16] }

    /// Baggrunden sløret meget og lidt
    private struct Backdrop { var image: UIImage, zoom: Double, soft: MTLTexture, clear: MTLTexture }

    private var fields: [Field] = []
    private var backdrops: [Backdrop] = []
    private var images: [(key: String, image: UIImage)] = []

    private init?() {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(), let lib = d.makeDefaultLibrary(),
              let v = lib.makeFunction(name: "clockGlassVertex"), let f = lib.makeFunction(name: "clockGlassFragment") else { return nil }
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = v
        desc.fragmentFunction = f
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let p = try? d.makeRenderPipelineState(descriptor: desc) else { return nil }
        device = d
        queue = q
        pipeline = p
    }

    // MARK: Afstandsfeltet

    static func fieldKey(_ l: GlassLook, _ size: CGSize) -> String {
        "\(l.key)|\(Int((l.top * 10).rounded()))|\(Int((l.height * 10).rounded()))|\(Int((l.round * 10).rounded()))|\(Int(size.width.rounded()))"
    }

    func cached(_ key: String) -> Field? { fields.last { $0.key == key } }

    /// Regn feltet nu (første gang og til forhåndsvisningen)
    func field(_ l: GlassLook, _ size: CGSize, scale: Double) -> Field? {
        let key = Self.fieldKey(l, size)
        if let f = cached(key) { return f }
        return Self.compute(key, l.path, l.top, l.height, l.round, size, scale).flatMap(store)
    }

    /// Regn feltet i baggrunden, mens det gamle bliver stående
    func field(_ l: GlassLook, _ size: CGSize, scale: Double, then: @escaping @MainActor (Field) -> Void) {
        let key = Self.fieldKey(l, size)
        Self.worker.async {
            let raw = Self.compute(key, l.path, l.top, l.height, l.round, size, scale)
            DispatchQueue.main.async { MainActor.assumeIsolated { if let raw, let f = self.store(raw) { then(f) } } }
        }
    }

    private func store(_ r: Raw) -> Field? {
        if let f = cached(r.key) { return f }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Float, width: r.w, height: r.h, mipmapped: false)
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        r.data.withUnsafeBytes { t.replace(region: MTLRegionMake2D(0, 0, r.w, r.h), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: r.w * 2) }
        let f = Field(key: r.key, rect: r.rect, texture: t, scale: r.scale, deep: r.deep)
        fields.append(f)
        if fields.count > 12 { fields.removeFirst(fields.count - 12) }
        return f
    }

    /// Cifrene tegnes som maske og bliver til afstande. `scale` = pixels pr. pt.
    nonisolated private static func compute(_ key: String, _ path: CGPath, _ top: CGFloat, _ height: CGFloat, _ round: Double, _ size: CGSize, _ scale: Double) -> Raw? {
        let b = path.boundingBoxOfPath
        guard !b.isNull, !b.isEmpty, height > 1 else { return nil }
        let pad = 3.0, r = CGFloat(scale)
        let x = (size.width / 2 + b.minX * height - pad).rounded(.down), y = (top + b.minY * height - pad).rounded(.down)
        let w = Int(((b.width * height + 2 * pad + 1) * r).rounded(.up)), h = Int(((b.height * height + 2 * pad + 1) * r).rounded(.up))
        guard w > 2, h > 2, w < 3000, h < 3000 else { return nil }
        var mask = [UInt8](repeating: 0, count: w * h)
        let ok = mask.withUnsafeMutableBytes { m -> Bool in
            guard let c = CGContext(data: m.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.setFillColor(gray: 1, alpha: 1)
            // Stiens y går nedad, Core Graphics' opad
            c.concatenate(CGAffineTransform(a: height * r, b: 0, c: 0, d: -height * r, tx: (size.width / 2 - x) * r, ty: CGFloat(h) - (top - y) * r))
            c.addPath(path)
            c.fillPath()
            return true
        }
        guard ok else { return nil }
        let unit = size.width / 393
        let d = DistanceField.make(mask, width: w, height: h, round: Float(round * unit * scale))
        return Raw(key: key, rect: CGRect(x: x, y: y, width: CGFloat(w) / r, height: CGFloat(h) / r), w: w, h: h, scale: scale,
                   deep: Double(d.max() ?? 0) / scale, data: d.map { Float16($0) })
    }

    // MARK: Baggrunden

    /// 1 pixel pr. målt pt er nok, fordi alt sløres. Zoomes der, passer sløringen stadig til skærmen.
    private func backdrop(_ img: UIImage, zoom: Double) -> Backdrop? {
        let z = (zoom * 10).rounded() / 10
        if let b = backdrops.first(where: { $0.image === img && $0.zoom == z }) { return b }
        let k = max(393 / img.size.width, 852 / img.size.height)
        let w = max(8, Int((img.size.width * k).rounded())), h = max(8, Int((img.size.height * k).rounded()))
        guard w < 6000, h < 6000 else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok = px.withUnsafeMutableBytes { m -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let c = CGContext(data: m.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.interpolationQuality = .high
            c.translateBy(x: 0, y: CGFloat(h))
            c.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(c)
            img.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            UIGraphicsPopContext()
            return true
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        d.usage = [.shaderRead, .shaderWrite]
        guard ok, let src = device.makeTexture(descriptor: d), let soft = device.makeTexture(descriptor: d), let clear = device.makeTexture(descriptor: d),
              let cb = queue.makeCommandBuffer() else { return nil }
        src.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: px, bytesPerRow: w * 4)
        for (sigma, to) in [(16.0, soft), (3.0, clear)] {
            let g = MPSImageGaussianBlur(device: device, sigma: Float(max(0.5, sigma / z)))
            g.edgeMode = .clamp
            g.encode(commandBuffer: cb, sourceTexture: src, destinationTexture: to)
        }
        cb.commit()
        let b = Backdrop(image: img, zoom: z, soft: soft, clear: clear)
        backdrops.append(b)
        if backdrops.count > 4 { backdrops.removeFirst() }
        return b
    }

    // MARK: Tegning

    /// `view` = det tegnede felts størrelse (fra skærmens øverste venstre hjørne)
    fileprivate func draw(_ l: GlassLook, _ f: Field, size: CGSize, view: CGSize, pixels: Double, light: Double, shine: Double,
                          pass: MTLRenderPassDescriptor, into cb: MTLCommandBuffer) {
        guard let b = backdrop(l.wallpaper, zoom: l.zoom), let enc = cb.makeRenderCommandEncoder(descriptor: pass) else { return }
        let img = l.wallpaper.size, k = max(size.width / img.width, size.height / img.height) * l.zoom
        let w = img.width * k, h = img.height * k
        var u = GlassUniforms()
        u.rect = SIMD4(Float(f.rect.minX), Float(f.rect.minY), Float(f.rect.width), Float(f.rect.height))
        u.view = SIMD2(Float(view.width), Float(view.height))
        u.screen = SIMD2(Float(size.width), Float(size.height))
        u.wallScale = SIMD2(Float(1 / w), Float(1 / h))
        u.wallBias = SIMD2(Float(0.5 - (size.width / 2 + l.pan.x * size.width) / w), Float(0.5 - (size.height / 2 + l.pan.y * size.height) / h))
        // Fra 90 til 96 % er det iPhonens eget glas (standarden er 92). Længst til højre bliver det næsten mælkehvidt.
        let full = max(0, (l.strength - 0.96) / 0.04)
        u.color = SIMD4(l.color, Float((l.tinted ? 0.3 * l.strength : 0) + 0.3 * full))
        u.glow = Float(0.231 * min(1, l.strength / 0.9))
        u.light = SIMD2(Float(cos(light)), Float(sin(light)))
        u.shine = Float(shine)
        u.dim = Float(l.dim)
        u.noteShade = Float(l.noteShade)
        let unit = size.width / 393
        u.unit = Float(unit)
        u.fieldScale = Float(f.scale)
        u.pixels = Float(pixels)
        // I tynde streger når kanterne ellers hinanden på midten
        u.zone = Float(max(0.6, min(4, f.deep / unit * 0.75)))
        enc.setRenderPipelineState(pipeline)
        enc.setVertexBytes(&u, length: MemoryLayout<GlassUniforms>.stride, index: 0)
        enc.setFragmentBytes(&u, length: MemoryLayout<GlassUniforms>.stride, index: 0)
        enc.setFragmentTexture(f.texture, index: 0)
        enc.setFragmentTexture(b.soft, index: 1)
        enc.setFragmentTexture(b.clear, index: 2)
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        enc.endEncoding()
    }

    static func clearPass(_ t: MTLTexture) -> MTLRenderPassDescriptor {
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = t
        p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].storeAction = .store
        p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        return p
    }

    /// Uret som billede i `size` (forhåndsvisning og miniaturer)
    func image(_ l: GlassLook, size: CGSize) -> UIImage? {
        let key = Self.fieldKey(l, size) + "|\(l.color)|\(l.strength)|\(l.tinted)|\(ObjectIdentifier(l.wallpaper).hashValue)|\(l.zoom)|\(l.pan)|\(l.dim)|\(l.noteShade)"
        if let hit = images.last(where: { $0.key == key }) { return hit.image }
        let px = 3.0, w = Int(size.width * px), h = Int(size.height * px)
        guard w > 0, h > 0, let f = field(l, size, scale: px) else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        d.usage = .renderTarget
        d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d), let cb = queue.makeCommandBuffer() else { return nil }
        draw(l, f, size: size, view: size, pixels: px, light: ClockLight.rest, shine: 1, pass: Self.clearPass(t), into: cb)
        cb.commit()
        cb.waitUntilCompleted()
        var data = Data(count: w * h * 4)
        data.withUnsafeMutableBytes { t.getBytes($0.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0) }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: data as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        let img = UIImage(cgImage: cg, scale: px, orientation: .up)
        images.append((key, img))
        if images.count > 6 { images.removeFirst() }
        return img
    }
}

// MARK: - Lyset

/// Lysstriben flytter sig, når telefonen drejes i hånden, som på iPhonens egen låseskærm
@MainActor
final class ClockLight {
    static let shared = ClockLight()
    /// Lyset i ro: næsten lige oppefra, lidt fra venstre (målt)
    static let rest = -107 * Double.pi / 180

    private(set) var angle = ClockLight.rest
    private let motion = CMMotionManager()
    private let views = NSHashTable<GlassMTKView>.weakObjects()

    func add(_ v: GlassMTKView) {
        views.add(v)
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let g = m?.gravity else { return }
            MainActor.assumeIsolated { self?.tilt(g.x, g.y) }
        }
    }

    func remove(_ v: GlassMTKView) {
        views.remove(v)
        if views.allObjects.isEmpty { motion.stopDeviceMotionUpdates(); angle = Self.rest }
    }

    private func tilt(_ x: Double, _ y: Double) {
        let to = Self.rest + x * 1.7 + (y + 0.7) * 0.5
        let next = angle + (to - angle) * 0.25
        guard abs(next - angle) > 0.004 else { return }
        angle = next
        for v in views.allObjects where v.moves { v.setNeedsDisplay() }
    }
}

// MARK: - Viewet

final class GlassMTKView: MTKView {
    /// Lysstriben følger telefonen
    var moves = true

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { ClockLight.shared.add(self); setNeedsDisplay() } else { ClockLight.shared.remove(self) }
    }
}

/// Uret, tegnet live. Feltet er hele skærmens bredde og går lidt ned under cifrene.
struct GlassClockView: UIViewRepresentable {
    let glass: ClockGlass
    let look: GlassLook
    let size: CGSize
    let moves: Bool

    func makeCoordinator() -> Coordinator { Coordinator(glass) }

    func makeUIView(context: Context) -> GlassMTKView {
        let v = GlassMTKView(frame: .zero, device: glass.device)
        v.colorPixelFormat = .bgra8Unorm
        v.clearColor = MTLClearColorMake(0, 0, 0, 0)
        v.isOpaque = false
        v.backgroundColor = .clear
        v.layer.isOpaque = false
        (v.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        v.isPaused = true
        v.enableSetNeedsDisplay = true
        v.isUserInteractionEnabled = false
        v.delegate = context.coordinator
        return v
    }

    func updateUIView(_ v: GlassMTKView, context: Context) {
        v.moves = moves
        context.coordinator.set(look, size, v)
    }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency MTKViewDelegate {
        private let glass: ClockGlass
        private var look: GlassLook?
        private var size = CGSize.zero
        private var field: ClockGlass.Field?
        private var busy = false
        private static let scale = 2.5

        init(_ g: ClockGlass) { glass = g }

        func set(_ l: GlassLook, _ s: CGSize, _ v: MTKView) {
            guard l != look || s != size else { return }
            look = l
            size = s
            refresh(v)
            v.setNeedsDisplay()
        }

        /// Kun ét felt regnes ad gangen. Er uret ændret imens, tages det nyeste bagefter.
        private func refresh(_ v: MTKView) {
            guard let look, size.width > 0 else { return }
            let key = ClockGlass.fieldKey(look, size)
            if field?.key == key { return }
            if let f = glass.cached(key) { field = f; return }
            if field == nil { field = glass.field(look, size, scale: Self.scale); return }
            guard !busy else { return }
            busy = true
            glass.field(look, size, scale: Self.scale) { [weak self, weak v] f in
                guard let self else { return }
                self.busy = false
                self.field = f
                guard let v else { return }
                self.refresh(v)
                v.setNeedsDisplay()
            }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { view.setNeedsDisplay() }

        func draw(in v: MTKView) {
            guard let look, v.bounds.width > 0, let pass = v.currentRenderPassDescriptor, let drawable = v.currentDrawable,
                  let cb = glass.queue.makeCommandBuffer() else { return }
            if let field {
                glass.draw(look, field, size: size, view: v.bounds.size, pixels: Double(v.contentScaleFactor), light: ClockLight.shared.angle,
                           shine: 1, pass: pass, into: cb)
            } else if let e = cb.makeRenderCommandEncoder(descriptor: pass) {
                e.endEncoding()
            }
            cb.present(drawable)
            cb.commit()
        }
    }
}
