-- Talab Supabase schema
-- Run this in Supabase Dashboard > SQL Editor.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Talab User',
  avatar_path text,
  points integer not null default 0 check (points >= 0),
  puzzles_solved integer not null default 0 check (puzzles_solved >= 0),
  best_streak integer not null default 0 check (best_streak >= 0),
  level integer not null default 1 check (level >= 1),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

drop policy if exists "Profiles are readable by owner" on public.profiles;
create policy "Profiles are readable by owner"
on public.profiles for select to authenticated
using (auth.uid() = id);

drop policy if exists "Profiles are insertable by owner" on public.profiles;
create policy "Profiles are insertable by owner"
on public.profiles for insert to authenticated
with check (auth.uid() = id);

drop policy if exists "Profiles are updatable by owner" on public.profiles;
create policy "Profiles are updatable by owner"
on public.profiles for update to authenticated
using (auth.uid() = id)
with check (auth.uid() = id);

-- Create a private bucket for profile images.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('talab-avatars', 'talab-avatars', false, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "Users can view own avatar" on storage.objects;
create policy "Users can view own avatar"
on storage.objects for select to authenticated
using (bucket_id = 'talab-avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users can upload own avatar" on storage.objects;
create policy "Users can upload own avatar"
on storage.objects for insert to authenticated
with check (bucket_id = 'talab-avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users can update own avatar" on storage.objects;
create policy "Users can update own avatar"
on storage.objects for update to authenticated
using (bucket_id = 'talab-avatars' and (storage.foldername(name))[1] = auth.uid()::text)
with check (bucket_id = 'talab-avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users can delete own avatar" on storage.objects;
create policy "Users can delete own avatar"
on storage.objects for delete to authenticated
using (bucket_id = 'talab-avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- Create a profile automatically whenever a new auth user signs up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'name', split_part(new.email, '@', 1), 'Talab User'))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();
