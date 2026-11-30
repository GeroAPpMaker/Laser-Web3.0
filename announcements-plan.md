# Announcements Feature — Implementation Plan

## Overview

Add a full announcements feature to the LASER-web school portal. Authorized staff (admin, department_head) post announcements. Visitors and logged-in users see them on the homepage and a dedicated page. The existing site must continue to work exactly as it does now.

**Branch:** `feature/announcements` (do not touch `main`)

**Stack:** Vue 3 + Vite + Tailwind CSS v4 + Supabase (Postgres, Auth, Storage, supabase-js v2)

**Design decisions confirmed:**
- `department_head` added as a new role value (migration alters the existing CHECK constraint on `profiles.role`).
- No `departments` table. No `department_id` column on announcements. Any department_head can post to any department.
- Posting (draft/pending) is allowed for `admin` and `department_head`. Only `admin` can approve (publish), pin, or mark urgent.

**Non-goals (enforced by ground rules):**
- No refactoring or renaming of existing code, tables, or policies.
- No changes to Auth setup or login behavior.
- No new npm dependencies unless approved.
- Never run against the production Supabase project.

---

## Architecture Diagram

See inline mermaid diagram in the chat. Plan file keeps it in prose.

```
Supabase DB
  └── public.announcements (new)
  └── public.profiles.role (altered CHECK — adds department_head)

Supabase Storage
  └── announcement-images (new bucket)
  └── announcement-attachments (new bucket)

Vue 3 Frontend
  ├── src/services/announcementsService.js (new — all DB queries)
  ├── src/components/
  │   ├── AnnouncementCard.vue (new)
  │   ├── AnnouncementUrgentBanner.vue (new)
  │   ├── AnnouncementBell.vue (new)
  │   ├── AnnouncementModal.vue (new)
  │   └── AnnouncementsSection.vue (new)
  ├── src/views/
  │   ├── AnnouncementsView.vue (new — /announcements)
  │   ├── AnnouncementDetail.vue (new — /announcements/:id)
  │   └── AdminAnnouncementsView.vue (new — /admin/announcements)
  └── Existing files touched (minimal diffs):
      ├── src/router/index.js (3 new routes)
      ├── src/components/Navbar.vue (bell + nav link)
      └── src/views/HomeView.vue (urgent banner + latest section)
```

---

## Sub-Tasks

### Sub-Task 1: Git Branch Setup

**Status:** `[ ] pending`

**Intent:** Create the `feature/announcements` branch so all work is isolated from `main`.

**Expected Outcomes:**
- Current branch is `feature/announcements`.
- `main` is untouched.

**Todo List:**
1. Run `git checkout -b feature/announcements` from the repo root.
2. Confirm the branch is active with `git branch`.

**Relevant Context:**
- Repo root: `c:\Users\gerot\Documents\Laserv3`
- Do not push to main at any point.

---

### Sub-Task 2: Database Migration

**Status:** `[ ] pending`

**Intent:** Create all new database objects (table, indexes, trigger, helper function, RLS policies) in a single reversible SQL file. Also alter the existing `profiles.role` CHECK constraint to add `department_head`.

**Expected Outcomes:**
- `announcements_migration.sql` exists and is reviewed by the user before being applied anywhere.
- File contains a clear `-- DOWN MIGRATION` section at the bottom.
- When applied to a local Supabase instance, the `announcements` table is created with correct columns, indexes, and RLS.
- `profiles.role` CHECK now includes `'department_head'`.
- The `get_my_role()` SECURITY DEFINER helper function exists.
- A BEFORE INSERT/UPDATE trigger (`enforce_post_permissions`) forces non-admin posters to `status = 'pending'` and resets `is_pinned = false`, `is_urgent = false`.

**Todo List:**

1. Create `announcements_migration.sql` at repo root with the following sections in order:

   **a. Alter profiles.role CHECK constraint**
   - Drop the old constraint, add new one with `'department_head'` included.
   - Pattern: `ALTER TABLE public.profiles DROP CONSTRAINT IF EXISTS profiles_role_check; ALTER TABLE public.profiles ADD CONSTRAINT profiles_role_check CHECK (role IN ('admin','teacher','student','parent','department_head'));`

   **b. Create `public.get_my_role()` helper function**
   - `SECURITY DEFINER`, `SET search_path = public`, `LANGUAGE sql STABLE`.
   - Returns `(SELECT role FROM public.profiles WHERE id = auth.uid())`.

   **c. Create `public.announcements` table**
   - Columns (exact types):
     - `id uuid DEFAULT gen_random_uuid() PRIMARY KEY`
     - `title text NOT NULL CHECK (char_length(title) <= 150)`
     - `excerpt text CHECK (char_length(excerpt) <= 300)`
     - `body text`
     - `category text NOT NULL CHECK (category IN ('General','Academic','Events','Advisory','Memo'))`
     - `audience text NOT NULL DEFAULT 'Public' CHECK (audience IN ('Public','Students','Teachers','Parents'))`
     - `image_path text` (nullable Storage path, not full URL)
     - `attachment_path text` (nullable Storage path)
     - `is_pinned boolean NOT NULL DEFAULT false`
     - `is_urgent boolean NOT NULL DEFAULT false`
     - `status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','pending','published'))`
     - `publish_at timestamptz`
     - `expires_at timestamptz`
     - `created_by uuid NOT NULL REFERENCES auth.users(id)`
     - `approved_by uuid REFERENCES auth.users(id)`
     - `created_at timestamptz NOT NULL DEFAULT now()`
     - `updated_at timestamptz NOT NULL DEFAULT now()`
     - `deleted_at timestamptz`

   **d. Indexes**
   - `idx_announcements_status` ON `(status)`
   - `idx_announcements_category` ON `(category)`
   - `idx_announcements_publish_at` ON `(publish_at)`
   - `idx_announcements_is_pinned` ON `(is_pinned)`
   - `idx_announcements_search` GIN index on generated tsvector: `to_tsvector('english', coalesce(title,'') || ' ' || coalesce(excerpt,''))`

   **e. `updated_at` trigger**
   - Function `set_updated_at()` sets `NEW.updated_at = now()`.
   - Trigger fires BEFORE UPDATE on `announcements`.

   **f. `enforce_post_permissions` trigger**
   - Function: if `get_my_role()` is NOT `'admin'`, then set `NEW.status = CASE WHEN NEW.status = 'published' THEN 'pending' ELSE NEW.status END`, `NEW.is_pinned = false`, `NEW.is_urgent = false`, `NEW.approved_by = NULL`.
   - Trigger fires BEFORE INSERT OR UPDATE on `announcements` FOR EACH ROW.

   **g. Enable RLS**
   - `ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;`

   **h. RLS Policies** (follow existing project naming: `"announcements: <role> <operation>"`)

   - **anon SELECT:** `status = 'published' AND deleted_at IS NULL AND (publish_at IS NULL OR publish_at <= now()) AND (expires_at IS NULL OR expires_at > now()) AND audience = 'Public'`
   - **authenticated SELECT:** Same visibility rules PLUS `(audience = 'Public' OR (audience = 'Students' AND get_my_role() = 'student') OR (audience = 'Teachers' AND get_my_role() IN ('teacher','department_head')) OR (audience = 'Parents' AND get_my_role() = 'parent') OR get_my_role() = 'admin')`; admins bypass all filters (see all rows)
   - **INSERT (admin or department_head):** `WITH CHECK (get_my_role() IN ('admin','department_head'))`
   - **UPDATE (admin or department_head):** `USING (get_my_role() IN ('admin','department_head') AND deleted_at IS NULL)` with `WITH CHECK` matching
   - **DELETE (admin only, soft delete):** Only admins can set `deleted_at`; policy: `USING (get_my_role() = 'admin')`
   - No `USING (true)` on any write policy.

   **i. Down migration (at bottom, commented out)**
   - `DROP TABLE IF EXISTS public.announcements;`
   - `DROP FUNCTION IF EXISTS public.get_my_role();`
   - `DROP FUNCTION IF EXISTS public.set_updated_at();`
   - `DROP FUNCTION IF EXISTS public.enforce_post_permissions();`
   - Revert `profiles.role` CHECK to original 4 values.

2. Present the full SQL to the user for review before applying anywhere.

3. Apply to local Supabase only: `supabase db push` or paste into local SQL editor.

4. Append the same SQL (clearly marked as a new section `-- ===== ANNOUNCEMENTS MIGRATION =====`) to `supabase_schema.sql` to keep the single-source-of-truth schema file current.

**Relevant Context:**
- Existing pattern for inline admin check: `exists (select 1 from public.profiles where id = auth.uid() and role = 'admin')`
- New helper function `get_my_role()` lets us write cleaner RLS using `get_my_role() = 'admin'` instead of the subselect pattern.
- Existing tables use `uuid` PKs with `gen_random_uuid()` for newer tables (e.g., `learning_materials`, `parents`).
- No `departments` table exists; `department_id` column is omitted per user decision.
- Existing migrations live in root dir as `.sql` files, not `supabase/migrations/`.

---

### Sub-Task 3: Storage Buckets and Policies

**Status:** `[ ] pending`

**Intent:** Create two new Storage buckets with MIME type and file size enforcement, and add upload/delete policies that restrict writes to admin and department_head.

**Expected Outcomes:**
- Bucket `announcement-images` exists: public read, accepts jpg/png/webp, max 2 MB.
- Bucket `announcement-attachments` exists: public read, accepts PDF only, max 5 MB.
- Only admin or department_head can upload, replace, or delete files in both buckets.
- Anonymous users can read (download) files in published announcements.

**Todo List:**

1. Add a `-- STORAGE` section to `announcements_migration.sql` using `storage.buckets` and `storage.objects` policies:
   - Insert into `storage.buckets`: `announcement-images` (public=true, file_size_limit=2097152, allowed_mime_types=['image/jpeg','image/png','image/webp'])
   - Insert into `storage.buckets`: `announcement-attachments` (public=true, file_size_limit=5242880, allowed_mime_types=['application/pdf'])
   - INSERT policy on `storage.objects` for each bucket: `get_my_role() IN ('admin','department_head')`
   - UPDATE/DELETE policy on `storage.objects`: `get_my_role() = 'admin'`
   - SELECT policy: public (true for the public bucket)

2. In the frontend service, always generate a UUID-prefixed filename before upload:
   - `const safeName = crypto.randomUUID() + '.jpg'` (derived from detected MIME, not client filename)

**Relevant Context:**
- Supabase Storage bucket policies live in `storage.objects` and follow the same `auth.uid()` / `auth.role()` pattern.
- The `get_my_role()` function created in Sub-Task 2 is reusable here.

---

### Sub-Task 4: Announcements Service Module

**Status:** `[ ] pending`

**Intent:** Create a single JS module that centralises all Supabase queries for announcements, keeping components clean. This follows the spec requirement and also sets a precedent for the codebase.

**Expected Outcomes:**
- `src/services/announcementsService.js` exists and exports named functions.
- No inline Supabase queries for announcements anywhere in components.
- All queries use `.range()` for pagination, `.eq()` for category, `.ilike()` / `.textSearch()` for search.
- Default ordering: `is_pinned DESC, publish_at DESC`.

**Todo List:**

1. Create `src/services/announcementsService.js` with these exported functions:
   - `getPublishedAnnouncements({ page, pageSize, category, search })` — paginated public list
   - `getAnnouncementById(id)` — single post detail
   - `getAllAnnouncements({ page, pageSize, status, category })` — admin management list (all statuses)
   - `createAnnouncement(payload)` — INSERT
   - `updateAnnouncement(id, payload)` — UPDATE
   - `softDeleteAnnouncement(id)` — sets `deleted_at = now()`
   - `approveAnnouncement(id, userId)` — sets `status = 'published'`, `approved_by = userId`
   - `uploadAnnouncementImage(file)` — uploads to `announcement-images`, returns storage path
   - `uploadAnnouncementAttachment(file)` — uploads to `announcement-attachments`, returns storage path
   - `getPublicUrl(bucket, path)` — returns public URL for a storage path
   - `subscribeToNewAnnouncements(callback)` — optional Realtime subscription, returns unsubscribe function

2. Each function should: destructure `{ data, error }` from supabase, throw or return `{ data, error }` consistently (match the existing project pattern of returning the error rather than throwing in components).

3. The visibility filter used in `getPublishedAnnouncements` should mirror what RLS enforces (defense in depth), ordering: `.order('is_pinned', { ascending: false }).order('publish_at', { ascending: false })`.

**Relevant Context:**
- Existing project pattern: inline `const { data, error } = await supabase.from(...)`; no service layer exists yet.
- `src/supabase.js` exports the singleton `supabase` client — import from there.
- DOMPurify is used on the render side (Sub-Task 5/6), not in this service. The service is data-only.

---

### Sub-Task 5: Homepage UI Components

**Status:** `[ ] pending`

**Intent:** Add the urgent banner and "Latest Announcements" section to the homepage, matching existing navy/dark-mode design. The homepage must continue to work if the announcements query fails.

**Expected Outcomes:**
- `AnnouncementUrgentBanner.vue` renders above the navbar for pinned+urgent published posts; each can be dismissed (localStorage per post ID).
- `AnnouncementCard.vue` renders a card with category tag, date, excerpt, NEW badge (< 3 days), pin indicator.
- `AnnouncementsSection.vue` renders 6 cards, category chips, debounced search input, and "Load more" button below the hero.
- `AnnouncementModal.vue` opens on card click, shows full body (DOMPurify-sanitized), attachment download, Esc to close, aria labels.
- `AnnouncementBell.vue` added to Navbar with count of published posts in the last 7 days.
- Skeleton loading, empty state, and error state with retry are all implemented.
- If the announcements query throws, the hero and rest of the homepage still render.
- Responsive at 375px; keyboard accessible (focusable cards, visible focus ring, aria-label on bell).

**Todo List:**

1. Create `src/components/AnnouncementCard.vue`:
   - Props: `announcement` object.
   - Shows: category tag (color-coded by category), formatted date, excerpt, title, is_pinned icon, NEW badge if `publish_at > now() - 3 days`.
   - Emits `open` event on click/Enter keypress.
   - Tailwind classes; `dark:` variants for dark mode.

2. Create `src/components/AnnouncementUrgentBanner.vue`:
   - On mount, calls `getPublishedAnnouncements` filtered to `is_pinned=true AND is_urgent=true`.
   - Checks `localStorage` for dismissed IDs; filters out dismissed posts.
   - Renders a navy/orange dismissible banner above the page. Close button saves ID to localStorage.
   - If no urgent banners, renders nothing (empty).

3. Create `src/components/AnnouncementsSection.vue`:
   - Fetches 6 latest published announcements on mount.
   - Category chips (All, General, Academic, Events, Advisory, Memo); single-select.
   - Debounced search input (300ms) using `ilike` on title/excerpt.
   - "Load more" appends next 6 results.
   - Wraps fetch in try/catch; shows error state with retry button if fetch fails.
   - Shows skeleton placeholders (6 cards) while loading.
   - Shows empty state if no results.
   - Clicking a card emits an `open` event or opens `AnnouncementModal`.

4. Create `src/components/AnnouncementModal.vue`:
   - Props: `announcement` object, `visible` boolean.
   - Renders full body using `v-html` with DOMPurify.sanitize().
   - Attachment download link (if `attachment_path` exists; uses `getPublicUrl()`).
   - Esc key closes modal (`@keyup.esc`).
   - Focus trap inside modal; focus returns to trigger card on close.
   - `role="dialog"`, `aria-modal="true"`, `aria-labelledby`.

5. Create `src/components/AnnouncementBell.vue`:
   - Fetches count of published announcements where `publish_at > now() - 7 days` on mount.
   - Optional: subscribes to Realtime INSERT on announcements to increment count live; unsubscribes on `onUnmounted`.
   - Shows count badge (capped at 99+).
   - Links to `/announcements`.
   - `aria-label="Announcements, N new"`.

6. **Edit `src/views/HomeView.vue`** (minimal diff):
   - Import and add `<AnnouncementUrgentBanner />` before the existing hero section.
   - Import and add `<AnnouncementsSection />` after the existing hero section.
   - Both wrapped in a try/catch or error boundary so hero is unaffected if they fail.

7. **Edit `src/components/Navbar.vue`** (minimal diff):
   - Add `<AnnouncementBell />` component next to the dark mode toggle.
   - Add an "Announcements" link in the nav (desktop + mobile menu).

8. Install DOMPurify if not already present:
   - Check `package.json` first; if absent, add `dompurify` with `npm install dompurify`.
   - DOMPurify has no peer dependencies and is well-established. Only add if not already installed.

**Relevant Context:**
- Existing colors: `school-primary` = `#000080`, `school-accent` = `#F4A261`, `canvas` = `#E2E2E2`.
- Dark mode via `dark:` Tailwind classes; composable `useSiteTheme` for toggle state.
- `HomeView.vue` currently has hero carousel + two modals; the new sections go around and below the hero.
- Navbar currently has logo, dropdowns (About/Departments/Offices/Help), sign-in/out, dark mode toggle.

---

### Sub-Task 6: Public Announcements Pages

**Status:** `[ ] pending`

**Intent:** Create the `/announcements` list page and `/announcements/:id` detail page as proper routes.

**Expected Outcomes:**
- `/announcements` shows full paginated list with filters (category chips, search, audience if authenticated), matches site design.
- `/announcements/:id` shows full post: title, category, date, body (sanitized), attachment download, back link.
- Both pages work for anon and authenticated users (RLS handles what they can see).
- Both pages are responsive and dark-mode compatible.

**Todo List:**

1. Create `src/views/AnnouncementsView.vue`:
   - Reuses `AnnouncementCard.vue` and `AnnouncementsSection.vue` patterns.
   - Full-page layout: header "Announcements", category chips, search bar, paginated grid of cards.
   - Pagination via `.range()` with Previous/Next buttons.
   - `getPublishedAnnouncements` from `announcementsService`.
   - Skeleton, empty, and error states.
   - Page title / `<title>` update for SEO.

2. Create `src/views/AnnouncementDetail.vue`:
   - Fetches post by `route.params.id` on mount using `getAnnouncementById`.
   - Renders: title, category badge, audience badge, `publish_at` formatted date, body with `v-html` + DOMPurify.sanitize().
   - Attachment download button if `attachment_path` exists.
   - Back button (router.back()).
   - 404 state if post not found or not visible (RLS returns null).
   - Skeleton loading state.

3. **Edit `src/router/index.js`** (minimal diff — add 3 routes):
   ```
   { path: '/announcements', name: 'announcements', component: () => import('../views/AnnouncementsView.vue') },
   { path: '/announcements/:id', name: 'announcement-detail', component: () => import('../views/AnnouncementDetail.vue') },
   { path: '/admin/announcements', name: 'admin-announcements', component: () => import('../views/AdminAnnouncementsView.vue'), meta: { requiresAuth: true, role: 'admin' } },
   ```

**Relevant Context:**
- Existing public routes (About, Department, Office) have no auth guard — same for `/announcements` and `/announcements/:id`.
- Existing route guard already handles `requiresAuth` + `role` meta; the admin route will be protected by the same mechanism.

---

### Sub-Task 7: Admin Announcements Management Page

**Status:** `[ ] pending`

**Intent:** Create `/admin/announcements` with a management table (filter by status, approve, pin, delete) and a create/edit form with all fields.

**Expected Outcomes:**
- Management table shows all announcements (all statuses) for admin; `getAllAnnouncements` from service.
- Table columns: title, category, status, audience, publish_at, is_pinned, is_urgent, created_by, actions.
- Filter by status (draft, pending, published), category.
- Approve button on pending rows → calls `approveAnnouncement()`.
- Pin toggle (admin only), Urgent toggle (admin only).
- Edit opens inline form or modal.
- Soft delete (sets `deleted_at`).
- Create/Edit form fields:
  - Title (text, 150 char limit shown)
  - Excerpt (textarea, 300 char limit)
  - Body (textarea; sanitized on render, not stored stripped)
  - Category (select: General/Academic/Events/Advisory/Memo)
  - Audience (select: Public/Students/Teachers/Parents)
  - Image upload (jpg/png/webp, max 2 MB, client-side validation + storage bucket enforces)
  - PDF attachment upload (PDF only, max 5 MB)
  - is_pinned toggle (admin only — hidden or disabled for department_head)
  - is_urgent toggle (admin only)
  - Publish at (datetime-local input)
  - Expires at (datetime-local input)
  - Status: "Save Draft" (status=draft) and "Publish" (admin) or "Submit for Approval" (department_head → status=pending) buttons
- File names randomized with UUID prefix before upload.
- DOMPurify applied on body preview render.
- Route is guarded: `meta: { requiresAuth: true, role: 'admin' }` (UI guard; RLS is real enforcement).
- For department_head (role=department_head), the same view is accessible but: pin/urgent toggles hidden, only "Submit for Approval" button shown, approve action hidden. This can be a separate simple form or the same form with conditional rendering.

**Todo List:**

1. Create `src/views/AdminAnnouncementsView.vue`:
   - Two sections: Management Table + Create/Edit Form (tab or side-by-side layout).
   - Management table: reactive list from `getAllAnnouncements`, filter controls (status dropdown, category chips).
   - Each row: title truncated, status badge, approve/edit/delete action buttons.
   - `approveAnnouncement(id, currentUserId)` on approve click.
   - `softDeleteAnnouncement(id)` with confirmation prompt.
   - Create/Edit form: reactive `form` object, all fields listed above.
   - On image/PDF select: validate MIME and size client-side; call `uploadAnnouncementImage` / `uploadAnnouncementAttachment`; store returned path in form.
   - On save: call `createAnnouncement(form)` or `updateAnnouncement(id, form)`.
   - Conditional rendering: `is_pinned` and `is_urgent` fields visible only when `currentRole === 'admin'`.
   - After successful create/update, re-fetch the management list.

2. For department_head access: The router guard as written requires `role: 'admin'`. We need to allow `department_head` too. Add a check in the `beforeEach` guard similar to the existing adviser-dashboard exception:
   - If `to.name === 'admin-announcements'` and `role === 'department_head'` → allow through.
   - **This is the only additional change to router/index.js beyond adding routes.**

**Relevant Context:**
- AdminDashboard.vue uses a tab-based layout (6 tabs); we can follow the same visual pattern for the management table + form.
- RLS is the real enforcement. Even if a department_head somehow calls `approveAnnouncement`, the trigger will reset status to pending.
- `fetchCurrentProfile()` from `src/utils/auth.js` gives us the current user's role for conditional form rendering.

---

### Sub-Task 8: Seed Data

**Status:** `[ ] pending`

**Intent:** Provide 8 sample announcements for local/staging development. Clearly marked as NOT for production.

**Expected Outcomes:**
- `announcements_seed.sql` exists at repo root.
- Contains 8 rows covering: 1 pinned, 1 urgent, 1 with attachment_path, 1 expired, 1 draft, all 5 categories covered.
- File header warns `-- DO NOT RUN ON PRODUCTION`.
- Uses a placeholder UUID for `created_by` that is commented with instructions.

**Todo List:**

1. Create `announcements_seed.sql` with:
   - Comment block: `-- LOCAL/STAGING ONLY. DO NOT RUN ON PRODUCTION.`
   - 8 INSERT statements into `public.announcements`.
   - Seed data covers: General (pinned), Academic, Events (urgent), Advisory (with attachment_path), Memo (expired), General (draft), Academic (pending), Events (published, all audiences).
   - `created_by` uses a placeholder: `'00000000-0000-0000-0000-000000000001'::uuid` with a comment to replace with a real admin user UUID.

---

### Sub-Task 9: Tests

**Status:** `[ ] pending`

**Intent:** Write RLS tests covering all required permission scenarios. Run existing test suite before and after to verify no regressions.

**Expected Outcomes:**
- Test file exists: `announcements_rls_tests.sql` (pgTAP) or `tests/announcements.test.js` (supabase-js with different role contexts).
- Tests pass for:
  - Anon sees only published, non-expired, Public posts.
  - Anon cannot INSERT.
  - Authenticated student sees published posts for Public and Students audiences.
  - Authenticated student cannot INSERT or DELETE.
  - Department_head can INSERT (gets status=pending, is_pinned=false, is_urgent=false regardless of payload).
  - Department_head cannot set status=published, is_pinned=true, or is_urgent=true (trigger resets them).
  - Admin can INSERT with status=published, is_pinned=true, is_urgent=true.
  - Admin can approve (UPDATE status to published).
  - Draft post is invisible to anon and students.
  - Expired post is invisible to anon (hidden by RLS time filter).
  - XSS payload in body is sanitized on render (DOMPurify test in JS).
- Existing test suite (if any) passes before and after.

**Todo List:**

1. Check if any existing test runner is configured (look for `vitest`, `jest`, or pgTAP setup in `package.json` and `supabase/`).
2. If Vitest is available (it ships with Vite projects optionally), write `tests/announcements.test.js` using supabase-js with test credentials for each role.
3. If no test runner exists, write `announcements_rls_tests.sql` using pgTAP that can be run via `supabase db test`.
4. Add a DOMPurify render test: input XSS string `<img src=x onerror=alert(1)>`, assert sanitized output has no `onerror` attribute.
5. Document how to run the tests in the README section (Sub-Task 10).

**Relevant Context:**
- The spec says run existing test suite before and after. If no test suite exists, note that in the final report.
- pgTAP is built into Supabase local stack (`supabase test db`).

---

### Sub-Task 10: README Section and Final Report

**Status:** `[ ] pending`

**Intent:** Add a documentation section to the project README and produce the final delivery report (checklist, touched files, rollback instructions).

**Expected Outcomes:**
- `README.md` has a new `## Announcements Feature` section covering: apply migration, seed locally, role-to-permission mapping, how to add a category.
- Final report checklist covers every acceptance criterion (done or deferred).
- Rollback instructions are clear: revert branch + run down migration.

**Todo List:**

1. Add `## Announcements Feature` section to `README.md` (or create `README.md` if it doesn't exist) with:
   - **Apply migration:** `-- paste announcements_migration.sql into Supabase local SQL editor or run: supabase db push`
   - **Seed locally:** `-- paste announcements_seed.sql into local SQL editor. DO NOT run on production.`
   - **Role → permission map:** table of roles and what they can do (see below).
   - **Add a category:** edit the CHECK constraint in `announcements_migration.sql` and re-apply locally.

   **Role permission map:**
   | Role | View Public | View Role-Gated | Post (Draft/Pending) | Approve/Publish | Pin/Urgent |
   |---|---|---|---|---|---|
   | anon | ✅ Public only | ❌ | ❌ | ❌ | ❌ |
   | student | ✅ | Students | ❌ | ❌ | ❌ |
   | teacher | ✅ | Teachers | ❌ | ❌ | ❌ |
   | parent | ✅ | Parents | ❌ | ❌ | ❌ |
   | department_head | ✅ | All auth | ✅ (pending only) | ❌ | ❌ |
   | admin | ✅ | All incl. drafts | ✅ | ✅ | ✅ |

2. Write final delivery checklist once all sub-tasks are complete.

3. Write rollback instructions:
   - `git checkout main` / delete `feature/announcements`
   - Run down migration (bottom of `announcements_migration.sql`) on local only.

---

## Existing Files Modified (Summary)

| File | Change |
|------|--------|
| `src/router/index.js` | Add 3 routes + allow department_head on admin-announcements route |
| `src/components/Navbar.vue` | Add AnnouncementBell + "Announcements" nav link |
| `src/views/HomeView.vue` | Add AnnouncementUrgentBanner above hero + AnnouncementsSection below hero |
| `supabase_schema.sql` | Append new announcements section (same SQL as migration file) |

---

## New Files Created (Summary)

| File | Purpose |
|------|---------|
| `announcements_migration.sql` | DB migration (table, indexes, triggers, RLS, storage, down migration) |
| `announcements_seed.sql` | 8 sample rows, local/staging only |
| `src/services/announcementsService.js` | All Supabase queries for announcements |
| `src/components/AnnouncementCard.vue` | Reusable card component |
| `src/components/AnnouncementUrgentBanner.vue` | Dismissible urgent banner |
| `src/components/AnnouncementBell.vue` | Navbar notification bell |
| `src/components/AnnouncementModal.vue` | Full-post modal |
| `src/components/AnnouncementsSection.vue` | Homepage latest section |
| `src/views/AnnouncementsView.vue` | /announcements public list page |
| `src/views/AnnouncementDetail.vue` | /announcements/:id detail page |
| `src/views/AdminAnnouncementsView.vue` | /admin/announcements management + form |

---

## Dependency Check

| Package | Status | Why |
|---------|--------|-----|
| `dompurify` | Needs approval if not in package.json | Required to sanitize rich-text body before `v-html` render; cannot be safely skipped |

Before Sub-Task 5, check `package.json`. If `dompurify` is absent, ask for approval before `npm install dompurify`.
