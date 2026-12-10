# Notty

A native Swift and SwiftUI Dynamic Island for macOS — music controls, file drop shelf, Vision OCR clipboard history, Pomodoro timer, notch terminal, window snapping, and live dev telemetry inside your MacBook notch.

## Overview

**Notty** turns the space around your MacBook notch (or a floating pill on non-notch and external displays) into a fast, pitch-black productivity hub. Built natively in SwiftUI and AppKit with zero Electron or web views, it idles near 0% CPU and expands smoothly when your cursor reaches the notch.

## Features

| Module | What it does |
| :--- | :--- |
| **Dynamic Island Engine** | Auto-detects physical notch geometry (`NSScreen.safeAreaInsets` and `auxiliaryTopLeftArea`/`auxiliaryTopRightArea`), with a floating pill mode for external displays and an optional **Hide Notch** black menu bar mode. |
| **Now Playing & Visualizer** | Controls **Apple Music** and **Spotify** with album art, dominant-color audio equalizer bars, interactive track scrubbing, and volume control. |
| **File Drop Shelf** | Drag files onto the notch to stage them, drag them back out to any app, Quick Look, copy paths, and optionally auto-stage new Desktop screenshots. |
| **Smart Clipboard + Vision OCR** | Tracks copied text, links, hex color swatches, and images while ignoring password-manager concealed types. Runs on-device Apple `Vision` OCR on copied images so you can search text inside screenshots. |
| **Focus Timer & Keep Awake** | Pomodoro and custom countdown timer (`25m` / `5m` / `15m`) with a live collapsed notch timer pill, notifications, and `IOPMAssertion` **Keep Awake** presets. |
| **Notch Terminal & Scratchpad** | Run `zsh` commands (`git status`, `docker ps`, `cd`, etc.) or keep quick persistent notes directly inside the notch. |
| **System Stats & Window Snap** | Live CPU sparkline, RAM & battery telemetry, `AXUIElement` window tiling (Left, Right, Top, Bottom, Maximize, Center), `NSColorSampler` screen eyedropper, Keyboard Cleaning Lock (`⌘⎋` to unlock), and Camera Quick Mirror. |
| **Dev & AI Monitor** | Inspects active local listening TCP ports (`lsof`) with one-click `localhost:<port>` copy, plus local AI CLI tool status (`~/.claude`, `~/.codex`, `~/.cursor`, `~/.ollama`). |
| **Command Palette (`⌘⇧K`)** | Fuzzy action launcher, recent clipboard items, and inline math evaluator (`= 24 * 1.5`). |

## Quick Start

### Run the Built App

Double-click `Notty.app` in Finder, or launch it from Terminal:

```bash
open -n /Users/mac/Desktop/notty/Notty.app
```

### Build from Source

Requires macOS 14+ and Swift / Xcode Command Line Tools:

```bash
./build.sh
```

`build.sh` compiles the release binary via SwiftPM, generates `AppIcon.icns`, packages `Notty.app`, cleans extended attributes, ad-hoc signs the bundle, and registers it with LaunchServices.

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| **`⌥ Space`** | Toggle Dynamic Island open / closed |
| **`⌘ ⇧ K`** | Open Command Palette (actions, clips, math) |
| **`⌘ ⎋`** | Unlock Keyboard Cleaning Mode |

## Permissions

Notty only requests permissions when you use a feature that requires them:

- **Automation (Music / Spotify)**: Required to read Now Playing metadata and send play/pause/skip commands.
- **Accessibility**: Required only for **Window Snapping** (`AXUIElement`). Enable in *System Settings → Privacy & Security → Accessibility*.
- **Camera**: Activated only while the **Mirror** tab is open.

## Project Structure

```text
notty/
├── Package.swift
├── build.sh
├── Resources/
│   └── Info.plist
└── Sources/Notty/
    ├── App/
    │   ├── NottyApp.swift              # @main entry, MenuBarExtra, global Carbon hotkeys
    │   ├── AppState.swift              # Shared observable state & persisted preferences
    │   ├── SettingsView.swift          # Native macOS Settings window
    │   └── LocalBox.swift              # ObservableObject state wrapper for SwiftUI views
    ├── Notch/
    │   ├── NotchWindowController.swift # Fixed-canvas NSPanel, notch geometry, hover & drag hit-testing
    │   ├── NotchContainerView.swift    # Single-shape morphing Dynamic Island container
    │   ├── NotchShape.swift            # Concave-ear notch & floating pill Shape
    │   └── LiquidGlassView.swift       # macOS frosted glass card & backdrop helpers
    ├── Services/
    │   ├── MediaService.swift
    │   ├── ClipboardService.swift
    │   ├── FileShelfService.swift
    │   ├── SystemMonitorService.swift
    │   ├── FocusTimerService.swift
    │   ├── TerminalService.swift
    │   ├── WindowSnapService.swift
    │   └── DevMonitorService.swift
    └── Views/
        ├── HomeTabView.swift
        ├── ShelfTabView.swift
        ├── ClipboardTabView.swift
        ├── FocusTabView.swift
        ├── TerminalTabView.swift
        ├── UtilitiesTabView.swift
        └── CommandPaletteView.swift
```

## Credits

Inspired by [notchy.dev](https://notchy.dev/). Built natively in Swift.
