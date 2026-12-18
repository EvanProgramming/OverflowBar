# Permissions

You manage OverflowBar’s permissions in System Settings. The permissions shown in OverflowBar depend on your version of macOS.

## Accessibility

Accessibility is required to identify, arrange, and open supported menu bar items. In the [source build](DEVELOPMENT.md), **Continue** stays disabled until macOS confirms access. If you turn off Accessibility later, OverflowBar pauses and keeps your saved layout.

In the source build, click **Enable…** next to **Accessibility** in setup. This opens **System Settings → Privacy & Security** with a floating guide. Drag the icon from the guide into the list to add the copy of OverflowBar you're running. If it's already there, turn it on. You can also use the **+** button to choose the app. Approve any macOS confirmation, then click **Continue** in setup.

On macOS 27.0–27.2, look for **Device Control and Data Access**. On macOS 27.3 and later, follow the [system app picker](https://support.apple.com/en-us/149699) under **System & App Protection Override**. You can close the guide and click **Open Settings…** in setup to try again.

## Screen & System Audio Recording

On macOS 15 and 26, optional Screen Recording enables live status-icon previews. OverflowBar can also display available application icons. The macOS 27 preview uses application artwork and skips this permission. Preview captures stay in bounded memory on your Mac and are not uploaded.

Click **Enable…** beside **Live Icon Previews** to open **System Settings → Privacy & Security → Screen & System Audio Recording**. In the source build, drag the icon from the guide into the top list, or turn on OverflowBar there if it's already listed. macOS may require you to quit and reopen the app after changing this permission.

## After replacing a local build

Ad-hoc signatures can change between local builds. macOS may show an old OverflowBar permission entry as enabled while the replaced application is denied.

1. Quit OverflowBar and replace the copy in Applications.
2. In each affected privacy list, remove only the stale OverflowBar entry.
3. Add /Applications/OverflowBar.app again and enable it.
4. Quit and reopen OverflowBar.

Use this recovery only for a local rebuild whose permission stopped working; do not remove another app’s permission entry. For general installation and first-launch steps, see [Installation](INSTALLATION.md).

## Related guides

[Installation](INSTALLATION.md) · [Using OverflowBar](USAGE.md) · [Troubleshooting](TROUBLESHOOTING.md) · [Privacy](../PRIVACY.md)
