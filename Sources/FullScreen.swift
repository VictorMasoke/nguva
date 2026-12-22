import AppKit

/// The clock on every display, as a desk clock or a preview of the saver. Esc, a key or a click ends it.
final class FullScreen {
    static let shared = FullScreen()
    private var windows: [NSWindow] = []
    private var monitor: Any?
    var isShowing: Bool { !windows.isEmpty }

    func show(_ config: NguvaConfig) {
        guard windows.isEmpty else { return }
        for screen in NSScreen.screens {
            let w = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false, screen: screen)
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.backgroundColor = config.palette.colors.surface
            w.isReleasedWhenClosed = false
            let clock = ClockView(frame: CGRect(origin: .zero, size: screen.frame.size), config: config)
            clock.allowsDim = true
            w.contentView = clock
            w.setFrame(screen.frame, display: true)
            w.alphaValue = 0
            w.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.5; w.animator().alphaValue = 1 }
            windows.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeKey()
        NSCursor.setHiddenUntilMouseMoves(true)
        // Skip the click that opened it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
            guard !windows.isEmpty, monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] _ in
                self?.hide()
                return nil
            }
        }
    }

    func hide() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        let ws = windows
        windows = []
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; ws.forEach { $0.animator().alphaValue = 0 } }) {
            ws.forEach { $0.orderOut(nil) }
        }
    }
}
