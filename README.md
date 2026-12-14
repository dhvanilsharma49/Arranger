# Monitor Arranger

A tiny, native macOS menu bar app for arranging external monitors. Drag displays into place on a mini-canvas, make any display the main one, and save your desk setups as one-click presets, with optional auto-apply when a specific set of monitors connects.

Pure Swift + SwiftUI. No third-party dependencies, no background polling, no Dock icon.

<p align="center">
  <img src="docs/panel-dark.png" width="400" alt="Monitor Arranger panel, dark mode">
  <img src="docs/panel-light.png" width="400" alt="Monitor Arranger panel, light mode">
</p>

## Features

- **Interactive mini-canvas** — every connected display is drawn as a proportional rectangle. Drag to reposition; displays snap to neighbouring edges and centres, never overlap, and always stay connected (macOS requires contiguous displays).
- **Set the main display** — double-click or right-click a display to make it primary. The menu bar and Dock move to it, and the coordinate origin (0,0) follows.
- **Quick placement** — select a display and place it left / right / above / below the main display in one click.
- **Desk presets** — save named layouts such as "Monitor Above MacBook" or "Side-by-Side" and switch with one click. The preset that matches your current layout is checked.
- **Auto-apply** — flip the ⚡ switch on a preset and it is applied automatically whenever *exactly that combination of monitors* connects. Presets are keyed by each display's hardware UUID, so they survive re-plugging and port changes.
- **Identify displays** — flashes each display's number and name on its own screen, matching the numbers on the canvas.
- **Always on your main screen** — the panel opens on the main display, even when the arrangement changes while it's open.
- **Zero background overhead** — an `LSUIElement` agent app that sleeps until macOS reports a display change (`CGDisplayRegisterReconfigurationCallback`). No timers, no polling. Idle CPU is 0% and RAM is typically well under 100 MB.

## Screenshots

**Mini-canvas with a selected display.** Select a display to see its resolution, place it left / above / below / right of the main display with one click, or make it the main display. Saved presets sit below, with a ✓ on the one matching your current layout and a ⚡ on presets that auto-apply.

<p align="center"><img src="docs/three-displays.png" width="400" alt="Three displays on the canvas"></p>

**Changing the main display.** The menu bar and Dock move to the new main display, and the panel follows it. A short confirmation appears at the bottom.

<p align="center"><img src="docs/main-display.png" width="400" alt="DELL monitor set as the main display"></p>

*Screenshots are generated from the real UI with sample monitors by `./scripts/screenshots.sh`.*

## Use cases

- **Laptop + external monitor at a desk.** Plug in and have the layout restore itself, with no trip to System Settings.
- **Hot-desking / office docks.** One preset per desk, each auto-applied when that desk's monitors appear.
- **Home vs. office.** Keep a "Home" and an "Office" layout and swap with a click.
- **Presenting.** Quickly make the projector or TV the main display, then switch back.
- **When macOS forgets your arrangement** after sleep, a firmware update or a flaky cable, re-apply it instantly.

## Install

### Download (recommended)

1. Grab the latest `MonitorArranger-x.y.z.dmg` from the [Releases](../../releases) page.
2. Open the DMG and drag **Monitor Arranger** to **Applications**.
3. Launch it. A display icon appears in the menu bar.
4. Optional: add it under **System Settings → General → Login Items** to start at login.

**First launch:** the app is ad-hoc signed, not notarized by Apple, so Gatekeeper may block it. Either right-click the app → **Open** → **Open**, or run:

```sh
xattr -dr com.apple.quarantine "/Applications/MonitorArranger.app"
```

Requires macOS 13 Ventura or later. The release is a universal binary (Apple Silicon and Intel).

### Build from source

Requires the Xcode Command Line Tools (`xcode-select --install`). No Xcode project is needed.

```sh
git clone https://github.com/dhvanilsharma49/Arranger.git
cd Arranger
./build.sh                      # builds build/MonitorArranger.app for your Mac
open build/MonitorArranger.app

UNIVERSAL=1 ./build.sh          # arm64 + x86_64
./scripts/make-dmg.sh           # builds build/MonitorArranger-<version>.dmg
./scripts/screenshots.sh        # regenerates docs/*.png with sample monitors
```

## Usage

| Action | How |
|---|---|
| Open the panel | Click the display icon in the menu bar (`Esc` or click away to close) |
| Move a display | Drag its rectangle; it snaps and applies on release |
| Select a display | Click it |
| Make it the main display | Double-click it, right-click → *Set as Main Display*, or *Make Main Display* in the selection row |
| Place next to main | Select it, then use the ← ↑ ↓ → buttons |
| Save a layout | Type a name under *Presets* and press Return or **Save** (same name overwrites) |
| Apply a preset | Click it |
| Auto-apply | Hover a preset and click ⚡ |
| Delete a preset | Hover a preset and click ✕ |
| Find which is which | **Identify Displays** |

Layout changes are applied permanently through the system display configuration, exactly as if you had made them in System Settings → Displays.

## How it works

| Piece | Implementation |
|---|---|
| Display discovery | `CGGetActiveDisplayList`, `CGDisplayBounds`, `NSScreen.localizedName` |
| Applying layouts | `CGBeginDisplayConfiguration` → `CGConfigureDisplayOrigin` → `CGCompleteDisplayConfiguration(.permanently)` |
| Main display | Shift all origins so the chosen display sits at (0,0) |
| Stable identity | `CGDisplayCreateUUIDFromDisplayID` |
| Change detection | `CGDisplayRegisterReconfigurationCallback`, debounced 0.5 s, begin-flag events ignored |
| Snapping | Candidate placements on each side of every other display; the nearest non-overlapping, touching one wins, with edge/centre alignment |
| Storage | Presets as JSON in `UserDefaults` (`io.github.dhvanilsharma49.arranger`) |
| UI | `NSStatusItem` + borderless `NSPanel` hosting SwiftUI; no `NSPopover`, so placement is fully controlled |

```
Sources/
  main.swift            app lifecycle, status item, panel placement
  DisplayManager.swift  display state, CoreGraphics calls, presets, snapping
  ContentView.swift     SwiftUI UI: canvas, rows, presets
  Identify.swift        on-screen display numbers
  Snapshot.swift        renders docs/*.png with sample monitors
Info.plist              LSUIElement, bundle metadata
build.sh                swiftc build (native or universal)
scripts/make-dmg.sh     DMG packaging
.github/workflows/      CI build and tag-triggered releases
```

## Privacy and permissions

No special permissions are required: no Accessibility, Screen Recording or network access. Everything runs locally; the only data stored is your preset list in `UserDefaults`.

## Limitations

- Mirrored displays are not shown on the canvas (macOS reports mirror followers as inactive).
- Resolution, refresh rate, rotation and HDR are not changed; this app only arranges.
- The app is not notarized (see *First launch*).

## Contributing

Issues and pull requests are welcome. The project is intentionally small: please keep it dependency-free and idle-friendly (no timers or polling). Run `./build.sh` before submitting; CI does the same on every PR.

### Cutting a release

```sh
# bump CFBundleShortVersionString in Info.plist, commit, then:
git tag v1.0.1 && git push origin v1.0.1
```

The *Release* workflow builds the universal DMG on a macOS runner and attaches it, with a SHA-256 checksum, to a GitHub Release.

## License

MIT. See [LICENSE](LICENSE).
