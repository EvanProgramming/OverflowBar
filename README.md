<p align="center">
  <img src="assets/hero.svg" width="100%" alt="OverflowBar — A second row for your Mac menu bar" />
</p>

<p align="center">
  <strong>OverflowBar</strong> is a native macOS menu bar manager.<br />
  Tuck away the icons you use less often and open their original menus from a second row.
</p>

<p align="center">
  <a href="https://github.com/EvanProgramming/OverflowBar/releases/download/v1.5.1/OverflowBar-1.5.1.dmg"><img src="assets/download.svg" width="220" alt="Download OverflowBar for macOS (.dmg)" /></a>
  <br />
  <sub><a href="https://github.com/EvanProgramming/OverflowBar/releases/latest">v1.5.1</a> &nbsp;·&nbsp; macOS 15 and 26 &nbsp;·&nbsp; Apple silicon and Intel</sub>
</p>

<p align="center">
  <a href="https://overflowbar.top/">Website</a> &nbsp;·&nbsp;
  <a href="assets/overflowbar-demo.gif">Demo</a> &nbsp;·&nbsp;
  <a href="#installation">Install</a> &nbsp;·&nbsp;
  <a href="docs/README.md">Guides</a>
</p>

## Installation

Open the [DMG](https://github.com/EvanProgramming/OverflowBar/releases/download/v1.5.1/OverflowBar-1.5.1.dmg), drag **OverflowBar** into **Applications**, then launch it from there.

<details>
<summary><strong>Install with Homebrew</strong></summary>

```sh
brew tap EvanProgramming/overflowbar https://github.com/EvanProgramming/OverflowBar.git
brew install --cask EvanProgramming/overflowbar/overflowbar
```

[Update or uninstall with Homebrew](docs/HOMEBREW.md)

</details>

The community build uses an ad-hoc signature and hasn’t been notarized. If macOS blocks the official download, follow Apple’s [Open Anyway instructions](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac).

## Quick start

1. Allow **Accessibility** so OverflowBar can move icons and open their menus.
2. On the **Choose Icons** screen, pick the icons you want in the second row and click **Hide Icons & Finish**.
3. Click the arrow in the menu bar to open the second row. Click an icon to open the app’s own menu or popover.

Change your selection in **Settings → Menu Bar**. While hiding is on, new eligible icons join the second row automatically. Quit OverflowBar to reveal the originals and keep your choices for next time.

## Layout editor

In the [source build](docs/DEVELOPMENT.md), try the second row in [OverflowBar Setup](docs/USAGE.md), then enable Accessibility to continue. Click or drag an icon in **Menu Bar Layout**, or tick its **Second Row** checkbox. Choose **Apply** to hide the selected icons from the menu bar or **Discard** to undo your changes.

<p align="center">
  <a href="docs/assets/layout-preview.png"><img src="docs/assets/layout-preview.png" width="600" alt="Menu Bar Layout preview with Mail in the menu bar and Shortcuts and Music in the second row" /></a>
  <br />
  <sub>Layout editor in the source build</sub>
</p>

Right-click the OverflowBar symbol and choose **Edit Layout…** to return to this window. On macOS 15 and 26, you can move individual icons. The [macOS 27 preview](RELEASE_NOTES_MACOS27.md) groups icons by app.

### Keyboard shortcuts

| Action | Keys |
| --- | --- |
| Move the selected item between rows | <kbd>Return</kbd> |
| Apply the layout | <kbd>⌘</kbd> + <kbd>Return</kbd> |
| Navigate the second row | <kbd>←</kbd> <kbd>→</kbd> |
| Open the selected icon | <kbd>Return</kbd> |
| Trigger a secondary click | <kbd>Shift</kbd> + <kbd>Return</kbd> |
| Close the second row | <kbd>Esc</kbd> |

## Privacy and recovery

<details>
<summary><strong>Why does OverflowBar request Screen Recording?</strong></summary>

On macOS 15 and 26, this optional permission lets OverflowBar show live status icons, such as a sync indicator. You can still hide and open icons using Accessibility alone. The macOS 27 preview uses app artwork. Icon previews and layout choices stay on your Mac.

[Manage permissions](docs/PERMISSIONS.md) · [Privacy](PRIVACY.md)

</details>

<details>
<summary><strong>How do I bring all my icons back?</strong></summary>

Quit OverflowBar to reveal the icons. To clear your saved selection too, choose **Settings → More → Reset Icon Selection** in v1.5.1. In the source build, choose **Layout Actions → Reset Icon Selection…** in the layout editor.

[Troubleshooting](docs/TROUBLESHOOTING.md) · [Uninstall](docs/INSTALLATION.md#uninstall)

</details>

## Documentation

- **Using OverflowBar** · [Installation and compatibility](docs/INSTALLATION.md) · [User guide](docs/USAGE.md) · [Menu bar manager comparison](https://overflowbar.top/guides/mac-menu-bar-managers/)
- **Building from source** · [Development](docs/DEVELOPMENT.md) · [Architecture](docs/ARCHITECTURE.md) · [Release checks](docs/RELEASE_CHECKS_V1.5.1.md)
- **Contributing** · [Contributor guide](CONTRIBUTING.md) · [Report a security issue privately](https://github.com/EvanProgramming/OverflowBar/security/advisories/new)

---

OverflowBar is licensed under [GPL-3.0](LICENSE). Earlier code retains its [original MIT notice](LICENSE-MIT-ORIGINAL). The native engine includes work from [Ice](https://github.com/jordanbaird/Ice) and [Thaw](https://github.com/thaw-app/Thaw). [Third-party notices](THIRD_PARTY_NOTICES.md)
