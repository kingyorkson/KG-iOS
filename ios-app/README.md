# StandbySync — iOS

The editor and the second screen. SwiftUI, iOS 17+, iPhone and iPad. The phone
owns the layout; the TV owns the render.

## Build

Authored on Linux, so there is no `.xcodeproj` checked in. Generate it on a Mac:

```bash
brew install xcodegen   # once
cd ios-app
xcodegen generate
open StandbySync.xcodeproj
```

Then choose a development team in **Signing & Capabilities** and run on a device
(iOS 17+). The default bundle id is `com.kingglance.standbysync`; the widget
extension is `com.kingglance.standbysync.widgets`.

Two targets come from `project.yml`:

| target | contents |
|---|---|
| `StandbySync` | app, `StandbySync/`, plus the shared Live Activity attributes |
| `StandbySyncWidgets` | `StandbySyncWidgets/`, the Live Activity UI and intents |

No third-party dependencies. Supabase is reached with `URLSession` in
`API.swift`; packs are `Codable`; the board is plain SwiftUI.

## Where things live

```
StandbySync/
  StandbySyncApp.swift      app entry, URL routing
  AppDelegate.swift         notification category, screen connect/disconnect
  AppStore.swift            single source of truth
  API.swift                 anonymous auth + PostgREST + RPC
  Models.swift              group, grid, device, battery, pack models
  Theme.swift               palette and {{placeholder}} resolution
  BuiltinPacks.swift        clock, battery, signature
  BatteryService.swift      phone + GameController batteries
  RokuDiscovery.swift       LAN scan of ECP :8060, serial parsing
  AirPlayPrompt.swift       notification + Live Activity prompt
  ExternalSceneDelegate.swift
  Display/
    StandbyBoard.swift      shared board + external display view
    BoardLayout.swift       slot geometry shared with the Roku proportions
    WidgetCanvas.swift      pack layer renderer
  Screens/
    RootView.swift          tabs + error alert + toast
    HomeView.swift          active group preview and stats
    GroupsView.swift        create / select / delete groups
    EditorView.swift        select, merge, unmerge, fill, clear, zoom, pan
    WidgetPickerView.swift  pick a widget, optional label
    DevicesView.swift       paired TVs, assignment, add device, group prompt
    SettingsView.swift      external display, groups, battery, about
    PacksView.swift         library, import, preview
    PackCreatorView.swift   layer editor, save, share .standbypack
StandbySyncWidgets/
  StandbyActivityAttributes.swift   shared attributes + Accept/Deny intents
  StandbySyncWidgets.swift          Lock Screen and Dynamic Island UI
```

## External display

`Info.plist` declares the external-display scene role, so an AirPlay or HDMI
display gets a render-only window while the phone remains interactive.

The setting is **Settings › External display**:

- **Ask** — a local notification and a Live Activity ask first. Accept shows
  Standby Mode; Deny leaves the display on its normal content.
- **Always allow** — the layout appears as soon as the display connects.
- **Never** — the external window stays black.

Live Activities need `NSSupportsLiveActivities` (present) and permission at
runtime. If they are unavailable, the notification still carries Accept/Deny.

## Battery

`BatteryService` samples `UIDevice` plus any `GCController` battery and pushes
only after `RokuDiscovery.isReachable` confirms a paired TV answers at
`http://<ip>:8060/query/device-info`. The loop runs every 30 seconds while the app
is alive; the TV drops rows older than two minutes.

For an exact reading (iOS otherwise rounds to 5%), use Shortcuts to open:

```
standbysync://battery?level=87&label=iPhone
```

Optional `kind` is `phone`, `tablet` or `controller`.

## Packs

`.standbypack` is registered as an imported UTI conforming to `public.json`, and
the app declares a document type so tapping a pack opens StandbySync. The same
`PackDefinition` is decoded from disk, stored in `widget_packs.definition`, and
rendered by `WidgetCanvas`. See `gh-pages/packs/format.html`.

The creator exports to a temporary file and shares it with `ShareLink`; the
built-in packs are ordinary packs, not special cases.

## AirPlay / Live Activity caveats

- External-display support and Live Activities need a real device; the simulator
  does not reproduce the AirPlay display path.
- `standbyAcceptExternal` / `standbyDenyExternal` are posted by the intents and
  observed by `AppDelegate`; the in-app buttons use `AppStore` directly.
- Anonymous auth is used today. Email magic links and Sign in with Apple need a
  developer team, a sender and an Apple provider key; the API layer is ready for
  them.
