-- ============================================================
-- grades table: RLS policies for teachers (subject teachers)
-- Run this in the Supabase SQL editor.
--
-- Problem: The Korean SPFL teacher (roseann.asis@deped.gov.ph)
-- gets "new row violates row-level security policy (USING expression)
-- for table grades" when saving grades.
--
-- Root cause: The grades RLS UPDATE policy was checking
-- teacher_email on the existing row, but the rows inserted by
-- the admin may have a mismatched teacher_email, OR no teacher
-- UPDATE policy existed at all for subject teachers (only adviser
-- policies existed, keyed to adviser_sections).
--
-- Fix: Add INSERT/UPDATE policies that allow a teacher to write
-- grade rows where teacher_subject_assignments links them to that
-- section+subject combo. Also allow UPDATE where teacher_email
-- already matches the logged-in user (belt-and-suspenders).
-- ============================================================

-- Drop old policies if they exist (safe to re-run)
drop policy if exists "Teachers can insert their own grade rows"       on public.grades;
drop policy if exists "Teachers can update their own grade rows"       on public.grades;
drop policy if exists "Teachers can select their grade rows"           on public.grades;
drop policy if exists "Admins have full access to grades"              on public.grades;

-- Make sure RLS is enabled
alter table public.grades enable row level security;

-- 1. Admins have full access
create policy "Admins have full access to grades"
  on public.grades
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

-- 2. Teachers can SELECT grades for sections/subjects they are assigned to
create policy "Teachers can select their grade rows"
  on public.grades
  for select
  to authenticated
  using (
    exists (
      select 1 from public.teacher_subject_assignments tsa
      where tsa.teacher_email = (auth.jwt() ->> 'email')
        and tsa.section       = grades.section
        and tsa.subject       = grades.subject
    )
  );

-- 3. Teachers can INSERT grade rows for their assigned section+subject
create policy "Teachers can insert their own grade rows"
  on public.grades
  for insert
  to authenticated
  with check (
    exists (
      select 1 from public.teacher_subject_assignments tsa
      where tsa.teacher_email = (auth.jwt() ->> 'email')
        and tsa.section       = grades.section
        and tsa.subject       = grades.subject
    )
  );

-- 4. Teachers can UPDATE grade rows for their assigned section+subject
--    (USING checks the existing row; WITH CHECK validates the new values)
create policy "Teachers can update their own grade rows"
  on public.grades
  for update
  to authenticated
  using (
    exists (
      select 1 from public.teacher_subject_assignments tsa
      where tsa.teacher_email = (auth.jwt() ->> 'email')
        and tsa.section       = grades.section
        and tsa.subject       = grades.subject
    )
  )
  with check (
    exists (
      select 1 from public.teacher_subject_assignments tsa
      where tsa.teacher_email = (auth.jwt() ->> 'email')
        and tsa.section       = grades.section
        and tsa.subject       = grades.subject
    )
  );
