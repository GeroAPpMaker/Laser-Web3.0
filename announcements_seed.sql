-- =============================================================================
-- announcements_seed.sql
-- LOCAL / STAGING ONLY.
-- DO NOT RUN ON PRODUCTION.
-- =============================================================================
--
-- HOW TO USE:
--   1. Apply announcements_migration.sql first.
--   2. Replace the placeholder UUID below with a real admin user UUID from
--      your local auth.users table:
--        SELECT id, email FROM auth.users LIMIT 10;
--   3. Paste this file into the Supabase local SQL editor and run.
--
-- The placeholder UUID below will cause FK errors if not replaced.
-- =============================================================================

-- Replace this with a real auth.users UUID from your local instance:
do $$
declare
  _admin_id uuid := '8eb4a074-3508-4ab8-b06b-d046ca5f8151';
begin

  -- 1. Pinned general announcement (published, Public)
  insert into public.announcements
    (title, excerpt, body, category, audience, is_pinned, is_urgent, status, publish_at, created_by)
  values (
    'Welcome Back, LPENHS Community!',
    'The school year 2026-2027 has officially begun. Read important reminders for all students and staff.',
    '<p>Welcome back to Las Piñas East National High School! We are excited to start the new school year 2026-2027. Please review the updated school policies and schedules on the portal.</p><p>For questions, contact the principal''s office.</p>',
    'General', 'Public', true, false, 'published', now() - interval '1 day',
    _admin_id
  );

  -- 2. Urgent advisory (published, Public, is_urgent=true, is_pinned=true)
  insert into public.announcements
    (title, excerpt, body, category, audience, is_pinned, is_urgent, status, publish_at, created_by)
  values (
    'Class Suspension Advisory — Typhoon Signal No. 2',
    'Classes for all levels are suspended tomorrow, December 1, due to Typhoon Ofel.',
    '<p><strong>URGENT:</strong> Due to Typhoon Ofel raising Signal No. 2 over Las Piñas City, all classes at LPENHS are suspended on December 1, 2026. Online learning activities may still be assigned by teachers. Stay safe.</p>',
    'Advisory', 'Public', true, true, 'published', now() - interval '2 hours',
    _admin_id
  );

  -- 3. Academic announcement for Students only
  insert into public.announcements
    (title, excerpt, body, category, audience, is_pinned, is_urgent, status, publish_at, created_by)
  values (
    'Third Quarter Examination Schedule Released',
    'The official examination schedule for the Third Quarter (Term 3) is now available. Please check your class advisers.',
    '<p>The 3rd Quarter examination schedule has been finalized. Exams will be held from December 15–19, 2026. Students are advised to review their subjects and check with their class advisers for room assignments.</p>',
    'Academic', 'Students', false, false, 'published', now() - interval '3 days',
    _admin_id
  );

  -- 4. Events announcement with an attachment_path placeholder
  insert into public.announcements
    (title, excerpt, body, category, audience, attachment_path, is_pinned, is_urgent, status, publish_at, created_by)
  values (
    'Brigada Eskwela 2026 — Participation Guidelines',
    'Attached are the official participation guidelines for Brigada Eskwela 2026. All stakeholders are encouraged to join.',
    '<p>Brigada Eskwela is scheduled for the last week of October 2026. The attached PDF contains the guidelines, work assignment schedule, and contact persons for each area. All parents, alumni, and stakeholders are welcome.</p>',
    'Events', 'Public', 'placeholder-brigada-eskwela-guidelines.pdf',
    false, false, 'published', now() - interval '10 days',
    _admin_id
  );

  -- 5. Expired announcement (published, expired yesterday — should NOT appear to public via RLS)
  insert into public.announcements
    (title, excerpt, body, category, audience, is_pinned, is_urgent, status, publish_at, expires_at, created_by)
  values (
    'Enrollment Period Now Closed',
    'The enrollment period for SY 2026-2027 ended on July 15. Latecomers may coordinate with the registrar.',
    '<p>The official enrollment period has ended. If you were unable to enroll, please visit the Records Office with your required documents.</p>',
    'Academic', 'Public', false, false, 'published',
    now() - interval '60 days',
    now() - interval '1 day',   -- expired yesterday
    _admin_id
  );

  -- 6. Draft announcement (not published — should NOT appear to public or students)
  insert into public.announcements
    (title, excerpt, body, category, audience, is_pinned, is_urgent, status, created_by)
  values (
    '[DRAFT] Semestral Break Announcement',
    'Draft for the upcoming semestral break notice. Pending final dates from the DepEd regional office.',
    '<p>Semestral break dates to be confirmed. This draft is awaiting approval.</p>',
    'General', 'Public', false, false, 'draft',
    _admin_id
  );

  -- 7. Pending announcement (submitted by department head — not yet approved)
  insert into public.announcements
    (title, excerpt, body, category, audience, is_pinned, is_urgent, status, created_by)
  values (
    'Mathematics Department: Problem-Solving Contest Open to All Grades',
    'The Mathematics Department invites all LPENHS students to join the inter-grade problem-solving contest on November 28.',
    '<p>All students from Grade 7 to Grade 12 are encouraged to join the intra-school Math Problem-Solving Contest. Registration forms are available from your Math teacher. Deadline: November 25, 2026.</p>',
    'Academic', 'Students', false, false, 'pending',
    _admin_id
  );

  -- 8. Memo for teachers (published, Teachers audience)
  insert into public.announcements
    (title, excerpt, body, category, audience, is_pinned, is_urgent, status, publish_at, created_by)
  values (
    'Memo: Submission of Q3 Grade Sheets by December 20',
    'All subject teachers must submit finalized Q3 grade sheets to the Records Office no later than December 20, 2026.',
    '<p>This is a reminder to all subject teachers: the deadline for the submission of Third Quarter (Q3) Grade Sheets to the Records Office is <strong>December 20, 2026</strong>. Late submissions will not be processed for the report cards. Contact the Records Office for queries.</p>',
    'Memo', 'Teachers', false, false, 'published', now() - interval '5 days',
    _admin_id
  );

end $$;
