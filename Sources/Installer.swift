import AppKit

/// Copies Nguva.saver from inside the app to ~/Library/Screen Savers and keeps its settings in step.
enum Installer {
    private static let queue = DispatchQueue(label: "nguva.installer")
    private static var pending: DispatchWorkItem?

    static var bundled: URL? { Bundle.main.url(forResource: "Nguva", withExtension: "saver") }
    static var installed: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Screen Savers/Nguva.saver")
    }
    static var isInstalled: Bool { FileManager.default.fileExists(atPath: installed.path) }

    private static func version(_ url: URL?) -> String? {
        guard let url, let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist")) else { return nil }
        return "\(info["CFBundleShortVersionString"] ?? "")-\(info["CFBundleVersion"] ?? "")"
    }
    static var needsUpdate: Bool {
        guard isInstalled, let mine = version(bundled) else { return false }
        return version(installed) != mine
    }

    enum Failure: LocalizedError {
        case missing, copy(String)
        var errorDescription: String? {
            switch self {
            case .missing: "The screen saver isn't inside this copy of Nguva. Download it again."
            case .copy(let s): "Couldn't install the screen saver: \(s)"
            }
        }
    }

    static func install(_ config: NguvaConfig) throws {
        guard let src = bundled else { throw Failure.missing }
        let fm = FileManager.default
        try? fm.createDirectory(at: installed.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            if fm.fileExists(atPath: installed.path) { try fm.removeItem(at: installed) }
            try fm.copyItem(at: src, to: installed)
        } catch { throw Failure.copy(error.localizedDescription) }
        // Downloaded copies carry a quarantine flag the screen saver host would refuse.
        run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", installed.path])
        write(config)
    }

    static func uninstall() {
        try? FileManager.default.trashItem(at: installed, resultingItemURL: nil)
        reloadEngine()
    }

    /// Writes new settings into the installed saver, a moment after the last change.
    static func sync(_ config: NguvaConfig) {
        guard isInstalled else { return }
        pending?.cancel()
        let item = DispatchWorkItem { write(config) }
        pending = item
        queue.asyncAfter(deadline: .now() + 0.5, execute: item)
    }

    private static func write(_ config: NguvaConfig) {
        let url = installed.appendingPathComponent("Contents/Resources/config.json")
        guard let data = config.json else { return }
        try? data.write(to: url)
        // Editing the bundle breaks its seal; sign it again so the system still loads it.
        run("/usr/bin/codesign", ["--force", "--sign", "-", installed.path])
        reloadEngine()
    }

    /// The screen saver host caches savers it has loaded; quitting it makes the next start read the new copy.
    private static func reloadEngine() {
        run("/usr/bin/killall", ["-q", "legacyScreenSaver"])
    }

    @discardableResult
    private static func run(_ tool: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run(); p.waitUntilExit(); return p.terminationStatus } catch { return -1 }
    }

    static func openSystemSettings() {
        for s in ["x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension",
                  "x-apple.systempreferences:com.apple.preference.desktopscreeneffect"] {
            if let u = URL(string: s), NSWorkspace.shared.open(u) { return }
        }
    }

    /// Starts whichever screen saver is selected in System Settings, right now.
    static func startScreenSaver() {
        let engine = URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app")
        NSWorkspace.shared.openApplication(at: engine, configuration: NSWorkspace.OpenConfiguration())
    }
}
