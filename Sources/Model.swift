import AppKit
import Combine

/// The app's settings. Every change is saved and, when the saver is installed, written into it.
final class Model: ObservableObject {
    static let shared = Model()

    @Published var config: NguvaConfig {
        didSet {
            guard config != oldValue else { return }
            config.updated = Date().timeIntervalSince1970
            if let d = config.json { UserDefaults.standard.set(d, forKey: "config") }
            Installer.sync(config)
        }
    }
    @Published var installed = Installer.isInstalled
    @Published var needsUpdate = Installer.needsUpdate
    @Published var message: String?

    private init() {
        config = NguvaConfig.from(UserDefaults.standard.data(forKey: "config")) ?? NguvaConfig()
    }

    func refresh() {
        installed = Installer.isInstalled
        needsUpdate = Installer.needsUpdate
    }

    func install() {
        do {
            try Installer.install(config)
            refresh()
            message = "Installed. Choose Nguva in System Settings › Screen Saver."
        } catch {
            message = error.localizedDescription
        }
    }

    func uninstall() {
        Installer.uninstall()
        refresh()
        message = "Removed. It's in the Trash if you want it back."
    }
}
