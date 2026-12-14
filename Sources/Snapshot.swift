import AppKit
import SwiftUI

/// `MonitorArranger --snapshot <dir>` renders the UI with sample monitors to PNG files for the README.
/// It never touches your real displays or saved presets.
enum Snapshot {
    private static func d(_ id: UInt32, _ name: String, _ w: CGFloat, _ h: CGFloat, builtin: Bool = false) -> DisplayInfo {
        DisplayInfo(id: id, uuid: "SAMPLE-\(id)", name: name, size: CGSize(width: w, height: h), isBuiltin: builtin)
    }

    static func run(outDir: String) {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        let mac = d(1, "Built-in Retina Display", 1512, 982, builtin: true)
        let dell = d(2, "DELL U2723QE", 2560, 1440)
        let lg = d(3, "LG UltraFine 5K", 2560, 1440)

        // MacBook at (0,0) with one monitor centred above it.
        let aboveOrigins: [UInt32: CGPoint] = [1: .zero, 2: CGPoint(x: -524, y: -1440)]
        let above = Preset(name: "Monitor Above MacBook",
                           entries: [PresetEntry(uuid: mac.uuid, x: 0, y: 0), PresetEntry(uuid: dell.uuid, x: -524, y: -1440)])
        let side = Preset(name: "Side-by-Side",
                          entries: [PresetEntry(uuid: mac.uuid, x: 0, y: 0), PresetEntry(uuid: dell.uuid, x: 1512, y: -229)],
                          autoApply: true)

        func scene(_ name: String, dark: Bool = true, displays: [DisplayInfo], origins: [UInt32: CGPoint],
                   main: UInt32 = 1, presets: [Preset], selected: UInt32? = nil, toast: DisplayManager.Toast? = nil) {
            let m = DisplayManager.preview(displays: displays, origins: origins, mainID: main,
                                           presets: presets, selected: selected, toast: toast)
            render(ContentView(manager: m), dark: dark, to: "\(outDir)/\(name).png")
        }

        scene("panel-dark", displays: [mac, dell], origins: aboveOrigins, presets: [above, side], selected: 2)
        scene("panel-light", dark: false, displays: [mac, dell], origins: aboveOrigins, presets: [above, side], selected: 2)
        scene("three-displays", displays: [mac, dell, lg],
              origins: [1: .zero, 2: CGPoint(x: -2560, y: -1440), 3: CGPoint(x: 0, y: -1440)],
              presets: [above, side], selected: 3)
        scene("main-display", displays: [mac, dell], origins: [2: .zero, 1: CGPoint(x: 524, y: 1440)], main: 2,
              presets: [above, side], selected: 2,
              toast: .init(text: "DELL U2723QE is now the main display", isError: false))
    }

    private struct Frame<C: View>: View {
        let content: C
        let dark: Bool
        var body: some View {
            content
                .background(RoundedRectangle(cornerRadius: 16).fill(dark ? Color(white: 0.16) : Color(white: 0.97)))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.14)))
                .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
                .padding(36)
                .background(LinearGradient(
                    colors: dark ? [Color(red: 0.12, green: 0.14, blue: 0.24), Color(red: 0.25, green: 0.14, blue: 0.30)]
                                 : [Color(red: 0.70, green: 0.80, blue: 0.95), Color(red: 0.86, green: 0.78, blue: 0.95)],
                    startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
                .environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.controlActiveState, .key)
                .ignoresSafeArea()
        }
    }

    private static func render<V: View>(_ view: V, dark: Bool, to path: String) {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: Frame(content: view, dark: dark))
        host.appearance = appearance
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)

        let window = NSWindow(contentRect: NSRect(x: -30000, y: -30000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))

        let scale = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
            print("wrote \(path) (\(Int(size.width))×\(Int(size.height)) pt)")
        }
        window.orderOut(nil)
    }
}
