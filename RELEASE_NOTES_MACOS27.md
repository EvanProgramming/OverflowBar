# macOS 27 support

OverflowBar 1.6.0 supports macOS 27, and macOS 27 support has been verified. OverflowBar uses macOS 27’s per-app Menu Bar switches. Open **Edit Layout…**, assign apps to **Second Row**, and click **Apply**. To show an app’s icons again, choose **Menu Bar** as its destination and click **Apply**. [Apple’s Menu Bar settings guide](https://support.apple.com/guide/mac-help/mchlad96d366/mac)

When upgrading from macOS 15 or 26, choose which apps belong in the second row on macOS 27. OverflowBar keeps your earlier per-icon choices for use on those older versions.

Hiding applies to all icons controlled by the same app switch. For an icon from an embedded helper, OverflowBar can use the containing app’s switch when macOS lists the icon under that app. Apple controls and apps without an identifiable switch stay under macOS’s control. To open a hidden icon, OverflowBar temporarily reveals it and clicks the original when it can verify its position. It can also use the icon’s Accessibility action. OverflowBar closes the System Settings window after each automatic visibility update, including when the window was already open. If macOS supplies no menu or window information, the next click or Escape can trigger rehide. An icon OverflowBar cannot open stays accessible for manual use.

**Restore Originals** and a normal quit restore switches OverflowBar changed. If macOS interrupts recovery, launch OverflowBar again or open **System Settings → Menu Bar** to restore the switch manually.

Build with Xcode 27 for native touch controls on supported displays. On a touch display or Sidecar, tap to open, touch and hold for a secondary action where supported, and swipe to scroll. On macOS 27, the second row uses app icons. [Apple’s AppKit gesture guidance](https://developer.apple.com/documentation/appkit/gestures)
