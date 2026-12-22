import AppKit
import Metal
import QuartzCore

/// Renders the clock at a fixed moment into an image with no window, through the real Core Animation
/// renderer (CALayer.render(in:) would skip the hand shadows).
enum Stills {
    static func image(config: NguvaConfig, pixels: CGSize, at date: Date) -> CGImage? {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        let W = Int(pixels.width), H = Int(pixels.height)
        let view = ClockView(frame: CGRect(origin: .zero, size: pixels), config: config, frozen: date)
        view.rebuild()
        guard let root = view.layer else { return nil }
        func prepare(_ l: CALayer) {
            l.contentsScale = 1
            if l is GlyphLayer || l is DateWindowLayer { l.display() }
            l.sublayers?.forEach(prepare)
        }
        prepare(root)

        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .managed
        guard let tex = device.makeTexture(descriptor: d) else { return nil }
        let r = CARenderer(mtlTexture: tex, options: [kCARendererColorSpace as String: CGColorSpace(name: CGColorSpace.sRGB)!])
        CATransaction.flush()
        r.layer = root
        r.bounds = root.bounds
        CATransaction.flush()
        for _ in 0..<2 {
            r.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
            r.addUpdate(r.bounds)
            r.render()
            r.endFrame()
            usleep(30_000)
        }
        guard let cb = queue.makeCommandBuffer(), let blit = cb.makeBlitCommandEncoder() else { return nil }
        blit.synchronize(resource: tex)
        blit.endEncoding()
        cb.commit()
        cb.waitUntilCompleted()

        var px = [UInt8](repeating: 0, count: W * H * 4)
        tex.getBytes(&px, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
        // Metal counts rows from the top; Core Animation drew with y up.
        var flipped = [UInt8](repeating: 0, count: px.count)
        let row = W * 4
        for y in 0..<H { flipped.replaceSubrange(y * row..<(y + 1) * row, with: px[(H - 1 - y) * row..<(H - y) * row]) }
        guard let provider = CGDataProvider(data: Data(flipped) as CFData) else { return nil }
        return CGImage(width: W, height: H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: W * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func writePNG(_ img: CGImage, to url: URL) {
        let rep = NSBitmapImageRep(cgImage: img)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
