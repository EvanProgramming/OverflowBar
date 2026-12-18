# OverflowBar 1.6.0

OverflowBar 1.6.0 introduces a two-row layout editor, a guided first launch, and a refreshed Liquid Glass second row.

## What's new

- **Arrange icons in two rows.** Open **Edit Layout…** from the OverflowBar menu. Click or drag icons between **Menu Bar** and **Second Row**, then choose **Apply**. Originals assigned to the second row are hidden after the layout is applied. Move an icon back to **Menu Bar** and apply to restore it.
- **Try the second row during setup.** The interactive preview uses sample icons. The Accessibility guide opens alongside System Settings and lets you drag the OverflowBar icon into the permission list. OverflowBar pauses menu bar work if Accessibility is revoked. Live Icon Previews on macOS 15 and 26 use optional Screen Recording access.
- **Use a cleaner second row.** Click an icon to open its original menu, popover, or action. The row uses Liquid Glass on macOS 26 and later, with an opaque background when Reduce Transparency or Increase Contrast is enabled. **Edit Layout** and **Settings** are available from the status menu and can also be shown in the row.
- **Use OverflowBar on macOS 27.** OverflowBar uses the per-app Menu Bar switches when macOS exposes them. Apps without a matching switch and protected controls remain under macOS’s control. [macOS 27 activation, touch, and recovery](https://github.com/EvanProgramming/OverflowBar/blob/main/RELEASE_NOTES_MACOS27.md)

## Screenshots

**Layout editor**

![Menu Bar Layout editor with Music and Shortcuts in the second row and Mail in the menu bar](https://raw.githubusercontent.com/EvanProgramming/OverflowBar/v1.6.0/docs/assets/layout-preview.png)

**First-launch setup**

![OverflowBar Setup with the interactive second-row preview and controls for Accessibility and Live Icon Previews](https://raw.githubusercontent.com/EvanProgramming/OverflowBar/v1.6.0/docs/assets/setup-example.png)

## Install or update

[Download OverflowBar 1.6.0 for Mac](https://github.com/EvanProgramming/OverflowBar/releases/download/v1.6.0/OverflowBar-1.6.0.dmg), drag it to Applications, and open it from there. Existing users can also check for the signed update in OverflowBar. macOS may ask you to reauthorize Accessibility or Screen Recording after replacing the app.

The universal build targets macOS 15 and later on Apple silicon and Intel. The community build uses ad-hoc signing and hasn’t been notarized. If macOS blocks the official download, follow [Apple’s Open Anyway instructions](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac).

## Verification

The local macOS 26.4 test run recorded 146 passes and one Accessibility-dependent skip. The local package passed disk image, checksum, and nested signature checks. The macOS 26.4 installation check covered the setup preview and Accessibility prompt. Subsequent testing verified macOS 27 support. Physical macOS 15 and Intel coverage remains pending.
