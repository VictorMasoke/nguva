import AppKit
import CoreText

// MARK: - Palettes: five colourways, four or five colours each.

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

enum Palette: String, CaseIterable, Codable {
    case linen, sage, mist, clay, eucalyptus, indigo, olive, ember
    case night, harbour, lagoon, forest, iris, emerald, admiral
    case chalk, noir, cobalt, saffron, vermilion, bordeaux

    /// Light, muted surfaces.
    static let soft: [Palette] = [.linen, .sage, .mist, .clay, .eucalyptus, .indigo, .olive, .ember]
    /// Dark, calm surfaces. Night's hands glow.
    static let deep: [Palette] = [.night, .harbour, .lagoon, .forest, .iris, .emerald, .admiral]
    /// Full contrast.
    static let bold: [Palette] = [.chalk, .noir, .cobalt, .saffron, .vermilion, .bordeaux]

    var title: String {
        switch self {
        case .linen: "Linen"
        case .sage: "Sage"
        case .mist: "Mist"
        case .clay: "Clay"
        case .night: "Night"
        case .chalk: "Chalk"
        case .noir: "Noir"
        case .cobalt: "Cobalt"
        case .saffron: "Saffron"
        case .vermilion: "Vermilion"
        case .eucalyptus: "Eucalyptus"
        case .indigo: "Indigo"
        case .olive: "Olive"
        case .ember: "Ember"
        case .harbour: "Harbour"
        case .lagoon: "Lagoon"
        case .forest: "Forest"
        case .iris: "Iris"
        case .emerald: "Emerald"
        case .admiral: "Admiral"
        case .bordeaux: "Bordeaux"
        }
    }

    struct Colors {
        let surface: NSColor    // the dial, which is the whole screen
        let ink: NSColor        // printed numerals, ticks, raised markers
        let hand: NSColor       // hand body (shaded side)
        let handLight: NSColor  // hand body (lit side)
        let lume: NSColor       // luminous inserts
        let accent: NSColor     // seconds hand
        let wheel: NSColor      // date disc
        let wheelInk: NSColor   // date numeral
        let dark: Bool          // dark dial: deeper shadows, softer light
        var glows = false       // luminous hands and markers that glow (Night)

        var shadow: NSColor { surface.blended(withFraction: dark ? 0.85 : 0.62, of: .black) ?? .black }
        var glow: NSColor { NSColor(srgbRed: 0.55, green: 0.98, blue: 0.72, alpha: 1) }
    }

    private static func light(_ surface: UInt32, _ ink: UInt32, _ accent: UInt32, _ wheel: UInt32) -> Colors {
        let i = NSColor(hex: ink)
        let s = NSColor(hex: surface)
        return Colors(surface: s, ink: i, hand: i,
                      handLight: i.blended(withFraction: 0.3, of: .white) ?? i,
                      lume: s.blended(withFraction: 0.32, of: .white) ?? s, accent: NSColor(hex: accent),
                      wheel: NSColor(hex: wheel), wheelInk: i, dark: false)
    }

    /// High-contrast colourways: crisp hands in one strong colour, faceted for depth.
    private static func bold(_ surface: UInt32, _ ink: UInt32, _ accent: UInt32, _ wheel: UInt32, _ wheelInk: UInt32, dark: Bool) -> Colors {
        let i = NSColor(hex: ink)
        let s = NSColor(hex: surface)
        let lit = dark ? i : (i.blended(withFraction: 0.32, of: .white) ?? i)
        let shaded = dark ? (i.blended(withFraction: 0.22, of: .black) ?? i) : i
        return Colors(surface: s, ink: i, hand: shaded, handLight: lit,
                      lume: dark ? (i.blended(withFraction: 0.18, of: s) ?? i) : (s.blended(withFraction: 0.5, of: .white) ?? s),
                      accent: NSColor(hex: accent), wheel: NSColor(hex: wheel), wheelInk: NSColor(hex: wheelInk), dark: dark)
    }

    var colors: Colors {
        switch self {
        case .linen: Self.light(0xEAE5DC, 0x48443E, 0xCF6F55, 0xF7F3EC)
        case .sage:  Self.light(0xC9D1C2, 0x3D4840, 0xD88E4C, 0xEEF1E9)
        case .mist:  Self.light(0xC9D2DA, 0x35414C, 0xDC7A5E, 0xEFF3F6)
        case .clay:  Self.light(0xE4D1C4, 0x553F37, 0x4E8580, 0xF6EDE6)
        case .night: Colors(surface: NSColor(hex: 0x181B1F), ink: NSColor(hex: 0x86837C),
                            hand: NSColor(hex: 0x8D9298), handLight: NSColor(hex: 0xC9CDD2),
                            lume: NSColor(hex: 0xD9F6E1), accent: NSColor(hex: 0xE3855A),
                            wheel: NSColor(hex: 0x23272C), wheelInk: NSColor(hex: 0xB9B4A9), dark: true, glows: true)
        case .chalk:     Self.bold(0xF3F0E9, 0x121212, 0xE63B2E, 0xFFFFFF, 0x121212, dark: false)
        case .noir:      Self.bold(0x0B0B0C, 0xF4F3EF, 0xFF5A1F, 0xF4F3EF, 0x0B0B0C, dark: true)
        case .cobalt:    Self.bold(0x1F45B0, 0xF6F3EA, 0xFFC52E, 0xF6F3EA, 0x1F45B0, dark: true)
        case .saffron:   Self.bold(0xF0B323, 0x141414, 0x1D3FBF, 0xFBF6EA, 0x141414, dark: false)
        case .vermilion: Self.bold(0xD8432C, 0xFBF5EC, 0x151515, 0xFBF5EC, 0xD8432C, dark: true)
        case .bordeaux:  Self.bold(0x790D16, 0xF5EFE1, 0xAEC4D4, 0xF5EFE1, 0x790D16, dark: true)
        // Soft and deep colourways drawn from Color Hunt palettes.
        case .eucalyptus: Self.light(0xE4EEEA, 0x123B36, 0x3E8E7E, 0xF4F8F6)
        case .indigo:     Self.light(0xF4F0EB, 0x3B3B5E, 0xC27E7E, 0xFBF9F6)
        case .olive:      Self.light(0xF5EFE3, 0x4F5B2A, 0xB8892D, 0xFBF8F1)
        case .ember:      Self.light(0xFCF2E5, 0x524646, 0xEC5B38, 0xFFFAF3)
        case .harbour:    Self.bold(0x1C2541, 0xD9E2EA, 0x5BC0BE, 0xD9E2EA, 0x1C2541, dark: true)
        case .lagoon:     Self.bold(0x1A4C59, 0xFFEED9, 0xC18652, 0xE9C5A2, 0x1A4C59, dark: true)
        case .forest:     Self.bold(0x1F3123, 0xF0DFC1, 0xBE6C11, 0xF0DFC1, 0x1F3123, dark: true)
        case .iris:       Self.bold(0x463A5D, 0xF5E2AB, 0xAA87AF, 0xF5E2AB, 0x463A5D, dark: true)
        case .emerald:    Self.bold(0x123F36, 0xE8DCC4, 0xC49A45, 0xE8DCC4, 0x123F36, dark: true)
        case .admiral:    Self.bold(0x133458, 0xFAF7BB, 0xD99B21, 0xFAF7BB, 0x133458, dark: true)
        }
    }
}

// MARK: - Dial, type and motion options

enum DialStyle: String, CaseIterable, Codable {
    case numerals, index, quiet, roman, sector, hairline
    var title: String {
        switch self {
        case .numerals: "Numerals"
        case .index: "Index"
        case .quiet: "Quiet"
        case .roman: "Roman"
        case .sector: "Sector"
        case .hairline: "Hairline"
        }
    }
}

enum Typeface: String, CaseIterable, Codable {
    case jost, instrument, shoulders

    var title: String {
        switch self {
        case .jost: "Jost"
        case .instrument: "Instrument Serif"
        case .shoulders: "Big Shoulders"
        }
    }

    enum Role { case numeral, date, brand }

    /// PostScript names of the bundled fonts (named instances of the variable files).
    func name(_ role: Role) -> String {
        switch (self, role) {
        case (.jost, .numeral): "Jost-Regular"
        case (.jost, .date): "JostRoman-Medium"
        case (.jost, .brand): "JostRoman-Medium"
        case (.instrument, _): "InstrumentSerif-Regular"
        case (.shoulders, .numeral): "BigShouldersDisplay-Medium"
        case (.shoulders, .date): "BigShouldersDisplay-SemiBold"
        case (.shoulders, .brand): "BigShouldersDisplay-Bold"
        }
    }

    /// Optical correction so numerals in each face read at the same size.
    var scale: CGFloat {
        switch self {
        case .jost: 1
        case .instrument: 1.16
        case .shoulders: 1.12
        }
    }

    func font(_ role: Role, size: CGFloat) -> CTFont {
        Fonts.register()
        return CTFontCreateWithName(name(role) as CFString, size * scale, nil)
    }
}

enum SecondsMode: String, CaseIterable, Codable {
    case sweep, tick, off
    var title: String {
        switch self {
        case .sweep: "Sweep"
        case .tick: "Tick"
        case .off: "Off"
        }
    }
}

enum BurnGuard: String, CaseIterable, Codable {
    case gentle, strong
    var title: String { self == .gentle ? "Gentle" : "Strong" }
}

// MARK: - Fonts

enum Fonts {
    private static var done = false
    /// Registers the bundled .ttf files for this process (app or screen saver).
    static func register() {
        guard !done else { return }
        done = true
        let bundle = Bundle(for: ClockView.self)
        for url in bundle.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

// MARK: - Configuration shared by the app and the screen saver

struct NguvaConfig: Codable, Equatable {
    var palette: Palette = .linen
    var style: DialStyle = .numerals
    var typeface: Typeface = .jost
    var seconds: SecondsMode = .sweep
    var date = true
    /// 5, 10, 15 … 60 around the minute track.
    var minutes = true
    var burnGuard: BurnGuard = .gentle
    var dim = true
    /// Seconds since 1970 when this was saved: the saver uses whichever copy is newer.
    var updated: Double = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = NguvaConfig.init()
        palette = (try? c.decode(Palette.self, forKey: .palette)) ?? d.palette
        style = (try? c.decode(DialStyle.self, forKey: .style)) ?? d.style
        typeface = (try? c.decode(Typeface.self, forKey: .typeface)) ?? d.typeface
        seconds = (try? c.decode(SecondsMode.self, forKey: .seconds)) ?? d.seconds
        date = (try? c.decode(Bool.self, forKey: .date)) ?? d.date
        minutes = (try? c.decode(Bool.self, forKey: .minutes)) ?? d.minutes
        burnGuard = (try? c.decode(BurnGuard.self, forKey: .burnGuard)) ?? d.burnGuard
        dim = (try? c.decode(Bool.self, forKey: .dim)) ?? d.dim
        updated = (try? c.decode(Double.self, forKey: .updated)) ?? 0
    }

    static func == (a: NguvaConfig, b: NguvaConfig) -> Bool {
        a.palette == b.palette && a.style == b.style && a.typeface == b.typeface && a.seconds == b.seconds
            && a.date == b.date && a.minutes == b.minutes && a.burnGuard == b.burnGuard && a.dim == b.dim
    }

    var json: Data? { try? JSONEncoder().encode(self) }
    static func from(_ data: Data?) -> NguvaConfig? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(NguvaConfig.self, from: data)
    }
    /// The copy the app writes into the installed saver's Resources.
    static func bundled(in bundle: Bundle) -> NguvaConfig? {
        guard let url = bundle.url(forResource: "config", withExtension: "json") else { return nil }
        return from(try? Data(contentsOf: url))
    }
}
