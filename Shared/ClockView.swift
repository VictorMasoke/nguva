import AppKit
import QuartzCore

/// The Nguva clock. Every part of the dial is its own small layer, so the clock stays sharp at any size
/// and the GPU does the work: the hands turn with long-running Core Animation spins, which costs
/// next to nothing in CPU. A one-second timer only re-checks the time and moves the ticking seconds hand.
final class ClockView: NSView {
    var config: NguvaConfig { didSet { if config != oldValue { rebuild() } } }
    /// A fixed moment for stills (icon, screenshots). Nil means live.
    var frozen: Date? { didSet { rebuild() } }
    /// Dimming after an hour only makes sense full screen.
    var allowsDim = false
    /// Drift is kept on everywhere so the preview shows what the saver does.
    var allowsDrift = true

    private let field = CALayer()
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
        let scale = window?.backingScaleFactor ?? 2
        if built?.size != bounds.size || built?.scale != scale || built?.config != config { rebuild() }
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

    private var radius: CGFloat { min(bounds.width, bounds.height) * 0.43 }

    /// Point on the dial at a clock angle (radians, clockwise from 12), in face coordinates.
    private func polar(_ r: CGFloat, _ angle: CGFloat, _ R: CGFloat) -> CGPoint {
        CGPoint(x: R + r * sin(angle), y: R + r * cos(angle))
    }

    private struct Hands {
        var hourL, hourW, minL, minW, tail, secL, secW, secTail: CGFloat
        var round: Bool
        var cap, secCap: CGFloat
    }

    private var hands: Hands {
        switch config.style {
        case .numerals: Hands(hourL: 0.5, hourW: 0.046, minL: 0.88, minW: 0.03, tail: 0.07,
                              secL: 0.86, secW: 0.009, secTail: 0.2, round: false, cap: 0.072, secCap: 0.042)
        case .index:    Hands(hourL: 0.56, hourW: 0.062, minL: 0.88, minW: 0.044, tail: 0.09,
                              secL: 0.88, secW: 0.0105, secTail: 0.24, round: false, cap: 0.088, secCap: 0.05)
        case .quiet:    Hands(hourL: 0.5, hourW: 0.032, minL: 0.82, minW: 0.021, tail: 0,
                              secL: 0.84, secW: 0.0065, secTail: 0.14, round: true, cap: 0.05, secCap: 0.03)
        }
    }

    // MARK: - Build

    func rebuild() {
        guard let root = layer, bounds.width > 4, bounds.height > 4 else { return }
        let scale = window?.backingScaleFactor ?? 2
        built = (bounds.size, scale, config)
        let c = config.palette.colors
        let R = radius
        let unit = R

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        face.sublayers?.forEach { $0.removeFromSuperlayer() }
        face.removeAllAnimations()
        dimmer.removeAllAnimations()
        hourArms = []; minuteArms = []; secondArms = []

        root.backgroundColor = c.field.cgColor
        field.frame = bounds
        field.backgroundColor = c.field.cgColor
        root.addSublayer(field)

        face.bounds = CGRect(x: 0, y: 0, width: 2 * R, height: 2 * R)
        face.position = CGPoint(x: bounds.midX, y: bounds.midY)
        face.transform = CATransform3DIdentity
        root.addSublayer(face)

        // The face, lifted off the wall by a soft shadow.
        let disc = CALayer()
        disc.frame = face.bounds
        disc.cornerRadius = R
        disc.backgroundColor = c.dial.cgColor
        disc.shadowPath = CGPath(ellipseIn: face.bounds, transform: nil)
        disc.shadowColor = NSColor.black.cgColor
        disc.shadowOpacity = c.dark ? 0.55 : 0.2
        disc.shadowRadius = 0.07 * unit
        disc.shadowOffset = CGSize(width: 0, height: -0.03 * unit)
        face.addSublayer(disc)

        buildMarkers(R: R, c: c, scale: scale)
        buildHands(R: R, c: c)

        dimmer.frame = bounds
        dimmer.backgroundColor = NSColor.black.cgColor
        dimmer.opacity = 0
        root.addSublayer(dimmer)
        CATransaction.commit()

        startMotion()
    }

    private func tick(_ size: CGSize, at r: CGFloat, angle: CGFloat, color: NSColor, R: CGFloat, round: Bool = false) {
        let l = CALayer()
        l.bounds = CGRect(origin: .zero, size: size)
        l.position = polar(r, angle, R)
        l.setAffineTransform(CGAffineTransform(rotationAngle: -angle))
        l.backgroundColor = color.cgColor
        l.cornerRadius = round ? min(size.width, size.height) / 2 : min(size.width, size.height) * 0.12
        l.allowsEdgeAntialiasing = true
        face.addSublayer(l)
    }

    private func text(_ s: String, font: CTFont, color: NSColor, at p: CGPoint, box: CGSize, tracking: CGFloat = 0, scale: CGFloat) {
        let l = GlyphLayer()
        l.text = s; l.font = font; l.color = color.cgColor; l.tracking = tracking
        l.bounds = CGRect(origin: .zero, size: box)
        l.position = p
        l.contentsScale = scale
        l.setNeedsDisplay()
        face.addSublayer(l)
    }

    private func buildMarkers(R: CGFloat, c: Palette.Colors, scale: CGFloat) {
        let tf = config.typeface
        let minor = c.ink.withAlphaComponent(0.5)
        var windowCentre: CGFloat = 0.6
        var brandY: CGFloat = 0.42

        switch config.style {
        case .numerals:
            for i in 0..<60 {
                let a = CGFloat(i) / 60 * 2 * .pi
                if i % 5 == 0 {
                    tick(CGSize(width: 0.016 * R, height: 0.07 * R), at: 0.905 * R, angle: a, color: c.ink, R: R)
                } else {
                    tick(CGSize(width: 0.0065 * R, height: 0.034 * R), at: 0.923 * R, angle: a, color: minor, R: R)
                }
            }
            let font = tf.font(.numeral, size: 0.15 * R)
            for h in 1...12 where !(h == 3 && config.date) {
                let a = CGFloat(h) / 12 * 2 * .pi
                text("\(h)", font: font, color: c.ink, at: polar(0.7 * R, a, R),
                     box: CGSize(width: 0.36 * R, height: 0.26 * R), scale: scale)
            }
            windowCentre = 0.7
            brandY = 0.4
        case .index:
            for i in 0..<60 where i % 5 != 0 {
                let a = CGFloat(i) / 60 * 2 * .pi
                tick(CGSize(width: 0.0065 * R, height: 0.032 * R), at: 0.925 * R, angle: a, color: minor, R: R)
            }
            for h in 0..<12 {
                let a = CGFloat(h) / 12 * 2 * .pi
                if h == 0 {
                    for dx in [-0.034, 0.034] as [CGFloat] {
                        let l = CALayer()
                        l.bounds = CGRect(x: 0, y: 0, width: 0.036 * R, height: 0.2 * R)
                        l.position = CGPoint(x: R + dx * R, y: R + 0.83 * R)
                        l.backgroundColor = c.ink.cgColor
                        l.cornerRadius = 0.004 * R
                        face.addSublayer(l)
                    }
                } else {
                    tick(CGSize(width: 0.046 * R, height: 0.2 * R), at: 0.83 * R, angle: a, color: c.ink, R: R)
                }
            }
            windowCentre = 0.56
            brandY = 0.5
        case .quiet:
            for h in 0..<12 {
                let a = CGFloat(h) / 12 * 2 * .pi
                if h % 3 == 0 {
                    tick(CGSize(width: 0.026 * R, height: 0.13 * R), at: 0.84 * R, angle: a, color: c.ink, R: R, round: true)
                } else {
                    tick(CGSize(width: 0.034 * R, height: 0.034 * R), at: 0.86 * R, angle: a, color: c.ink, R: R, round: true)
                }
            }
            windowCentre = 0.6
            brandY = 0.5
        }

        // Signature under 12.
        let brandFont = tf.font(.brand, size: 0.042 * R)
        text("NGUVA", font: brandFont, color: c.ink.withAlphaComponent(0.82), at: CGPoint(x: R, y: R + brandY * R),
             box: CGSize(width: 0.6 * R, height: 0.1 * R), tracking: 0.042 * R * 0.36, scale: scale)

        // Date cut-out at 3.
        if config.date {
            let w = DateWindowLayer()
            w.bounds = CGRect(x: 0, y: 0, width: 0.2 * R, height: 0.14 * R)
            w.position = CGPoint(x: R + windowCentre * R, y: R)
            w.contentsScale = scale
            w.font = tf.font(.date, size: 0.092 * R)
            w.colors = c
            w.day = Calendar.current.component(.day, from: frozen ?? Date())
            w.setNeedsDisplay()
            face.addSublayer(w)
            dateWindow = w
        } else {
            dateWindow = nil
        }
    }

    /// One hand: the part that turns, plus a blurred twin a little lower that stands in for its shadow.
    private func arm(_ rects: [(CGRect, CGFloat, NSColor)], lift: CGFloat, R: CGFloat, c: Palette.Colors) -> [CALayer] {
        let box = CGRect(x: 0, y: 0, width: 2 * R, height: 2 * R)
        let shadow = CALayer()
        shadow.bounds = box
        shadow.position = CGPoint(x: R + lift * 0.35, y: R - lift)
        let path = CGMutablePath()
        for (r, corner, _) in rects {
            path.addRoundedRect(in: r.offsetBy(dx: R, dy: R), cornerWidth: corner, cornerHeight: corner)
        }
        shadow.shadowPath = path
        shadow.shadowColor = NSColor.black.cgColor
        shadow.shadowOpacity = c.dark ? 0.5 : 0.26
        shadow.shadowRadius = 0.012 * R + lift * 0.4
        shadow.shadowOffset = .zero
        face.addSublayer(shadow)

        let hand = CALayer()
        hand.bounds = box
        hand.position = CGPoint(x: R, y: R)
        for (r, corner, color) in rects {
            let p = CALayer()
            p.frame = r.offsetBy(dx: R, dy: R)
            p.backgroundColor = color.cgColor
            p.cornerRadius = corner
            p.allowsEdgeAntialiasing = true
            hand.addSublayer(p)
        }
        face.addSublayer(hand)
        return [shadow, hand]
    }

    private func buildHands(R: CGFloat, c: Palette.Colors) {
        let h = hands
        func bar(_ w: CGFloat, _ len: CGFloat, _ tail: CGFloat, _ color: NSColor) -> (CGRect, CGFloat, NSColor) {
            let rect = CGRect(x: -w * R / 2, y: -tail * R, width: w * R, height: (len + tail) * R)
            return (rect, h.round ? w * R / 2 : w * R * 0.14, color)
        }
        func disc(_ d: CGFloat, at y: CGFloat = 0, _ color: NSColor) -> (CGRect, CGFloat, NSColor) {
            (CGRect(x: -d * R / 2, y: y * R - d * R / 2, width: d * R, height: d * R), d * R / 2, color)
        }

        hourArms = arm([bar(h.hourW, h.hourL, h.tail, c.ink)], lift: 0.012 * R, R: R, c: c)
        minuteArms = arm([bar(h.minW, h.minL, h.tail, c.ink)], lift: 0.018 * R, R: R, c: c)

        // Hub that holds hour and minute hands.
        let hub = CALayer()
        hub.bounds = CGRect(x: 0, y: 0, width: h.cap * R, height: h.cap * R)
        hub.position = CGPoint(x: R, y: R)
        hub.cornerRadius = h.cap * R / 2
        hub.backgroundColor = c.ink.cgColor
        face.addSublayer(hub)

        if config.seconds != .off {
            var parts = [bar(h.secW, h.secL, h.secTail, c.accent), disc(h.secCap, c.accent)]
            switch config.style {
            case .index: parts.append(disc(0.062, at: -0.17, c.accent))
            case .quiet: parts.append(disc(0.05, at: 0.68, c.accent))
            case .numerals: break
            }
            secondArms = arm(parts, lift: 0.026 * R, R: R, c: c)
        }

        let pin = CALayer()
        let p = 0.016 * R
        pin.bounds = CGRect(x: 0, y: 0, width: p, height: p)
        pin.position = CGPoint(x: R, y: R)
        pin.cornerRadius = p / 2
        pin.backgroundColor = c.dial.cgColor
        face.addSublayer(pin)
    }

    // MARK: - Motion

    private static func secondsOfDay(_ d: Date) -> Double {
        let cal = Calendar.current
        let start = cal.startOfDay(for: d)
        return d.timeIntervalSince(start)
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
        let amp = m * (strong ? 0.04 : 0.02)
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
        let now = Date()
        let delay = 1 - now.timeIntervalSince1970.truncatingRemainder(dividingBy: 1)
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + delay + 0.002, leeway: .milliseconds(2))
        t.setEventHandler { [weak self] in self?.onSecond() }
        t.resume()
        timer = t
    }

    private func onSecond() {
        let now = Date()
        // Sleep or a clock change knocks the spins out of step with the wall clock: start them again.
        let mediaElapsed = CACurrentMediaTime() - syncedAt.media
        let wallElapsed = now.timeIntervalSince(syncedAt.wall)
        if abs(mediaElapsed - wallElapsed) > 0.25 { syncHands() }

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
        let recess = c.dial.blended(withFraction: c.dark ? 0.55 : 0.28, of: .black) ?? c.dial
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
