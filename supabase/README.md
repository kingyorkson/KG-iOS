# StandbySync — Supabase

Project ref `gbwktktsjyxrnyudvrkq` · URL
`https://gbwktktsjyxrnyudvrkq.supabase.co` · Postgres 17.

Supabase is the meeting point between the phone and the TV, never a media proxy.
The phone writes groups, slots, packs and battery rows; the TV authenticates as
its own anonymous user and calls one read RPC.

```
Roku (anonymous auth)                     iPhone / iPad (anonymous today)
  register_device() -> 6-digit PIN
  device_state() every 10s  <──┐          pending_pairing_requests()
  claim_pairing_request() ─────┴────────► devices.owner_id, assigned_group_id
                                           standby_groups / grid_cells
                                           battery_reports, widget_packs
```

## Migrations

Append-only. Apply in order; never edit an applied file.

| file | purpose |
|---|---|
| `0001_init.sql` | profiles, devices, pairing codes, v1 groups/items/settings, RLS, storage |
| `0002_housekeeping.sql` | stale-device pruning helper |
| `0003_standbysync.sql` | v2 grid model, RPCs, battery, packs; drops v1 content tables |
| `0004_widget_pack_owner_default.sql` | `widget_packs.owner_id` defaults to `auth.uid()` |
| `0005_pairing_requests.sql` | live pairing request list and PIN-verified claim RPC |

Apply with the Management API (the CLI is not installed here):

```bash
set -a; . ./supabase/.env; set +a
python3 -c "import json;print(json.dumps({'query':open('supabase/migrations/0003_standbysync.sql').read()}))" \
 | curl -s -X POST "https://api.supabase.com/v1/projects/$SUPABASE_PROJECT_REF/database/query" \
     -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" \
     -H "Content-Type: application/json" --data-binary @-
```

## Tables in use

| table | purpose |
|---|---|
| `devices` | one row per TV or display; `auth_uid` is the TV's own identity, `owner_id` is the human who claimed it |
| `pairing_codes` | six-digit codes with a ten-minute TTL; **no direct access**, RPC only |
| `standby_groups` | a named layout: `cols`, `rows`, `gap`, `theme`, `sort_order` |
| `grid_cells` | one row per slot; `widget` is a resolved JSON widget (layers included) |
| `widget_packs` | imported or user-created pack definitions |
| `battery_reports` | one row per `(owner_id, label)`, upserted by the phone |
| `profiles` | account profile from `0001`; not used by v2 screens yet |
| `device_events` | v1 queue, retained but unused; `device_state()` is the contract |

`groups`, `group_items` and `device_settings` were dropped in `0003`.

### Grid semantics

- A visible cell has `anchor_id = null`.
- Merging picks the top-left cell as the anchor and sets its `span_w`/`span_h` to
  the rectangle. Absorbed cells keep their own `widget` and point at the anchor.
- Unmerging clears `anchor_id` and restores each absorbed cell exactly as it was.
- `grid_cells_slot_key (group_id, r, c)` prevents duplicate slots.

## RPC contract

All are `security definer` and validate ownership.

| call | caller | returns |
|---|---|---|
| `register_device(p_platform, p_name, p_model, p_serial, p_ip, p_firmware)` | TV | `device_id, code, expires_at, room_code`; rotates the code |
| `pending_pairing_requests()` | phone | unpaired Rokus seen in the last 2 minutes: `device_id, device_name, model, platform, room_code, lan_ip, first_seen, last_seen_at` |
| `claim_pairing_request(p_device, p_code)` | phone | same shape as `claim_pairing_code`; verifies the PIN belongs to that specific TV |
| `claim_pairing_code(p_code)` | phone | `device_id, device_name, platform, assigned_group_id, group_count` (legacy deep link) |
| `claim_device_by_serial(p_serial)` | phone | same shape; retained for older clients, not used by the current app |
| `device_state()` | TV | `{paired, device, group, cells, battery}` |
| `merge_cells(p_group, p_cells, p_widget)` | phone | void |
| `unmerge_cell(p_anchor, p_widget)` | phone | void |

`p_platform` ∈ `roku`, `airplay`, `tvos`, `web`.

`device_state()` updates `last_seen_at`, returns the assigned group with its
cells ordered by `(r, c)`, and includes only battery rows younger than two
minutes. Battery objects use the key `controller` for the controller type.

`pending_pairing_requests()` never exposes a pairing code. Pairing still needs the
six digits displayed on the TV, and `claim_pairing_request` checks the code is
for the device the phone tapped. That keeps the "request found" list safe to show
to any signed-in phone.

## Security model

- RLS is on for every public table. Owners see their own rows; a TV sees its own
  device row.
- `pairing_codes` has zero policies. It is only reachable through the definer
  RPCs.
- A paired TV can read its owner's group, cells and battery rows through
  `device_state()`; it cannot read other groups.
- `widget_packs`: owners read/write their own; unowned global packs are
  read-only to clients.
- Clients only ever receive `SUPABASE_PUBLISHABLE_KEY`. `SUPABASE_SECRET_KEY` and
  `SUPABASE_ACCESS_TOKEN` stay in `supabase/.env` (git-ignored, mode 600).

## Anonymous auth

`external_anonymous_users_enabled = true` so a Roku can authenticate before it
has an owner, and the phone can work without an Apple team yet. Default rate limit
is 30 sign-ups/hour/IP. The app's anonymous user is stored in
`UserDefaults` / Roku registry and refreshed with a refresh token.

## Verified on 2026-12-10

Live end-to-end run:

1. anonymous TV sign-up → `register_device` issued code `907076`;
2. phone claimed it → `assign_default_group` created 18 slots (6 × 3);
3. merged a 3 × 2 rectangle → `device_state` returned `paired:true`, 18 cells,
   13 visible / 5 hidden, `state_version 27`;
4. unmerged → slots 0 and 1 returned with their prior widgets;
5. a different user saw `[]` and `not your group`;
6. battery insert produced `{"level":78,…,"age":1}` in `device_state`;
7. pack insert under RLS with the owner default from `0004` succeeded, then the
   row was deleted.

All test rows and anonymous users were removed afterwards (counts back to zero).

## Cleanup

```sql
delete from public.battery_reports;
delete from public.grid_cells;
delete from public.standby_groups;
delete from public.devices;
delete from public.widget_packs where pack_key like 'user.%';
delete from auth.users where is_anonymous is true;
```

## Housekeeping

`prune_stale_devices()` from `0002` removes long-inactive, unowned devices. Any
scheduler can call it; it is not wired to `pg_cron` yet.
