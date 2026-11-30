/**
 * announcementsService.js
 * All Supabase queries for the announcements feature.
 * Import this module in components instead of writing inline queries.
 */

import { supabase } from '../supabase'

const TABLE = 'announcements'
const IMAGE_BUCKET = 'announcement-images'
const ATTACH_BUCKET = 'announcement-attachments'

// ---------------------------------------------------------------------------
// Visibility filter used by public-facing queries (mirrors the anon RLS policy)
// RLS enforces this on the server; we also apply it on the client for clarity.
// ---------------------------------------------------------------------------
function visibilityFilter(query) {
  return query
    .eq('status', 'published')
    .is('deleted_at', null)
    .or('publish_at.is.null,publish_at.lte.' + new Date().toISOString())
    .or('expires_at.is.null,expires_at.gt.' + new Date().toISOString())
}

// ---------------------------------------------------------------------------
// Public queries
// ---------------------------------------------------------------------------

/**
 * Fetch a paginated list of published announcements.
 * @param {object} opts
 * @param {number} opts.page        - 0-based page index
 * @param {number} opts.pageSize    - results per page (default 6)
 * @param {string} [opts.category]  - filter by category
 * @param {string} [opts.search]    - full-text search term (title / excerpt)
 * @returns {{ data: array, error: object|null, count: number|null }}
 */
export async function getPublishedAnnouncements({ page = 0, pageSize = 6, category, search } = {}) {
  const from = page * pageSize
  const to = from + pageSize - 1

  let query = supabase
    .from(TABLE)
    .select('id, title, excerpt, category, audience, image_path, is_pinned, is_urgent, publish_at, created_at', { count: 'exact' })

  query = visibilityFilter(query)

  if (category && category !== 'All') {
    query = query.eq('category', category)
  }

  if (search && search.trim()) {
    query = query.textSearch('fts', search.trim(), {
      type: 'websearch',
      config: 'english',
    })
  }

  query = query
    .order('is_pinned', { ascending: false })
    .order('publish_at', { ascending: false, nullsFirst: false })
    .range(from, to)

  const { data, error, count } = await query
  return { data, error, count }
}

/**
 * Fetch a single published announcement by id.
 * Returns null data (not an error) if not found or not visible via RLS.
 * @param {string} id
 * @returns {{ data: object|null, error: object|null }}
 */
export async function getAnnouncementById(id) {
  const { data, error } = await supabase
    .from(TABLE)
    .select('*')
    .eq('id', id)
    .maybeSingle()

  return { data, error }
}

/**
 * Fetch count of published announcements created within the last N days.
 * Used by the notification bell.
 * @param {number} days - look-back window (default 7)
 * @returns {{ count: number|null, error: object|null }}
 */
export async function getNewAnnouncementsCount(days = 7) {
  const since = new Date(Date.now() - days * 24 * 60 * 60 * 1000).toISOString()

  let query = supabase
    .from(TABLE)
    .select('id', { count: 'exact', head: true })

  query = visibilityFilter(query)
  query = query.gte('publish_at', since)

  const { count, error } = await query
  return { count, error }
}

/**
 * Fetch pinned + urgent published announcements for the urgent banner.
 * @returns {{ data: array, error: object|null }}
 */
export async function getUrgentBannerAnnouncements() {
  let query = supabase
    .from(TABLE)
    .select('id, title, excerpt, is_pinned, is_urgent, publish_at')
    .eq('is_pinned', true)
    .eq('is_urgent', true)

  query = visibilityFilter(query)
  query = query.order('publish_at', { ascending: false }).limit(5)

  const { data, error } = await query
  return { data, error }
}

// ---------------------------------------------------------------------------
// Admin / staff queries
// ---------------------------------------------------------------------------

/**
 * Fetch all announcements for the admin management table (all statuses).
 * @param {object} opts
 * @param {number} opts.page
 * @param {number} opts.pageSize
 * @param {string} [opts.status]    - filter by status (draft|pending|published)
 * @param {string} [opts.category]  - filter by category
 * @returns {{ data: array, error: object|null, count: number|null }}
 */
export async function getAllAnnouncements({ page = 0, pageSize = 20, status, category } = {}) {
  const from = page * pageSize
  const to = from + pageSize - 1

  let query = supabase
    .from(TABLE)
    .select('id, title, category, audience, status, is_pinned, is_urgent, publish_at, expires_at, created_at, created_by, approved_by, deleted_at', { count: 'exact' })
    .is('deleted_at', null)

  if (status) {
    query = query.eq('status', status)
  }

  if (category && category !== 'All') {
    query = query.eq('category', category)
  }

  query = query
    .order('created_at', { ascending: false })
    .range(from, to)

  const { data, error, count } = await query
  return { data, error, count }
}

/**
 * Create a new announcement.
 * @param {object} payload
 * @returns {{ data: object|null, error: object|null }}
 */
export async function createAnnouncement(payload) {
  const { data, error } = await supabase
    .from(TABLE)
    .insert(payload)
    .select()
    .single()

  return { data, error }
}

/**
 * Update an existing announcement.
 * @param {string} id
 * @param {object} payload
 * @returns {{ data: object|null, error: object|null }}
 */
export async function updateAnnouncement(id, payload) {
  const { data, error } = await supabase
    .from(TABLE)
    .update(payload)
    .eq('id', id)
    .select()
    .single()

  return { data, error }
}

/**
 * Soft-delete an announcement by setting deleted_at.
 * @param {string} id
 * @returns {{ error: object|null }}
 */
export async function softDeleteAnnouncement(id) {
  const { error } = await supabase
    .from(TABLE)
    .update({ deleted_at: new Date().toISOString() })
    .eq('id', id)

  return { error }
}

/**
 * Approve (publish) an announcement. Admin only.
 * The enforce_post_permissions trigger is bypassed only for admin.
 * @param {string} id
 * @param {string} approverId - current admin user UUID
 * @returns {{ error: object|null }}
 */
export async function approveAnnouncement(id, approverId) {
  const { error } = await supabase
    .from(TABLE)
    .update({
      status: 'published',
      approved_by: approverId,
      publish_at: new Date().toISOString(),
    })
    .eq('id', id)

  return { error }
}

// ---------------------------------------------------------------------------
// Storage helpers
// ---------------------------------------------------------------------------

/**
 * Upload an announcement image. Returns the storage path (not full URL).
 * File name is randomized with a UUID prefix — never use the client filename.
 * @param {File} file
 * @returns {{ path: string|null, error: object|null }}
 */
export async function uploadAnnouncementImage(file) {
  const ext = _safeExtFromMime(file.type, ['image/jpeg', 'image/png', 'image/webp'], 'jpg')
  const path = `${crypto.randomUUID()}.${ext}`

  const { error } = await supabase.storage
    .from(IMAGE_BUCKET)
    .upload(path, file, { contentType: file.type, upsert: false })

  return { path: error ? null : path, error }
}

/**
 * Upload an announcement PDF attachment.
 * @param {File} file
 * @returns {{ path: string|null, error: object|null }}
 */
export async function uploadAnnouncementAttachment(file) {
  const ext = _safeExtFromMime(file.type, ['application/pdf'], 'pdf')
  const path = `${crypto.randomUUID()}.${ext}`

  const { error } = await supabase.storage
    .from(ATTACH_BUCKET)
    .upload(path, file, { contentType: file.type, upsert: false })

  return { path: error ? null : path, error }
}

/**
 * Get the public URL for a file in a storage bucket.
 * @param {'announcement-images'|'announcement-attachments'} bucket
 * @param {string} path - storage path returned by upload functions
 * @returns {string}
 */
export function getPublicUrl(bucket, path) {
  const { data } = supabase.storage.from(bucket).getPublicUrl(path)
  return data.publicUrl
}

// ---------------------------------------------------------------------------
// Realtime
// ---------------------------------------------------------------------------

/**
 * Subscribe to new published announcements.
 * Returns an unsubscribe function — call it in onUnmounted.
 * @param {function} callback - called with the new row payload
 * @returns {function} unsubscribe
 */
export function subscribeToNewAnnouncements(callback) {
  const channel = supabase
    .channel('announcements-realtime')
    .on(
      'postgres_changes',
      {
        event: 'INSERT',
        schema: 'public',
        table: TABLE,
        filter: "status=eq.published",
      },
      (payload) => callback(payload.new)
    )
    .subscribe()

  return () => supabase.removeChannel(channel)
}

// ---------------------------------------------------------------------------
// Private helpers
// ---------------------------------------------------------------------------

/**
 * Derive a safe file extension from the MIME type.
 * Falls back to defaultExt if the MIME is not in the allowed list.
 */
function _safeExtFromMime(mimeType, allowedMimes, defaultExt) {
  const mimeExtMap = {
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
    'application/pdf': 'pdf',
  }
  if (!allowedMimes.includes(mimeType)) return defaultExt
  return mimeExtMap[mimeType] ?? defaultExt
}
