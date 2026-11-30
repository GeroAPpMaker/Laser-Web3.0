# Laserv3

Vue 3 + Vite starter with Vue Router, Tailwind CSS, and Supabase.

## Setup

```sh
npm install
```

Copy `.env.example` to `.env` and set:

- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_ANON_KEY`

```sh
npm run dev
```
# Laser-Web3.0

---

## Announcements Feature

Branch: `feature/announcements` — See `announcements_migration.sql` and `announcements_seed.sql`.

### Apply the migration (local only)

1. Start the local Supabase stack: `supabase start`
2. Open the local SQL editor (http://localhost:54323) and paste `announcements_migration.sql`.
3. Run the SQL. This will:
   - Add `department_head` to `profiles.role`
   - Create the `public.announcements` table, indexes, triggers, and RLS policies
   - Create the `get_my_role()` helper function
   - Create `announcement-images` and `announcement-attachments` storage buckets

### Seed local data (local only — DO NOT run on production)

1. After applying the migration, find a real admin user UUID:  
   `SELECT id, email FROM auth.users LIMIT 10;`
2. Open `announcements_seed.sql`, replace `'00000000-0000-0000-0000-000000000001'` with the real UUID.
3. Paste and run in the local SQL editor.

### Role → permissions map

| Role | View Public | View Role-Gated | Post (Draft/Pending) | Approve & Publish | Pin / Urgent |
|---|---|---|---|---|---|
| `anon` | ✅ Public only | ❌ | ❌ | ❌ | ❌ |
| `student` | ✅ | Students | ❌ | ❌ | ❌ |
| `teacher` | ✅ | Teachers | ❌ | ❌ | ❌ |
| `parent` | ✅ | Parents | ❌ | ❌ | ❌ |
| `department_head` | ✅ | All auth | ✅ (pending only) | ❌ | ❌ |
| `admin` | ✅ | All incl. drafts | ✅ | ✅ | ✅ |

A `department_head` who submits with `status='published'` will have it silently downgraded to `'pending'` by the `trg_announcements_enforce_permissions` trigger.

### Assign the department_head role

No signup flow — set manually:

```sql
UPDATE public.profiles SET role = 'department_head' WHERE id = '<user-uuid>';
```

### Add a new category

Edit the CHECK constraint in `announcements_migration.sql`:

```sql
-- Change:
check (category in ('General', 'Academic', 'Events', 'Advisory', 'Memo'))
-- To (example):
check (category in ('General', 'Academic', 'Events', 'Advisory', 'Memo', 'Sports'))
```

Then also add the new value to the `CATEGORIES` arrays in:
- `src/components/AnnouncementsSection.vue`
- `src/views/AnnouncementsView.vue`
- `src/views/AdminAnnouncementsView.vue`

Re-apply the migration locally (`ALTER TABLE … DROP CONSTRAINT … ADD CONSTRAINT …`).

### Run RLS tests (local only)

```sh
supabase test db
```

This runs `supabase/tests/announcements_rls_test.sql` using pgTAP (included in the Supabase local stack).

### Run DOMPurify sanitization tests

```sh
# Requires a DOM environment (jsdom):
npm install --save-dev jsdom
# Then uncomment the JSDOM block in tests/announcements-sanitize.test.js
node tests/announcements-sanitize.test.js
```

### Rollback instructions

```sh
# 1. Switch back to main
git checkout main

# 2. Apply the down migration (local only):
#    Uncomment and run the /* DOWN MIGRATION */ block at the bottom of
#    announcements_migration.sql in your local SQL editor.
#    This drops: public.announcements, get_my_role(), set_updated_at(),
#    enforce_post_permissions(), and reverts profiles.role check constraint.
#
#    Storage buckets must be removed manually in the Supabase Storage dashboard.

# 3. Delete the feature branch (after confirming you no longer need it):
git branch -d feature/announcements
```
