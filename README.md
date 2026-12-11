# StandbySync

Your layout, live on the big screen.

StandbySync pairs an iPhone or iPad with a Roku. You compose a grid of clocks,
battery readouts and your own widget packs on the phone; the TV renders the same
grid as a channel or as the system screensaver. Layouts sync through Supabase,
so the TV only needs plain HTTP and the phone can edit from anywhere.

```
                 ┌──────────────────────────────┐
   iPhone / iPad │  SwiftUI editor + AirPlay    │
                 │  external-display renderer   │
                 └──────────────┬───────────────┘
                                │ REST + RLS
                       ┌────────▼────────┐
                       │    Supabase     │  standby_groups · grid_cells
                       │  Postgres + RPC │  devices · battery_reports
                       └────────┬────────┘  widget_packs · pairing_codes
                                │ one device_state() poll
                 ┌──────────────▼───────────────┐
   Roku          │  channel + screensaver       │
                 │  SceneGraph renderer         │
                 └──────────────────────────────┘
```

## The four folders

| folder | what it is |
|---|---|
| `ios-app/` | SwiftUI app, Live Activity extension, external-display scene, XcodeGen spec |
| `roku-channel/` | One SceneGraph package that is both the home-screen channel and the system screensaver |
| `supabase/` | Append-only SQL migrations, project README, `.env.example` |
| `gh-pages/` | Marketing/install page, OTA manifest, sample `.standbypack` packs and format docs |

The repo intentionally has no other build folders. Everything else is source
inside those four.

## What it does

- **Grid editor** — 6 × 3 by default, pinch to zoom and pan, tap slots to select,
  merge a rectangle into one widget, unmerge to restore the widgets that were
  there before.
- **Groups** — a group is one layout. One group is assigned automatically to a
  new TV; with two or more, the app asks which group that TV should show.
- **Pairing requests** — the TV registers with Supabase and shows a six-digit PIN.
  The phone lists live requests from TVs that are waiting, then asks for that PIN
  before claiming the device. The PIN never leaves the TV except in what you type.
- **AirPlay external display** — the phone stays a zero-latency touch editor
  while the connected display renders the layout. Ask / Always allow / Never,
  with a local notification and a Live Activity carrying Accept and Deny.
- **Battery** — phone battery plus Bluetooth controller levels. The phone pings
  the Roku on the LAN before pushing; the TV hides readings older than two
  minutes. `standbysync://battery?level=87&label=iPhone` gives Shortcuts an
  exact 1% reading.
- **Widget packs** — `.standbypack` is layered JSON (rect, ellipse, line, text,
  image) with live placeholders. Tapping a pack opens the app, the in-app creator
  exports one, and the same layer format draws on the phone and the TV.

## Install

### Phone

The project is generated from `ios-app/project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
cd ios-app
xcodegen generate
open StandbySync.xcodeproj
```

Set your development team in Signing & Capabilities, then run on iOS 17 or later.
Local Network permission is required for Roku discovery and battery presence.
The default bundle id is `com.kingglance.standbysync`.

For an OTA install, sign an archive, upload `StandbySync.ipa` next to
`gh-pages/install.plist`, and serve the `gh-pages` folder.

### Roku

1. Enable developer mode: Home ×3, Up, Rewind ×2, Fast Forward ×2.
2. Download the ready-made package from the Pages site, or zip the **contents** of
   `roku-channel/` so `manifest` is at the zip root.
3. Upload it in the Roku developer dashboard.
4. Open the channel once; it registers and shows a six-digit PIN. Add it from the
   phone, then set it as the screensaver in Settings › Screensaver.

### Cloud

Apply the migrations in `supabase/migrations/` in order. See
`supabase/README.md` for the Management API command and the RPC contract. Enable
anonymous sign-ins, then put the publishable URL/key into
`ios-app/StandbySync/API.swift` and `roku-channel/source/config.brs` if you use
your own project.

### Web and CI

`.github/workflows/ios.yml` builds the app on a macOS runner, packages
`StandbySync.ipa`, uploads it as a workflow artifact, then deploys
`gh-pages/` plus the IPA to GitHub Pages:

**https://kingyorkson.github.io/KG-iOS/** · IPA:
**https://kingyorkson.github.io/KG-iOS/StandbySync.ipa**

Pages is configured to deploy from GitHub Actions, not from a branch. Trigger a
build by pushing to `main` or running the **iOS and Pages** workflow manually.
The CI IPA is unsigned — re-sign it with AltStore, Sideloadly or Xcode before
installing. `gh-pages/install.plist` is kept for a signed build.

The workflow needs no secrets for the unsigned build. It uses the standard
`macos-15` runner, Homebrew's XcodeGen and `xcodebuild` with code signing
disabled.

## Status

Verified live on 2026-12-10 against the project in `supabase/README.md`:
register → code → claim → 18 slots → merge → `device_state` → unmerge restores
the prior slot widgets → battery presence. The backend was then cleaned.

The site and the CI build are live at https://kingyorkson.github.io/KG-iOS/.
The `iOS and Pages` workflow builds an unsigned
[`StandbySync.ipa`](https://kingyorkson.github.io/KG-iOS/StandbySync.ipa)
(`com.kingglance.standbysync` 1.0.0, iOS 17+, iPhone + iPad, with the widget
extension embedded) on every push to `main` and deploys it next to the site.
The IPA is unsigned, so re-sign it before installing.

Not verified on hardware yet: Roku screensaver launch argument and key-exit
behavior, AirPlay external-display rendering, and Live Activities. Those need a
Mac, a signing team and a Roku.

## Security

- Only the public schema, RLS policies and `security definer` RPCs are reachable
  from clients. The publishable key is safe to ship.
- `supabase/.env` holds the secret key and the `sbp_` management token. It is
  git-ignored and never shipped.
- A TV can only read its assigned group, its own device row, and battery rows
  belonging to its owner. A phone sees only its own data.
- No analytics, no ads, no third-party SDKs.

## Not in v1

iCloud sync, watchOS, email magic links and Sign in with Apple. The models and
schema are shaped so those can be added without changing the grid or pack
formats.
