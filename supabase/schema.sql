-- NairaNest initial schema. Run in Supabase SQL Editor on a fresh project.
create extension if not exists pgcrypto;
create schema if not exists private;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '', phone text, account_type text not null default 'renter'
    check (account_type in ('renter','landlord','agent','management_company','verification_officer','admin')),
  avatar_url text, bio text, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

-- Roles are never copied from user-editable auth metadata. New accounts start as renters.
create or replace function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles(id, full_name, phone, account_type)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name',''), new.raw_user_meta_data->>'phone', case when new.raw_user_meta_data->>'account_type' in ('landlord','agent','management_company') then new.raw_user_meta_data->>'account_type' else 'renter' end)
  on conflict (id) do nothing;
  return new;
end; $$;
revoke all on function private.handle_new_user() from public, anon, authenticated;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function private.handle_new_user();

create or replace function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.profiles p where p.id = (select auth.uid()) and p.account_type = 'admin');
$$;
create or replace function private.is_verification_officer() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.profiles p where p.id = (select auth.uid()) and p.account_type = 'verification_officer');
$$;
revoke all on function private.is_admin() from public, anon;
revoke all on function private.is_verification_officer() from public, anon;
grant usage on schema private to authenticated, anon;
grant execute on function private.is_admin() to authenticated, anon;
grant execute on function private.is_verification_officer() to authenticated, anon;

create table if not exists public.locations (
 id uuid primary key default gen_random_uuid(), state text not null, city text not null, neighbourhood text,
 created_at timestamptz not null default now(), unique(state,city,neighbourhood)
);
create table if not exists public.properties (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null references public.profiles(id),
 title text not null check (char_length(title) between 8 and 140), description text not null,
 property_type text not null check (property_type in ('Self-contained','Mini flat','1 bedroom apartment','2 bedroom apartment','3 bedroom apartment','Duplex','Detached house','Shared apartment','Commercial property')),
 state text not null, city text not null, neighbourhood text, street_address text not null,
 rent_amount numeric(14,2) not null check (rent_amount > 0), rent_frequency text not null default 'year' check (rent_frequency in ('year','month','week','one-time')),
 bedrooms integer not null default 0 check (bedrooms between 0 and 30), bathrooms integer not null default 0 check (bathrooms between 0 and 30),
 furnished boolean not null default false, amenities text[] not null default '{}',
 listing_status text not null default 'pending_review' check (listing_status in ('draft','pending_review','verification_pending','published','rejected','suspended','rented_unavailable')),
 availability_status text not null default 'available' check (availability_status in ('available','unavailable','rented')),
 verification_status text not null default 'not_verified' check (verification_status in ('not_verified','in_review','approved','rejected')),
 identity_status text not null default 'not_verified' check (identity_status in ('not_verified','pending','approved','rejected')),
 inspection_status text not null default 'not_inspected' check (inspection_status in ('not_inspected','pending','approved','rejected')),
 documents_status text not null default 'not_checked' check (documents_status in ('not_checked','pending','approved','rejected')),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists properties_search_idx on public.properties(state,city,property_type,rent_amount,bedrooms);
create index if not exists properties_public_idx on public.properties(listing_status,availability_status,created_at desc);
create index if not exists properties_owner_idx on public.properties(owner_id,created_at desc);

create table if not exists public.property_images (
 id uuid primary key default gen_random_uuid(), property_id uuid not null references public.properties(id) on delete cascade,
 storage_path text not null, public_url text not null, media_type text not null default 'image' check(media_type in ('image','video')),
 is_cover boolean not null default false, created_at timestamptz not null default now()
);
create index if not exists property_images_property_idx on public.property_images(property_id);
create table if not exists public.amenities (
 id uuid primary key default gen_random_uuid(), name text not null unique, created_at timestamptz not null default now()
);

create table if not exists public.verification_records (
 id uuid primary key default gen_random_uuid(), property_id uuid not null references public.properties(id) on delete cascade,
 check_type text not null check(check_type in ('identity','physical_inspection','ownership_documents')),
 officer_id uuid references public.profiles(id), status text not null default 'pending' check(status in ('pending','in_progress','recommended_approval','recommended_rejection','approved','rejected')),
 evidence_paths text[] not null default '{}', report text, recommendation text check(recommendation in ('approve','reject')),
 reviewed_by uuid references public.profiles(id), reviewed_at timestamptz, created_at timestamptz not null default now()
);
create index if not exists verification_property_idx on public.verification_records(property_id,created_at desc);
create index if not exists verification_officer_idx on public.verification_records(officer_id,status);
create table if not exists public.inspection_requests (
 id uuid primary key default gen_random_uuid(), property_id uuid not null references public.properties(id) on delete cascade,
 renter_id uuid not null references public.profiles(id) on delete cascade, preferred_date date, notes text,
 status text not null default 'pending' check(status in ('pending','confirmed','completed','cancelled')), created_at timestamptz not null default now()
);
create table if not exists public.enquiries (
 id uuid primary key default gen_random_uuid(), property_id uuid not null references public.properties(id) on delete cascade,
 renter_id uuid not null references public.profiles(id) on delete cascade, message text not null,
 status text not null default 'new' check(status in ('new','responded','closed')), created_at timestamptz not null default now()
);
create table if not exists public.rental_applications (
 id uuid primary key default gen_random_uuid(), property_id uuid not null references public.properties(id) on delete cascade,
 applicant_id uuid not null references public.profiles(id) on delete cascade, message text, status text not null default 'submitted' check(status in ('submitted','reviewing','accepted','declined','withdrawn')),
 created_at timestamptz not null default now(), unique(property_id,applicant_id)
);
create table if not exists public.saved_properties (
 id uuid primary key default gen_random_uuid(), property_id uuid not null references public.properties(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade, created_at timestamptz not null default now(), unique(property_id,user_id)
);
create table if not exists public.notifications (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
 title text not null, body text not null, read_at timestamptz, created_at timestamptz not null default now()
);
create table if not exists public.reports (
 id uuid primary key default gen_random_uuid(), property_id uuid references public.properties(id) on delete set null,
 reporter_id uuid not null references public.profiles(id) on delete cascade, reason text not null,
 status text not null default 'open' check(status in ('open','investigating','resolved','dismissed')), admin_notes text, created_at timestamptz not null default now()
);

-- RLS on every public table.
do $$ declare t text; begin
 foreach t in array array['profiles','locations','properties','property_images','amenities','verification_records','inspection_requests','enquiries','rental_applications','saved_properties','notifications','reports'] loop
  execute format('alter table public.%I enable row level security',t);
 end loop;
end $$;
alter table public.profiles enable row level security;

-- Profiles: users can see basic profiles, but only admins may change roles.
create policy "public advertiser profile" on public.profiles for select to anon,authenticated using (id=(select auth.uid()) or private.is_admin() or exists(select 1 from public.properties p where p.owner_id=id and p.listing_status='published'));
revoke select on public.profiles from anon, authenticated;
grant select(id,full_name,account_type,avatar_url,bio,created_at,updated_at) on public.profiles to anon,authenticated;
create policy "profile owner updates profile" on public.profiles for update to authenticated using (id=(select auth.uid())) with check (id=(select auth.uid()));
create or replace function private.protect_profile_role() returns trigger language plpgsql security definer set search_path = '' as $$
begin
 if new.account_type is distinct from old.account_type and not private.is_admin() then raise exception 'Only administrators can change account roles'; end if;
 return new;
end; $$;
revoke all on function private.protect_profile_role() from public, anon, authenticated;
drop trigger if exists protect_profile_role on public.profiles;
create trigger protect_profile_role before update on public.profiles for each row execute function private.protect_profile_role();
create policy "admin manages profiles" on public.profiles for all to authenticated using (private.is_admin()) with check (private.is_admin());

create policy "locations public read" on public.locations for select to anon,authenticated using (true);
create policy "admins manage locations" on public.locations for all to authenticated using (private.is_admin()) with check (private.is_admin());
create policy "amenities public read" on public.amenities for select to anon,authenticated using (true);
create policy "admins manage amenities" on public.amenities for all to authenticated using (private.is_admin()) with check (private.is_admin());

create policy "published properties public read" on public.properties for select to anon,authenticated using (listing_status='published' and availability_status in ('available','unavailable') or owner_id=(select auth.uid()) or private.is_admin() or (private.is_verification_officer() and exists(select 1 from public.verification_records vr where vr.property_id=id and vr.officer_id=(select auth.uid()))));
create policy "owners create properties" on public.properties for insert to authenticated with check (owner_id=(select auth.uid()) and listing_status in ('draft','pending_review') and verification_status='not_verified' and identity_status='not_verified' and inspection_status='not_inspected' and documents_status='not_checked');
create policy "owners update own listings" on public.properties for update to authenticated using (owner_id=(select auth.uid()) or private.is_admin()) with check (owner_id=(select auth.uid()) or private.is_admin());
create or replace function private.protect_property_controls() returns trigger language plpgsql security definer set search_path = '' as $$
begin
 if not private.is_admin() then
  if new.verification_status is distinct from old.verification_status or new.identity_status is distinct from old.identity_status or new.inspection_status is distinct from old.inspection_status or new.documents_status is distinct from old.documents_status then raise exception 'Only administrators can change verification status'; end if;
  if new.listing_status is distinct from old.listing_status and new.listing_status not in ('rented_unavailable') then raise exception 'Only administrators can publish, reject or suspend a listing'; end if;
 end if;
 return new;
end; $$;
revoke all on function private.protect_property_controls() from public, anon, authenticated;
drop trigger if exists protect_property_controls on public.properties;
create trigger protect_property_controls before update on public.properties for each row execute function private.protect_property_controls();
create policy "admins delete properties" on public.properties for delete to authenticated using (private.is_admin());

create policy "property media public read" on public.property_images for select to anon,authenticated using (exists(select 1 from public.properties p where p.id=property_id and p.listing_status='published') or exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin());
create policy "owners add property media" on public.property_images for insert to authenticated with check (exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())));
create policy "owners delete own property media" on public.property_images for delete to authenticated using (exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin());

create policy "verification admin and assigned officer read" on public.verification_records for select to authenticated using (private.is_admin() or officer_id=(select auth.uid()));
create policy "admin creates verification tasks" on public.verification_records for insert to authenticated with check (private.is_admin());
create policy "assigned officer submits report" on public.verification_records for update to authenticated using (officer_id=(select auth.uid()) or private.is_admin()) with check ((officer_id=(select auth.uid()) and status in ('in_progress','recommended_approval','recommended_rejection') and reviewed_by is null) or private.is_admin());
create or replace function private.protect_verification_assignment() returns trigger language plpgsql security definer set search_path = '' as $$
begin
 if not private.is_admin() and (new.property_id is distinct from old.property_id or new.check_type is distinct from old.check_type or new.officer_id is distinct from old.officer_id) then raise exception 'Only administrators can change verification assignments'; end if;
 return new;
end; $$;
revoke all on function private.protect_verification_assignment() from public, anon, authenticated;
drop trigger if exists protect_verification_assignment on public.verification_records;
create trigger protect_verification_assignment before update on public.verification_records for each row execute function private.protect_verification_assignment();

create policy "renter sees own inspection requests" on public.inspection_requests for select to authenticated using (renter_id=(select auth.uid()) or exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin());
create policy "renter creates inspection request" on public.inspection_requests for insert to authenticated with check (renter_id=(select auth.uid()));
create policy "owner/admin updates inspection" on public.inspection_requests for update to authenticated using (exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin()) with check (exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin());

create policy "enquiry parties read" on public.enquiries for select to authenticated using (renter_id=(select auth.uid()) or exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin());
create policy "renters send enquiries" on public.enquiries for insert to authenticated with check (renter_id=(select auth.uid()));
create policy "owners respond enquiries" on public.enquiries for update to authenticated using (exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin()) with check (exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin());

create policy "application parties read" on public.rental_applications for select to authenticated using (applicant_id=(select auth.uid()) or exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin());
create policy "renters apply" on public.rental_applications for insert to authenticated with check (applicant_id=(select auth.uid()));
create policy "owners manage applications" on public.rental_applications for update to authenticated using (exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin()) with check (exists(select 1 from public.properties p where p.id=property_id and p.owner_id=(select auth.uid())) or private.is_admin());

create policy "users manage own saved properties" on public.saved_properties for all to authenticated using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()));
create policy "users read own notifications" on public.notifications for select to authenticated using (user_id=(select auth.uid()) or private.is_admin());
create policy "users mark own notifications read" on public.notifications for update to authenticated using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()));
create policy "users create own reports" on public.reports for insert to authenticated with check (reporter_id=(select auth.uid()));
create policy "reporter and admins read reports" on public.reports for select to authenticated using (reporter_id=(select auth.uid()) or private.is_admin());
create policy "admins manage reports" on public.reports for update to authenticated using (private.is_admin()) with check (private.is_admin());

-- Storage buckets: public listing photos; private verification evidence.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('property-media','property-media',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('verification-evidence','verification-evidence',false,10485760,array['image/jpeg','image/png','image/webp','application/pdf','video/mp4'])
on conflict (id) do nothing;
create policy "public reads property media" on storage.objects for select to anon,authenticated using (bucket_id='property-media');
create policy "users upload to own property folder" on storage.objects for insert to authenticated with check (bucket_id='property-media' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy "users delete own property media" on storage.objects for delete to authenticated using (bucket_id='property-media' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy "admins and assigned officers read evidence" on storage.objects for select to authenticated using (bucket_id='verification-evidence' and (private.is_admin() or exists(select 1 from public.verification_records vr where vr.officer_id=(select auth.uid()) and name=any(vr.evidence_paths))));
create policy "assigned officers upload evidence" on storage.objects for insert to authenticated with check (bucket_id='verification-evidence' and (private.is_verification_officer() or private.is_admin()) and (storage.foldername(name))[1]=(select auth.uid())::text);

-- Seed amenities. No demo property listings are inserted.
insert into public.amenities(name) values ('Borehole'),('24-hour power'),('Parking'),('Security'),('Fitted kitchen'),('Balcony'),('Swimming pool'),('Generator'),('Water treatment'),('Gated estate') on conflict do nothing;
