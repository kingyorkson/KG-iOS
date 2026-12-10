# King Glance — Roku

The screen. BrightScript / SceneGraph app that registers itself, shows a pairing
code, then polls `device_heartbeat()` and renders whatever group the phone has
assigned.

**Build requirement:** zip the folder and side-load it via the Roku developer
dashboard (`http://<roku-ip>` with dev mode enabled). No toolchain needed on this
machine.

Planned pieces:

- `manifest` + `source/` + `components/` — standard SceneGraph layout
- Anonymous Supabase sign-in on launch, stored so the device keeps its identity
- `register_device` → full-screen pairing code
- `device_heartbeat` poll (~5s) with `state_version` short-circuit
- Renderer for `photo`, `video`, `web`, `clock`, `quote` items
- Local ECP responder so iPhones can discover it on the LAN

Nothing here yet — same blocker: what standby shows.
