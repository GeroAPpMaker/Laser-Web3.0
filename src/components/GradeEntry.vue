<script setup>
import { ref, watch, onMounted, onUnmounted } from 'vue'
import { supabase } from '../supabase.js'
import * as XLSX from 'xlsx'

// State
const loading = ref(false)
const saving = ref(false)
const statusMessage = ref({ type: '', text: '' })
let messageTimer = null

const teacherEmail = ref('')
const assignments = ref([])
const students = ref([])
const grades = ref({}) // Key: Lrn, Value: numeric grade

// Selection Filters
const selectedAssignment = ref(null)
const selectedTerm = ref('term 1')
const schoolYear = ref('2026-2027') 

const terms = ['term 1', 'term 2', 'term 3']

// ── Excel Upload State ────────────────────────────────────────────────────────
const fileInput = ref(null)
const xlsxPanelOpen = ref(false)
const xlsxFileName = ref('')
const xlsxPreview = ref([]) // { lrn, name, grade, error: null | string }

onMounted(async () => {
  const { data: { user } } = await supabase.auth.getUser()
  if (user?.email) {
    teacherEmail.value = user.email
    await fetchAssignments()
  } else {
    showMessage('error', 'Authentication error. Please log in again.')
  }
})

onUnmounted(() => {
  if (messageTimer) clearTimeout(messageTimer)
})

async function fetchAssignments() {
  loading.value = true
  const { data, error } = await supabase
    .from('teacher_subject_assignments')
    .select('*')
    .eq('teacher_email', teacherEmail.value)

  if (error) {
    showMessage('error', 'Failed to load teacher assignments.')
  } else {
    assignments.value = data || []
    if (data?.length) {
      selectedAssignment.value = data[0]
    }
  }
  loading.value = false
}

watch([selectedAssignment, selectedTerm], async () => {
  if (!selectedAssignment.value) return
  await loadClassData()
}, { deep: true })

async function loadClassData() {
  loading.value = true
  statusMessage.value = { type: '', text: '' }
  grades.value = {}
  students.value = []

  const { section: currentSection, subject: currentSubject } = selectedAssignment.value

  // For SPFL (elective), only show students who were enrolled by the admin.
  if (currentSubject === 'SPFL') {
    const { data: enrolledRows, error: enrollErr } = await supabase
      .from('grades')
      .select('lrn')
      .eq('section', currentSection)
      .eq('subject', 'SPFL')
      .eq('school_year', schoolYear.value)

    if (enrollErr) {
      showMessage('error', 'Failed to load SPFL enrollment list.')
      loading.value = false
      return
    }

    const enrolledLrns = [...new Set((enrolledRows || []).map(r => r.lrn))]

    if (!enrolledLrns.length) {
      showMessage('info', 'No students are enrolled in SPFL for this section yet. Ask an admin to assign them first.')
      loading.value = false
      return
    }

    const { data: studentData, error: studentErr } = await supabase
      .from('students')
      .select('lrn, name')
      .in('lrn', enrolledLrns)
      .order('name', { ascending: true })

    if (studentErr) {
      showMessage('error', 'Failed to load student list.')
      loading.value = false
      return
    }

    students.value = studentData || []
  } else {
    const { data: studentData, error: studentErr } = await supabase
      .from('students')
      .select('lrn, name')
      .eq('section', currentSection)
      .order('name', { ascending: true })

    if (studentErr) {
      showMessage('error', 'Failed to load student list.')
      loading.value = false
      return
    }

    students.value = studentData || []
  }

  const { data: gradeData, error: gradeErr } = await supabase
    .from('grades')
    .select('lrn, grade')
    .match({
      section: currentSection,
      subject: currentSubject,
      term: selectedTerm.value,
      school_year: schoolYear.value
    })

  if (!gradeErr && gradeData) {
    gradeData.forEach(item => {
      grades.value[item.lrn] = item.grade
    })
  }

  loading.value = false
}

async function saveGrades() {
  saving.value = true
  statusMessage.value = { type: '', text: '' }

  const payload = []
  let hasValidationError = false

  students.value.forEach(s => {
    const rawGrade = grades.value[s.lrn]
    if (rawGrade !== undefined && rawGrade !== null && rawGrade !== '') {
      const parsedGrade = parseFloat(rawGrade)
      
      if (isNaN(parsedGrade) || parsedGrade < 0 || parsedGrade > 100) {
        hasValidationError = true
      } else {
        payload.push({
          lrn: s.lrn,
          subject: selectedAssignment.value.subject,
          term: selectedTerm.value,
          section: selectedAssignment.value.section,
          teacher_email: teacherEmail.value,
          school_year: schoolYear.value,
          grade: parsedGrade,
          updated_at: new Date().toISOString()
        })
      }
    }
  })

  if (hasValidationError) {
    showMessage('error', 'Invalid input: Grades must be a number between 0 and 100.')
    saving.value = false
    return
  }

  if (payload.length === 0) {
    showMessage('error', 'No valid grades entered to save.')
    saving.value = false
    return
  }

  const { error } = await supabase
    .from('grades')
    .upsert(payload, { onConflict: 'lrn,subject,term,section,school_year' })

  if (error) {
    showMessage('error', `Failed to save grades: ${error.message}`)
  } else {
    showMessage('success', 'Grades saved successfully!')
  }
  
  saving.value = false
}

function showMessage(type, text) {
  statusMessage.value = { type, text }
  if (messageTimer) clearTimeout(messageTimer)
  
  if (type === 'success' || type === 'info') {
    messageTimer = setTimeout(() => {
      statusMessage.value = { type: '', text: '' }
    }, 4000)
  }
}

// ── Excel Upload Logic ────────────────────────────────────────────────────────

function triggerFileInput() {
  if (fileInput.value) {
    fileInput.value.value = ''
    fileInput.value.click()
  }
}

function handleFileUpload(event) {
  const file = event.target.files?.[0]
  if (!file) return

  xlsxFileName.value = file.name

  const reader = new FileReader()
  reader.onload = (e) => {
    try {
      const data = e.target.result
      const workbook = XLSX.read(data, { type: 'binary' })
      const sheetName = workbook.SheetNames[0]
      const worksheet = workbook.Sheets[sheetName]
      const rows = XLSX.utils.sheet_to_json(worksheet, { defval: '' })

      if (!rows.length) {
        showMessage('error', 'The uploaded file is empty or has no data rows.')
        return
      }

      // Normalize headers: find the LRN and Grade column keys case-insensitively
      const sampleRow = rows[0]
      const keys = Object.keys(sampleRow)
      const lrnKey = keys.find(k => k.trim().toUpperCase() === 'LRN')
      const gradeKey = keys.find(k => k.trim().toUpperCase() === 'GRADE')

      if (!lrnKey || !gradeKey) {
        showMessage('error', 'File must have columns named "LRN" and "Grade". Download the template for the correct format.')
        return
      }

      // Build a lookup map from students roster
      const rosterMap = {}
      students.value.forEach(s => {
        rosterMap[String(s.lrn).trim()] = s.name
      })

      xlsxPreview.value = rows.map(row => {
        const lrn = String(row[lrnKey]).trim()
        const rawGrade = row[gradeKey]
        const parsedGrade = parseFloat(rawGrade)

        let error = null
        let name = rosterMap[lrn] ?? null

        if (!name) {
          error = 'LRN not found in roster'
        } else if (rawGrade === '' || rawGrade === null || rawGrade === undefined || isNaN(parsedGrade) || parsedGrade < 0 || parsedGrade > 100) {
          error = 'Invalid grade (must be 0–100)'
        }

        return {
          lrn,
          name: name ?? '—',
          grade: isNaN(parsedGrade) ? rawGrade : parsedGrade,
          error
        }
      })

      xlsxPanelOpen.value = true
    } catch (err) {
      showMessage('error', `Failed to read file: ${err.message}`)
    }
  }
  reader.readAsBinaryString(file)
}

function confirmImport() {
  const validRows = xlsxPreview.value.filter(r => !r.error)
  validRows.forEach(r => {
    grades.value[r.lrn] = r.grade
  })
  xlsxPanelOpen.value = false
  xlsxPreview.value = []
  xlsxFileName.value = ''
  saveGrades()
}

function cancelImport() {
  xlsxPanelOpen.value = false
  xlsxPreview.value = []
  xlsxFileName.value = ''
  if (fileInput.value) fileInput.value.value = ''
}

function downloadTemplate() {
  const csv = 'LRN,Grade\n'
  const blob = new Blob([csv], { type: 'text/csv' })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = 'grade_upload_template.csv'
  a.click()
  URL.revokeObjectURL(url)
}
</script>

<template>
  <div class="max-w-5xl mx-auto p-6 bg-white rounded-xl shadow-md space-y-6">
    <div class="border-b pb-4 flex justify-between items-center">
      <div>
        <h1 class="text-2xl font-bold text-gray-800">Teacher Grade Entry</h1>
        <p class="text-sm text-gray-500">Logged in as: <span class="font-semibold">{{ teacherEmail || 'Loading...' }}</span></p>
      </div>
      <span class="bg-blue-50 text-blue-700 px-3 py-1 rounded-full text-xs font-semibold">
        S.Y. {{ schoolYear }}
      </span>
    </div>

    <div class="grid grid-cols-1 md:grid-cols-2 gap-4 bg-gray-50 p-4 rounded-lg">
      <div>
        <label for="assignment-select" class="block text-xs font-semibold text-gray-600 uppercase mb-1">Class Assignment</label>
        <select 
          id="assignment-select"
          v-model="selectedAssignment" 
          :disabled="loading || saving"
          class="w-full border-gray-300 rounded-md shadow-sm focus:border-blue-500 focus:ring-blue-500 p-2 border disabled:bg-gray-100"
        >
          <option v-if="assignments.length === 0" disabled value="null">No assignments found</option>
          <option v-for="assign in assignments" :key="assign.id" :value="assign">
            {{ assign.section }} — {{ assign.subject }}
          </option>
        </select>
      </div>

      <div>
        <label for="term-select" class="block text-xs font-semibold text-gray-600 uppercase mb-1">Grading Term</label>
        <select 
          id="term-select"
          v-model="selectedTerm" 
          :disabled="loading || saving"
          class="w-full border-gray-300 rounded-md shadow-sm focus:border-blue-500 focus:ring-blue-500 p-2 border capitalize disabled:bg-gray-100"
        >
          <option v-for="t in terms" :key="t" :value="t" class="capitalize">{{ t }}</option>
        </select>
      </div>
    </div>

    <Transition name="fade">
      <div 
        v-if="statusMessage.text" 
        :class="{
          'bg-red-50 text-red-700 border-red-200': statusMessage.type === 'error',
          'bg-green-50 text-green-700 border-green-200': statusMessage.type === 'success',
          'bg-blue-50 text-blue-700 border-blue-200': statusMessage.type === 'info'
        }"
        class="p-3 rounded-md border text-sm font-medium transition-all"
        role="alert"
      >
        {{ statusMessage.text }}
      </div>
    </Transition>

    <div class="overflow-x-auto border rounded-lg">
      <table class="w-full text-left border-collapse">
        <thead>
          <tr class="bg-gray-100 text-gray-700 text-xs uppercase font-semibold border-b">
            <th class="p-3 w-1/4">LRN</th>
            <th class="p-3 w-2/4">Student Name</th>
            <th class="p-3 w-1/4 text-center">Grade (0 - 100)</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-gray-200">
          <tr v-if="loading">
            <td colspan="3" class="p-8 text-center text-gray-500 flex-col items-center">
              <svg class="animate-spin h-5 w-5 mr-3 text-blue-500 inline" xmlns="http://www.w3.org/2000/svg" fill="none" viewBox="0 0 24 24"><circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4"></circle><path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8v8H4z"></path></svg>
              Loading roster...
            </td>
          </tr>
          <tr v-else-if="students.length === 0">
            <td colspan="3" class="p-6 text-center text-gray-500">No students found for this section.</td>
          </tr>
          <tr v-for="student in students" :key="student.lrn" class="hover:bg-gray-50 transition-colors">
            <td class="p-3 font-mono text-sm text-gray-600">{{ student.lrn }}</td>
            <td class="p-3 font-medium text-gray-800">{{ student.name }}</td>
            <td class="p-3 text-center">
              <input 
                type="number" 
                v-model.number="grades[student.lrn]" 
                :disabled="saving"
                min="0" 
                max="100" 
                step="0.01"
                placeholder="—"
                class="w-24 text-center border-gray-300 border rounded-md shadow-sm focus:ring-blue-500 focus:border-blue-500 p-1.5 disabled:bg-gray-100 disabled:text-gray-500"
                :class="{'border-red-400 bg-red-50': grades[student.lrn] !== undefined && (grades[student.lrn] < 0 || grades[student.lrn] > 100)}"
              />
            </td>
          </tr>
        </tbody>
      </table>
    </div>

    <!-- Action Buttons -->
    <div class="flex flex-wrap items-center gap-3">
      <button 
        @click="saveGrades" 
        :disabled="saving || loading || students.length === 0"
        class="bg-blue-600 hover:bg-blue-700 text-white font-semibold py-2 px-6 rounded-md shadow transition-all disabled:opacity-50 flex items-center gap-2"
      >
        <span v-if="saving">
          <svg class="animate-spin h-4 w-4 text-white inline" xmlns="http://www.w3.org/2000/svg" fill="none" viewBox="0 0 24 24"><circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4"></circle><path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8v8H4z"></path></svg>
          Saving...
        </span>
        <span v-else>Save Grades</span>
      </button>

      <!-- Excel Upload -->
      <button
        @click="triggerFileInput"
        :disabled="saving || loading || students.length === 0"
        class="bg-emerald-600 hover:bg-emerald-700 text-white font-semibold py-2 px-5 rounded-md shadow transition-all disabled:opacity-50 flex items-center gap-2"
        title="Upload an Excel file (.xlsx) with LRN and Grade columns"
      >
        📂 Upload Excel
      </button>

      <!-- Download Template -->
      <button
        @click="downloadTemplate"
        class="text-slate-600 hover:text-slate-800 text-sm underline flex items-center gap-1"
        title="Download a blank Excel template with the correct column headers"
      >
        ⬇ Download Template
      </button>

      <input
        ref="fileInput"
        type="file"
        accept=".xlsx,.xls"
        class="hidden"
        @change="handleFileUpload"
      />
    </div>
  </div>

  <!-- ── Excel Preview Modal ──────────────────────────────────────────────── -->
  <Teleport to="body">
    <Transition name="fade">
      <div
        v-if="xlsxPanelOpen"
        class="fixed inset-0 z-50 flex items-center justify-center bg-black/50 p-4"
        @click.self="cancelImport"
      >
        <div class="bg-white rounded-xl shadow-2xl w-full max-w-2xl max-h-[85vh] flex flex-col">
          <!-- Modal Header -->
          <div class="px-6 py-4 border-b flex items-start justify-between gap-4">
            <div>
              <h2 class="text-lg font-bold text-gray-800">Import Preview</h2>
              <p class="text-xs text-gray-500 mt-0.5 truncate max-w-xs">{{ xlsxFileName }}</p>
            </div>
            <!-- Summary counts -->
            <div class="flex items-center gap-3 text-xs font-semibold shrink-0">
              <span class="bg-emerald-100 text-emerald-700 px-2 py-1 rounded-full">
                ✓ {{ xlsxPreview.filter(r => !r.error).length }} will import
              </span>
              <span v-if="xlsxPreview.filter(r => r.error).length" class="bg-red-100 text-red-700 px-2 py-1 rounded-full">
                ✗ {{ xlsxPreview.filter(r => r.error).length }} will be skipped
              </span>
            </div>
          </div>

          <!-- Preview Table -->
          <div class="overflow-y-auto flex-1">
            <table class="w-full text-left border-collapse text-sm">
              <thead class="sticky top-0 bg-gray-50">
                <tr class="text-xs uppercase font-semibold text-gray-600 border-b">
                  <th class="px-4 py-2">LRN</th>
                  <th class="px-4 py-2">Name</th>
                  <th class="px-4 py-2 text-center">Grade</th>
                  <th class="px-4 py-2">Status</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-gray-100">
                <tr
                  v-for="(row, i) in xlsxPreview"
                  :key="i"
                  :class="row.error ? 'bg-red-50' : 'hover:bg-gray-50'"
                >
                  <td class="px-4 py-2 font-mono text-xs text-gray-600">{{ row.lrn }}</td>
                  <td class="px-4 py-2 font-medium" :class="row.error ? 'text-red-700' : 'text-gray-800'">{{ row.name }}</td>
                  <td class="px-4 py-2 text-center" :class="row.error ? 'text-red-500' : 'text-gray-800'">{{ row.grade }}</td>
                  <td class="px-4 py-2">
                    <span v-if="!row.error" class="text-emerald-600 text-xs font-medium">✓ OK</span>
                    <span v-else class="text-red-600 text-xs font-medium">✗ {{ row.error }}</span>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>

          <!-- Modal Footer -->
          <div class="px-6 py-4 border-t flex items-center justify-between gap-3">
            <p class="text-xs text-gray-500">
              Rows marked ✗ will be skipped. Existing grades for valid rows will be overwritten.
            </p>
            <div class="flex gap-2 shrink-0">
              <button
                @click="cancelImport"
                class="px-4 py-2 rounded-md border border-gray-300 text-sm text-gray-600 hover:bg-gray-100 transition"
              >
                Cancel
              </button>
              <button
                @click="confirmImport"
                :disabled="xlsxPreview.filter(r => !r.error).length === 0"
                class="px-5 py-2 rounded-md bg-emerald-600 hover:bg-emerald-700 text-white text-sm font-semibold transition disabled:opacity-50"
              >
                Confirm Import ({{ xlsxPreview.filter(r => !r.error).length }} rows)
              </button>
            </div>
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
.fade-enter-active, .fade-leave-active {
  transition: opacity 0.3s ease;
}
.fade-enter-from, .fade-leave-to {
  opacity: 0;
}
</style>
