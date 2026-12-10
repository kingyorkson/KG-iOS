# King Glance — Supabase

Project ref: `gbwktktsjyxrnyudvrkq` · URL: `https://gbwktktsjyxrnyudvrkq.supabase.co`

## Keys

`Supabase/.env` (gitignored, chmod 600) holds all four. Only
`SUPABASE_PUBLISHABLE_KEY` may ever appear inside the iOS or Roku app.
The secret key and the `sbp_` access token are server-side only.

## Shape of the system

Pairing happens on the LAN; everything after that is cloud state.

```
Roku (anon auth user)                 iPhone (user account)
      |                                      |
      | 1. register_device()  -> 6-digit code on screen
      |                                      |
      | 2.  claim_pairing_code(code)  <-------+
      |    devices.owner_id = <user>
      |                                      |
      | 3. device_heartbeat() every ~5s       | edits groups / settings
      |    <- state_version, settings, group  | (any network)
```

`devices.state_version` is bumped by triggers on `groups`, `group_items` and
`device_settings`. The Roku polls the cheap heartbeat, sees a new version, and
re-renders. No WebSockets needed on the TV.

## Tables

| table | purpose |
|---|---|
| `profiles` | one row per account user (auto-created on signup) |
| `devices` | one row per TV; `auth_uid` = the TV's own identity, `owner_id` = human |
| `pairing_codes` | 6-digit codes, 10 min TTL, **zero direct access** (RPC only) |
| `groups` | a named playlist/collection you show on a TV |
| `group_items` | ordered items: `photo`, `video`, `web`, `clock`, `quote` |
| `device_settings` | active group, standby behaviour, brightness, schedule |
| `device_events` | command/notice queue the TV drains (optional, not used yet) |

Storage bucket `media` (private). Objects live under `<owner-uid>/...`; the owner
can read/write, and a **paired TV can read its owner's folder**.

## RPC contract

| call | who | returns |
|---|---|---|
| `register_device(p_platform, p_name, p_model, p_serial, p_ip, p_firmware)` | TV | `device_id, code, expires_at` |
| `claim_pairing_code(p_code)` | phone | `device_id, device_name, platform` |
| `device_heartbeat()` | TV | `{paired, device_id, state_version, settings, state:{group, items}}` |

`p_platform` ∈ `roku · airplay · tvos · web`. Re-claiming an already-claimed code
is idempotent for the same user and rejected for anyone else.

## Migrations

Applied with the Management API (`supabase db push` needs the CLI, which isn't
installed here). Pattern used:

```bash
python3 -c "import json;print(json.dumps({'query':open('migrations/0001_init.sql').read()}))" \
 | curl -s -X POST "https://api.supabase.com/v1/projects/gbwktktsjyxrnyudvrkq/database/query" \
     -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" \
     -H "Content-Type: application/json" --data-binary @-
```

Migrations are plain SQL and ordered — `0001_init`, `0002_housekeeping`.
Never edit an applied migration; add the next number.

## Verified on 2026-12-10

Real end-to-end run against the live project: anonymous TV signup → register →
code issued → phone claimed → group + 2 items + settings written → TV heartbeat
returned `paired:true`, the group name, both items and brightness → state_version
incremented on every content change → a different account could not claim the
code and saw zero rows. Test users and rows were then deleted.

## Anonymous sign-ins

`external_anonymous_users_enabled = true` — required so a Roku can authenticate
before it has an owner. Rate limit is 30/hr per IP by default.
