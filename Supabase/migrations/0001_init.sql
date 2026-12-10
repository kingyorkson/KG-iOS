-- King Glance — 0001_init
-- Pairing is local (ECP/SSDP discovery + 6-digit code), state sync goes through Supabase.

-- ---------------------------------------------------------------- helpers

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- ---------------------------------------------------------------- profiles

create table public.profiles (
  id            uuid primary key references auth.users(id) on delete cascade,
  display_name  text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(
      new.raw_user_meta_data ->> 'display_name',
      nullif(split_part(coalesce(new.email, ''), '@', 1), '')
    )
  )
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------- devices
-- A device row is created by the TV itself (anonymous auth user = auth_uid).
-- After pairing, owner_id is the human account.

create table public.devices (
  id             uuid primary key default gen_random_uuid(),
  owner_id       uuid references auth.users(id) on delete set null,
  auth_uid       uuid not null,                -- the identity the TV signs in as
  platform       text not null check (platform in ('roku', 'airplay', 'tvos', 'web')),
  name           text not null,
  model          text,
  serial         text,
  lan_ip         inet,
  firmware       text,
  state_version  bigint not null default 1,    -- bumped on any owner-side change
  last_seen_at   timestamptz,
  paired_at      timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  constraint devices_auth_uid_key unique (auth_uid),
  constraint devices_serial_key unique (serial)
);

create index devices_owner_idx on public.devices (owner_id);

create trigger devices_touch before update on public.devices
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------- pairing codes

create table public.pairing_codes (
  code        text primary key check (code ~ '^[0-9]{6}$'),
  device_id   uuid not null references public.devices(id) on delete cascade,
  expires_at  timestamptz not null default now() + interval '10 minutes',
  claimed_by  uuid references auth.users(id) on delete set null,
  claimed_at  timestamptz,
  created_at  timestamptz not null default now()
);

create index pairing_codes_device_idx on public.pairing_codes (device_id);

-- ---------------------------------------------------------------- content

create table public.groups (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null references auth.users(id) on delete cascade,
  name        text not null,
  mode        text not null default 'photos' check (mode in ('photos', 'mixed', 'ambient')),
  sort_order  int  not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index groups_owner_idx on public.groups (owner_id, sort_order);

create table public.group_items (
  id            uuid primary key default gen_random_uuid(),
  group_id      uuid not null references public.groups(id) on delete cascade,
  kind          text not null default 'photo'
                check (kind in ('photo', 'video', 'web', 'clock', 'quote')),
  asset_path    text,                    -- storage object path inside the media bucket
  external_url  text,                    -- for kind = web / video
  caption       text,
  duration_ms   int not null default 8000,
  sort_order    int not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  constraint group_items_source_chk
    check (kind in ('clock', 'quote') or asset_path is not null or external_url is not null)
);

create index group_items_group_idx on public.group_items (group_id, sort_order);

create table public.device_settings (
  device_id         uuid primary key references public.devices(id) on delete cascade,
  active_group_id   uuid references public.groups(id) on delete set null,
  standby_behavior  text not null default 'ambient'
                    check (standby_behavior in ('off', 'clock', 'ambient', 'active_group')),
  brightness        int check (brightness between 0 and 100),
  schedule          jsonb not null default '{}'::jsonb,
  updated_at        timestamptz not null default now()
);

create trigger device_settings_touch before update on public.device_settings
  for each row execute function public.touch_updated_at();

-- Command / notice queue the TV drains.
create table public.device_events (
  id           bigint generated always as identity primary key,
  device_id    uuid not null references public.devices(id) on delete cascade,
  type         text not null,
  payload      jsonb not null default '{}'::jsonb,
  created_at   timestamptz not null default now(),
  delivered_at timestamptz,
  acked_at     timestamptz
);

create index device_events_pending_idx on public.device_events (device_id, id) where acked_at is null;

-- ---------------------------------------------------------------- state_version bumps

-- Any content/settings change invalidates the TV's cached state.
create or replace function public.bump_device_state()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.devices d
     set state_version = d.state_version + 1
   where d.owner_id = coalesce(new.owner_id, old.owner_id);
  return null;
end $$;

create trigger groups_bump after insert or update or delete on public.groups
  for each row execute function public.bump_device_state();

create or replace function public.bump_own_device_state()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.devices d
     set state_version = d.state_version + 1
   where d.id = coalesce(new.device_id, old.device_id);
  return null;
end $$;

create trigger device_settings_bump after insert or update or delete on public.device_settings
  for each row execute function public.bump_own_device_state();

create or replace function public.bump_items_state()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  v_owner := (select g.owner_id from public.groups g where g.id = coalesce(new.group_id, old.group_id));
  update public.devices d set state_version = d.state_version + 1 where d.owner_id = v_owner;
  return null;
end $$;

create trigger group_items_bump after insert or update or delete on public.group_items
  for each row execute function public.bump_items_state();

-- ---------------------------------------------------------------- RLS

alter table public.profiles       enable row level security;
alter table public.devices        enable row level security;
alter table public.pairing_codes  enable row level security;
alter table public.groups         enable row level security;
alter table public.group_items    enable row level security;
alter table public.device_settings enable row level security;
alter table public.device_events  enable row level security;

-- profiles
create policy profiles_read   on public.profiles for select using (id = auth.uid());
create policy profiles_update on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());

-- devices: owner sees/manages; the device itself sees and updates its own row
create policy devices_owner_all on public.devices for all
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy devices_self_read on public.devices for select using (auth_uid = auth.uid());
create policy devices_self_update on public.devices for update
  using (auth_uid = auth.uid()) with check (auth_uid = auth.uid());

-- pairing_codes: no direct access at all. Only the SECURITY DEFINER RPCs below.
-- (RLS enabled with zero policies = deny.)

-- groups
create policy groups_owner_all on public.groups for all
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- group_items, via parent group ownership
create policy group_items_owner_all on public.group_items for all
  using (exists (select 1 from public.groups g where g.id = group_id and g.owner_id = auth.uid()))
  with check (exists (select 1 from public.groups g where g.id = group_id and g.owner_id = auth.uid()));

-- device_settings: owner of the device, or the device itself
create policy device_settings_read on public.device_settings for select
  using (exists (
    select 1 from public.devices d
     where d.id = device_id and (d.owner_id = auth.uid() or d.auth_uid = auth.uid())
  ));
create policy device_settings_owner_write on public.device_settings for all
  using (exists (select 1 from public.devices d where d.id = device_id and d.owner_id = auth.uid()))
  with check (exists (select 1 from public.devices d where d.id = device_id and d.owner_id = auth.uid()));

-- device_events: owner writes, device drains its own
create policy device_events_owner on public.device_events for all
  using (exists (select 1 from public.devices d where d.id = device_id and d.owner_id = auth.uid()))
  with check (exists (select 1 from public.devices d where d.id = device_id and d.owner_id = auth.uid()));
create policy device_events_self_read on public.device_events for select
  using (exists (select 1 from public.devices d where d.id = device_id and d.auth_uid = auth.uid()));

-- ---------------------------------------------------------------- RPCs

-- Called by the TV on launch / "Add Device". Returns a 6-digit code to display.
create or replace function public.register_device(
  p_platform text,
  p_name     text,
  p_model    text default null,
  p_serial   text default null,
  p_ip       text default null,
  p_firmware text default null
) returns table (device_id uuid, code text, expires_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare
  v_uid    uuid := auth.uid();
  v_device uuid;
  v_code   text;
  v_try    int := 0;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if p_platform not in ('roku', 'airplay', 'tvos', 'web') then
    raise exception 'unsupported platform %', p_platform;
  end if;

  insert into public.devices (owner_id, auth_uid, platform, name, model, serial, lan_ip, firmware, last_seen_at)
  values (null, v_uid, p_platform, p_name, p_model, p_serial, p_ip::inet, p_firmware, now())
  on conflict (auth_uid) do update set
    name         = excluded.name,
    model        = coalesce(excluded.model, public.devices.model),
    serial       = coalesce(excluded.serial, public.devices.serial),
    lan_ip       = coalesce(excluded.lan_ip, public.devices.lan_ip),
    firmware     = coalesce(excluded.firmware, public.devices.firmware),
    last_seen_at = now()
  returning id into v_device;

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

  return query select v_device, v_code, now() + interval '10 minutes';
end $$;

-- Called by the phone after the user types the code.
create or replace function public.claim_pairing_code(p_code text)
returns table (device_id uuid, device_name text, platform text)
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_row public.pairing_codes;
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

  return query
    select d.id, d.name, d.platform from public.devices d where d.id = v_row.device_id;
end $$;

-- TV polls this. One round trip: heartbeat + everything needed to render.
create or replace function public.device_heartbeat()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_dev public.devices;
  v_set public.device_settings;
  v_state jsonb;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;

  select * into v_dev from public.devices d where d.auth_uid = v_uid;
  if not found then raise exception 'device not registered'; end if;

  update public.devices d set last_seen_at = now() where d.id = v_dev.id;

  select * into v_set from public.device_settings s where s.device_id = v_dev.id;

  select jsonb_build_object(
           'group', to_jsonb(g),
           'items', coalesce(jsonb_agg(to_jsonb(gi) order by gi.sort_order), '[]'::jsonb)
         )
    into v_state
    from public.groups g
    left join public.group_items gi on gi.group_id = g.id
   where g.id = v_set.active_group_id
   group by g.id;

  return jsonb_build_object(
    'paired',        v_dev.owner_id is not null,
    'device_id',     v_dev.id,
    'state_version', v_dev.state_version,
    'settings',      to_jsonb(v_set),
    'state',         coalesce(v_state, 'null'::jsonb)
  );
end $$;

-- ---------------------------------------------------------------- storage

insert into storage.buckets (id, name, public)
values ('media', 'media', false)
on conflict (id) do nothing;

create policy media_owner_read on storage.objects for select
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

create policy media_owner_write on storage.objects for insert
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

create policy media_owner_update on storage.objects for update
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

create policy media_owner_delete on storage.objects for delete
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

-- A paired TV may read media belonging to its owner.
create policy media_device_read on storage.objects for select
  using (
    bucket_id = 'media'
    and exists (
      select 1 from public.devices d
       where d.auth_uid = auth.uid()
         and d.owner_id is not null
         and d.owner_id::text = (storage.foldername(name))[1]
    )
  );
