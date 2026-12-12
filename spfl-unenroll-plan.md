# SPFL Unenroll Plan

## Overview

Add an "Unenroll from SPFL" panel to the Admin Dashboard, directly below the existing "Assign SPFL" panel. The panel lets an admin pick a section, see all currently enrolled SPFL students, select any subset (or use "Unenroll All" to select everyone at once), and confirm removal. Unenrolling a student deletes all 3 grade rows (`term 1`, `term 2`, `term 3`) for that student's LRN with `subject = 'SPFL'` in the `grades` table.

No backend changes are needed — the system uses direct Supabase calls.

---

## Sub-Task 1 — Add reactive state for the unenroll panel

**Intent:** Define the Vue `ref` and `computed` values needed to drive the unenroll UI, mirroring the existing SPFL enrollment state block.

**Expected Outcomes:**
- Four new `ref` values exist in `<script setup>` near the existing SPFL state block (lines 72–77 of `AdminDashboard.vue`).
- One new `computed` that returns only the enrolled students for the selected section.

**Todo List:**
1. After the existing SPFL state block (after line 77), add:
   - `const spflUnenrollPanel = ref(false)`
   - `const spflUnenrollSection = ref('')`
   - `const spflUnenrollSelected = ref([])` — array of LRN strings
   - `const spflUnenrolling = ref(false)`
2. Add computed `spflEnrolledSectionStudents` — filters `students.value` by `spflUnenrollSection.value` and then keeps only those whose LRN is in `spflEnrolledLrns` (the existing computed Set).

**Relevant Context:**
- Existing state block: `AdminDashboard.vue` lines 72–87
- `spflEnrolledLrns` computed (line 82) can be reused directly — no duplication needed.

**Status:** [ ] pending

---

## Sub-Task 2 — Add unenroll helper functions

**Intent:** Add `toggleSpflUnenroll`, `selectAllSpflUnenroll` (which also covers "Unenroll All"), and `unenrollSpfl` functions immediately after the existing `assignSpfl` function (line 148).

**Expected Outcomes:**
- `toggleSpflUnenroll(lrn)` toggles an LRN in `spflUnenrollSelected`.
- `selectAllSpflUnenroll()` toggles between all-selected and none-selected for the enrolled students in the chosen section — this is what powers the "Unenroll All" button.
- `unenrollSpfl()` deletes all SPFL grade rows for each selected LRN + section + school year, then clears selection and calls `fetchGrades()`.

**Todo List:**
1. Add `toggleSpflUnenroll(lrn)` — mirrors `toggleSpflStudent`.
2. Add `selectAllSpflUnenroll()` — if all enrolled LRNs for the section are already selected, deselect all; otherwise select all. This is the "Unenroll All" toggle.
3. Add `async unenrollSpfl()`:
   - Guard: if no students selected, set `errorMessage` and return.
   - Set `spflUnenrolling.value = true`.
   - For each selected LRN, run:
     ```
     supabase.from('grades').delete()
       .eq('lrn', lrn)
       .eq('subject', 'SPFL')
       .eq('section', spflUnenrollSection.value)
       .eq('school_year', '2026-2027')
     ```
   - On any error, set `errorMessage` and stop.
   - On success: call `showSuccess(...)`, clear `spflUnenrollSelected`, call `fetchGrades()`.
   - Always reset `spflUnenrolling.value = false`.

**Relevant Context:**
- Mirror pattern of `assignSpfl` (lines 108–148).
- `showSuccess`, `errorMessage`, `fetchGrades` are already available in the component.

**Status:** [ ] pending

---

## Sub-Task 3 — Add the Unenroll SPFL panel UI

**Intent:** Insert the unenroll panel HTML block directly after the closing `</div>` of the existing SPFL enrollment panel (after line 1285), before the grade filter grid at line 1287.

**Expected Outcomes:**
- A collapsible panel with a red/rose accent (to visually distinguish it from the amber enrollment panel) appears below the enrollment panel.
- Panel contains: section selector, student list (only enrolled students shown), "Select All / Deselect All" toggle button, an "Unenroll All" shortcut button, and a "Unenroll Selected" action button.
- Students in the list show their name, LRN, and a checkbox.
- The action button is disabled when no students are selected or the section is empty or the operation is in progress.

**Todo List:**
1. After line 1285 (`</div>` closing the enrollment panel's outer wrapper), insert the unenroll panel block:
   - Outer container: `bg-white rounded-xl border border-rose-200 shadow-sm overflow-hidden`
   - Toggle button: `🗑️ Unenroll Students from SPFL` label, same collapse pattern as the enroll panel using `spflUnenrollPanel`.
   - Inside panel: section `<select>` bound to `spflUnenrollSection` using `uniqueSections`.
   - Student list (shown when `spflEnrolledSectionStudents.length > 0`): header row with count + "Select All / Deselect All" button tied to `selectAllSpflUnenroll`; scrollable list of checkboxes bound to `toggleSpflUnenroll`.
   - Empty state message when section selected but no enrolled students found.
   - Footer buttons row: "Clear" (clears `spflUnenrollSelected`), "Unenroll All" (calls `selectAllSpflUnenroll` to select all then immediately calls `unenrollSpfl`), "Unenroll Selected" (calls `unenrollSpfl`, disabled when nothing selected).

**Relevant Context:**
- Mirror the enrollment panel UI structure at lines 1208–1285.
- Use `spflEnrolledSectionStudents` computed (from Sub-Task 1) to filter the displayed list.

**Status:** [ ] pending
