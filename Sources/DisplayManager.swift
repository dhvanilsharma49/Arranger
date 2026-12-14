import AppKit
import CoreGraphics
import Combine

struct DisplayInfo: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let uuid: String
    let name: String
    let size: CGSize          // in points
    let isBuiltin: Bool
}

struct PresetEntry: Codable, Equatable {
    var uuid: String
    var x: Int
    var y: Int
}

struct Preset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var entries: [PresetEntry]
    var autoApply: Bool = false
    var uuidSet: Set<String> { Set(entries.map(\.uuid)) }
}

/// Owns all display state. Updates are event-driven via
/// CGDisplayRegisterReconfigurationCallback: nothing runs unless the
/// display configuration actually changes or the user interacts.
final class DisplayManager: ObservableObject {
    static let shared = DisplayManager()

    @Published private(set) var displays: [DisplayInfo] = []
    /// Real, system-reported origins (global CG coordinates, y down, primary at 0,0).
    @Published private(set) var committed: [CGDirectDisplayID: CGPoint] = [:]
    /// Origins being edited by the canvas while dragging.
    @Published var draft: [CGDirectDisplayID: CGPoint] = [:]
    @Published private(set) var mainID: CGDirectDisplayID = CGMainDisplayID()
    @Published private(set) var presets: [Preset] = []
    @Published var toast: Toast?
    @Published var selectedID: CGDirectDisplayID?
    @Published var isDragging = false

    struct Toast: Equatable { let text: String; let isError: Bool }
    enum Side { case left, right, above, below }
    private var lastUUIDSet: Set<String> = []
    private var pendingRefresh: DispatchWorkItem?
    private let presetsKey = "presets.v1"

    /// Inert instance used only by `--snapshot` to render documentation screenshots:
    /// no display callback, no stored presets, no system calls.
    static func preview(displays: [DisplayInfo], origins: [CGDirectDisplayID: CGPoint], mainID: CGDirectDisplayID,
                        presets: [Preset], selected: CGDirectDisplayID?, toast: Toast?) -> DisplayManager {
        DisplayManager(displays: displays, origins: origins, mainID: mainID,
                       presets: presets, selected: selected, toast: toast)
    }

    private init(displays: [DisplayInfo], origins: [CGDirectDisplayID: CGPoint], mainID: CGDirectDisplayID,
                 presets: [Preset], selected: CGDirectDisplayID?, toast: Toast?) {
        self.displays = displays
        self.committed = origins
        self.draft = origins
        self.mainID = mainID
        self.presets = presets
        self.selectedID = selected
        self.toast = toast
    }

    private init() {
        loadPresets()
        refresh()
        CGDisplayRegisterReconfigurationCallback({ _, flags, info in
            // Each change fires twice (begin + completion); only act on completion.
            if flags.contains(.beginConfigurationFlag) { return }
            guard let info else { return }
            let manager = Unmanaged<DisplayManager>.fromOpaque(info).takeUnretainedValue()
            DispatchQueue.main.async { manager.scheduleRefresh() }
        }, Unmanaged.passUnretained(self).toOpaque())
        // Handle a launch with an already-matching preset.
        scheduleRefresh()
    }

    // MARK: - Refresh (debounced, event-driven)

    private func scheduleRefresh() {
        pendingRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.handleChange() }
        pendingRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func handleChange() {
        refresh()
        let set = Set(displays.map(\.uuid))
        if set != lastUUIDSet {
            lastUUIDSet = set
            autoApplyMatchingPreset()
        }
    }

    func refresh() {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &count)

        let screenNames: [CGDirectDisplayID: String] = Dictionary(
            NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, String)? in
                guard let n = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
                else { return nil }
                return (CGDirectDisplayID(n.uint32Value), screen.localizedName)
            }, uniquingKeysWith: { a, _ in a })

        var infos: [DisplayInfo] = []
        var origins: [CGDirectDisplayID: CGPoint] = [:]
        for id in ids.prefix(Int(count)) {
            let b = CGDisplayBounds(id)
            let builtin = CGDisplayIsBuiltin(id) != 0
            infos.append(DisplayInfo(
                id: id,
                uuid: Self.uuidString(for: id),
                name: screenNames[id] ?? (builtin ? "Built-in Display" : "Display \(id)"),
                size: b.size,
                isBuiltin: builtin))
            origins[id] = b.origin
        }
        infos.sort {
            let a = origins[$0.id] ?? .zero, b = origins[$1.id] ?? .zero
            let am = $0.id == CGMainDisplayID(), bm = $1.id == CGMainDisplayID()
            if am != bm { return am }
            return (a.x, a.y) < (b.x, b.y)
        }
        displays = infos
        committed = origins
        if let sel = selectedID, origins[sel] == nil { selectedID = nil }
        mainID = CGMainDisplayID()
        if !isDragging { draft = origins }
    }

    static func uuidString(for id: CGDirectDisplayID) -> String {
        guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let s = CFUUIDCreateString(nil, u) as String? else { return "unknown-\(id)" }
        return s
    }

    // MARK: - Applying layouts

    /// Applies origins. `primary` is moved to (0,0) and everything else shifts with it.
    func apply(_ layout: [CGDirectDisplayID: CGPoint], primary: CGDirectDisplayID) {
        let shift = layout[primary] ?? .zero
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let cfg else {
            report("Could not begin display configuration"); return
        }
        for (id, p) in layout {
            let err = CGConfigureDisplayOrigin(cfg, id,
                                               Int32((p.x - shift.x).rounded()),
                                               Int32((p.y - shift.y).rounded()))
            if err != .success {
                CGCancelDisplayConfiguration(cfg)
                report("Could not position display (error \(err.rawValue))")
                refresh(); return
            }
        }
        let result = CGCompleteDisplayConfiguration(cfg, .permanently)
        if result != .success { report("Could not apply layout (error \(result.rawValue))") }
        // The reconfiguration callback will refresh again; do it now for snappy UI.
        refresh()
    }

    func commitDraft() {
        isDragging = false
        apply(draft, primary: mainID)
    }

    func setMain(_ id: CGDirectDisplayID) {
        guard id != mainID else { return }
        apply(committed, primary: id)
        report("\(name(of: id)) is now the main display", error: false)
    }

    /// Quick placement of a display next to the main display (or next to another one if it IS main).
    func place(_ id: CGDirectDisplayID, _ side: Side) {
        guard let d = displays.first(where: { $0.id == id }) else { return }
        let refID = id == mainID ? displays.first(where: { $0.id != id })?.id : mainID
        guard let refID, let refInfo = displays.first(where: { $0.id == refID }),
              let ro = committed[refID] else { return }
        let r = CGRect(origin: ro, size: refInfo.size)
        let w = d.size.width, h = d.size.height
        let desired: CGPoint
        switch side {
        case .right: desired = CGPoint(x: r.maxX, y: r.minY)
        case .left:  desired = CGPoint(x: r.minX - w, y: r.minY)
        case .above: desired = CGPoint(x: r.midX - w / 2, y: r.minY - h)
        case .below: desired = CGPoint(x: r.midX - w / 2, y: r.maxY)
        }
        let others = displays.compactMap { o -> CGRect? in
            guard o.id != id, let p = committed[o.id] else { return nil }
            return CGRect(origin: p, size: o.size)
        }
        var layout = committed
        layout[id] = Snapper.snap(desired: desired, size: d.size, others: others, threshold: 0)
        apply(layout, primary: mainID)
    }

    /// True when the live layout equals this preset.
    func isActive(_ preset: Preset) -> Bool {
        guard preset.uuidSet == Set(displays.map(\.uuid)) else { return false }
        let byUUID = Dictionary(displays.map { ($0.uuid, $0.id) }, uniquingKeysWith: { a, _ in a })
        return preset.entries.allSatisfy { e in
            guard let id = byUUID[e.uuid], let o = committed[id] else { return false }
            return Int(o.x.rounded()) == e.x && Int(o.y.rounded()) == e.y
        }
    }

    private func report(_ s: String, error: Bool = true) {
        let t = Toast(text: s, isError: error)
        toast = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.toast == t { self?.toast = nil }
        }
    }

    func name(of id: CGDirectDisplayID) -> String { displays.first { $0.id == id }?.name ?? "Display" }

    // MARK: - Presets

    func savePreset(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let entries = displays.map { d -> PresetEntry in
            let o = committed[d.id] ?? .zero
            return PresetEntry(uuid: d.uuid, x: Int(o.x.rounded()), y: Int(o.y.rounded()))
        }
        if let i = presets.firstIndex(where: { $0.name == trimmed }) {
            presets[i].entries = entries            // overwrite same-named preset
        } else {
            presets.append(Preset(name: trimmed, entries: entries))
        }
        persistPresets()
    }

    func applyPreset(_ preset: Preset) {
        let idByUUID = Dictionary(displays.map { ($0.uuid, $0.id) }, uniquingKeysWith: { a, _ in a })
        var layout: [CGDirectDisplayID: CGPoint] = [:]
        var primary = mainID
        for e in preset.entries {
            guard let id = idByUUID[e.uuid] else { continue }
            layout[id] = CGPoint(x: e.x, y: e.y)
            if e.x == 0 && e.y == 0 { primary = id }
        }
        guard !layout.isEmpty else { report("None of this preset's displays are connected"); return }
        apply(layout, primary: primary)
        report("Applied “\(preset.name)”", error: false)
    }

    func deletePreset(_ preset: Preset) {
        presets.removeAll { $0.id == preset.id }
        persistPresets()
    }

    func setAutoApply(_ on: Bool, for preset: Preset) {
        guard let i = presets.firstIndex(of: preset) else { return }
        presets[i].autoApply = on
        persistPresets()
    }

    private func autoApplyMatchingPreset() {
        let connected = Set(displays.map(\.uuid))
        guard let match = presets.first(where: { $0.autoApply && $0.uuidSet == connected }) else { return }
        applyPreset(match)
    }

    private func loadPresets() {
        // One-time migration from the pre-1.0.1 bundle ID (com.example.MonitorArranger).
        if UserDefaults.standard.data(forKey: presetsKey) == nil,
           let old = UserDefaults.standard.persistentDomain(forName: "com.example.MonitorArranger"),
           let data = old[presetsKey] as? Data {
            UserDefaults.standard.set(data, forKey: presetsKey)
        }
        guard let data = UserDefaults.standard.data(forKey: presetsKey),
              let decoded = try? JSONDecoder().decode([Preset].self, from: data) else { return }
        presets = decoded
    }

    private func persistPresets() {
        if let data = try? JSONEncoder().encode(presets) {
            UserDefaults.standard.set(data, forKey: presetsKey)
        }
    }
}

// MARK: - Snapping

enum Snapper {
    /// Returns a position for a rect of `size` near `desired` that never overlaps
    /// `others` and always touches one of them (macOS requires contiguous displays).
    /// Edges/centres also snap to neighbours within `threshold` points.
    static func snap(desired: CGPoint, size: CGSize, others: [CGRect], threshold: CGFloat) -> CGPoint {
        guard !others.isEmpty else { return desired }
        var best: (p: CGPoint, d: CGFloat)?

        func consider(_ p: CGPoint) {
            let r = CGRect(origin: p, size: size).insetBy(dx: 1, dy: 1)
            if others.contains(where: { $0.intersects(r) }) { return }
            let d = hypot(p.x - desired.x, p.y - desired.y)
            if best == nil || d < best!.d { best = (p, d) }
        }
        func align(_ v: CGFloat, to targets: [CGFloat]) -> CGFloat {
            for t in targets where abs(v - t) < threshold { return t }
            return v
        }
        func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { min(max(v, lo), hi) }

        for o in others {
            let ovX = min(80, size.width / 2, o.width / 2)
            let ovY = min(80, size.height / 2, o.height / 2)

            func vertical(x: CGFloat) {
                var y = clamp(desired.y, o.minY - size.height + ovY, o.maxY - ovY)
                y = align(y, to: [o.minY, o.maxY - size.height, o.midY - size.height / 2])
                consider(CGPoint(x: x, y: y.rounded()))
            }
            func horizontal(y: CGFloat) {
                var x = clamp(desired.x, o.minX - size.width + ovX, o.maxX - ovX)
                x = align(x, to: [o.minX, o.maxX - size.width, o.midX - size.width / 2])
                consider(CGPoint(x: x.rounded(), y: y))
            }
            vertical(x: o.maxX)                    // right of o
            vertical(x: o.minX - size.width)       // left of o
            horizontal(y: o.maxY)                  // below o
            horizontal(y: o.minY - size.height)    // above o
        }
        return best?.p ?? desired
    }
}
