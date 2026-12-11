-- ------------------------------------------------------------------ pairing flow
--
-- The TV registers itself as soon as the StandbySync channel starts, which
-- creates a pending device row (owner_id is null) and a six-digit pairing code.
-- While the channel waits, it polls device_state() every ten seconds, so
-- last_seen_at stays fresh. The phone shows those live rows as "pairing
-- requests", asks for the PIN shown on the TV, then claims the device here.
--
-- Discovery is deliberately read-only: it never exposes the pairing code, and
-- only lists Roku devices seen in the last two minutes. Claiming still requires
-- the six-digit code that is physically displayed on the TV.

create or replace function public.pending_pairing_requests()
returns table (
  device_id    uuid,
  device_name  text,
  model        text,
  platform     text,
  room_code    text,
  lan_ip       inet,
  first_seen   timestamptz,
  last_seen_at timestamptz
)
language sql
security definer
set search_path = public
as $$
  select d.id,
         d.name,
         d.model,
         d.platform,
         d.room_code,
         d.lan_ip,
         d.created_at,
         d.last_seen_at
    from public.devices d
   where d.owner_id is null
     and d.platform = 'roku'
     and d.last_seen_at is not null
     and d.last_seen_at > now() - interval '2 minutes'
   order by d.last_seen_at desc;
$$;

-- Claim a specific pending request with the code shown on that TV. Requiring the
-- device id makes sure a PIN typed for one TV cannot silently pair a different
-- one that happens to be waiting.
create or replace function public.claim_pairing_request(p_device uuid, p_code text)
returns table (device_id uuid, device_name text, platform text, assigned_group_id uuid, group_count int)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.pairing_codes;
  v_dev public.devices;
  v_count int;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;

  select * into v_row from public.pairing_codes pc
   where pc.code = p_code for update;

  if not found then raise exception 'invalid code'; end if;
  if v_row.device_id <> p_device then raise exception 'that PIN belongs to a different TV'; end if;
  if v_row.expires_at < now() then raise exception 'code expired'; end if;
  if v_row.claimed_by is not null and v_row.claimed_by <> v_uid then
    raise exception 'code already used';
  end if;

  select * into v_dev from public.devices d where d.id = p_device for update;
  if not found then raise exception 'device not found'; end if;
  if v_dev.owner_id is not null and v_dev.owner_id <> v_uid then
    raise exception 'device already paired';
  end if;

  update public.devices d
     set owner_id = v_uid, paired_at = now(), state_version = d.state_version + 1
   where d.id = p_device;

  update public.pairing_codes
     set claimed_by = v_uid, claimed_at = now()
   where pairing_codes.code = p_code;

  v_count := public.assign_default_group(v_uid, p_device);

  return query
    select d.id, d.name, d.platform, d.assigned_group_id, v_count
      from public.devices d where d.id = p_device;
end $$;

revoke execute on function public.pending_pairing_requests() from public;
revoke execute on function public.claim_pairing_request(uuid, text) from public;
grant execute on function public.pending_pairing_requests() to authenticated;
grant execute on function public.claim_pairing_request(uuid, text) to authenticated;
