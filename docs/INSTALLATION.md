# Installation

## Compatibility

| macOS | Release package | Runtime status |
|---|---|---|
| macOS 15 | Universal binary; deployment target 15.0 | Physical macOS 15 coverage is pending. |
| macOS 26 | Universal binary; deployment target 15.0 | See [native validation](NATIVE_VALIDATION.md) for the physical test matrix. |
| macOS 27 | Universal binary; deployment target 15.0 | Supported and verified in v1.6.0. OverflowBar uses per-app Menu Bar switches where available. [macOS 27 setup and recovery](../RELEASE_NOTES_MACOS27.md) |

The v1.6.3 release contains both Apple silicon (arm64) and Intel (x86_64) slices. Intel hardware was not available for physical testing.

## Install from GitHub

1. Download the OverflowBar DMG from the [latest stable release](https://github.com/EvanProgramming/OverflowBar/releases/latest).
2. Open the DMG and drag OverflowBar to Applications.
3. Open OverflowBar. On first launch, follow setup to enable Accessibility and choose icons. On macOS 15 and 26, you can also enable Screen Recording for live previews.

The current DMG is OverflowBar-1.6.3.dmg. Community builds are ad-hoc signed and are not notarized. Only download builds from the official release. If macOS blocks a trusted copy, follow Apple's [Open Anyway instructions](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac). See [Permissions](PERMISSIONS.md) before granting access.

## Install with Homebrew

The repository's third-party Cask provides an alternative:

    brew tap EvanProgramming/overflowbar https://github.com/EvanProgramming/OverflowBar.git
    brew install --cask EvanProgramming/overflowbar/overflowbar

See [Homebrew](HOMEBREW.md) for trust prompts and upgrades. Homebrew does not grant macOS privacy permissions.

## Update or roll back

Choose **Check for Updates…** in Settings. Sparkle verifies the update and asks before installation. The bundle identifier and your preferences stay the same, but the community build’s ad hoc signature changes. If macOS asks for approval again, follow [After replacing a local build](PERMISSIONS.md#after-replacing-a-local-build).

Sparkle does not downgrade. If you need to roll back, manually install the previous stable [v1.5.1 release](https://github.com/EvanProgramming/OverflowBar/releases/tag/v1.5.1).

## Uninstall

Quit OverflowBar first. Quitting reveals managed icons while retaining your saved selection. Then remove OverflowBar from Applications. Homebrew users can run:

    brew uninstall --cask overflowbar

Removing the app is sufficient to uninstall it. Do not delete preferences belonging to other apps.

## Related guides

[Permissions](PERMISSIONS.md) · [Homebrew](HOMEBREW.md) · [Using OverflowBar](USAGE.md) · [Troubleshooting](TROUBLESHOOTING.md) · [Release notes](../RELEASE_NOTES.md)
