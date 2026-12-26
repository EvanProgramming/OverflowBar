# Troubleshooting

## macOS blocks the first launch

The community build is ad-hoc signed and not notarized. Download it from the [official releases](https://github.com/EvanProgramming/OverflowBar/releases/latest). If Gatekeeper blocks it, follow Apple's [Open Anyway instructions](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac) for an app you trust.

## The OverflowBar symbol or second row is missing

Finish [setup](USAGE.md#first-launch) first. Once you allow Accessibility, click **Choose Icons**, **Choose Apps**, or **Resume OverflowBar**. Earlier releases may show **Continue**.

Reopen OverflowBar from Applications and press **⌘R** in the editor to refresh the icon list. **Restore Originals** makes your icons visible while keeping the selection. Choose **Hide Originals** to put them back in the second row. Use **Reset Icon Selection…** only if you also want to clear the saved selection and draft.

Do not edit protected Control Center preferences, change the app's bundle identifier, or repeatedly attempt to recreate controls. OverflowBar makes one bounded recovery attempt and leaves icons accessible when it cannot verify the result. Include the macOS and OverflowBar versions in a report.

On a Mac with a camera housing, a crowded menu bar can place OverflowBar’s control or divider behind the camera. Make room to the right of the camera, then choose **Layout Actions → Reapply Layout**. If a move failed, the action is called **Retry Hiding**.

## No icons appear in the list

If setup is still open, choose **Allow Accessibility…**. If you already requested access, choose **Open System Settings…** and turn on OverflowBar. If the switch is already on, see [permission recovery](PERMISSIONS.md#after-replacing-a-local-build).

Clear any search in the editor. Open an app with a menu bar icon and choose **Refresh Icons**. Expand **Fixed Icons** to see protected controls marked **Managed by macOS** and unidentified items marked **Unavailable**.

## Preview images are missing

On macOS 27, the second row uses application artwork. On macOS 15 and 26, check **Settings → Permissions → Live icon previews**. Allow Screen Recording and turn on previews. If macOS offers **Later**, choose it and reopen the second row. If macOS still requires a restart, your edits are saved. See [Permissions](PERMISSIONS.md).

## A click does not open the expected menu

Refresh the icon list and try again. If OverflowBar can’t confirm that the control opened, follow the message to open the original in the menu bar. **Cancel** stops an active layout operation. On macOS 27, use **Restore Originals** to undo visibility changes already made.

## An ad-hoc update appears to lose its permission

macOS may still list the previous build. Use [Repair Access](PERMISSIONS.md#after-replacing-a-local-build) for the affected permission and approve the new copy when prompted.

## OverflowBar does not hide icons on macOS 27

OverflowBar 1.6.0 supports macOS 27. Choose **Edit Layout…**, assign the apps to **Second Row**, and click **Apply**. OverflowBar needs an identifiable per-app switch in System Settings. If restoring icons fails, reopen OverflowBar to retry or restore the switch under **System Settings → Menu Bar**. [macOS 27 support and recovery](../RELEASE_NOTES_MACOS27.md)

## Frequently asked questions

**Does OverflowBar need Screen Recording to hide icons?** No. Accessibility lets OverflowBar arrange and open supported items. Screen Recording adds optional live previews on macOS 15 and 26.

**Does OverflowBar upload icon previews?** No. Preview captures and layout selections remain local. Sparkle contacts its configured release feed to check for signed updates. See [Privacy](../PRIVACY.md).

**How do I restore every icon?** In the layout editor, choose **Layout Actions → Reset Icon Selection…** and confirm **Reset Icon Selection**. Quitting also shows the icons without clearing your saved selection.

**Will an in-app update downgrade my version?** No. Sparkle does not automatically downgrade. The previous stable [v1.6.3 release](https://github.com/EvanProgramming/OverflowBar/releases/tag/v1.6.3) remains available for manual rollback.

**How do I uninstall?** Quit OverflowBar, then remove it from Applications. Quitting reveals the icons. See [Installation](INSTALLATION.md#uninstall).

## Related guides

[Installation](INSTALLATION.md) · [Permissions](PERMISSIONS.md) · [Using OverflowBar](USAGE.md) · [Homebrew](HOMEBREW.md)
