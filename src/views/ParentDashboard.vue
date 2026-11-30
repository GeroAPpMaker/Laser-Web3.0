<script setup>
import { onMounted, ref } from 'vue'
import { supabase } from '../supabase'
import { signOutUser } from '../utils/auth'
import { useRouter } from 'vue-router'

const router = useRouter()

const parentEmail = ref('')
const linkedStudents = ref([])
const isLoading = ref(true)
const loadError = ref('')

onMounted(async () => {
  try {
    const {
      data: { user },
    } = await supabase.auth.getUser()

    if (!user) {
      await router.replace({ name: 'login' })
      return
    }

    parentEmail.value = user.email

    const { data, error } = await supabase
      .from('parents')
      .select('lrn')
      .eq('parent_email', user.email.trim().toLowerCase())

    if (error) throw error

    if (data && data.length > 0) {
      const lrns = data.map((r) => r.lrn)

      const { data: students, error: studentsError } = await supabase
        .from('students')
        .select('lrn, first_name, last_name, section, grade_level')
        .in('lrn', lrns)

      if (studentsError) throw studentsError
      linkedStudents.value = students ?? []
    }
  } catch (err) {
    loadError.value = err.message ?? 'Failed to load your information.'
  } finally {
    isLoading.value = false
  }
})

async function handleSignOut() {
  await signOutUser()
  await router.replace({ name: 'login' })
}
</script>

<template>
  <div class="flex min-h-screen flex-col bg-slate-50 text-slate-900">
    <header class="border-b border-slate-200 bg-white">
      <div class="mx-auto flex max-w-3xl items-center justify-between px-4 py-4">
        <h1 class="text-xl font-semibold tracking-tight">Parent Dashboard</h1>
        <button
          type="button"
          class="rounded-lg px-3 py-1.5 text-sm font-medium text-slate-600 transition hover:bg-slate-100"
          @click="handleSignOut"
        >
          Sign out
        </button>
      </div>
    </header>

    <main class="mx-auto w-full max-w-3xl flex-1 px-4 py-8">
      <p class="text-sm text-slate-500">{{ parentEmail }}</p>

      <div
        v-if="loadError"
        class="mt-6 rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800"
        role="alert"
      >
        {{ loadError }}
      </div>

      <div v-else-if="isLoading" class="mt-10 text-center text-sm text-slate-400">
        Loading…
      </div>

      <template v-else>
        <section class="mt-8">
          <h2 class="text-base font-semibold">Linked Students</h2>

          <p v-if="linkedStudents.length === 0" class="mt-3 text-sm text-slate-500">
            No students are linked to your account. Contact the school admin to have your
            children added.
          </p>

          <ul v-else class="mt-3 grid gap-3">
            <li
              v-for="student in linkedStudents"
              :key="student.lrn"
              class="rounded-xl border border-slate-200 bg-white p-4 shadow-sm"
            >
              <p class="font-medium">
                {{ student.last_name }}, {{ student.first_name }}
              </p>
              <p class="mt-0.5 text-sm text-slate-500">
                LRN: {{ student.lrn }}
                <span v-if="student.grade_level"> · Grade {{ student.grade_level }}</span>
                <span v-if="student.section"> · {{ student.section }}</span>
              </p>
            </li>
          </ul>
        </section>
      </template>
    </main>
  </div>
</template>
