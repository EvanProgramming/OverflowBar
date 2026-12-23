# Native-engine release gates

## Automated checks

Run macOS XCTest, Debug and universal Release builds, `scripts/check-native-engine.sh`, documentation checks and nested signature/package verification. Build the universal fixture with `bash scripts/build-native-fixture.sh`. The fixture has a native menu, custom popover, toggle, disappearing target and `--unresponsive` mode. Its real native actions increment `/private/tmp/overflowbar-native-fixture-state.json`.

Helper tests must demonstrate authenticated ad-hoc discovery, rejection of mismatched code, nonempty live native-window enumeration, separate capture service embedding and exactly-once completion. Policy tests cover ambiguous/cross-row matches, layout minimization, shared deadlines, payload/scale validation, migration and native-response observation. Imported circuit-breaker tests preserve upstream thresholds.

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
