# Permissions

You manage OverflowBar’s permissions in System Settings. The permissions shown in OverflowBar depend on your version of macOS.

## Accessibility

Accessibility is required to identify, arrange, and open supported menu bar items. In the [source build](DEVELOPMENT.md), **Continue** stays disabled until macOS confirms access. If you turn off Accessibility later, OverflowBar pauses and keeps your saved layout.

In setup, click **Enable…** next to **Accessibility**. In **System Settings → Privacy & Security**, add or enable the installed OverflowBar application under **Accessibility**. On macOS 27.0–27.2, look for **Device Control and Data Access**. Return to OverflowBar and click **Continue**.

## Screen & System Audio Recording

On macOS 15 and 26, optional Screen Recording enables live status-icon previews. OverflowBar can also display available application icons. The macOS 27 preview uses application artwork and skips this permission. Preview captures stay in bounded memory on your Mac and are not uploaded.

Open **System Settings → Privacy & Security → Screen & System Audio Recording** and enable OverflowBar. macOS may require you to quit and reopen the app after changing this permission.

## After replacing a local build

Ad-hoc signatures can change between local builds. macOS may show an old OverflowBar permission entry as enabled while the replaced application is denied.

1. Quit OverflowBar and replace the copy in Applications.
2. In each affected privacy list, remove only the stale OverflowBar entry.
3. Add /Applications/OverflowBar.app again and enable it.
4. Quit and reopen OverflowBar.

Use this recovery only for a local rebuild whose permission stopped working; do not remove another app’s permission entry. For general installation and first-launch steps, see [Installation](INSTALLATION.md).

## Related guides

[Installation](INSTALLATION.md) · [Using OverflowBar](USAGE.md) · [Troubleshooting](TROUBLESHOOTING.md) · [Privacy](../PRIVACY.md)
