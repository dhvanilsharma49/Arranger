import AppKit
import SwiftUI

/// Briefly shows each display's number and name on that display.
enum Identify {
    private static var windows: [NSWindow] = []

    static func show(displays: [DisplayInfo]) {
        dismiss()
        for screen in NSScreen.screens {
            guard let n = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let idx = displays.firstIndex(where: { $0.id == CGDirectDisplayID(n.uint32Value) })
            else { continue }
            let size = CGSize(width: 260, height: 190)
            let frame = NSRect(x: screen.frame.midX - size.width / 2,
                               y: screen.frame.midY - size.height / 2,
                               width: size.width, height: size.height)
            let w = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.level = .screenSaver
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = true
            w.collectionBehavior = [.canJoinAllSpaces, .stationary]
            w.contentView = NSHostingView(rootView: Badge(number: idx + 1, name: displays[idx].name))
            w.orderFrontRegardless()
            windows.append(w)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { dismiss() }
    }

    private static func dismiss() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }

    private struct Badge: View {
        let number: Int
        let name: String
        var body: some View {
            VStack(spacing: 4) {
                Text("\(number)").font(.system(size: 84, weight: .bold, design: .rounded))
                Text(name).font(.system(size: 15, weight: .medium))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 24).fill(.black.opacity(0.75)))
        }
    }
}
