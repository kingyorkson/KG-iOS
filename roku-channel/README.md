# StandbySync — Roku

One sideloaded package, two jobs:

- the **StandbySync channel** — pairing screen, then the assigned group.
- the **system screensaver** — the same renderer with no chrome, no video and no
  audio. Any remote key exits.

Both read the same registry section, so identity and cached state survive a
reboot and are shared between the two launch modes.

## Layout

```
manifest                      title, screensaver_title, icons, fhd UI
source/
  main.brs                    mode detection, screen loop, screensaver exit
  config.brs                  Supabase URL + publishable key, app version
  api.brs                     anon auth, register_device, device_state, ECP serial
  net.brs                     roUrlTransfer JSON helper
  store.brs                   roRegistrySection wrapper
  util.brs                    clock, placeholders, colours, formatters
components/
  ApiTask.xml/.brs            background network task
  MainScene.xml/.brs          renderer, poller, pair screen, battery, key exit
images/
  icon_hd.png, icon_sd.png
```

No web server, no WebSockets, no JS runtime. Everything is `roUrlTransfer` on a
background Task plus SceneGraph nodes.

## Sideload

1. On the Roku: Home ×3, Up, Rewind ×2, Fast Forward ×2, note the IP and set a
   developer password.
2. Zip the **contents** of this folder, not the folder itself, so `manifest` is
   at the zip root.
3. Open `http://<roku-ip>` and upload the zip in the developer dashboard.
4. Launch StandbySync once. The TV registers anonymously with Supabase and shows
   either its group or a pairing code.
5. Settings › Screensaver › StandbySync (or Home › Settings › Theme ›
   Screensaver).

`manifest` sets `ui_resolutions=fhd` and both `title` and `screensaver_title`, so
a single package appears in the channel grid and the screensaver picker.

## Launch modes

`main.brs` selects the mode:

```brightscript
if args.screensaver <> invalid then mode = "screensaver"
else if args.mode <> invalid then mode = args.mode
```

The screensaver renders the group (or a quiet clock when nothing is paired),
hides the status line, and exits on any key through `MainScene.onKeyEvent` →
`exitRequested` → the main screen loop.

## Pairing and sync

1. `register_device(p_platform:"roku", p_name, p_model, p_serial, p_firmware)` —
   creates or refreshes this TV's row, rotates its six-digit code and returns the
   shared room code.
2. The phone discovers the TV on the LAN by reading
   `http://<roku-ip>:8060/query/device-info`, then calls
   `claim_device_by_serial(p_serial)` (or `claim_pairing_code` from the screen).
3. The TV polls `device_state()` every 10 seconds. The RPC updates `last_seen_at`
   and returns `{paired, device, group, cells, battery}` in one shot.

`device_state()` also hides battery rows older than two minutes, so the TV never
shows a stale phone reading.

The serial is read from the Roku's own ECP endpoint on its LAN IP (via
`roDeviceInfo.GetIPAddrs()`), falling back to `GetChannelClientId()`. One-tap
pairing needs the LAN serial to match what the phone reads.

While a code is live the TV only polls, so the digits on screen are stable. The
poller re-registers after a network failure or shortly before the ten-minute code
expiry; that rotates the code and redraws it.

## Renderer

- 1080p coordinates, 48 px padding, cell gap from the group (`gap`, default 12).
- Channel mode reserves 90 px at the bottom for status; screensaver uses the full
  height.
- Visible cells have `anchor_id = null`. A merged anchor spans `span_w × span_h`;
  absorbed cells keep their own widget and point at the anchor, so unmerge is
  lossless.
- Pack layers draw in array order: rect/ellipse/line, text, image (Poster).
- Placeholders update once a second: `{{time…}}`, `{{date…}}`,
  `{{battery.list}}`, `{{battery.phone}}`, `{{group.name}}`, `{{label}}`.
- The battery widget is a native layout inside its slot, not a pack layer.

## Registry keys

Section `standbysync`:

| key | meaning |
|---|---|
| `token`, `refresh`, `token_exp` | anonymous Supabase session |
| `serial` | last reported serial |
| `last_state` | last `device_state()` JSON, rendered before the first network reply |

`last_state` is what removes the blank loading screen on a screensaver launch.

## Hardware checks still needed

- Roku OS behavior when the package is launched as the screensaver (`args`) and
  whether a key reaches `onKeyEvent` before the system dismisses it.
- ECP `serial-number` availability from the device's own LAN IP on every model.
- 720p panels with `ui_resolutions=fhd`.
