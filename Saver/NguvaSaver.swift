import AppKit
import ScreenSaver

/// Nguva.saver. Settings come from two places: the Nguva app writes Contents/Resources/config.json
/// when it installs or updates the saver, and the Options… sheet in System Settings saves to
/// ScreenSaverDefaults. Whichever was saved last wins.
@objc(NguvaSaverView)
final class NguvaSaverView: ScreenSaverView {
    private var clock: ClockView?
    private var sheet: OptionsSheet?

    private static var bundle: Bundle { Bundle(for: NguvaSaverView.self) }
    private static var defaults: ScreenSaverDefaults? {
        ScreenSaverDefaults(forModuleWithName: bundle.bundleIdentifier ?? "click.victormasoke.nguva.saver")
    }

    static func loadConfig() -> NguvaConfig {
        let fromApp = NguvaConfig.bundled(in: bundle)
        let fromSheet = NguvaConfig.from(defaults?.data(forKey: "config"))
        switch (fromApp, fromSheet) {
        case let (a?, s?): return s.updated > a.updated ? s : a
        case let (a?, nil): return a
        case let (nil, s?): return s
        default: return NguvaConfig()
        }
    }

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1
        wantsLayer = true
        let view = ClockView(frame: bounds, config: Self.loadConfig())
        view.autoresizingMask = [.width, .height]
        view.allowsDim = !isPreview
        addSubview(view)
        clock = view
        if !isPreview {
            // legacyScreenSaver keeps old instances running after the saver stops (macOS 14+); leave cleanly.
            DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screensaver.willstop"),
                                                                object: nil, queue: .main) { _ in exit(0) }
        }
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func draw(_ rect: NSRect) {
        (clock?.config.palette.colors.surface ?? .black).setFill()
        rect.fill()
    }

    override func animateOneFrame() {}

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        let s = OptionsSheet(config: clock?.config ?? Self.loadConfig()) { [weak self] cfg in
            guard let cfg else { return }
            var saved = cfg
            saved.updated = Date().timeIntervalSince1970
            if let d = Self.defaults { d.set(saved.json, forKey: "config"); d.synchronize() }
            self?.clock?.config = saved
        }
        sheet = s
        return s.window
    }
}

/// The Options… sheet: the same choices as the app, in plain AppKit.
final class OptionsSheet: NSObject {
    let window: NSWindow
    private var config: NguvaConfig
    private let done: (NguvaConfig?) -> Void
    private let palette = NSPopUpButton()
    private let style = NSPopUpButton()
    private let typeface = NSPopUpButton()
    private let seconds = NSPopUpButton()
    private let guardPop = NSPopUpButton()
    private let date = NSButton(checkboxWithTitle: "Show the date window", target: nil, action: nil)
    private let dim = NSButton(checkboxWithTitle: "Dim after an hour", target: nil, action: nil)
    private let minutes = NSButton(checkboxWithTitle: "Minute numbers (5, 10, 15 …)", target: nil, action: nil)

    init(config: NguvaConfig, done: @escaping (NguvaConfig?) -> Void) {
        self.config = config
        self.done = done
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 360), styleMask: [.titled], backing: .buffered, defer: false)
        super.init()

        palette.addItems(withTitles: Palette.allCases.map(\.title))
        palette.selectItem(at: Palette.allCases.firstIndex(of: config.palette) ?? 0)
        style.addItems(withTitles: DialStyle.allCases.map(\.title))
        style.selectItem(at: DialStyle.allCases.firstIndex(of: config.style) ?? 0)
        typeface.addItems(withTitles: Typeface.allCases.map(\.title))
        typeface.selectItem(at: Typeface.allCases.firstIndex(of: config.typeface) ?? 0)
        seconds.addItems(withTitles: SecondsMode.allCases.map(\.title))
        seconds.selectItem(at: SecondsMode.allCases.firstIndex(of: config.seconds) ?? 0)
        guardPop.addItems(withTitles: BurnGuard.allCases.map(\.title))
        guardPop.selectItem(at: BurnGuard.allCases.firstIndex(of: config.burnGuard) ?? 0)
        for p in [palette, style, typeface, seconds, guardPop] { p.widthAnchor.constraint(equalToConstant: 190).isActive = true }
        date.state = config.date ? .on : .off
        dim.state = config.dim ? .on : .off
        minutes.state = config.minutes ? .on : .off

        func row(_ label: String, _ control: NSView) -> NSView {
            let l = NSTextField(labelWithString: label)
            l.alignment = .right
            l.widthAnchor.constraint(equalToConstant: 110).isActive = true
            let s = NSStackView(views: [l, control])
            s.spacing = 10
            return s
        }
        let title = NSTextField(labelWithString: "Nguva")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        let hint = NSTextField(wrappingLabelWithString: "The Nguva app has a live preview of every choice.")
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: 11)

        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelled))
        cancel.keyEquivalent = "\u{1b}"
        let ok = NSButton(title: "Done", target: self, action: #selector(saved))
        ok.keyEquivalent = "\r"
        let buttons = NSStackView(views: [NSView(), cancel, ok])

        let stack = NSStackView(views: [title,
                                        row("Colour", palette), row("Dial", style), row("Typeface", typeface),
                                        row("Seconds", seconds), row("Burn-in guard", guardPop),
                                        row("", date), row("", minutes), row("", dim), hint, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        buttons.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            buttons.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
        ])
        window.contentView = content
    }

    private func close(_ cfg: NguvaConfig?) {
        done(cfg)
        if let parent = window.sheetParent { parent.endSheet(window) } else { window.close() }
    }

    @objc private func cancelled() { close(nil) }

    @objc private func saved() {
        config.palette = Palette.allCases[max(0, palette.indexOfSelectedItem)]
        config.style = DialStyle.allCases[max(0, style.indexOfSelectedItem)]
        config.typeface = Typeface.allCases[max(0, typeface.indexOfSelectedItem)]
        config.seconds = SecondsMode.allCases[max(0, seconds.indexOfSelectedItem)]
        config.burnGuard = BurnGuard.allCases[max(0, guardPop.indexOfSelectedItem)]
        config.date = date.state == .on
        config.dim = dim.state == .on
        config.minutes = minutes.state == .on
        close(config)
    }
}
