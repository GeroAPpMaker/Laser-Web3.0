<script setup>
/**
 * AnnouncementDetail.vue
 * Full detail page at /announcements/:id.
 * Fetches the post by ID; RLS controls visibility.
 */
import { ref, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import DOMPurify from 'dompurify'
import { getAnnouncementById, getPublicUrl } from '../services/announcementsService'

const route = useRoute()
const router = useRouter()

const announcement = ref(null)
const loading = ref(true)
const notFound = ref(false)
const error = ref(null)

onMounted(async () => {
  try {
    const { data, error: err } = await getAnnouncementById(route.params.id)
    if (err) throw err
    if (!data) {
      notFound.value = true
    } else {
      announcement.value = data
      document.title = `${data.title} — LASER-web`
    }
  } catch (e) {
    error.value = e?.message || 'Could not load this announcement.'
  } finally {
    loading.value = false
  }
})

function safeHtml(raw) {
  if (!raw) return ''
  return DOMPurify.sanitize(raw)
}

function formatDate(isoString) {
  if (!isoString) return ''
  return new Date(isoString).toLocaleDateString('en-PH', {
    year: 'numeric', month: 'long', day: 'numeric',
  })
}

function attachmentUrl(path) {
  if (!path) return null
  return getPublicUrl('announcement-attachments', path)
}
</script>

<template>
  <div class="flex flex-1 flex-col bg-canvas dark:bg-slate-950">
    <main class="mx-auto w-full max-w-3xl flex-1 px-4 py-10">
      <!-- Back link -->
      <button
        type="button"
        class="mb-6 flex items-center gap-1 text-sm font-medium text-school-primary hover:underline dark:text-blue-300"
        @click="router.back()"
      >
        ← Back to Announcements
      </button>

      <!-- Loading skeleton -->
      <div v-if="loading" class="animate-pulse" aria-busy="true" aria-label="Loading announcement">
        <div class="mb-4 h-8 w-3/4 rounded bg-slate-200 dark:bg-slate-700" />
        <div class="mb-6 flex gap-2">
          <div class="h-5 w-20 rounded-full bg-slate-200 dark:bg-slate-700" />
          <div class="h-5 w-16 rounded-full bg-slate-200 dark:bg-slate-700" />
        </div>
        <div class="space-y-2">
          <div class="h-3 w-full rounded bg-slate-200 dark:bg-slate-700" />
          <div class="h-3 w-full rounded bg-slate-200 dark:bg-slate-700" />
          <div class="h-3 w-5/6 rounded bg-slate-200 dark:bg-slate-700" />
        </div>
      </div>

      <!-- Not found -->
      <div
        v-else-if="notFound"
        class="rounded-xl border border-slate-200 bg-white p-12 text-center dark:border-slate-700 dark:bg-slate-800"
      >
        <p class="mb-2 text-lg font-semibold text-slate-700 dark:text-slate-200">Announcement not found</p>
        <p class="text-sm text-slate-500 dark:text-slate-400">It may have expired or been removed.</p>
      </div>

      <!-- Error -->
      <div
        v-else-if="error"
        class="rounded-xl border border-red-200 bg-red-50 p-8 text-center text-sm text-red-700 dark:border-red-800 dark:bg-red-900/20 dark:text-red-400"
        role="alert"
      >
        {{ error }}
      </div>

      <!-- Full post -->
      <article v-else-if="announcement">
        <!-- Meta badges -->
        <div class="mb-4 flex flex-wrap items-center gap-2">
          <span class="rounded-full bg-school-primary/10 px-3 py-1 text-xs font-semibold text-school-primary dark:text-blue-300">
            {{ announcement.category }}
          </span>
          <span class="rounded-full bg-slate-100 px-3 py-1 text-xs font-medium text-slate-600 dark:bg-slate-700 dark:text-slate-300">
            {{ announcement.audience }}
          </span>
          <span
            v-if="announcement.is_pinned"
            class="rounded-full bg-school-primary/10 px-2.5 py-1 text-xs font-medium text-school-primary dark:text-blue-300"
          >
            📌 Pinned
          </span>
        </div>

        <!-- Title -->
        <h1 class="mb-2 text-2xl font-extrabold leading-tight tracking-tight text-slate-900 md:text-3xl dark:text-slate-100">
          {{ announcement.title }}
        </h1>

        <!-- Date -->
        <p class="mb-6 text-sm text-slate-400 dark:text-slate-500">
          Posted {{ formatDate(announcement.publish_at || announcement.created_at) }}
        </p>

        <!-- Divider -->
        <hr class="mb-6 border-slate-200 dark:border-slate-700" />

        <!-- Body -->
        <div
          class="prose prose-slate max-w-none dark:prose-invert"
          v-html="safeHtml(announcement.body || announcement.excerpt || '')"
        />

        <!-- Attachment -->
        <div v-if="announcement.attachment_path" class="mt-8 border-t border-slate-200 pt-6 dark:border-slate-700">
          <a
            :href="attachmentUrl(announcement.attachment_path)"
            target="_blank"
            rel="noopener noreferrer"
            class="inline-flex items-center gap-2 rounded-full bg-school-primary px-5 py-2.5 text-sm font-semibold text-white hover:bg-school-primary-light"
          >
            <svg class="h-4 w-4" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
              <path d="M10 2a.75.75 0 0 1 .75.75v8.69l2.47-2.47a.75.75 0 1 1 1.06 1.06l-3.75 3.75a.75.75 0 0 1-1.06 0L5.72 10.03a.75.75 0 0 1 1.06-1.06l2.47 2.47V2.75A.75.75 0 0 1 10 2ZM3.75 15.5a.75.75 0 0 0 0 1.5h12.5a.75.75 0 0 0 0-1.5H3.75Z" />
            </svg>
            Download Attachment (PDF)
          </a>
        </div>
      </article>
    </main>
  </div>
</template>
