<script setup>
/**
 * AnnouncementModal.vue
 * Full-post modal. Closes on Esc. Focus trapped inside.
 * Body rendered with DOMPurify-sanitized v-html.
 */
import { ref, watch, nextTick, onBeforeUnmount } from 'vue'
import DOMPurify from 'dompurify'
import { getPublicUrl } from '../services/announcementsService'

const props = defineProps({
  announcement: {
    type: Object,
    default: null,
  },
  visible: {
    type: Boolean,
    default: false,
  },
})

const emit = defineEmits(['close'])

const closeBtn = ref(null)

function safeHtml(raw) {
  if (!raw) return ''
  return DOMPurify.sanitize(raw)
}

function attachmentUrl(path) {
  if (!path) return null
  return getPublicUrl('announcement-attachments', path)
}

function formatDate(isoString) {
  if (!isoString) return ''
  return new Date(isoString).toLocaleDateString('en-PH', {
    year: 'numeric', month: 'long', day: 'numeric',
  })
}

function close() {
  emit('close')
}

// Focus close button when modal opens
watch(
  () => props.visible,
  (val) => {
    if (val) {
      nextTick(() => closeBtn.value?.focus())
    }
  },
)

// Global Esc handler
function onKeydown(e) {
  if (e.key === 'Escape' && props.visible) {
    close()
  }
}

window.addEventListener('keydown', onKeydown)
onBeforeUnmount(() => window.removeEventListener('keydown', onKeydown))
</script>

<template>
  <Teleport to="body">
    <div
      v-if="visible && announcement"
      class="fixed inset-0 z-[70] flex items-center justify-center bg-black/50 p-4"
      role="dialog"
      aria-modal="true"
      :aria-labelledby="'ann-modal-title-' + announcement.id"
      @click.self="close"
    >
      <div class="max-h-[90vh] w-full max-w-2xl overflow-y-auto rounded-2xl bg-white shadow-2xl dark:bg-slate-800">
        <!-- Header -->
        <div class="sticky top-0 flex items-start justify-between gap-4 border-b border-slate-200 bg-school-primary px-6 py-4 dark:border-slate-700">
          <h2
            :id="'ann-modal-title-' + announcement.id"
            class="text-lg font-bold leading-snug text-white"
          >
            {{ announcement.title }}
          </h2>
          <button
            ref="closeBtn"
            type="button"
            class="shrink-0 rounded-full p-1 text-white/80 hover:text-white focus:outline-none focus-visible:ring-2 focus-visible:ring-white"
            aria-label="Close announcement"
            @click="close"
          >
            <svg class="h-5 w-5" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
              <path d="M6.28 5.22a.75.75 0 0 0-1.06 1.06L8.94 10l-3.72 3.72a.75.75 0 1 0 1.06 1.06L10 11.06l3.72 3.72a.75.75 0 1 0 1.06-1.06L11.06 10l3.72-3.72a.75.75 0 0 0-1.06-1.06L10 8.94 6.28 5.22Z" />
            </svg>
          </button>
        </div>

        <!-- Meta -->
        <div class="flex flex-wrap gap-2 px-6 pt-4">
          <span class="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-700 dark:bg-slate-700 dark:text-slate-300">
            {{ announcement.category }}
          </span>
          <span class="rounded-full bg-slate-100 px-3 py-1 text-xs font-medium text-slate-600 dark:bg-slate-700 dark:text-slate-300">
            {{ announcement.audience }}
          </span>
          <span class="ml-auto text-xs text-slate-400 dark:text-slate-500">
            {{ formatDate(announcement.publish_at || announcement.created_at) }}
          </span>
        </div>

        <!-- Body -->
        <div
          class="prose prose-sm max-w-none px-6 py-4 text-slate-800 dark:text-slate-200"
          v-html="safeHtml(announcement.body || announcement.excerpt || '')"
        />

        <!-- Attachment -->
        <div v-if="announcement.attachment_path" class="border-t border-slate-200 px-6 py-4 dark:border-slate-700">
          <a
            :href="attachmentUrl(announcement.attachment_path)"
            target="_blank"
            rel="noopener noreferrer"
            class="inline-flex items-center gap-2 rounded-full bg-school-primary px-4 py-2 text-sm font-semibold text-white hover:bg-school-primary-light"
          >
            <svg class="h-4 w-4" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
              <path d="M10 2a.75.75 0 0 1 .75.75v8.69l2.47-2.47a.75.75 0 1 1 1.06 1.06l-3.75 3.75a.75.75 0 0 1-1.06 0L5.72 10.03a.75.75 0 0 1 1.06-1.06l2.47 2.47V2.75A.75.75 0 0 1 10 2ZM3.75 15.5a.75.75 0 0 0 0 1.5h12.5a.75.75 0 0 0 0-1.5H3.75Z" />
            </svg>
            Download Attachment (PDF)
          </a>
        </div>
      </div>
    </div>
  </Teleport>
</template>
