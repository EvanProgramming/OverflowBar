# Architecture

OverflowBar keeps SwiftUI presentation, native state, and macOS services in separate layers. The app owns preferences and visible state; serialized native-engine work resolves and operates the real status items.

```mermaid
flowchart LR
    Setup["OverflowBar Setup"] --> Gate["OnboardingGate"]
    Gate --> Permissions["PermissionManager"]
    Permissions -->|Confirmed repair only| Reset["tccutil for this app and service"]
    Permissions -->|Check preview access| WorkerClient
    Gate --> Prefs["PreferencesStore"]
    Gate -->|Accessibility verified| UI["Layout editor, settings and panel"]
    UI --> Store["MenuBarItemStore"]
    Store --> Prefs["PreferencesStore"]
    Store --> Engine["NativeMenuBarEngine"]
    Engine --> WorkerClient["EngineWorkerClient"]
    Engine --> EventRelay["NativeEventRelay"]
    WorkerClient --> Discovery["Authenticated EngineWorker"]
    WorkerClient --> Capture["Authenticated CaptureWorker"]
    Discovery --> Shared["EngineShared identity and peer verification"]
    Capture --> Shared
    EventRelay --> MacOS["macOS Accessibility and WindowServer"]
    Discovery --> MacOS
    Capture --> MacOS
    Engine --> MacOS
```

## Identity and discovery

A selected item's persistent identity uses its originating application bundle and Accessibility identifier or name. Window IDs and process IDs are temporary handles, refreshed before native operations. On macOS 26, Control Center hosts many status-item windows; discovery attributes their source using the originating app's Accessibility extras, exact backing-window matches, and unique same-row geometric matches. Ambiguous items remain visible.

## Helpers and capture

The app runs authenticated discovery and capture XPC helpers. Discovery performs bounded status-item resolution and Accessibility activation. Capture performs ScreenCaptureKit and private SkyLight capture. Separate connections allow the capture helper to be recycled without interrupting layout work.

Each service checks the calling app's designated code-signing requirement before accepting a request. Requests and image payloads are bounded. Screen captures stay in memory. The capture worker has a bounded retry path; there is no unauthenticated fallback.

On macOS 15 and 26 the capture worker checks Screen Recording before reading any icon image. A separate, nonprompting XPC preflight lets the worker report an effective grant while the host still sees an earlier decision. The panel starts and stops preview refreshes when access or the local preference changes. The store rejects late results from a canceled capture and uses app artwork if an image is unavailable.

## Permission recovery

Setup completion is independent of the app version. Native setup records from 1.5.0 and later migrate once. A record of the last approved build helps choose the recovery action and never substitutes for a system access check. Permission loss pauses native operations until the user confirms they want to resume.

The app registers the running bundle with Launch Services before asking macOS for access. A user-confirmed repair rechecks the permission before resetting only `Accessibility` or `ScreenCapture` for `com.overflowbar.mac26.v6` with the system utility. A failed preflight connection cannot authorize a reset. If the host has already asked for Screen Recording, the authenticated capture worker makes the replacement request after repair. The macOS 27.3 system picker takes precedence, and there is no Screen Recording request on macOS 27.

## Layout and activation

Layout edits are ordered changes to the applied selection. Icon and app drafts are saved separately and never sent to the engine until Apply. Undo and Redo restore the order of the current draft. Apply and reset clear its undo history. Search filters the picker without changing the selection or hiding items in the preview.

The engine serializes discovery, layout application, activation, cancellation, and recovery. Incoming icons move against OverflowBar’s divider in display order. If a previously identified window loses its Accessibility identity during an animation, the store checks it again before changing the preview. The engine verifies the placement of every available selection before saving its order. Closing an app keeps its selection for when its icon returns.

Activation resolves the source again. For a hosted or Electron icon that advertises a primary Accessibility action, the worker verifies the app, window and item before pressing it. A timeout can mean the app is busy showing a menu, so OverflowBar checks the response without sending a second click. Other clicks use the native event relay. The panel ignores its own relayed mouse-down when deciding whether the user clicked outside.

OverflowBar checks for a menu, popover or status change. If the response is uncertain, the original stays accessible. The user can open another icon while waiting for a menu that never appeared, provided no icon was moved out of place. Automatic placement waits for an observed menu to close. Restoration uses saved neighbor identities.

## Lifecycle and limits

Preferences store selected item identities and the desired hidden state. The app distinguishes requested layout from realized macOS visibility. Quitting reveals the originals without deleting saved choices. The capture panel refreshes only while visible. Permission denial is shown explicitly.

On macOS 27, OverflowBar discovers icons through MenuBarAgent and uses the per-app Menu Bar switch in System Settings. It records switches before changing them so it can restore them on quit or on the next launch after an interruption. The authenticated worker runs click delivery on a dedicated serial queue and verifies the hit target before posting input. [macOS 27 support notes](../RELEASE_NOTES_MACOS27.md) · [Physical validation checklist](NATIVE_VALIDATION.md)

## Related guides

[Development](DEVELOPMENT.md) · [Permissions](PERMISSIONS.md) · [Native validation](NATIVE_VALIDATION.md) · [Third-party notices](../THIRD_PARTY_NOTICES.md)
