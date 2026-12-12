<p align="center">
  <img src="assets/hero.svg" alt="OverflowBar: your macOS menu bar, plus a fluid second row beneath it" width="100%" />
</p>

<div align="center">
  <img src="assets/overflowbar-icon.png" alt="OverflowBar app icon" width="88" height="88" />
  <h1>OverflowBar</h1>
  <p><strong>A native macOS menu bar manager.</strong></p>
  <p>Give your menu bar a second row. Move the status icons you choose into a fluid second row, then open their real menus and popovers from one place — a clearer menu bar, without replacing your controls.</p>
  <p>
    <a href="https://overflowbar.top/">Official website</a> ·
    <a href="https://overflowbar.top/guides/mac-menu-bar-managers/">Menu bar manager comparison</a> ·
    <a href="https://github.com/EvanProgramming/OverflowBar/releases/latest">Download for macOS</a> ·
    <a href="#quick-start">Quick start</a> ·
    <a href="#documentation">Documentation</a>
  </p>
</div>

<p align="center">
  <a href="https://github.com/EvanProgramming/OverflowBar/releases/latest"><img src="https://img.shields.io/github/v/release/EvanProgramming/OverflowBar?display_name=tag&amp;color=111111" alt="Latest stable release" /></a>
  <a href="docs/INSTALLATION.md"><img src="https://img.shields.io/badge/macOS-15%20%26%2026-111111?logo=apple" alt="macOS 15 and 26 deployment targets" /></a>
  <a href="docs/INSTALLATION.md"><img src="https://img.shields.io/badge/Apple%20silicon%20%26%20Intel-universal-111111?logo=apple" alt="Universal Apple silicon and Intel build" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/EvanProgramming/OverflowBar?color=111111" alt="GPL 3.0 license" /></a>
</p>

<p align="center">
  <a href="docs/assets/layout-preview.png"><img src="docs/assets/layout-preview.png" alt="The native Menu Bar Layout editor with a sample two-row configuration" width="620" /></a>
</p>

## What is OverflowBar?

OverflowBar is a **native macOS menu bar manager** built with SwiftUI, AppKit, and Liquid Glass. It gives selected menu bar items a second row where you can open their original controls.

## Highlights

- **Preview your layout.** In the redesigned source build, drag an item between **Menu Bar** and **Second Row**, or pick its destination from the list. Click **Apply** when the layout looks right.
- **Real menus and popovers.** OverflowBar sends supported clicks to the original app. If it can’t confirm an icon opened, it tells you how to reach the original.
- **Restore the originals.** Reveal managed icons while keeping your saved layout, or reset the selection to start over.

## Features

| Arrange your menu bar | Stay in control |
| --- | --- |
| **Choose what goes in the second row**<br/>On macOS 15 and 26, assign individual icons. In the macOS 27 preview, each choice includes all icons controlled by the same app switch. | **Use the original controls**<br/>Open source-app menus, popovers, and supported toggles. |
| **Hide new icons automatically**<br/>On macOS 15 and 26, new eligible icons join the saved selection while hiding is enabled. | **Recognize your apps**<br/>On macOS 15 and 26, optional Screen Recording adds live icon previews. The macOS 27 second row uses application artwork. |
| **Retry a layout**<br/>Use Layout Actions in the editor to retry hiding the saved selection. | **Use the keyboard and recover easily**<br/>Navigate the panel, cancel an operation, reset the selection, or quit to reveal the icons. |

## See it in action

These previews show the published v1.5 interface. The screenshot above shows a sample layout in the redesigned source build.

<p align="center">
  <img src="assets/overflowbar-demo.gif" alt="OverflowBar demo: opening the second row" width="800" />
</p>

<p align="center">
  <img src="docs/assets/second-row-closed.png" alt="OverflowBar with the second row closed, keeping the menu bar clear" width="800" />
</p>

## Installation

<details open>
  <summary><strong>Direct download</strong></summary>

1. [Download the v1.5.1 DMG](https://github.com/EvanProgramming/OverflowBar/releases/download/v1.5.1/OverflowBar-1.5.1.dmg) or choose the [latest stable release](https://github.com/EvanProgramming/OverflowBar/releases/latest).
2. Drag OverflowBar into Applications, then open it. The current DMG is named `OverflowBar-1.5.1.dmg`.
3. Follow setup and select the icons you want in the second row.

</details>

<details>
  <summary><strong>Homebrew</strong></summary>

```bash
brew tap EvanProgramming/overflowbar https://github.com/EvanProgramming/OverflowBar.git
brew install --cask EvanProgramming/overflowbar/overflowbar
```

</details>

The community build is ad-hoc signed and is not notarized. If macOS blocks an app you downloaded from the official release, follow Apple's [Open Anyway instructions](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac).

OverflowBar targets macOS 15 and ships a universal Apple silicon and Intel build. The v1.5.0 release check covered a limited native-fixture workflow on macOS 26.4, with physical testing on macOS 15 and Intel still pending. The macOS 27 preview uses per-app Menu Bar switches for session-only hiding and supports touch when built with Xcode 27. [Preview notes](RELEASE_NOTES_MACOS27.md) · [Installation and compatibility](docs/INSTALLATION.md) · [Release validation](docs/RELEASE_CHECKS_V1.5.1.md)

## Quick start

In the redesigned source build, try the moving-icon example, choose your icons, and select **Apply Layout**. Let OverflowBar use Accessibility to arrange and open them. Screen Recording is optional on macOS 15 and 26. The macOS 27 preview uses application artwork.

Click the OverflowBar symbol to open the second row. To change the layout, secondary-click the symbol and choose **Edit Layout…**. Drag icons between rows or use the destination menus, then click **Apply**. Use **Layout Actions** to restore icons, retry hiding, or reset the selection.

The downloadable v1.5.1 release uses **Choose Icons → Hide Icons & Finish** during setup and **Settings → Menu Bar** for later changes.

## Documentation

| Get started | Guides | Project |
| --- | --- | --- |
| [Installation](docs/INSTALLATION.md) | [Using OverflowBar](docs/USAGE.md) | [Architecture](docs/ARCHITECTURE.md) |
| [Permissions](docs/PERMISSIONS.md) | [Troubleshooting and FAQ](docs/TROUBLESHOOTING.md) | [Development](docs/DEVELOPMENT.md) |
| [Homebrew](docs/HOMEBREW.md) | [Privacy](PRIVACY.md) | [Contributing](CONTRIBUTING.md) |

- [Documentation index and release evidence](docs/README.md)

## FAQ

<details>
  <summary>Does OverflowBar need Screen Recording to hide icons?</summary>

No. Accessibility lets OverflowBar arrange and open supported items. On macOS 15 and 26, Screen Recording adds optional live previews.

</details>

<details>
  <summary>Does OverflowBar upload my icon previews?</summary>

No. Preview captures and layout selections stay local. See [Privacy](PRIVACY.md).

</details>

<details>
  <summary>How do I restore every icon?</summary>

In the layout editor, choose **Layout Actions → Reset Icon Selection…**. In v1.5.1, use **Settings → More → Reset Icon Selection**. Quitting reveals managed icons and keeps your selection.

</details>

<details>
  <summary>How do I uninstall?</summary>

Quit OverflowBar, then remove it from Applications. Quitting reveals the icons. See [Installation](docs/INSTALLATION.md#uninstall).

</details>

## Contributing

See the [contributing guide](CONTRIBUTING.md) for development setup and issue reports. Report security issues privately using [GitHub's security reporting page](https://github.com/EvanProgramming/OverflowBar/security/advisories/new).

## License

OverflowBar is distributed under the [GPL-3.0 license](LICENSE); earlier code retains its [original MIT notice](LICENSE-MIT-ORIGINAL). Native-engine provenance is documented in [third-party notices](THIRD_PARTY_NOTICES.md).

The native engine incorporates portions of [Ice](https://github.com/jordanbaird/Ice) and [Thaw](https://github.com/thaw-app/Thaw); see the preserved [licenses and attribution](THIRD_PARTY_NOTICES.md).
