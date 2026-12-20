import test from 'node:test'
import assert from 'node:assert/strict'
import {
  decodeBase64ToUint8Array,
  decodeBase64ToUtf8
} from '../src/common/base64.js'
import {
  sortNotes,
  extractTags,
  filterNotes,
  upsertIndexEntry,
  removeIndexEntry,
  computeStorageStats,
  buildManifestItems
} from '../src/common/storeCore.js'

test('decodeBase64ToUtf8 handles Vietnamese text and emojis accurately', () => {
  const sample = JSON.stringify({
    id: 'n_1',
    p: [
      'Xin chào Xiaomi Smart Band 11! Đây là văn bản tiếng Việt có dấu đầy đủ: ăâđêôơư ĂÂĐÊÔƠƯ.',
      'Ghi chú nhanh ★ • ☐ ☑ 🚀'
    ]
  })
  const b64 = Buffer.from(sample, 'utf8').toString('base64')
  const decoded = decodeBase64ToUtf8(b64)
  assert.equal(decoded, sample)
})

test('decodeBase64ToUint8Array handles padding variants', () => {
  for (const text of ['', 'a', 'ab', 'abc', 'abcd', 'Tiếng Việt']) {
    const expected = Buffer.from(text, 'utf8')
    const actual = decodeBase64ToUint8Array(expected.toString('base64'))
    assert.deepEqual(Buffer.from(actual), expected)
  }
})

test('storeCore sorts pinned notes first, then by updatedAt descending', () => {
  const list = [
    { id: '1', title: 'Old normal', tag: 'Work', pin: 0, updatedAt: 100 },
    { id: '2', title: 'New normal', tag: 'Life', pin: 0, updatedAt: 500 },
    { id: '3', title: 'Old pinned', tag: 'Work', pin: 1, updatedAt: 50 },
    { id: '4', title: 'New pinned', tag: '', pin: 1, updatedAt: 300 }
  ]
  const sorted = sortNotes(list)
  assert.deepEqual(sorted.map(x => x.id), ['4', '3', '2', '1'])
})

test('storeCore extracts unique sorted tags and filters correctly', () => {
  const list = [
    { id: '1', title: 'A', tag: 'Học tập', pin: 1, updatedAt: 20, bytes: 120, chars: 80 },
    { id: '2', title: 'B', tag: 'Công việc', pin: 0, updatedAt: 30, bytes: 200, chars: 150 },
    { id: '3', title: 'C', tag: 'Học tập', pin: 0, updatedAt: 10, bytes: 90, chars: 60 }
  ]
  assert.deepEqual(extractTags(list), ['Công việc', 'Học tập'])
  assert.deepEqual(filterNotes(list, '__PIN__').map(x => x.id), ['1'])
  assert.deepEqual(filterNotes(list, 'Học tập').map(x => x.id), ['1', '3'])

  const stats = computeStorageStats(list)
  assert.deepEqual(stats, { count: 3, pinnedCount: 1, totalBytes: 410, totalChars: 290 })
  assert.equal(buildManifestItems(list).length, 3)

  const updated = upsertIndexEntry(list, { id: '2', title: 'B2', tag: 'Cá nhân', pin: 1, updatedAt: 40 })
  assert.equal(updated[0].id, '2')
  const removed = removeIndexEntry(updated, '1')
  assert.equal(removed.length, 2)
})
