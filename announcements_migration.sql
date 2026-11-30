-- ===================================================================
-- ANNOUNCEMENTS FEATURE MIGRATION
-- File: announcements_migration.sql
-- Branch: feature/announcements
--
-- Apply to LOCAL / STAGING Supabase only.
-- Never run on production without a reviewed and approved deploy.
--
-- HOW TO APPLY (local):
--   Paste into the Supabase local SQL editor, or run:
--   supabase db push  (if using migrations folder)
--
-- DOWN MIGRATION is at the bottom of this file (commented out).
-- ===================================================================


-- -------------------------------------------------------------------
-- 1. Extend profiles.role to include 'department_head'
-- -------------------------------------------------------------------
alter table public.profiles
  drop constraint if exists profiles_role_check;

alter table public.profiles
  add constraint profiles_role_check
  check (role in ('admin', 'teacher', 'student', 'parent', 'department_head'));


-- -------------------------------------------------------------------
-- 2. Helper function: get_my_role()
--    SECURITY DEFINER so it can read profiles even when called from
--    an RLS policy context. Fixed search_path prevents search-path
--    injection.
-- -------------------------------------------------------------------
create or replace function public.get_my_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role from public.profiles where id = auth.uid();
$$;


-- -------------------------------------------------------------------
-- 3. Create the announcements table
-- -------------------------------------------------------------------
create table if not exists public.announcements (
  id               uuid        primary key default gen_random_uuid(),
  title            text        not null check (char_length(title) <= 150),
  excerpt          text        check (char_length(excerpt) <= 300),
  body             text,
  category         text        not null
                               check (category in ('General', 'Academic', 'Events', 'Advisory', 'Memo')),
  audience         text        not null default 'Public'
                               check (audience in ('Public', 'Students', 'Teachers', 'Parents')),
  image_path       text,
  attachment_path  text,
  is_pinned        boolean     not null default false,
  is_urgent        boolean     not null default false,
  status           text        not null default 'draft'
                               check (status in ('draft', 'pending', 'published')),
  publish_at       timestamptz,
  expires_at       timestamptz,
  created_by       uuid        not null references auth.users (id),
  approved_by      uuid        references auth.users (id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz
);


-- -------------------------------------------------------------------
-- 4. Indexes
-- -------------------------------------------------------------------
create index if not exists idx_announcements_status
  on public.announcements (status);

create index if not exists idx_announcements_category
  on public.announcements (category);

create index if not exists idx_announcements_publish_at
  on public.announcements (publish_at);

create index if not exists idx_announcements_is_pinned
  on public.announcements (is_pinned);

-- Full-text search index over title + excerpt
create index if not exists idx_announcements_search
  on public.announcements
  using gin (to_tsvector('english', coalesce(title, '') || ' ' || coalesce(excerpt, '')));


-- -------------------------------------------------------------------
-- 5. updated_at trigger: keep updated_at current on every UPDATE
-- -------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger trg_announcements_updated_at
  before update on public.announcements
  for each row
  execute function public.set_updated_at();


-- -------------------------------------------------------------------
-- 6. enforce_post_permissions trigger
--    Non-admin posters are forced to status = 'pending' (or 'draft'),
--    and cannot set is_pinned, is_urgent, or approved_by.
--    Only admins may publish, pin, or mark urgent.
-- -------------------------------------------------------------------
create or replace function public.enforce_post_permissions()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  my_role text;
begin
  my_role := public.get_my_role();

  if my_role <> 'admin' then
    -- Non-admins cannot publish; push to pending if they tried
    if new.status = 'published' then
      new.status := 'pending';
    end if;
    -- Non-admins cannot pin or mark urgent
    new.is_pinned  := false;
    new.is_urgent  := false;
    -- Non-admins cannot approve
    new.approved_by := null;
  end if;

  return new;
end;
$$;

create trigger trg_announcements_enforce_permissions
  before insert or update on public.announcements
  for each row
  execute function public.enforce_post_permissions();


-- -------------------------------------------------------------------
-- 7. Enable Row Level Security
-- -------------------------------------------------------------------
alter table public.announcements enable row level security;


-- -------------------------------------------------------------------
-- 8. RLS Policies
--
-- Visibility filter (reused across select policies):
--   status = 'published'
--   AND deleted_at is null
--   AND (publish_at is null OR publish_at <= now())
--   AND (expires_at is null OR expires_at > now())
-- -------------------------------------------------------------------

-- 8a. Anonymous SELECT: published, non-expired, Public audience only
create policy "announcements: anon select"
  on public.announcements
  for select
  to anon
  using (
    status = 'published'
    and deleted_at is null
    and (publish_at is null or publish_at <= now())
    and (expires_at is null or expires_at > now())
    and audience = 'Public'
  );

-- 8b. Authenticated SELECT:
--   - Admins see everything (all statuses, all audiences, deleted rows via deleted_at check bypassed)
--   - Other authenticated users see published, non-expired rows
--     whose audience matches their role
create policy "announcements: authenticated select"
  on public.announcements
  for select
  to authenticated
  using (
    -- Admins can see all rows (including drafts, pending, expired, soft-deleted)
    public.get_my_role() = 'admin'
    or (
      status = 'published'
      and deleted_at is null
      and (publish_at is null or publish_at <= now())
      and (expires_at is null or expires_at > now())
      and (
        audience = 'Public'
        or (audience = 'Students'  and public.get_my_role() = 'student')
        or (audience = 'Teachers'  and public.get_my_role() in ('teacher', 'department_head'))
        or (audience = 'Parents'   and public.get_my_role() = 'parent')
      )
    )
  );

-- 8c. INSERT: admin or department_head only
create policy "announcements: admin or dept_head insert"
  on public.announcements
  for insert
  to authenticated
  with check (
    public.get_my_role() in ('admin', 'department_head')
  );

-- 8d. UPDATE: admin can update any row; department_head can update non-deleted rows
create policy "announcements: admin or dept_head update"
  on public.announcements
  for update
  to authenticated
  using (
    public.get_my_role() in ('admin', 'department_head')
    and deleted_at is null
  )
  with check (
    public.get_my_role() in ('admin', 'department_head')
  );

-- 8e. DELETE (soft-delete): admin only
--     Hard DELETE is not permitted; use soft delete (set deleted_at via UPDATE).
--     This policy allows the admin to physically delete rows if ever needed,
--     but the application always uses the UPDATE soft-delete path.
create policy "announcements: admin delete"
  on public.announcements
  for delete
  to authenticated
  using (
    public.get_my_role() = 'admin'
  );


-- ===================================================================
-- DOWN MIGRATION
-- To rollback this feature entirely, run the block below.
-- Apply to LOCAL / STAGING only. Test on a copy before staging.
-- ===================================================================
/*

-- Remove the announcements table and all dependents
drop table if exists public.announcements cascade;

-- Remove helper functions
drop function if exists public.get_my_role();
drop function if exists public.set_updated_at();
drop function if exists public.enforce_post_permissions();

-- Revert profiles.role check constraint to pre-announcements values
alter table public.profiles
  drop constraint if exists profiles_role_check;

alter table public.profiles
  add constraint profiles_role_check
  check (role in ('admin', 'teacher', 'student', 'parent'));

-- Storage buckets are not dropped here automatically.
-- Remove announcement-images and announcement-attachments
-- manually in the Supabase Storage dashboard or via:
--   delete from storage.buckets where id in ('announcement-images', 'announcement-attachments');

*/


-- ===================================================================
-- STORAGE BUCKETS AND POLICIES
-- ===================================================================

-- -------------------------------------------------------------------
-- Create storage buckets
-- (Run this in local Supabase or via the Storage dashboard)
-- -------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  (
    'announcement-images',
    'announcement-images',
    true,
    2097152,  -- 2 MB
    array['image/jpeg', 'image/png', 'image/webp']
  ),
  (
    'announcement-attachments',
    'announcement-attachments',
    true,
    5242880,  -- 5 MB
    array['application/pdf']
  )
on conflict (id) do nothing;

-- -------------------------------------------------------------------
-- Storage policies for announcement-images
-- -------------------------------------------------------------------

-- Public read (bucket is already public=true, but explicit policy for clarity)
create policy "announcement-images: public read"
  on storage.objects for select
  to public
  using (bucket_id = 'announcement-images');

-- Upload (INSERT): admin or department_head only
create policy "announcement-images: staff upload"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'announcement-images'
    and public.get_my_role() in ('admin', 'department_head')
  );

-- Update (replace): admin only
create policy "announcement-images: admin update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'announcement-images'
    and public.get_my_role() = 'admin'
  );

-- Delete: admin only
create policy "announcement-images: admin delete"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'announcement-images'
    and public.get_my_role() = 'admin'
  );

-- -------------------------------------------------------------------
-- Storage policies for announcement-attachments
-- -------------------------------------------------------------------

create policy "announcement-attachments: public read"
  on storage.objects for select
  to public
  using (bucket_id = 'announcement-attachments');

create policy "announcement-attachments: staff upload"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'announcement-attachments'
    and public.get_my_role() in ('admin', 'department_head')
  );

create policy "announcement-attachments: admin update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'announcement-attachments'
    and public.get_my_role() = 'admin'
  );

create policy "announcement-attachments: admin delete"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'announcement-attachments'
    and public.get_my_role() = 'admin'
  );

