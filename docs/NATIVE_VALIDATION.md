# Native-engine release gates

## Automated checks

Run macOS XCTest, Debug and universal Release builds, `scripts/check-native-engine.sh`, documentation checks and nested signature/package verification. Build the universal fixture with `bash scripts/build-native-fixture.sh`. The fixture has a native menu, custom popover, toggle, disappearing target and `--unresponsive` mode. Its real native actions increment `/private/tmp/overflowbar-native-fixture-state.json`.

Helper tests must demonstrate authenticated ad-hoc discovery, rejection of mismatched code, nonempty live native-window enumeration, separate capture service embedding and exactly-once completion. Policy tests cover ambiguous/cross-row matches, layout minimization, shared deadlines, payload/scale validation, migration and native-response observation. Imported circuit-breaker tests preserve upstream thresholds.

## Community build updates

Use two ad hoc builds with different code hashes. Replace the app in Applications, keeping the same bundle ID and user account. Test in a disposable account if you need to change privacy settings.

During the permission checks, look for the [floating guide](PERMISSIONS.md#accessibility) when System Settings opens from the first prompt and from **Open System Settings…**. If the app is missing, click **Replay example** and drag the large icon while the pointer is moving. The example should stop. Verify the entry appears in the correct System Settings list, then turn it on. Screen Recording uses the top list. With Reduce Motion on, expect a still illustration. In a system app picker, expect picker instructions.

1. On the first build, allow Accessibility and live previews on a supported Mac. Apply a layout, then make one more edit and close the editor without applying it.
2. Quit and replace the app. Confirm that setup stays out of the way when access still works. If macOS remembers only the earlier copy, cancel **Repair Access** once. Check that the saved choices and the other permission are intact. Confirm the repair, approve the switch in System Settings, and choose **Resume OverflowBar**. The saved layout should return with the last edit still pending.
3. Before granting Screen Recording to the new copy, open the second row and check that the icons are usable. On macOS 15 and 26, open **Settings → Permissions** and approve live previews. If macOS offers **Later**, choose it and verify that live status changes appear in the row with the same OverflowBar process ID. Switching previews off should immediately remove the captured images.
4. On a separate pass, choose **Quit & Reopen** if offered. Check that Permissions opens again and the draft survives. On macOS 27, verify app artwork and the appropriate [system permission flow](PERMISSIONS.md) instead.
5. Open a menu from the second row and leave it open through a refresh. The menu should remain usable until dismissed. Check that the originals hide again, and that **Restore Originals** keeps them visible until **Hide Originals** is chosen.
6. Try an icon that gives no visible response. Check that the original is reachable and another icon can open immediately if the first one stayed in place. If a delayed menu appears, verify that OverflowBar waits for it to close.

## Physical GUI matrix on macOS 15, 26, and 27

- Select actual native fixture and third-party icons; confirm originals disappear while protected system controls remain visible.
- On macOS 15 and 26, compare captured live previews in the second row with the original icons. On macOS 27, check app icons and verify that the per-app switches hide and restore the correct icons.
- Activate the native menu, popover, toggle, disappearing item and a real Electron tray item. Confirm the intended owner responds and no unrelated menu opens.
- Close native menus and confirm the original layout is restored. On macOS 27, check that temporarily revealed icons hide again after the menu closes. Uncertain states must remain accessible with an explanation.
- Exercise denied/regranted permissions, helper interruption/recycling, upgrade, relaunch, Safe Reset and quit.
- Exercise sleep/wake, new app launches, mixed-scale and negative/overlapping displays, notches, Spaces, fullscreen and menu-bar auto-hide.
- Require 100 complete panel/activation cycles, then a two-hour soak. Record real fixture action counters and resource samples. No hangs, stuck mouse state, growing caches or repeated repair loop are acceptable.

## Current evidence

OverflowBar 1.6.0 support on macOS 27 has been verified. The broader physical matrix above tracks additional hardware, app, display, and long-run testing. The v1.5.0 release report records its macOS 26.4 checks and the coverage gaps for that release. [v1.6.0 release notes](https://github.com/EvanProgramming/OverflowBar/releases/tag/v1.6.0) · [v1.5.0 release report](RELEASE_CHECKS_V1.5.md)
