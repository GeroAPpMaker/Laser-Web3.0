<script setup>
/**
 * AnnouncementsView.vue
 * Public list page at /announcements.
 * Full paginated list with category filter, search, and pagination.
 */
import { ref, onMounted } from 'vue'
import { getPublishedAnnouncements } from '../services/announcementsService'
import AnnouncementCard from '../components/AnnouncementCard.vue'
import AnnouncementModal from '../components/AnnouncementModal.vue'

const CATEGORIES = ['All', 'General', 'Academic', 'Events', 'Advisory', 'Memo']
const PAGE_SIZE = 12

const announcements = ref([])
const loading = ref(true)
const error = ref(null)
const page = ref(0)
const totalCount = ref(0)
const selectedCategory = ref('All')
const searchQuery = ref('')
const selectedAnnouncement = ref(null)
const showModal = ref(false)

let debounceTimer = null

onMounted(() => {
  document.title = 'Announcements — LASER-web'
  fetchAnnouncements(true)
})

async function fetchAnnouncements(reset = false) {
  if (reset) {
    page.value = 0
    announcements.value = []
  }
  loading.value = true
  error.value = null
  try {
    const { data, error: err, count } = await getPublishedAnnouncements({
      page: page.value,
      pageSize: PAGE_SIZE,
      category: selectedCategory.value,
      search: searchQuery.value,
    })
    if (err) throw err
    announcements.value = reset ? (data ?? []) : [...announcements.value, ...(data ?? [])]
    totalCount.value = count ?? 0
  } catch (e) {
    error.value = e?.message || 'Could not load announcements.'
  } finally {
    loading.value = false
  }
}

function selectCategory(cat) {
  selectedCategory.value = cat
  fetchAnnouncements(true)
}

function onSearchInput(e) {
  searchQuery.value = e.target.value
  clearTimeout(debounceTimer)
  debounceTimer = setTimeout(() => fetchAnnouncements(true), 300)
}

function prevPage() {
  if (page.value > 0) {
    page.value -= 1
    fetchAnnouncements(false)
    window.scrollTo({ top: 0, behavior: 'smooth' })
  }
}

function nextPage() {
  if (hasMore()) {
    page.value += 1
    fetchAnnouncements(false)
    window.scrollTo({ top: 0, behavior: 'smooth' })
  }
}

function openModal(ann) {
  selectedAnnouncement.value = ann
  showModal.value = true
}

function closeModal() {
  showModal.value = false
  selectedAnnouncement.value = null
}

const hasMore = () => (page.value + 1) * PAGE_SIZE < totalCount.value
const totalPages = () => Math.ceil(totalCount.value / PAGE_SIZE)
</script>

<template>
  <div class="flex flex-1 flex-col bg-canvas dark:bg-slate-950">
    <!-- Page header -->
    <div class="bg-school-primary py-10 text-center text-white">
      <h1 class="text-3xl font-extrabold tracking-tight">Announcements</h1>
      <p class="mt-1 text-sm text-white/70">Official notices, advisories, and updates from LPENHS</p>
    </div>

    <main class="mx-auto w-full max-w-6xl flex-1 px-4 py-10">
      <!-- Controls row -->
      <div class="mb-6 flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <!-- Search -->
        <div>
          <label for="ann-page-search" class="sr-only">Search announcements</label>
          <input
            id="ann-page-search"
            type="search"
            placeholder="Search announcements…"
            class="w-full rounded-full border border-slate-300 bg-white px-4 py-2 text-sm shadow-sm placeholder:text-slate-400 focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary sm:w-72 dark:border-slate-600 dark:bg-slate-800 dark:text-slate-100 dark:placeholder:text-slate-500"
            :value="searchQuery"
            @input="onSearchInput"
          />
        </div>
        <!-- Result count -->
        <p v-if="!loading && !error" class="text-sm text-slate-500 dark:text-slate-400">
          {{ totalCount }} result{{ totalCount !== 1 ? 's' : '' }}
        </p>
      </div>

      <!-- Category chips -->
      <div class="mb-6 flex flex-wrap gap-2" role="group" aria-label="Filter by category">
        <button
          v-for="cat in CATEGORIES"
          :key="cat"
          type="button"
          class="rounded-full border px-3 py-1 text-xs font-semibold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary"
          :class="selectedCategory === cat
            ? 'border-school-primary bg-school-primary text-white'
            : 'border-slate-300 bg-white text-slate-700 hover:border-school-primary dark:border-slate-600 dark:bg-slate-800 dark:text-slate-300'"
          :aria-pressed="selectedCategory === cat"
          @click="selectCategory(cat)"
        >
          {{ cat }}
        </button>
      </div>

      <!-- Error state -->
      <div
        v-if="error"
        class="rounded-xl border border-red-200 bg-red-50 p-8 text-center text-sm text-red-700 dark:border-red-800 dark:bg-red-900/20 dark:text-red-400"
        role="alert"
      >
        <p class="mb-3">{{ error }}</p>
        <button
          type="button"
          class="rounded-full bg-red-600 px-4 py-2 text-xs font-semibold text-white hover:bg-red-700"
          @click="fetchAnnouncements(true)"
        >
          Retry
        </button>
      </div>

      <!-- Skeleton -->
      <div v-else-if="loading && announcements.length === 0" class="grid gap-4 sm:grid-cols-2 lg:grid-cols-3" aria-busy="true" aria-label="Loading">
        <div
          v-for="n in PAGE_SIZE"
          :key="n"
          class="animate-pulse rounded-xl border border-slate-200 bg-white p-5 dark:border-slate-700 dark:bg-slate-800"
          aria-hidden="true"
        >
          <div class="mb-3 h-4 w-20 rounded-full bg-slate-200 dark:bg-slate-700" />
          <div class="mb-2 h-5 w-3/4 rounded bg-slate-200 dark:bg-slate-700" />
          <div class="mb-1 h-3 w-full rounded bg-slate-200 dark:bg-slate-700" />
          <div class="h-3 w-5/6 rounded bg-slate-200 dark:bg-slate-700" />
        </div>
      </div>

      <!-- Empty state -->
      <div
        v-else-if="!loading && announcements.length === 0"
        class="rounded-xl border border-slate-200 bg-white p-16 text-center dark:border-slate-700 dark:bg-slate-800"
      >
        <p class="text-slate-500 dark:text-slate-400">No announcements match your search. Try a different filter.</p>
      </div>

      <!-- Cards grid -->
      <div v-else class="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        <AnnouncementCard
          v-for="ann in announcements"
          :key="ann.id"
          :announcement="ann"
          @open="openModal(ann)"
        />
      </div>

      <!-- Pagination -->
      <div v-if="!loading && !error && totalCount > PAGE_SIZE" class="mt-8 flex items-center justify-between gap-4">
        <button
          type="button"
          class="rounded-full border border-slate-300 px-5 py-2 text-sm font-semibold text-slate-700 hover:border-school-primary hover:text-school-primary disabled:opacity-40 dark:border-slate-600 dark:text-slate-300"
          :disabled="page === 0"
          @click="prevPage"
        >
          ← Previous
        </button>
        <span class="text-sm text-slate-500 dark:text-slate-400">
          Page {{ page + 1 }} of {{ totalPages() }}
        </span>
        <button
          type="button"
          class="rounded-full border border-slate-300 px-5 py-2 text-sm font-semibold text-slate-700 hover:border-school-primary hover:text-school-primary disabled:opacity-40 dark:border-slate-600 dark:text-slate-300"
          :disabled="!hasMore()"
          @click="nextPage"
        >
          Next →
        </button>
      </div>
    </main>

    <!-- Modal -->
    <AnnouncementModal
      :announcement="selectedAnnouncement"
      :visible="showModal"
      @close="closeModal"
    />
  </div>
</template>
