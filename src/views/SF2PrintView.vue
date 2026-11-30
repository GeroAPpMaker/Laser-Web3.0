<script setup>
/**
 * SF2PrintView.vue
 * School Form 2 – Daily Attendance Report of Learners
 *
 * Route:  /sf2-print?section=STEM-A&month=JUN&school_year=2026-2027
 * Access: adviser / admin only (enforced by router meta)
 *
 * Data sources (Supabase):
 *   attendance_daily   – lrn, section, school_year, date 'YYYY-MM-DD', status 'P'|'A'|'T'|'C'
 *   students           – lrn, name, sex, grade_level, section, status, dropped_out_date
 *   adviser_sections   – teacher_email → section, grade_level
 *   teachers           – email → name   (adviser signature)
 *   school_settings    – school_head
 */
import { ref, computed, onMounted } from 'vue'
import { useRoute } from 'vue-router'
import { supabase } from '../supabase.js'

// ─────────────────────────────────────────────────────────────
// Constants
// ─────────────────────────────────────────────────────────────
const SCHOOL_NAME = 'LAS PIÑAS EAST NATIONAL HIGH SCHOOL'
const SCHOOL_ID   = '304443'
const DIVISION    = 'Las Piñas City'

const MONTH_NAMES = {
  JUN:'June', JUL:'July', AUG:'August', SEP:'September',
  OCT:'October', NOV:'November', DEC:'December',
  JAN:'January', FEB:'February', MAR:'March', APR:'April',
}
// Month number (1-based) for calendar arithmetic
const MONTH_NUM = {
  JAN:1, FEB:2, MAR:3, APR:4,
  JUN:6, JUL:7, AUG:8, SEP:9, OCT:10, NOV:11, DEC:12,
}
// getDay() → SF2 column header abbreviation (0=SUN..6=SAT)
const WEEKDAY_ABBR = ['', 'M', 'T', 'W', 'TH', 'F', '']

// ─────────────────────────────────────────────────────────────
// Route params
// ─────────────────────────────────────────────────────────────
const route = useRoute()
const qSection    = computed(() => route.query.section     || '')
const qMonth      = computed(() => route.query.month       || '')
const qSchoolYear = computed(() => route.query.school_year || '2026-2027')

// ─────────────────────────────────────────────────────────────
// Reactive state
// ─────────────────────────────────────────────────────────────
const loading     = ref(true)
const error       = ref('')
const students    = ref([])   // { lrn, name, sex, grade_level, status, dropped_out_date }
const dailyMap    = ref({})   // { lrn: { 'YYYY-MM-DD': 'P'|'A'|'T'|'C' } }
const adviserName = ref('')
const gradeLevel  = ref('')
const schoolHead  = ref('')

// ─────────────────────────────────────────────────────────────
// Computed: school days in this month (Mon–Fri, capped at 25)
// ─────────────────────────────────────────────────────────────
const schoolDays = computed(() => {
  const mon = MONTH_NUM[qMonth.value]
  if (!mon) return []
  const syStart = parseInt(qSchoolYear.value.split('-')[0], 10)
  const year    = mon >= 6 ? syStart : syStart + 1
  const days    = []
  const d       = new Date(year, mon - 1, 1)
  while (d.getMonth() === mon - 1 && days.length < 25) {
    const dow = d.getDay() // 0=Sun … 6=Sat
    if (dow >= 1 && dow <= 5) {
      days.push({
        date: `${year}-${String(mon).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`,
        day : d.getDate(),
        abbr: WEEKDAY_ABBR[dow],
      })
    }
    d.setDate(d.getDate() + 1)
  }
  return days
})

// Total columns in the grid: No + Name + 25 day cols + ABSENT + TARDY + REMARK
const TOTAL_COLS = computed(() => 1 + 1 + 25 + 2 + 1)

// Number of blank padding columns to fill up to 25 day slots
const padCount = computed(() => Math.max(0, 25 - schoolDays.value.length))

// ─────────────────────────────────────────────────────────────
// Split by sex (already ordered by sex then name from DB)
// ─────────────────────────────────────────────────────────────
const males   = computed(() => students.value.filter(s => s.sex === 'M'))
const females = computed(() => students.value.filter(s => s.sex === 'F'))

// ─────────────────────────────────────────────────────────────
// Cell helpers
// ─────────────────────────────────────────────────────────────
function cellStatus(lrn, date) {
  return dailyMap.value[lrn]?.[date] ?? 'P'
}
function isAbsent(lrn, date)  { return cellStatus(lrn, date) === 'A' }
function isTardy(lrn, date)   { return cellStatus(lrn, date) === 'T' }
function isCutting(lrn, date) { return cellStatus(lrn, date) === 'C' }

// ─────────────────────────────────────────────────────────────
// Per-learner totals for the month
// ─────────────────────────────────────────────────────────────
function totalAbsent(lrn) {
  return schoolDays.value.filter(d => isAbsent(lrn, d.date)).length
}
function totalTardy(lrn) {
  return schoolDays.value.filter(d => isTardy(lrn, d.date)).length
}
function remark(lrn) {
  const s = students.value.find(x => x.lrn === lrn)
  if (!s) return ''
  if (s.status === 'dropped' || s.status === 'dropped_out') return 'Dropped'
  if (s.transferred_date) return 'Transferred'
  return ''
}

// ─────────────────────────────────────────────────────────────
// Per-day column totals (count of absences for the day)
// The SF2 "TOTAL Per Day" row shows how many learners were absent that day.
// ─────────────────────────────────────────────────────────────
function dayAbsentCount(group, date) {
  return group.filter(s => isAbsent(s.lrn, date)).length
}

// ─────────────────────────────────────────────────────────────
// Summary section computed values
// ─────────────────────────────────────────────────────────────
const summaryEnrolled = computed(() => ({
  m: males.value.length,
  f: females.value.length,
  t: students.value.length,
}))

const summaryAbsent = computed(() => {
  const mAbs = males.value.reduce(
    (sum, s) => sum + schoolDays.value.filter(d => isAbsent(s.lrn, d.date)).length, 0)
  const fAbs = females.value.reduce(
    (sum, s) => sum + schoolDays.value.filter(d => isAbsent(s.lrn, d.date)).length, 0)
  return { m: mAbs, f: fAbs, t: mAbs + fAbs }
})

const summaryPresent = computed(() => ({
  m: males.value.length    * schoolDays.value.length - summaryAbsent.value.m,
  f: females.value.length  * schoolDays.value.length - summaryAbsent.value.f,
  t: students.value.length * schoolDays.value.length - summaryAbsent.value.t,
}))

const attendanceRate = computed(() => {
  function rate(present, enrolled) {
    const denom = enrolled * schoolDays.value.length
    if (!denom) return '0.00'
    return ((present / denom) * 100).toFixed(2)
  }
  return {
    m: rate(summaryPresent.value.m, males.value.length),
    f: rate(summaryPresent.value.f, females.value.length),
    t: rate(summaryPresent.value.t, students.value.length),
  }
})

// ─────────────────────────────────────────────────────────────
// Tardy totals for "TOTAL Per Day" row (optional column display)
// ─────────────────────────────────────────────────────────────
const maleTardyTotal    = computed(() => males.value.reduce((s, x) => s + totalTardy(x.lrn), 0))
const femaleTardyTotal  = computed(() => females.value.reduce((s, x) => s + totalTardy(x.lrn), 0))
const combinedTardyTotal = computed(() => maleTardyTotal.value + femaleTardyTotal.value)

// ─────────────────────────────────────────────────────────────
// Data fetch
// ─────────────────────────────────────────────────────────────
onMounted(async () => {
  if (!qSection.value || !qMonth.value) {
    error.value = 'Missing section or month query parameters.'
    loading.value = false
    return
  }
  try {
    const { data: { user } } = await supabase.auth.getUser()
    if (!user) throw new Error('Not authenticated.')

    // 1. Students in this section, sorted males-first then alphabetically
    const { data: stData, error: stErr } = await supabase
      .from('students')
      .select('id, lrn, name, sex, grade_level, section, status, dropped_out_date, transferred_date')
      .eq('section', qSection.value)
      .order('sex')   // 'F' sorts before 'M', so we'll flip below if needed
      .order('name')
    if (stErr) throw stErr
    // Ensure males come first to match SF2 layout
    const rawStudents = stData || []
    students.value = [
      ...rawStudents.filter(s => s.sex === 'M'),
      ...rawStudents.filter(s => s.sex === 'F'),
    ]

    // 2. Grade level
    gradeLevel.value = rawStudents[0]?.grade_level || ''
    if (!gradeLevel.value) {
      const { data: asData } = await supabase
        .from('adviser_sections')
        .select('grade_level')
        .eq('section', qSection.value)
        .maybeSingle()
      gradeLevel.value = asData?.grade_level || ''
    }

    // 3. Daily attendance for this section / month / school_year
    const mon      = MONTH_NUM[qMonth.value]
    const syStart  = parseInt(qSchoolYear.value.split('-')[0], 10)
    const year     = mon >= 6 ? syStart : syStart + 1
    const monthStr = String(mon).padStart(2, '0')
    const dateFrom = `${year}-${monthStr}-01`
    const lastDay  = new Date(year, mon, 0).getDate()  // day 0 of next month = last day of this month
    const dateTo   = `${year}-${monthStr}-${String(lastDay).padStart(2, '0')}`

    const { data: adData, error: adErr } = await supabase
      .from('attendance_daily')
      .select('lrn, date, status')
      .eq('section', qSection.value)
      .eq('school_year', qSchoolYear.value)
      .gte('date', dateFrom)
      .lte('date', dateTo)
    if (adErr) throw adErr

    const dm = {}
    ;(adData || []).forEach(r => {
      if (!dm[r.lrn]) dm[r.lrn] = {}
      dm[r.lrn][r.date] = r.status
    })
    dailyMap.value = dm

    // 4. Adviser name
    const { data: tData } = await supabase
      .from('teachers')
      .select('name')
      .eq('email', user.email)
      .maybeSingle()
    adviserName.value = tData?.name || user.email

    // 5. School head (optional table, fail silently)
    const { data: shData } = await supabase
      .from('school_settings')
      .select('school_head')
      .maybeSingle()
    schoolHead.value = shData?.school_head || ''

  } catch (e) {
    error.value = e.message || 'Failed to load SF2 data.'
  } finally {
    loading.value = false
  }
})

function triggerPrint() { window.print() }
</script>

<template>
  <!-- ═══════════════════════════════════════════════════════
       SCREEN UI: toolbar + print button (hidden when printing)
  ════════════════════════════════════════════════════════════ -->
  <div class="screen-only sf2-screen-wrapper">
    <div v-if="loading" class="sf2-loading">Loading SF2 data…</div>
    <div v-else-if="error" class="sf2-error">{{ error }}</div>
    <template v-else>
      <div class="sf2-toolbar">
        <span class="sf2-toolbar-info">
          SF2 · {{ qSection }} · {{ MONTH_NAMES[qMonth] }} {{ qSchoolYear }}
        </span>
        <button class="sf2-print-btn" @click="triggerPrint">🖨 Print SF2</button>
      </div>
      <p class="sf2-hint">Output is A4 landscape. Use your browser's Print dialog → Layout: Landscape.</p>
    </template>
  </div>

  <!-- ═══════════════════════════════════════════════════════
       PRINT DOCUMENT  (also shown as screen preview)
  ════════════════════════════════════════════════════════════ -->
  <div v-if="!loading && !error" class="sf2-doc">

    <!-- ── PAGE HEADER ───────────────────────────────────── -->
    <table class="sf2-header-table">
      <tr>
        <td class="sf2-logo-cell">
          <div class="sf2-logo-box">DepEd<br>Logo</div>
        </td>
        <td class="sf2-header-center">
          <div class="sf2-republic">Republic of the Philippines</div>
          <div class="sf2-deped">Department of Education</div>
          <div class="sf2-region">Region IV-A (CALABARZON)</div>
          <div class="sf2-division">Schools Division of {{ DIVISION }}</div>
          <div class="sf2-form-title">SCHOOL FORM 2 (SF2)</div>
          <div class="sf2-form-subtitle">Daily Attendance Report of Learners</div>
        </td>
        <td class="sf2-logo-cell">
          <div class="sf2-logo-box">School<br>Logo</div>
        </td>
      </tr>
    </table>

    <!-- ── META INFO ─────────────────────────────────────── -->
    <table class="sf2-meta-table">
      <tr>
        <td class="sf2-meta-cell">
          <span class="sf2-meta-label">School ID:</span>
          <span class="sf2-meta-value">{{ SCHOOL_ID }}</span>
        </td>
        <td class="sf2-meta-cell">
          <span class="sf2-meta-label">School Year:</span>
          <span class="sf2-meta-value">{{ qSchoolYear }}</span>
        </td>
        <td class="sf2-meta-cell">
          <span class="sf2-meta-label">Month:</span>
          <span class="sf2-meta-value">{{ MONTH_NAMES[qMonth] }}</span>
        </td>
      </tr>
      <tr>
        <td class="sf2-meta-cell" colspan="2">
          <span class="sf2-meta-label">Name of School:</span>
          <span class="sf2-meta-value">{{ SCHOOL_NAME }}</span>
        </td>
        <td class="sf2-meta-cell">
          <span class="sf2-meta-label">Grade Level:</span>
          <span class="sf2-meta-value">{{ gradeLevel }}</span>
        </td>
      </tr>
      <tr>
        <td class="sf2-meta-cell" colspan="3">
          <span class="sf2-meta-label">Section:</span>
          <span class="sf2-meta-value">{{ qSection }}</span>
        </td>
      </tr>
    </table>

    <!-- ── ATTENDANCE GRID ───────────────────────────────── -->
    <!--
      Column layout (always 30 columns):
        col 1    : No.
        col 2    : Learner's Name
        col 3–27 : Day columns (25 total; unused ones are blank)
        col 28   : Total Absent
        col 29   : Total Tardy
        col 30   : Remark/s
    -->
    <table class="sf2-grid">
      <colgroup>
        <col class="col-no">
        <col class="col-name">
        <col v-for="d in schoolDays"            :key="d.date"     class="col-day">
        <col v-for="n in padCount"              :key="'pad'+n"    class="col-day">
        <col class="col-total-abs">
        <col class="col-total-tar">
        <col class="col-remark">
      </colgroup>

      <thead>
        <!-- Row 1: column headers -->
        <tr>
          <th class="sf2-th" rowspan="2">No.</th>
          <th class="sf2-th sf2-th-name" rowspan="2">
            LEARNER'S NAME<br>
            <span class="sf2-subhead">(Last Name, First Name, Middle Name)</span>
          </th>
          <!-- Day number + weekday abbr -->
          <th
            v-for="d in schoolDays"
            :key="d.date"
            class="sf2-th sf2-day-th">
            {{ d.day }}<br>{{ d.abbr }}
          </th>
          <!-- Blank pad columns -->
          <th
            v-for="n in padCount"
            :key="'padh'+n"
            class="sf2-th sf2-day-th">&nbsp;</th>
          <!-- Total header spanning both sub-columns -->
          <th class="sf2-th sf2-total-th" colspan="2">
            TOTAL FOR THE MONTH
          </th>
          <th class="sf2-th" rowspan="2">REMARK/S</th>
        </tr>
        <!-- Row 2: sub-labels for total columns -->
        <tr>
          <th
            v-for="d in schoolDays"
            :key="d.date+'sub'"
            class="sf2-th sf2-day-sub">&nbsp;</th>
          <th
            v-for="n in padCount"
            :key="'padhs'+n"
            class="sf2-th sf2-day-sub">&nbsp;</th>
          <th class="sf2-th sf2-total-sub">ABSENT</th>
          <th class="sf2-th sf2-total-sub">TARDY</th>
        </tr>
      </thead>

      <tbody>
        <!-- ══ MALE block ═══════════════════════════════════ -->
        <tr class="sf2-block-header-row">
          <td :colspan="TOTAL_COLS" class="sf2-block-label">MALE</td>
        </tr>

        <tr v-for="(s, idx) in males" :key="s.lrn" class="sf2-row">
          <td class="sf2-td sf2-td-no">{{ idx + 1 }}</td>
          <td class="sf2-td sf2-td-name">{{ s.name }}</td>
          <td
            v-for="d in schoolDays"
            :key="d.date"
            class="sf2-td sf2-td-cell"
            :class="{
              'cell-absent'  : isAbsent(s.lrn, d.date),
              'cell-tardy'   : isTardy(s.lrn, d.date),
              'cell-cutting' : isCutting(s.lrn, d.date),
            }">
            <span v-if="isAbsent(s.lrn, d.date)" class="cell-mark">x</span>
          </td>
          <td v-for="n in padCount" :key="'padm'+s.lrn+n" class="sf2-td sf2-td-cell">&nbsp;</td>
          <td class="sf2-td sf2-td-total">{{ totalAbsent(s.lrn) || '' }}</td>
          <td class="sf2-td sf2-td-total">{{ totalTardy(s.lrn) || '' }}</td>
          <td class="sf2-td sf2-td-remark">{{ remark(s.lrn) }}</td>
        </tr>

        <!-- Male TOTAL Per Day row -->
        <tr class="sf2-total-row">
          <td class="sf2-td sf2-total-label" colspan="2">TOTAL Per Day</td>
          <td
            v-for="d in schoolDays"
            :key="d.date+'mt'"
            class="sf2-td sf2-td-total">{{ dayAbsentCount(males, d.date) || '' }}</td>
          <td
            v-for="n in padCount"
            :key="'padmt'+n"
            class="sf2-td sf2-td-total">&nbsp;</td>
          <td class="sf2-td sf2-td-total">{{ summaryAbsent.m || '' }}</td>
          <td class="sf2-td sf2-td-total">{{ maleTardyTotal || '' }}</td>
          <td class="sf2-td"></td>
        </tr>

        <!-- ══ FEMALE block ══════════════════════════════════ -->
        <tr class="sf2-block-header-row">
          <td :colspan="TOTAL_COLS" class="sf2-block-label">FEMALE</td>
        </tr>

        <tr v-for="(s, idx) in females" :key="s.lrn" class="sf2-row">
          <td class="sf2-td sf2-td-no">{{ idx + 1 }}</td>
          <td class="sf2-td sf2-td-name">{{ s.name }}</td>
          <td
            v-for="d in schoolDays"
            :key="d.date"
            class="sf2-td sf2-td-cell"
            :class="{
              'cell-absent'  : isAbsent(s.lrn, d.date),
              'cell-tardy'   : isTardy(s.lrn, d.date),
              'cell-cutting' : isCutting(s.lrn, d.date),
            }">
            <span v-if="isAbsent(s.lrn, d.date)" class="cell-mark">x</span>
          </td>
          <td v-for="n in padCount" :key="'padf'+s.lrn+n" class="sf2-td sf2-td-cell">&nbsp;</td>
          <td class="sf2-td sf2-td-total">{{ totalAbsent(s.lrn) || '' }}</td>
          <td class="sf2-td sf2-td-total">{{ totalTardy(s.lrn) || '' }}</td>
          <td class="sf2-td sf2-td-remark">{{ remark(s.lrn) }}</td>
        </tr>

        <!-- Female TOTAL Per Day row -->
        <tr class="sf2-total-row">
          <td class="sf2-td sf2-total-label" colspan="2">TOTAL Per Day</td>
          <td
            v-for="d in schoolDays"
            :key="d.date+'ft'"
            class="sf2-td sf2-td-total">{{ dayAbsentCount(females, d.date) || '' }}</td>
          <td
            v-for="n in padCount"
            :key="'padft'+n"
            class="sf2-td sf2-td-total">&nbsp;</td>
          <td class="sf2-td sf2-td-total">{{ summaryAbsent.f || '' }}</td>
          <td class="sf2-td sf2-td-total">{{ femaleTardyTotal || '' }}</td>
          <td class="sf2-td"></td>
        </tr>

        <!-- Combined TOTAL PER DAY row -->
        <tr class="sf2-combined-row">
          <td class="sf2-td sf2-total-label" colspan="2">Combined TOTAL PER DAY</td>
          <td
            v-for="d in schoolDays"
            :key="d.date+'ct'"
            class="sf2-td sf2-td-total">
            {{ (dayAbsentCount(males, d.date) + dayAbsentCount(females, d.date)) || '' }}
          </td>
          <td
            v-for="n in padCount"
            :key="'padct'+n"
            class="sf2-td sf2-td-total">&nbsp;</td>
          <td class="sf2-td sf2-td-total">{{ summaryAbsent.t || '' }}</td>
          <td class="sf2-td sf2-td-total">{{ combinedTardyTotal || '' }}</td>
          <td class="sf2-td"></td>
        </tr>
      </tbody>
    </table>

    <!-- ── GUIDELINES / LEGEND / DROP-OUTS ──────────────── -->
    <div class="sf2-footer-section">
      <table class="sf2-footer-table">
        <tr>
          <!-- Guidelines -->
          <td class="sf2-footer-col sf2-guidelines-col">
            <div class="sf2-section-title">GUIDELINES:</div>
            <ol class="sf2-guidelines-list">
              <li>Indicate the total number of <strong>school days</strong> in a month.</li>
              <li>Fill in the attendance daily. Use the codes below.</li>
              <li>Indicate the total absences &amp; tardiness per learner for the month.</li>
              <li>Accomplish this form at the end of each school month and submit to the School Head.</li>
            </ol>
          </td>
          <!-- Codes legend -->
          <td class="sf2-footer-col sf2-codes-col">
            <div class="sf2-section-title">CODES:</div>
            <div class="sf2-codes-grid">
              <div class="sf2-code-item">
                <div class="sf2-code-swatch sf2-code-blank"></div>
                <span>– Present (blank)</span>
              </div>
              <div class="sf2-code-item">
                <div class="sf2-code-swatch sf2-code-absent">
                  <span class="cell-mark">x</span>
                </div>
                <span>– Absent (x)</span>
              </div>
              <div class="sf2-code-item">
                <div class="sf2-code-swatch sf2-code-tardy"></div>
                <span>– Late / Tardy (upper half shaded)</span>
              </div>
              <div class="sf2-code-item">
                <div class="sf2-code-swatch sf2-code-cutting"></div>
                <span>– Cutting Classes (lower half shaded)</span>
              </div>
            </div>
          </td>
          <!-- Drop-out reasons -->
          <td class="sf2-footer-col sf2-dropout-col">
            <div class="sf2-section-title">REASONS FOR DROP-OUTS:</div>
            <ol class="sf2-dropout-list" type="a">
              <li>Health/Medical reasons</li>
              <li>Economic reasons</li>
              <li>Problem with behavior</li>
              <li>Change of school</li>
              <li>Changed course/strand</li>
              <li>Others (specify)</li>
            </ol>
          </td>
        </tr>
      </table>
    </div>

    <!-- ── SUMMARY FOR THE MONTH ─────────────────────────── -->
    <div class="sf2-summary-section">
      <div class="sf2-section-title">SUMMARY FOR THE MONTH</div>
      <table class="sf2-summary-table">
        <thead>
          <tr>
            <th class="sf2-th sf2-summary-desc-th">&nbsp;</th>
            <th class="sf2-th sf2-summary-val-th">M</th>
            <th class="sf2-th sf2-summary-val-th">F</th>
            <th class="sf2-th sf2-summary-val-th">TOTAL</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td class="sf2-td sf2-summary-label">
              1. Total number of learners enrolled for the month
            </td>
            <td class="sf2-td sf2-summary-val">{{ summaryEnrolled.m }}</td>
            <td class="sf2-td sf2-summary-val">{{ summaryEnrolled.f }}</td>
            <td class="sf2-td sf2-summary-val">{{ summaryEnrolled.t }}</td>
          </tr>
          <tr>
            <td class="sf2-td sf2-summary-label">
              2. Total number of learners present for the month<br>
              <span class="sf2-formula">(Enrolled × No. of school days) − Total Absences</span>
            </td>
            <td class="sf2-td sf2-summary-val">{{ summaryPresent.m }}</td>
            <td class="sf2-td sf2-summary-val">{{ summaryPresent.f }}</td>
            <td class="sf2-td sf2-summary-val">{{ summaryPresent.t }}</td>
          </tr>
          <tr>
            <td class="sf2-td sf2-summary-label">
              3. Attendance Rate for the month<br>
              <span class="sf2-formula">(Total Present ÷ (Enrolled × No. of school days)) × 100</span>
            </td>
            <td class="sf2-td sf2-summary-val">{{ attendanceRate.m }}%</td>
            <td class="sf2-td sf2-summary-val">{{ attendanceRate.f }}%</td>
            <td class="sf2-td sf2-summary-val">{{ attendanceRate.t }}%</td>
          </tr>
        </tbody>
      </table>
    </div>

    <!-- ── SIGNATURE LINES ───────────────────────────────── -->
    <table class="sf2-sig-table">
      <tr>
        <td class="sf2-sig-cell">
          <div class="sf2-sig-name">{{ adviserName }}</div>
          <div class="sf2-sig-label">Adviser / Class Teacher</div>
        </td>
        <td class="sf2-sig-spacer"></td>
        <td class="sf2-sig-cell">
          <div class="sf2-sig-name">{{ schoolHead }}</div>
          <div class="sf2-sig-label">School Head</div>
        </td>
      </tr>
    </table>

  </div><!-- /sf2-doc -->
</template>

<style scoped>
/* ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   SCREEN UI  (toolbar + loading/error; hidden when printing)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ */
.sf2-screen-wrapper {
  font-family: Arial, Helvetica, sans-serif;
  padding: 1rem;
}
.sf2-loading { padding: 2rem; color: #555; font-size: 14px; }
.sf2-error   { padding: 2rem; color: #c00; font-size: 14px; }
.sf2-toolbar {
  display: flex;
  align-items: center;
  gap: 1rem;
  margin-bottom: 0.5rem;
}
.sf2-toolbar-info { font-weight: 600; font-size: 14px; }
.sf2-print-btn {
  padding: 6px 18px;
  background: #1a56db;
  color: #fff;
  border: none;
  border-radius: 4px;
  font-size: 14px;
  cursor: pointer;
}
.sf2-print-btn:hover { background: #1740a0; }
.sf2-hint { font-size: 11px; color: #888; margin: 0 0 1rem; }

/* ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   SF2 DOCUMENT  — screen preview  (A4 landscape dimensions)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ */
.sf2-doc {
  font-family: Arial, Helvetica, sans-serif;
  font-size: 7pt;
  color: #000;
  background: #fff;
  width: 277mm;
  margin: 0 auto;
  padding: 6mm;
  box-sizing: border-box;
}

/* ── Page header ─────────────────────────────────────────── */
.sf2-header-table {
  width: 100%;
  border-collapse: collapse;
  margin-bottom: 3px;
}
.sf2-logo-cell {
  width: 20mm;
  text-align: center;
  vertical-align: middle;
}
.sf2-logo-box {
  width: 18mm;
  height: 18mm;
  border: 1px solid #000;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  font-size: 7pt;
  text-align: center;
  color: #666;
}
.sf2-header-center { text-align: center; vertical-align: middle; }
.sf2-republic   { font-size: 7pt; }
.sf2-deped      { font-size: 8pt; font-weight: bold; }
.sf2-region,
.sf2-division   { font-size: 7pt; }
.sf2-form-title    { font-size: 10pt; font-weight: bold; margin-top: 2px; }
.sf2-form-subtitle { font-size: 8pt; font-weight: bold; }

/* ── Meta info ───────────────────────────────────────────── */
.sf2-meta-table {
  width: 100%;
  border-collapse: collapse;
  margin-bottom: 2px;
}
.sf2-meta-cell {
  padding: 1px 4px;
  font-size: 7pt;
  border: none;
}
.sf2-meta-label { font-weight: bold; margin-right: 4px; }
.sf2-meta-value {
  border-bottom: 1px solid #000;
  display: inline-block;
  min-width: 60mm;
  padding-bottom: 0;
  line-height: 1.1;
}

/* ── Attendance grid ─────────────────────────────────────── */
.sf2-grid {
  width: 100%;
  border-collapse: collapse;
  table-layout: fixed;
  margin-bottom: 3px;
}

/* Fixed column widths — total must fit within ~265mm content */
col.col-no       { width: 7mm; }
col.col-name     { width: 42mm; }
col.col-day      { width: 5.6mm; }
col.col-total-abs,
col.col-total-tar { width: 8mm; }
col.col-remark   { width: 16mm; }

.sf2-th {
  border: 1px solid #000;
  background: #d9d9d9;
  font-size: 6pt;
  font-weight: bold;
  text-align: center;
  padding: 1px;
  line-height: 1.2;
  vertical-align: middle;
}
.sf2-th-name  { font-size: 6.5pt; }
.sf2-subhead  { font-size: 5pt; font-weight: normal; }
.sf2-day-th   { font-size: 5.5pt; padding: 1px 0; }
.sf2-day-sub  { height: 3mm; padding: 0; }
.sf2-total-th  { background: #bdd7ee; }
.sf2-total-sub { background: #bdd7ee; font-size: 6pt; }

/* MALE / FEMALE header rows */
.sf2-block-label {
  font-size: 7pt;
  font-weight: bold;
  background: #f2f2f2;
  border: 1px solid #000;
  padding: 1px 3px;
  text-align: left;
}

/* Data rows */
.sf2-td {
  border: 1px solid #000;
  font-size: 6.5pt;
  padding: 0;
  line-height: 1;
  vertical-align: middle;
  text-align: center;
  height: 5mm;
}
.sf2-td-no     { text-align: center; font-size: 6pt; }
.sf2-td-name   { text-align: left; padding: 0 2px; font-size: 6.5pt; }
.sf2-td-cell   { padding: 0; position: relative; overflow: hidden; }
.sf2-td-total  { background: #fffccc; font-size: 6.5pt; }
.sf2-td-remark { font-size: 6pt; }
.sf2-total-label { text-align: left; font-size: 6pt; padding: 0 2px; }

/* Absent cell */
.cell-absent { background: #fff; }
.cell-mark   { font-size: 7pt; font-weight: bold; display: block; text-align: center; }

/* Tardy: upper half shaded */
.cell-tardy {
  background: linear-gradient(to bottom,
    #555 0%, #555 50%,
    #fff 50%, #fff 100%
  );
}
/* Cutting classes: lower half shaded */
.cell-cutting {
  background: linear-gradient(to bottom,
    #fff 0%, #fff 50%,
    #555 50%, #555 100%
  );
}

/* Total Per Day rows */
.sf2-total-row td {
  background: #e2efda;
  font-weight: bold;
  font-size: 6pt;
}
/* Combined Total Per Day row */
.sf2-combined-row td {
  background: #dce6f1;
  font-weight: bold;
  font-size: 6pt;
}

/* ── Footer: guidelines, codes, drop-outs ────────────────── */
.sf2-footer-section { margin-bottom: 3px; }
.sf2-footer-table {
  width: 100%;
  border-collapse: collapse;
}
.sf2-footer-col {
  border: 1px solid #000;
  padding: 3px 5px;
  vertical-align: top;
  font-size: 6.5pt;
}
.sf2-guidelines-col { width: 38%; }
.sf2-codes-col      { width: 32%; }
.sf2-dropout-col    { width: 30%; }

.sf2-section-title {
  font-weight: bold;
  font-size: 7pt;
  margin-bottom: 2px;
  text-decoration: underline;
}
.sf2-guidelines-list,
.sf2-dropout-list {
  margin: 0;
  padding-left: 14px;
  font-size: 6.5pt;
  line-height: 1.5;
}
.sf2-codes-grid { display: flex; flex-direction: column; gap: 2px; }
.sf2-code-item  { display: flex; align-items: center; gap: 4px; font-size: 6.5pt; }
.sf2-code-swatch {
  width: 10px;
  height: 10px;
  border: 1px solid #000;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}
.sf2-code-blank   { background: #fff; }
.sf2-code-absent  { background: #fff; }
.sf2-code-tardy {
  background: linear-gradient(to bottom, #555 0%, #555 50%, #fff 50%, #fff 100%);
}
.sf2-code-cutting {
  background: linear-gradient(to bottom, #fff 0%, #fff 50%, #555 50%, #555 100%);
}

/* ── Summary table ───────────────────────────────────────── */
.sf2-summary-section { margin-bottom: 3px; }
.sf2-summary-table {
  width: 100%;
  border-collapse: collapse;
}
.sf2-summary-desc-th {
  text-align: left;
  padding: 2px 4px;
  font-size: 7pt;
}
.sf2-summary-val-th {
  width: 14mm;
  text-align: center;
  padding: 2px 4px;
  font-size: 7pt;
}
.sf2-summary-label {
  font-size: 6.5pt;
  padding: 2px 4px;
  text-align: left;
  border: 1px solid #000;
}
.sf2-formula {
  font-size: 6pt;
  font-style: italic;
  color: #333;
}
.sf2-summary-val {
  font-size: 7pt;
  font-weight: bold;
  text-align: center;
  border: 1px solid #000;
  padding: 2px 4px;
}

/* ── Signature lines ─────────────────────────────────────── */
.sf2-sig-table {
  width: 100%;
  border-collapse: collapse;
  margin-top: 4mm;
}
.sf2-sig-cell {
  width: 60mm;
  text-align: center;
  vertical-align: bottom;
  padding: 0 4px;
}
.sf2-sig-spacer { flex: 1; }
.sf2-sig-name {
  border-top: 1px solid #000;
  font-weight: bold;
  font-size: 7pt;
  padding-top: 2px;
  text-transform: uppercase;
  min-width: 60mm;
}
.sf2-sig-label {
  font-size: 6.5pt;
  font-style: italic;
}

/* ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   PRINT  — A4 landscape, hide all screen chrome
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ */
@media print {
  /* Hide the screen toolbar wrapper */
  .sf2-screen-wrapper,
  .screen-only {
    display: none !important;
  }

  /* Hide all navigation / layout elements outside the document */
  nav, header, footer,
  .navbar, .sidebar, .topbar,
  #app > *:not(:has(.sf2-doc)) {
    display: none !important;
  }

  @page {
    size: A4 landscape;
    margin: 6mm 8mm;
  }

  .sf2-doc {
    width: 100% !important;
    padding: 0 !important;
    margin: 0 !important;
    font-size: 7pt !important;
  }

  /* Prevent rows from splitting across pages */
  tr { page-break-inside: avoid; }

  /* Force background shading to print */
  .sf2-th,
  .sf2-td,
  .sf2-block-label,
  .sf2-footer-col,
  .sf2-summary-table .sf2-th,
  .sf2-summary-label,
  .sf2-summary-val,
  .cell-tardy,
  .cell-cutting,
  .sf2-code-tardy,
  .sf2-code-cutting,
  .sf2-total-row td,
  .sf2-combined-row td,
  .sf2-td-total {
    -webkit-print-color-adjust: exact;
    print-color-adjust: exact;
    color-adjust: exact;
  }
}
</style>
