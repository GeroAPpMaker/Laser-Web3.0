<script setup>
/**
 * LearnMoreModal.vue
 * "About LASER-web" modal opened from the hero "Learn More" button.
 *
 * Behaviour
 * - Closed by X button, Esc key, or backdrop click.
 * - Focus moves to the close button on open and returns to the trigger on close.
 * - Focus is trapped inside the modal while open.
 * - Background scroll is locked while open.
 *
 * Accessibility
 * - role="dialog", aria-modal="true", aria-labelledby tied to the title.
 */
import { ref, watch, nextTick, onBeforeUnmount } from 'vue'
import { useRouter } from 'vue-router'

// ─── All editable content lives here ────────────────────────────────────────
const CONTENT = {
  intro:
    'LASER-web is the official digital portal of Las Piñas East National High School. ' +
    'It brings learning resources, grades, attendance and school offices into one place, ' +
    'so students, parents and teachers can find what they need without lining up or chasing paper.',

  tabs: [
    {
      id: 'students',
      label: 'Students',
      items: [
        'View your grades for each term',
        'See your attendance record for the school year',
        "Read your teacher's comments",
        'Access learning resources shared by your teachers and departments',
      ],
    },
    {
      id: 'parents',
      label: 'Parents',
      items: [
        "Stay updated on your child's grades and attendance",
        'Know which department or office to contact',
        'Get help through the Help page for simple concerns',
      ],
    },
    {
      id: 'teachers',
      label: 'Teachers',
      items: [
        'Manage your advisory section: roster, attendance, comments',
        'Record attendance daily and print SF2 in the official DepEd format',
        'Use the Teacher Dashboard and term grade summaries',
      ],
    },
    {
      id: 'offices',
      label: 'Offices',
      items: [
        'Each department and office has its own page with information and services',
        'Learners and parents can see who to approach and what to prepare',
      ],
    },
  ],

  whyCards: [
    {
      title: 'One portal',
      body: 'Everything under one sign-in — no juggling separate sites or apps.',
    },
    {
      title: 'Accurate records',
      body: 'One set of daily data feeds monthly and term reports automatically.',
    },
    {
      title: 'Less paperwork',
      body: 'Reports are computed and ready to print when you need them.',
    },
    {
      title: 'Official formats',
      body: 'Forms follow DepEd templates so submissions are always compliant.',
    },
  ],
}
// ────────────────────────────────────────────────────────────────────────────

const props = defineProps({
  visible: { type: Boolean, default: false },
  /**
   * The element to return focus to when the modal closes.
   * Pass a ref or a plain DOM element.
   */
  returnFocusTo: { default: null },
})

const emit = defineEmits(['close'])

const router = useRouter()

const activeTab = ref('students')
const closeBtn = ref(null)
const dialogEl = ref(null)

function close() {
  emit('close')
}

function goToGuide() {
  close()
  // The Get Started Guide is a modal on the same page — emit a separate event
  emit('open-guide')
}

function goToLogin() {
  close()
  router.push({ name: 'login' })
}

// ── Focus management ─────────────────────────────────────────────────────────
const FOCUSABLE =
  'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), ' +
  'textarea:not([disabled]), [tabindex]:not([tabindex="-1"])'

function getFocusable() {
  return dialogEl.value ? Array.from(dialogEl.value.querySelectorAll(FOCUSABLE)) : []
}

function trapFocus(e) {
  if (e.key !== 'Tab') return
  const nodes = getFocusable()
  if (!nodes.length) return
  const first = nodes[0]
  const last = nodes[nodes.length - 1]
  if (e.shiftKey) {
    if (document.activeElement === first) {
      e.preventDefault()
      last.focus()
    }
  } else {
    if (document.activeElement === last) {
      e.preventDefault()
      first.focus()
    }
  }
}

function onKeydown(e) {
  if (!props.visible) return
  if (e.key === 'Escape') {
    close()
    return
  }
  trapFocus(e)
}

window.addEventListener('keydown', onKeydown)
onBeforeUnmount(() => window.removeEventListener('keydown', onKeydown))

watch(
  () => props.visible,
  (val) => {
    if (val) {
      activeTab.value = 'students'
      nextTick(() => {
        closeBtn.value?.focus()
        document.body.style.overflow = 'hidden'
      })
    } else {
      document.body.style.overflow = ''
      // Return focus to the trigger element
      nextTick(() => {
        const target = props.returnFocusTo
        if (target && typeof target.focus === 'function') {
          target.focus()
        } else if (target && target.value && typeof target.value.focus === 'function') {
          target.value.focus()
        }
      })
    }
  },
)

const activeTabData = () => CONTENT.tabs.find((t) => t.id === activeTab.value)
</script>

<template>
  <Teleport to="body">
    <div
      v-if="visible"
      class="fixed inset-0 z-[70] flex items-start justify-center overflow-y-auto bg-black/50 p-4 sm:items-center"
      role="dialog"
      aria-modal="true"
      aria-labelledby="learn-more-modal-title"
      @click.self="close"
    >
      <div
        ref="dialogEl"
        class="my-4 w-full max-w-2xl rounded-2xl bg-white shadow-2xl dark:bg-slate-800 sm:my-8"
      >
        <!-- ── Header ── -->
        <div
          class="sticky top-0 z-10 rounded-t-2xl px-6 py-4"
          style="background: linear-gradient(135deg, #000080 0%, #0000a0 100%)"
        >
          <div class="mb-1 flex items-center justify-between gap-4">
            <span
              class="inline-flex items-center rounded-full border border-white/20 bg-white/10 px-3 py-1 text-xs font-semibold text-white/90"
            >
              Official Website
            </span>
            <button
              ref="closeBtn"
              type="button"
              class="shrink-0 rounded-full p-1 text-white/80 transition hover:text-white focus:outline-none focus-visible:ring-2 focus-visible:ring-white"
              aria-label="Close modal"
              @click="close"
            >
              <svg class="h-5 w-5" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
                <path d="M6.28 5.22a.75.75 0 0 0-1.06 1.06L8.94 10l-3.72 3.72a.75.75 0 1 0 1.06 1.06L10 11.06l3.72 3.72a.75.75 0 1 0 1.06-1.06L11.06 10l3.72-3.72a.75.75 0 0 0-1.06-1.06L10 8.94 6.28 5.22Z" />
              </svg>
            </button>
          </div>
          <h2 id="learn-more-modal-title" class="text-xl font-extrabold text-white">
            About LASER-web
          </h2>
        </div>

        <!-- ── Intro ── -->
        <div class="px-6 pb-2 pt-5">
          <p class="text-sm leading-relaxed text-slate-600 dark:text-slate-300">
            {{ CONTENT.intro }}
          </p>
        </div>

        <!-- ── Role tabs ── -->
        <div class="px-6 pt-4">
          <div
            class="flex gap-1 rounded-xl border border-slate-200 bg-slate-100 p-1 dark:border-slate-700 dark:bg-slate-900"
            role="tablist"
            aria-label="Roles"
          >
            <button
              v-for="tab in CONTENT.tabs"
              :key="tab.id"
              type="button"
              role="tab"
              :aria-selected="activeTab === tab.id"
              :aria-controls="'tab-panel-' + tab.id"
              class="flex-1 rounded-lg py-1.5 text-sm font-semibold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary"
              :class="
                activeTab === tab.id
                  ? 'bg-white text-school-primary shadow-sm dark:bg-slate-700 dark:text-blue-300'
                  : 'text-slate-500 hover:text-slate-700 dark:text-slate-400 dark:hover:text-slate-200'
              "
              @click="activeTab = tab.id"
            >
              {{ tab.label }}
            </button>
          </div>

          <div
            v-for="tab in CONTENT.tabs"
            :key="tab.id"
            :id="'tab-panel-' + tab.id"
            role="tabpanel"
            :aria-labelledby="tab.id"
            :hidden="activeTab !== tab.id"
            class="mt-3 pb-2"
          >
            <ul class="space-y-2">
              <li
                v-for="(item, i) in tab.items"
                :key="i"
                class="flex items-start gap-2 text-sm text-slate-700 dark:text-slate-300"
              >
                <span
                  class="mt-0.5 flex h-5 w-5 shrink-0 items-center justify-center rounded-full bg-school-primary/10 text-xs font-bold text-school-primary dark:bg-blue-900/40 dark:text-blue-300"
                  aria-hidden="true"
                >✓</span>
                {{ item }}
              </li>
            </ul>
          </div>
        </div>

        <!-- ── Why LASER-web ── -->
        <div class="px-6 pt-5">
          <h3 class="mb-3 text-sm font-bold uppercase tracking-widest text-slate-400 dark:text-slate-500">
            Why LASER-web
          </h3>
          <div class="grid grid-cols-2 gap-3">
            <div
              v-for="card in CONTENT.whyCards"
              :key="card.title"
              class="rounded-xl border border-black/5 bg-canvas p-3 dark:border-white/10 dark:bg-slate-900"
            >
              <p class="mb-0.5 text-sm font-bold text-school-primary dark:text-blue-300">
                {{ card.title }}
              </p>
              <p class="text-xs leading-relaxed text-slate-600 dark:text-slate-400">
                {{ card.body }}
              </p>
            </div>
          </div>
        </div>

        <!-- ── Footer ── -->
        <div class="flex flex-col-reverse gap-3 px-6 py-5 sm:flex-row sm:justify-end">
          <button
            type="button"
            class="rounded-full border border-slate-300 px-6 py-2.5 text-sm font-semibold text-slate-700 transition hover:-translate-y-0.5 dark:border-slate-600 dark:text-slate-200"
            @click="goToLogin"
          >
            Sign In
          </button>
          <button
            type="button"
            class="rounded-full bg-school-primary px-6 py-2.5 text-sm font-semibold text-white shadow transition hover:-translate-y-0.5 hover:bg-school-primary-light"
            @click="goToGuide"
          >
            Get Started Guide
          </button>
        </div>
      </div>
    </div>
  </Teleport>
</template>
