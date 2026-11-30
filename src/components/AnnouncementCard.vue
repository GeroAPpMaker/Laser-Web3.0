<script setup>
/**
 * AnnouncementCard.vue
 * Reusable card for a single announcement.
 * Emits 'open' when clicked or activated via keyboard.
 */
defineProps({
  announcement: {
    type: Object,
    required: true,
  },
})

const emit = defineEmits(['open'])

const CATEGORY_COLORS = {
  General:  'bg-blue-100 text-blue-800 dark:bg-blue-900/40 dark:text-blue-300',
  Academic: 'bg-green-100 text-green-800 dark:bg-green-900/40 dark:text-green-300',
  Events:   'bg-purple-100 text-purple-800 dark:bg-purple-900/40 dark:text-purple-300',
  Advisory: 'bg-yellow-100 text-yellow-800 dark:bg-yellow-900/40 dark:text-yellow-300',
  Memo:     'bg-red-100 text-red-800 dark:bg-red-900/40 dark:text-red-300',
}

function categoryClass(category) {
  return CATEGORY_COLORS[category] ?? 'bg-slate-100 text-slate-700 dark:bg-slate-700 dark:text-slate-300'
}

function formatDate(isoString) {
  if (!isoString) return ''
  return new Date(isoString).toLocaleDateString('en-PH', {
    year: 'numeric', month: 'short', day: 'numeric',
  })
}

function isNew(isoString) {
  if (!isoString) return false
  return Date.now() - new Date(isoString).getTime() < 3 * 24 * 60 * 60 * 1000
}

function open() {
  emit('open')
}
</script>

<template>
  <article
    class="group flex cursor-pointer flex-col rounded-xl border border-slate-200 bg-white p-5 shadow-sm transition hover:shadow-md focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary dark:border-slate-700 dark:bg-slate-800"
    tabindex="0"
    role="button"
    :aria-label="'Open announcement: ' + announcement.title"
    @click="open"
    @keydown.enter.prevent="open"
    @keydown.space.prevent="open"
  >
    <!-- Top row: category tag + badges -->
    <div class="mb-3 flex flex-wrap items-center gap-2">
      <span
        class="inline-block rounded-full px-2.5 py-0.5 text-xs font-semibold"
        :class="categoryClass(announcement.category)"
      >
        {{ announcement.category }}
      </span>
      <span
        v-if="announcement.is_pinned"
        class="inline-flex items-center gap-1 rounded-full bg-school-primary/10 px-2 py-0.5 text-xs font-medium text-school-primary dark:text-blue-300"
        title="Pinned"
        aria-label="Pinned announcement"
      >
        <!-- pin icon -->
        <svg class="h-3 w-3" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
          <path d="M17 4v7l2 3H5l2-3V4h10Zm-5 15a2 2 0 0 0 2-2h-4a2 2 0 0 0 2 2Z"/>
        </svg>
        Pinned
      </span>
      <span
        v-if="isNew(announcement.publish_at)"
        class="inline-block rounded-full bg-school-accent/20 px-2 py-0.5 text-xs font-bold text-school-accent"
        aria-label="New announcement"
      >
        NEW
      </span>
    </div>

    <!-- Title -->
    <h3 class="mb-2 text-base font-bold leading-snug text-slate-900 group-hover:text-school-primary dark:text-slate-100 dark:group-hover:text-blue-300">
      {{ announcement.title }}
    </h3>

    <!-- Excerpt -->
    <p v-if="announcement.excerpt" class="mb-4 flex-1 text-sm leading-relaxed text-slate-600 line-clamp-3 dark:text-slate-400">
      {{ announcement.excerpt }}
    </p>

    <!-- Date -->
    <p class="mt-auto text-xs text-slate-400 dark:text-slate-500">
      {{ formatDate(announcement.publish_at || announcement.created_at) }}
    </p>
  </article>
</template>
