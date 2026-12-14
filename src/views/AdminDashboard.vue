<script setup>
import { ref, computed, onMounted, watch } from 'vue'
import { supabase } from '../supabase.js'
import AdminAnnouncementsView from './AdminAnnouncementsView.vue'

// Tab navigation state ('teachers' | 'advisers' | 'students' | 'grades' | 'summary' | 'materials' | 'announcements')
const activeTab = ref('teachers')
const loading = ref(false)
const errorMessage = ref('')
const successMessage = ref('')
let successTimer = null

function showSuccess(msg) {
  successMessage.value = msg
  clearTimeout(successTimer)
  successTimer = setTimeout(() => { successMessage.value = '' }, 3500)
}

// Data Collections
const teachers = ref([])
const assignments = ref([])
const adviserSections = ref([])
const students = ref([])
const grades = ref([])
const matrixGrades = ref([]) // Grades for the summary matrix tab
const activeMaterials = ref([])
const materialForm = ref({ type: 'adm', subject: '', term: 1, title: '', url: '', section: '' })
const materialLoading = ref(false)
const materialError = ref('')

// Core 8 Subjects List
const subjectsList = ref([
  'Filipino',
  'English',
  'Mathematics',
  'Science',
  'AP',
  'ValuesEd',
  'TLE',
  'MA',
  'PEH',
  'SPFL',
])

// Filters
const searchTeacher = ref('')
const selectedStudentSection = ref('ALL')
const selectedGradeSection = ref('ALL')
const selectedGradeTerm = ref('term 1')
const selectedGradeSubject = ref('ALL')
const terms = ['term 1', 'term 2', 'term 3']

// Collapsed teacher rows — Set of teacher IDs that are minimised
const collapsedTeachers = ref(new Set())

function toggleTeacher(id) {
  const s = new Set(collapsedTeachers.value)
  if (s.has(id)) { s.delete(id) } else { s.add(id) }
  collapsedTeachers.value = s
}

// Summary Tab Filters
const selectedSummarySection = ref('')

// New Record States (for inline Add forms)
const newTeacher = ref({ name: '', email: '', role: 'teacher' })
const newAssignment = ref({ teacher_email: '', section: '', subject: '', school_year: '2026-2027' })
const newAdviserSection = ref({ teacher_email: '', section: '', school_year: '2026-2027' })
const newStudent = ref({ lrn: '', name: '', sex: 'M', section: '', birthday: '', grade_level: '' })
const newGrade = ref({ lrn: '', subject: '', section: '', term: 'term 1', grade: '', teacher_email: '', school_year: '2026-2027' })

// SPFL elective assignment panel
const spflPanel = ref(false)
const spflSection = ref('')
const spflTeacherEmail = ref('')
const spflSelected = ref([])   // array of LRN strings for Vue reactivity
const spflAssigning = ref(false)

// SPFL unenroll panel
const spflUnenrollPanel = ref(false)
const spflUnenrollSection = ref('')
const spflUnenrollSelected = ref([])  // array of LRN strings
const spflUnenrolling = ref(false)

const spflSectionStudents = computed(() =>
  spflSection.value ? students.value.filter(s => s.section === spflSection.value) : []
)
const spflEnrolledLrns = computed(() => {
  // LRNs that already have at least one SPFL grade row in the loaded grades list
  const set = new Set()
  grades.value.filter(g => g.subject === 'SPFL').forEach(g => set.add(String(g.lrn).trim()))
  return set
})
const spflEnrolledSectionStudents = computed(() =>
  spflUnenrollSection.value
    ? students.value.filter(s =>
        s.section === spflUnenrollSection.value &&
        spflEnrolledLrns.value.has(String(s.lrn).trim())
      )
    : []
)

function toggleSpflStudent(lrn) {
  const idx = spflSelected.value.indexOf(lrn)
  if (idx >= 0) spflSelected.value.splice(idx, 1)
  else spflSelected.value.push(lrn)
}

function selectAllSpfl() {
  const unenrolled = spflSectionStudents.value
    .map(s => String(s.lrn).trim())
    .filter(lrn => !spflEnrolledLrns.value.has(lrn))
  if (unenrolled.every(lrn => spflSelected.value.includes(lrn))) {
    // all already selected → deselect all
    spflSelected.value = spflSelected.value.filter(lrn => !unenrolled.includes(lrn))
  } else {
    // select all unenrolled not yet in selection
    unenrolled.forEach(lrn => { if (!spflSelected.value.includes(lrn)) spflSelected.value.push(lrn) })
  }
}

async function assignSpfl() {
  if (!spflSelected.value.length) { errorMessage.value = 'No students selected.'; return }
  spflAssigning.value = true
  errorMessage.value = ''

  // Always query the DB directly for currently-enrolled LRNs — do not rely on
  // the filtered grades.value which may not include SPFL rows at all.
  const { data: existingRows, error: checkErr } = await supabase
    .from('grades')
    .select('lrn')
    .eq('subject', 'SPFL')
    .eq('section', spflSection.value)
    .eq('school_year', '2026-2027')
  if (checkErr) {
    errorMessage.value = `Failed to check enrollment: ${checkErr.message}`
    spflAssigning.value = false
    return
  }
  const alreadyEnrolled = new Set((existingRows || []).map(r => String(r.lrn).trim()))

  const toAssign = spflSelected.value.filter(lrn => !alreadyEnrolled.has(lrn))
  if (!toAssign.length) {
    errorMessage.value = 'All selected students are already enrolled in SPFL.'
    spflAssigning.value = false
    return
  }

  const rows = []
  for (const lrn of toAssign) {
    const stu = students.value.find(s => String(s.lrn).trim() === lrn)
    for (const term of ['term 1', 'term 2', 'term 3']) {
      rows.push({ lrn, subject: 'SPFL', section: stu?.section || spflSection.value, term, grade: 0, teacher_email: spflTeacherEmail.value, school_year: '2026-2027' })
    }
  }
  const { error } = await supabase.from('grades').insert(rows)
  spflAssigning.value = false
  if (error) { errorMessage.value = `Failed to assign SPFL: ${error.message}`; return }
  showSuccess(`SPFL assigned to ${toAssign.length} student(s). Update their grades in the table below.`)
  spflSelected.value = []
  await fetchGrades()
}

function toggleSpflUnenroll(lrn) {
  const idx = spflUnenrollSelected.value.indexOf(lrn)
  if (idx >= 0) spflUnenrollSelected.value.splice(idx, 1)
  else spflUnenrollSelected.value.push(lrn)
}

function selectAllSpflUnenroll() {
  const enrolled = spflEnrolledSectionStudents.value.map(s => String(s.lrn).trim())
  if (enrolled.length && enrolled.every(lrn => spflUnenrollSelected.value.includes(lrn))) {
    // all selected → deselect all
    spflUnenrollSelected.value = []
  } else {
    // select all enrolled
    spflUnenrollSelected.value = [...enrolled]
  }
}

async function unenrollSpfl() {
  if (!spflUnenrollSelected.value.length) { errorMessage.value = 'No students selected.'; return }
  spflUnenrolling.value = true
  errorMessage.value = ''
  for (const lrn of spflUnenrollSelected.value) {
    const { error } = await supabase
      .from('grades')
      .delete()
      .eq('lrn', lrn)
      .eq('subject', 'SPFL')
      .eq('section', spflUnenrollSection.value)
      .eq('school_year', '2026-2027')
    if (error) {
      errorMessage.value = `Failed to unenroll ${lrn}: ${error.message}`
      spflUnenrolling.value = false
      return
    }
  }
  const count = spflUnenrollSelected.value.length
  spflUnenrolling.value = false
  showSuccess(`${count} student(s) unenrolled from SPFL.`)
  spflUnenrollSelected.value = []
  await fetchGrades()
}

async function unenrollAllSpfl() {
  selectAllSpflUnenroll()
  await unenrollSpfl()
}

// Distinct options for filter dropdowns
const uniqueSections = computed(() => {
  const allSec = [
    ...students.value.map(s => s.section?.trim()),
    ...assignments.value.map(a => a.section?.trim()),
    ...adviserSections.value.map(a => a.section?.trim())
  ]
  return [...new Set(allSec)].filter(Boolean).sort()
})

const uniqueSubjects = computed(() => {
  return [...new Set(assignments.value.map(a => a.subject))].sort()
})

// Auto-select first available section for summary matrix when sections load
watch(uniqueSections, (secs) => {
  if (secs.length > 0 && !selectedSummarySection.value) {
    selectedSummarySection.value = secs[0]
    // If the summary tab is already active when data first loads, trigger a fetch
    if (activeTab.value === 'summary') fetchSummaryGrades()
  }
}, { immediate: true })

// ── Edit Teacher ──────────────────────────────────────────────────────────────
const editingTeacher = ref(null)
const editTeacherForm = ref({ name: '', email: '', role: 'teacher' })

function openEditTeacher(teacher) {
  editingTeacher.value = teacher
  editTeacherForm.value = { name: teacher.name, email: teacher.email, role: teacher.role }
}

async function saveEditTeacher() {
  errorMessage.value = ''
  const { error } = await supabase
    .from('teachers')
    .update({ name: editTeacherForm.value.name, email: editTeacherForm.value.email, role: editTeacherForm.value.role })
    .eq('id', editingTeacher.value.id)
  if (error) { errorMessage.value = `Update failed: ${error.message}`; return }
  editingTeacher.value = null
  await fetchTeachers()
}

// ── Edit Student ──────────────────────────────────────────────────────────────
const editingStudent = ref(null)
const editStudentForm = ref({ lrn: '', name: '', sex: 'M', section: '', birthday: '', grade_level: '' })

function openEditStudent(student) {
  editingStudent.value = student
  editStudentForm.value = { lrn: student.lrn, name: student.name, sex: student.sex, section: student.section, birthday: student.birthday, grade_level: student.grade_level || '' }
}

async function saveEditStudent() {
  errorMessage.value = ''
  const { error } = await supabase
    .from('students')
    .update({ lrn: editStudentForm.value.lrn, name: editStudentForm.value.name, sex: editStudentForm.value.sex, section: editStudentForm.value.section, birthday: editStudentForm.value.birthday, grade_level: editStudentForm.value.grade_level })
    .eq('id', editingStudent.value.id)
  if (error) { errorMessage.value = `Update failed: ${error.message}`; return }
  editingStudent.value = null
  await fetchStudents()
}

// ── Edit Adviser Section ──────────────────────────────────────────────────────
const editingAdviser = ref(null)
const editAdviserForm = ref({ teacher_email: '', section: '', school_year: '' })

function openEditAdviser(adv) {
  editingAdviser.value = adv
  editAdviserForm.value = { teacher_email: adv.teacher_email, section: adv.section, school_year: adv.school_year }
}

async function saveEditAdviser() {
  errorMessage.value = ''
  const { error } = await supabase
    .from('adviser_sections')
    .update({ teacher_email: editAdviserForm.value.teacher_email, section: editAdviserForm.value.section, school_year: editAdviserForm.value.school_year })
    .eq('id', editingAdviser.value.id)
  if (error) { errorMessage.value = `Update failed: ${error.message}`; return }
  editingAdviser.value = null
  await fetchAdviserSections()
}

// ── Edit Assignment ───────────────────────────────────────────────────────────
const editingAssignment = ref(null)
const editAssignmentForm = ref({ teacher_email: '', section: '', subject: '', school_year: '2026-2027' })

function openEditAssignment(a) {
  editingAssignment.value = a
  editAssignmentForm.value = { teacher_email: a.teacher_email, section: a.section, subject: a.subject, school_year: a.school_year || '2026-2027' }
}

async function saveEditAssignment() {
  errorMessage.value = ''
  const { error } = await supabase
    .from('teacher_subject_assignments')
    .update({ teacher_email: editAssignmentForm.value.teacher_email, section: editAssignmentForm.value.section, subject: editAssignmentForm.value.subject, school_year: editAssignmentForm.value.school_year })
    .eq('id', editingAssignment.value.id)
  if (error) { errorMessage.value = `Update failed: ${error.message}`; return }
  editingAssignment.value = null
  await fetchAssignments()
}

// Combined Teacher + Assignments View Model
const teacherOverview = computed(() => {
  return teachers.value.map(teacher => {
    const subjectAssignments = assignments.value.filter(a => a.teacher_email === teacher.email)

    // Group assignments by section → { [section]: [{ id, subject }] }
    // Normalise section key to avoid duplicates from trailing spaces / casing differences
    const bySection = {}
    subjectAssignments.forEach(a => {
      const key = a.section?.trim() || a.section
      if (!bySection[key]) bySection[key] = []
      bySection[key].push(a)
    })

    return {
      ...teacher,
      subjectAssignments,
      assignmentsBySection: bySection
    }
  }).filter(t => {
    const query = searchTeacher.value.toLowerCase()
    return t.name.toLowerCase().includes(query) || t.email.toLowerCase().includes(query)
  })
})

const filteredStudents = computed(() => {
  if (selectedStudentSection.value === 'ALL') return students.value
  return students.value.filter(s => s.section === selectedStudentSection.value)
})

// Computed Matrix Data for the Term Summary Tab — All-Terms Side-by-Side
const formattedSummaryStudents = computed(() => {
  if (!selectedSummarySection.value) return []

  // Deduplicate by LRN — keep the first occurrence of each student
  const seen = new Set()
  const sectionStudents = students.value
    .filter(s => s.section === selectedSummarySection.value)
    .filter(s => {
      const key = String(s.lrn).trim()
      if (seen.has(key)) return false
      seen.add(key)
      return true
    })

  return sectionStudents.map(student => {
    const studentGrades = matrixGrades.value.filter(g => String(g.lrn).trim() === String(student.lrn).trim())

    const row = { id: student.id, lrn: student.lrn, name: student.name }
    let grandTotal = 0
    let grandCount = 0

    subjectsList.value.forEach(subject => {
      let subTotal = 0
      let subCount = 0
      ;['term 1', 'term 2', 'term 3'].forEach((term, i) => {
        const g = studentGrades.find(r => r.subject === subject && r.term?.toLowerCase() === term)
        const val = g && g.grade !== null && g.grade !== undefined && g.grade !== '' ? Number(g.grade) : null
        row[`${subject}_t${i + 1}`] = val !== null ? val : ''
        if (val !== null) { subTotal += val; subCount++ }
      })
      const subAvg = subCount > 0 ? (subTotal / subCount).toFixed(2) : ''
      row[`${subject}_avg`] = subAvg
      // MA and PEH are combined into MAPEH — exclude them from the grand total individually
      if (subAvg !== '' && subject !== 'MA' && subject !== 'PEH') {
        grandTotal += Number(subAvg); grandCount++
      }
    })

    // MAPEH = (MA_avg + PEH_avg) / 2, rounded to whole number
    const maAvg  = row['MA_avg']  !== '' ? Number(row['MA_avg'])  : null
    const pehAvg = row['PEH_avg'] !== '' ? Number(row['PEH_avg']) : null
    if (maAvg !== null && pehAvg !== null) {
      row['MAPEH'] = Math.round((maAvg + pehAvg) / 2)
      grandTotal += row['MAPEH']; grandCount++
    } else if (maAvg !== null) {
      row['MAPEH'] = Math.round(maAvg)
      grandTotal += row['MAPEH']; grandCount++
    } else if (pehAvg !== null) {
      row['MAPEH'] = Math.round(pehAvg)
      grandTotal += row['MAPEH']; grandCount++
    } else {
      row['MAPEH'] = ''
    }

    row.finalAverage = grandCount > 0 ? (grandTotal / grandCount).toFixed(2) : 'N/A'
    return row
  })
})

onMounted(async () => {
  await loadAllData()
})

async function loadAllData() {
  loading.value = true
  errorMessage.value = ''
  try {
    await Promise.all([
      fetchTeachers(),
      fetchAssignments(),
      fetchAdviserSections(),
      fetchStudents(),
      fetchGrades()
    ])
    if (activeTab.value === 'summary') {
      await fetchSummaryGrades()
    }
  } catch (err) {
    errorMessage.value = `Failed to load admin data: ${err.message || err}`
  } finally {
    loading.value = false
  }
}

// --- FETCH METHODS ---
async function fetchTeachers() {
  const { data, error } = await supabase.from('teachers').select('*').order('name')
  if (error) throw error
  teachers.value = data || []
}

async function fetchAssignments() {
  const { data, error } = await supabase.from('teacher_subject_assignments').select('*')
  if (error) throw error
  assignments.value = data || []
}

async function fetchAdviserSections() {
  const { data, error } = await supabase.from('adviser_sections').select('*')
  if (error) throw error
  adviserSections.value = data || []
}

async function fetchStudents() {
  const { data, error } = await supabase.from('students').select('*').order('section').order('name')
  if (error) throw error
  students.value = data || []
}

async function fetchGrades() {
  let query = supabase.from('grades').select('*').order('created_at', { ascending: false })
  if (selectedGradeTerm.value) query = query.ilike('term', selectedGradeTerm.value)
  if (selectedGradeSection.value !== 'ALL') query = query.eq('section', selectedGradeSection.value)
  if (selectedGradeSubject.value !== 'ALL') query = query.eq('subject', selectedGradeSubject.value)
  
  const { data, error } = await query
  if (error) throw error
  grades.value = data || []
}

async function fetchSummaryGrades() {
  if (!selectedSummarySection.value) return
  const { data, error } = await supabase
    .from('grades')
    .select('*')
    .eq('section', selectedSummarySection.value)

  if (error) {
    errorMessage.value = `Failed to fetch term summary: ${error.message}`
  } else {
    matrixGrades.value = data || []
  }
}

// Watchers for tab transitions and filter changes
watch([selectedGradeSection, selectedGradeTerm, selectedGradeSubject], () => {
  if (activeTab.value === 'grades') fetchGrades()
})

watch([selectedSummarySection, activeTab], () => {
  if (activeTab.value === 'summary') fetchSummaryGrades()
})

// ── Rankings Tab ──────────────────────────────────────────────────────────────
const rankingsGradeLevel = ref('ALL')  // 'ALL' | '7' | '8' | ...
const rankingsSection    = ref('ALL')
const rankingsTerm       = ref('ALL')   // 'ALL' | 'term 1' | 'term 2' | 'term 3'
const allGrades          = ref([])
const rankingsLoading    = ref(false)

const uniqueGradeLevels = computed(() => {
  const levels = students.value.map(s => s.grade_level).filter(Boolean)
  return [...new Set(levels)].sort((a, b) => Number(a) - Number(b))
})

// Reset section dropdown when grade level changes
watch(rankingsGradeLevel, () => { rankingsSection.value = 'ALL' })

// Fetch grades for the currently selected scope in a SINGLE query using .in() on section.
// Never auto-fetches on filter changes — called only by the Load/Refresh button.
async function fetchAllGrades() {
  if (rankingsLoading.value) return          // prevent concurrent calls
  rankingsLoading.value = true
  allGrades.value = []
  errorMessage.value = ''

  // Determine which sections to include
  let sections = null   // null → no section filter (whole school — avoid if possible)
  if (rankingsSection.value !== 'ALL') {
    sections = [rankingsSection.value]
  } else if (rankingsGradeLevel.value !== 'ALL') {
    const gl = String(rankingsGradeLevel.value)
    sections = [...new Set(
      students.value.filter(s => String(s.grade_level) === gl).map(s => s.section).filter(Boolean)
    )]
  }

  try {
    let query = supabase
      .from('grades')
      .select('lrn, subject, term, grade')
      .eq('school_year', '2026-2027')

    if (sections !== null) {
      query = query.in('section', sections)
    }

    // Paginate to get all rows regardless of Supabase's default 1 000-row cap
    let allData = []
    let from = 0
    const pageSize = 1000
    while (true) {
      const { data, error } = await query.range(from, from + pageSize - 1)
      if (error) throw error
      if (!data || data.length === 0) break
      allData = allData.concat(data)
      if (data.length < pageSize) break
      from += pageSize
    }
    allGrades.value = allData
  } catch (err) {
    errorMessage.value = `Failed to fetch grades: ${err.message}`
  } finally {
    rankingsLoading.value = false
  }
}

// Build a per-student grade row from allGrades, restricted to a specific term (or all terms)
function buildStudentRow(student, term) {
  const lrn = String(student.lrn).trim()
  const sg   = allGrades.value.filter(g => String(g.lrn).trim() === lrn)

  const getGrade = (subject, t) => {
    const r = sg.find(g => g.subject === subject && String(g.term).toLowerCase().trim() === t)
    return r && r.grade !== null && r.grade !== '' ? Number(r.grade) : null
  }

  const CORE = ['Filipino','English','Mathematics','Science','AP','ValuesEd','TLE']
  const row  = { lrn: student.lrn, name: student.name, section: student.section, grade_level: student.grade_level || '' }

  let total = 0, count = 0

  CORE.forEach(subj => {
    const val = term === 'ALL'
      ? (() => {
          const vals = ['term 1','term 2','term 3'].map(t => getGrade(subj, t)).filter(v => v !== null)
          return vals.length === 3 ? vals.reduce((a, b) => a + b, 0) / vals.length : null
        })()
      : getGrade(subj, term)
    row[subj] = val !== null ? Number(val.toFixed(2)) : ''
    if (val !== null) { total += val; count++ }
  })

  // MAPEH is computed from MA + PEH sub-rows (never stored as 'MAPEH' directly).
  // Per-term: average of whichever of MA/PEH are present (mirrors SF9 mapehTermAvg).
  // ALL-terms: both MA and PEH must have all 3 terms (mirrors SF9 subjectAvg for MAPEH).
  const maVal  = term === 'ALL'
    ? (() => { const v = ['term 1','term 2','term 3'].map(t => getGrade('MA', t)).filter(v => v !== null); return v.length === 3 ? v.reduce((a,b)=>a+b,0)/v.length : null })()
    : getGrade('MA', term)
  const pehVal = term === 'ALL'
    ? (() => { const v = ['term 1','term 2','term 3'].map(t => getGrade('PEH', t)).filter(v => v !== null); return v.length === 3 ? v.reduce((a,b)=>a+b,0)/v.length : null })()
    : getGrade('PEH', term)

  const mapehParts = [maVal, pehVal].filter(v => v !== null)
  const mapeh = mapehParts.length > 0 ? mapehParts.reduce((a, b) => a + b, 0) / mapehParts.length : null
  row['MAPEH'] = mapeh !== null ? Number(mapeh.toFixed(2)) : ''
  if (mapeh !== null) { total += mapeh; count++ }

  // SPFL (elective) — include only if enrolled
  const hasSpfl = allGrades.value.some(g => String(g.lrn).trim() === lrn && g.subject === 'SPFL')
  if (hasSpfl) {
    const spflVal = term === 'ALL'
      ? (() => { const v = ['term 1','term 2','term 3'].map(t => getGrade('SPFL', t)).filter(v => v !== null); return v.length === 3 ? v.reduce((a,b)=>a+b,0)/v.length : null })()
      : getGrade('SPFL', term)
    row['SPFL'] = spflVal !== null ? Number(spflVal.toFixed(2)) : ''
    if (spflVal !== null) { total += spflVal; count++ }
  } else {
    row['SPFL'] = ''
  }

  row.average = count > 0 ? Number((total / count).toFixed(2)) : null
  return row
}

const rankedStudents = computed(() => {
  const gradeLevel = rankingsGradeLevel.value
  const section    = rankingsSection.value
  const term       = rankingsTerm.value

  // Deduplicate students by LRN, filter by grade level and section
  const seen = new Set()
  const pool = students.value.filter(s => {
    const key = String(s.lrn).trim()
    if (seen.has(key)) return false
    seen.add(key)
    const glMatch = gradeLevel === 'ALL' || String(s.grade_level) === String(gradeLevel)
    const secMatch = section   === 'ALL' || s.section === section
    return glMatch && secMatch
  })

  // Build all rows first
  const allRows = pool.map(s => buildStudentRow(s, term))

  // Determine which subjects have been entered for at least one student in this pool+term.
  // A student must have ALL of those subjects to be included — prevents inflated averages
  // from missing subjects being skipped in the denominator.
  const RANKED_SUBJECTS = ['Filipino','English','Mathematics','Science','AP','ValuesEd','TLE','MAPEH']
  const enteredSubjects = RANKED_SUBJECTS.filter(subj =>
    allRows.some(r => r[subj] !== '' && r[subj] !== null && r[subj] !== undefined)
  )

  const rows = allRows.filter(r =>
    r.average !== null &&
    enteredSubjects.every(subj => r[subj] !== '' && r[subj] !== null && r[subj] !== undefined)
  )

  // ── Whole Grade Level ranking (grade level set + all sections) ──────────────
  if (gradeLevel !== 'ALL' && section === 'ALL') {
    rows.sort((a, b) => b.average - a.average)
    let rank = 1
    rows.forEach((r, i) => {
      if (i > 0 && r.average < rows[i - 1].average) rank = i + 1
      r.rank = rank
    })
    return rows
  }

  // ── Single section ──────────────────────────────────────────────────────────
  if (section !== 'ALL') {
    rows.sort((a, b) => b.average - a.average)
    let rank = 1
    rows.forEach((r, i) => {
      if (i > 0 && r.average < rows[i - 1].average) rank = i + 1
      r.rank = rank
    })
    return rows
  }

  // ── All grade levels, all sections — rank within each section ───────────────
  const bySection = {}
  rows.forEach(r => {
    if (!bySection[r.section]) bySection[r.section] = []
    bySection[r.section].push(r)
  })

  const result = []
  Object.keys(bySection).sort().forEach(sec => {
    const secRows = bySection[sec]
    secRows.sort((a, b) => b.average - a.average)
    let rank = 1
    secRows.forEach((r, i) => {
      if (i > 0 && r.average < secRows[i - 1].average) rank = i + 1
      r.rank = rank
    })
    result.push(...secRows)
  })

  return result
})

function downloadRankingsCSV() {
  const term       = rankingsTerm.value
  const section    = rankingsSection.value
  const gradeLevel = rankingsGradeLevel.value
  const termLabel  = term === 'ALL' ? 'Final Average' : term.replace('term ', 'Term ')
  const glLabel    = gradeLevel === 'ALL' ? 'All Grade Levels' : `Grade ${gradeLevel}`
  const secLabel   = section === 'ALL' ? 'All Sections' : section
  const scopeLabel = gradeLevel !== 'ALL' && section === 'ALL' ? `${glLabel} (Whole Grade Level)` : `${glLabel} – ${secLabel}`

  const COLS = ['Filipino','English','Mathematics','Science','AP','ValuesEd','TLE','MAPEH','SPFL']
  const header = ['Rank','Name','LRN','Grade Level','Section', ...COLS, 'Average'].join(',')

  const rows = rankedStudents.value.map(r => [
    r.rank,
    `"${r.name}"`,
    r.lrn,
    r.grade_level || '',
    `"${r.section}"`,
    ...COLS.map(c => r[c] !== '' && r[c] !== undefined ? r[c] : ''),
    r.average
  ].join(','))

  const csv  = [
    `"Rankings Report – ${scopeLabel} – ${termLabel}"`,
    header,
    ...rows
  ].join('\n')

  const blob = new Blob([csv], { type: 'text/csv' })
  const url  = URL.createObjectURL(blob)
  const a    = document.createElement('a')
  a.href     = url
  a.download = `rankings_${secLabel.replace(/\s+/g,'-')}_${termLabel.replace(/\s+/g,'-')}.csv`
  a.click()
  URL.revokeObjectURL(url)
}

// --- GENERIC CRUD METHODS ---
async function deleteRecord(table, id, fetchCallback) {
  if (!confirm(`Are you sure you want to delete this record from ${table}?`)) return
  errorMessage.value = ''
  const { error } = await supabase.from(table).delete().eq('id', id)
  if (error) {
    errorMessage.value = `Delete failed: ${error.message}`
  } else {
    await fetchCallback()
  }
}

// --- SPECIFIC ADD METHODS ---
async function addTeacher() {
  if (!newTeacher.value.name || !newTeacher.value.email) return
  errorMessage.value = ''
  const { error } = await supabase.from('teachers').insert([newTeacher.value])
  if (error) {
    errorMessage.value = `Failed to add teacher: ${error.message}`
    return
  }
  newTeacher.value = { name: '', email: '', role: 'teacher' }
  await fetchTeachers()
}

async function addAssignment() {
  if (!newAssignment.value.teacher_email || !newAssignment.value.section) return
  errorMessage.value = ''
  const { error } = await supabase.from('teacher_subject_assignments').insert([newAssignment.value])
  if (error) {
    errorMessage.value = `Failed to assign subject: ${error.message}`
    return
  }
  newAssignment.value = { teacher_email: '', section: '', subject: '', school_year: '2026-2027' }
  await fetchAssignments()
  showSuccess('Subject assignment saved successfully.')
}

async function addAdviserSection() {
  if (!newAdviserSection.value.teacher_email || !newAdviserSection.value.section || !newAdviserSection.value.school_year) return
  errorMessage.value = ''
  const { error } = await supabase.from('adviser_sections').insert([newAdviserSection.value])
  if (error) {
    errorMessage.value = `Failed to add adviser mapping: ${error.message}`
    return
  }
  newAdviserSection.value = { teacher_email: '', section: '', school_year: '2026-2027' }
  await fetchAdviserSections()
}

async function addStudent() {
  if (!newStudent.value.lrn || !newStudent.value.name) return
  errorMessage.value = ''
  const { error } = await supabase.from('students').insert([newStudent.value])
  if (error) {
    errorMessage.value = `Failed to add student: ${error.message}`
    return
  }
  newStudent.value = { lrn: '', name: '', sex: 'M', section: '', birthday: '', grade_level: '' }
  await fetchStudents()
}

async function addGrade() {
  if (!newGrade.value.lrn || !newGrade.value.grade) return
  errorMessage.value = ''
  const { error } = await supabase.from('grades').insert([newGrade.value])
  if (error) {
    errorMessage.value = `Failed to add grade: ${error.message}`
    return
  }
  newGrade.value = { lrn: '', subject: '', section: '', term: 'term 1', grade: '', teacher_email: '', school_year: '2026-2027' }
  await fetchGrades()
  if (activeTab.value === 'summary') fetchSummaryGrades()
}

async function fetchMaterials() {
  const { data, error } = await supabase
    .from('learning_materials')
    .select('*')
    .order('created_at', { ascending: false })
  if (error) { materialError.value = `Failed to load materials: ${error.message}`; return }
  activeMaterials.value = data || []
}

async function addMaterial() {
  materialError.value = ''
  const f = materialForm.value
  if (!f.subject || !f.title || !f.url) { materialError.value = 'Subject, Title and URL are required.'; return }
  materialLoading.value = true
  const { data: { user } } = await supabase.auth.getUser()
  const payload = {
    type: f.type,
    subject: f.subject.trim(),
    term: Number(f.term),
    title: f.title.trim(),
    url: f.url.trim(),
    section: f.section.trim() || null,
    submitted_by: user?.email ?? null,
  }
  const { error } = await supabase.from('learning_materials').insert([payload])
  materialLoading.value = false
  if (error) { materialError.value = `Failed to add material: ${error.message}`; return }
  materialForm.value = { type: 'adm', subject: '', term: 1, title: '', url: '', section: '' }
  await fetchMaterials()
}

async function deleteMaterial(id) {
  if (!confirm('Delete this material?')) return
  const { error } = await supabase.from('learning_materials').delete().eq('id', id)
  if (error) { materialError.value = `Delete failed: ${error.message}`; return }
  await fetchMaterials()
}

// --- STUDENT TRANSFER ---
async function transferStudent(student) {
  const newSection = prompt(`Enter new section for ${student.name} (Current: ${student.section}):`, student.section)
  if (newSection !== null && newSection.trim() !== '' && newSection !== student.section) {
    errorMessage.value = ''
    const { error } = await supabase.from('students').update({ section: newSection.trim() }).eq('id', student.id)
    if (error) {
      errorMessage.value = `Transfer failed: ${error.message}`
    } else {
      await fetchStudents()
    }
  }
}

// --- STUDENT REPORT CARD PRINT ---
const printingStudent = ref(null)
const printCardGrades = ref([])
const printCardComments = ref({})   // { 'term 1': '...', 'term 2': '...', 'term 3': '...' }
const printCardAttendance = ref({}) // { JUN: present, JUL: present, ... }
const printCardClassDays = ref({})  // { JUN: total, JUL: total, ... }
const printCardAdviser = ref('')
const printCardLoading = ref(false)

// SF9 subjects — MAPEH is a composite row; MA + PEH are sub-rows
const SUBJECTS_SF9 = [
  { key: 'Filipino',    label: 'Filipino',                        sub: false },
  { key: 'English',     label: 'English',                         sub: false },
  { key: 'Mathematics', label: 'Mathematics',                     sub: false },
  { key: 'Science',     label: 'Science',                         sub: false },
  { key: 'AP',          label: 'Araling Panlipunan (AP)',          sub: false },
  { key: 'ValuesEd',    label: 'GMRC / Values Education',          sub: false },
  { key: 'TLE',         label: 'EPP/TLE',                         sub: false },
  { key: 'MAPEH',       label: 'MAPEH',                            sub: false, composite: true },
  { key: 'MA',          label: '  Music and Arts',                 sub: true  },
  { key: 'PEH',         label: '  Physical Education and Health',  sub: true  },
  { key: 'SPFL',        label: 'SPFL (Korean)',                    sub: false, elective: true },
]

const SF9_MONTHS = ['Jun','Jul','Aug','Sep','Oct','Nov','Dec','Jan','Feb','Mar','Apr']
const SF9_MONTH_KEYS = ['JUN','JUL','AUG','SEP','OCT','NOV','DEC','JAN','FEB','MAR','APR']

function gradeVal(lrn, subject, term) {
  const g = printCardGrades.value.find(
    r => String(r.lrn).trim() === String(lrn).trim()
      && r.subject === subject
      && String(r.term).toLowerCase().trim() === term
  )
  return g ? g.grade : ''
}

function hasElective(lrn, key) {
  return printCardGrades.value.some(r => String(r.lrn).trim() === String(lrn).trim() && r.subject === key)
}

function mapehTermAvg(lrn, term) {
  const ma  = Number(gradeVal(lrn, 'MA',  term))
  const peh = Number(gradeVal(lrn, 'PEH', term))
  const vals = [ma, peh].filter(v => v > 0)
  if (!vals.length) return ''
  return (vals.reduce((a, b) => a + b, 0) / vals.length).toFixed(0)
}

function subjectAvg(lrn, subject) {
  // MAPEH average = average of MA and PEH averages
  if (subject === 'MAPEH') {
    const maAvg = subjectAvg(lrn, 'MA')
    const pehAvg = subjectAvg(lrn, 'PEH')
    // MAPEH final grade only shows when BOTH MA and PEH have a final grade
    if (maAvg === '' || pehAvg === '') return ''
    const vals = [Number(maAvg), Number(pehAvg)].filter(v => v > 0)
    if (!vals.length) return ''
    return (vals.reduce((a, b) => a + b, 0) / vals.length).toFixed(0)
  }
  // Final grade only shows when ALL THREE terms have a grade entered (> 0).
  const vals = ['term 1','term 2','term 3'].map(t => Number(gradeVal(lrn, subject, t)))
  if (vals.some(v => !(v > 0))) return ''
  return (vals.reduce((a, b) => a + b, 0) / vals.length).toFixed(0)
}

function finalAvg(lrn) {
  // General Average uses only the core subjects (Filipino, English, Math, Science,
  // AP, ValuesEd, TLE, MAPEH). Electives (SPFL) are shown on the card but are
  // NOT included in the final grade computation per DepEd SF9 rules.
  const forAvg = SUBJECTS_SF9.filter(s => !s.sub && !s.elective)
  const avgs = forAvg.map(s => Number(subjectAvg(lrn, s.key))).filter(v => v > 0)
  if (!avgs.length) return ''
  return (avgs.reduce((a, b) => a + b, 0) / avgs.length).toFixed(0)
}

function gradeRemarks(avg) {
  const n = Number(avg)
  if (!n) return ''
  return n >= 75 ? 'Passed' : 'Failed'
}

function finalRemarks(avg) {
  const n = Number(avg)
  if (!n) return ''
  return n >= 75 ? 'PROMOTED' : 'RETAINED'
}

function ageFrom(birthday) {
  if (!birthday) return ''
  const diff = Date.now() - new Date(birthday).getTime()
  return Math.floor(diff / (1000 * 60 * 60 * 24 * 365.25))
}

function pcPresent(month) { return printCardAttendance.value[month] ?? 0 }
function pcDays(month)    { return printCardClassDays.value[month] ?? 0 }
function pcAbsent(month)  { return Math.max(0, pcDays(month) - pcPresent(month)) }
function pcTotalPresent() { return SF9_MONTH_KEYS.reduce((s, m) => s + pcPresent(m), 0) }
function pcTotalAbsent()  { return SF9_MONTH_KEYS.reduce((s, m) => s + pcAbsent(m), 0) }
function pcTotalDays()    { return SF9_MONTH_KEYS.reduce((s, m) => s + pcDays(m), 0) }

async function openPrintCard(student) {
  printCardLoading.value = true
  printingStudent.value = student
  printCardGrades.value = []
  printCardComments.value = {}
  printCardAttendance.value = {}
  printCardClassDays.value = {}

  const [gradeRes, advRow, commentRes, attendRes, classDayRes] = await Promise.all([
    supabase.from('grades').select('*').eq('lrn', student.lrn),
    supabase.from('adviser_sections').select('teacher_email').eq('section', student.section).maybeSingle(),
    supabase.from('term_comments').select('term,comment').eq('lrn', student.lrn).eq('school_year', '2026-2027'),
    supabase.from('attendance_records').select('month,days_present').eq('lrn', student.lrn).eq('school_year', '2026-2027'),
    supabase.from('class_days').select('month,total_days').eq('section', student.section).eq('school_year', '2026-2027'),
  ])

  printCardGrades.value = gradeRes.data || []

  const cm = {}
  ;(commentRes.data || []).forEach(r => { cm[r.term] = r.comment })
  printCardComments.value = cm

  const am = {}
  ;(attendRes.data || []).forEach(r => { am[r.month] = r.days_present })
  printCardAttendance.value = am

  const cd = {}
  ;(classDayRes.data || []).forEach(r => { cd[r.month] = r.total_days })
  printCardClassDays.value = cd

  if (advRow.data?.teacher_email) {
    const tRow = await supabase.from('teachers').select('name').eq('email', advRow.data.teacher_email).maybeSingle()
    printCardAdviser.value = tRow.data?.name || advRow.data.teacher_email
  } else {
    printCardAdviser.value = ''
  }

  printCardLoading.value = false
}

function printCard() {
  const el = document.getElementById('sf9-print-area')
  if (!el) return
  const win = window.open('', '_blank', 'width=1100,height=820')
  win.document.write(`<!DOCTYPE html><html><head>
    <base href="${window.location.origin}/">
    <title>SF9 – ${printingStudent.value?.name}</title>
    <style>
      @page { size: A4 landscape; margin: 8mm; }
      * { box-sizing: border-box; margin: 0; padding: 0; }
      body { font-family: "Bookman Old Style", Georgia, serif; font-size: 9pt; color: #000; background: #fff; }
      table { border-collapse: collapse; width: 100%; }
      td, th { border: 1px solid #000; padding: 2px 4px; vertical-align: middle; }
      .nb { border: none !important; }
      .center { text-align: center; }
      .right  { text-align: right; }
      .bold   { font-weight: bold; }
      .dark-hdr { background: #002060; color: #fff; font-weight: bold; text-align: center; }
      .two-col { display: flex; gap: 6px; }
      .col-l  { flex: 0 0 52%; }
      .col-r  { flex: 1; }
      .bt2    { border-top: 2px solid #000; }
      .bb2    { border-bottom: 2px solid #000; }
      .bl2    { border-left: 2px solid #000; }
      .br2    { border-right: 2px solid #000; }
    </style>
  </head><body>${el.innerHTML}</body></html>`)
  win.document.close()
  win.focus()
  setTimeout(() => { win.print(); win.close() }, 500)
}
</script>

<template>
  <div class="max-w-7xl mx-auto p-6 space-y-6">
    <!-- Header -->
    <div class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4 border-b pb-5">
      <div>
        <h1 class="text-3xl font-bold text-slate-800">Admin Control Center</h1>
        <p class="text-sm text-slate-500">Overview of teachers, advisers, student rosters, grades registry, and term matrix</p>
      </div>
      <button 
        @click="loadAllData" 
        :disabled="loading"
        class="self-start sm:self-auto px-4 py-2 bg-slate-100 hover:bg-slate-200 text-slate-700 text-sm font-medium rounded-lg border transition flex items-center gap-2"
      >
        Refresh Data
      </button>
    </div>

    <!-- Error Alert -->
    <div v-if="errorMessage" class="p-4 bg-red-50 border border-red-200 text-red-700 rounded-lg text-sm flex items-center justify-between">
      <span>{{ errorMessage }}</span>
      <button @click="errorMessage = ''" class="text-red-500 hover:text-red-700 font-bold ml-4">&times;</button>
    </div>

    <!-- Success Toast -->
    <Transition enter-active-class="transition duration-300 ease-out" enter-from-class="opacity-0 -translate-y-2" enter-to-class="opacity-100 translate-y-0" leave-active-class="transition duration-200 ease-in" leave-from-class="opacity-100 translate-y-0" leave-to-class="opacity-0 -translate-y-2">
      <div v-if="successMessage" class="p-4 bg-emerald-50 border border-emerald-200 text-emerald-800 rounded-lg text-sm flex items-center justify-between shadow-sm">
        <span class="flex items-center gap-2">
          <span class="text-emerald-500 font-bold text-base">✓</span>
          {{ successMessage }}
        </span>
        <button @click="successMessage = ''" class="text-emerald-500 hover:text-emerald-700 font-bold ml-4">&times;</button>
      </div>
    </Transition>

    <!-- Tab Navigation -->
    <div class="flex border-b border-slate-200 space-x-6 sm:space-x-8 overflow-x-auto">
      <button @click="activeTab = 'teachers'" :class="activeTab === 'teachers' ? 'border-blue-600 text-blue-600 font-semibold' : 'border-transparent text-slate-500 hover:text-slate-700'" class="py-3 px-1 border-b-2 text-sm transition-colors flex items-center gap-2 whitespace-nowrap">
        <span>Teachers & Assignments</span>
        <span class="bg-slate-100 text-slate-600 px-2 py-0.5 rounded-full text-xs font-mono">{{ teachers.length }}</span>
      </button>
      
      <button @click="activeTab = 'advisers'" :class="activeTab === 'advisers' ? 'border-blue-600 text-blue-600 font-semibold' : 'border-transparent text-slate-500 hover:text-slate-700'" class="py-3 px-1 border-b-2 text-sm transition-colors flex items-center gap-2 whitespace-nowrap">
        <span>Advisers & Sections</span>
      </button>
      
      <button @click="activeTab = 'students'" :class="activeTab === 'students' ? 'border-blue-600 text-blue-600 font-semibold' : 'border-transparent text-slate-500 hover:text-slate-700'" class="py-3 px-1 border-b-2 text-sm transition-colors flex items-center gap-2 whitespace-nowrap">
        <span>Students Roster</span>
        <span class="bg-slate-100 text-slate-600 px-2 py-0.5 rounded-full text-xs font-mono">{{ students.length }}</span>
      </button>
      
      <button @click="activeTab = 'grades'; fetchGrades()" :class="activeTab === 'grades' ? 'border-blue-600 text-blue-600 font-semibold' : 'border-transparent text-slate-500 hover:text-slate-700'" class="py-3 px-1 border-b-2 text-sm transition-colors flex items-center gap-2 whitespace-nowrap">
        <span>Grades Registry</span>
      </button>

      <!-- NEW TAB: TERM SUMMARY MATRIX -->
      <button @click="activeTab = 'summary'; fetchSummaryGrades()" :class="activeTab === 'summary' ? 'border-emerald-600 text-emerald-600 font-semibold' : 'border-transparent text-slate-500 hover:text-slate-700'" class="py-3 px-1 border-b-2 text-sm transition-colors flex items-center gap-2 whitespace-nowrap">
        <span class="flex items-center gap-1.5">
          <span class="w-2 h-2 rounded-full bg-emerald-500"></span>
          Term Summary Matrix
        </span>
      </button>

      <button @click="activeTab = 'materials'; fetchMaterials()" :class="activeTab === 'materials' ? 'border-blue-600 text-blue-600 font-semibold' : 'border-transparent text-slate-500 hover:text-slate-700'" class="py-3 px-1 border-b-2 text-sm transition-colors flex items-center gap-2 whitespace-nowrap">
        <span>Learning Materials</span>
        <span class="bg-slate-100 text-slate-600 px-2 py-0.5 rounded-full text-xs font-mono">{{ activeMaterials.length }}</span>
      </button>

      <button @click="activeTab = 'announcements'" :class="activeTab === 'announcements' ? 'border-school-primary text-school-primary font-semibold' : 'border-transparent text-slate-500 hover:text-slate-700'" class="py-3 px-1 border-b-2 text-sm transition-colors flex items-center gap-2 whitespace-nowrap">
        <span>Announcements</span>
      </button>

      <button @click="activeTab = 'rankings'" :class="activeTab === 'rankings' ? 'border-amber-600 text-amber-600 font-semibold' : 'border-transparent text-slate-500 hover:text-slate-700'" class="py-3 px-1 border-b-2 text-sm transition-colors flex items-center gap-2 whitespace-nowrap">
        <span class="flex items-center gap-1.5">
          <span class="w-2 h-2 rounded-full bg-amber-500"></span>
          Rankings
        </span>
      </button>
    </div>

    <!-- TAB 1: TEACHERS & ASSIGNMENTS -->
    <div v-if="activeTab === 'teachers'" class="space-y-6">

      <!-- Map Subject Assignment (TOP) -->
      <div>
        <h3 class="text-lg font-semibold text-slate-700 mb-2">Map Subject Assignment</h3>
        <div class="flex flex-wrap gap-2 items-center bg-white p-3 border rounded-lg shadow-sm">
          <select v-model="newAssignment.teacher_email" class="p-2 border rounded text-sm flex-1 min-w-[180px]">
            <option value="" disabled>— Teacher —</option>
            <option v-for="t in teachers" :key="t.id" :value="t.email">{{ t.name }} ({{ t.email }})</option>
          </select>
          <select v-model="newAssignment.section" class="p-2 border rounded text-sm flex-1 min-w-[140px]">
            <option value="" disabled>— Section —</option>
            <option v-for="sec in uniqueSections" :key="sec" :value="sec">{{ sec }}</option>
          </select>
          <select v-model="newAssignment.subject" class="p-2 border rounded text-sm flex-1 min-w-[140px]">
            <option value="" disabled>— Subject —</option>
            <option v-for="sub in subjectsList" :key="sub" :value="sub">{{ sub }}</option>
          </select>
          <button @click="addAssignment" class="bg-slate-800 text-white px-4 py-2 rounded text-sm hover:bg-slate-700 whitespace-nowrap">Assign Subject</button>
        </div>
      </div>

      <!-- Teachers Table -->
      <div>
        <div class="flex justify-between items-center mb-3">
          <input v-model="searchTeacher" type="text" placeholder="Search teacher..." class="w-80 p-2 border border-slate-300 rounded-md text-sm" />
        </div>
        <div class="bg-white rounded-xl border shadow-sm overflow-hidden">
          <table class="w-full text-left border-collapse">
            <thead>
              <tr class="bg-slate-50 text-xs uppercase text-slate-600">
                <th class="p-3">Teacher</th>
                <th class="p-3">Role</th>
                <th class="p-3">Subject Assignments</th>
                <th class="p-3 text-right">Actions</th>
              </tr>
            </thead>
            <tbody class="text-sm">
              <!-- Add Form Row -->
              <tr class="bg-blue-50/50">
                <td class="p-2">
                  <input v-model="newTeacher.name" placeholder="Name" class="w-full p-1 border rounded text-xs mb-1" />
                  <input v-model="newTeacher.email" placeholder="Email" class="w-full p-1 border rounded text-xs" />
                </td>
                <td class="p-2">
                  <select v-model="newTeacher.role" class="w-full p-1 border rounded text-xs">
                    <option value="teacher">Subject Teacher</option>
                    <option value="adviser">Adviser</option>
                  </select>
                </td>
                <td class="p-2 text-slate-400 italic text-xs">Assigned via form above</td>
                <td class="p-2 text-right">
                  <button @click="addTeacher" class="bg-blue-600 text-white px-3 py-1 rounded text-xs hover:bg-blue-700">Add Teacher</button>
                </td>
              </tr>
              <!-- Data Rows -->
              <template v-for="teacher in teacherOverview" :key="teacher.id">
                <!-- Summary row (always visible) -->
                <tr class="border-t hover:bg-slate-50 cursor-pointer" @click="toggleTeacher(teacher.id)">
                  <td class="p-3">
                    <div class="flex items-center gap-2">
                      <span class="text-slate-400 text-xs select-none transition-transform" :class="collapsedTeachers.has(teacher.id) ? 'rotate-0' : 'rotate-90'">▶</span>
                      <div>
                        <div class="font-semibold text-slate-800">{{ teacher.name }}</div>
                        <div class="text-xs text-slate-500">{{ teacher.email }}</div>
                      </div>
                    </div>
                  </td>
                  <td class="p-3"><span class="px-2 py-1 bg-slate-100 rounded text-xs">{{ teacher.role }}</span></td>
                  <td class="p-3 text-xs text-slate-500">
                    <span v-if="teacher.subjectAssignments.length === 0" class="italic">No assignments</span>
                    <span v-else class="font-medium text-slate-700">
                      {{ teacher.subjectAssignments.length }} assignment{{ teacher.subjectAssignments.length !== 1 ? 's' : '' }}
                      across {{ Object.keys(teacher.assignmentsBySection).length }} section{{ Object.keys(teacher.assignmentsBySection).length !== 1 ? 's' : '' }}
                    </span>
                  </td>
                  <td class="p-3 text-right space-x-3" @click.stop>
                    <button @click="openEditTeacher(teacher)" class="text-blue-600 text-xs hover:underline">Edit</button>
                    <button @click="deleteRecord('teachers', teacher.id, fetchTeachers)" class="text-red-600 text-xs hover:underline">Delete</button>
                  </td>
                </tr>
                <!-- Expanded detail row -->
                <tr v-if="!collapsedTeachers.has(teacher.id)" class="bg-slate-50/60 border-b border-slate-100">
                  <td colspan="4" class="px-6 pb-3 pt-1">
                    <div v-if="Object.keys(teacher.assignmentsBySection).length === 0" class="text-slate-400 italic text-xs py-2">No subject assignments yet — use the form above to add one.</div>
                    <div v-else class="flex flex-wrap gap-4 pt-1">
                      <div v-for="(sectionAssignments, section) in teacher.assignmentsBySection" :key="section" class="bg-white border border-slate-200 rounded-lg px-3 py-2 min-w-[140px]">
                        <div class="text-[10px] font-bold uppercase text-slate-500 mb-1.5 tracking-wide">{{ section }}</div>
                        <div class="flex flex-wrap gap-1">
                          <span v-for="a in sectionAssignments" :key="a.id" class="bg-blue-50 border border-blue-200 text-blue-800 text-xs px-2 py-0.5 rounded flex items-center gap-1">
                            {{ a.subject }}
                            <button @click="openEditAssignment(a)" class="text-blue-400 hover:text-blue-700" title="Edit">✎</button>
                            <button @click="deleteRecord('teacher_subject_assignments', a.id, fetchAssignments)" class="text-red-400 hover:text-red-700">&times;</button>
                          </span>
                        </div>
                      </div>
                    </div>
                  </td>
                </tr>
              </template>
            </tbody>
          </table>
        </div>
      </div>
    </div>

    <!-- TAB 2: ADVISERS -->
    <div v-if="activeTab === 'advisers'" class="space-y-4">
      <div class="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <table class="w-full text-left border-collapse">
          <thead>
            <tr class="bg-slate-50 text-xs font-semibold uppercase text-slate-600">
              <th class="p-4">Teacher Email</th>
              <th class="p-4">Section Handled</th>
              <th class="p-4">School Year</th>
              <th class="p-4 text-right">Actions</th>
            </tr>
          </thead>
          <tbody class="divide-y divide-slate-200 text-sm">
            <!-- Add Row -->
            <tr class="bg-blue-50/50">
              <td class="p-2">
                <select v-model="newAdviserSection.teacher_email" class="w-full p-2 border rounded text-xs">
                  <option value="" disabled>— Select Teacher —</option>
                  <option v-for="t in teachers" :key="t.id" :value="t.email">{{ t.name }} ({{ t.email }})</option>
                </select>
              </td>
              <td class="p-2"><input v-model="newAdviserSection.section" placeholder="Section" class="w-full p-2 border rounded text-xs" /></td>
              <td class="p-2"><input v-model="newAdviserSection.school_year" placeholder="e.g. 2026-2027" class="w-full p-2 border rounded text-xs" /></td>
              <td class="p-2 text-right"><button @click="addAdviserSection" class="bg-blue-600 text-white px-3 py-1.5 rounded text-xs hover:bg-blue-700">Add Adviser Mapping</button></td>
            </tr>
            <!-- Data -->
            <tr v-for="adv in adviserSections" :key="adv.id" class="hover:bg-slate-50">
              <td class="p-4 font-mono text-slate-600 text-xs">{{ adv.teacher_email }}</td>
              <td class="p-4 font-semibold">{{ adv.section }}</td>
              <td class="p-4 text-xs text-slate-500">{{ adv.school_year || 'N/A' }}</td>
              <td class="p-4 text-right space-x-3">
                <button @click="openEditAdviser(adv)" class="text-blue-600 text-xs hover:underline">Edit</button>
                <button @click="deleteRecord('adviser_sections', adv.id, fetchAdviserSections)" class="text-red-600 text-xs hover:underline">Delete</button>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- TAB 3: STUDENTS ROSTER -->
    <div v-if="activeTab === 'students'" class="space-y-4">
      <div class="flex items-center justify-between bg-white p-4 rounded-lg border">
        <div class="flex items-center gap-3">
          <label class="text-xs font-semibold uppercase">Filter Section:</label>
          <select v-model="selectedStudentSection" class="p-2 border rounded-md text-sm">
            <option value="ALL">All Sections</option>
            <option v-for="sec in uniqueSections" :key="sec" :value="sec">{{ sec }}</option>
          </select>
        </div>
      </div>

      <div class="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <table class="w-full text-left border-collapse">
          <thead>
            <tr class="bg-slate-50 text-xs font-semibold uppercase text-slate-600">
              <th class="p-3">LRN</th>
              <th class="p-3">Name</th>
              <th class="p-3">Sex</th>
              <th class="p-3">Section</th>
              <th class="p-3">Grade</th>
              <th class="p-3">Birthday</th>
              <th class="p-3 text-right">Actions</th>
            </tr>
          </thead>
          <tbody class="text-sm">
            <!-- Add Form -->
            <tr class="bg-blue-50/50">
              <td class="p-2"><input v-model="newStudent.lrn" placeholder="LRN" class="w-full p-1 border rounded text-xs" /></td>
              <td class="p-2"><input v-model="newStudent.name" placeholder="Full Name" class="w-full p-1 border rounded text-xs" /></td>
              <td class="p-2">
                <select v-model="newStudent.sex" class="w-full p-1 border rounded text-xs">
                  <option value="M">Male</option><option value="F">Female</option>
                </select>
              </td>
              <td class="p-2"><input v-model="newStudent.section" placeholder="Section" class="w-full p-1 border rounded text-xs" /></td>
              <td class="p-2">
                <select v-model="newStudent.grade_level" class="w-full p-1 border rounded text-xs">
                  <option value="">—</option>
                  <option value="7">Grade 7</option>
                  <option value="8">Grade 8</option>
                  <option value="9">Grade 9</option>
                  <option value="10">Grade 10</option>
                  <option value="11">Grade 11</option>
                  <option value="12">Grade 12</option>
                </select>
              </td>
              <td class="p-2"><input v-model="newStudent.birthday" type="date" class="w-full p-1 border rounded text-xs" /></td>
              <td class="p-2 text-right"><button @click="addStudent" class="bg-blue-600 text-white px-3 py-1 rounded text-xs hover:bg-blue-700">Add Student</button></td>
            </tr>
            <!-- Data -->
            <tr v-for="s in filteredStudents" :key="s.id" class="border-t hover:bg-slate-50">
              <td class="p-3 font-mono text-xs">{{ s.lrn }}</td>
              <td class="p-3 font-semibold">{{ s.name }}</td>
              <td class="p-3 text-xs">{{ s.sex }}</td>
              <td class="p-3">{{ s.section }}</td>
              <td class="p-3 text-xs font-semibold">{{ s.grade_level ? `Grade ${s.grade_level}` : '—' }}</td>
              <td class="p-3 text-xs">{{ s.birthday }}</td>
              <td class="p-3 text-right space-x-3">
                <button @click="openEditStudent(s)" class="text-blue-600 text-xs hover:underline">Edit</button>
                <button @click="transferStudent(s)" class="text-indigo-600 text-xs hover:underline">Transfer</button>
                <button @click="openPrintCard(s)" class="text-emerald-600 text-xs hover:underline font-bold">Print Card</button>
                <button @click="deleteRecord('students', s.id, fetchStudents)" class="text-red-600 text-xs hover:underline">Delete</button>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- TAB 4: GRADES REGISTRY -->
    <div v-if="activeTab === 'grades'" class="space-y-4">

      <!-- SPFL Elective Assignment Panel -->
      <div class="bg-white rounded-xl border border-amber-200 shadow-sm overflow-hidden">
        <button
          @click="spflPanel = !spflPanel"
          class="w-full flex items-center justify-between px-4 py-3 text-sm font-semibold text-amber-800 bg-amber-50 hover:bg-amber-100 transition-colors"
        >
          <span>🇰🇷 Assign SPFL (Korean) Elective to Students</span>
          <span class="text-xs font-normal text-amber-600">{{ spflPanel ? '▲ Hide' : '▼ Show' }}</span>
        </button>
        <div v-if="spflPanel" class="p-4 space-y-3">
          <div class="flex flex-wrap gap-3 items-end">
            <div class="flex-1 min-w-[180px]">
              <label class="block text-xs font-semibold text-slate-600 mb-1">Section</label>
              <select v-model="spflSection" class="w-full p-2 border rounded-md text-sm">
                <option value="" disabled>— Pick a section —</option>
                <option v-for="sec in uniqueSections" :key="sec" :value="sec">{{ sec }}</option>
              </select>
            </div>
            <div class="flex-1 min-w-[220px]">
              <label class="block text-xs font-semibold text-slate-600 mb-1">Korean Teacher Email</label>
              <input v-model="spflTeacherEmail" placeholder="teacher@deped.gov.ph" class="w-full p-2 border rounded-md text-sm" />
            </div>
          </div>

          <div v-if="spflSectionStudents.length" class="border rounded-lg overflow-hidden">
            <div class="bg-slate-50 px-3 py-2 text-xs font-semibold text-slate-600 flex justify-between items-center">
              <span>Students in {{ spflSection }}</span>
              <button
                type="button"
                @click="selectAllSpfl"
                class="text-xs font-medium text-amber-700 hover:text-amber-900 hover:underline"
              >
                {{
                  spflSectionStudents
                    .map(s => String(s.lrn).trim())
                    .filter(lrn => !spflEnrolledLrns.has(lrn))
                    .every(lrn => spflSelected.includes(lrn))
                  ? 'Deselect All' : 'Select All'
                }}
              </button>
            </div>
            <div class="max-h-64 overflow-y-auto divide-y">
              <label
                v-for="stu in spflSectionStudents"
                :key="stu.lrn"
                class="flex items-center gap-3 px-3 py-2 hover:bg-slate-50 cursor-pointer text-sm"
                :class="spflEnrolledLrns.has(String(stu.lrn).trim()) ? 'bg-green-50' : ''"
              >
                <input
                  type="checkbox"
                  :checked="spflEnrolledLrns.has(String(stu.lrn).trim()) || spflSelected.includes(String(stu.lrn).trim())"
                  :disabled="spflEnrolledLrns.has(String(stu.lrn).trim())"
                  @change="toggleSpflStudent(String(stu.lrn).trim())"
                  class="accent-amber-500"
                />
                <span class="flex-1">{{ stu.name }}</span>
                <span class="font-mono text-xs text-slate-400">{{ stu.lrn }}</span>
                <span v-if="spflEnrolledLrns.has(String(stu.lrn).trim())" class="text-xs text-green-600 font-medium">✓ enrolled</span>
              </label>
            </div>
          </div>
          <p v-else-if="spflSection" class="text-sm text-slate-500">No students found in this section.</p>

          <div class="flex justify-end gap-3 pt-1">
            <button
              @click="spflSelected = []"
              class="px-3 py-1.5 text-sm border rounded-lg hover:bg-slate-50"
            >Clear</button>
            <button
              @click="assignSpfl"
              :disabled="!spflSection || !spflSelected.length || spflAssigning"
              class="px-4 py-1.5 text-sm bg-amber-500 text-white rounded-lg hover:bg-amber-600 disabled:opacity-40 disabled:cursor-not-allowed"
            >
              {{ spflAssigning ? 'Assigning…' : `Assign SPFL to ${spflSelected.length} student(s)` }}
            </button>
          </div>
        </div>
      </div>

      <!-- SPFL Unenroll Panel -->
      <div class="bg-white rounded-xl border border-rose-200 shadow-sm overflow-hidden">
        <button
          @click="spflUnenrollPanel = !spflUnenrollPanel"
          class="w-full flex items-center justify-between px-4 py-3 text-sm font-semibold text-rose-800 bg-rose-50 hover:bg-rose-100 transition-colors"
        >
          <span>🗑️ Unenroll Students from SPFL (Korean)</span>
          <span class="text-xs font-normal text-rose-600">{{ spflUnenrollPanel ? '▲ Hide' : '▼ Show' }}</span>
        </button>
        <div v-if="spflUnenrollPanel" class="p-4 space-y-3">
          <div class="flex flex-wrap gap-3 items-end">
            <div class="flex-1 min-w-[180px]">
              <label class="block text-xs font-semibold text-slate-600 mb-1">Section</label>
              <select v-model="spflUnenrollSection" class="w-full p-2 border rounded-md text-sm">
                <option value="" disabled>— Pick a section —</option>
                <option v-for="sec in uniqueSections" :key="sec" :value="sec">{{ sec }}</option>
              </select>
            </div>
          </div>

          <div v-if="spflEnrolledSectionStudents.length" class="border rounded-lg overflow-hidden">
            <div class="bg-slate-50 px-3 py-2 text-xs font-semibold text-slate-600 flex justify-between items-center">
              <span>Enrolled in SPFL — {{ spflUnenrollSection }} ({{ spflEnrolledSectionStudents.length }})</span>
              <button
                type="button"
                @click="selectAllSpflUnenroll"
                class="text-xs font-medium text-rose-700 hover:text-rose-900 hover:underline"
              >
                {{
                  spflEnrolledSectionStudents.map(s => String(s.lrn).trim()).every(lrn => spflUnenrollSelected.includes(lrn))
                    ? 'Deselect All' : 'Select All'
                }}
              </button>
            </div>
            <div class="max-h-64 overflow-y-auto divide-y">
              <label
                v-for="stu in spflEnrolledSectionStudents"
                :key="stu.lrn"
                class="flex items-center gap-3 px-3 py-2 hover:bg-rose-50 cursor-pointer text-sm"
              >
                <input
                  type="checkbox"
                  :checked="spflUnenrollSelected.includes(String(stu.lrn).trim())"
                  @change="toggleSpflUnenroll(String(stu.lrn).trim())"
                  class="accent-rose-500"
                />
                <span class="flex-1">{{ stu.name }}</span>
                <span class="font-mono text-xs text-slate-400">{{ stu.lrn }}</span>
              </label>
            </div>
          </div>
          <p v-else-if="spflUnenrollSection" class="text-sm text-slate-500">No enrolled SPFL students found in this section.</p>

          <div class="flex justify-end gap-3 pt-1">
            <button
              @click="spflUnenrollSelected = []"
              class="px-3 py-1.5 text-sm border rounded-lg hover:bg-slate-50"
            >Clear</button>
            <button
              @click="unenrollAllSpfl"
              :disabled="!spflUnenrollSection || !spflEnrolledSectionStudents.length || spflUnenrolling"
              class="px-4 py-1.5 text-sm bg-rose-100 text-rose-800 border border-rose-300 rounded-lg hover:bg-rose-200 disabled:opacity-40 disabled:cursor-not-allowed"
            >
              {{ spflUnenrolling ? 'Unenrolling…' : 'Unenroll All' }}
            </button>
            <button
              @click="unenrollSpfl"
              :disabled="!spflUnenrollSection || !spflUnenrollSelected.length || spflUnenrolling"
              class="px-4 py-1.5 text-sm bg-rose-600 text-white rounded-lg hover:bg-rose-700 disabled:opacity-40 disabled:cursor-not-allowed"
            >
              {{ spflUnenrolling ? 'Unenrolling…' : `Unenroll ${spflUnenrollSelected.length} student(s)` }}
            </button>
          </div>
        </div>
      </div>

      <div class="grid grid-cols-1 md:grid-cols-3 gap-4 bg-white p-4 rounded-lg border">
        <div><label class="block text-xs font-semibold mb-1">Term</label><select v-model="selectedGradeTerm" class="w-full p-2 border rounded-md text-sm"><option v-for="t in terms" :key="t" :value="t">{{ t }}</option></select></div>
        <div><label class="block text-xs font-semibold mb-1">Section</label><select v-model="selectedGradeSection" class="w-full p-2 border rounded-md text-sm"><option value="ALL">All Sections</option><option v-for="sec in uniqueSections" :key="sec" :value="sec">{{ sec }}</option></select></div>
        <div><label class="block text-xs font-semibold mb-1">Subject</label><select v-model="selectedGradeSubject" class="w-full p-2 border rounded-md text-sm"><option value="ALL">All Subjects</option><option v-for="sub in uniqueSubjects" :key="sub" :value="sub">{{ sub }}</option></select></div>
      </div>

      <div class="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <table class="w-full text-left border-collapse">
          <thead>
            <tr class="bg-slate-50 text-xs font-semibold uppercase text-slate-600">
              <th class="p-3">LRN</th>
              <th class="p-3">Subject</th>
              <th class="p-3">Section</th>
              <th class="p-3">Term</th>
              <th class="p-3 text-center">Grade</th>
              <th class="p-3">Submitted By</th>
              <th class="p-3">S.Y.</th>
              <th class="p-3 text-right">Action</th>
            </tr>
          </thead>
          <tbody class="text-sm">
            <!-- Add Row -->
            <tr class="bg-blue-50/50">
              <td class="p-2"><input v-model="newGrade.lrn" placeholder="LRN" class="w-full p-1 border rounded text-xs" /></td>
              <td class="p-2">
                <select v-model="newGrade.subject" class="w-full p-1 border rounded text-xs">
                  <option value="" disabled>— Subject —</option>
                  <option v-for="sub in subjectsList" :key="sub" :value="sub">{{ sub }}</option>
                </select>
              </td>
              <td class="p-2"><input v-model="newGrade.section" placeholder="Section" class="w-full p-1 border rounded text-xs" /></td>
              <td class="p-2">
                <select v-model="newGrade.term" class="w-full p-1 border rounded text-xs">
                  <option v-for="t in terms" :key="t">{{t}}</option>
                </select>
              </td>
              <td class="p-2"><input v-model="newGrade.grade" type="number" placeholder="0" class="w-full p-1 border rounded text-xs text-center" /></td>
              <td class="p-2"><input v-model="newGrade.teacher_email" placeholder="Email" class="w-full p-1 border rounded text-xs" /></td>
              <td class="p-2"><input v-model="newGrade.school_year" placeholder="2026-2027" class="w-full p-1 border rounded text-xs" /></td>
              <td class="p-2 text-right"><button @click="addGrade" class="bg-blue-600 text-white px-3 py-1 rounded text-xs hover:bg-blue-700">Add</button></td>
            </tr>
            <!-- Data -->
            <tr v-for="g in grades" :key="g.id" class="border-t hover:bg-slate-50">
              <td class="p-3 font-mono text-xs">{{ g.lrn }}</td>
              <td class="p-3 font-semibold">{{ g.subject }}</td>
              <td class="p-3">{{ g.section }}</td>
              <td class="p-3 text-xs capitalize">{{ g.term }}</td>
              <td class="p-3 text-center font-bold">{{ g.grade }}</td>
              <td class="p-3 text-xs font-mono">{{ g.teacher_email }}</td>
              <td class="p-3 text-xs">{{ g.school_year }}</td>
              <td class="p-3 text-right">
                <button @click="deleteRecord('grades', g.id, fetchGrades)" class="text-red-600 text-xs hover:underline">Delete</button>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- TAB 5: FULL TERM REPORT -->
    <div v-if="activeTab === 'summary'" class="space-y-4">
      <!-- Section Selector + Print -->
      <div class="flex flex-col sm:flex-row sm:items-center justify-between bg-white p-4 rounded-lg border gap-4 no-print">
        <div class="flex items-center gap-3">
          <label class="text-xs font-semibold uppercase text-slate-600">Select Section:</label>
          <select v-model="selectedSummarySection" class="p-2 border rounded-md text-sm font-semibold text-slate-800 bg-slate-50">
            <option v-for="sec in uniqueSections" :key="sec" :value="sec">{{ sec }}</option>
          </select>
        </div>
        <button @click="() => window.print()" class="px-4 py-2 bg-emerald-600 hover:bg-emerald-700 text-white text-sm font-medium rounded-lg transition no-print">
          🖨 Print Report
        </button>
      </div>

      <!-- All-Terms Matrix Table -->
      <div class="bg-white rounded-xl border border-slate-200 shadow-sm overflow-x-auto">
        <table class="w-full text-left border-collapse min-w-max text-xs">
          <thead>
            <!-- Subject group header row -->
            <tr class="bg-slate-100 text-slate-600 border-b border-slate-200">
              <th class="p-3 sticky left-0 bg-slate-100 border-r border-slate-200 z-10 w-52" rowspan="2">Student</th>
              <template v-for="subject in subjectsList" :key="subject">
                <th class="p-2 text-center font-semibold border-l border-slate-200" colspan="4">{{ subject }}</th>
                <!-- MAPEH combined column appears right after PEH -->
                <th v-if="subject === 'PEH'" class="p-2 text-center font-semibold border-l-2 border-orange-200 bg-orange-50 text-orange-700" rowspan="2">MAPEH</th>
              </template>
              <th class="p-3 text-center border-l-2 border-slate-300 bg-emerald-50 text-emerald-700 font-bold" rowspan="2">Final Avg</th>
            </tr>
            <!-- T1 / T2 / T3 / Avg sub-header row -->
            <tr class="bg-slate-50 text-slate-500 border-b border-slate-200">
              <template v-for="subject in subjectsList" :key="subject">
                <th class="p-2 text-center font-medium border-l border-slate-200 w-10">T1</th>
                <th class="p-2 text-center font-medium w-10">T2</th>
                <th class="p-2 text-center font-medium w-10">T3</th>
                <th class="p-2 text-center font-medium text-blue-600 w-12">Avg</th>
              </template>
            </tr>
          </thead>
          <tbody class="divide-y divide-slate-100">
            <tr v-for="s in formattedSummaryStudents" :key="s.id" class="hover:bg-slate-50">
              <td class="p-3 font-semibold text-slate-800 sticky left-0 bg-white border-r border-slate-200 z-10">
                {{ s.name }}
                <div class="text-[10px] font-mono text-slate-400 font-normal">{{ s.lrn }}</div>
              </td>
              <template v-for="subject in subjectsList" :key="subject">
                <td class="p-2 text-center text-slate-700 border-l border-slate-100">{{ s[`${subject}_t1`] || '-' }}</td>
                <td class="p-2 text-center text-slate-700">{{ s[`${subject}_t2`] || '-' }}</td>
                <td class="p-2 text-center text-slate-700">{{ s[`${subject}_t3`] || '-' }}</td>
                <td class="p-2 text-center font-semibold text-blue-700 bg-blue-50/40">{{ s[`${subject}_avg`] || '-' }}</td>
                <!-- MAPEH combined cell after PEH -->
                <td v-if="subject === 'PEH'" class="p-2 text-center font-bold text-orange-700 bg-orange-50/60 border-l-2 border-orange-200">{{ s.MAPEH || '-' }}</td>
              </template>
              <td class="p-3 text-center font-bold text-emerald-600 border-l-2 border-slate-200 bg-emerald-50/20">{{ s.finalAverage }}</td>
            </tr>
            <tr v-if="formattedSummaryStudents.length === 0">
              <td :colspan="subjectsList.length * 4 + 3" class="p-8 text-center text-slate-500">
                No students or grades recorded for section <span class="font-bold">{{ selectedSummarySection }}</span>.
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- TAB 6: LEARNING MATERIALS -->
    <div v-if="activeTab === 'materials'" class="space-y-4">
      <div v-if="materialError" class="p-3 bg-red-50 border border-red-200 text-red-700 rounded-lg text-sm">{{ materialError }}</div>

      <!-- Add Form -->
      <div class="bg-white rounded-xl border border-slate-200 shadow-sm p-4 space-y-3">
        <h3 class="text-sm font-semibold text-slate-700">Add Learning Material</h3>
        <div class="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 gap-3">
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Type</label>
            <select v-model="materialForm.type" class="w-full p-2 border rounded-md text-sm">
              <option value="adm">ADM</option>
              <option value="lesson_guide">Lesson Guide</option>
              <option value="reviewer">Reviewer</option>
            </select>
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Subject</label>
            <input v-model="materialForm.subject" placeholder="e.g. Mathematics" class="w-full p-2 border rounded-md text-sm" />
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Term</label>
            <select v-model="materialForm.term" class="w-full p-2 border rounded-md text-sm">
              <option :value="1">1st Term</option>
              <option :value="2">2nd Term</option>
              <option :value="3">3rd Term</option>
            </select>
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Title</label>
            <input v-model="materialForm.title" placeholder="e.g. Q1 Reviewer" class="w-full p-2 border rounded-md text-sm" />
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">URL</label>
            <input v-model="materialForm.url" type="url" placeholder="https://..." class="w-full p-2 border rounded-md text-sm" />
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Section <span class="font-normal text-slate-400">(leave blank for all)</span></label>
            <input v-model="materialForm.section" placeholder="e.g. Grade 7 - Narra" class="w-full p-2 border rounded-md text-sm" />
          </div>
        </div>
        <div class="flex justify-end">
          <button @click="addMaterial" :disabled="materialLoading" class="px-4 py-2 bg-blue-600 hover:bg-blue-700 disabled:opacity-50 text-white text-sm font-medium rounded-lg transition">
            {{ materialLoading ? 'Adding…' : 'Add Material' }}
          </button>
        </div>
      </div>

      <!-- Materials List -->
      <div class="bg-white rounded-xl border border-slate-200 shadow-sm overflow-x-auto">
        <table class="w-full text-left border-collapse">
          <thead>
            <tr class="bg-slate-50 text-xs font-semibold uppercase text-slate-600">
              <th class="p-3">Type</th>
              <th class="p-3">Subject</th>
              <th class="p-3">Term</th>
              <th class="p-3">Title</th>
              <th class="p-3">URL</th>
              <th class="p-3">Section</th>
              <th class="p-3">Posted By</th>
              <th class="p-3 text-right">Action</th>
            </tr>
          </thead>
          <tbody class="text-sm divide-y divide-slate-100">
            <tr v-if="activeMaterials.length === 0">
              <td colspan="8" class="p-8 text-center text-slate-500 italic">No materials yet. Use the form above to add one.</td>
            </tr>
            <tr v-for="m in activeMaterials" :key="m.id" class="hover:bg-slate-50">
              <td class="p-3">
                <span class="px-2 py-0.5 rounded-full text-xs font-medium"
                  :class="m.type === 'adm' ? 'bg-blue-100 text-blue-700' : m.type === 'lesson_guide' ? 'bg-emerald-100 text-emerald-700' : 'bg-amber-100 text-amber-700'">
                  {{ m.type === 'adm' ? 'ADM' : m.type === 'lesson_guide' ? 'Lesson Guide' : 'Reviewer' }}
                </span>
              </td>
              <td class="p-3 font-semibold">{{ m.subject }}</td>
              <td class="p-3 text-xs">{{ m.term === 1 ? '1st' : m.term === 2 ? '2nd' : '3rd' }} Term</td>
              <td class="p-3">{{ m.title }}</td>
              <td class="p-3 max-w-xs truncate">
                <a :href="m.url" target="_blank" rel="noopener" class="text-blue-600 hover:underline text-xs">{{ m.url }}</a>
              </td>
              <td class="p-3 text-xs text-slate-500">{{ m.section || 'All sections' }}</td>
              <td class="p-3 text-xs font-mono text-slate-500">{{ m.submitted_by || '—' }}</td>
              <td class="p-3 text-right">
                <button @click="deleteMaterial(m.id)" class="text-red-600 text-xs hover:underline">Delete</button>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- TAB: ANNOUNCEMENTS -->
    <div v-if="activeTab === 'announcements'" class="-mx-4 sm:-mx-6">
      <AdminAnnouncementsView />
    </div>

    <!-- TAB: RANKINGS -->
    <div v-if="activeTab === 'rankings'" class="space-y-4">

      <!-- Controls -->
      <div class="flex flex-wrap gap-3 items-center bg-white p-4 rounded-lg border shadow-sm no-print">
        <div class="flex items-center gap-2">
          <label class="text-xs font-semibold uppercase text-slate-600">Grade Level:</label>
          <select v-model="rankingsGradeLevel" class="p-2 border rounded-md text-sm font-semibold text-slate-800 bg-slate-50">
            <option value="ALL">All Grade Levels</option>
            <option v-for="gl in uniqueGradeLevels" :key="gl" :value="gl">Grade {{ gl }}</option>
          </select>
        </div>
        <div class="flex items-center gap-2">
          <label class="text-xs font-semibold uppercase text-slate-600">Section:</label>
          <select v-model="rankingsSection" class="p-2 border rounded-md text-sm font-semibold text-slate-800 bg-slate-50">
            <option value="ALL">All Sections</option>
            <option v-for="sec in uniqueSections.filter(s => rankingsGradeLevel === 'ALL' || students.some(st => st.section === s && String(st.grade_level) === String(rankingsGradeLevel)))" :key="sec" :value="sec">{{ sec }}</option>
          </select>
        </div>
        <div class="flex items-center gap-2">
          <label class="text-xs font-semibold uppercase text-slate-600">Term:</label>
          <select v-model="rankingsTerm" class="p-2 border rounded-md text-sm font-semibold text-slate-800 bg-slate-50">
            <option value="ALL">Final Average (All Terms)</option>
            <option value="term 1">Term 1</option>
            <option value="term 2">Term 2</option>
            <option value="term 3">Term 3</option>
          </select>
        </div>
        <button v-if="rankingsLoading" disabled class="ml-auto px-4 py-2 bg-slate-300 text-slate-500 text-sm rounded-lg cursor-not-allowed">Loading…</button>
        <div v-else class="ml-auto flex gap-2">
          <button @click="fetchAllGrades()" class="px-4 py-2 bg-slate-100 hover:bg-slate-200 text-slate-700 text-sm font-medium rounded-lg border transition">↻ Refresh</button>
          <button @click="downloadRankingsCSV()" class="px-4 py-2 bg-amber-600 hover:bg-amber-700 text-white text-sm font-medium rounded-lg transition">⬇ Download CSV</button>
        </div>
      </div>

      <!-- Summary badge -->
      <div class="flex gap-3 flex-wrap no-print">
        <div class="bg-amber-50 border border-amber-200 rounded-lg px-4 py-2 text-sm">
          <span class="text-amber-700 font-semibold">{{ rankedStudents.length }}</span>
          <span class="text-slate-500 ml-1">student(s) ranked</span>
        </div>
        <div class="bg-blue-50 border border-blue-200 rounded-lg px-4 py-2 text-sm font-semibold text-blue-700" v-if="rankingsGradeLevel !== 'ALL' && rankingsSection === 'ALL'">
          🏫 Whole Grade {{ rankingsGradeLevel }} Ranking — all sections combined
        </div>
        <div class="bg-slate-50 border border-slate-200 rounded-lg px-4 py-2 text-sm text-slate-600" v-else>
          {{ rankingsSection !== 'ALL' ? `Section ${rankingsSection}` : 'Per-section ranking' }}
        </div>
        <div class="bg-slate-50 border border-slate-200 rounded-lg px-4 py-2 text-sm text-slate-500">
          {{ rankingsTerm === 'ALL' ? 'Final average (all 3 terms required)' : rankingsTerm.replace('term ','Term ') + ' grades' }}
        </div>
      </div>

      <!-- Rankings Table -->
      <div class="bg-white rounded-xl border border-slate-200 shadow-sm overflow-x-auto">
        <table class="w-full text-left border-collapse min-w-max text-xs">
          <thead>
            <tr class="bg-amber-700 text-white text-xs uppercase">
              <th class="p-3 text-center w-12">Rank</th>
              <th class="p-3 sticky left-0 bg-amber-700 z-10 w-48">Student</th>
              <th class="p-3 text-center">Gr.</th>
              <th class="p-3 text-center">Section</th>
              <th class="p-3 text-center">Filipino</th>
              <th class="p-3 text-center">English</th>
              <th class="p-3 text-center">Math</th>
              <th class="p-3 text-center">Science</th>
              <th class="p-3 text-center">AP</th>
              <th class="p-3 text-center">Values Ed</th>
              <th class="p-3 text-center">TLE</th>
              <th class="p-3 text-center bg-orange-700">MAPEH</th>
              <th class="p-3 text-center">SPFL</th>
              <th class="p-3 text-center bg-emerald-700 w-20">Average</th>
            </tr>
          </thead>
          <tbody class="divide-y divide-slate-100">
            <template v-for="(r, idx) in rankedStudents" :key="r.lrn">
              <!-- Section divider: show when per-section mode and section changes -->
              <tr v-if="rankingsSection === 'ALL' && rankingsGradeLevel === 'ALL' && (idx === 0 || r.section !== rankedStudents[idx-1].section)"
                  class="bg-amber-800">
                <td colspan="14" class="px-4 py-2 text-xs font-bold text-white uppercase tracking-widest">
                  📋 Section: {{ r.section }}
                </td>
              </tr>
              <tr :class="[
                r.rank === 1 ? 'bg-amber-50' : r.rank === 2 ? 'bg-slate-50' : r.rank === 3 ? 'bg-orange-50' : 'hover:bg-slate-50',
                'transition-colors'
              ]">
                <!-- Rank badge -->
                <td class="p-3 text-center font-bold">
                  <span :class="[
                    'inline-flex items-center justify-center w-7 h-7 rounded-full text-xs font-bold',
                    r.rank === 1 ? 'bg-amber-400 text-white' :
                    r.rank === 2 ? 'bg-slate-400 text-white' :
                    r.rank === 3 ? 'bg-orange-400 text-white' : 'bg-slate-100 text-slate-600'
                  ]">{{ r.rank }}</span>
                </td>
                <td class="p-3 font-semibold text-slate-800 sticky left-0 bg-inherit z-10">
                  {{ r.name }}
                  <div class="text-[10px] font-mono text-slate-400 font-normal">{{ r.lrn }}</div>
                </td>
                <td class="p-3 text-center text-slate-500 text-xs">{{ r.grade_level ? `G${r.grade_level}` : '–' }}</td>
                <td class="p-3 text-center text-slate-600">{{ r.section }}</td>
                <td class="p-2 text-center" :class="r.Filipino !== '' && r.Filipino < 75 ? 'text-red-600 font-semibold' : 'text-slate-700'">{{ r.Filipino !== '' ? r.Filipino : '–' }}</td>
                <td class="p-2 text-center" :class="r.English !== '' && r.English < 75 ? 'text-red-600 font-semibold' : 'text-slate-700'">{{ r.English !== '' ? r.English : '–' }}</td>
                <td class="p-2 text-center" :class="r.Mathematics !== '' && r.Mathematics < 75 ? 'text-red-600 font-semibold' : 'text-slate-700'">{{ r.Mathematics !== '' ? r.Mathematics : '–' }}</td>
                <td class="p-2 text-center" :class="r.Science !== '' && r.Science < 75 ? 'text-red-600 font-semibold' : 'text-slate-700'">{{ r.Science !== '' ? r.Science : '–' }}</td>
                <td class="p-2 text-center" :class="r.AP !== '' && r.AP < 75 ? 'text-red-600 font-semibold' : 'text-slate-700'">{{ r.AP !== '' ? r.AP : '–' }}</td>
                <td class="p-2 text-center" :class="r.ValuesEd !== '' && r.ValuesEd < 75 ? 'text-red-600 font-semibold' : 'text-slate-700'">{{ r.ValuesEd !== '' ? r.ValuesEd : '–' }}</td>
                <td class="p-2 text-center" :class="r.TLE !== '' && r.TLE < 75 ? 'text-red-600 font-semibold' : 'text-slate-700'">{{ r.TLE !== '' ? r.TLE : '–' }}</td>
                <td class="p-2 text-center bg-orange-50/60" :class="r.MAPEH !== '' && r.MAPEH < 75 ? 'text-red-600 font-bold' : 'text-orange-700 font-semibold'">{{ r.MAPEH !== '' ? r.MAPEH : '–' }}</td>
                <td class="p-2 text-center text-slate-500 italic">{{ r.SPFL !== '' ? r.SPFL : '–' }}</td>
                <td class="p-2 text-center font-bold text-emerald-700 bg-emerald-50/40">{{ r.average }}</td>
              </tr>
            </template>
            <tr v-if="rankingsLoading">
              <td colspan="14" class="p-10 text-center text-slate-400">Loading grades…</td>
            </tr>
            <tr v-else-if="allGrades.length === 0">
              <td colspan="14" class="p-10 text-center text-slate-400">
                Select a Grade Level or Section above, then click <strong>↻ Refresh</strong> to load rankings.
              </td>
            </tr>
            <tr v-else-if="rankedStudents.length === 0">
              <td colspan="14" class="p-10 text-center text-slate-400">
                No students found for the selected filter.<br>
                <span class="text-xs">Students need at least one subject grade for the selected term to appear in rankings.</span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>

    </div><!-- end rankings tab -->

    <!-- ── EDIT TEACHER MODAL ─────────────────────────────────────────────── -->
    <div v-if="editingTeacher" class="fixed inset-0 bg-black/40 z-50 flex items-center justify-center p-4">
      <div class="bg-white rounded-xl shadow-lg border w-full max-w-md p-6 space-y-4">
        <h2 class="text-lg font-bold text-slate-800">Edit Teacher</h2>
        <div class="space-y-3">
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Name</label>
            <input v-model="editTeacherForm.name" class="w-full p-2 border rounded-md text-sm" />
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Email</label>
            <input v-model="editTeacherForm.email" type="email" class="w-full p-2 border rounded-md text-sm" />
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Role</label>
            <select v-model="editTeacherForm.role" class="w-full p-2 border rounded-md text-sm">
              <option value="teacher">Subject Teacher</option>
              <option value="adviser">Adviser</option>
            </select>
          </div>
        </div>
        <div class="flex justify-end gap-3 pt-2">
          <button @click="editingTeacher = null" class="px-4 py-2 text-sm border rounded-lg hover:bg-slate-50">Cancel</button>
          <button @click="saveEditTeacher" class="px-4 py-2 text-sm bg-blue-600 text-white rounded-lg hover:bg-blue-700">Save Changes</button>
        </div>
      </div>
    </div>

    <!-- ── EDIT STUDENT MODAL ─────────────────────────────────────────────── -->
    <div v-if="editingStudent" class="fixed inset-0 bg-black/40 z-50 flex items-center justify-center p-4">
      <div class="bg-white rounded-xl shadow-lg border w-full max-w-md p-6 space-y-4">
        <h2 class="text-lg font-bold text-slate-800">Edit Student</h2>
        <div class="space-y-3">
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">LRN</label>
            <input v-model="editStudentForm.lrn" class="w-full p-2 border rounded-md text-sm font-mono" />
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Full Name</label>
            <input v-model="editStudentForm.name" class="w-full p-2 border rounded-md text-sm" />
          </div>
          <div class="grid grid-cols-2 gap-3">
            <div>
              <label class="block text-xs font-semibold text-slate-600 mb-1">Sex</label>
              <select v-model="editStudentForm.sex" class="w-full p-2 border rounded-md text-sm">
                <option value="M">Male</option>
                <option value="F">Female</option>
              </select>
            </div>
            <div>
              <label class="block text-xs font-semibold text-slate-600 mb-1">Section</label>
              <input v-model="editStudentForm.section" class="w-full p-2 border rounded-md text-sm" />
            </div>
          </div>
          <div class="grid grid-cols-2 gap-3">
            <div>
              <label class="block text-xs font-semibold text-slate-600 mb-1">Grade Level</label>
              <select v-model="editStudentForm.grade_level" class="w-full p-2 border rounded-md text-sm">
                <option value="">— Not set —</option>
                <option value="7">Grade 7</option>
                <option value="8">Grade 8</option>
                <option value="9">Grade 9</option>
                <option value="10">Grade 10</option>
                <option value="11">Grade 11</option>
                <option value="12">Grade 12</option>
              </select>
            </div>
            <div>
              <label class="block text-xs font-semibold text-slate-600 mb-1">Birthday</label>
              <input v-model="editStudentForm.birthday" type="date" class="w-full p-2 border rounded-md text-sm" />
            </div>
          </div>
        </div>
        <div class="flex justify-end gap-3 pt-2">
          <button @click="editingStudent = null" class="px-4 py-2 text-sm border rounded-lg hover:bg-slate-50">Cancel</button>
          <button @click="saveEditStudent" class="px-4 py-2 text-sm bg-blue-600 text-white rounded-lg hover:bg-blue-700">Save Changes</button>
        </div>
      </div>
    </div>

    <!-- ── EDIT ADVISER SECTION MODAL ────────────────────────────────────── -->
    <div v-if="editingAdviser" class="fixed inset-0 bg-black/40 z-50 flex items-center justify-center p-4">
      <div class="bg-white rounded-xl shadow-lg border w-full max-w-md p-6 space-y-4">
        <h2 class="text-lg font-bold text-slate-800">Edit Adviser Mapping</h2>
        <div class="space-y-3">
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Teacher</label>
            <select v-model="editAdviserForm.teacher_email" class="w-full p-2 border rounded-md text-sm">
              <option v-for="t in teachers" :key="t.id" :value="t.email">{{ t.name }} ({{ t.email }})</option>
            </select>
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Section</label>
            <input v-model="editAdviserForm.section" class="w-full p-2 border rounded-md text-sm" />
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">School Year</label>
            <input v-model="editAdviserForm.school_year" placeholder="e.g. 2026-2027" class="w-full p-2 border rounded-md text-sm" />
          </div>
        </div>
        <div class="flex justify-end gap-3 pt-2">
          <button @click="editingAdviser = null" class="px-4 py-2 text-sm border rounded-lg hover:bg-slate-50">Cancel</button>
          <button @click="saveEditAdviser" class="px-4 py-2 text-sm bg-blue-600 text-white rounded-lg hover:bg-blue-700">Save Changes</button>
        </div>
      </div>
    </div>

    <!-- ── STUDENT REPORT CARD (SF9) MODAL ──────────────────────────────── -->
    <div v-if="printingStudent" class="fixed inset-0 bg-black/50 z-50 flex items-start justify-center p-4 overflow-y-auto">
      <div class="bg-white rounded-xl shadow-2xl border w-full max-w-6xl my-6">

        <!-- Modal Header -->
        <div class="flex items-center justify-between px-6 py-4 border-b no-print">
          <h2 class="text-base font-bold text-slate-800">
            SF9 – Learner's Performance Report
            <span class="ml-2 text-sm font-normal text-slate-500">{{ printingStudent.name }}</span>
          </h2>
          <div class="flex gap-2">
            <button @click="printCard" :disabled="printCardLoading"
              class="px-4 py-2 bg-emerald-600 hover:bg-emerald-700 disabled:opacity-50 text-white text-sm font-medium rounded-lg transition">
              <span v-if="printCardLoading">Loading…</span>
              <span v-else>🖨 Print (A4 Landscape)</span>
            </button>
            <button @click="printingStudent = null" class="px-4 py-2 text-sm border rounded-lg hover:bg-slate-50">Close</button>
          </div>
        </div>

        <!-- Loading state -->
        <div v-if="printCardLoading" class="p-10 text-center text-slate-400">Loading data…</div>

        <!-- ══ SF9 Print Area — official two-column A4 landscape layout ══ -->
        <div v-if="!printCardLoading" id="sf9-print-area"
          style="padding:4mm;font-family:'Bookman Old Style',Georgia,serif;font-size:8.5pt;color:#000;background:#fff;line-height:1.2;">

          <!-- Outer border box -->
          <div style="border:2px solid #000;padding:3px;">

            <!-- ── TOP ROW: Left = school header text | Right = attendance table ── -->
            <!-- colgroup mirrors body: 48% left | 4% gutter | 48% right so columns align -->
            <table style="border-collapse:collapse;width:100%;table-layout:fixed;border:none;margin-bottom:2px;">
              <colgroup><col style="width:48%"><col style="width:4%"><col style="width:48%"></colgroup>
              <tr>
                <!-- School header with logos — logos hug the text, right logo stays fully inside this cell -->
                <td style="border:none;padding-right:2px;">
                  <div style="display:flex;align-items:center;gap:2px;">
                    <img src="/images/leftlogo.png" alt="DepEd Logo" style="height:58px;width:58px;object-fit:contain;flex-shrink:0;margin-right:4px;" />
                    <div style="flex:1;text-align:center;">
                      <div style="font-size:8.5pt;">Republic of the Philippines</div>
                      <div style="font-size:8.5pt;">Department of Education</div>
                      <div style="font-size:8.5pt;">National Capital Region</div>
                      <div style="font-size:8.5pt;">City Schools Division of Las Pinas</div>
                      <div style="font-size:11pt;font-weight:bold;text-transform:uppercase;margin:1px 0;">LAS PINAS EAST NATIONAL HIGH SCHOOL</div>
                      <div style="font-size:7.5pt;">Kasoy St. Verdant Acres Subd., Pamplona III, Las Pinas City</div>
                    </div>
                    <img src="/images/rightlogo.png" alt="School Logo" style="height:58px;width:58px;object-fit:contain;flex-shrink:0;margin-left:4px;" />
                  </div>
                </td>
                <td style="border:none;"></td>
                <!-- Attendance table top-right -->
                <td style="border:2px solid #000;vertical-align:top;padding:2px;">
                  <table style="border-collapse:collapse;width:100%;font-size:7pt;table-layout:fixed;">
                    <tr>
                      <td style="border:1px solid #000;padding:1px 2px;font-weight:bold;white-space:nowrap;">Month</td>
                      <td v-for="m in SF9_MONTHS" :key="m" style="border:1px solid #000;padding:1px;text-align:center;font-weight:bold;">{{ m }}</td>
                      <td style="border:1px solid #000;padding:1px;text-align:center;font-weight:bold;">Total</td>
                    </tr>
                    <tr>
                      <td style="border:1px solid #000;padding:1px 2px;font-size:6.5pt;white-space:nowrap;">No. of Class Days</td>
                      <td v-for="k in SF9_MONTH_KEYS" :key="k" style="border:1px solid #000;padding:1px;text-align:center;">{{ pcDays(k) || '' }}</td>
                      <td style="border:1px solid #000;padding:1px;text-align:center;font-weight:bold;">{{ pcTotalDays() || '' }}</td>
                    </tr>
                    <tr>
                      <td style="border:1px solid #000;padding:1px 2px;font-size:6.5pt;white-space:nowrap;">No. of Days Present</td>
                      <td v-for="k in SF9_MONTH_KEYS" :key="k" style="border:1px solid #000;padding:1px;text-align:center;">{{ pcPresent(k) || '' }}</td>
                      <td style="border:1px solid #000;padding:1px;text-align:center;font-weight:bold;">{{ pcTotalPresent() || '' }}</td>
                    </tr>
                    <tr>
                      <td style="border:1px solid #000;padding:1px 2px;font-size:6.5pt;white-space:nowrap;">No. of Days Absent</td>
                      <td v-for="k in SF9_MONTH_KEYS" :key="k" style="border:1px solid #000;padding:1px;text-align:center;">{{ pcAbsent(k) || '' }}</td>
                      <td style="border:1px solid #000;padding:1px;text-align:center;font-weight:bold;">{{ pcTotalAbsent() || '' }}</td>
                    </tr>
                  </table>
                </td>
              </tr>
            </table>

            <!-- ── TWO-COLUMN BODY ── -->
            <table style="border-collapse:collapse;width:100%;table-layout:fixed;border:none;">
              <colgroup><col style="width:48%"><col style="width:4%"><col style="width:48%"></colgroup>
              <tr>

                <!-- ════ LEFT COLUMN ════ -->
                <td style="vertical-align:top;border:none;padding-right:6px;">

                  <!-- Title block -->
                  <div style="border:2px solid #000;text-align:center;padding:2px 0;margin-bottom:2px;">
                    <div style="font-size:11pt;font-weight:bold;text-transform:uppercase;letter-spacing:0.5px;">LEARNER'S PERFORMANCE REPORT</div>
                    <div style="font-size:8pt;">School Year 2026-2027</div>
                  </div>

                  <!-- Student info table -->
                  <table style="border-collapse:collapse;width:100%;font-size:8pt;margin-bottom:2px;">
                    <tr>
                      <td style="border:1px solid #000;padding:1px 3px;font-weight:bold;white-space:nowrap;">Name:</td>
                      <td style="border:1px solid #000;padding:1px 3px;" colspan="5">{{ printingStudent.name }}</td>
                      <td style="border:1px solid #000;padding:1px 2px;font-weight:bold;white-space:nowrap;">Age:</td>
                      <td style="border:1px solid #000;padding:1px 2px;text-align:center;">{{ ageFrom(printingStudent.birthday) }}</td>
                      <td style="border:1px solid #000;padding:1px 2px;font-weight:bold;white-space:nowrap;">Sex:</td>
                      <td style="border:1px solid #000;padding:1px 2px;text-align:center;">{{ printingStudent.sex === 'M' ? 'Male' : 'Female' }}</td>
                    </tr>
                    <tr>
                      <td style="border:1px solid #000;padding:1px 3px;font-weight:bold;white-space:nowrap;">LRN:</td>
                      <td style="border:1px solid #000;padding:1px 3px;font-family:monospace;" colspan="5">{{ printingStudent.lrn }}</td>
                      <td style="border:1px solid #000;padding:1px 2px;font-weight:bold;white-space:nowrap;">Grade:</td>
                      <td style="border:1px solid #000;padding:1px 2px;text-align:center;">{{ printingStudent.grade_level || printingStudent.section?.match(/\d+/)?.[0] || '' }}</td>
                      <td style="border:1px solid #000;padding:1px 2px;font-weight:bold;white-space:nowrap;">Section:</td>
                      <td style="border:1px solid #000;padding:1px 2px;">{{ printingStudent.section }}</td>
                    </tr>
                    <tr>
                      <td style="border:1px solid #000;padding:1px 3px;font-weight:bold;" colspan="10">Track (SHS only): _______________________________________</td>
                    </tr>
                  </table>

                  <!-- Dear Parents letter -->
                  <div style="font-size:7.5pt;margin-bottom:3px;border:1px solid #000;padding:2px 4px;">
                    <div style="font-weight:bold;">Dear Parents / Guardian,</div>
                    <div style="margin-top:1px;">&#160;&#160;This Performance Report presents your child's progress and achievement in the different learning areas.</div>
                    <div>&#160;&#160;The school welcomes you to reach out should you wish to know more about your child's learning and performance.</div>
                  </div>

                  <!-- Signatories -->
                  <table style="border-collapse:collapse;width:100%;font-size:8pt;margin-bottom:3px;">
                    <tr>
                      <td style="border:none;text-align:center;padding-top:16px;width:48%;">
                        <div style="border-top:1px solid #000;padding-top:2px;font-weight:bold;text-transform:uppercase;">NELSON A. IMACULATA JR.</div>
                        <div>School Head</div>
                      </td>
                      <td style="border:none;width:4%;"></td>
                      <td style="border:none;text-align:center;padding-top:16px;width:48%;">
                        <div style="border-top:1px solid #000;padding-top:2px;font-weight:bold;text-transform:uppercase;">{{ printCardAdviser || '________________________' }}</div>
                        <div>Adviser</div>
                      </td>
                    </tr>
                  </table>

                  <!-- LEARNING PROGRESS AND ACHIEVEMENT table -->
                  <table style="border-collapse:collapse;width:100%;font-size:7.5pt;">
                    <thead>
                      <tr>
                        <th style="background:#002060;color:#fff;border:1px solid #000;padding:2px 3px;text-align:left;" colspan="6">LEARNING PROGRESS AND ACHIEVEMENT</th>
                      </tr>
                      <tr>
                        <th style="border:1px solid #000;padding:2px 3px;text-align:left;">Learning Areas</th>
                        <th style="border:1px solid #000;padding:2px;text-align:center;width:28px;">T1</th>
                        <th style="border:1px solid #000;padding:2px;text-align:center;width:28px;">T2</th>
                        <th style="border:1px solid #000;padding:2px;text-align:center;width:28px;">T3</th>
                        <th style="border:1px solid #000;padding:2px;text-align:center;width:52px;">Final Grade</th>
                        <th style="border:1px solid #000;padding:2px;text-align:center;width:46px;">Remarks</th>
                      </tr>
                    </thead>
                    <tbody>
                      <template v-for="subj in SUBJECTS_SF9" :key="subj.key">
                        <!-- MAPEH composite row: per-term averages of MA+PEH, plus overall final grade -->
                        <tr v-if="subj.composite" style="background:#f0f4ff;">
                          <td style="border:1px solid #000;padding:2px 3px;font-weight:bold;">{{ subj.label }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;font-weight:bold;">{{ mapehTermAvg(printingStudent.lrn, 'term 1') }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;font-weight:bold;">{{ mapehTermAvg(printingStudent.lrn, 'term 2') }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;font-weight:bold;">{{ mapehTermAvg(printingStudent.lrn, 'term 3') }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;font-weight:bold;">{{ subjectAvg(printingStudent.lrn, subj.key) || '' }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;font-size:7pt;">{{ gradeRemarks(subjectAvg(printingStudent.lrn, subj.key)) }}</td>
                        </tr>
                        <!-- Sub-rows (Music and Arts / PEH) -->
                        <tr v-else-if="subj.sub" style="background:#fafbff;">
                          <td style="border:1px solid #000;padding:2px 3px;padding-left:10px;font-style:italic;">{{ subj.label }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;">{{ gradeVal(printingStudent.lrn, subj.key, 'term 1') || '' }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;">{{ gradeVal(printingStudent.lrn, subj.key, 'term 2') || '' }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;">{{ gradeVal(printingStudent.lrn, subj.key, 'term 3') || '' }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;font-weight:bold;">{{ subjectAvg(printingStudent.lrn, subj.key) || '' }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;font-size:7pt;">{{ gradeRemarks(subjectAvg(printingStudent.lrn, subj.key)) }}</td>
                        </tr>
                        <!-- Normal subject row (hide elective rows if student has no grades for it) -->
                        <tr v-else-if="!subj.elective || hasElective(printingStudent.lrn, subj.key)">
                          <td style="border:1px solid #000;padding:2px 3px;">{{ subj.label }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;">{{ gradeVal(printingStudent.lrn, subj.key, 'term 1') || '' }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;">{{ gradeVal(printingStudent.lrn, subj.key, 'term 2') || '' }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;">{{ gradeVal(printingStudent.lrn, subj.key, 'term 3') || '' }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;font-weight:bold;">{{ subjectAvg(printingStudent.lrn, subj.key) || '' }}</td>
                          <td style="border:1px solid #000;padding:2px;text-align:center;font-size:7pt;">{{ gradeRemarks(subjectAvg(printingStudent.lrn, subj.key)) }}</td>
                        </tr>
                      </template>
                      <!-- General Average row -->
                      <tr style="font-weight:bold;background:#f0f8f0;">
                        <td style="border:1px solid #000;padding:2px 3px;">General Average</td>
                        <td style="border:1px solid #000;" colspan="3"></td>
                        <td style="border:1px solid #000;padding:2px;text-align:center;font-size:10pt;">{{ finalAvg(printingStudent.lrn) || '' }}</td>
                        <td style="border:1px solid #000;padding:2px;text-align:center;font-size:7pt;">{{ finalRemarks(finalAvg(printingStudent.lrn)) }}</td>
                      </tr>
                    </tbody>
                  </table>

                  <!-- Performance Descriptors -->
                  <table style="border-collapse:collapse;width:100%;font-size:7pt;margin-top:3px;">
                    <thead>
                      <tr>
                        <th style="background:#002060;color:#fff;border:1px solid #000;padding:2px;text-align:center;" colspan="3">PERFORMANCE DESCRIPTORS</th>
                      </tr>
                      <tr>
                        <th style="border:1px solid #000;padding:2px;text-align:center;">Grading Scale</th>
                        <th style="border:1px solid #000;padding:2px;text-align:center;">Descriptors</th>
                        <th style="border:1px solid #000;padding:2px;text-align:center;">Remarks</th>
                      </tr>
                    </thead>
                    <tbody>
                      <tr><td style="border:1px solid #000;padding:1px;text-align:center;">90-100</td><td style="border:1px solid #000;padding:1px;text-align:center;">Advancing</td><td style="border:1px solid #000;padding:1px;text-align:center;">Passed</td></tr>
                      <tr><td style="border:1px solid #000;padding:1px;text-align:center;">80-89</td><td style="border:1px solid #000;padding:1px;text-align:center;">Benchmarking</td><td style="border:1px solid #000;padding:1px;text-align:center;">Passed</td></tr>
                      <tr><td style="border:1px solid #000;padding:1px;text-align:center;">75-79</td><td style="border:1px solid #000;padding:1px;text-align:center;">Connecting</td><td style="border:1px solid #000;padding:1px;text-align:center;">Passed</td></tr>
                      <tr><td style="border:1px solid #000;padding:1px;text-align:center;">65-74</td><td style="border:1px solid #000;padding:1px;text-align:center;">Developing</td><td style="border:1px solid #000;padding:1px;text-align:center;">Failed</td></tr>
                      <tr><td style="border:1px solid #000;padding:1px;text-align:center;">0-64</td><td style="border:1px solid #000;padding:1px;text-align:center;">Emerging</td><td style="border:1px solid #000;padding:1px;text-align:center;">Failed</td></tr>
                    </tbody>
                  </table>

                </td><!-- end LEFT COLUMN -->

                <!-- VERTICAL DIVIDER (fold gutter) -->
                <td style="padding:0;position:relative;">
                  <div style="position:absolute;left:50%;top:0;bottom:0;border-left:2px solid #000;"></div>
                </td>

                <!-- ════ RIGHT COLUMN ════ -->
                <td style="vertical-align:top;border:none;padding-left:6px;">

                  <!-- TEACHER'S COMMENTS / REMARKS -->
                  <table style="border-collapse:collapse;width:100%;font-size:7.5pt;margin-bottom:8px;">
                    <thead>
                      <tr>
                        <th style="background:#002060;color:#fff;border:1px solid #000;padding:3px;text-align:center;" colspan="2">TEACHER'S COMMENTS / REMARKS</th>
                      </tr>
                    </thead>
                    <tbody>
                      <tr>
                        <td style="border:1px solid #000;padding:3px 4px;font-weight:bold;width:42px;vertical-align:top;white-space:nowrap;">Term 1</td>
                        <td style="border:1px solid #000;padding:4px;height:56px;vertical-align:top;">{{ printCardComments['term 1'] || '' }}</td>
                      </tr>
                      <tr>
                        <td style="border:1px solid #000;padding:3px 4px;font-weight:bold;vertical-align:top;white-space:nowrap;">Term 2</td>
                        <td style="border:1px solid #000;padding:4px;height:56px;vertical-align:top;">{{ printCardComments['term 2'] || '' }}</td>
                      </tr>
                      <tr>
                        <td style="border:1px solid #000;padding:3px 4px;font-weight:bold;vertical-align:top;white-space:nowrap;">Term 3</td>
                        <td style="border:1px solid #000;padding:4px;height:56px;vertical-align:top;">{{ printCardComments['term 3'] || '' }}</td>
                      </tr>
                    </tbody>
                  </table>

                  <!-- PARENT/S GUARDIAN'S SIGNATURE -->
                  <table style="border-collapse:collapse;width:100%;font-size:7.5pt;margin-bottom:8px;">
                    <thead>
                      <tr>
                        <th style="background:#002060;color:#fff;border:1px solid #000;padding:3px;text-align:center;" colspan="2">PARENT/S GUARDIAN'S SIGNATURE</th>
                      </tr>
                    </thead>
                    <tbody>
                      <tr>
                        <td style="border:1px solid #000;padding:3px 4px;font-weight:bold;vertical-align:top;width:42px;white-space:nowrap;">Term 1</td>
                        <td style="border:1px solid #000;padding:4px;height:40px;"></td>
                      </tr>
                      <tr>
                        <td style="border:1px solid #000;padding:3px 4px;font-weight:bold;vertical-align:top;white-space:nowrap;">Term 2</td>
                        <td style="border:1px solid #000;padding:4px;height:40px;"></td>
                      </tr>
                      <tr>
                        <td style="border:1px solid #000;padding:3px 4px;font-weight:bold;vertical-align:top;white-space:nowrap;">Term 3</td>
                        <td style="border:1px solid #000;padding:4px;height:40px;"></td>
                      </tr>
                    </tbody>
                  </table>

                  <!-- CERTIFICATE OF TRANSFER -->
                  <table style="border-collapse:collapse;width:100%;font-size:7pt;margin-bottom:8px;">
                    <thead>
                      <tr>
                        <th style="background:#002060;color:#fff;border:1px solid #000;padding:3px;text-align:center;" colspan="2">CERTIFICATE OF TRANSFER</th>
                      </tr>
                    </thead>
                    <tbody>
                      <tr>
                        <td style="border:1px solid #000;padding:4px 5px;line-height:1.5;" colspan="2">
                          This is to certify that the above-named learner has satisfactorily completed the requirements for the grade level indicated and is eligible for admission to the next grade level.
                        </td>
                      </tr>
                      <tr>
                        <td style="border:1px solid #000;padding:4px 5px;">Admitted to Grade: ___________</td>
                        <td style="border:1px solid #000;padding:4px 5px;">Eligible for Grade: ___________</td>
                      </tr>
                      <tr>
                        <td style="border:1px solid #000;padding:5px;text-align:center;padding-top:22px;" colspan="2">
                          <div style="border-top:1px solid #000;padding-top:3px;font-weight:bold;text-transform:uppercase;">NELSON A. IMACULATA JR.</div>
                          <div>School Head</div>
                        </td>
                      </tr>
                    </tbody>
                  </table>

                  <!-- CANCELLATION OF ELIGIBILITY TO TRANSFER -->
                  <table style="border-collapse:collapse;width:100%;font-size:7pt;">
                    <thead>
                      <tr>
                        <th style="background:#002060;color:#fff;border:1px solid #000;padding:3px;text-align:center;" colspan="2">CANCELLATION OF ELIGIBILITY TO TRANSFER</th>
                      </tr>
                    </thead>
                    <tbody>
                      <tr>
                        <td style="border:1px solid #000;padding:4px 5px;">Admitted in: _______________</td>
                        <td style="border:1px solid #000;padding:4px 5px;">Date: _____________________</td>
                      </tr>
                      <tr>
                        <td style="border:1px solid #000;padding:5px;text-align:center;padding-top:22px;" colspan="2">
                          <div style="border-top:1px solid #000;padding-top:3px;font-weight:bold;text-transform:uppercase;">NELSON A. IMACULATA JR.</div>
                          <div>School Head</div>
                        </td>
                      </tr>
                    </tbody>
                  </table>

                </td><!-- end RIGHT COLUMN -->
              </tr>
            </table><!-- end TWO-COLUMN BODY -->

          </div><!-- end outer border box -->
        </div><!-- end sf9-print-area -->

      </div>
    </div>

    <!-- ── EDIT ASSIGNMENT MODAL ──────────────────────────────────────────── -->
    <div v-if="editingAssignment" class="fixed inset-0 bg-black/40 z-50 flex items-center justify-center p-4">
      <div class="bg-white rounded-xl shadow-lg border w-full max-w-md p-6 space-y-4">
        <h2 class="text-lg font-bold text-slate-800">Edit Subject Assignment</h2>
        <div class="space-y-3">
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Teacher</label>
            <select v-model="editAssignmentForm.teacher_email" class="w-full p-2 border rounded-md text-sm">
              <option v-for="t in teachers" :key="t.id" :value="t.email">{{ t.name }} ({{ t.email }})</option>
            </select>
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Section</label>
            <select v-model="editAssignmentForm.section" class="w-full p-2 border rounded-md text-sm">
              <option v-for="sec in uniqueSections" :key="sec" :value="sec">{{ sec }}</option>
            </select>
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">Subject</label>
            <select v-model="editAssignmentForm.subject" class="w-full p-2 border rounded-md text-sm">
              <option v-for="sub in subjectsList" :key="sub" :value="sub">{{ sub }}</option>
            </select>
          </div>
          <div>
            <label class="block text-xs font-semibold text-slate-600 mb-1">School Year</label>
            <input v-model="editAssignmentForm.school_year" placeholder="e.g. 2026-2027" class="w-full p-2 border rounded-md text-sm" />
          </div>
        </div>
        <div class="flex justify-end gap-3 pt-2">
          <button @click="editingAssignment = null" class="px-4 py-2 text-sm border rounded-lg hover:bg-slate-50">Cancel</button>
          <button @click="saveEditAssignment" class="px-4 py-2 text-sm bg-blue-600 text-white rounded-lg hover:bg-blue-700">Save Changes</button>
        </div>
      </div>
    </div>

  </div>
</template>

<style scoped>
@media print {
  .no-print { display: none !important; }
}
/* SF9 card dark header — used in both preview and printed output */
.section-header th {
  background-color: #002060 !important;
  color: #ffffff !important;
  font-weight: bold;
}
</style>