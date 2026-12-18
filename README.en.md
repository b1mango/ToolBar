# ToolBar

<p align="center">
  <img src="Resources/AppIcon.png" alt="ToolBar" width="112" height="112" />
</p>

<p align="center">A native macOS menu bar toolkit for UU Remote, network diagnostics, and system monitoring</p>

<p align="center">
  <a href="https://github.com/b1mango/ToolBar/releases/tag/v0.0.1"><img src="https://img.shields.io/badge/release-0.0.1-2ea043" alt="release 0.0.1" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-1f6feb" alt="macOS 14+" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-f5c542" alt="MIT" /></a>
</p>

<p align="center"><a href="README.md">中文</a> · English</p>

## Features

- Monitor CPU, memory, network traffic, and disk activity from the menu bar. Click a metric to see the busiest processes.
- Detect UU Remote sessions and automatically limit downloads in other apps while exempting UU connections.
- Check latency, jitter, unanswered probes, DNS resolution, and public IP addresses.
- Compare upload and download speeds over direct, proxy, and LAN connections.
- Inspect the actual Clash exit node, proxy chain, and matched rule by app or domain.
- Look up TCP listeners, bound UDP ports, and process paths by port or PID.
- Keep your Mac awake for a set time or indefinitely, with an option to keep the display on.
- Preview menu bar icon spacing, apply changes, and restore the system default.
- Generate T3 Overnight Autopilot instructions, track tasks, read morning reports, and stop dispatching new tasks.

## Interface

![Remote Priority exempts UU connections and limits aggregate downloads in other apps](docs/screenshots/remote.webp)

| Proxy lookup | Menu bar spacing |
| :---: | :---: |
| ![Proxy routes and matching rules by app](docs/screenshots/proxy.webp) | ![Default and current icon spacing](docs/screenshots/spacing.webp) |

Screenshots use sample network data.

## Install

[Download for macOS](https://github.com/b1mango/ToolBar/releases/download/v0.0.1/ToolBar-0.0.1-mac-arm64.dmg) · [Changelog in Chinese](CHANGELOG.md)

Requires an Apple silicon Mac running macOS 14 or later. Open the DMG, drag **ToolBar** to **Applications**, and launch it from there.

The app is ad hoc signed and has not been notarized by Apple. If macOS blocks the first launch, verify the download source before reviewing the options in **System Settings → Privacy & Security**.

Click **T** in the menu bar to see live metrics. Right-click to open the main window and press `⌘K` to find a tool. To enable bandwidth control, open **远控优先** (Remote Priority) and click **授权限速** to authorize the service as an administrator. During a UU session, other apps share a **2 MB/s** download limit by default.

## Development

ToolBar uses SwiftUI, AppKit, and Swift Package Manager. Building requires Xcode Command Line Tools and Swift 5.10 or later.

```sh
git clone https://github.com/b1mango/ToolBar.git
cd ToolBar
swift run ToolBarChecks
./Scripts/build.sh
open dist/ToolBar.app
```

Build output goes to `dist/`. See the [guide in Chinese](docs/Guide.md) for optional integrations, service management, and the project structure.

## License

[MIT](LICENSE)
