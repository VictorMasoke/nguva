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
    case chalk, ink, cobalt, moss, ochre

    var title: String {
        switch self {
        case .chalk: "Chalk"
        case .ink: "Ink"
        case .cobalt: "Cobalt"
        case .moss: "Moss"
        case .ochre: "Ochre"
        }
    }

    struct Colors {
        let field: NSColor      // the wall behind the clock
        let dial: NSColor       // the face
        let ink: NSColor        // hands, markers, numerals
        let accent: NSColor     // seconds hand
        let wheel: NSColor      // date disc, seen through the window
        let wheelInk: NSColor   // the date numeral
        let dark: Bool
    }

    var colors: Colors {
        switch self {
        case .chalk:  Colors(field: NSColor(hex: 0xD9D5CB), dial: NSColor(hex: 0xF0EDE6), ink: NSColor(hex: 0x1A1A1A),
                             accent: NSColor(hex: 0xE0442A), wheel: NSColor(hex: 0xFBFAF7), wheelInk: NSColor(hex: 0x1A1A1A), dark: false)
        case .ink:    Colors(field: NSColor(hex: 0x0C0C0D), dial: NSColor(hex: 0x17171A), ink: NSColor(hex: 0xECE8DF),
                             accent: NSColor(hex: 0xFF8A3D), wheel: NSColor(hex: 0x0E0E10), wheelInk: NSColor(hex: 0xECE8DF), dark: true)
        case .cobalt: Colors(field: NSColor(hex: 0x1B3A90), dial: NSColor(hex: 0x2347AA), ink: NSColor(hex: 0xF4F1EA),
                             accent: NSColor(hex: 0xFFC93C), wheel: NSColor(hex: 0xF4F1EA), wheelInk: NSColor(hex: 0x1B3A90), dark: true)
        case .moss:   Colors(field: NSColor(hex: 0x1D2B25), dial: NSColor(hex: 0x273A32), ink: NSColor(hex: 0xEAE3D1),
                             accent: NSColor(hex: 0xE59A68), wheel: NSColor(hex: 0xEAE3D1), wheelInk: NSColor(hex: 0x1D2B25), dark: true)
        case .ochre:  Colors(field: NSColor(hex: 0xCB962F), dial: NSColor(hex: 0xDEAA40), ink: NSColor(hex: 0x19160F),
                             accent: NSColor(hex: 0x2146B0), wheel: NSColor(hex: 0xF8F0DE), wheelInk: NSColor(hex: 0x19160F), dark: false)
        }
    }
}

// MARK: - Dial, type and motion options

enum DialStyle: String, CaseIterable, Codable {
    case numerals, index, quiet
    var title: String {
        switch self {
        case .numerals: "Numerals"
        case .index: "Index"
        case .quiet: "Quiet"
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
    var palette: Palette = .chalk
    var style: DialStyle = .numerals
    var typeface: Typeface = .jost
    var seconds: SecondsMode = .sweep
    var date = true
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
        burnGuard = (try? c.decode(BurnGuard.self, forKey: .burnGuard)) ?? d.burnGuard
        dim = (try? c.decode(Bool.self, forKey: .dim)) ?? d.dim
        updated = (try? c.decode(Double.self, forKey: .updated)) ?? 0
    }

    static func == (a: NguvaConfig, b: NguvaConfig) -> Bool {
        a.palette == b.palette && a.style == b.style && a.typeface == b.typeface && a.seconds == b.seconds
            && a.date == b.date && a.burnGuard == b.burnGuard && a.dim == b.dim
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
