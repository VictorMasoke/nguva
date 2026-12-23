import AppKit

/// Command-line helpers used by build.sh and for the website: the app icon and screenshots.
enum Art {
    /// A 1024 px icon: the Cobalt Index clock inside the macOS rounded square.
    static func iconImage(px: Int) -> CGImage? {
        var cfg = NguvaConfig()
        cfg.palette = .night
        cfg.style = .index
        cfg.typeface = .jost
        cfg.date = false
        cfg.minutes = false
        let s = CGFloat(px)
        let body = s * 824 / 1024
        guard let clock = Stills.image(config: cfg, pixels: CGSize(width: body * 1.1, height: body * 1.1), at: stillMoment),
              let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let rect = CGRect(x: (s - body) / 2, y: (s - body) / 2 + s * 0.008, width: body, height: body)
        let shape = CGPath(roundedRect: rect, cornerWidth: body * 0.225, cornerHeight: body * 0.225, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.addPath(shape)
        ctx.setFillColor(Palette.night.colors.surface.cgColor)
        ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(shape)
        ctx.clip()
        let c = body * 1.1
        ctx.draw(clock, in: CGRect(x: rect.midX - c / 2, y: rect.midY - c / 2, width: c, height: c))
        return ctx.makeImage()
    }

    static func icon(into dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (pt, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
            let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
            if let img = iconImage(px: pt * scale) { Stills.writePNG(img, to: dir.appendingPathComponent(name)) }
        }
    }

    /// Screenshots for the README and website: every colour, plus each dial and typeface.
    static func shots(into dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let size = CGSize(width: 2400, height: 1500)
        let looks: [(String, Palette, DialStyle, Typeface)] = [
            ("linen", .linen, .numerals, .jost),
            ("night", .night, .index, .jost),
            ("indigo", .indigo, .roman, .instrument),
            ("lagoon", .lagoon, .sector, .jost),
            ("eucalyptus", .eucalyptus, .hairline, .jost),
            ("emerald", .emerald, .roman, .instrument),
            ("harbour", .harbour, .index, .shoulders),
            ("olive", .olive, .sector, .instrument),
            ("ember", .ember, .quiet, .jost),
            ("iris", .iris, .hairline, .instrument),
            ("forest", .forest, .numerals, .instrument),
            ("admiral", .admiral, .sector, .shoulders),
            ("sage", .sage, .quiet, .instrument),
            ("mist", .mist, .index, .shoulders),
            ("clay", .clay, .numerals, .instrument),
            ("night-roman", .night, .roman, .instrument),
            ("chalk", .chalk, .numerals, .jost),
            ("noir", .noir, .index, .shoulders),
            ("cobalt", .cobalt, .quiet, .jost),
            ("saffron", .saffron, .index, .jost),
            ("vermilion", .vermilion, .numerals, .instrument),
            ("bordeaux", .bordeaux, .roman, .instrument),
        ]
        for (name, p, s, t) in looks {
            var c = NguvaConfig()
            c.palette = p; c.style = s; c.typeface = t
            if let img = Stills.image(config: c, pixels: size, at: stillMoment) {
                Stills.writePNG(img, to: dir.appendingPathComponent("\(name).png"))
            }
        }
        if let img = iconImage(px: 512) { Stills.writePNG(img, to: dir.appendingPathComponent("icon.png")) }
    }
}
