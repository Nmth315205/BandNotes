// Pure logic helpers for index sorting, filtering, tag extraction, and note validation.

export const NOTES_DIR = 'internal://files/notes'
export const INDEX_STORAGE_KEY = 'bandnotes_index_v1'
export const PREFS_STORAGE_KEY = 'bandnotes_prefs_v1'
export const STATUS_STORAGE_KEY = 'bandnotes_sync_status_v1'

export function noteFileUri(id) {
  const safeId = String(id || '').replace(/[^a-zA-Z0-9_-]/g, '_')
  return `${NOTES_DIR}/${safeId}.json`
}

export function sortNotes(list) {
  const arr = Array.isArray(list) ? list.slice() : []
  arr.sort((a, b) => {
    const pinDiff = (b.pin ? 1 : 0) - (a.pin ? 1 : 0)
    if (pinDiff !== 0) return pinDiff
    const timeDiff = (b.updatedAt || 0) - (a.updatedAt || 0)
    if (timeDiff !== 0) return timeDiff
    const ta = String(a.title || '')
    const tb = String(b.title || '')
    return ta < tb ? -1 : (ta > tb ? 1 : 0)
  })
  return arr
}

export function extractTags(list) {
  const seen = {}
  const tags = []
  const arr = Array.isArray(list) ? list : []
  for (let i = 0; i < arr.length; i++) {
    const tag = String(arr[i].tag || '').trim()
    if (tag && !seen[tag]) {
      seen[tag] = true
      tags.push(tag)
    }
  }
  tags.sort((a, b) => (a < b ? -1 : (a > b ? 1 : 0)))
  return tags
}

export function filterNotes(list, activeFilter) {
  const sorted = sortNotes(list)
  if (!activeFilter || activeFilter === '__ALL__') {
    return sorted
  }
  if (activeFilter === '__PIN__') {
    return sorted.filter(item => !!item.pin)
  }
  return sorted.filter(item => String(item.tag || '').trim() === activeFilter)
}

export function upsertIndexEntry(list, entry) {
  const arr = Array.isArray(list) ? list.slice() : []
  const normalized = {
    id: String(entry.id || ''),
    title: String(entry.title || 'Không tiêu đề'),
    tag: String(entry.tag || '').trim(),
    pin: entry.pin ? 1 : 0,
    hash: String(entry.hash || ''),
    updatedAt: Number(entry.updatedAt || 0),
    chars: Number(entry.chars || 0),
    bytes: Number(entry.bytes || 0)
  }
  if (!normalized.id) return sortNotes(arr)

  let replaced = false
  for (let i = 0; i < arr.length; i++) {
    if (arr[i].id === normalized.id) {
      arr[i] = normalized
      replaced = true
      break
    }
  }
  if (!replaced) {
    arr.push(normalized)
  }
  return sortNotes(arr)
}

export function removeIndexEntry(list, id) {
  const arr = Array.isArray(list) ? list : []
  return arr.filter(item => item.id !== id)
}

export function computeStorageStats(list) {
  const arr = Array.isArray(list) ? list : []
  let totalBytes = 0
  let totalChars = 0
  let pinnedCount = 0
  for (let i = 0; i < arr.length; i++) {
    totalBytes += Number(arr[i].bytes || 0)
    totalChars += Number(arr[i].chars || 0)
    if (arr[i].pin) pinnedCount++
  }
  return {
    count: arr.length,
    pinnedCount,
    totalBytes,
    totalChars
  }
}

export function buildManifestItems(list) {
  const arr = Array.isArray(list) ? list : []
  return arr.map(item => ({
    id: item.id,
    hash: item.hash || '',
    pin: item.pin ? 1 : 0,
    tag: item.tag || '',
    updatedAt: item.updatedAt || 0
  }))
}
