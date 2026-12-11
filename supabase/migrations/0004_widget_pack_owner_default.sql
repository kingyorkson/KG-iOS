-- StandbySync — 0004
-- Let a signed-in phone insert its own widget packs without sending owner_id
-- explicitly (the client only has the publishable key).

alter table public.widget_packs
  alter column owner_id set default auth.uid();
