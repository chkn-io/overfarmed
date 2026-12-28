-- Full Basket Farm: accounts, avatars and pictures.
-- Run setup.sql first, then this file, in Supabase > SQL Editor. Safe to run again.

create table if not exists public.farm_profiles (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  name       text not null check (char_length(name) between 1 and 12),
  style      text not null check (style ~ '^[0-5][0-7][0-7][0-5][0-5][0-5][0-4]$'),
  picture    text check (picture = user_id::text || '/avatar.jpg?v=' || split_part(picture, '?v=', 2)
                         and split_part(picture, '?v=', 2) ~ '^[0-9]{1,14}$'),
  updated_at timestamptz not null default now()
);

create table if not exists public.farm_links (
  user_id uuid not null references auth.users (id) on delete cascade,
  save_id text not null references public.farm_saves (id) on delete cascade,
  primary key (user_id, save_id)
);

-- Nobody touches the tables directly. Each function works only on the signed-in player's own rows.
alter table public.farm_profiles enable row level security;
alter table public.farm_links enable row level security;
revoke all on public.farm_profiles, public.farm_links from anon, authenticated;

create or replace function public.farm_profile()
returns table (name text, style text, picture text)
language sql stable security definer set search_path = ''
as $$ select p.name, p.style, p.picture from public.farm_profiles p where p.user_id = auth.uid(); $$;

create or replace function public.farm_profile_set(p_name text, p_style text, p_picture text)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  insert into public.farm_profiles (user_id, name, style, picture)
  values (auth.uid(), btrim(p_name), p_style, p_picture)
  on conflict (user_id) do update
    set name = excluded.name, style = excluded.style, picture = excluded.picture, updated_at = now();
end;
$$;

-- Saved games that belong to the account, newest first.
create or replace function public.farm_mine()
returns table (id text, stars text, crew jsonb, updated_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select s.id, s.stars, s.crew, s.updated_at
  from public.farm_links l join public.farm_saves s on s.id = l.save_id
  where l.user_id = auth.uid() order by s.updated_at desc limit 8;
$$;

create or replace function public.farm_link(p_ids text[])
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  insert into public.farm_links (user_id, save_id)
  select auth.uid(), s.id from public.farm_saves s where s.id = any (p_ids[1:20])
  on conflict do nothing;
end;
$$;

create or replace function public.farm_unlink(p_id text)
returns void
language sql security definer set search_path = ''
as $$ delete from public.farm_links where user_id = auth.uid() and save_id = p_id; $$;

revoke all on function public.farm_profile(), public.farm_profile_set(text, text, text), public.farm_mine(),
  public.farm_link(text[]), public.farm_unlink(text) from public, anon;
grant execute on function public.farm_profile(), public.farm_profile_set(text, text, text), public.farm_mine(),
  public.farm_link(text[]), public.farm_unlink(text) to authenticated;

-- Pictures: small JPEGs that anyone can view, but only their owner can add, change or remove.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('farm-pictures', 'farm-pictures', true, 307200, array['image/jpeg'])
on conflict (id) do update
  set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "farm pictures: owner reads" on storage.objects;
drop policy if exists "farm pictures: owner adds" on storage.objects;
drop policy if exists "farm pictures: owner changes" on storage.objects;
drop policy if exists "farm pictures: owner removes" on storage.objects;
create policy "farm pictures: owner reads" on storage.objects for select to authenticated
  using (bucket_id = 'farm-pictures' and name = (select auth.uid())::text || '/avatar.jpg');
create policy "farm pictures: owner adds" on storage.objects for insert to authenticated
  with check (bucket_id = 'farm-pictures' and name = (select auth.uid())::text || '/avatar.jpg');
create policy "farm pictures: owner changes" on storage.objects for update to authenticated
  using (bucket_id = 'farm-pictures' and name = (select auth.uid())::text || '/avatar.jpg')
  with check (bucket_id = 'farm-pictures' and name = (select auth.uid())::text || '/avatar.jpg');
create policy "farm pictures: owner removes" on storage.objects for delete to authenticated
  using (bucket_id = 'farm-pictures' and name = (select auth.uid())::text || '/avatar.jpg');

notify pgrst, 'reload schema';
