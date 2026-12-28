-- Full Basket Farm: online saves.
-- Run once in Supabase: SQL Editor > New query > paste > Run. Safe to run again.

create table if not exists public.farm_saves (
  id         text primary key check (id ~ '^[a-z0-9]{4,12}$'),
  stars      text not null check (stars ~ '^[0-3]{20}$'),
  crew       jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

-- Nobody can read or change the table directly. The game may only use the two functions below,
-- so a player can open a save only by knowing its code.
alter table public.farm_saves enable row level security;
revoke all on public.farm_saves from anon, authenticated;

create or replace function public.farm_load(p_ids text[])
returns table (id text, stars text, crew jsonb, updated_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select s.id, s.stars, s.crew, s.updated_at
  from public.farm_saves s
  where s.id = any (p_ids[1:20]);
$$;

-- Keeps the best stars for each level, so an older phone can never erase progress.
create or replace function public.farm_save(p_id text, p_stars text, p_crew jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if p_id is null or p_id !~ '^[a-z0-9]{4,12}$' or p_stars is null or p_stars !~ '^[0-3]{20}$' then
    raise exception 'invalid save';
  end if;
  if p_crew is null or jsonb_typeof(p_crew) <> 'array' or length(p_crew::text) > 600 then
    p_crew := '[]'::jsonb;
  end if;
  insert into public.farm_saves as s (id, stars, crew) values (p_id, p_stars, p_crew)
  on conflict (id) do update set
    stars = (select string_agg(greatest(substr(s.stars, i, 1), substr(excluded.stars, i, 1)), '' order by i)
             from generate_series(1, 20) i),
    crew = excluded.crew,
    updated_at = now();
end;
$$;

revoke all on function public.farm_load(text[]) from public;
revoke all on function public.farm_save(text, text, jsonb) from public;
grant execute on function public.farm_load(text[]) to anon, authenticated;
grant execute on function public.farm_save(text, text, jsonb) to anon, authenticated;

notify pgrst, 'reload schema';
