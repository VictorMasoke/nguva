import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?

    func applicationDidFinishLaunching(_ note: Notification) {
        Fonts.register()
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
            Art.icon(into: URL(fileURLWithPath: args[i + 1])); exit(0)
        }
        if let i = args.firstIndex(of: "--shots"), i + 1 < args.count {
            Art.shots(into: URL(fileURLWithPath: args[i + 1])); exit(0)
        }

        if args.contains("--install-saver") {
            do { try Installer.install(Model.shared.config); print("installed"); exit(0) } catch { print(error.localizedDescription); exit(1) }
        }

        buildMenu()
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 760),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.title = "Nguva"
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: MainView())
        w.setFrameAutosaveName("Main")
        if !w.setFrameUsingName("Main") { w.center() }
        w.makeKeyAndOrderFront(nil)
        window = w
        NSApp.activate(ignoringOtherApps: true)

        // Keep an installed saver on the same version as the app.
        let model = Model.shared
        if model.installed && model.needsUpdate { model.install() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    func applicationDidBecomeActive(_ note: Notification) { Model.shared.refresh() }

    @objc func fullScreen() { FullScreen.shared.show(Model.shared.config) }
    @objc func install() { Model.shared.install() }
    @objc func openSettings() { Installer.openSystemSettings() }
    @objc func about() {
        let credits = NSAttributedString(string: "Typefaces: Jost, Instrument Serif and Big Shoulders Display, under the SIL Open Font License.",
                                         attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let app = NSMenu()
        app.addItem(withTitle: "About Nguva", action: #selector(about), keyEquivalent: "").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "Install Screen Saver", action: #selector(install), keyEquivalent: "").target = self
        app.addItem(withTitle: "Open Screen Saver Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Nguva", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit Nguva", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = app

        let viewItem = NSMenuItem(); main.addItem(viewItem)
        let view = NSMenu(title: "View")
        let fs = view.addItem(withTitle: "Full-Screen Clock", action: #selector(fullScreen), keyEquivalent: "\r")
        fs.target = self
        viewItem.submenu = view

        let winItem = NSMenuItem(); main.addItem(winItem)
        let win = NSMenu(title: "Window")
        win.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winItem.submenu = win
        NSApp.mainMenu = main
        NSApp.windowsMenu = win
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
