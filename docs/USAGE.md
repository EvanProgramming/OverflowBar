# Using OverflowBar

## First launch

Click the sample menu bar in **OverflowBar Setup** to open and close the second row. The preview uses a built-in macOS wallpaper and sample icons. You can try it before granting any permissions. These steps apply to OverflowBar 1.6.4. Earlier releases may have different buttons.

<p><img src="assets/setup-example.png" width="536" alt="OverflowBar Setup with a sample second row and an Allow Accessibility button"></p>

1. Click **Allow Accessibility…** and follow the macOS prompt. If the app is missing from the list, [watch the drag example](assets/permission-guide.gif). If setup offers **Open System Settings…**, use it to turn on OverflowBar or open the system app picker.
2. Click **Choose Icons** or **Choose Apps** to open **Menu Bar Layout**. Closing required setup quits OverflowBar without changing your layout.
3. For live previews on macOS 15 and 26, open **Settings → Permissions** and [allow Screen Recording](PERMISSIONS.md#screen--system-audio-recording). You can skip this step.

After setup, opening OverflowBar from Applications opens the editor. At login it runs in the background. If an update interrupts access, [repair the affected permission](PERMISSIONS.md#after-replacing-a-local-build) and choose **Resume OverflowBar**. **Settings → General → Show Setup…** lets you revisit the example.

## Arrange the second row

1. Press **⌘F** to find an icon by name or status. Click an icon in the preview or drag it between **Menu Bar** and **Second Row**. You can also use its checkbox or select it with the arrow keys and press Return.
2. Choose **Apply** (⌘Return) to hide the originals of the icons in **Second Row**. Choose **Discard** to leave the menu bar unchanged. Before applying, use **⌘Z** to undo an edit or a discard and **⇧⌘Z** to redo it.
3. To bring an icon back, move it to **Menu Bar** and click **Apply**. To reopen the editor later, right-click the OverflowBar symbol and choose **Edit Layout…**.

<p><img src="assets/layout-preview.png" width="540" alt="Music and Shortcuts selected in the layout editor, with Mail still in the menu bar"></p>

Closing the editor or restarting OverflowBar keeps your draft. Only **Apply** moves the icons you edit. Search clears when you close the editor. The count includes icons currently available. If you quit an app, OverflowBar remembers your choice for the next time its icon appears.

On macOS 15 and 26, each eligible icon has its own destination. New installations leave new icons in the menu bar until you choose them. **Settings → General → Move new icons to the second row** turns on automatic placement for a managed layout. Existing layouts keep their previous behavior. On macOS 27, each choice covers all icons from one app. You can still open the controls individually.

## Open an icon

Click the two-row OverflowBar symbol. Click an icon to open its original menu, popover, or action. Use the arrow keys to move, Return to open, Shift-Return or secondary click for an alternate action, and Escape to dismiss. Longer rows scroll horizontally. On supported macOS 27 touch displays, tap to open or touch and hold for a secondary action.

Right-click the OverflowBar symbol for **Edit Layout…** and **Settings…**. To put those buttons in the row as shown below, enable **Show Edit Layout and Settings** in **Settings → General**.

With **Open on hover** enabled, move your pointer to the menu bar to peek at the row. Move away from both the menu bar and the row to dismiss it. Click the OverflowBar symbol to keep it open.

<p><img src="assets/second-row-redesign.png" width="440" alt="The Liquid Glass second row with five icons and the optional Edit Layout and Settings buttons"></p>

The row uses Liquid Glass on macOS 26 and later and a translucent material on macOS 15. Reduce Transparency and Increase Contrast give it an opaque background. Reduce Motion turns off the reveal animation.

## Christmas card

On December 24 and 25, open the second row and wait a moment for your Christmas card. **Let it snow** or Space sends a flurry through the village. Choose **Replay** (⌘R) on the card to watch the delivery again. Escape closes the card. After closing, right-click OverflowBar and choose **Replay Christmas Card…** on either date.

The card appears automatically once across both days. An interruption before the card finishes opening allows a retry on the next deliberate open. Replaying the animation leaves the completion record intact. Hovering reveals only the decorated row. With Reduce Motion enabled, the card appears without animation. The dates follow your Mac’s local time.

## Year in Review

From December 20 through January 31, choose **View Recap** when you open the second row, or right-click OverflowBar and choose **Year in Review…**. The invitation appears once per recap year. One successful icon open during that year qualifies. December totals update as you use OverflowBar. In January you can still see the previous year.

Use **Next** and **Back** to explore your highlights, most frequently opened apps and a thank-you from OverflowBar. Press Escape to close. The first recap covers only activity recorded since the update. Highlights adapt when there’s only one day or month of activity. The counts reflect actions OverflowBar reports as successful, including secondary clicks.

**Settings → Year in Review** also offers **View Recap** during the recap period when you have activity. You can turn off favorite app counts or clear your saved statistics here. [How local counts work](../PRIVACY.md#year-in-review)

## Support OverflowBar

After you open icons from the second row on seven different days, a popover offers **Star on GitHub**. Closing it or choosing **Maybe Later** allows one last reminder after fourteen more active days. Tab to the buttons or keep using your icons as usual. The button opens the [project on GitHub](https://github.com/EvanProgramming/OverflowBar), where you can choose to star it.

## Preferences and recovery

- Choose **Settings…** from the status menu or press **⌘,** in an OverflowBar window. **General** contains login, pointer reveal, setup, and update controls. **Permissions** shows the access used on your version of macOS. **About OverflowBar** in the status menu opens the standard Mac About panel.
- Choose **Restore Originals** to show the icons in the menu bar temporarily. Choose **Hide Originals** to hide them again. Both actions are available in **Layout Actions** and the right-click menu.
- **Cancel** stops an operation. On macOS 27, use **Restore Originals** to undo any visibility changes already made. If a move fails, choose **Retry Hiding**. To apply a saved layout again after rearranging icons yourself, choose **Layout Actions → Reapply Layout**.
- **Reset Icon Selection…** clears the selection and draft after confirmation. A normal quit restores the managed icons and keeps your choices.
- On macOS 27, interrupted restoration can also be recovered from **System Settings → Menu Bar**. [macOS 27 support and recovery](../RELEASE_NOTES_MACOS27.md)

[Installation](INSTALLATION.md) · [Permissions](PERMISSIONS.md) · [Troubleshooting](TROUBLESHOOTING.md) · [Privacy](../PRIVACY.md)
