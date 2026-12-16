# Troubleshooting

## macOS blocks the first launch

The community build is ad-hoc signed and not notarized. Download it from the [official releases](https://github.com/EvanProgramming/OverflowBar/releases/latest). If Gatekeeper blocks it, follow Apple's [Open Anyway instructions](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac) for an app you trust.

## The OverflowBar symbol or second row is missing

In the source build, finish [setup](USAGE.md#first-launch) first. OverflowBar adds its menu bar control after you grant Accessibility and click **Continue**.

Open **Edit Layout…** and refresh the icon list. If the symbol remains unavailable, reopen the app from Applications and choose **Layout Actions → Reset Icon Selection…** to restore the menu-bar icons. Some macOS Tahoe installations retain ownership references in Control Center's protected state; this is a system issue, not a state to repair by repeatedly resetting Control Center.

Do not edit protected Control Center preferences, change the app's bundle identifier, or repeatedly attempt to recreate controls. OverflowBar makes one bounded recovery attempt and leaves icons accessible when it cannot verify the result. Include the macOS and OverflowBar versions in a report.

On a Mac with a camera housing, a crowded menu bar can place OverflowBar’s control or divider behind the camera. Make room to the right of the camera, then choose **Layout Actions → Retry Hiding**.

## No icons appear in the list

If setup is still open, choose **Enable…** next to **Accessibility**. If you already requested access, choose **Open Settings…** and turn on OverflowBar. If it looks enabled but Continue is disabled, see [local build recovery](PERMISSIONS.md#after-replacing-a-local-build).

Once setup is complete, open an app with a menu bar icon and choose **Refresh Icons** in the editor. Expand **Other Icons** to see protected controls marked **Managed by macOS** and unidentified items marked **Unavailable**.

## Preview images are missing

On macOS 27, the second row uses application artwork. On macOS 15 and 26, Screen Recording is optional and the app can use available application icons. For genuine previews, enable **Screen & System Audio Recording** for OverflowBar in System Settings. For setup steps and local-build recovery, see [Permissions](PERMISSIONS.md).

## A click does not open the expected menu

Refresh the icon list and try again. If OverflowBar can’t confirm that the control opened, follow the message to open the original in the menu bar. **Cancel** stops an active layout operation. On macOS 27, use **Restore Originals** to undo visibility changes already made.

## An ad-hoc update appears to lose its permission

macOS can retain a grant for an older local app signature. Follow [After replacing a local build](PERMISSIONS.md#after-replacing-a-local-build) and remove only the stale OverflowBar entry.

## OverflowBar does not hide icons on macOS 27 or later

The v1.5 release leaves icons in the menu bar on macOS 27. In the [source preview](../RELEASE_NOTES_MACOS27.md), choose **Edit Layout…**, assign the apps to the second row, enable hiding, and click **Apply**. OverflowBar needs an identifiable per-app switch in System Settings. If restoring icons fails, reopen OverflowBar to retry or restore the switch under **System Settings → Menu Bar**.

## Frequently asked questions

**Does OverflowBar need Screen Recording to hide icons?** No. Accessibility lets OverflowBar arrange and open supported items. Screen Recording adds optional live previews on macOS 15 and 26.

**Does OverflowBar upload icon previews?** No. Preview captures and layout selections remain local. Sparkle contacts its configured release feed to check for signed updates. See [Privacy](../PRIVACY.md).

**How do I restore every icon?** In the layout editor, choose **Layout Actions → Reset Icon Selection…** and confirm **Reset Icon Selection**. Quitting also shows the icons without clearing your saved selection.

**Will an in-app update downgrade my version?** No. Sparkle does not automatically downgrade. The previous stable [v1.0.19 release](https://github.com/EvanProgramming/OverflowBar/releases/tag/v1.0.19) remains available for manual rollback.

**How do I uninstall?** Quit OverflowBar, then remove it from Applications. Quitting reveals the icons. See [Installation](INSTALLATION.md#uninstall).

## Related guides

[Installation](INSTALLATION.md) · [Permissions](PERMISSIONS.md) · [Using OverflowBar](USAGE.md) · [Homebrew](HOMEBREW.md)
