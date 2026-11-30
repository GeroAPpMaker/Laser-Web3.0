-- ============================================================
-- attendance_daily: per-learner, per-day attendance for SF2
-- Safe to re-run — drops existing policies before recreating.
-- ============================================================

create table if not exists public.attendance_daily (
  id          serial primary key,
  lrn         text not null,
  section     text not null,
  school_year text not null,
  date        date not null,
  status      text not null default 'P'
              check (status in ('P', 'A', 'T', 'C')),
  unique(lrn, school_year, date)
);

alter table public.attendance_daily enable row level security;

-- Drop existing policies so the script is idempotent
drop policy if exists "Admins have full access to attendance_daily"            on public.attendance_daily;
drop policy if exists "Advisers can select their section attendance_daily"     on public.attendance_daily;
drop policy if exists "Advisers can insert their section attendance_daily"     on public.attendance_daily;
drop policy if exists "Advisers can update their section attendance_daily"     on public.attendance_daily;
drop policy if exists "Advisers can delete their section attendance_daily"     on public.attendance_daily;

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
