import AppKit
import QuartzCore

/// The Nguva clock. The whole view is the dial: one surface, lit softly from the top left, with raised
/// markers and bevelled hands that cast real shadows. Every part is its own small layer, so it stays sharp
/// at any size and the GPU does the work: the hands turn with long-running Core Animation spins.
/// A one-second timer only re-checks the time and moves the ticking seconds hand.
final class ClockView: NSView {
    var config: NguvaConfig { didSet { if config != oldValue { rebuild() } } }
    /// A fixed moment for stills (icon, screenshots). Nil means live.
    var frozen: Date? { didSet { rebuild() } }
    /// Dimming after an hour only makes sense full screen.
    var allowsDim = false
    /// Drift is kept on everywhere so the preview shows what the saver does.
    var allowsDrift = true

    private let face = CALayer()
    private let dimmer = CALayer()
    private var hourArms: [CALayer] = []
    private var minuteArms: [CALayer] = []
    private var secondArms: [CALayer] = []
    private var dateWindow: DateWindowLayer?
    private var built: (size: CGSize, scale: CGFloat, config: NguvaConfig)?
    private var timer: DispatchSourceTimer?
    private var secAngle: CGFloat = 0
    private var lastDay = -1
    private var syncedAt: (media: CFTimeInterval, wall: Date) = (0, .distantPast)

    // Set on each rebuild.
    private var R: CGFloat = 100
    private var C: CGPoint = .zero
    private var scale: CGFloat = 2
    private var colors = Palette.linen.colors

    init(frame: NSRect, config: NguvaConfig, frozen: Date? = nil) {
        self.config = config
        self.frozen = frozen
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        Fonts.register()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func makeBackingLayer() -> CALayer { CALayer() }
    override var isOpaque: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override func layout() {
        super.layout()
        let s = window?.backingScaleFactor ?? 2
        if built?.size != bounds.size || built?.scale != s || built?.config != config { rebuild() }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        rebuild()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopTimer() } else { rebuild() }
    }

    deinit { timer?.cancel() }

    // MARK: - Geometry

    /// Point at a clock angle (radians, clockwise from 12) and a distance from the centre, in face coordinates.
    private func polar(_ r: CGFloat, _ angle: CGFloat) -> CGPoint {
        CGPoint(x: C.x + r * sin(angle), y: C.y + r * cos(angle))
    }

    private enum Tip { case flat, point, round, leaf }

    private struct HandSpec {
        var len, tail, wBase, wTip: CGFloat
        var tip: Tip
        var lume: Bool
    }

    private struct Hands {
        var hour, minute: HandSpec
        var secLen, secTail, secW: CGFloat
        var cap, secCap: CGFloat
    }

    private var hands: Hands {
        let night = colors.glows
        switch config.style {
        case .numerals:
            return Hands(hour: HandSpec(len: 0.5, tail: 0.09, wBase: 0.044, wTip: 0.03, tip: .point, lume: night),
                         minute: HandSpec(len: 0.86, tail: 0.11, wBase: 0.032, wTip: 0.018, tip: .point, lume: night),
                         secLen: 0.9, secTail: 0.2, secW: 0.006, cap: 0.07, secCap: 0.034)
        case .index:
            return Hands(hour: HandSpec(len: 0.56, tail: 0.09, wBase: 0.058, wTip: 0.052, tip: .flat, lume: true),
                         minute: HandSpec(len: 0.88, tail: 0.11, wBase: 0.042, wTip: 0.036, tip: .flat, lume: true),
                         secLen: 0.9, secTail: 0.22, secW: 0.008, cap: 0.082, secCap: 0.044)
        case .quiet:
            return Hands(hour: HandSpec(len: 0.5, tail: 0, wBase: 0.028, wTip: 0.028, tip: .round, lume: night),
                         minute: HandSpec(len: 0.84, tail: 0, wBase: 0.019, wTip: 0.019, tip: .round, lume: night),
                         secLen: 0.86, secTail: 0.15, secW: 0.005, cap: 0.048, secCap: 0.026)
        case .roman:
            return Hands(hour: HandSpec(len: 0.5, tail: 0.06, wBase: 0.014, wTip: 0.062, tip: .leaf, lume: night),
                         minute: HandSpec(len: 0.8, tail: 0.08, wBase: 0.01, wTip: 0.046, tip: .leaf, lume: night),
                         secLen: 0.9, secTail: 0.18, secW: 0.005, cap: 0.05, secCap: 0.026)
        case .sector:
            return Hands(hour: HandSpec(len: 0.52, tail: 0.08, wBase: 0.03, wTip: 0.02, tip: .point, lume: night),
                         minute: HandSpec(len: 0.86, tail: 0.1, wBase: 0.022, wTip: 0.012, tip: .point, lume: night),
                         secLen: 0.92, secTail: 0.22, secW: 0.0045, cap: 0.046, secCap: 0.024)
        case .hairline:
            return Hands(hour: HandSpec(len: 0.5, tail: 0, wBase: 0.016, wTip: 0.016, tip: .round, lume: night),
                         minute: HandSpec(len: 0.84, tail: 0, wBase: 0.011, wTip: 0.011, tip: .round, lume: night),
                         secLen: 0.88, secTail: 0.12, secW: 0.0035, cap: 0.03, secCap: 0.018)
        }
    }

    // MARK: - Build

    func rebuild() {
        guard let root = layer, bounds.width > 4, bounds.height > 4 else { return }
        scale = window?.backingScaleFactor ?? (frozen != nil ? 1 : 2)
        built = (bounds.size, window?.backingScaleFactor ?? 2, config)
        colors = config.palette.colors
        R = min(bounds.width, bounds.height) * 0.4
        let side = 2.5 * R
        C = CGPoint(x: side / 2, y: side / 2)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        face.sublayers?.forEach { $0.removeFromSuperlayer() }
        face.removeAllAnimations()
        dimmer.removeAllAnimations()
        hourArms = []; minuteArms = []; secondArms = []

        root.backgroundColor = colors.surface.cgColor
        buildSurface(root)

        face.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        face.position = CGPoint(x: bounds.midX, y: bounds.midY)
        face.transform = CATransform3DIdentity
        root.addSublayer(face)

        buildPrinted()
        buildApplied()
        buildHands()

        dimmer.frame = bounds
        dimmer.backgroundColor = NSColor.black.cgColor
        dimmer.opacity = 0
        root.addSublayer(dimmer)
        CATransaction.commit()

        startMotion()
    }

    /// The dial surface: soft light from the top left, fading towards the edges.
    private func buildSurface(_ root: CALayer) {
        let light = CAGradientLayer()
        light.type = .radial
        light.frame = bounds
        light.startPoint = CGPoint(x: 0.3, y: 0.78)
        light.endPoint = CGPoint(x: 1.3, y: -0.3)
        light.colors = [NSColor.white.withAlphaComponent(colors.dark ? 0.04 : 0.13).cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        root.addSublayer(light)

        let shade = CAGradientLayer()
        shade.type = .radial
        shade.frame = bounds
        shade.startPoint = CGPoint(x: 0.5, y: 0.5)
        shade.endPoint = CGPoint(x: 1.2, y: 1.2)
        shade.colors = [NSColor.black.withAlphaComponent(0).cgColor, NSColor.black.withAlphaComponent(colors.dark ? 0.22 : 0.05).cgColor]
        shade.locations = [0.45, 1]
        root.addSublayer(shade)
    }

    // MARK: Printed: ticks, numerals, minute numbers, signature

    private func printedTick(_ w: CGFloat, _ l: CGFloat, at r: CGFloat, angle: CGFloat, color: NSColor) {
        let t = CALayer()
        t.bounds = CGRect(x: 0, y: 0, width: w * R, height: l * R)
        t.position = polar(r * R, angle)
        t.setAffineTransform(CGAffineTransform(rotationAngle: -angle))
        t.backgroundColor = color.cgColor
        t.cornerRadius = w * R * 0.2
        t.allowsEdgeAntialiasing = true
        face.addSublayer(t)
    }

    private func text(_ s: String, font: CTFont, color: NSColor, at p: CGPoint, box: CGSize, tracking: CGFloat = 0, angle: CGFloat = 0) {
        let l = GlyphLayer()
        l.text = s; l.font = font; l.color = color.cgColor; l.tracking = tracking
        l.bounds = CGRect(origin: .zero, size: box)
        l.position = p
        if angle != 0 { l.setAffineTransform(CGAffineTransform(rotationAngle: -angle)) }
        l.contentsScale = scale
        l.setNeedsDisplay()
        face.addSublayer(l)
    }

    /// A printed hairline circle (a bordered layer: no bitmap, drawn by the GPU).
    private func ring(_ r: CGFloat, width: CGFloat, color: NSColor) {
        let l = CALayer()
        let d = 2 * r * R
        l.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        l.position = C
        l.cornerRadius = d / 2
        l.borderWidth = max(0.5, width * R)
        l.borderColor = color.cgColor
        face.addSublayer(l)
    }

    private var windowCentre: CGFloat {
        switch config.style {
        case .numerals: 0.72
        case .index: 0.56
        case .quiet: 0.62
        case .roman: 0.6
        case .sector: 0.69
        case .hairline: 0.68
        }
    }

    private func buildPrinted() {
        let c = colors
        let tf = config.typeface
        let minor = c.ink.withAlphaComponent(0.36)
        func each60(_ body: (Int, CGFloat) -> Void) { for i in 0..<60 { body(i, CGFloat(i) / 60 * 2 * .pi) } }

        switch config.style {
        case .numerals, .index:
            each60 { i, a in if i % 5 != 0 { printedTick(0.0045, 0.034, at: 0.925, angle: a, color: minor) } }
        case .quiet:
            each60 { i, a in
                guard i % 5 != 0 else { return }
                let d = CALayer()
                let s = 0.008 * R
                d.bounds = CGRect(x: 0, y: 0, width: s, height: s)
                d.cornerRadius = s / 2
                d.position = polar(0.93 * R, a)
                d.backgroundColor = minor.cgColor
                face.addSublayer(d)
            }
        case .roman:
            // A railway track: two hairlines with the minutes between them.
            ring(0.905, width: 0.003, color: c.ink.withAlphaComponent(0.55))
            ring(0.965, width: 0.003, color: c.ink.withAlphaComponent(0.55))
            each60 { i, a in
                if i % 5 == 0 { printedTick(0.008, 0.06, at: 0.935, angle: a, color: c.ink) }
                else { printedTick(0.0035, 0.06, at: 0.935, angle: a, color: minor) }
            }
            let romans = ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
            let font = tf.font(.numeral, size: 0.105 * R)
            for h in 0..<12 {
                let a = CGFloat(h) / 12 * 2 * .pi
                text(romans[h], font: font, color: c.ink, at: polar(0.79 * R, a), box: CGSize(width: 0.32 * R, height: 0.16 * R), angle: a)
            }
        case .sector:
            ring(0.3, width: 0.003, color: c.ink.withAlphaComponent(0.4))
            ring(0.78, width: 0.003, color: c.ink.withAlphaComponent(0.55))
            ring(0.86, width: 0.003, color: c.ink.withAlphaComponent(0.55))
            ring(0.955, width: 0.003, color: c.ink.withAlphaComponent(0.55))
            each60 { i, a in
                if i % 5 == 0 { printedTick(0.007, 0.175, at: 0.8675, angle: a, color: c.ink) }
                else { printedTick(0.0035, 0.095, at: 0.9075, angle: a, color: minor) }
            }
            let font = tf.font(.numeral, size: 0.085 * R)
            for h in 1...12 where !(h == 3 && config.date) {
                text("\(h)", font: font, color: c.ink, at: polar(0.69 * R, CGFloat(h) / 12 * 2 * .pi), box: CGSize(width: 0.22 * R, height: 0.16 * R))
            }
        case .hairline:
            each60 { i, a in
                if i % 5 == 0 { printedTick(0.0055, 0.09, at: 0.905, angle: a, color: c.ink) }
                else { printedTick(0.003, 0.04, at: 0.93, angle: a, color: minor) }
            }
        }

        if config.style == .numerals {
            let font = tf.font(.numeral, size: 0.14 * R)
            for h in 1...12 where !(h == 3 && config.date) {
                text("\(h)", font: font, color: c.ink, at: polar(0.72 * R, CGFloat(h) / 12 * 2 * .pi),
                     box: CGSize(width: 0.34 * R, height: 0.25 * R))
            }
        }

        if config.minutes {
            let font = tf.font(.numeral, size: 0.043 * R)
            let r: CGFloat = config.style == .roman || config.style == .sector ? 1.05 : 1.055
            for m in stride(from: 5, through: 60, by: 5) {
                text("\(m)", font: font, color: c.ink.withAlphaComponent(c.dark ? 0.62 : 0.55),
                     at: polar(r * R, CGFloat(m) / 60 * 2 * .pi), box: CGSize(width: 0.14 * R, height: 0.1 * R))
            }
        }

        let brandY: CGFloat
        switch config.style {
        case .numerals, .roman: brandY = 0.4
        case .sector: brandY = 0.45
        default: brandY = 0.48
        }
        text("NGUVA", font: tf.font(.brand, size: 0.032 * R), color: c.ink.withAlphaComponent(0.6),
             at: CGPoint(x: C.x, y: C.y + brandY * R), box: CGSize(width: 0.6 * R, height: 0.1 * R), tracking: 0.032 * R * 0.4)

        if config.date {
            let w = DateWindowLayer()
            w.bounds = CGRect(x: 0, y: 0, width: 0.19 * R, height: 0.135 * R)
            w.position = CGPoint(x: C.x + windowCentre * R, y: C.y)
            w.contentsScale = scale
            w.font = tf.font(.date, size: 0.088 * R)
            w.colors = c
            w.day = Calendar.current.component(.day, from: frozen ?? Date())
            w.setNeedsDisplay()
            face.addSublayer(w)
            dateWindow = w
        } else {
            dateWindow = nil
        }
    }

    // MARK: Applied: raised hour markers with a lit top edge and a cast shadow

    private func buildApplied() {
        let c = colors
        struct Marker { var size: CGSize; var at: CGPoint; var angle: CGFloat; var round: Bool }
        var markers: [Marker] = []
        func add(_ w: CGFloat, _ l: CGFloat, r: CGFloat, angle: CGFloat, round: Bool = false) {
            markers.append(Marker(size: CGSize(width: w * R, height: l * R), at: polar(r * R, angle), angle: angle, round: round))
        }

        switch config.style {
        case .numerals:
            for h in 0..<12 { add(0.016, 0.07, r: 0.9, angle: CGFloat(h) / 12 * 2 * .pi) }
        case .index:
            for h in 1..<12 { add(0.044, 0.19, r: 0.825, angle: CGFloat(h) / 12 * 2 * .pi) }
            for dx in [-0.032, 0.032] as [CGFloat] {
                markers.append(Marker(size: CGSize(width: 0.034 * R, height: 0.19 * R),
                                      at: CGPoint(x: C.x + dx * R, y: C.y + 0.82 * R), angle: 0, round: false))
            }
        case .quiet:
            for h in 0..<12 {
                let a = CGFloat(h) / 12 * 2 * .pi
                if h % 3 == 0 { add(0.026, 0.12, r: 0.845, angle: a, round: true) } else { add(0.034, 0.034, r: 0.86, angle: a, round: true) }
            }
        case .roman, .sector, .hairline:
            // Printed dials; on Night, small luminous dots mark the hours.
            if c.glows {
                let r: CGFloat = config.style == .sector ? 0.82 : config.style == .roman ? 0.865 : 0.82
                for h in 0..<12 { add(0.026, 0.026, r: r, angle: CGFloat(h) / 12 * 2 * .pi, round: true) }
            }
        }
        guard !markers.isEmpty else { return }

        // One shadow for all of them, cast down and to the right.
        let shadowPath = CGMutablePath()
        for m in markers {
            let corner = m.round ? min(m.size.width, m.size.height) / 2 : min(m.size.width, m.size.height) * 0.12
            var t = CGAffineTransform(translationX: m.at.x, y: m.at.y).rotated(by: -m.angle)
            shadowPath.addPath(CGPath(roundedRect: CGRect(x: -m.size.width / 2, y: -m.size.height / 2, width: m.size.width, height: m.size.height),
                                      cornerWidth: corner, cornerHeight: corner, transform: &t))
        }
        let sh = CALayer()
        sh.frame = face.bounds
        sh.shadowPath = shadowPath
        sh.shadowColor = c.shadow.cgColor
        sh.shadowOpacity = c.dark ? 0.8 : 0.42
        sh.shadowRadius = 0.005 * R
        sh.shadowOffset = CGSize(width: 0.002 * R, height: -0.006 * R)
        face.addSublayer(sh)

        let lit = NSColor.white.withAlphaComponent(c.dark ? 0.24 : 0.45)
        for m in markers {
            let corner = m.round ? min(m.size.width, m.size.height) / 2 : min(m.size.width, m.size.height) * 0.12
            // A sliver of light along the upper-left edge.
            let edge = CALayer()
            edge.bounds = CGRect(origin: .zero, size: m.size)
            edge.position = CGPoint(x: m.at.x - 0.0016 * R, y: m.at.y + 0.0022 * R)
            edge.setAffineTransform(CGAffineTransform(rotationAngle: -m.angle))
            edge.cornerRadius = corner
            edge.backgroundColor = lit.cgColor
            face.addSublayer(edge)

            let body = CALayer()
            body.bounds = CGRect(origin: .zero, size: m.size)
            body.position = m.at
            body.setAffineTransform(CGAffineTransform(rotationAngle: -m.angle))
            body.cornerRadius = corner
            body.allowsEdgeAntialiasing = true
            body.backgroundColor = (c.glows ? c.hand : c.ink).cgColor
            face.addSublayer(body)

            if c.glows || config.style == .index {
                // Luminous fill; it glows on the dark dial.
                let inset = m.round ? min(m.size.width, m.size.height) * 0.2 : m.size.width * 0.24
                let lume = CALayer()
                lume.frame = body.bounds.insetBy(dx: inset, dy: m.round ? inset : m.size.height * 0.08)
                lume.cornerRadius = m.round ? lume.frame.width / 2 : corner * 0.5
                lume.backgroundColor = c.lume.cgColor
                if c.glows { glow(lume) }
                body.addSublayer(lume)
            }
        }
    }

    private func glow(_ l: CALayer) {
        l.shadowColor = colors.glow.cgColor
        l.shadowOpacity = 0.85
        l.shadowRadius = 0.022 * R
        l.shadowOffset = .zero
        l.shadowPath = CGPath(roundedRect: l.bounds, cornerWidth: l.cornerRadius, cornerHeight: l.cornerRadius, transform: nil)
    }

    // MARK: Hands

    private func outline(_ h: HandSpec) -> CGPath {
        let y0 = -h.tail * R, y1 = h.len * R, b = h.wBase * R / 2, t = h.wTip * R / 2
        let p = CGMutablePath()
        switch h.tip {
        case .flat:
            p.addLines(between: [CGPoint(x: -b, y: y0), CGPoint(x: b, y: y0), CGPoint(x: t, y: y1), CGPoint(x: -t, y: y1)])
        case .point:
            p.addLines(between: [CGPoint(x: -b, y: y0), CGPoint(x: b, y: y0), CGPoint(x: t, y: y1 - t * 3),
                                 CGPoint(x: 0, y: y1), CGPoint(x: -t, y: y1 - t * 3)])
        case .round:
            return CGPath(roundedRect: CGRect(x: -b, y: y0 - b, width: 2 * b, height: y1 - y0 + b), cornerWidth: b, cornerHeight: b, transform: nil)
        case .leaf:
            return leaf(base: b, width: t, from: y0, to: y1)
        }
        p.closeSubpath()
        return p
    }

    /// A leaf (feuille) hand: slim at the root, widest a little past the middle, ending in a fine point.
    private func leaf(base b: CGFloat, width w: CGFloat, from y0: CGFloat, to y1: CGFloat) -> CGPath {
        let L = y1 - y0
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -b, y: y0))
        p.addLine(to: CGPoint(x: b, y: y0))
        p.addQuadCurve(to: CGPoint(x: w, y: y0 + 0.58 * L), control: CGPoint(x: w * 0.9, y: y0 + 0.3 * L))
        p.addQuadCurve(to: CGPoint(x: 0, y: y1), control: CGPoint(x: w * 0.95, y: y0 + 0.86 * L))
        p.addQuadCurve(to: CGPoint(x: -w, y: y0 + 0.58 * L), control: CGPoint(x: -w * 0.95, y: y0 + 0.86 * L))
        p.addQuadCurve(to: CGPoint(x: -b, y: y0), control: CGPoint(x: -w * 0.9, y: y0 + 0.3 * L))
        p.closeSubpath()
        return p
    }

    /// The luminous channel inside a hand.
    private func lumePath(_ h: HandSpec) -> CGPath {
        let L = h.len * R
        let ya = 0.24 * L
        let yb = h.tip == .point ? L - h.wTip * R * 1.9 : L - h.wTip * R * 0.35
        func half(_ y: CGFloat) -> CGFloat {
            let b = h.wBase * R / 2, t = h.wTip * R / 2, y0 = -h.tail * R
            return (b + (t - b) * (y - y0) / (L - y0)) * 0.52
        }
        if h.tip == .leaf {
            return leaf(base: h.wBase * R * 0.2, width: h.wTip * R * 0.24, from: 0.34 * L, to: 0.9 * L)
        }
        if h.tip == .round {
            let w = h.wBase * R * 0.5
            return CGPath(roundedRect: CGRect(x: -w / 2, y: ya, width: w, height: yb - ya - w * 0.3), cornerWidth: w / 2, cornerHeight: w / 2, transform: nil)
        }
        let p = CGMutablePath()
        p.addLines(between: [CGPoint(x: -half(ya), y: ya), CGPoint(x: half(ya), y: ya), CGPoint(x: half(yb), y: yb), CGPoint(x: -half(yb), y: yb)])
        if h.tip == .point { p.addLine(to: CGPoint(x: 0, y: yb + half(yb) * 1.6)); p.addLine(to: CGPoint(x: -half(yb), y: yb)) }
        p.closeSubpath()
        return p
    }

    private func shape(_ path: CGPath, _ fill: NSColor) -> CAShapeLayer {
        let bb = path.boundingBoxOfPath.insetBy(dx: -1, dy: -1)
        let l = CAShapeLayer()
        l.frame = bb
        var t = CGAffineTransform(translationX: -bb.minX, y: -bb.minY)
        l.path = path.copy(using: &t)
        l.fillColor = fill.cgColor
        l.contentsScale = scale
        l.allowsEdgeAntialiasing = true
        return l
    }

    /// A pivot with no size of its own: its sublayers are laid out around (0, 0), the centre of the clock.
    private func pivot(at p: CGPoint) -> CALayer {
        let l = CALayer()
        l.bounds = .zero
        l.position = p
        return l
    }

    /// A blurred copy of a hand, lower down: its shadow on the dial. Turns with the hand.
    private func shadowArm(_ path: CGPath, lift: CGFloat) -> CALayer {
        let arm = pivot(at: CGPoint(x: C.x + lift * 0.4, y: C.y - lift))
        let bb = path.boundingBoxOfPath
        let s = CALayer()
        s.frame = bb
        var t = CGAffineTransform(translationX: -bb.minX, y: -bb.minY)
        s.shadowPath = path.copy(using: &t)
        s.shadowColor = colors.shadow.cgColor
        s.shadowOpacity = colors.dark ? 0.85 : 0.4
        s.shadowRadius = 0.004 * R + lift * 0.35
        s.shadowOffset = .zero
        arm.addSublayer(s)
        face.addSublayer(arm)
        return arm
    }

    /// Hour or minute hand: two facets meeting at a ridge, and a luminous channel when it has one.
    private func hand(_ h: HandSpec, lift: CGFloat) -> [CALayer] {
        let c = colors
        let path = outline(h)
        let shadow = shadowArm(path, lift: lift)
        let arm = pivot(at: C)
        let left = path.intersection(CGPath(rect: CGRect(x: -10 * R, y: -10 * R, width: 10 * R, height: 20 * R), transform: nil))
        let right = path.intersection(CGPath(rect: CGRect(x: 0, y: -10 * R, width: 10 * R, height: 20 * R), transform: nil))
        arm.addSublayer(shape(left, c.handLight))
        arm.addSublayer(shape(right, c.hand))
        if h.lume {
            let l = shape(lumePath(h), c.lume)
            if c.glows {
                l.shadowColor = c.glow.cgColor
                l.shadowOpacity = 0.9
                l.shadowRadius = 0.024 * R
                l.shadowOffset = .zero
                l.shadowPath = l.path
            } else {
                l.strokeColor = c.hand.withAlphaComponent(0.35).cgColor
                l.lineWidth = max(0.5, 0.0015 * R)
            }
            arm.addSublayer(l)
        }
        face.addSublayer(arm)
        return [shadow, arm]
    }

    private func disc(_ d: CGFloat, at p: CGPoint, colors cs: [NSColor]) -> CALayer {
        let g = CAGradientLayer()
        g.type = .radial
        g.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        g.position = p
        g.cornerRadius = d / 2
        g.masksToBounds = true
        g.startPoint = CGPoint(x: 0.36, y: 0.66)
        g.endPoint = CGPoint(x: 1.05, y: -0.05)
        g.colors = cs.map(\.cgColor)
        return g
    }

    private func buildHands() {
        let c = colors
        let h = hands
        hourArms = hand(h.hour, lift: 0.012 * R)
        minuteArms = hand(h.minute, lift: 0.02 * R)

        // The domed cap that holds the hour and minute hands.
        let capD = h.cap * R
        let capShadow = CALayer()
        capShadow.frame = CGRect(x: C.x - capD / 2 + 0.008 * R, y: C.y - capD / 2 - 0.02 * R, width: capD, height: capD)
        capShadow.shadowPath = CGPath(ellipseIn: capShadow.bounds, transform: nil)
        capShadow.shadowColor = c.shadow.cgColor
        capShadow.shadowOpacity = c.dark ? 0.85 : 0.4
        capShadow.shadowRadius = 0.012 * R
        face.addSublayer(capShadow)
        face.addSublayer(disc(capD, at: C, colors: [c.handLight, c.hand, c.hand.blended(withFraction: 0.3, of: .black) ?? c.hand]))

        if config.seconds != .off {
            let w = h.secW * R
            let needle = CGMutablePath()
            needle.addRect(CGRect(x: -w / 2, y: -h.secTail * R, width: w, height: (h.secLen + h.secTail) * R))
            var extras: [(CGFloat, CGFloat)] = []   // (diameter, y), in R
            switch config.style {
            case .index: extras.append((0.066, -0.17))
            case .quiet: extras.append((0.052, 0.68))
            case .numerals: extras.append((0.03, -0.15))
            case .roman: extras.append((0.03, -0.13))
            case .sector, .hairline: break
            }
            for (d, y) in extras { needle.addEllipse(in: CGRect(x: -d * R / 2, y: y * R - d * R / 2, width: d * R, height: d * R)) }
            let shadow = shadowArm(needle, lift: 0.03 * R)
            let arm = pivot(at: C)
            let body = shape(needle, c.accent)
            arm.addSublayer(body)
            // A lit edge down one side of the needle.
            let edge = CALayer()
            edge.frame = CGRect(x: -w / 2, y: 0.02 * R, width: w * 0.4, height: (h.secLen - 0.02) * R)
            edge.backgroundColor = NSColor.white.withAlphaComponent(0.28).cgColor
            arm.addSublayer(edge)
            if c.glows {
                let d = (config.style == .quiet ? 0.026 : 0.024) * R
                let y = (config.style == .quiet ? 0.68 : 0.7) * R
                let dot = CALayer()
                dot.frame = CGRect(x: -d / 2, y: y - d / 2, width: d, height: d)
                dot.cornerRadius = d / 2
                dot.backgroundColor = c.lume.cgColor
                glow(dot)
                arm.addSublayer(dot)
            }
            face.addSublayer(arm)
            secondArms = [shadow, arm]
            let accentDark = c.accent.blended(withFraction: 0.3, of: .black) ?? c.accent
            let accentLight = c.accent.blended(withFraction: 0.35, of: .white) ?? c.accent
            face.addSublayer(disc(h.secCap * R, at: C, colors: [accentLight, c.accent, accentDark]))
        }

        let pinD = 0.016 * R
        face.addSublayer(disc(pinD, at: C, colors: [NSColor(white: 0.95, alpha: 1), NSColor(white: 0.7, alpha: 1), NSColor(white: 0.45, alpha: 1)]))
    }

    // MARK: - Motion

    private static func secondsOfDay(_ d: Date) -> Double {
        d.timeIntervalSince(Calendar.current.startOfDay(for: d))
    }

    private func rotate(_ layers: [CALayer], to angle: CGFloat) {
        for l in layers { l.removeAnimation(forKey: "spin"); l.setAffineTransform(CGAffineTransform(rotationAngle: angle)) }
    }

    /// One full turn per period, forever, starting from the current angle. The render server does the rest.
    private func spin(_ layers: [CALayer], from angle: CGFloat, period: CFTimeInterval, at t: CFTimeInterval) {
        for l in layers {
            l.setAffineTransform(CGAffineTransform(rotationAngle: angle))
            let a = CABasicAnimation(keyPath: "transform.rotation.z")
            a.fromValue = angle
            a.toValue = angle - 2 * .pi
            a.duration = period
            a.repeatCount = .infinity
            a.beginTime = t
            a.isRemovedOnCompletion = false
            l.add(a, forKey: "spin")
        }
    }

    private func syncHands() {
        let now = frozen ?? Date()
        let sod = Self.secondsOfDay(now)
        let hourA = -2 * CGFloat.pi * CGFloat(sod.truncatingRemainder(dividingBy: 43200) / 43200)
        let minA = -2 * CGFloat.pi * CGFloat(sod.truncatingRemainder(dividingBy: 3600) / 3600)
        let secFrac = sod.truncatingRemainder(dividingBy: 60)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if frozen != nil {
            rotate(hourArms, to: hourA)
            rotate(minuteArms, to: minA)
            rotate(secondArms, to: -2 * .pi * CGFloat(secFrac.rounded(.down) / 60))
        } else {
            let t = CACurrentMediaTime()
            spin(hourArms, from: hourA, period: 43200, at: t)
            spin(minuteArms, from: minA, period: 3600, at: t)
            switch config.seconds {
            case .sweep:
                spin(secondArms, from: -2 * .pi * CGFloat(secFrac / 60), period: 60, at: t)
            case .tick, .off:
                secAngle = -2 * .pi * CGFloat(secFrac.rounded(.down) / 60)
                rotate(secondArms, to: secAngle)
            }
            syncedAt = (t, now)
        }
        CATransaction.commit()
    }

    private func startMotion() {
        stopTimer()
        syncHands()
        lastDay = Calendar.current.component(.day, from: frozen ?? Date())
        guard frozen == nil, window != nil else { return }

        if allowsDrift { startDrift() }
        if allowsDim && config.dim {
            // After an hour, ease the whole picture down to about half brightness over twenty minutes.
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 0; a.toValue = 0.45
            a.beginTime = CACurrentMediaTime() + 3600
            a.duration = 1200
            a.fillMode = .both
            a.isRemovedOnCompletion = false
            dimmer.add(a, forKey: "dim")
        }
        scheduleTick()
    }

    /// Burn-in guard: the whole clock wanders on a slow Lissajous path, so no pixel holds the same
    /// colour for long. Strong also breathes the size a little.
    private func startDrift() {
        let m = min(bounds.width, bounds.height)
        let strong = config.burnGuard == .strong
        let amp = m * (strong ? 0.035 : 0.02)
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        let path = CGMutablePath()
        let steps = 360
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let p = CGPoint(x: c.x + amp * sin(3 * t), y: c.y + amp * 0.8 * sin(2 * t))
            i == 0 ? path.move(to: p) : path.addLine(to: p)
        }
        let drift = CAKeyframeAnimation(keyPath: "position")
        drift.path = path
        drift.duration = strong ? 480 : 900
        drift.repeatCount = .infinity
        drift.calculationMode = .paced
        drift.isRemovedOnCompletion = false
        face.add(drift, forKey: "drift")

        if strong {
            let breathe = CABasicAnimation(keyPath: "transform.scale")
            breathe.fromValue = 1; breathe.toValue = 0.95
            breathe.duration = 290
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breathe.isRemovedOnCompletion = false
            face.add(breathe, forKey: "breathe")
        }
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    /// Fires on each whole second.
    private func scheduleTick() {
        let delay = 1 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1)
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + delay + 0.002, leeway: .milliseconds(2))
        t.setEventHandler { [weak self] in self?.onSecond() }
        t.resume()
        timer = t
    }

    private func onSecond() {
        let now = Date()
        // Sleep or a clock change knocks the spins out of step with the wall clock: start them again.
        if abs((CACurrentMediaTime() - syncedAt.media) - now.timeIntervalSince(syncedAt.wall)) > 0.25 { syncHands() }

        let day = Calendar.current.component(.day, from: now)
        if day != lastDay, let w = dateWindow {
            lastDay = day
            w.day = day
            w.setNeedsDisplay()
        }

        if config.seconds == .tick, !secondArms.isEmpty {
            let s = Int(Self.secondsOfDay(now).rounded()) % 60
            var target = -2 * CGFloat.pi * CGFloat(s) / 60
            while target > secAngle + .pi { target -= 2 * .pi }
            while target < secAngle - .pi { target += 2 * .pi }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for l in secondArms {
                l.setAffineTransform(CGAffineTransform(rotationAngle: target))
                let a = CASpringAnimation(keyPath: "transform.rotation.z")
                a.fromValue = secAngle
                a.toValue = target
                a.mass = 0.4
                a.stiffness = 520
                a.damping = 15
                a.duration = a.settlingDuration
                l.add(a, forKey: "tick")
            }
            CATransaction.commit()
            secAngle = target
        }
        scheduleTick()
    }
}

/// A few characters, drawn once and centred on their ink.
final class GlyphLayer: CALayer {
    var text = ""
    var font: CTFont?
    var color: CGColor = .black
    var tracking: CGFloat = 0

    override init() { super.init() }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(in ctx: CGContext) {
        guard let font else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            .kern: tracking,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        let ink = CTLineGetImageBounds(line, ctx)
        ctx.textPosition = CGPoint(x: (bounds.width - ink.width) / 2 - ink.minX,
                                   y: (bounds.height - ink.height) / 2 - ink.minY)
        CTLineDraw(line, ctx)
    }
}

/// The date, seen through a cut in the dial: a recessed frame, the white of the date disc,
/// and the shadow the dial's edge throws onto it.
final class DateWindowLayer: CALayer {
    var day = 1
    var font: CTFont?
    var colors: Palette.Colors?

    override init() { super.init() }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(in ctx: CGContext) {
        guard let c = colors, let font else { return }
        let b = bounds
        let h = b.height
        let outerR = h * 0.1

        // The cut: a slightly darker recess.
        let recess = c.surface.blended(withFraction: c.dark ? 0.38 : 0.13, of: .black) ?? c.surface
        ctx.addPath(CGPath(roundedRect: b, cornerWidth: outerR, cornerHeight: outerR, transform: nil))
        ctx.setFillColor(recess.cgColor)
        ctx.fillPath()

        // The date disc.
        let inner = b.insetBy(dx: h * 0.075, dy: h * 0.075)
        let innerR = outerR * 0.55
        let innerPath = CGPath(roundedRect: inner, cornerWidth: innerR, cornerHeight: innerR, transform: nil)
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()
        ctx.setFillColor(c.wheel.cgColor)
        ctx.fill(inner)

        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): c.wheelInk.cgColor,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "\(day)", attributes: attrs))
        let ink = CTLineGetImageBounds(line, ctx)
        ctx.textPosition = CGPoint(x: inner.midX - ink.width / 2 - ink.minX, y: inner.midY - ink.height / 2 - ink.minY)
        CTLineDraw(line, ctx)

        // The upper edge of the cut shades the disc; light catches the lower lip.
        let shade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                               colors: [NSColor.black.withAlphaComponent(c.dark ? 0.55 : 0.26).cgColor,
                                        NSColor.black.withAlphaComponent(0).cgColor] as CFArray,
                               locations: [0, 1])!
        ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: inner.maxY), end: CGPoint(x: 0, y: inner.maxY - h * 0.26), options: [])
        ctx.drawLinearGradient(shade, start: CGPoint(x: inner.minX, y: 0), end: CGPoint(x: inner.minX + h * 0.12, y: 0), options: [])
        ctx.restoreGState()

        ctx.setStrokeColor(NSColor.white.withAlphaComponent(c.dark ? 0.12 : 0.45).cgColor)
        ctx.setLineWidth(max(0.5, h * 0.018))
        ctx.move(to: CGPoint(x: b.minX + outerR, y: b.minY + h * 0.009))
        ctx.addLine(to: CGPoint(x: b.maxX - outerR, y: b.minY + h * 0.009))
        ctx.strokePath()
    }
}
