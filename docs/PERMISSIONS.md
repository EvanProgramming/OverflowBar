# Permissions

You only need Accessibility to arrange icons and open their menus. Screen Recording is optional. These instructions describe the [source build](DEVELOPMENT.md). Earlier releases may show **Enable…** and **Continue** instead.

## Accessibility

Click **Allow Accessibility…** in setup and follow the macOS prompt. If the prompt has already closed, click **Open System Settings…**.

If OverflowBar is in the list, turn it on. If it’s missing, drag the large icon from the floating guide into the list in System Settings, then turn on the switch. You can also click **+** and choose OverflowBar from Applications.

On macOS 27.0–27.2, look for **Device Control and Data Access**. On macOS 27.3 and later, use the [system app picker](https://support.apple.com/en-us/149699) under **System & App Protection Override**. The guide shows picker instructions there.

[Watch the drag example](assets/permission-guide.gif). In the guide, click **Replay example** to watch again. With Reduce Motion on, you’ll see a still illustration.

Once setup shows **Accessibility is on**, click **Choose Icons**, **Choose Apps**, or **Resume OverflowBar**. If you turn off access later, OverflowBar pauses and keeps your saved layout.

## Screen & System Audio Recording

On macOS 15 and 26, choose **Settings → Permissions → Live icon previews → Allow…** if you want to see changing status icons. You can turn previews off here later without revoking system permission. With previews off or unavailable, the row uses app icons or symbols. On macOS 27 the row always uses app artwork.

Choose **Open System Settings** in the macOS alert. Turn on OverflowBar in the **top list** for screen and system audio. If it’s missing, drag the large icon from the guide into that list or click **+** to add it.

If macOS asks you to quit, choose **Later**. OverflowBar checks for access in the background. Open the second row again to see the previews.

If your version of macOS still requires **Quit & Reopen**, your selection and draft are saved. An immediate relaunch takes you back to Permissions.

## After replacing a local build

The free community build uses ad hoc signing. [Apple explains why an update can change the identity macOS uses for permissions](https://developer.apple.com/forums/thread/751658). A switch can be on for a previous copy while the current one still needs approval.

1. Open the copy in **Applications**. If the app is working, there’s nothing to fix.
2. If prompted to restore menu bar access, choose **Repair Access…**. For live previews, click **Review…** in the editor or go to **Settings → Permissions**. If you see **Allow…**, try that first.
3. Check which permission the confirmation names. Click **Repair Access** and approve the current copy when macOS asks. If the prompt closes, use **Open System Settings…** to return to the switch.

Repair asks macOS to [reset one permission for one app](https://developer.apple.com/documentation/xcode/resetting-access-to-protected-resources-in-macos). It runs only after confirmation. It cannot grant access, change another app’s permissions, or clear your layout. If your Mac uses the system app picker, follow that prompt instead.

## Related guides

[Installation](INSTALLATION.md) · [Using OverflowBar](USAGE.md) · [Troubleshooting](TROUBLESHOOTING.md) · [Privacy](../PRIVACY.md)
