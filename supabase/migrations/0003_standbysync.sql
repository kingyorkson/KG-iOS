-- StandbySync (King Glance) — 0003
-- Replaces the v1 "groups / group_items" content model with a slot grid that
-- supports cell merging, plus battery presence and downloadable widget packs.

-- ------------------------------------------------------------------ retire v1

drop function if exists public.device_heartbeat() cascade;
drop function if exists public.bump_device_state() cascade;
drop function if exists public.bump_items_state() cascade;
drop function if exists public.bump_own_device_state() cascade;

drop table if exists public.group_items cascade;
drop table if exists public.device_settings cascade;
drop table if exists public.groups cascade;

drop function if exists public.register_device(text, text, text, text, text, text) cascade;
drop function if exists public.claim_pairing_code(text) cascade;

-- ------------------------------------------------------------------ devices

alter table public.devices
  add column if not exists assigned_group_id uuid,
  add column if not exists standby_behavior text not null default 'ask'
      check (standby_behavior in ('ask', 'allow', 'deny')),
  add column if not exists brightness int not null default 80
      check (brightness between 0 and 100),
  add column if not exists room_code text;

create unique index if not exists devices_room_code_key
  on public.devices (room_code) where room_code is not null;

-- ------------------------------------------------------------------ groups

create table public.standby_groups (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name        text not null,
  cols        int  not null default 6 check (cols between 1 and 24),
  rows        int  not null default 3 check (rows between 1 and 24),
  gap         int  not null default 12 check (gap between 0 and 96),
  theme       jsonb not null default '{}'::jsonb,
  sort_order  int  not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index standby_groups_owner_idx on public.standby_groups (owner_id, sort_order);

create trigger standby_groups_touch before update on public.standby_groups
  for each row execute function public.touch_updated_at();

-- A factory reset gives the TV a brand-new identity but the same serial, so
-- serials cannot be unique. One-tap pairing picks the freshest unpaired match.
alter table public.devices drop constraint if exists devices_serial_key;

alter table public.devices drop constraint if exists devices_assigned_group_fk;
alter table public.devices
  add constraint devices_assigned_group_fk
  foreign key (assigned_group_id) references public.standby_groups(id) on delete set null;

-- ------------------------------------------------------------------ grid slots
-- A visible slot has anchor_id = null. When slots merge, the top-left slot
-- becomes the anchor (span_w/span_h = bounding box) and the absorbed slots keep
-- their own widget but point at the anchor, so unmerging restores them exactly.

create table public.grid_cells (
  id          uuid primary key default gen_random_uuid(),
  group_id    uuid not null references public.standby_groups(id) on delete cascade,
  r           int  not null check (r >= 0),
  c           int  not null check (c >= 0),
  widget      jsonb,
  span_w      int  not null default 1 check (span_w between 1 and 24),
  span_h      int  not null default 1 check (span_h between 1 and 24),
  anchor_id   uuid references public.grid_cells(id) on delete cascade,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint grid_cells_slot_key unique (group_id, r, c)
);

create index grid_cells_group_idx on public.grid_cells (group_id, r, c);
create index grid_cells_anchor_idx on public.grid_cells (anchor_id) where anchor_id is not null;

create trigger grid_cells_touch before update on public.grid_cells
  for each row execute function public.touch_updated_at();

-- ------------------------------------------------------------------ widget packs

create table public.widget_packs (
  id           uuid primary key default gen_random_uuid(),
  owner_id     uuid references auth.users(id) on delete cascade,
  pack_key     text not null,
  name         text not null,
  version      text not null default '1.0.0',
  author       text,
  description  text,
  definition   jsonb not null,
  source_url   text,
  installed_at timestamptz not null default now()
);

create unique index widget_packs_owner_key on public.widget_packs (owner_id, pack_key)
  where owner_id is not null;
create unique index widget_packs_global_key on public.widget_packs (pack_key)
  where owner_id is null;

-- ------------------------------------------------------------------ battery

create table public.battery_reports (
  id              uuid primary key default gen_random_uuid(),
  owner_id        uuid not null default auth.uid() references auth.users(id) on delete cascade,
  label           text not null,
  kind            text not null default 'phone' check (kind in ('phone', 'tablet', 'controller')),
  controller_type text,
  level           smallint not null check (level between 0 and 100),
  charging        boolean not null default false,
  reported_at     timestamptz not null default now(),
  constraint battery_reports_label_key unique (owner_id, label)
);

-- ------------------------------------------------------------------ version bumps

create or replace function public.bump_owner_devices()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  v_owner := coalesce(new.owner_id, old.owner_id);
  update public.devices d
     set state_version = d.state_version + 1
   where d.owner_id = v_owner;
  return null;
end $$;

create or replace function public.bump_group_devices()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  select g.owner_id into v_owner
    from public.standby_groups g
   where g.id = coalesce(new.group_id, old.group_id);
  update public.devices d
     set state_version = d.state_version + 1
   where d.owner_id = v_owner;
  return null;
end $$;

create trigger standby_groups_bump after insert or update or delete on public.standby_groups
  for each row execute function public.bump_owner_devices();

create trigger grid_cells_bump after insert or update or delete on public.grid_cells
  for each row execute function public.bump_group_devices();

-- ------------------------------------------------------------------ RLS

alter table public.standby_groups  enable row level security;
alter table public.grid_cells      enable row level security;
alter table public.widget_packs    enable row level security;
alter table public.battery_reports enable row level security;

create policy standby_groups_owner on public.standby_groups for all
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy grid_cells_owner on public.grid_cells for all
  using (exists (select 1 from public.standby_groups g where g.id = group_id and g.owner_id = auth.uid()))
  with check (exists (select 1 from public.standby_groups g where g.id = group_id and g.owner_id = auth.uid()));

create policy widget_packs_read on public.widget_packs for select
  using (owner_id is null or owner_id = auth.uid());
create policy widget_packs_write on public.widget_packs for all
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy battery_reports_owner on public.battery_reports for all
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- Devices may read their owner's battery rows directly (the Roku also gets them
-- bundled inside device_state()).
create policy battery_reports_device_read on public.battery_reports for select
  using (exists (
    select 1 from public.devices d
     where d.auth_uid = auth.uid() and d.owner_id = battery_reports.owner_id
  ));

-- ------------------------------------------------------------------ helpers

create or replace function public.new_room_code()
returns text language plpgsql volatile as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v text := '';
  i int;
begin
  for i in 1..6 loop
    v := v || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
  end loop;
  return v;
end $$;

-- Shared assignment logic: one group => assign silently, many => let the app ask.
create or replace function public.assign_default_group(p_owner uuid, p_device uuid)
returns int language plpgsql security definer set search_path = public as $$
declare v_count int; v_group uuid;
begin
  select count(*) into v_count from public.standby_groups where owner_id = p_owner;
  if v_count = 1 then
    select id into v_group from public.standby_groups where owner_id = p_owner;
    update public.devices set assigned_group_id = v_group where id = p_device;
  end if;
  return v_count;
end $$;

-- ------------------------------------------------------------------ pairing

create or replace function public.register_device(
  p_platform text,
  p_name     text,
  p_model    text default null,
  p_serial   text default null,
  p_ip       text default null,
  p_firmware text default null
) returns table (device_id uuid, code text, expires_at timestamptz, room_code text)
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_device uuid;
  v_code text;
  v_room text := public.new_room_code();
  v_try int := 0;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if p_platform not in ('roku', 'airplay', 'tvos', 'web') then
    raise exception 'unsupported platform %', p_platform;
  end if;

  insert into public.devices (owner_id, auth_uid, platform, name, model, serial, lan_ip, firmware,
                              last_seen_at, room_code)
  values (null, v_uid, p_platform, p_name, p_model, p_serial, p_ip::inet, p_firmware, now(),
          v_room)
  on conflict (auth_uid) do update set
    name         = excluded.name,
    model        = coalesce(excluded.model, public.devices.model),
    serial       = coalesce(excluded.serial, public.devices.serial),
    lan_ip       = coalesce(excluded.lan_ip, public.devices.lan_ip),
    firmware     = coalesce(excluded.firmware, public.devices.firmware),
    last_seen_at = now()
  returning id into v_device;

  select d.room_code into v_room from public.devices d where d.id = v_device;

  delete from public.pairing_codes where pairing_codes.device_id = v_device;

  loop
    v_try := v_try + 1;
    v_code := lpad((floor(random() * 1000000))::int::text, 6, '0');
    begin
      insert into public.pairing_codes (code, device_id) values (v_code, v_device);
      exit;
    exception when unique_violation then
      if v_try > 20 then raise exception 'could not allocate pairing code'; end if;
    end;
  end loop;

  return query select v_device, v_code, now() + interval '10 minutes', v_room;
end $$;

create or replace function public.claim_pairing_code(p_code text)
returns table (device_id uuid, device_name text, platform text, assigned_group_id uuid, group_count int)
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_row public.pairing_codes;
  v_count int;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;

  select * into v_row from public.pairing_codes
   where pairing_codes.code = p_code for update;

  if not found then raise exception 'invalid code'; end if;
  if v_row.expires_at < now() then raise exception 'code expired'; end if;
  if v_row.claimed_by is not null and v_row.claimed_by <> v_uid then
    raise exception 'code already used';
  end if;

  update public.devices d
     set owner_id = v_uid, paired_at = now(), state_version = d.state_version + 1
   where d.id = v_row.device_id;

  update public.pairing_codes
     set claimed_by = v_uid, claimed_at = now()
   where pairing_codes.code = p_code;

  v_count := public.assign_default_group(v_uid, v_row.device_id);

  return query
    select d.id, d.name, d.platform, d.assigned_group_id, v_count
      from public.devices d where d.id = v_row.device_id;
end $$;

-- One-tap pairing. The phone must first have proved it is on the same network by
-- reading device-info from the Roku's ECP port; this only trusts the serial for
-- devices that are unpaired and seen in the last 5 minutes.
create or replace function public.claim_device_by_serial(p_serial text)
returns table (device_id uuid, device_name text, platform text, assigned_group_id uuid, group_count int)
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_dev public.devices;
  v_count int;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;

  select * into v_dev from public.devices d
   where d.serial = p_serial for update;

  if not found then raise exception 'device not found'; end if;
  if v_dev.last_seen_at is null or v_dev.last_seen_at < now() - interval '5 minutes' then
    raise exception 'device is offline';
  end if;
  if v_dev.owner_id is not null and v_dev.owner_id <> v_uid then
    raise exception 'device already paired';
  end if;

  update public.devices d
     set owner_id = v_uid, paired_at = coalesce(d.paired_at, now()),
         state_version = d.state_version + 1
   where d.id = v_dev.id;

  v_count := public.assign_default_group(v_uid, v_dev.id);

  return query
    select d.id, d.name, d.platform, d.assigned_group_id, v_count
      from public.devices d where d.id = v_dev.id;
end $$;

-- ------------------------------------------------------------------ grid RPCs

create or replace function public.merge_cells(
  p_group  uuid,
  p_cells  uuid[],
  p_widget jsonb
) returns void language plpgsql security definer set search_path = public as $$
declare
  v_owner uuid;
  v_minr int; v_maxr int; v_minc int; v_maxc int;
  v_n int; v_hit int;
  v_anchor uuid;
begin
  select owner_id into v_owner from public.standby_groups where id = p_group;
  if v_owner is null or v_owner <> auth.uid() then raise exception 'not your group'; end if;
  if array_length(p_cells, 1) is null or array_length(p_cells, 1) < 2 then
    raise exception 'need at least two cells';
  end if;

  select count(*), min(r), max(r), min(c), max(c)
    into v_n, v_minr, v_maxr, v_minc, v_maxc
    from public.grid_cells
   where id = any(p_cells) and group_id = p_group and anchor_id is null;

  if v_n <> array_length(p_cells, 1) then raise exception 'unknown or already merged cells'; end if;
  if (v_maxr - v_minr + 1) * (v_maxc - v_minc + 1) <> v_n then
    raise exception 'cells must form a rectangle';
  end if;

  select count(*) into v_hit
    from public.grid_cells
   where group_id = p_group
     and r between v_minr and v_maxr
     and c between v_minc and v_maxc
     and id = any(p_cells);
  if v_hit <> v_n then raise exception 'rectangle is missing cells'; end if;

  select id into v_anchor
    from public.grid_cells
   where id = any(p_cells)
   order by r, c
   limit 1;

  update public.grid_cells
     set anchor_id = v_anchor, span_w = 1, span_h = 1
   where id = any(p_cells) and id <> v_anchor;

  update public.grid_cells
     set widget = p_widget,
         span_w = v_maxc - v_minc + 1,
         span_h = v_maxr - v_minr + 1,
         anchor_id = null
   where id = v_anchor;
end $$;

create or replace function public.unmerge_cell(p_anchor uuid, p_widget jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_owner uuid;
  v_group uuid;
begin
  select c.group_id into v_group from public.grid_cells c where c.id = p_anchor;
  if v_group is null then raise exception 'cell not found'; end if;

  select owner_id into v_owner from public.standby_groups where id = v_group;
  if v_owner is null or v_owner <> auth.uid() then raise exception 'not your group'; end if;

  update public.grid_cells
     set anchor_id = null
   where anchor_id = p_anchor;

  update public.grid_cells
     set widget = p_widget, span_w = 1, span_h = 1
   where id = p_anchor;
end $$;

-- ------------------------------------------------------------------ device read

create or replace function public.device_state()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_dev public.devices;
  v_group public.standby_groups;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;

  select * into v_dev from public.devices d where d.auth_uid = v_uid;
  if not found then raise exception 'device not registered'; end if;

  update public.devices d set last_seen_at = now() where d.id = v_dev.id;

  if v_dev.assigned_group_id is not null then
    select * into v_group from public.standby_groups g where g.id = v_dev.assigned_group_id;
  end if;

  return jsonb_build_object(
    'paired', v_dev.owner_id is not null,
    'device', jsonb_build_object(
      'id', v_dev.id,
      'name', v_dev.name,
      'room_code', v_dev.room_code,
      'platform', v_dev.platform,
      'standby_behavior', v_dev.standby_behavior,
      'brightness', v_dev.brightness,
      'state_version', v_dev.state_version
    ),
    'group', case when v_group.id is null then null else to_jsonb(v_group) - 'owner_id' end,
    'cells', coalesce((
      select jsonb_agg(to_jsonb(gc) - 'group_id' order by gc.r, gc.c)
        from public.grid_cells gc
       where gc.group_id = v_dev.assigned_group_id
    ), '[]'::jsonb),
    'battery', coalesce((
      select jsonb_agg(jsonb_build_object(
               'label', b.label,
               'kind', b.kind,
               'controller', b.controller_type,
               'level', b.level,
               'charging', b.charging,
               'age', greatest(0, extract(epoch from (now() - b.reported_at))::int)
             ) order by b.kind, b.label)
        from public.battery_reports b
       where b.owner_id = v_dev.owner_id
         and b.reported_at > now() - interval '2 minutes'
    ), '[]'::jsonb)
  );
end $$;

-- ------------------------------------------------------------------ grants

revoke execute on function public.merge_cells(uuid, uuid[], jsonb) from public;
revoke execute on function public.unmerge_cell(uuid, jsonb) from public;
grant execute on function public.merge_cells(uuid, uuid[], jsonb) to authenticated;
grant execute on function public.unmerge_cell(uuid, jsonb) to authenticated;
