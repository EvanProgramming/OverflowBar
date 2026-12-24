# Privacy

OverflowBar processes menu-bar layout and item captures locally. It does not send screen captures, menu contents, or layout selections to a server.

## Permissions and local processing

Accessibility identifies menu-bar controls and supports arrangement and activation. Native menu-bar operations can post mouse events and temporarily move and restore the pointer. Operations are bounded, cancellable, and cleaned up after failure.

On macOS 15 and 26, Screen & System Audio Recording enables point-in-time captures of selected status-item windows. On macOS 27, the second row uses app icons. Captures stay in bounded memory, are not uploaded, and are not kept as screenshot history. The recyclable capture helper contains the system's private-capture leak.

Permission denial is shown in setup and settings. Unknown controls are not guessed or clicked. The app uses private macOS APIs to support off-screen menu-bar windows; operating-system changes can affect compatibility.

## Christmas card

The Christmas card uses your Mac’s local date. OverflowBar saves the year the card finished opening on this Mac so it can play automatically once each Christmas. The illustration and animations are bundled with the app.

## Year in Review

OverflowBar counts successful second-row icon opens on this Mac. It saves monthly totals, the first and most recent active days, the number of days used and streak lengths. It also counts opens by app identifier by default. The recap uses local app names and artwork. These statistics exclude screenshots, menu titles and individual event logs. OverflowBar never uploads them.

In **Settings → Year in Review**, turn off **Include favorite apps** to delete per-app counts and stop collecting them. **Clear Statistics…** deletes all saved recap totals. New counts begin with the next successful open. OverflowBar keeps the previous year’s totals through January and removes them the next time it checks the recap or records activity.

## Optional GitHub link

OverflowBar offers **Star on GitHub** after seven active days. Closing the first invitation or choosing **Maybe Later** allows one reminder after fourteen more active days. The annual recap has its own star button. Opening the repository from either button ends standalone requests. OverflowBar never checks your GitHub account or stars a project for you.

Invitation history stays separate from the recap so clearing statistics won’t restart requests. It includes which invitation is due, progress toward it, the last day counted and when the annual invitation appeared. Clicking the link opens the project in your browser without sending usage statistics.

## Network access

Sparkle contacts the configured GitHub release feed to check for signed updates. The updater asks before installing. OverflowBar does not send captures or item choices with these checks.

## Signing and permission changes

Community builds are ad-hoc signed. Replacing a local build can require permission reauthorization. Remove only OverflowBar's stale permission entry; leave other applications' grants unchanged.

See [Permissions](docs/PERMISSIONS.md) for purpose, denial, and recovery details.

## Related guides

[Permissions](docs/PERMISSIONS.md) · [Installation](docs/INSTALLATION.md) · [Troubleshooting](docs/TROUBLESHOOTING.md)
