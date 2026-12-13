import SwiftUI

// A quiet, native-menu look: frosted material, plain rows, hairline dividers,
// small grey section labels and monochrome icons. Accent colour is used sparingly.

struct ContentView: View {
    @ObservedObject var manager: DisplayManager
    @State private var newPresetName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 10)
            CanvasView(manager: manager).padding(.horizontal, 14)
            selectionSection
            divider
            presetsSection
            divider
            VStack(spacing: 0) {
                MenuRow(icon: "number.square", title: "Identify Displays") {
                    Identify.show(displays: manager.displays)
                }
                MenuRow(icon: nil, title: "Quit Monitor Arranger", trailing: "⌘Q") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .padding(.horizontal, 6).padding(.bottom, 6)
        }
        .frame(width: 352)
        .overlay(alignment: .bottom) { toastView }
        .animation(.easeOut(duration: 0.2), value: manager.toast)
    }

    private var divider: some View {
        Divider().opacity(0.6).padding(.horizontal, 14).padding(.vertical, 6)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 8)
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Text("Displays").font(.system(size: 15, weight: .semibold))
            Spacer()
            Text(manager.displays.count == 1 ? "1 connected" : "\(manager.displays.count) connected")
                .font(.system(size: 13)).foregroundStyle(.secondary)
        }
    }

    // MARK: Selection

    private var selectionSection: some View {
        let sel = manager.displays.first { $0.id == manager.selectedID }
        return VStack(alignment: .leading, spacing: 2) {
            if let sel {
                HStack {
                    Text(sel.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Spacer()
                    Text(sel.id == manager.mainID ? "Main · \(res(sel))" : res(sel))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 4)

                HStack(spacing: 8) {
                    Text("Place").font(.system(size: 12)).foregroundStyle(.secondary)
                    IconButton(symbol: "arrow.left", help: "Left of main") { manager.place(sel.id, .left) }
                    IconButton(symbol: "arrow.up", help: "Above main") { manager.place(sel.id, .above) }
                    IconButton(symbol: "arrow.down", help: "Below main") { manager.place(sel.id, .below) }
                    IconButton(symbol: "arrow.right", help: "Right of main") { manager.place(sel.id, .right) }
                    Spacer()
                }
                .disabled(manager.displays.count < 2)
                .padding(.horizontal, 8).padding(.bottom, 2)

                if sel.id != manager.mainID {
                    MenuRow(icon: "star", title: "Make Main Display") { manager.setMain(sel.id) }
                        .padding(.horizontal, -2)
                }
            } else {
                Text("Select a display to place it or make it main. Drag to rearrange.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).padding(.top, 8)
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.15), value: manager.selectedID)
    }

    private func res(_ d: DisplayInfo) -> String { "\(Int(d.size.width))×\(Int(d.size.height))" }

    // MARK: Presets

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            sectionLabel("Presets").padding(.bottom, 2)
            if manager.presets.isEmpty {
                Text("Arrange your displays, then save the layout below.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).padding(.vertical, 4)
            } else {
                ForEach(manager.presets) { PresetRow(preset: $0, manager: manager) }
            }
            HStack(spacing: 8) {
                TextField("Save current layout as…", text: $newPresetName)
                    .textFieldStyle(.plain).font(.system(size: 13))
                    .onSubmit(save)
                Button("Save", action: save)
                    .buttonStyle(.plain).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(canSave ? Color.accentColor : Color.secondary.opacity(0.5))
                    .disabled(!canSave)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))
            .padding(.top, 4)
        }
        .padding(.horizontal, 6)
    }

    private var canSave: Bool { !newPresetName.trimmingCharacters(in: .whitespaces).isEmpty }

    private func save() {
        guard canSave else { return }
        manager.savePreset(named: newPresetName)
        newPresetName = ""
    }

    @ViewBuilder private var toastView: some View {
        if let t = manager.toast {
            HStack(spacing: 6) {
                Image(systemName: t.isError ? "exclamationmark.triangle.fill" : "checkmark")
                    .foregroundStyle(t.isError ? Color.orange : Color.secondary)
                Text(t.text)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
            .padding(.bottom, 44)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}

// MARK: - Reusable pieces

/// Plain menu-style row with a rounded hover highlight.
struct MenuRow: View {
    let icon: String?
    let title: String
    var trailing: String? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 12)).foregroundStyle(.secondary)
                        .frame(width: 16)
                }
                Text(title).font(.system(size: 13))
                Spacer()
                if let trailing { Text(trailing).font(.system(size: 13)).foregroundStyle(.tertiary) }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hovering ? 0.09 : 0)))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Small grey circle with a glyph, like the Energy Mode icon in the Battery menu.
struct IconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.primary.opacity(hovering ? 0.16 : 0.09)))
                .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

struct PresetRow: View {
    let preset: Preset
    @ObservedObject var manager: DisplayManager
    @State private var hovering = false

    var body: some View {
        let active = manager.isActive(preset)
        HStack(spacing: 8) {
            Button { manager.applyPreset(preset) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                        .frame(width: 16).opacity(active ? 1 : 0)
                    Text(preset.name).font(.system(size: 13)).lineLimit(1)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { manager.setAutoApply(!preset.autoApply, for: preset) } label: {
                Image(systemName: preset.autoApply ? "bolt.fill" : "bolt")
                    .font(.system(size: 11))
                    .foregroundStyle(preset.autoApply ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .opacity(preset.autoApply || hovering ? 1 : 0)
            .help(preset.autoApply ? "Auto-apply on: used when exactly these displays connect"
                                   : "Apply automatically when exactly these displays connect")

            Button { manager.deletePreset(preset) } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .help("Delete preset")
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hovering ? 0.09 : 0)))
        .onHover { hovering = $0 }
    }
}

// MARK: - Canvas

struct CanvasView: View {
    @ObservedObject var manager: DisplayManager
    @State private var dragStart: [CGDirectDisplayID: CGPoint] = [:]

    private let canvasSize = CGSize(width: 324, height: 168)

    /// Scale/offset come from the *committed* layout so the viewport stays still while dragging.
    private var viewport: (scale: CGFloat, center: CGPoint) {
        let rects = manager.displays.compactMap { d -> CGRect? in
            manager.committed[d.id].map { CGRect(origin: $0, size: d.size) }
        }
        guard var union = rects.first else { return (0.1, .zero) }
        for r in rects.dropFirst() { union = union.union(r) }
        let maxDim = manager.displays.map { max($0.size.width, $0.size.height) }.max() ?? 1000
        let margin = maxDim * 0.35
        let scale = min(canvasSize.width / (union.width + 2 * margin),
                        canvasSize.height / (union.height + 2 * margin), 0.2)
        return (scale, CGPoint(x: union.midX, y: union.midY))
    }

    var body: some View {
        let vp = viewport
        let spring: Animation? = manager.isDragging ? nil : .spring(response: 0.38, dampingFraction: 0.82)
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05))
            ForEach(Array(manager.displays.enumerated()), id: \.element.id) { index, d in
                let origin = manager.draft[d.id] ?? manager.committed[d.id] ?? .zero
                let w = d.size.width * vp.scale, h = d.size.height * vp.scale
                let cx = (origin.x + d.size.width / 2 - vp.center.x) * vp.scale + canvasSize.width / 2
                let cy = (origin.y + d.size.height / 2 - vp.center.y) * vp.scale + canvasSize.height / 2
                DisplayTile(info: d, number: index + 1,
                            isMain: d.id == manager.mainID,
                            isSelected: d.id == manager.selectedID,
                            isDragging: dragStart[d.id] != nil)
                    .frame(width: w, height: h)
                    .position(x: cx, y: cy)
                    .zIndex(dragStart[d.id] != nil ? 2 : (d.id == manager.selectedID ? 1 : 0))
                    .animation(spring, value: origin)
                    .animation(spring, value: vp.scale)
                    .onTapGesture(count: 2) { manager.setMain(d.id) }
                    .onTapGesture { manager.selectedID = d.id }
                    .gesture(drag(for: d, scale: vp.scale))
                    .contextMenu {
                        Button("Set as Main Display") { manager.setMain(d.id) }
                            .disabled(d.id == manager.mainID)
                        Divider()
                        Button("Place Left of Main") { manager.place(d.id, .left) }
                        Button("Place Right of Main") { manager.place(d.id, .right) }
                        Button("Place Above Main") { manager.place(d.id, .above) }
                        Button("Place Below Main") { manager.place(d.id, .below) }
                    }
            }
        }
        .coordinateSpace(name: "canvas")
        .frame(width: canvasSize.width, height: canvasSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .onTapGesture { manager.selectedID = nil }
    }

    private func drag(for d: DisplayInfo, scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("canvas"))
            .onChanged { value in
                if dragStart[d.id] == nil {
                    dragStart[d.id] = manager.draft[d.id] ?? .zero
                    manager.isDragging = true
                    manager.selectedID = d.id
                }
                guard let start = dragStart[d.id], scale > 0 else { return }
                let desired = CGPoint(x: start.x + value.translation.width / scale,
                                      y: start.y + value.translation.height / scale)
                let others = manager.displays.compactMap { o -> CGRect? in
                    guard o.id != d.id, let p = manager.draft[o.id] else { return nil }
                    return CGRect(origin: p, size: o.size)
                }
                manager.draft[d.id] = Snapper.snap(desired: desired, size: d.size,
                                                   others: others, threshold: 14 / scale)
            }
            .onEnded { _ in
                dragStart[d.id] = nil
                manager.commitDraft()
            }
    }
}

struct DisplayTile: View {
    let info: DisplayInfo
    let number: Int
    let isMain: Bool
    let isSelected: Bool
    let isDragging: Bool
    @State private var hovering = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.primary.opacity(isMain ? 0.20 : 0.11))
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(hovering ? 0.35 : 0.2),
                                  lineWidth: isSelected ? 2 : 1)
                if isMain {   // menu-bar strip, as System Settings draws the main display
                    VStack { Rectangle().fill(Color.primary.opacity(0.45)).frame(height: max(3, geo.size.height * 0.06)); Spacer() }
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                VStack(spacing: 1) {
                    Text("\(number)").font(.system(size: min(18, geo.size.height * 0.3), weight: .medium, design: .rounded))
                    if geo.size.width > 70 {
                        Text(info.name).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .padding(.horizontal, 4)
            }
            .shadow(color: .black.opacity(isDragging ? 0.25 : 0), radius: 6, y: 3)
            .scaleEffect(isDragging ? 1.02 : 1)
        }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.easeOut(duration: 0.12), value: isDragging)
    }
}
