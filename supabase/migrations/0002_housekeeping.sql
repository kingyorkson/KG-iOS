-- King Glance — 0002_housekeeping
-- Records the ad-hoc change from setup + adds stale-device pruning.

-- Clients should not have to send owner_id on insert.
alter table public.groups alter column owner_id set default auth.uid();

-- Devices are created by their own anonymous auth user, so auth.users cleanup
-- cannot cascade to them. Sweep them instead.
create or replace function public.prune_stale_devices()
returns integer language plpgsql security definer set search_path = public as $$
declare v_n integer;
begin
  delete from public.devices
   where (owner_id is null and coalesce(last_seen_at, created_at) < now() - interval '30 days')
      or coalesce(last_seen_at, created_at) < now() - interval '365 days';
  get diagnostics v_n = row_count;
  return v_n;
end $$;

revoke execute on function public.prune_stale_devices() from public, anon, authenticated;
