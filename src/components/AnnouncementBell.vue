<script setup>
/**
 * AnnouncementBell.vue
 * Navbar notification bell showing count of new announcements (last 7 days).
 * Optionally subscribes to Realtime for live count updates.
 */
import { ref, onMounted, onUnmounted } from 'vue'
import { getNewAnnouncementsCount, subscribeToNewAnnouncements } from '../services/announcementsService'

const count = ref(0)
let unsubscribe = null

onMounted(async () => {
  const { count: c } = await getNewAnnouncementsCount(7)
  count.value = c ?? 0

  // Realtime: increment count when a new announcement is published
  unsubscribe = subscribeToNewAnnouncements(() => {
    count.value += 1
  })
})

onUnmounted(() => {
  unsubscribe?.()
})

const displayCount = () => (count.value > 99 ? '99+' : count.value)
</script>

<template>
  <RouterLink
    to="/announcements"
    class="relative flex h-9 w-9 items-center justify-center rounded-full border border-white/20 bg-white/10 text-white hover:bg-white hover:text-school-primary focus:outline-none focus-visible:ring-2 focus-visible:ring-white"
    :aria-label="count > 0 ? `Announcements, ${displayCount()} new` : 'Announcements'"
    title="Announcements"
  >
    <!-- Bell icon -->
    <svg class="h-4 w-4" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
      <path d="M4.214 3.227a.75.75 0 0 0-1.156-.956 8.97 8.97 0 0 0-1.856 5.14.75.75 0 1 0 1.498.088 7.47 7.47 0 0 1 1.514-4.272Zm13.484-.956a.75.75 0 0 0-1.156.956 7.47 7.47 0 0 1 1.514 4.272.75.75 0 0 0 1.498-.088 8.97 8.97 0 0 0-1.856-5.14ZM10 2a6 6 0 0 0-6 6c0 1.887-.454 3.665-1.257 5.234a.75.75 0 0 0 .515 1.076 32.94 32.94 0 0 0 3.256.508 3.5 3.5 0 0 0 6.972 0 32.84 32.84 0 0 0 3.256-.508.75.75 0 0 0 .515-1.076A11.448 11.448 0 0 1 16 8a6 6 0 0 0-6-6Zm0 15.5a2 2 0 0 1-1.95-1.557 33.54 33.54 0 0 0 3.9 0A2 2 0 0 1 10 17.5Z" />
    </svg>

    <!-- Count badge -->
    <span
      v-if="count > 0"
      class="absolute -right-1 -top-1 flex h-4 min-w-4 items-center justify-center rounded-full bg-school-accent px-1 text-[10px] font-bold text-white"
      aria-hidden="true"
    >
      {{ displayCount() }}
    </span>
  </RouterLink>
</template>
