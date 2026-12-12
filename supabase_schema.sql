-- Profiles linked to auth.users. Run this in the Supabase SQL editor.

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role text not null default 'student'
    check (role in ('admin', 'teacher', 'student')),
  name text,
  address text,
  contact_number text,
  guardian text,
  year text,
  section text
);

alter table public.profiles enable row level security;

create policy "Users can read own profile"
  on public.profiles
  for select
  to authenticated
  using (auth.uid() = id);

create policy "Users can update own profile"
  on public.profiles
  for update
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- Create a profile row when a new auth user signs up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, role)
  values (
    new.id,
    case
      when lower(coalesce(new.email, '')) like '%@deped.gov.ph' then 'teacher'
      when lower(coalesce(new.email, '')) like '%@depedlaspinas.ph' then 'student'
      else 'student'
    end
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row
  execute function public.handle_new_user();

-- If profiles already exists, re-run only the function above in the SQL editor
-- so new @deped.gov.ph signups are created as teachers.

-- ============================================================
-- Students table: RLS policies
-- ============================================================

alter table public.students enable row level security;

-- Admins have full access
create policy "Admins have full access to students"
  on public.students
  for all
  to authenticated
  using (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  )
  with check (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  );

-- Teachers can SELECT students in their advisory section
create policy "Teachers can select their section students"
  on public.students
  for select
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = students.section
    )
  );

-- Teachers can INSERT students into their advisory section
create policy "Teachers can insert students into their section"
  on public.students
  for insert
  to authenticated
  with check (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = students.section
    )
  );

-- Teachers can UPDATE students in their advisory section
create policy "Teachers can update their section students"
  on public.students
  for update
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = students.section
    )
  )
  with check (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = students.section
    )
  );

-- Teachers can DELETE students in their advisory section
create policy "Teachers can delete their section students"
  on public.students
  for delete
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = students.section
    )
  );

-- ============================================================
-- Learning Materials table: ADM, Lesson Guides, Reviewers
-- ============================================================

create table public.learning_materials (
  id uuid primary key default gen_random_uuid(),
  type text not null check (type in ('adm', 'lesson_guide', 'reviewer')),
  subject text not null,
  term integer not null check (term in (1, 2, 3)),
  title text not null,
  url text not null,
  section text,  -- null means available to all sections
  created_at timestamptz not null default now()
);

alter table public.learning_materials enable row level security;

-- All authenticated users can read materials
create policy "Authenticated users can read learning materials"
  on public.learning_materials
  for select
  to authenticated
  using (true);

-- Only admins and teachers can insert/update/delete
create policy "Admins and teachers can insert learning materials"
  on public.learning_materials
  for insert
  to authenticated
  with check (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role in ('admin', 'teacher')
    )
  );

create policy "Admins and teachers can update learning materials"
  on public.learning_materials
  for update
  to authenticated
  using (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role in ('admin', 'teacher')
    )
  )
  with check (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role in ('admin', 'teacher')
    )
  );

create policy "Admins and teachers can delete learning materials"
  on public.learning_materials
  for delete
  to authenticated
  using (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role in ('admin', 'teacher')
    )
  );

-- ============================================================
-- learning_materials: add submitted_by + tighten RLS policies
-- Run this migration in the Supabase SQL editor.
-- ============================================================

-- 1. Add the submitted_by column (nullable — keeps existing rows valid)
alter table public.learning_materials
  add column if not exists submitted_by text;

-- 2. Drop all previous RLS policies on learning_materials
drop policy if exists "Authenticated users can read learning materials"   on public.learning_materials;
drop policy if exists "Admins and teachers can insert learning materials"  on public.learning_materials;
drop policy if exists "Admins and teachers can update learning materials"  on public.learning_materials;
drop policy if exists "Admins and teachers can delete learning materials"  on public.learning_materials;

-- 3. SELECT — all authenticated users may read
create policy "Anyone authenticated can read learning materials"
  on public.learning_materials
  for select
  to authenticated
  using (true);

-- 4. INSERT — admins may insert any type
create policy "Admins can insert any learning material"
  on public.learning_materials
  for insert
  to authenticated
  with check (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  );

-- 5. INSERT — teachers may only insert adm or reviewer
create policy "Teachers can insert adm and reviewer materials"
  on public.learning_materials
  for insert
  to authenticated
  with check (
    type in ('adm', 'reviewer')
    and exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'teacher'
    )
  );

-- 6. UPDATE — admins only (teachers have no update right)
create policy "Admins can update any learning material"
  on public.learning_materials
  for update
  to authenticated
  using (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  )
  with check (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  );

-- 7. DELETE — admins may delete any row
create policy "Admins can delete any learning material"
  on public.learning_materials
  for delete
  to authenticated
  using (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  );

-- 8. DELETE — teachers may only delete their own rows
create policy "Teachers can delete their own learning materials"
  on public.learning_materials
  for delete
  to authenticated
  using (
    submitted_by = (auth.jwt() ->> 'email')
    and exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'teacher'
    )
  );

-- ============================================================
-- Attendance Tables: attendance_records and class_days
-- Run this migration in the Supabase SQL editor.
-- ============================================================

-- attendance_records: one row per student per month per school year
create table public.attendance_records (
  id serial primary key,
  lrn text not null,
  section text not null,
  school_year text not null,
  month text not null check (month in ('JUN','JUL','AUG','SEP','OCT','NOV','DEC','JAN','FEB','MAR','APR')),
  days_present integer not null default 0,
  unique(lrn, school_year, month)
);

alter table public.attendance_records enable row level security;

-- Admins have full access to attendance_records
create policy "Admins have full access to attendance_records"
  on public.attendance_records
  for all
  to authenticated
  using (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  )
  with check (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  );

-- Advisers can select attendance_records for their section
create policy "Advisers can select their section attendance_records"
  on public.attendance_records
  for select
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = attendance_records.section
    )
  );

-- Advisers can insert attendance_records for their section
create policy "Advisers can insert their section attendance_records"
  on public.attendance_records
  for insert
  to authenticated
  with check (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = attendance_records.section
    )
  );

-- Advisers can update attendance_records for their section
create policy "Advisers can update their section attendance_records"
  on public.attendance_records
  for update
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = attendance_records.section
    )
  )
  with check (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = attendance_records.section
    )
  );

-- Advisers can delete attendance_records for their section
create policy "Advisers can delete their section attendance_records"
  on public.attendance_records
  for delete
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = attendance_records.section
    )
  );

-- class_days: total school days per section per month per school year
create table public.class_days (
  id serial primary key,
  section text not null,
  school_year text not null,
  month text not null check (month in ('JUN','JUL','AUG','SEP','OCT','NOV','DEC','JAN','FEB','MAR','APR')),
  total_days integer not null default 0,
  unique(section, school_year, month)
);

alter table public.class_days enable row level security;

-- Admins have full access to class_days
create policy "Admins have full access to class_days"
  on public.class_days
  for all
  to authenticated
  using (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  )
  with check (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  );

-- Advisers can select class_days for their section
create policy "Advisers can select their section class_days"
  on public.class_days
  for select
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = class_days.section
    )
  );

-- Advisers can insert class_days for their section
create policy "Advisers can insert their section class_days"
  on public.class_days
  for insert
  to authenticated
  with check (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = class_days.section
    )
  );

-- Advisers can update class_days for their section
create policy "Advisers can update their section class_days"
  on public.class_days
  for update
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = class_days.section
    )
  )
  with check (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = class_days.section
    )
  );

-- Advisers can delete class_days for their section
create policy "Advisers can delete their section class_days"
  on public.class_days
  for delete
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = class_days.section
    )
  );

-- ============================================================
-- term_comments: adviser's per-student per-term comment
-- Run this migration in the Supabase SQL editor.
-- ============================================================

create table public.term_comments (
  id serial primary key,
  lrn text not null,
  section text not null,
  school_year text not null,
  term text not null check (term in ('term 1', 'term 2', 'term 3')),
  comment text not null default '',
  unique(lrn, school_year, term)
);

alter table public.term_comments enable row level security;

-- Admins have full access to term_comments
create policy "Admins have full access to term_comments"
  on public.term_comments
  for all
  to authenticated
  using (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  )
  with check (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  );

-- Advisers can select term_comments for their section
create policy "Advisers can select their section term_comments"
  on public.term_comments
  for select
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = term_comments.section
    )
  );

-- Advisers can insert term_comments for their section
create policy "Advisers can insert their section term_comments"
  on public.term_comments
  for insert
  to authenticated
  with check (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = term_comments.section
    )
  );

-- Advisers can update term_comments for their section
create policy "Advisers can update their section term_comments"
  on public.term_comments
  for update
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = term_comments.section
    )
  )
  with check (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = term_comments.section
    )
  );

-- Advisers can delete term_comments for their section
create policy "Advisers can delete their section term_comments"
  on public.term_comments
  for delete
  to authenticated
  using (
    exists (
      select 1 from public.adviser_sections
      where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
        and adviser_sections.section = term_comments.section
    )
  );

-- ============================================================
-- students: add grade_level column
-- Run this migration in the Supabase SQL editor.
-- ============================================================

alter table public.students
  add column if not exists grade_level text;

-- ============================================================
-- PENDING MIGRATIONS — run these in the Supabase SQL editor
-- These objects exist in the app code but NOT yet in the live DB.
-- ============================================================

-- ── 1. students: grade_level column ─────────────────────────────────────────
-- (already appended above; kept here as the canonical ordered migration)

alter table public.students
  add column if not exists grade_level text;

-- ── 2. attendance_records ────────────────────────────────────────────────────

create table if not exists public.attendance_records (
  id serial primary key,
  lrn text not null,
  section text not null,
  school_year text not null,
  month text not null check (month in ('JUN','JUL','AUG','SEP','OCT','NOV','DEC','JAN','FEB','MAR','APR')),
  days_present integer not null default 0,
  unique(lrn, school_year, month)
);

alter table public.attendance_records enable row level security;

create policy "Admins have full access to attendance_records"
  on public.attendance_records for all to authenticated
  using (exists (select 1 from public.profiles where profiles.id = auth.uid() and profiles.role = 'admin'))
  with check (exists (select 1 from public.profiles where profiles.id = auth.uid() and profiles.role = 'admin'));

create policy "Advisers can select their section attendance_records"
  on public.attendance_records for select to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_records.section
  ));

create policy "Advisers can insert their section attendance_records"
  on public.attendance_records for insert to authenticated
  with check (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_records.section
  ));

create policy "Advisers can update their section attendance_records"
  on public.attendance_records for update to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_records.section
  ))
  with check (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_records.section
  ));

create policy "Advisers can delete their section attendance_records"
  on public.attendance_records for delete to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_records.section
  ));

-- ── 3. class_days ────────────────────────────────────────────────────────────

create table if not exists public.class_days (
  id serial primary key,
  section text not null,
  school_year text not null,
  month text not null check (month in ('JUN','JUL','AUG','SEP','OCT','NOV','DEC','JAN','FEB','MAR','APR')),
  total_days integer not null default 0,
  unique(section, school_year, month)
);

alter table public.class_days enable row level security;

create policy "Admins have full access to class_days"
  on public.class_days for all to authenticated
  using (exists (select 1 from public.profiles where profiles.id = auth.uid() and profiles.role = 'admin'))
  with check (exists (select 1 from public.profiles where profiles.id = auth.uid() and profiles.role = 'admin'));

create policy "Advisers can select their section class_days"
  on public.class_days for select to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = class_days.section
  ));

create policy "Advisers can insert their section class_days"
  on public.class_days for insert to authenticated
  with check (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = class_days.section
  ));

create policy "Advisers can update their section class_days"
  on public.class_days for update to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = class_days.section
  ))
  with check (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = class_days.section
  ));

create policy "Advisers can delete their section class_days"
  on public.class_days for delete to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = class_days.section
  ));

-- ── 4. term_comments ─────────────────────────────────────────────────────────

create table if not exists public.term_comments (
  id serial primary key,
  lrn text not null,
  section text not null,
  school_year text not null,
  term text not null check (term in ('term 1', 'term 2', 'term 3')),
  comment text not null default '',
  unique(lrn, school_year, term)
);

alter table public.term_comments enable row level security;

create policy "Admins have full access to term_comments"
  on public.term_comments for all to authenticated
  using (exists (select 1 from public.profiles where profiles.id = auth.uid() and profiles.role = 'admin'))
  with check (exists (select 1 from public.profiles where profiles.id = auth.uid() and profiles.role = 'admin'));

create policy "Advisers can select their section term_comments"
  on public.term_comments for select to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = term_comments.section
  ));

create policy "Advisers can insert their section term_comments"
  on public.term_comments for insert to authenticated
  with check (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = term_comments.section
  ));

create policy "Advisers can update their section term_comments"
  on public.term_comments for update to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = term_comments.section
  ))
  with check (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = term_comments.section
  ));

create policy "Advisers can delete their section term_comments"
  on public.term_comments for delete to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = term_comments.section
  ));

-- ============================================================
-- Parents feature migration
-- Run this in the Supabase SQL editor.
-- ============================================================

-- 1. Extend the role check on profiles to include 'parent'
alter table public.profiles
  drop constraint if exists profiles_role_check;

alter table public.profiles
  add constraint profiles_role_check
  check (role in ('admin', 'teacher', 'student', 'parent'));

-- 2. Create the parents table: maps a parent email to one or more student LRNs
create table if not exists public.parents (
  id           uuid primary key default gen_random_uuid(),
  parent_email text not null,
  lrn          text not null,
  unique (parent_email, lrn)
);

alter table public.parents enable row level security;

-- Admins have full access to parents
create policy "Admins have full access to parents"
  on public.parents
  for all
  to authenticated
  using (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  )
  with check (
    exists (
      select 1 from public.profiles
      where profiles.id = auth.uid()
        and profiles.role = 'admin'
    )
  );

-- Parents can read only their own rows (matched by email)
create policy "Parents can read their own rows"
  on public.parents
  for select
  to authenticated
  using (parent_email = (auth.jwt() ->> 'email'));


-- ============================================================
-- attendance_daily: per-learner, per-day attendance for SF2
-- Run this migration in the Supabase SQL editor.
-- ============================================================

-- status codes:
--   'P' = Present (default / blank cell on SF2)
--   'A' = Absent  (marked x on SF2)
--   'T' = Tardy / Late (upper-half shaded on SF2)
--   'C' = Cutting Classes (lower-half shaded on SF2)

create table if not exists public.attendance_daily (
  id          serial primary key,
  lrn         text not null,
  section     text not null,
  school_year text not null,
  date        date not null,          -- the specific school day  YYYY-MM-DD
  status      text not null default 'P'
              check (status in ('P', 'A', 'T', 'C')),
  unique(lrn, school_year, date)
);

alter table public.attendance_daily enable row level security;

-- Admins have full access
create policy "Admins have full access to attendance_daily"
  on public.attendance_daily for all to authenticated
  using (exists (
    select 1 from public.profiles
    where profiles.id = auth.uid() and profiles.role = 'admin'
  ))
  with check (exists (
    select 1 from public.profiles
    where profiles.id = auth.uid() and profiles.role = 'admin'
  ));

-- Advisers can select attendance_daily for their section
create policy "Advisers can select their section attendance_daily"
  on public.attendance_daily for select to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_daily.section
  ));

-- Advisers can insert attendance_daily for their section
create policy "Advisers can insert their section attendance_daily"
  on public.attendance_daily for insert to authenticated
  with check (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_daily.section
  ));

-- Advisers can update attendance_daily for their section
create policy "Advisers can update their section attendance_daily"
  on public.attendance_daily for update to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_daily.section
  ))
  with check (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_daily.section
  ));

-- Advisers can delete attendance_daily for their section
create policy "Advisers can delete their section attendance_daily"
  on public.attendance_daily for delete to authenticated
  using (exists (
    select 1 from public.adviser_sections
    where adviser_sections.teacher_email = (auth.jwt() ->> 'email')
      and adviser_sections.section = attendance_daily.section
  ));


-- ===================================================================
-- ===== ANNOUNCEMENTS MIGRATION (feature/announcements branch) ======
-- ===================================================================
-- See announcements_migration.sql for the full file with comments.
-- Apply to LOCAL / STAGING only before deploying to production.
-- ===================================================================

-- 1. Extend profiles.role to include 'department_head'
alter table public.profiles
  drop constraint if exists profiles_role_check;

alter table public.profiles
  add constraint profiles_role_check
  check (role in ('admin', 'teacher', 'student', 'parent', 'department_head'));

-- 2. Helper function: get_my_role()
create or replace function public.get_my_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role from public.profiles where id = auth.uid();
$$;

-- 3. Announcements table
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

-- 4. Indexes
create index if not exists idx_announcements_status     on public.announcements (status);
create index if not exists idx_announcements_category   on public.announcements (category);
create index if not exists idx_announcements_publish_at on public.announcements (publish_at);
create index if not exists idx_announcements_is_pinned  on public.announcements (is_pinned);
create index if not exists idx_announcements_search
  on public.announcements
  using gin (to_tsvector('english', coalesce(title, '') || ' ' || coalesce(excerpt, '')));

-- 5. updated_at trigger
create or replace function public.set_updated_at()
returns trigger language plpgsql security definer set search_path = public
as $$ begin new.updated_at = now(); return new; end; $$;

create trigger trg_announcements_updated_at
  before update on public.announcements
  for each row execute function public.set_updated_at();

-- 6. enforce_post_permissions trigger
create or replace function public.enforce_post_permissions()
returns trigger language plpgsql security definer set search_path = public
as $$
declare my_role text;
begin
  my_role := public.get_my_role();
  if my_role <> 'admin' then
    if new.status = 'published' then new.status := 'pending'; end if;
    new.is_pinned := false; new.is_urgent := false; new.approved_by := null;
  end if;
  return new;
end;
$$;

create trigger trg_announcements_enforce_permissions
  before insert or update on public.announcements
  for each row execute function public.enforce_post_permissions();

-- 7. RLS
alter table public.announcements enable row level security;

create policy "announcements: anon select"
  on public.announcements for select to anon
  using (
    status = 'published' and deleted_at is null
    and (publish_at is null or publish_at <= now())
    and (expires_at is null or expires_at > now())
    and audience = 'Public'
  );

create policy "announcements: authenticated select"
  on public.announcements for select to authenticated
  using (
    public.get_my_role() = 'admin'
    or (
      status = 'published' and deleted_at is null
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

create policy "announcements: admin or dept_head insert"
  on public.announcements for insert to authenticated
  with check (public.get_my_role() in ('admin', 'department_head'));

create policy "announcements: admin or dept_head update"
  on public.announcements for update to authenticated
  using (public.get_my_role() in ('admin', 'department_head') and deleted_at is null)
  with check (public.get_my_role() in ('admin', 'department_head'));

create policy "announcements: admin delete"
  on public.announcements for delete to authenticated
  using (public.get_my_role() = 'admin');

-- ============================================================
-- grades table: RLS policies for subject teachers
-- Run this in the Supabase SQL editor.
-- See supabase/grades_rls_migration.sql for the full file.
-- ============================================================

drop policy if exists "Teachers can insert their own grade rows"  on public.grades;
drop policy if exists "Teachers can update their own grade rows"  on public.grades;
drop policy if exists "Teachers can select their grade rows"      on public.grades;
drop policy if exists "Admins have full access to grades"         on public.grades;

alter table public.grades enable row level security;

create policy "Admins have full access to grades"
  on public.grades for all to authenticated
  using (exists (select 1 from public.profiles where profiles.id = auth.uid() and profiles.role = 'admin'))
  with check (exists (select 1 from public.profiles where profiles.id = auth.uid() and profiles.role = 'admin'));

create policy "Teachers can select their grade rows"
  on public.grades for select to authenticated
  using (exists (
    select 1 from public.teacher_subject_assignments tsa
    where tsa.teacher_email = (auth.jwt() ->> 'email')
      and tsa.section = grades.section
      and tsa.subject = grades.subject
  ));

create policy "Teachers can insert their own grade rows"
  on public.grades for insert to authenticated
  with check (exists (
    select 1 from public.teacher_subject_assignments tsa
    where tsa.teacher_email = (auth.jwt() ->> 'email')
      and tsa.section = grades.section
      and tsa.subject = grades.subject
  ));

create policy "Teachers can update their own grade rows"
  on public.grades for update to authenticated
  using (exists (
    select 1 from public.teacher_subject_assignments tsa
    where tsa.teacher_email = (auth.jwt() ->> 'email')
      and tsa.section = grades.section
      and tsa.subject = grades.subject
  ))
  with check (exists (
    select 1 from public.teacher_subject_assignments tsa
    where tsa.teacher_email = (auth.jwt() ->> 'email')
      and tsa.section = grades.section
      and tsa.subject = grades.subject
  ));
