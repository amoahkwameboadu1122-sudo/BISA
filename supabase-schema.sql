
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
drop policy if exists site_content_public_read on public.site_content;create policy site_content_public_read on public.site_content for select to anon,authenticated using(true);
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
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('bisa-media','bisa-media',true,5242880,array['image/*']) on conflict(id) do update set public=true,file_size_limit=5242880,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "BISA public media read" on storage.objects;
create policy "BISA public media read" on storage.objects for select to anon,authenticated using(bucket_id='bisa-media');
drop policy if exists "BISA user upload own media" on storage.objects;
create policy "BISA user upload own media" on storage.objects for insert to authenticated with check(bucket_id='bisa-media' and (storage.foldername(name))[2]=auth.uid()::text);
drop policy if exists "BISA admin delete media" on storage.objects;
create policy "BISA admin delete media" on storage.objects for delete to authenticated using(bucket_id='bisa-media' and public.is_bisa_admin());

-- FIRST ADMIN: after registering and confirming your account, run:
-- update public.profiles set role='admin' where email='YOUR-EMAIL-ADDRESS';
-- Google sign-in must also be enabled in Supabase Authentication > Providers > Google.


-- Location-aware BISA member matching and private live chat.
alter table public.profiles add column if not exists chat_available boolean not null default false;
alter table public.profiles add column if not exists chat_scope text not null default 'campus' check(chat_scope in('campus','city','region','country','everywhere'));
alter table public.profiles add column if not exists chat_campus text;
alter table public.profiles add column if not exists chat_city text;
alter table public.profiles add column if not exists chat_region text;
alter table public.profiles add column if not exists chat_country text;
alter table public.profiles add column if not exists chat_lat double precision;
alter table public.profiles add column if not exists chat_lng double precision;
alter table public.profiles add column if not exists chat_last_seen timestamptz;
create table if not exists public.chat_requests(id uuid primary key default gen_random_uuid(),requester_id uuid not null references public.profiles(id) on delete cascade,assigned_helper_id uuid references public.profiles(id) on delete set null,request_text text not null,campus text,city text,region text,country text,lat double precision,lng double precision,status text not null default 'waiting' check(status in('waiting','matched','closed')),created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table if not exists public.chat_messages(id uuid primary key default gen_random_uuid(),request_id uuid not null references public.chat_requests(id) on delete cascade,sender_id uuid not null references public.profiles(id) on delete cascade,body text not null default '',attachment_urls jsonb not null default '[]'::jsonb,audio_url text,created_at timestamptz not null default now());
alter table public.chat_requests enable row level security;alter table public.chat_messages enable row level security;
create or replace function public.is_bisa_chat_participant(p_request uuid) returns boolean language sql stable security definer set search_path=public as $$select exists(select 1 from public.chat_requests r where r.id=p_request and (r.requester_id=auth.uid() or r.assigned_helper_id=auth.uid() or public.is_bisa_admin()));$$;
drop policy if exists chat_requests_participant_read on public.chat_requests;create policy chat_requests_participant_read on public.chat_requests for select to authenticated using(requester_id=auth.uid() or assigned_helper_id=auth.uid() or public.is_bisa_admin());
drop policy if exists chat_messages_participant_read on public.chat_messages;create policy chat_messages_participant_read on public.chat_messages for select to authenticated using(public.is_bisa_chat_participant(request_id));
drop policy if exists chat_messages_participant_insert on public.chat_messages;create policy chat_messages_participant_insert on public.chat_messages for insert to authenticated with check(sender_id=auth.uid() and exists(select 1 from public.chat_requests r where r.id=request_id and r.status in('waiting','matched') and (r.requester_id=auth.uid() or r.assigned_helper_id=auth.uid())));
grant select on public.chat_requests to authenticated;grant select,insert on public.chat_messages to authenticated;
create or replace function public.match_bisa_chat_request(p_request uuid) returns uuid language plpgsql security definer set search_path=public as $$
declare req public.chat_requests; helper uuid;
begin
 select * into req from public.chat_requests where id=p_request and status='waiting' for update;
 if not found then return null; end if;
 select p.id into helper from public.profiles p where p.id<>req.requester_id and p.chat_available=true and p.chat_last_seen>now()-interval '2 minutes' and not exists(select 1 from public.chat_requests active where active.assigned_helper_id=p.id and active.status='matched')
 and ((p.chat_scope='everywhere') or (p.chat_scope='country' and lower(coalesce(p.chat_country,''))=lower(coalesce(req.country,''))) or
 (p.chat_scope='region' and lower(coalesce(p.chat_region,''))=lower(coalesce(req.region,'')) and lower(coalesce(p.chat_country,''))=lower(coalesce(req.country,''))) or
 (p.chat_scope='city' and lower(coalesce(p.chat_city,''))=lower(coalesce(req.city,'')) and lower(coalesce(p.chat_region,''))=lower(coalesce(req.region,'')) and lower(coalesce(p.chat_country,''))=lower(coalesce(req.country,''))) or
 (p.chat_scope='campus' and coalesce(p.chat_campus,'')<>'' and lower(p.chat_campus)=lower(coalesce(req.campus,'')) and lower(coalesce(p.chat_country,''))=lower(coalesce(req.country,''))))
 order by case when lower(coalesce(p.chat_campus,''))=lower(coalesce(req.campus,' ')) then 0 when lower(coalesce(p.chat_city,''))=lower(coalesce(req.city,' ')) then 1 when lower(coalesce(p.chat_region,''))=lower(coalesce(req.region,' ')) then 2 when lower(coalesce(p.chat_country,''))=lower(coalesce(req.country,' ')) then 3 else 4 end,
 case when p.chat_lat is not null and p.chat_lng is not null and req.lat is not null and req.lng is not null then 6371*2*asin(sqrt(least(1,power(sin(radians(p.chat_lat-req.lat)/2),2)+cos(radians(req.lat))*cos(radians(p.chat_lat))*power(sin(radians(p.chat_lng-req.lng)/2),2)))) else 999999 end,p.chat_last_seen desc limit 1;
 if helper is not null then update public.chat_requests set assigned_helper_id=helper,status='matched',updated_at=now() where id=p_request;end if;return helper;
end;$$;
create or replace function public.match_bisa_waiting_requests() returns integer language plpgsql security definer set search_path=public as $$declare r record;n integer:=0;begin for r in select id from public.chat_requests where status='waiting' order by created_at loop if public.match_bisa_chat_request(r.id) is not null then n:=n+1;end if;end loop;return n;end;$$;
create or replace function public.create_bisa_chat_request(p_text text,p_campus text,p_city text,p_region text,p_country text,p_lat double precision,p_lng double precision) returns uuid language plpgsql security definer set search_path=public as $$declare rid uuid;begin if auth.uid() is null then raise exception 'Sign in to use live chat.';end if;if nullif(trim(p_text),'') is null then raise exception 'Describe what you are looking for.';end if;if exists(select 1 from public.chat_requests where requester_id=auth.uid() and status in('waiting','matched')) then raise exception 'You already have an open chat request. Continue that conversation or end it first.';end if;insert into public.chat_requests(requester_id,request_text,campus,city,region,country,lat,lng) values(auth.uid(),left(trim(p_text),800),nullif(trim(p_campus),''),nullif(trim(p_city),''),nullif(trim(p_region),''),nullif(trim(p_country),''),p_lat,p_lng) returning id into rid;perform public.match_bisa_chat_request(rid);return rid;end;$$;
create or replace function public.set_bisa_chat_presence(p_available boolean,p_scope text,p_campus text,p_city text,p_region text,p_country text,p_lat double precision,p_lng double precision) returns void language plpgsql security definer set search_path=public as $$begin if auth.uid() is null then raise exception 'Sign in required.';end if;update public.profiles set chat_available=p_available,chat_scope=case when p_scope in('campus','city','region','country','everywhere') then p_scope else 'campus' end,chat_campus=nullif(trim(p_campus),''),chat_city=nullif(trim(p_city),''),chat_region=nullif(trim(p_region),''),chat_country=nullif(trim(p_country),''),chat_lat=p_lat,chat_lng=p_lng,chat_last_seen=now() where id=auth.uid();if p_available then perform public.match_bisa_waiting_requests();end if;end;$$;
revoke all on function public.match_bisa_chat_request(uuid) from public;
grant execute on function public.create_bisa_chat_request(text,text,text,text,text,double precision,double precision) to authenticated;
grant execute on function public.set_bisa_chat_presence(boolean,text,text,text,text,text,double precision,double precision) to authenticated;
grant execute on function public.match_bisa_waiting_requests() to authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('bisa-chat','bisa-chat',false,10485760,array['audio/webm','audio/ogg','audio/mp4','audio/mpeg','audio/wav']) on conflict(id) do update set public=false,file_size_limit=10485760,allowed_mime_types=excluded.allowed_mime_types;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('bisa-chat-images','bisa-chat-images',false,5242880,array['image/*']) on conflict(id) do update set public=false,file_size_limit=5242880,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "BISA chat image participants read media" on storage.objects;
create policy "BISA chat image participants read media" on storage.objects for select to authenticated using(bucket_id='bisa-chat-images' and public.is_bisa_chat_participant((storage.foldername(name))[1]::uuid));
drop policy if exists "BISA chat image participants upload media" on storage.objects;
create policy "BISA chat image participants upload media" on storage.objects for insert to authenticated with check(bucket_id='bisa-chat-images' and (storage.foldername(name))[2]=auth.uid()::text and public.is_bisa_chat_participant((storage.foldername(name))[1]::uuid));
drop policy if exists "BISA chat participants read media" on storage.objects;create policy "BISA chat participants read media" on storage.objects for select to authenticated using(bucket_id='bisa-chat' and public.is_bisa_chat_participant((storage.foldername(name))[1]::uuid));
drop policy if exists "BISA chat participants upload media" on storage.objects;create policy "BISA chat participants upload media" on storage.objects for insert to authenticated with check(bucket_id='bisa-chat' and (storage.foldername(name))[2]=auth.uid()::text and public.is_bisa_chat_participant((storage.foldername(name))[1]::uuid));
do $$begin alter publication supabase_realtime add table public.chat_requests;exception when duplicate_object then null;when undefined_object then null;end$$;
do $$begin alter publication supabase_realtime add table public.chat_messages;exception when duplicate_object then null;when undefined_object then null;end$$;

insert into public.site_content(key,content,is_public) values
('social_links','[{"name":"Instagram","url":""},{"name":"Facebook","url":""},{"name":"TikTok","url":""},{"name":"YouTube","url":""},{"name":"LinkedIn","url":""},{"name":"WhatsApp","url":""}]',true)
on conflict(key) do nothing;
revoke all on function public.match_bisa_waiting_requests() from public,authenticated;

alter table public.profiles add column if not exists chat_status text not null default 'offline' check(chat_status in('available','away','offline'));
create or replace function public.set_bisa_chat_presence(p_status text,p_scope text,p_campus text,p_city text,p_region text,p_country text,p_lat double precision,p_lng double precision) returns void language plpgsql security definer set search_path=public as $$
begin
 if auth.uid() is null then raise exception 'Sign in required.';end if;
 update public.profiles set chat_status=case when p_status in('available','away','offline') then p_status else 'offline' end,
 chat_available=(p_status='available'),chat_scope=case when p_scope in('campus','city','region','country','everywhere') then p_scope else 'campus' end,
 chat_campus=nullif(trim(p_campus),''),chat_city=nullif(trim(p_city),''),chat_region=nullif(trim(p_region),''),chat_country=nullif(trim(p_country),''),
 chat_lat=p_lat,chat_lng=p_lng,chat_last_seen=now() where id=auth.uid();
 if p_status='available' then perform public.match_bisa_waiting_requests();end if;
end;$$;
grant execute on function public.set_bisa_chat_presence(text,text,text,text,text,text,double precision,double precision) to authenticated;

create or replace function public.close_bisa_chat_request(p_request uuid) returns void language plpgsql security definer set search_path=public as $$
begin
 if auth.uid() is null then raise exception 'Sign in required.';end if;
 if not exists(select 1 from public.chat_requests where id=p_request and (requester_id=auth.uid() or assigned_helper_id=auth.uid() or public.is_bisa_admin())) then raise exception 'You are not a participant in this chat.';end if;
 update public.chat_requests set status='closed',updated_at=now() where id=p_request;
 perform public.match_bisa_waiting_requests();
end;$$;
grant execute on function public.close_bisa_chat_request(uuid) to authenticated;

-- Default copy for page-by-page admin editing. Existing values are preserved.
insert into public.site_content(key,content,is_public) values
('home_notice','Good ideas deserve to be found. A practical place to discover what students are making, selling and offering.',true),
('about_headline','Ask. Discover. Connect.',true),
('about_intro','BISA — Let’s Do Business & Share Ideas — connects campus communities with student-owned businesses, products and services.',true),
('about_how','Explore approved businesses, view their details and contact vendors directly. Vendors submit a listing for review before it becomes visible. BISA helps people find each other; payments, delivery and collection are arranged directly with the vendor.',true),
('about_notice','A listing being approved does not mean BISA guarantees a vendor, product, service, transaction or outcome.',true),
('business_headline','List your business on BISA.',true),
('business_intro','Tell us about your business. Our team will review your submission and contact you to arrange a discussion before any listing is approved.',true),
('explore_headline','Find what you need. Meet who makes it.',true),
('explore_intro','Search campus businesses, filter by category and open a listing to review the vendor policy before viewing full details.',true),
('contact_headline','Ask BISA a question.',true),
('contact_intro','We’re here for questions about listings, accounts and the campus directory.',true),
('footer_tagline','Let’s Do Business & Share Ideas.',true)
on conflict(key) do nothing;


-- Final permissions for BISA live-chat RPCs.
-- These routines are intentionally available only to signed-in members.
revoke all on function public.create_bisa_chat_request(text,text,text,text,text,double precision,double precision) from public,anon;
revoke all on function public.set_bisa_chat_presence(text,text,text,text,text,text,double precision,double precision) from public,anon;
revoke all on function public.close_bisa_chat_request(uuid) from public,anon;
revoke all on function public.is_bisa_chat_participant(uuid) from public,anon;
revoke all on function public.match_bisa_chat_request(uuid) from public,anon,authenticated;
revoke all on function public.match_bisa_waiting_requests() from public,anon,authenticated;
revoke all on function public.is_bisa_admin() from public,anon;
grant execute on function public.create_bisa_chat_request(text,text,text,text,text,double precision,double precision) to authenticated;
grant execute on function public.set_bisa_chat_presence(text,text,text,text,text,text,double precision,double precision) to authenticated;
grant execute on function public.close_bisa_chat_request(uuid) to authenticated;
grant execute on function public.is_bisa_chat_participant(uuid) to authenticated;
grant execute on function public.is_bisa_admin() to authenticated;


-- BISA optional-location and 24-hour waiting-queue update.
alter table public.chat_requests add column if not exists expires_at timestamptz not null default (now() + interval '24 hours');
create index if not exists chat_requests_waiting_expiry_idx on public.chat_requests(status, expires_at, created_at) where status='waiting';
-- Matching and create-request functions are defined by migration bisa_optional_location_24h_chat_queue.


-- Business listing image URLs (JSON array of public Supabase Storage URLs).
-- Required by app.js when submitting, displaying and administering business listings.
alter table public.businesses
 add column if not exists image_urls jsonb not null default '[]'::jsonb;
notify pgrst, 'reload schema';


-- BISA owner-submitted profile revisions and homepage slideshow video storage.
alter table public.businesses add column if not exists opening_hours text, add column if not exists price_range text, add column if not exists service_area text, add column if not exists social_links jsonb not null default '{}'::jsonb;
create table if not exists public.business_update_requests(id uuid primary key default gen_random_uuid(),business_id uuid not null references public.businesses(id) on delete cascade,owner_id uuid not null references public.profiles(id) on delete cascade,proposed_changes jsonb not null,status text not null default 'pending' check(status in('pending','approved','rejected')),submitted_at timestamptz not null default now(),reviewed_at timestamptz,reviewed_by uuid references public.profiles(id) on delete set null);
alter table public.business_update_requests enable row level security;
drop policy if exists business_update_requests_owner_read on public.business_update_requests;
create policy business_update_requests_owner_read on public.business_update_requests for select to authenticated using(owner_id=auth.uid() or public.is_bisa_admin());
grant select on public.business_update_requests to authenticated;
-- Install the RPCs and storage policies from the Supabase migration: bisa_business_profile_updates_and_video_slides.


-- RPCs and video storage policy for the business profile approval workflow.
create or replace function public.submit_bisa_business_update(p_business_id uuid,p_changes jsonb)
returns uuid language plpgsql security definer set search_path=public as $$
declare new_id uuid;
begin
 if auth.uid() is null then raise exception 'Sign in is required.'; end if;
 if not exists(select 1 from public.businesses where id=p_business_id and owner_id=auth.uid()) then raise exception 'You can only edit a business you own.'; end if;
 if jsonb_typeof(p_changes)<>'object' or p_changes='{}'::jsonb then raise exception 'Please provide business details to update.'; end if;
 if exists(select 1 from public.business_update_requests where business_id=p_business_id and status='pending') then raise exception 'This business already has an update awaiting review.'; end if;
 if (p_changes-array['name','category','description','location','phone','website','image_urls','opening_hours','price_range','service_area','social_links'])<>'{}'::jsonb then raise exception 'The update contains unsupported fields.'; end if;
 if p_changes?'image_urls' and jsonb_typeof(p_changes->'image_urls')<>'array' then raise exception 'Images must be submitted as a list.'; end if;
 insert into public.business_update_requests(business_id,owner_id,proposed_changes) values(p_business_id,auth.uid(),p_changes) returning id into new_id;
 return new_id;
end; $$;
revoke all on function public.submit_bisa_business_update(uuid,jsonb) from public,anon;
grant execute on function public.submit_bisa_business_update(uuid,jsonb) to authenticated;

create or replace function public.review_bisa_business_update(p_request_id uuid,p_decision text)
returns void language plpgsql security definer set search_path=public as $$
declare req public.business_update_requests;
begin
 if auth.uid() is null or not public.is_bisa_admin() then raise exception 'Administrator access is required.'; end if;
 if p_decision not in('approved','rejected') then raise exception 'Invalid review decision.'; end if;
 select * into req from public.business_update_requests where id=p_request_id and status='pending' for update;
 if not found then raise exception 'This update is no longer awaiting review.'; end if;
 if p_decision='approved' then
  update public.businesses set
   name=coalesce(req.proposed_changes->>'name',name),
   category=coalesce(req.proposed_changes->>'category',category),
   description=coalesce(req.proposed_changes->>'description',description),
   location=coalesce(req.proposed_changes->>'location',location),
   phone=coalesce(req.proposed_changes->>'phone',phone),
   website=case when req.proposed_changes?'website' then nullif(req.proposed_changes->>'website','') else website end,
   image_urls=case when req.proposed_changes?'image_urls' then req.proposed_changes->'image_urls' else image_urls end,
   opening_hours=case when req.proposed_changes?'opening_hours' then nullif(req.proposed_changes->>'opening_hours','') else opening_hours end,
   price_range=case when req.proposed_changes?'price_range' then nullif(req.proposed_changes->>'price_range','') else price_range end,
   service_area=case when req.proposed_changes?'service_area' then nullif(req.proposed_changes->>'service_area','') else service_area end,
   social_links=case when req.proposed_changes?'social_links' then req.proposed_changes->'social_links' else social_links end
  where id=req.business_id and owner_id=req.owner_id;
 end if;
 update public.business_update_requests set status=p_decision,reviewed_at=now(),reviewed_by=auth.uid() where id=p_request_id;
end; $$;
revoke all on function public.review_bisa_business_update(uuid,text) from public,anon;
grant execute on function public.review_bisa_business_update(uuid,text) to authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('bisa-slides-video','bisa-slides-video',true,26214400,array['video/mp4','video/webm'])
on conflict(id) do update set public=true,file_size_limit=26214400,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "BISA slideshow videos public read" on storage.objects;
create policy "BISA slideshow videos public read" on storage.objects for select to anon,authenticated using(bucket_id='bisa-slides-video');
drop policy if exists "BISA admins upload slideshow videos" on storage.objects;
create policy "BISA admins upload slideshow videos" on storage.objects for insert to authenticated with check(bucket_id='bisa-slides-video' and public.is_bisa_admin());
drop policy if exists "BISA admins delete slideshow videos" on storage.objects;
create policy "BISA admins delete slideshow videos" on storage.objects for delete to authenticated using(bucket_id='bisa-slides-video' and public.is_bisa_admin());


-- Public member portfolios (personal profiles are separate from business listings).
create table if not exists public.member_portfolios (
 id uuid primary key references auth.users(id) on delete cascade,
 username text not null unique check (username ~ '^[a-z0-9._-]{1,30}
 full_name text not null default '', headline text not null default '', bio text not null default '',
 campus text not null default '', location text not null default '', avatar_url text,
 skills text[] not null default '{}', services text[] not null default '{}',
 portfolio_items jsonb not null default '[]'::jsonb,
 website text, instagram text, linkedin text, whatsapp text,
 is_published boolean not null default false,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
alter table public.member_portfolios enable row level security;
create policy member_portfolios_public_read on public.member_portfolios for select to anon,authenticated using (is_published=true or id=(select auth.uid()));
create policy member_portfolios_owner_insert on public.member_portfolios for insert to authenticated with check (id=(select auth.uid()));
create policy member_portfolios_owner_update on public.member_portfolios for update to authenticated using (id=(select auth.uid())) with check (id=(select auth.uid()));
grant select on public.member_portfolios to anon,authenticated;
grant insert,update on public.member_portfolios to authenticated;

-- Portfolio media is public to view, but only the signed-in owner can upload, replace or delete within their UUID folder.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('bisa-member-portfolio','bisa-member-portfolio',true,26214400,
 array['image/jpeg','image/png','image/webp','image/gif','image/avif','video/mp4','video/webm'])
on conflict(id) do update set public=true,file_size_limit=26214400,allowed_mime_types=excluded.allowed_mime_types;
create policy bisa_member_portfolio_public_read on storage.objects for select to anon,authenticated using(bucket_id='bisa-member-portfolio');
create policy bisa_member_portfolio_owner_insert on storage.objects for insert to authenticated with check(bucket_id='bisa-member-portfolio' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy bisa_member_portfolio_owner_update on storage.objects for update to authenticated using(bucket_id='bisa-member-portfolio' and (storage.foldername(name))[1]=(select auth.uid())::text) with check(bucket_id='bisa-member-portfolio' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy bisa_member_portfolio_owner_delete on storage.objects for delete to authenticated using(bucket_id='bisa-member-portfolio' and (storage.foldername(name))[1]=(select auth.uid())::text);
),
 full_name text not null default '', headline text not null default '', bio text not null default '',
 campus text not null default '', location text not null default '', avatar_url text,
 skills text[] not null default '{}', services text[] not null default '{}',
 portfolio_items jsonb not null default '[]'::jsonb,
 website text, instagram text, linkedin text, whatsapp text,
 is_published boolean not null default false,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
alter table public.member_portfolios enable row level security;
create policy member_portfolios_public_read on public.member_portfolios for select to anon,authenticated using (is_published=true or id=(select auth.uid()));
create policy member_portfolios_owner_insert on public.member_portfolios for insert to authenticated with check (id=(select auth.uid()));
create policy member_portfolios_owner_update on public.member_portfolios for update to authenticated using (id=(select auth.uid())) with check (id=(select auth.uid()));
grant select on public.member_portfolios to anon,authenticated;
grant insert,update on public.member_portfolios to authenticated;

-- Portfolio media is public to view, but only the signed-in owner can upload, replace or delete within their UUID folder.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('bisa-member-portfolio','bisa-member-portfolio',true,26214400,
 array['image/jpeg','image/png','image/webp','image/gif','image/avif','video/mp4','video/webm'])
on conflict(id) do update set public=true,file_size_limit=26214400,allowed_mime_types=excluded.allowed_mime_types;
create policy bisa_member_portfolio_public_read on storage.objects for select to anon,authenticated using(bucket_id='bisa-member-portfolio');
create policy bisa_member_portfolio_owner_insert on storage.objects for insert to authenticated with check(bucket_id='bisa-member-portfolio' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy bisa_member_portfolio_owner_update on storage.objects for update to authenticated using(bucket_id='bisa-member-portfolio' and (storage.foldername(name))[1]=(select auth.uid())::text) with check(bucket_id='bisa-member-portfolio' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy bisa_member_portfolio_owner_delete on storage.objects for delete to authenticated using(bucket_id='bisa-member-portfolio' and (storage.foldername(name))[1]=(select auth.uid())::text);


-- Business profile video uploads. Videos are stored privately and only
-- become readable by the public after their path is included in an approved
-- business record. Owner uploads use <auth.uid()>/<random-file-name>.
alter table public.businesses
  add column if not exists media_urls jsonb not null default '[]'::jsonb;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('bisa-business-videos','bisa-business-videos',false,26214400,array['video/mp4','video/webm'])
on conflict (id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "bisa business videos owner upload" on storage.objects;
create policy "bisa business videos owner upload" on storage.objects for insert to authenticated
with check(bucket_id='bisa-business-videos' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "bisa business videos owner read" on storage.objects;
create policy "bisa business videos owner read" on storage.objects for select to authenticated
using(bucket_id='bisa-business-videos' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "bisa business videos admin read" on storage.objects;
create policy "bisa business videos admin read" on storage.objects for select to authenticated
using(bucket_id='bisa-business-videos' and public.is_bisa_admin());
drop policy if exists "bisa business videos approved public read" on storage.objects;
create policy "bisa business videos approved public read" on storage.objects for select to anon,authenticated
using(bucket_id='bisa-business-videos' and exists(
  select 1 from public.businesses b
  where b.status='approved'
    and b.media_urls @> jsonb_build_array(jsonb_build_object('path',storage.objects.name))
));

drop policy if exists businesses_authenticated_submit on public.businesses;
create policy businesses_authenticated_submit on public.businesses for insert to authenticated
with check(
  owner_id=(select auth.uid()) and status='pending'
  and jsonb_typeof(coalesce(media_urls,'[]'::jsonb))='array'
  and not exists(select 1 from jsonb_array_elements(coalesce(media_urls,'[]'::jsonb)) item
    where coalesce(item->>'path','') not like (select auth.uid())::text || '/%')
);

create or replace function public.submit_bisa_business_update(p_business_id uuid,p_changes jsonb)
returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare new_id uuid;
begin
 if auth.uid() is null then raise exception 'Sign in is required.'; end if;
 if not exists(select 1 from public.businesses where id=p_business_id and owner_id=auth.uid()) then
  raise exception 'You can only edit a business you own.';
 end if;
 if jsonb_typeof(p_changes)<>'object' or p_changes='{}'::jsonb then
  raise exception 'Please provide business details to update.';
 end if;
 if exists(select 1 from public.business_update_requests where business_id=p_business_id and status='pending') then
  raise exception 'This business already has an update awaiting review.';
 end if;
 if (p_changes-array['name','category','description','location','phone','website','image_urls','media_urls','opening_hours','price_range','service_area','social_links'])<>'{}'::jsonb then
  raise exception 'The update contains unsupported fields.';
 end if;
 if p_changes?'image_urls' and jsonb_typeof(p_changes->'image_urls')<>'array' then
  raise exception 'Images must be submitted as a list.';
 end if;
 if p_changes?'media_urls' then
  if jsonb_typeof(p_changes->'media_urls')<>'array' then raise exception 'Business videos must be submitted as a list.'; end if;
  if exists(select 1 from jsonb_array_elements(p_changes->'media_urls') item
   where jsonb_typeof(item)<>'object' or coalesce(item->>'path','') not like auth.uid()::text || '/%') then
   raise exception 'A submitted video does not belong to your account.';
  end if;
 end if;
 insert into public.business_update_requests(business_id,owner_id,proposed_changes)
 values(p_business_id,auth.uid(),p_changes) returning id into new_id;
 return new_id;
end;
$function$;

create or replace function public.review_bisa_business_update(p_request_id uuid,p_decision text)
returns void language plpgsql security definer set search_path to 'public'
as $function$
declare req public.business_update_requests;
begin
 if auth.uid() is null or not public.is_bisa_admin() then raise exception 'Administrator access is required.'; end if;
 if p_decision not in ('approved','rejected') then raise exception 'Invalid review decision.'; end if;
 select * into req from public.business_update_requests where id=p_request_id and status='pending' for update;
 if not found then raise exception 'This update is no longer awaiting review.'; end if;
 if p_decision='approved' then
  update public.businesses set
   name=coalesce(req.proposed_changes->>'name',name),
   category=coalesce(req.proposed_changes->>'category',category),
   description=coalesce(req.proposed_changes->>'description',description),
   location=coalesce(req.proposed_changes->>'location',location),
   phone=coalesce(req.proposed_changes->>'phone',phone),
   website=case when req.proposed_changes?'website' then nullif(req.proposed_changes->>'website','') else website end,
   image_urls=case when req.proposed_changes?'image_urls' then req.proposed_changes->'image_urls' else image_urls end,
   media_urls=case when req.proposed_changes?'media_urls' then req.proposed_changes->'media_urls' else media_urls end,
   opening_hours=case when req.proposed_changes?'opening_hours' then nullif(req.proposed_changes->>'opening_hours','') else opening_hours end,
   price_range=case when req.proposed_changes?'price_range' then nullif(req.proposed_changes->>'price_range','') else price_range end,
   service_area=case when req.proposed_changes?'service_area' then nullif(req.proposed_changes->>'service_area','') else service_area end,
   social_links=case when req.proposed_changes?'social_links' then req.proposed_changes->'social_links' else social_links end
  where id=req.business_id and owner_id=req.owner_id;
 end if;
 update public.business_update_requests set status=p_decision,reviewed_at=now(),reviewed_by=auth.uid() where id=p_request_id;
end;
$function$;
grant execute on function public.submit_bisa_business_update(uuid,jsonb) to authenticated;
grant execute on function public.review_bisa_business_update(uuid,text) to authenticated;

revoke execute on function public.submit_bisa_business_update(uuid,jsonb) from public, anon;
revoke execute on function public.review_bisa_business_update(uuid,text) from public, anon;
grant execute on function public.submit_bisa_business_update(uuid,jsonb) to authenticated;
grant execute on function public.review_bisa_business_update(uuid,text) to authenticated;


-- Admin-only business rating moderation. Use an RPC so review decisions are
-- checked against the current authenticated BISA admin identity.
create or replace function public.review_bisa_business_rating(p_review_id uuid, p_decision text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null or not public.is_bisa_admin() then
    raise exception 'Administrator access is required.';
  end if;
  if p_decision not in ('approved','rejected') then
    raise exception 'Decision must be approved or rejected.';
  end if;
  update public.business_reviews
     set status = p_decision, reviewed_at = now(), reviewed_by = auth.uid()
   where id = p_review_id and status = 'pending';
  if not found then
    raise exception 'This rating is no longer awaiting review.';
  end if;
end;
$$;
revoke all on function public.review_bisa_business_rating(uuid,text) from public, anon;
grant execute on function public.review_bisa_business_rating(uuid,text) to authenticated;
