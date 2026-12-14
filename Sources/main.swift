import AppKit
import SwiftUI

/// Borderless panel that can take keyboard focus (for the preset name field).
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }   // Esc closes
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: FloatingPanel!
    private var host: NSHostingController<ContentView>!
    private var sizeObservation: NSKeyValueObservation?
    private var lastHide = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        let manager = DisplayManager.shared   // registers the reconfiguration callback

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "display.2", accessibilityDescription: "Monitor Arranger")
            button.target = self
            button.action = #selector(toggle)
        }

        host = NSHostingController(rootView: ContentView(manager: manager))
        host.sizingOptions = [.preferredContentSize]

        let effect = NSVisualEffectView()
        effect.material = .menu
        effect.state = .active
        effect.blendingMode = .behindWindow
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 16
        effect.layer?.masksToBounds = true
        host.view.frame = effect.bounds
        host.view.autoresizingMask = [.width, .height]
        effect.addSubview(host.view)

        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 500),
                              styleMask: [.borderless], backing: .buffered, defer: true)
        panel.contentView = effect
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        // Everything below is event-driven; nothing runs while the panel is idle.
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            self?.hide()
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        sizeObservation = host.observe(\.preferredContentSize) { [weak self] _, _ in
            DispatchQueue.main.async { self?.resizeKeepingTop() }
        }
    }

    // MARK: - Show / hide

    @objc private func toggle() {
        if panel.isVisible { hide(); return }
        // A click on the status item first resigns key (hiding us); don't instantly reopen.
        if Date().timeIntervalSince(lastHide) < 0.25 { return }
        DisplayManager.shared.refresh()
        resizeKeepingTop()
        position()
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        lastHide = Date()
    }

    @objc private func screensChanged() {
        guard panel.isVisible else { return }
        // Layout changed (e.g. a new main display): keep the panel on the main screen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.resizeKeepingTop()
            self?.position()
        }
    }

    // MARK: - Placement (always on the main display)

    private static func displayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
            .map { CGDirectDisplayID($0.uint32Value) }
    }

    private func mainScreen() -> NSScreen? {
        NSScreen.screens.first { Self.displayID($0) == CGMainDisplayID() } ?? NSScreen.screens.first
    }

    private func position() {
        guard let screen = mainScreen() else { return }
        let vf = screen.visibleFrame
        let size = panel.frame.size
        var x = vf.maxX - size.width - 10                 // default: top-right of main display
        if let bw = statusItem.button?.window, let s = bw.screen,
           Self.displayID(s) == Self.displayID(screen) {
            x = bw.frame.midX - size.width / 2            // under the icon when it's on the main display
        }
        x = min(max(x, vf.minX + 10), vf.maxX - size.width - 10)
        panel.setFrameOrigin(NSPoint(x: x, y: vf.maxY - size.height - 6))
    }

    private func resizeKeepingTop() {
        let size = host.preferredContentSize
        guard size.width > 0, size.height > 0 else { return }
        var f = panel.frame
        let top = f.maxY
        f.size = size
        f.origin.y = top - size.height
        panel.setFrame(f, display: true, animate: panel.isVisible)
    }
}

if let i = CommandLine.arguments.firstIndex(of: "--snapshot") {
    Snapshot.run(outDir: CommandLine.arguments.dropFirst(i + 1).first ?? "docs")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // no Dock icon (belt and braces with LSUIElement)
app.run()
