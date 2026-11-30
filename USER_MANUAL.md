# LASER-Web v3 — User Manual

> **LASER-Web** is the official online portal of **Las Piñas East National High School (LPENHS)**.  
> It provides grade management, student profiles, attendance tracking, and school information in one place.

---

## Table of Contents

1. [Accessing the Portal](#1-accessing-the-portal)
2. [Logging In](#2-logging-in)
3. [Admin Guide](#3-admin-guide)
4. [Teacher Guide](#4-teacher-guide)
5. [Adviser Guide](#5-adviser-guide)
6. [Student Guide](#6-student-guide)
7. [Logging Out](#7-logging-out)
8. [Public Pages](#8-public-pages)
9. [Troubleshooting](#9-troubleshooting)

---

## 1. Accessing the Portal

Open your web browser and go to the school portal URL. The homepage displays school announcements, a photo carousel, and navigation links to public information.

> The portal works best on modern browsers: Chrome, Edge, or Firefox.

---

## 2. Logging In

Click the **Login** button in the navigation bar or visit `/login`.

### For Teachers

1. Click **Sign in with Google**.
2. Use your **DepEd email** (`your.name@deped.gov.ph`).
3. You will be automatically taken to the Teacher Dashboard.

### For Students

1. Click **Sign in with Google**.
2. Use your **school-issued student email** (`your.name@depedlaspinas.ph`).
3. You will be taken to the Student Dashboard.

> **Test / non-domain accounts:** If your email is on the approved test list, you can sign in with email and password instead.

### For Administrators

1. Choose the **Admin** tab on the login page.
2. Enter your admin email and password.
3. Click **Login**.

> Admin accounts are created manually by the system administrator. You cannot self-register as admin.

### Login Errors

| Error | What to do |
|---|---|
| "Email not allowed for this role" | Make sure you are using the correct email address for your role |
| "Invalid login credentials" | Check your password. Contact the admin if locked out |
| Blank page after Google sign-in | Refresh the page; if it persists, clear browser cookies and try again |

---

## 3. Admin Guide

After logging in as admin, you are taken to the **Admin Control Center** at `/admin`.

The dashboard has six tabs:

### Tab 1 — Teachers & Assignments

**What you can do:**
- View all registered teachers with their subject assignments grouped by section
- Search teachers by name or email
- Add a new teacher (name, email, role: subject teacher or adviser)
- Edit an existing teacher's name, email, or role
- Delete a teacher record
- Assign a teacher to a section and subject (school year is tracked)
- Edit or remove an existing subject assignment
- Collapse/expand each teacher row to view their section-subject details

**To add a teacher:**
1. Fill in the name, email, and role in the Add Teacher form at the top of the table.
2. Click **Add Teacher**.

**To assign a subject:**
1. In the **Map Subject Assignment** panel, select the teacher, section, and subject from the dropdowns.
2. Click **Assign Subject**.

**To edit a teacher or assignment:**
- Click **Edit** on a teacher row to update their details.
- Click the **✎** (pencil) icon on a subject tag to update that assignment.
- Click **×** on a subject tag to remove that assignment.

---

### Tab 2 — Advisers & Sections

**What you can do:**
- View all adviser-to-section mappings including teacher email, section, and school year
- Add a new adviser mapping (select teacher from dropdown, enter section and school year)
- Edit an existing adviser mapping
- Remove an adviser mapping

**To assign an adviser:**
1. Select the teacher from the dropdown, enter the section, and enter the school year (e.g., `2026-2027`).
2. Click **Add Adviser Mapping**.

> Note: For a teacher to access the Adviser Dashboard, their email must be mapped to a section here.

---

### Tab 3 — Students Roster

**What you can do:**
- View all students, filterable by section
- Add a new student (LRN, name, sex, section, birthday, grade level)
- Edit a student's details inline (LRN, name, sex, section, birthday, grade level)
- Transfer a student to a different section
- Delete a student record
- Print a student's **SF9 Report Card** directly from the roster

**To add a student:**
1. Fill in the student form at the top of the tab (LRN, name, sex, section, birthday, grade level).
2. Click **Add Student**.

**To filter by section:**
Use the section dropdown to show only students in a specific class.

**To edit a student:**
Click **Edit** on a student row to update their information, then click **Save**.

**To print an SF9 card:**
Click **Print Card** on a student row. The system will fetch grades, attendance, adviser comments, and class days, then open a print-ready SF9 card in a new window.

---

### Tab 4 — Grades Registry

**What you can do:**
- View all grade submissions across all subjects, sections, and terms
- Filter by section, subject, and term

Use the dropdown filters to narrow the list. Each row shows the student's LRN, subject, term, grade, and which teacher submitted it.

---

### Tab 5 — Term Summary Matrix

**What you can do:**
- View a full all-terms grade matrix for a selected section
- See each student's grade per subject for Term 1, Term 2, and Term 3, their subject average, and a final general average

Select a section from the dropdown. The table shows one row per student with columns for all subjects (Filipino, English, Mathematics, Science, AP, ValuesEd, TLE, MA, PEH) broken down by term, with computed averages per subject and a final general average.

---

### Tab 6 — Learning Materials

**What you can do:**
- View all learning materials posted by any teacher
- Add new materials (type, subject, term, title, URL, section)
- Delete any material

**To add a material:**
1. Select the type (ADM or Reviewer), fill in subject, term, title, and URL.
2. Optionally specify a section (leave blank to share with all sections).
3. Click **Post Material**.

---

## 4. Teacher Guide

After logging in as a teacher, you are taken to the **Teacher Dashboard** at `/teacher`.

The dashboard has two tabs: **Grades** and **Learning Materials**.

### Grades Tab

#### Entering Grades

1. In the **Subject Grades Entry** section, choose the subject you teach from the dropdown.
2. Select the section.
3. The student list for that section appears.
4. Enter a numeric grade for each student.
5. Click **Submit Grades**.

> Grades are saved per term. Make sure the correct term is selected before submitting.

#### User Manual (In-App)

Click **📖 User Manual** in the Grades tab to open a detailed in-app guide on the grade entry process.

#### Adviser Link

If you are also assigned as an adviser, a blue banner with an **Open Adviser Dashboard** button will appear at the top of the Grades tab. Click it to go to the Adviser Dashboard and manage your advisory section.

---

### Learning Materials Tab

#### Posting a Material

1. Click the **Learning Materials** tab.
2. Select the type (ADM — Alternative Delivery Module, or Reviewer).
3. Fill in: subject, term (1st, 2nd, or 3rd), title, and URL (link to the file).
4. Optionally enter a section to target a specific class; leave blank to share with all sections.
5. Click **Post Material**.

#### Managing Your Posted Materials

Your posted materials are listed in a table below the form, showing type, subject, term, title, link, and section. Click **Delete** to remove a material.

> Only materials you submitted are shown here. Admins can see all materials.

---

## 5. Adviser Guide

The Adviser Dashboard is at `/adviser`. It is accessible to teachers who have an advisory section assigned by the admin.

The dashboard has three tabs: **Student Roster**, **Attendance Records**, and **Teacher's Comments**.

### Student Roster Tab

Your advisory students are listed in two side-by-side tables: **Male** and **Female**, sorted alphabetically.

Each row shows:
- Number
- Name
- LRN (Learner Reference Number)
- Grade Level
- Birthdate
- Actions (Edit, Delete, Print Card)

#### Adding a Student

1. Fill in the LRN, name, sex, birthday, and grade level in the toolbar at the top.
2. Click **Add +**.

The student is automatically enrolled in your advisory section.

#### Editing Student Information

1. Click the **Edit** button on a student row.
2. Update the name, sex, LRN, grade level, or birthdate inline.
3. Click **Save** to confirm, or **Cancel** to discard.

#### Deleting a Student

Click **Del** on a student row. A confirmation prompt will appear before deletion.

#### Printing an SF9 Card

Click **Print Card** on a student row. The system loads the student's grades, attendance, adviser comments, and class days, then generates a print-ready **School Form 9 (SF9) Learner's Performance Report** in a new window. Click print from the browser to complete.

The SF9 card includes:
- Learner info (name, grade level, section)
- Term grades per subject and final averages with Pass/Fail remarks
- General average and overall promotion remark (PROMOTED / RETAINED)
- Attendance by month
- Teacher's comments per term
- Parent/Guardian signature blocks
- Certificate of Transfer section

#### Navigation Links

- **View Term Grades Summary →** — Opens the Term Grade view for a summary matrix of your section's grades.
- **TEACHER DASHBOARD →** — Returns to the Teacher Dashboard for grade entry.

---

### Attendance Records Tab

Track monthly attendance for your advisory section.

#### Setting Class Days

In the **No. of Class Days** row at the top of the table, enter the total number of school days for each month (JUN–APR). Values are saved automatically when you click out of a field.

#### Recording Student Attendance

For each student and each month, enter the number of days the student was **present**. The system automatically calculates days absent (class days minus days present). Values are saved automatically on blur (click out of the field).

> An amber pulsing dot appears on a cell while it is saving.

#### School Year Filter

Use the **School Year** dropdown in the toolbar to switch between school years (e.g., `2026-2027`). Changing the school year reloads attendance data for that year.

---

### Teacher's Comments Tab

Write per-student, per-term comments to be printed on SF9 cards.

#### Selecting Term and School Year

Use the **School Year** and **Term** selectors at the top of the tab to choose which term's comments you are editing.

#### Writing a Comment

Click inside a student's text area and type or paste a comment. Comments are saved automatically when you click out of the text box.

#### Using Suggested Comments

A collapsible **Suggested Comments** panel provides ready-made comment phrases organized by term and performance band (90–100 Excellent, 85–89 Very Good, 80–84 Good, 75–79 Satisfactory, Below 75 Needs Improvement):

1. Click inside a student's text box to focus it (the panel will show the student's name as the target).
2. Expand the **Suggested Comments** panel.
3. Click any suggestion to apply it to the focused student's comment box and save it immediately.

> Comments are saved per student, per term, per school year and will appear on printed SF9 cards.

---

## 6. Student Guide

After logging in, you are taken to the **Student Dashboard** at `/student`.

The dashboard has five tabs: **Profile**, **Term Card**, **ADM**, **Lesson Guides**, and **Reviewers**.

### Profile Tab

#### Viewing Your Profile

Your current saved information is displayed:
- Full name
- Address
- Contact number
- Guardian name
- Year level
- Section

#### Editing Your Profile

1. Scroll to the **Edit Profile** form.
2. Update any of the following fields: Name, Address, Contact Number, Guardian, Year, Section.
3. Click **Save Profile**.

A success message confirms your changes were saved.

> Contact your adviser or admin if your section or year level is incorrect — section and year are also editable from the admin panel.

---

### Term Card Tab

View your **SF9 Learner's Performance Report** (report card) directly in the portal.

The term card shows:
- Your personal information (name, grade level, section)
- Term grades per subject for Term 1, Term 2, and Term 3
- Subject averages and final grade per subject with Pass/Fail remarks
- General average and overall remark
- Attendance grid (monthly class days, days present, days absent)
- Teacher's comments per term
- Parent/Guardian signature blocks
- Certificate of Transfer and cancellation sections

#### Printing Your Term Card

Click the **🖨 Print** button at the top-right of the tab to print your SF9 card. The rest of the page (navigation, headers) will be hidden — only the card is printed.

> Grades are submitted by your teachers. If a subject grade is missing, ask the relevant teacher to check their submission.

---

### Learning Materials Tabs (ADM, Lesson Guides, Reviewers)

Your teachers and the admin post learning resources that you can access here.

- **ADM** — Alternative Delivery Modules posted for your section or school-wide.
- **Lesson Guides** — Lesson guides for your subjects.
- **Reviewers** — Reviewer materials for your sections.

Each material shows the subject, term, title, and a link to the file. Click the link to open the resource.

> Materials are filtered to show only those applicable to your section (or shared with all sections).

---

## 7. Logging Out

Click your name or the **Logout** button in the navigation bar. You will be signed out and returned to the home page.

---

## 8. Public Pages

These pages are accessible without logging in.

| Page | What it shows |
|---|---|
| **Home** (`/`) | Welcome carousel, school highlights, "Get Started" guide |
| **About** (`/about`) | School history and profile |
| **Organizational Chart** (`/organizational-chart`) | Staff hierarchy |
| **Departments** (`/department/:subject`) | Information about each subject department |
| **Offices** (`/office/:name`) | Information about administrative offices (Principal, Guidance, Records, etc.) |
| **Contact** (`/contact`) | Support contact form |

---

## 9. Troubleshooting

### I can't log in with Google

- Make sure you are using the correct email address (DepEd email for teachers, school student email for students).
- Pop-ups must be allowed in your browser for Google OAuth to work.
- Try a different browser or clear your cookies.

### I was redirected to the wrong dashboard

- Sign out and sign in again.
- If the problem continues, contact the admin — your profile role may need to be corrected in the system.

### My grades are not showing on my term card

- Confirm your section is correct in your profile.
- Ask your teacher to check whether grades have been submitted for that term and subject.

### I can't access the Adviser Dashboard

- Your email must be mapped to a section by the admin under **Advisers & Sections**.
- Contact the admin if you believe you should have adviser access.

### Attendance data is not saving

- Make sure you are clicking out of the input field (blur) — attendance saves on blur, not on keypress.
- Check your internet connection. A pulsing amber dot indicates the system is saving.
- If the error message appears, note it and report it to the IT coordinator.

### The SF9 print card is missing grades or comments

- Grades must be submitted by subject teachers before they appear on the SF9.
- Attendance must be entered in the **Attendance Records** tab.
- Comments must be entered in the **Teacher's Comments** tab.
- All three must be completed for a full SF9 printout.

### Learning materials are not visible to students

- Verify the material was posted with the correct section (or left blank for all sections).
- The student must be enrolled in the matching section in the system.

### The page is blank or shows an error

- Refresh the browser (F5 or Ctrl+R).
- Check your internet connection.
- Try signing out and signing back in.
- If the problem persists, report it to the school's IT coordinator.
