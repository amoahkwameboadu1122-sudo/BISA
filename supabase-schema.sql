
-- BISA schema update. Back up your existing database before running.
create extension if not exists pgcrypto;
create table if not exists public.profiles(id uuid primary key references auth.users(id) on delete cascade,email text unique,full_name text,role text not null default 'user' check(role in('user','admin')),created_at timestamptz not null default now());
create table if not exists public.businesses(id uuid primary key default gen_random_uuid(),owner_id uuid not null references public.profiles(id) on delete cascade,name text not null,category text not null,description text not null,location text not null,phone text not null,website text,status text not null default 'pending' check(status in('pending','approved','rejected')),reviewed_at timestamptz,created_at timestamptz not null default now());
alter table public.businesses add column if not exists image_urls jsonb not null default '[]'::jsonb;
create table if not exists public.messages(id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id) on delete cascade,business_id uuid references public.businesses(id) on delete set null,name text not null,email text not null,subject text not null,message text not null,created_at timestamptz not null default now());
create table if not exists public.site_content(key text primary key,content text not null default '',is_public boolean not null default true,updated_at timestamptz not null default now());

create or replace function public.is_bisa_admin() returns boolean language sql stable security definer set search_path=public as $$select exists(select 1 from public.profiles where id=auth.uid() and role='admin');$$;
create or replace function public.handle_new_bisa_user() returns trigger language plpgsql security definer set search_path=public as $$begin insert into public.profiles(id,email,full_name) values(new.id,new.email,coalesce(new.raw_user_meta_data->>'full_name','')) on conflict(id) do update set email=excluded.email; return new; end;$$;
drop trigger if exists on_auth_user_created_bisa on auth.users;
create trigger on_auth_user_created_bisa after insert on auth.users for each row execute procedure public.handle_new_bisa_user();

alter table public.profiles enable row level security;alter table public.businesses enable row level security;alter table public.messages enable row level security;alter table public.site_content enable row level security;
drop policy if exists profiles_read_self_or_admin on public.profiles;create policy profiles_read_self_or_admin on public.profiles for select to authenticated using(id=auth.uid() or public.is_bisa_admin());
drop policy if exists profiles_admin_update on public.profiles;create policy profiles_admin_update on public.profiles for update to authenticated using(public.is_bisa_admin()) with check(public.is_bisa_admin());
grant select,update on public.profiles to authenticated;
drop policy if exists businesses_public_approved on public.businesses;create policy businesses_public_approved on public.businesses for select to anon,authenticated using(status='approved' or owner_id=auth.uid() or public.is_bisa_admin());
drop policy if exists businesses_authenticated_submit on public.businesses;create policy businesses_authenticated_submit on public.businesses for insert to authenticated with check(owner_id=auth.uid() and status='pending');
drop policy if exists businesses_admin_update on public.businesses;create policy businesses_admin_update on public.businesses for update to authenticated using(public.is_bisa_admin()) with check(public.is_bisa_admin());
drop policy if exists businesses_admin_delete on public.businesses;create policy businesses_admin_delete on public.businesses for delete to authenticated using(public.is_bisa_admin());
grant select on public.businesses to anon,authenticated;grant insert on public.businesses to authenticated;grant update,delete on public.businesses to authenticated;
drop policy if exists messages_read_owner_or_admin on public.messages;create policy messages_read_owner_or_admin on public.messages for select to authenticated using(user_id=auth.uid() or public.is_bisa_admin());
drop policy if exists messages_authenticated_insert on public.messages;create policy messages_authenticated_insert on public.messages for insert to authenticated with check(user_id=auth.uid());
drop policy if exists messages_admin_update on public.messages;create policy messages_admin_update on public.messages for update to authenticated using(public.is_bisa_admin()) with check(public.is_bisa_admin());
grant select,insert,update,delete on public.messages to authenticated;
drop policy if exists site_content_public_read on public.site_content;create policy site_content_public_read on public.site_content for select to anon,authenticated using(is_public=true or public.is_bisa_admin());
drop policy if exists site_content_admin_insert on public.site_content;create policy site_content_admin_insert on public.site_content for insert to authenticated with check(public.is_bisa_admin());
drop policy if exists site_content_admin_update on public.site_content;create policy site_content_admin_update on public.site_content for update to authenticated using(public.is_bisa_admin()) with check(public.is_bisa_admin());
drop policy if exists site_content_admin_delete on public.site_content;create policy site_content_admin_delete on public.site_content for delete to authenticated using(public.is_bisa_admin());
grant select on public.site_content to anon,authenticated;grant insert,update,delete on public.site_content to authenticated;

insert into public.site_content(key,content,is_public) values
('home_headline','A campus marketplace built around real student ideas.',true),
('home_intro','Find student-owned businesses, useful services and people building something on campus.',true),
('vendor_policy','BISA is a discovery directory. Confirm prices, availability, product details and collection arrangements directly with each vendor. BISA does not collect payment or guarantee vendor performance.',true),
('listing_notice','Your business will be reviewed by BISA before it is published.',true),
('hero_images','[]',true)
on conflict(key) do nothing;

-- Storage bucket for listing photos and homepage slides.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('bisa-media','bisa-media',true,5242880,array['image/jpeg','image/png','image/webp','image/gif']) on conflict(id) do update set public=true,file_size_limit=5242880,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "BISA public media read" on storage.objects;
create policy "BISA public media read" on storage.objects for select to anon,authenticated using(bucket_id='bisa-media');
drop policy if exists "BISA user upload own media" on storage.objects;
create policy "BISA user upload own media" on storage.objects for insert to authenticated with check(bucket_id='bisa-media' and (storage.foldername(name))[2]=auth.uid()::text);
drop policy if exists "BISA admin delete media" on storage.objects;
create policy "BISA admin delete media" on storage.objects for delete to authenticated using(bucket_id='bisa-media' and public.is_bisa_admin());

-- FIRST ADMIN: after registering and confirming your account, run:
-- update public.profiles set role='admin' where email='YOUR-EMAIL-ADDRESS';
-- Google sign-in must also be enabled in Supabase Authentication > Providers > Google.
