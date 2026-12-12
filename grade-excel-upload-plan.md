# Grade Excel Upload — Plan

## Overview

Teachers currently enter grades one-by-one in `GradeEntry.vue`. This feature adds an **"Upload Excel"** button alongside the existing manual input, letting a teacher upload a `.xlsx` file with two columns (`LRN` and `Grade`) to bulk-fill the grade sheet. The upload respects the teacher's currently-selected assignment (section + subject) and term — identical to the manual flow.

**Scope:** Changes are confined to `src/components/GradeEntry.vue` and `package.json` (new `xlsx` dependency). No DB schema changes needed.

---

## Sub-Tasks

---

### Sub-Task 1 — Add SheetJS (xlsx) dependency

**Status:** `[ ] pending`

**Intent**
The app has no Excel parsing library. SheetJS (`xlsx`) is the standard browser-compatible library for parsing `.xlsx` files client-side without a server.

**Expected Outcomes**
- `xlsx` appears in `package.json` dependencies.
- `node_modules/xlsx` is installed.

**Todo List**
1. Run `npm install xlsx` in the project root.
2. Confirm `package.json` lists `"xlsx"` under `dependencies`.

**Relevant Context**
- [`package.json`](package.json) — currently has no Excel library.

---

### Sub-Task 2 — Add Excel upload UI and logic to GradeEntry.vue

**Status:** `[ ] pending`

**Intent**
Extend the existing `GradeEntry.vue` component with:
1. An **"Upload Excel"** button that opens a hidden `<input type="file" accept=".xlsx,.xls">`.
2. A **parse + validate** step using SheetJS that reads the first sheet, extracts rows with `LRN` and `Grade` columns, and validates each grade (0–100 numeric, LRN exists in the current `students` roster).
3. A **preview panel** showing the parsed rows (with any validation errors highlighted) so the teacher can confirm before saving.
4. A **"Confirm Import"** button that fills the existing `grades` reactive object (same object the manual inputs use) and calls the existing `saveGrades()` function — no new Supabase logic.

**Expected Outcomes**
- An "Upload Excel" button appears in the grade entry toolbar, next to or below the existing "Save Grades" button.
- Uploading a file with two columns (`LRN`, `Grade`) populates the grade sheet.
- A **preview modal/panel** appears before any data is saved, showing all parsed rows in a table.
- Rows where the LRN is **not found in the loaded student roster** are highlighted in red with the label "LRN not found in roster" — the teacher can see exactly which rows will be skipped.
- Rows where the grade is **not a number between 0 and 100** are highlighted in red with the label "Invalid grade".
- A summary line shows how many rows will import vs. how many will be skipped.
- The teacher can either **Confirm Import** (saves valid rows, skips red rows) or **Cancel** (discards the file entirely).
- Confirming the import triggers the existing `saveGrades()` upsert — same conflict key `(lrn, subject, term, section, school_year)`. Existing grades for the same student/subject/term are **overwritten** by the uploaded value.
- A template download link (CSV format) is provided so teachers know the expected column names.

**Todo List**
1. Import `read` and `utils` from `xlsx` at the top of `GradeEntry.vue`.
2. Add reactive state: `xlsxPreview` (array of `{ lrn, grade, error }`), `xlsxPanelOpen` (bool), `xlsxFileName` (string).
3. Add a hidden `<input type="file" ref="fileInput" accept=".xlsx,.xls">` and an "📂 Upload Excel" button that triggers `fileInput.click()`.
4. Add `handleFileUpload(event)` function:
   - Read the file with `FileReader` → `XLSX.read(data, { type: 'binary' })`.
   - Take the first worksheet, convert to JSON with `XLSX.utils.sheet_to_json`.
   - Expect columns `LRN` and `Grade` (case-insensitive header match).
   - For each row: check the LRN exists in `students.value`; check grade is a number 0–100.
   - Build `xlsxPreview` entries: `{ lrn, name (looked up), grade, error: null | 'LRN not found in roster' | 'Invalid grade' }`.
   - Set `xlsxPanelOpen = true` to show the preview regardless of errors (teacher must review).
5. Add `confirmImport()` function:
   - For each preview row without an error, set `grades.value[row.lrn] = row.grade`.
   - Close the preview panel.
   - Call `saveGrades()`.
6. Add a "Download Template" anchor that generates a CSV blob with headers `LRN,Grade` for teachers to use as a starting point.
7. Add the preview panel UI: a compact table with LRN, Name (looked up from `students.value`), Grade, and an error badge for invalid rows. Include a "Confirm Import" button and a "Cancel" button.

**Relevant Context**
- [`src/components/GradeEntry.vue`](src/components/GradeEntry.vue) — the target file. `grades` is a `ref({})` keyed by LRN. `saveGrades()` already handles upsert. `students.value` is the loaded roster.
- The existing `saveGrades()` upsert conflict key: `lrn,subject,term,section,school_year`.
- The teacher must select their assignment and term **before** uploading — same requirement as today.

---

## Notes

- Excel file must have headers `LRN` and `Grade` in the first row (any sheet order).
- Only the teacher's currently-selected assignment context (section, subject, term, school_year) is used — the file does NOT need those columns.
- **Mismatch handling:** Unmatched LRNs and invalid grades are shown in red in the preview table. The teacher sees the problem before anything is saved and decides whether to proceed. Valid rows always import; errored rows are always skipped.
- **Overwrite behavior:** If a grade already exists in the DB for the same student/subject/term, the uploaded value replaces it (upsert). This matches the manual edit behavior.
- No server-side code changes needed; parsing is entirely in-browser.
- The `xlsx` package is well-maintained and tree-shakeable; bundle impact is acceptable.
