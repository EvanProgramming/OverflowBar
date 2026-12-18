# Architecture

OverflowBar keeps SwiftUI presentation, native state, and macOS services in separate layers. The app owns preferences and visible state; serialized native-engine work resolves and operates the real status items.

```mermaid
flowchart LR
    Setup["OverflowBar Setup"] --> Gate["OnboardingGate"]
    Gate --> Permissions["PermissionManager"]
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

## Layout and activation

The engine serializes discovery, layout application, activation, cancellation, and recovery. It plans placement against a current native snapshot, fixes the divider, and applies a shared deadline. Each move checks fresh endpoints and settled placement. Cancellation and failure release input state; only verified placement is persisted.

Activation resolves its source again, delivers a supported Accessibility press or scoped native event, and verifies an observable menu, popover, or status-item change. If the result is uncertain, the item stays accessible. Restoration uses saved neighbor identities only after the engine observes the native interface close.

## Lifecycle and limits

Preferences store selected item identities and the desired hidden state. The app distinguishes requested layout from realized macOS visibility. Quitting reveals the originals without deleting saved choices. The capture panel refreshes only while visible. Permission denial is shown explicitly.

On macOS 27, OverflowBar discovers icons through MenuBarAgent and uses the per-app Menu Bar switch in System Settings. It records switches before changing them so it can restore them on quit or on the next launch after an interruption. The authenticated worker runs click delivery on a dedicated serial queue and verifies the hit target before posting input. [macOS 27 support notes](../RELEASE_NOTES_MACOS27.md) · [Physical validation checklist](NATIVE_VALIDATION.md)

## Related guides

[Development](DEVELOPMENT.md) · [Permissions](PERMISSIONS.md) · [Native validation](NATIVE_VALIDATION.md) · [Third-party notices](../THIRD_PARTY_NOTICES.md)
