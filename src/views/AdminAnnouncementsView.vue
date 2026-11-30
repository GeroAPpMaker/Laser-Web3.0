<script setup>
/**
 * AdminAnnouncementsView.vue
 * Management table + create/edit form at /admin/announcements.
 * Accessible to role=admin and role=department_head (router guard + RLS enforces actual limits).
 * - Admins: full control (approve, pin, urgent, publish).
 * - Department heads: can create drafts/submit for approval; cannot pin, urgent, or approve.
 */
import { ref, onMounted, computed } from 'vue'
import DOMPurify from 'dompurify'
import { fetchCurrentProfile } from '../utils/auth'
import {
  getAllAnnouncements,
  createAnnouncement,
  updateAnnouncement,
  softDeleteAnnouncement,
  approveAnnouncement,
  uploadAnnouncementImage,
  uploadAnnouncementAttachment,
  getPublicUrl,
} from '../services/announcementsService'

// ─── State ────────────────────────────────────────────────────────────────────

const currentProfile = ref(null)
const isAdmin = computed(() => currentProfile.value?.role === 'admin')

// Management table
const tableItems = ref([])
const tableLoading = ref(true)
const tableError = ref(null)
const tableStatusFilter = ref('')
const tableCategoryFilter = ref('')
const tablePage = ref(0)
const tableTotal = ref(0)
const TABLE_PAGE_SIZE = 20

// Form mode: null = list only, 'create' = new, 'edit' = editing existing
const formMode = ref(null)
const editingId = ref(null)
const formSaving = ref(false)
const formError = ref(null)
const formSuccess = ref(null)

const CATEGORIES = ['General', 'Academic', 'Events', 'Advisory', 'Memo']
const AUDIENCES   = ['Public', 'Students', 'Teachers', 'Parents']

const emptyForm = () => ({
  title: '',
  excerpt: '',
  body: '',
  category: 'General',
  audience: 'Public',
  image_path: '',
  attachment_path: '',
  is_pinned: false,
  is_urgent: false,
  status: 'draft',
  publish_at: '',
  expires_at: '',
})

const form = ref(emptyForm())

// File upload state
const imageFile = ref(null)
const attachFile = ref(null)
const imageUploading = ref(false)
const attachUploading = ref(false)
const imageUploadError = ref(null)
const attachUploadError = ref(null)

// ─── Lifecycle ────────────────────────────────────────────────────────────────

onMounted(async () => {
  document.title = 'Manage Announcements — LASER-web'
  currentProfile.value = await fetchCurrentProfile()
  await fetchTable()
})

// ─── Table ────────────────────────────────────────────────────────────────────

async function fetchTable() {
  tableLoading.value = true
  tableError.value = null
  try {
    const { data, error, count } = await getAllAnnouncements({
      page: tablePage.value,
      pageSize: TABLE_PAGE_SIZE,
      status: tableStatusFilter.value || undefined,
      category: tableCategoryFilter.value || undefined,
    })
    if (error) throw error
    tableItems.value = data ?? []
    tableTotal.value = count ?? 0
  } catch (e) {
    tableError.value = e?.message || 'Failed to load announcements.'
  } finally {
    tableLoading.value = false
  }
}

function applyFilter() {
  tablePage.value = 0
  fetchTable()
}

async function handleApprove(item) {
  if (!confirm(`Approve and publish "${item.title}"?`)) return
  const { error } = await approveAnnouncement(item.id, currentProfile.value?.id)
  if (error) { alert('Error: ' + error.message); return }
  await fetchTable()
}

async function handleDelete(item) {
  if (!confirm(`Delete "${item.title}"? This action soft-deletes (can be restored from DB).`)) return
  const { error } = await softDeleteAnnouncement(item.id)
  if (error) { alert('Error: ' + error.message); return }
  await fetchTable()
}

function handleEdit(item) {
  formMode.value = 'edit'
  editingId.value = item.id
  formSuccess.value = null
  formError.value = null
  form.value = {
    title:          item.title ?? '',
    excerpt:        item.excerpt ?? '',
    body:           item.body ?? '',
    category:       item.category ?? 'General',
    audience:       item.audience ?? 'Public',
    image_path:     item.image_path ?? '',
    attachment_path: item.attachment_path ?? '',
    is_pinned:      item.is_pinned ?? false,
    is_urgent:      item.is_urgent ?? false,
    status:         item.status ?? 'draft',
    publish_at:     item.publish_at ? item.publish_at.substring(0, 16) : '',
    expires_at:     item.expires_at ? item.expires_at.substring(0, 16) : '',
  }
  window.scrollTo({ top: 0, behavior: 'smooth' })
}

function handleCreate() {
  formMode.value = 'create'
  editingId.value = null
  formSuccess.value = null
  formError.value = null
  form.value = emptyForm()
  window.scrollTo({ top: 0, behavior: 'smooth' })
}

function cancelForm() {
  formMode.value = null
  editingId.value = null
  formSuccess.value = null
  formError.value = null
}

// ─── File uploads ─────────────────────────────────────────────────────────────

const ALLOWED_IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/webp']
const MAX_IMAGE_SIZE = 2 * 1024 * 1024
const MAX_ATTACH_SIZE = 5 * 1024 * 1024

async function onImageChange(e) {
  const file = e.target.files?.[0]
  if (!file) return
  imageUploadError.value = null
  if (!ALLOWED_IMAGE_TYPES.includes(file.type)) {
    imageUploadError.value = 'Only JPG, PNG, or WebP images are allowed.'
    e.target.value = ''
    return
  }
  if (file.size > MAX_IMAGE_SIZE) {
    imageUploadError.value = 'Image must be under 2 MB.'
    e.target.value = ''
    return
  }
  imageFile.value = file
  imageUploading.value = true
  const { path, error } = await uploadAnnouncementImage(file)
  imageUploading.value = false
  if (error) { imageUploadError.value = error.message; return }
  form.value.image_path = path
}

async function onAttachChange(e) {
  const file = e.target.files?.[0]
  if (!file) return
  attachUploadError.value = null
  if (file.type !== 'application/pdf') {
    attachUploadError.value = 'Only PDF attachments are allowed.'
    e.target.value = ''
    return
  }
  if (file.size > MAX_ATTACH_SIZE) {
    attachUploadError.value = 'Attachment must be under 5 MB.'
    e.target.value = ''
    return
  }
  attachFile.value = file
  attachUploading.value = true
  const { path, error } = await uploadAnnouncementAttachment(file)
  attachUploading.value = false
  if (error) { attachUploadError.value = error.message; return }
  form.value.attachment_path = path
}

// ─── Form submit ──────────────────────────────────────────────────────────────

async function saveForm(submitStatus) {
  formError.value = null
  formSuccess.value = null
  formSaving.value = true

  try {
    const payload = {
      title:           form.value.title.trim(),
      excerpt:         form.value.excerpt.trim() || null,
      body:            form.value.body.trim() || null,
      category:        form.value.category,
      audience:        form.value.audience,
      image_path:      form.value.image_path || null,
      attachment_path: form.value.attachment_path || null,
      is_pinned:       isAdmin.value ? form.value.is_pinned : false,
      is_urgent:       isAdmin.value ? form.value.is_urgent : false,
      status:          submitStatus,
      publish_at:      form.value.publish_at ? new Date(form.value.publish_at).toISOString() : null,
      expires_at:      form.value.expires_at ? new Date(form.value.expires_at).toISOString() : null,
    }

    if (formMode.value === 'create') {
      payload.created_by = currentProfile.value?.id
      const { error } = await createAnnouncement(payload)
      if (error) throw error
      formSuccess.value = 'Announcement created successfully.'
    } else {
      const { error } = await updateAnnouncement(editingId.value, payload)
      if (error) throw error
      formSuccess.value = 'Announcement updated successfully.'
    }

    await fetchTable()
    cancelForm()
  } catch (e) {
    formError.value = e?.message || 'Save failed.'
  } finally {
    formSaving.value = false
  }
}

// ─── Helpers ──────────────────────────────────────────────────────────────────

function statusBadgeClass(status) {
  return {
    draft:     'bg-slate-100 text-slate-600 dark:bg-slate-700 dark:text-slate-300',
    pending:   'bg-yellow-100 text-yellow-800 dark:bg-yellow-900/40 dark:text-yellow-300',
    published: 'bg-green-100 text-green-800 dark:bg-green-900/40 dark:text-green-300',
  }[status] ?? ''
}

function formatDate(iso) {
  if (!iso) return '—'
  return new Date(iso).toLocaleDateString('en-PH', { year: 'numeric', month: 'short', day: 'numeric' })
}

function safePreview(html) {
  if (!html) return ''
  return DOMPurify.sanitize(html).substring(0, 200)
}

function imagePreviewUrl(path) {
  if (!path) return null
  return getPublicUrl('announcement-images', path)
}
</script>

<template>
  <div class="flex flex-1 flex-col bg-canvas dark:bg-slate-950">
    <!-- Page header -->
    <div class="bg-school-primary py-8 text-center text-white">
      <h1 class="text-2xl font-extrabold">Manage Announcements</h1>
      <p class="mt-1 text-sm text-white/70">
        {{ isAdmin ? 'Admin — full control' : 'Department Head — submit for approval' }}
      </p>
    </div>

    <main class="mx-auto w-full max-w-6xl flex-1 px-4 py-8 space-y-8">

      <!-- ─── Create / Edit Form ──────────────────────────────────────── -->
      <section
        v-if="formMode"
        class="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm dark:border-slate-700 dark:bg-slate-800"
        aria-label="Announcement form"
      >
        <div class="mb-5 flex items-center justify-between">
          <h2 class="text-lg font-bold text-slate-900 dark:text-slate-100">
            {{ formMode === 'create' ? 'New Announcement' : 'Edit Announcement' }}
          </h2>
          <button
            type="button"
            class="text-sm text-slate-500 hover:text-slate-700 dark:text-slate-400"
            @click="cancelForm"
          >
            ✕ Cancel
          </button>
        </div>

        <!-- Form error / success -->
        <div v-if="formError" class="mb-4 rounded-lg bg-red-50 p-3 text-sm text-red-700 dark:bg-red-900/20 dark:text-red-400" role="alert">
          {{ formError }}
        </div>
        <div v-if="formSuccess" class="mb-4 rounded-lg bg-green-50 p-3 text-sm text-green-700 dark:bg-green-900/20 dark:text-green-400">
          {{ formSuccess }}
        </div>

        <div class="grid gap-5 md:grid-cols-2">
          <!-- Title -->
          <div class="md:col-span-2">
            <label class="mb-1 block text-sm font-semibold text-slate-700 dark:text-slate-300" for="form-title">
              Title <span class="text-red-500">*</span>
            </label>
            <input
              id="form-title"
              v-model="form.title"
              type="text"
              maxlength="150"
              required
              placeholder="Announcement title (max 150 characters)"
              class="w-full rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary dark:border-slate-600 dark:bg-slate-700 dark:text-slate-100"
            />
            <p class="mt-1 text-xs text-slate-400">{{ form.title.length }}/150</p>
          </div>

          <!-- Excerpt -->
          <div class="md:col-span-2">
            <label class="mb-1 block text-sm font-semibold text-slate-700 dark:text-slate-300" for="form-excerpt">Excerpt</label>
            <textarea
              id="form-excerpt"
              v-model="form.excerpt"
              maxlength="300"
              rows="2"
              placeholder="Short summary (max 300 characters)"
              class="w-full rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary dark:border-slate-600 dark:bg-slate-700 dark:text-slate-100"
            />
            <p class="mt-1 text-xs text-slate-400">{{ form.excerpt.length }}/300</p>
          </div>

          <!-- Body -->
          <div class="md:col-span-2">
            <label class="mb-1 block text-sm font-semibold text-slate-700 dark:text-slate-300" for="form-body">
              Body (HTML or plain text — will be sanitized on render)
            </label>
            <textarea
              id="form-body"
              v-model="form.body"
              rows="8"
              placeholder="Full announcement body…"
              class="w-full rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-mono focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary dark:border-slate-600 dark:bg-slate-700 dark:text-slate-100"
            />
            <!-- Sanitized preview -->
            <details class="mt-2 text-xs text-slate-500">
              <summary class="cursor-pointer select-none">Preview (sanitized)</summary>
              <div
                class="prose prose-sm mt-2 max-w-none rounded bg-slate-50 p-3 dark:bg-slate-900 dark:text-slate-200"
                v-html="safePreview(form.body)"
              />
            </details>
          </div>

          <!-- Category -->
          <div>
            <label class="mb-1 block text-sm font-semibold text-slate-700 dark:text-slate-300" for="form-category">Category <span class="text-red-500">*</span></label>
            <select
              id="form-category"
              v-model="form.category"
              class="w-full rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary dark:border-slate-600 dark:bg-slate-700 dark:text-slate-100"
            >
              <option v-for="cat in CATEGORIES" :key="cat" :value="cat">{{ cat }}</option>
            </select>
          </div>

          <!-- Audience -->
          <div>
            <label class="mb-1 block text-sm font-semibold text-slate-700 dark:text-slate-300" for="form-audience">Audience <span class="text-red-500">*</span></label>
            <select
              id="form-audience"
              v-model="form.audience"
              class="w-full rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary dark:border-slate-600 dark:bg-slate-700 dark:text-slate-100"
            >
              <option v-for="aud in AUDIENCES" :key="aud" :value="aud">{{ aud }}</option>
            </select>
          </div>

          <!-- Image upload -->
          <div>
            <label class="mb-1 block text-sm font-semibold text-slate-700 dark:text-slate-300" for="form-image">
              Image <span class="text-xs font-normal text-slate-400">(JPG/PNG/WebP, max 2 MB)</span>
            </label>
            <input
              id="form-image"
              type="file"
              accept="image/jpeg,image/png,image/webp"
              class="w-full text-sm text-slate-600 file:mr-3 file:rounded-full file:border-0 file:bg-school-primary/10 file:px-3 file:py-1 file:text-xs file:font-semibold file:text-school-primary"
              @change="onImageChange"
            />
            <p v-if="imageUploading" class="mt-1 text-xs text-slate-400">Uploading…</p>
            <p v-if="imageUploadError" class="mt-1 text-xs text-red-500">{{ imageUploadError }}</p>
            <img
              v-if="form.image_path && !imageUploading"
              :src="imagePreviewUrl(form.image_path)"
              alt="Image preview"
              class="mt-2 h-24 w-auto rounded border border-slate-200 dark:border-slate-600"
            />
          </div>

          <!-- Attachment upload -->
          <div>
            <label class="mb-1 block text-sm font-semibold text-slate-700 dark:text-slate-300" for="form-attach">
              Attachment <span class="text-xs font-normal text-slate-400">(PDF only, max 5 MB)</span>
            </label>
            <input
              id="form-attach"
              type="file"
              accept="application/pdf"
              class="w-full text-sm text-slate-600 file:mr-3 file:rounded-full file:border-0 file:bg-school-primary/10 file:px-3 file:py-1 file:text-xs file:font-semibold file:text-school-primary"
              @change="onAttachChange"
            />
            <p v-if="attachUploading" class="mt-1 text-xs text-slate-400">Uploading…</p>
            <p v-if="attachUploadError" class="mt-1 text-xs text-red-500">{{ attachUploadError }}</p>
            <p v-if="form.attachment_path && !attachUploading" class="mt-1 text-xs text-green-600 dark:text-green-400">
              PDF attached ✓
            </p>
          </div>

          <!-- Publish at -->
          <div>
            <label class="mb-1 block text-sm font-semibold text-slate-700 dark:text-slate-300" for="form-publish-at">Publish at (optional)</label>
            <input
              id="form-publish-at"
              v-model="form.publish_at"
              type="datetime-local"
              class="w-full rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary dark:border-slate-600 dark:bg-slate-700 dark:text-slate-100"
            />
          </div>

          <!-- Expires at -->
          <div>
            <label class="mb-1 block text-sm font-semibold text-slate-700 dark:text-slate-300" for="form-expires-at">Expires at (optional)</label>
            <input
              id="form-expires-at"
              v-model="form.expires_at"
              type="datetime-local"
              class="w-full rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-school-primary dark:border-slate-600 dark:bg-slate-700 dark:text-slate-100"
            />
          </div>

          <!-- Pinned / Urgent toggles — admin only -->
          <div v-if="isAdmin" class="flex flex-wrap items-center gap-6">
            <label class="flex cursor-pointer items-center gap-2 text-sm font-semibold text-slate-700 dark:text-slate-300">
              <input v-model="form.is_pinned" type="checkbox" class="h-4 w-4 rounded accent-school-primary" />
              Pin to top
            </label>
            <label class="flex cursor-pointer items-center gap-2 text-sm font-semibold text-slate-700 dark:text-slate-300">
              <input v-model="form.is_urgent" type="checkbox" class="h-4 w-4 rounded accent-school-accent" />
              Mark as urgent
            </label>
          </div>
        </div>

        <!-- Action buttons -->
        <div class="mt-6 flex flex-wrap gap-3">
          <!-- Save as draft -->
          <button
            type="button"
            class="rounded-full border border-slate-300 px-5 py-2 text-sm font-semibold text-slate-700 hover:border-school-primary hover:text-school-primary disabled:opacity-50 dark:border-slate-600 dark:text-slate-300"
            :disabled="formSaving || imageUploading || attachUploading || !form.title.trim()"
            @click="saveForm('draft')"
          >
            Save Draft
          </button>

          <!-- Submit for approval (department_head) OR Publish (admin) -->
          <button
            v-if="!isAdmin"
            type="button"
            class="rounded-full bg-school-primary px-5 py-2 text-sm font-semibold text-white hover:bg-school-primary-light disabled:opacity-50"
            :disabled="formSaving || imageUploading || attachUploading || !form.title.trim()"
            @click="saveForm('pending')"
          >
            {{ formSaving ? 'Saving…' : 'Submit for Approval' }}
          </button>

          <button
            v-if="isAdmin"
            type="button"
            class="rounded-full bg-school-primary px-5 py-2 text-sm font-semibold text-white hover:bg-school-primary-light disabled:opacity-50"
            :disabled="formSaving || imageUploading || attachUploading || !form.title.trim()"
            @click="saveForm('published')"
          >
            {{ formSaving ? 'Saving…' : 'Publish' }}
          </button>
        </div>
      </section>

      <!-- ─── Management Table ────────────────────────────────────────── -->
      <section aria-label="Announcements management table">
        <div class="mb-4 flex flex-wrap items-center justify-between gap-4">
          <h2 class="text-lg font-bold text-slate-900 dark:text-slate-100">All Announcements</h2>
          <button
            type="button"
            class="rounded-full bg-school-primary px-4 py-2 text-sm font-semibold text-white hover:bg-school-primary-light"
            @click="handleCreate"
          >
            + New Announcement
          </button>
        </div>

        <!-- Filters -->
        <div class="mb-4 flex flex-wrap gap-3">
          <select
            v-model="tableStatusFilter"
            class="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm dark:border-slate-600 dark:bg-slate-800 dark:text-slate-100"
            @change="applyFilter"
          >
            <option value="">All statuses</option>
            <option value="draft">Draft</option>
            <option value="pending">Pending</option>
            <option value="published">Published</option>
          </select>
          <select
            v-model="tableCategoryFilter"
            class="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm dark:border-slate-600 dark:bg-slate-800 dark:text-slate-100"
            @change="applyFilter"
          >
            <option value="">All categories</option>
            <option v-for="cat in CATEGORIES" :key="cat" :value="cat">{{ cat }}</option>
          </select>
        </div>

        <!-- Error -->
        <div v-if="tableError" class="rounded-xl border border-red-200 bg-red-50 p-6 text-sm text-red-700 dark:border-red-800 dark:bg-red-900/20 dark:text-red-400" role="alert">
          {{ tableError }}
          <button class="ml-3 underline" @click="fetchTable">Retry</button>
        </div>

        <!-- Loading -->
        <div v-else-if="tableLoading" class="text-sm text-slate-400 dark:text-slate-500" aria-live="polite">Loading…</div>

        <!-- Empty -->
        <div v-else-if="tableItems.length === 0" class="rounded-xl border border-slate-200 bg-white p-10 text-center text-sm text-slate-500 dark:border-slate-700 dark:bg-slate-800">
          No announcements found.
        </div>

        <!-- Table -->
        <div v-else class="overflow-x-auto rounded-xl border border-slate-200 dark:border-slate-700">
          <table class="min-w-full text-sm">
            <thead class="bg-slate-50 text-left dark:bg-slate-800">
              <tr>
                <th class="px-4 py-3 font-semibold text-slate-700 dark:text-slate-300">Title</th>
                <th class="px-4 py-3 font-semibold text-slate-700 dark:text-slate-300">Category</th>
                <th class="px-4 py-3 font-semibold text-slate-700 dark:text-slate-300">Status</th>
                <th class="px-4 py-3 font-semibold text-slate-700 dark:text-slate-300">Audience</th>
                <th class="px-4 py-3 font-semibold text-slate-700 dark:text-slate-300">Published</th>
                <th class="px-4 py-3 font-semibold text-slate-700 dark:text-slate-300">Actions</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white dark:divide-slate-700 dark:bg-slate-900">
              <tr
                v-for="item in tableItems"
                :key="item.id"
                class="hover:bg-slate-50 dark:hover:bg-slate-800/60"
              >
                <td class="max-w-xs truncate px-4 py-3 font-medium text-slate-900 dark:text-slate-100">
                  <span v-if="item.is_pinned" title="Pinned" class="mr-1 text-school-primary">📌</span>
                  <span v-if="item.is_urgent" title="Urgent" class="mr-1 text-school-accent">⚠️</span>
                  {{ item.title }}
                </td>
                <td class="px-4 py-3 text-slate-600 dark:text-slate-400">{{ item.category }}</td>
                <td class="px-4 py-3">
                  <span
                    class="rounded-full px-2.5 py-0.5 text-xs font-semibold"
                    :class="statusBadgeClass(item.status)"
                  >
                    {{ item.status }}
                  </span>
                </td>
                <td class="px-4 py-3 text-slate-600 dark:text-slate-400">{{ item.audience }}</td>
                <td class="px-4 py-3 text-slate-500 dark:text-slate-500">{{ formatDate(item.publish_at) }}</td>
                <td class="px-4 py-3">
                  <div class="flex flex-wrap gap-2">
                    <button
                      type="button"
                      class="rounded px-2 py-1 text-xs font-semibold text-school-primary hover:underline"
                      @click="handleEdit(item)"
                    >
                      Edit
                    </button>
                    <button
                      v-if="isAdmin && item.status === 'pending'"
                      type="button"
                      class="rounded bg-green-100 px-2 py-1 text-xs font-semibold text-green-700 hover:bg-green-200 dark:bg-green-900/30 dark:text-green-300"
                      @click="handleApprove(item)"
                    >
                      Approve
                    </button>
                    <button
                      v-if="isAdmin"
                      type="button"
                      class="rounded bg-red-100 px-2 py-1 text-xs font-semibold text-red-700 hover:bg-red-200 dark:bg-red-900/30 dark:text-red-400"
                      @click="handleDelete(item)"
                    >
                      Delete
                    </button>
                  </div>
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <!-- Pagination info -->
        <p v-if="!tableLoading && !tableError" class="mt-3 text-xs text-slate-400 dark:text-slate-500">
          Showing {{ tableItems.length }} of {{ tableTotal }} announcements
        </p>
      </section>
    </main>
  </div>
</template>
