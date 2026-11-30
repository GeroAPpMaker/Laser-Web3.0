<script setup>
/**
 * AnnouncementUrgentBanner.vue
 * Renders a dismissible banner for pinned + urgent published announcements.
 * Dismissed banners are remembered per post ID in localStorage.
 * Renders nothing when no urgent banners are active.
 */
import { ref, onMounted } from 'vue'
import { getUrgentBannerAnnouncements } from '../services/announcementsService'

const LS_KEY = 'laser.dismissedUrgentBanners'
const banners = ref([])

onMounted(async () => {
  const { data } = await getUrgentBannerAnnouncements()
  if (!data) return
  const dismissed = getDismissed()
  banners.value = data.filter((b) => !dismissed.includes(b.id))
})

function getDismissed() {
  try {
    return JSON.parse(localStorage.getItem(LS_KEY) || '[]')
  } catch {
    return []
  }
}

function dismiss(id) {
  banners.value = banners.value.filter((b) => b.id !== id)
  const dismissed = getDismissed()
  if (!dismissed.includes(id)) {
    localStorage.setItem(LS_KEY, JSON.stringify([...dismissed, id]))
  }
}
</script>

<template>
  <div v-if="banners.length" class="z-40">
    <div
      v-for="banner in banners"
      :key="banner.id"
      class="flex items-center justify-between gap-4 bg-school-accent px-4 py-2.5 text-sm font-medium text-white"
      role="alert"
    >
      <div class="flex items-center gap-2">
        <!-- Urgent icon -->
        <svg class="h-4 w-4 shrink-0" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
          <path fill-rule="evenodd" d="M8.485 2.495c.673-1.167 2.357-1.167 3.03 0l6.28 10.875c.673 1.167-.17 2.625-1.516 2.625H3.72c-1.347 0-2.189-1.458-1.515-2.625L8.485 2.495ZM10 5a.75.75 0 0 1 .75.75v3.5a.75.75 0 0 1-1.5 0v-3.5A.75.75 0 0 1 10 5Zm0 9a1 1 0 1 1 0-2 1 1 0 0 1 0 2Z" clip-rule="evenodd" />
        </svg>
        <strong class="shrink-0">Urgent:</strong>
        <span class="line-clamp-1">{{ banner.title }}</span>
      </div>
      <button
        type="button"
        class="shrink-0 rounded p-1 hover:bg-black/10 focus:outline-none focus-visible:ring-2 focus-visible:ring-white"
        :aria-label="'Dismiss: ' + banner.title"
        @click="dismiss(banner.id)"
      >
        <svg class="h-4 w-4" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
          <path d="M6.28 5.22a.75.75 0 0 0-1.06 1.06L8.94 10l-3.72 3.72a.75.75 0 1 0 1.06 1.06L10 11.06l3.72 3.72a.75.75 0 1 0 1.06-1.06L11.06 10l3.72-3.72a.75.75 0 0 0-1.06-1.06L10 8.94 6.28 5.22Z" />
        </svg>
      </button>
    </div>
  </div>
</template>
