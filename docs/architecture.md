# Paper architecture

Paper is an Apple Silicon macOS menu-bar app. SwiftPM separates policy from Apple system integrations: `PaperCore` contains value types and decisions; the `Paper` executable owns AppKit, SwiftUI, persistence, and platform adapters.

## Follow a setting

1. A menu action, Settings control, or App Intent calls `PaperState`.
2. `PaperState` updates typed settings, normalizes selections, and persists local state. Visibility decisions use the policy types in `PaperCore`.
3. `OverlayController` observes state and system events, then decides which connected displays need a window. Closely spaced state changes are coalesced.
4. Each eligible display receives a nonactivating, click-through `PaperOverlayWindow`. A cached Deckle texture tile supplies its layer; window alpha supplies intensity.

Manual off and display exclusions always win. Saved looks and automatic appearance changes do not bypass snooze, presentation pause, schedules, or power rules. Check the policy and its tests before changing precedence.

## Source map

| Area | Main source | Responsibility |
| --- | --- | --- |
| App lifecycle | `Sources/Paper/PaperApp.swift` | Menu bar, settings presentation, application lifecycle |
| State and commands | `Sources/Paper/PaperState.swift` | Settings, appearance selection, imports, persistence, common command entry points |
| Pure policy | `Sources/PaperCore/` | Visibility rules, schedules, solar times, looks, shortcuts and library models |
| Overlay windows | `Sources/Paper/OverlayController.swift` | Display lifecycle, window configuration, texture placement |
| System adapters | `SystemEnvironment.swift`, `SystemOverviewMonitor.swift`, `ExcludedPanelMonitor.swift` | Power/app changes and bounded public window-metadata checks |
| Settings UI | `PaperView.swift`, `ScheduleControls.swift`, `LibraryControls.swift`, `WorkflowControls.swift` | User-facing configuration |
| Automation | `PaperIntents.swift`, `GlobalShortcut.swift` | Native Shortcuts actions and registered hotkeys |
| Imports and backup | `BoundedJSONFile.swift`, `PaperArchive.swift` | Bounded reads, validation and atomic library merges |
| Diagnostics | `PaperDiagnostics.swift` | Paper's filtered report contract and shared support adapter |
| One-instance rule | `SingleInstance.swift` | One running instance per user and reopening Settings |

Paths without a directory in the table are under `Sources/Paper/`.

## Rendering and provenance

Paper retains Deckle's pinned `TexturePreset.swift` and `TextureRenderer.swift` unchanged. `CustomPaper.swift` contains the model and conversion portion extracted from Deckle's `PaperMill.swift`. The renderer produces reusable tiles rather than a screen-sized image on every refresh. It supports legacy, spectral, spectral-plus and spectral-fiber recipes. The field, grain and composite caches each hold two entries, enough for a single look at two backing scales. Revisiting an evicted texture regenerates its tile.

PaperCore’s `GrainSize` defines the four accepted scales. The picker, settings normalization and archive validation all use it. The matte range is 0–1. Older settings and looks default to zero. The first saved look with 4× grain or nonzero matte uses the same version 2 collection as extended recipes. See [backup compatibility](recipes.md#moving-between-versions).

`PaperState.adjustments` reads the effective look once for both the sample and overlay. Size changes the grain field. Strength changes grain opacity. Matte changes only the tint composite and reuses the grain tile. Intensity controls final opacity. Include the display scale in the preview task identity so a move between displays requests the right tile.

The built-in catalog comes directly from Deckle. Paper places its default Soft Wove first instead of maintaining a separate subset of texture IDs. Per-display overrides change effective intensity independently of the selected look.

Read [third-party notices](../THIRD_PARTY_NOTICES.md) and [the vendor manifest](vendor-sources.json) for exact revisions, hashes and retained licenses. Importing a recipe changes its local identity while preserving its rendering seed; see [recipes](recipes.md).

## System behavior

Overlay windows do not accept focus or intercept input. Paper uses public window metadata for exclusions and Mission Control; it does not capture screen contents, inspect window titles, install event taps, or change display gamma. Visibility monitors stop when the overlay is ineligible.

App activation, display changes, sleep/wake and session changes feed narrow adapters. Fixed-time scheduling uses boundary timers and time-change notifications. Solar scheduling resolves an explicitly entered city through Apple's geocoder and computes approximate solar times locally.

`PaperCore` tests cover policy. They cannot prove behavior with every real fullscreen app, monitor, OS release, or capture provider. [Testing](testing.md) separates those acceptance conditions.

## Local state and services

Settings use the `xyz.dustwave.paper` preferences domain. The paper collection stores recipes and their library references together. The first write requiring Deckle 2.0 data saves the entire collection to `collection.v2`, leaving the previous `collection.v1` or legacy keys available to older builds. Later writes stay on v2, even after removing the last v4 recipe. The new build reads v2 first. It never merges separate downgrade edits automatically. Exported archives choose the lowest compatible version based on their current contents. Invalid or over-capacity library merges leave the existing collection unchanged; unreadable settings are retained for recovery and leave the overlay off.

Desk profiles, app assignments, shortcut bindings and other device-specific settings are local. Library exports include custom papers, favorites and saved looks, not every preference.

The pinned Dust Wave Platform desktop package supplies Sparkle update integration and reviewed diagnostics mechanics. Paper retains its own report schema and submission destination. There is no speech or AI runtime in the app. See [privacy](privacy.md), [desktop integration](SHARED_DESKTOP_MIGRATION.md), and [release workflow](releasing.md).

## Changing the code

Keep new policy testable in `PaperCore` and Apple APIs in narrow adapters. Reuse the commands in `PaperState` so menu controls, Settings, hotkeys and App Intents agree. Preserve pinned vendor sources and their provenance. Follow [Contributing](../CONTRIBUTING.md) for the exact checks.
