# Using OverflowBar

This guide covers the [source build](DEVELOPMENT.md). For the published v1.5.1 release, use **Settings → Menu Bar** to edit the layout.

## First launch

Click the illustrated menu bar in **OverflowBar Setup** to try opening and closing the second row. The example uses sample icons and leaves your menu bar alone.

<p><img src="assets/setup-example.png" width="536" alt="OverflowBar Setup with a sample second row above the required Accessibility and optional Live Icon Previews controls"></p>

1. Click **Enable…** beside **Accessibility**. System Settings opens with a floating guide. Drag the OverflowBar icon into the list, then approve the change if asked. If OverflowBar is already listed, turn it on. If macOS shows an app picker, use **+** to select OverflowBar.
2. When macOS confirms access, the guide closes and you return to setup. On macOS 15 and 26, you can also click **Enable…** beside **Live Icon Previews** to open the optional [Screen Recording guide](PERMISSIONS.md#screen--system-audio-recording).
3. Click **Continue** to open **Menu Bar Layout**. Closing required setup quits OverflowBar without changing your layout.

After setup, opening OverflowBar from Applications opens the editor. At login it runs in the background. If Accessibility access is lost, OverflowBar pauses and asks you to restore access.

## Arrange the second row

1. In the editor, click an icon in the preview or drag it between **Menu Bar** and **Second Row**. You can also use its **Second Row** checkbox or select it with the arrow keys and press Return.
2. Adding the first icon to an empty row selects **Hide originals in the menu bar**. Clear that checkbox if you want to keep the original icons visible too.
3. Choose **Apply** (⌘Return) or **Discard**. The real menu bar only changes when you apply the draft. To make more changes later, right-click the OverflowBar symbol and choose **Edit Layout…**.

<p><img src="assets/layout-preview.png" width="540" alt="Music and Shortcuts selected in the layout editor, with Mail still in the menu bar"></p>

On macOS 15 and 26, each eligible icon has its own destination. In the macOS 27 preview, each choice covers all the icons for one app. You can still open the controls individually.

## Open an icon

Click the two-row OverflowBar symbol. Click an icon to open its original menu, popover, or action. Use the arrow keys to move, Return to open, Shift-Return or secondary click for an alternate action, and Escape to dismiss. Longer rows scroll horizontally. On supported macOS 27 touch displays, tap to open or touch and hold for a secondary action.

Right-click the OverflowBar symbol for **Edit Layout…** and **Settings…**. To put those buttons in the row as shown below, enable **Show Edit Layout and Settings in the second row** in **Settings → General**.

<p><img src="assets/second-row-redesign.png" width="440" alt="The Liquid Glass second row with five icons and the optional Edit Layout and Settings buttons"></p>

The row uses Liquid Glass on macOS 26 and later and a translucent material on macOS 15. Reduce Transparency and Increase Contrast give it an opaque background. Reduce Motion turns off the reveal animation.

## Preferences and recovery

- Choose **Settings…** from the status menu or press **⌘,** in an OverflowBar window. **General** contains login, pointer reveal, setup, and update controls. **Permissions** shows the access used on your version of macOS. **About OverflowBar** in the status menu opens the standard Mac About panel.
- Use **Layout Actions** in the editor to retry hiding or reveal the originals. Use **Cancel** to stop an operation. On macOS 27, choose **Restore Originals** to undo any visibility changes already made. To clear the selection and restore the menu bar, choose **Reset Icon Selection…** and confirm. A normal quit restores the managed icons and retains your choices.
- On macOS 27, interrupted restoration can also be recovered from **System Settings → Menu Bar**. [macOS 27 preview notes](../RELEASE_NOTES_MACOS27.md)

[Installation](INSTALLATION.md) · [Permissions](PERMISSIONS.md) · [Troubleshooting](TROUBLESHOOTING.md) · [Privacy](../PRIVACY.md)
