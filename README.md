<h1 align="center">
  <picture>
    <source media="(max-width: 520px) and (prefers-color-scheme: dark)" srcset="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-mobile-dark.webp" />
    <source media="(max-width: 520px)" srcset="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-mobile-light.webp" />
    <source media="(prefers-color-scheme: dark)" srcset="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-dark.webp" />
    <img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-light.webp" width="100%" alt="OverflowBar" />
  </picture>
</h1>

<p align="center">
  <strong>A second row for your menu bar.</strong><br />
  Tuck icons away. Your apps keep running.
</p>

<p align="center">
  <a href="https://github.com/EvanProgramming/OverflowBar/releases/download/v1.6.4/OverflowBar-1.6.4.dmg">
    <picture><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/mac-button-en.png" width="220" height="60" alt="Download for Mac" /></picture>
  </a>
  <br />
  <sub><a href="https://github.com/EvanProgramming/OverflowBar/releases/download/v1.6.4/OverflowBar-1.6.4.dmg">Download</a> · <a href="https://github.com/EvanProgramming/OverflowBar/releases/latest">v1.6.4</a> · Free &amp; open source · macOS&nbsp;15+</sub>
</p>

<p align="center">
  <a href="https://overflowbar.top/#how-it-works">Demo</a> ·
  <a href="https://overflowbar.top/">Website</a> ·
  <a href="docs/README.md">Docs</a> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<details align="center">
<summary><strong>Open the second row</strong></summary>

<p align="center">
  <br />
  <a href="docs/USAGE.md#open-an-icon"><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/docs/assets/second-row-redesign.png" width="440" height="172" alt="OverflowBar’s second row with five icons and the optional layout and settings buttons" /></a><br />
  <sub>Your original menus are still a click away.</sub>
</p>

<p align="center">
  <a href="#keyboard-shortcuts">Shortcuts</a> ·
  <a href="PRIVACY.md">Privacy</a> ·
  <a href="RELEASE_NOTES.md">What’s new</a>
</p>

</details>

## Installation

Open the [DMG](https://github.com/EvanProgramming/OverflowBar/releases/download/v1.6.4/OverflowBar-1.6.4.dmg), drag **OverflowBar** to **Applications**, then launch it from there. The [universal build](docs/INSTALLATION.md#compatibility) includes both Apple silicon and Intel versions.

<details>
<summary><strong>Install with Homebrew</strong></summary>

<pre tabindex="0"><code>brew tap EvanProgramming/overflowbar https://github.com/EvanProgramming/OverflowBar.git
brew install --cask EvanProgramming/overflowbar/overflowbar</code></pre>

[Update or uninstall with Homebrew](docs/HOMEBREW.md)

</details>

The community build is ad-hoc signed and hasn’t been notarized. If macOS blocks it, confirm you downloaded it from this repository before following Apple’s [Open Anyway instructions](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac).

## Try it with one icon

Your sync app runs all day. How often do you click its icon?

1. Try the sample menu bar in [OverflowBar Setup](docs/USAGE.md#first-launch). Allow **Accessibility** so OverflowBar can move icons and open their menus, then open the layout editor.
2. In **Menu Bar Layout**, drag the sync icon to **Second Row** or tick its checkbox. Click **Apply** to hide the original.
3. Next time you want to pause a transfer, click the OverflowBar symbol <picture><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/menu-bar-symbol.svg" width="18" height="16" alt="" /></picture> in your menu bar, then the sync icon. You’ll see the same menu you always use.

<p align="center">
  <a href="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@4298a42029c0c5662cfa8a7da17ece49ee6b55d5/docs/assets/layout-preview.png"><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@4298a42029c0c5662cfa8a7da17ece49ee6b55d5/docs/assets/layout-preview.png" width="620" height="482" alt="Menu Bar Layout with Music and Shortcuts checked for the second row and Mail unchecked" /></a><br />
  <sub>Mail stays in the menu bar. Shortcuts and Music share the second row.</sub>
</p>

To bring an icon back, right-click OverflowBar, choose **Edit Layout…**, uncheck the icon and click **Apply**. **Discard** cancels pending changes.

On macOS 15 and 26, you can move individual icons. On [macOS 27](RELEASE_NOTES_MACOS27.md), icons move together by app. OverflowBar needs a matching Menu Bar switch and closes the System Settings window after changing it, even if it was already open.

### Keyboard shortcuts

| In the second row | Keys |
| --- | --- |
| Select an icon | <kbd>←</kbd> <kbd>→</kbd> |
| Open it | <kbd>Return</kbd> |
| Right-click it | <kbd>Shift</kbd> + <kbd>Return</kbd> |
| Close the row | <kbd>Esc</kbd> |

In the layout editor, press <kbd>⌘F</kbd> to find an icon, <kbd>Return</kbd> to move it between rows, and <kbd>⌘Z</kbd> to undo. Press <kbd>⌘</kbd> + <kbd>Return</kbd> to apply your changes.

## Common questions

<details>
<summary><strong>What if my icons stop moving after an update?</strong></summary>

Choose **Repair Access…** in setup if it appears. Confirm the repair and approve OverflowBar when macOS asks. Your layout and pending edits stay in place. [Permission guide](docs/PERMISSIONS.md#after-replacing-a-local-build)

</details>

<details>
<summary><strong>Can I skip Screen Recording?</strong></summary>

Yes. Accessibility is enough to move and open icons. On macOS 15 and 26, optional Screen Recording shows live status changes, like a sync indicator. On macOS 27, the row uses app icons. Previews and layout choices stay on your Mac.

[Manage permissions](docs/PERMISSIONS.md) · [Privacy](PRIVACY.md)

</details>

<details>
<summary><strong>How do I get all my icons back?</strong></summary>

Quit OverflowBar to restore the icons and keep your layout. To forget the layout too, choose **Layout Actions → Reset Icon Selection…** in the editor. If macOS 27 interrupts a restore, reopen OverflowBar or turn the switches back on in **System Settings → Menu Bar**.

[Troubleshooting](docs/TROUBLESHOOTING.md) · [Uninstall](docs/INSTALLATION.md#uninstall)

</details>

<details>
<summary><strong>Which icons do I use most?</strong></summary>

Once you’ve opened an icon from the second row, your [Year in Review](docs/USAGE.md#year-in-review) is available from December 20 through January 31. Right-click OverflowBar and choose **Year in Review…** to see your local stats. You can turn off per-app counts in Settings.

</details>

<details>
<summary><strong>What if an icon is behind the notch?</strong></summary>

[Find the missing icon](https://overflowbar.top/guides/mac-menu-bar-overflow/), then [move less-used icons](https://overflowbar.top/guides/hide-menu-bar-icons-mac/) to make room. The [macOS 27 guide](https://overflowbar.top/guides/macos-27-menu-bar/) explains which apps have visibility switches.

[Compare menu bar managers](https://overflowbar.top/guides/mac-menu-bar-managers/)

</details>

## Behind the menu bar

OverflowBar is a native Mac app built with AppKit and SwiftUI. [Build it locally](docs/DEVELOPMENT.md), [explore the engine](docs/ARCHITECTURE.md) or [contribute](CONTRIBUTING.md).

If an icon won’t open, [report a bug](https://github.com/EvanProgramming/OverflowBar/issues/new/choose) with the app name and your macOS and OverflowBar versions. Keep security issues out of public reports. [Security policy](SECURITY.md)

---

OverflowBar is licensed under [GPL-3.0](LICENSE). Earlier code retains its [original MIT notice](LICENSE-MIT-ORIGINAL). The native engine includes work from [Ice](https://github.com/jordanbaird/Ice) and [Thaw](https://github.com/thaw-app/Thaw). [Third-party notices](THIRD_PARTY_NOTICES.md)

<p align="center">
  <a href="https://overflowbar.top/"><picture><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-icon.png" width="48" height="48" alt="OverflowBar website" /></picture></a><br />
  <strong>Thanks for making room.</strong><br />
  <a href="https://github.com/EvanProgramming/OverflowBar">Star on GitHub</a> · <a href="https://overflowbar.top/">Website</a> · <a href="https://overflowbar.top/zh/">中文官网</a>
</p>
