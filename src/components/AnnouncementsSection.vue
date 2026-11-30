<script setup>
/**
 * AnnouncementsSection.vue
 * "Latest Announcements" section for the homepage.
 * Shows 6 cards, category chips, debounced search, and load-more.
 * Errors are isolated — a fetch failure does NOT affect the rest of the page.
 */
import { ref, onMounted } from 'vue'
import { getPublishedAnnouncements } from '../services/announcementsService'
import AnnouncementCard from './AnnouncementCard.vue'
import AnnouncementModal from './AnnouncementModal.vue'

const CATEGORIES = ['All', 'General', 'Academic', 'Events', 'Advisory', 'Memo']
const PAGE_SIZE = 6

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

onMounted(() => fetchAnnouncements(true))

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
    error.value = e?.message || 'Failed to load announcements.'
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

function loadMore() {
  page.value += 1
  fetchAnnouncements(false)
}

function openModal(ann) {
  selectedAnnouncement.value = ann
  showModal.value = true
}

function closeModal() {
  showModal.value = false
  selectedAnnouncement.value = null
}

const hasMore = () => announcements.value.length < totalCount.value
</script>

<template>
  <section class="bg-canvas py-12 dark:bg-slate-900" aria-labelledby="announcements-heading">
    <div class="mx-auto max-w-6xl px-4">
      <!-- Heading -->
      <div class="mb-6 flex flex-wrap items-center justify-between gap-4">
        <h2 id="announcements-heading" class="text-2xl font-extrabold tracking-tight text-slate-900 dark:text-slate-100">
          Latest Announcements
        </h2>
        <RouterLink
          to="/announcements"
          class="text-sm font-semibold text-school-primary hover:underline dark:text-blue-300"
        >
          View all →
        </RouterLink>
      </div>

      <!-- Search -->
      <div class="mb-4">
        <label for="ann-search" class="sr-only">Search announcements</label>
        <input
          id="ann-search"
          type="search"
          placeholder="Search announcements…"
          class="w-full max-w-sm rounded-full border border-slate-300 bg-white px-4 py-2 text-sm shadow-sm placeholder:text-slate-400 focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary dark:border-slate-600 dark:bg-slate-800 dark:text-slate-100 dark:placeholder:text-slate-500"
          :value="searchQuery"
          @input="onSearchInput"
        />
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
        class="rounded-xl border border-red-200 bg-red-50 p-6 text-center text-sm text-red-700 dark:border-red-800 dark:bg-red-900/20 dark:text-red-400"
        role="alert"
      >
        <p class="mb-3">{{ error }}</p>
        <button
          type="button"
          class="rounded-full bg-red-600 px-4 py-1.5 text-xs font-semibold text-white hover:bg-red-700"
          @click="fetchAnnouncements(true)"
        >
          Retry
        </button>
      </div>

      <!-- Skeleton loading -->
      <div v-else-if="loading && announcements.length === 0" class="grid gap-4 sm:grid-cols-2 lg:grid-cols-3" aria-busy="true" aria-label="Loading announcements">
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
        class="rounded-xl border border-slate-200 bg-white p-12 text-center dark:border-slate-700 dark:bg-slate-800"
      >
        <p class="text-slate-500 dark:text-slate-400">No announcements right now. Check back later!</p>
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

      <!-- Load more -->
      <div v-if="!loading && !error && hasMore()" class="mt-8 text-center">
        <button
          type="button"
          class="rounded-full border border-school-primary px-6 py-2 text-sm font-semibold text-school-primary hover:bg-school-primary hover:text-white dark:border-blue-400 dark:text-blue-300 dark:hover:bg-blue-900"
          @click="loadMore"
        >
          Load more
        </button>
      </div>

      <!-- Loading spinner for load-more -->
      <div v-if="loading && announcements.length > 0" class="mt-6 text-center text-sm text-slate-400">
        Loading…
      </div>
    </div>

    <!-- Modal -->
    <AnnouncementModal
      :announcement="selectedAnnouncement"
      :visible="showModal"
      @close="closeModal"
    />
  </section>
</template>
