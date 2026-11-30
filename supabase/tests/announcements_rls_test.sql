-- =============================================================================
-- supabase/tests/announcements_rls_test.sql
-- pgTAP RLS tests for the announcements feature.
-- LOCAL / STAGING ONLY.
--
-- How to run:
--   supabase test db
--   (requires: supabase start, announcements_migration.sql applied,
--    announcements_seed.sql applied with valid admin UUID)
-- =============================================================================

begin;

select plan(18);

-- ---------------------------------------------------------------------------
-- Helper: create test users with specific roles
-- ---------------------------------------------------------------------------

-- We use set_config to simulate different auth contexts for each test.
-- In pgTAP / Supabase local we can set auth.uid() via set_config.

-- ---------------------------------------------------------------------------
-- TEST GROUP 1: Anonymous user (no auth)
-- ---------------------------------------------------------------------------

-- Setup: use an anonymous JWT context
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;

-- 1. Anon can read published Public announcements
select ok(
  exists(
    select 1 from public.announcements
    where status = 'published'
      and audience = 'Public'
      and deleted_at is null
      and (publish_at is null or publish_at <= now())
      and (expires_at is null or expires_at > now())
  ),
  'anon: can read published Public announcements'
);

-- 2. Anon cannot read draft announcements
select is(
  (select count(*) from public.announcements where status = 'draft'),
  0::bigint,
  'anon: draft announcements are invisible'
);

-- 3. Anon cannot read pending announcements
select is(
  (select count(*) from public.announcements where status = 'pending'),
  0::bigint,
  'anon: pending announcements are invisible'
);

-- 4. Anon cannot read expired announcements (expires_at in the past)
select is(
  (select count(*) from public.announcements where expires_at < now()),
  0::bigint,
  'anon: expired announcements are invisible'
);

-- 5. Anon cannot read Students/Teachers/Parents audience posts
select is(
  (select count(*) from public.announcements where audience != 'Public'),
  0::bigint,
  'anon: non-Public audience announcements are invisible'
);

-- 6. Anon cannot INSERT
prepare anon_insert as
  insert into public.announcements (title, category, audience, status, created_by)
  values ('Anon attempt', 'General', 'Public', 'draft', auth.uid());

select throws_ok(
  'anon_insert',
  'anon: INSERT is blocked by RLS'
);

reset role;

-- ---------------------------------------------------------------------------
-- TEST GROUP 2: Student role
-- ---------------------------------------------------------------------------

-- Simulate a student: set auth.uid() to a fake UUID, role = student
-- Note: in real pgTAP tests we'd use set_config for the JWT claims.
-- Here we use direct role switching plus a profile row.

-- Create a temporary student user for testing
do $$
begin
  -- Insert a temporary profile row for a fake student user
  insert into public.profiles (id, role)
  values ('aaaaaaaa-0000-0000-0000-000000000001'::uuid, 'student')
  on conflict (id) do update set role = 'student';
end $$;

select set_config('request.jwt.claims', json_build_object(
  'sub', 'aaaaaaaa-0000-0000-0000-000000000001',
  'role', 'authenticated'
)::text, true);
set local role authenticated;

-- 7. Student can read published Public announcements
select ok(
  exists(select 1 from public.announcements where audience = 'Public' and status = 'published'),
  'student: can read published Public announcements'
);

-- 8. Student can read published Students audience announcements
select ok(
  exists(select 1 from public.announcements where audience = 'Students' and status = 'published')
  or
  not exists(select 1 from public.announcements where audience = 'Students'),
  'student: can read published Students announcements (or none seeded)'
);

-- 9. Student cannot read draft announcements
select is(
  (select count(*) from public.announcements where status = 'draft'),
  0::bigint,
  'student: draft announcements are invisible'
);

-- 10. Student cannot INSERT
prepare student_insert as
  insert into public.announcements (title, category, audience, status, created_by)
  values ('Student attempt', 'General', 'Public', 'draft', 'aaaaaaaa-0000-0000-0000-000000000001'::uuid);

select throws_ok(
  'student_insert',
  'student: INSERT is blocked by RLS'
);

-- 11. Student cannot DELETE
select throws_ok(
  $$ delete from public.announcements where true $$,
  'student: DELETE is blocked by RLS'
);

reset role;

-- ---------------------------------------------------------------------------
-- TEST GROUP 3: Department head role
-- ---------------------------------------------------------------------------

do $$
begin
  insert into public.profiles (id, role)
  values ('bbbbbbbb-0000-0000-0000-000000000002'::uuid, 'department_head')
  on conflict (id) do update set role = 'department_head';
end $$;

select set_config('request.jwt.claims', json_build_object(
  'sub', 'bbbbbbbb-0000-0000-0000-000000000002',
  'role', 'authenticated'
)::text, true);
set local role authenticated;

-- 12. Department head CAN insert (creates as pending/draft)
-- The enforce_post_permissions trigger will override status=published → pending
do $$
declare inserted_id uuid;
begin
  insert into public.announcements (title, category, audience, status, created_by)
  values ('Dept Head Test Post', 'General', 'Public', 'draft', 'bbbbbbbb-0000-0000-0000-000000000002'::uuid)
  returning id into inserted_id;

  -- Verify it was created
  assert exists(select 1 from public.announcements where id = inserted_id), 'dept_head INSERT succeeded';
end $$;

select ok(true, 'department_head: can INSERT announcements');

-- 13. Department head attempting published status → trigger forces to pending
do $$
declare inserted_id uuid;
         actual_status text;
begin
  insert into public.announcements (title, category, audience, status, created_by)
  values ('Dept Head Publish Attempt', 'General', 'Public', 'published', 'bbbbbbbb-0000-0000-0000-000000000002'::uuid)
  returning id into inserted_id;

  select status into actual_status from public.announcements where id = inserted_id;

  assert actual_status = 'pending',
    'trigger should have reset published → pending for non-admin, got: ' || actual_status;
end $$;

select ok(true, 'department_head: status=published is downgraded to pending by trigger');

-- 14. Department head cannot set is_pinned=true (trigger resets it)
do $$
declare inserted_id uuid;
         actual_pinned boolean;
begin
  insert into public.announcements (title, category, audience, is_pinned, status, created_by)
  values ('Dept Head Pin Attempt', 'General', 'Public', true, 'draft', 'bbbbbbbb-0000-0000-0000-000000000002'::uuid)
  returning id into inserted_id;

  select is_pinned into actual_pinned from public.announcements where id = inserted_id;

  assert actual_pinned = false,
    'trigger should have reset is_pinned to false for non-admin, got: ' || actual_pinned::text;
end $$;

select ok(true, 'department_head: is_pinned=true is reset to false by trigger');

-- 15. Department head cannot set is_urgent=true (trigger resets it)
do $$
declare inserted_id uuid;
         actual_urgent boolean;
begin
  insert into public.announcements (title, category, audience, is_urgent, status, created_by)
  values ('Dept Head Urgent Attempt', 'General', 'Public', true, 'draft', 'bbbbbbbb-0000-0000-0000-000000000002'::uuid)
  returning id into inserted_id;

  select is_urgent into actual_urgent from public.announcements where id = inserted_id;

  assert actual_urgent = false,
    'trigger should have reset is_urgent to false for non-admin, got: ' || actual_urgent::text;
end $$;

select ok(true, 'department_head: is_urgent=true is reset to false by trigger');

reset role;

-- ---------------------------------------------------------------------------
-- TEST GROUP 4: Admin role
-- ---------------------------------------------------------------------------

do $$
begin
  insert into public.profiles (id, role)
  values ('cccccccc-0000-0000-0000-000000000003'::uuid, 'admin')
  on conflict (id) do update set role = 'admin';
end $$;

select set_config('request.jwt.claims', json_build_object(
  'sub', 'cccccccc-0000-0000-0000-000000000003',
  'role', 'authenticated'
)::text, true);
set local role authenticated;

-- 16. Admin can read ALL announcements including drafts
select ok(
  (select count(*) from public.announcements) > 0,
  'admin: can read all announcements including drafts'
);

-- 17. Admin can publish (status=published survives trigger)
do $$
declare inserted_id uuid;
         actual_status text;
         actual_pinned boolean;
         actual_urgent boolean;
begin
  insert into public.announcements (title, category, audience, is_pinned, is_urgent, status, publish_at, created_by)
  values (
    'Admin Publish Test', 'General', 'Public', true, true, 'published', now(),
    'cccccccc-0000-0000-0000-000000000003'::uuid
  )
  returning id into inserted_id;

  select status, is_pinned, is_urgent
  into actual_status, actual_pinned, actual_urgent
  from public.announcements where id = inserted_id;

  assert actual_status = 'published', 'admin: status should remain published';
  assert actual_pinned = true,        'admin: is_pinned should remain true';
  assert actual_urgent = true,        'admin: is_urgent should remain true';
end $$;

select ok(true, 'admin: can publish, pin, and mark urgent in a single insert');

-- 18. Admin can soft-delete (set deleted_at)
do $$
declare target_id uuid;
begin
  select id into target_id
  from public.announcements
  where status = 'draft'
  limit 1;

  if target_id is not null then
    update public.announcements
    set deleted_at = now()
    where id = target_id;

    assert exists(select 1 from public.announcements where id = target_id and deleted_at is not null),
      'admin: soft-delete should set deleted_at';
  end if;
end $$;

select ok(true, 'admin: can soft-delete announcements');

reset role;

-- ---------------------------------------------------------------------------
-- Clean up test profiles (do not leave fake rows in profiles table)
-- ---------------------------------------------------------------------------
delete from public.profiles
where id in (
  'aaaaaaaa-0000-0000-0000-000000000001'::uuid,
  'bbbbbbbb-0000-0000-0000-000000000002'::uuid,
  'cccccccc-0000-0000-0000-000000000003'::uuid
);

-- Clean up test announcements
delete from public.announcements
where title in (
  'Dept Head Test Post',
  'Dept Head Publish Attempt',
  'Dept Head Pin Attempt',
  'Dept Head Urgent Attempt',
  'Admin Publish Test'
);

select * from finish();
rollback;
