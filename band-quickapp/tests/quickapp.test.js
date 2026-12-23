import * as storeCore from '../src/common/storeCore.js'
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import {
  decodeBase64ToUint8Array,
  utf8BytesToString,
  decodeBase64ToUtf8
} from '../src/common/base64.js'
import {
  sortNotes,
  extractTags,
  filterNotes,
  upsertIndexEntry,
  removeIndexEntry,
  computeStorageStats,
  buildManifestItems,
  normalizeReaderBlocks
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

test('normalizeReaderBlocks handles v2 Markdown blocks, tables, and legacy v1 paragraphs', () => {
  const v2 = {
    v: 2,
    id: 'n_bio',
    b: [
      { t: 'h1', x: 'Ôn tập Sinh 12' },
      { t: 'todo', c: 1, x: 'Học xong chương 1' },
      { t: 'table', h: ['Giao tử', '1/4 AB', '1/4 Ab'], r: [['1/2 aB', '1/8 AaBB', '1/8 AaBb']], w: [80, 72, 72] },
      { t: 'hr' }
    ]
  }
  const blocks = normalizeReaderBlocks(v2)
  assert.equal(blocks.length, 4)
  assert.equal(blocks[0].t, 'h1')
  assert.equal(blocks[1].c, 1)
  assert.equal(blocks[2].t, 'table')
  assert.equal(blocks[2].tw, 224)
  assert.equal(blocks[2].wide, 1)
  assert.equal(blocks[2].hc.length, 3)
  assert.equal(blocks[2].hc[0].tw, 72)
  assert.equal(blocks[2].rc[0].cells[1].txt, '1/8 AaBB')
  assert.equal(blocks[3].t, 'hr')

  // Legacy v1 fallback
  const v1Blocks = normalizeReaderBlocks({ id: 'n_old', p: ['Đoạn cũ 1', 'Đoạn cũ 2'] })
  assert.equal(v1Blocks.length, 2)
  assert.equal(v1Blocks[0].t, 'p')
  assert.equal(v1Blocks[0].x, 'Đoạn cũ 1')
})


function interconnectHarness(status = 2, options = {}) {
  const sent = []
  const conn = {
    getReadyState: ({ success }) => {
      if (options.stateThrows) throw new Error('native state unavailable')
      if (options.pendingMessage) conn.onmessage({ data: JSON.stringify(options.pendingMessage) })
      success({ status })
    },
    send: ({ data }) => sent.push(data)
  }
  const source = readFileSync(new URL('../src/common/interconnectBridge.js', import.meta.url), 'utf8')
    .replace(/^import[\s\S]*?from ['"][^'"]+['"]\r?\n/gm, '')
    .replace(/^export /gm, '')
  const factory = new Function('globalThis', 'interconnect', 'vibrator',
    'decodeBase64ToUint8Array', 'utf8BytesToString', 'buildManifestItems', 'computeStorageStats',
    'loadIndex', 'saveNoteDocument', 'updateNoteMeta', 'deleteNoteDocument', 'clearAllNotes', 'saveSyncStatus',
    source + '\nreturn { initInterconnect, markPageReady }')
  const noop = () => Promise.resolve()
  const bridge = factory({}, { instance: () => conn }, { vibrate() {} },
    decodeBase64ToUint8Array, utf8BytesToString, buildManifestItems, computeStorageStats,
    () => Promise.resolve([]), noop, noop, noop, noop, noop)
  bridge.initInterconnect()
  return { conn, sent, pageReady: bridge.markPageReady }
}

test('readiness waits for both the page and the connection', () => {
  const h = interconnectHarness()
  h.conn.onopen()
  assert.equal(h.sent.length, 0)
  h.pageReady()
  assert.deepEqual(h.sent[0], { cmd: 'ready', version: '1.1.4' })
  h.conn.onclose()
  h.pageReady()
  assert.equal(h.sent.length, 1)
  h.conn.onopen()
  assert.equal(h.sent.length, 2)
})

test('already-connected QuickApp announces readiness after page initialization', () => {
  const h = interconnectHarness(1)
  assert.equal(h.sent.length, 0)
  h.pageReady()
  assert.equal(h.sent[0].cmd, 'ready')
})

test('manifest request through the native message callback receives a response', async () => {
  const h = interconnectHarness(1)
  h.pageReady()
  h.conn.onmessage({ data: JSON.stringify({ cmd: 'manifest_req' }) })
  await Promise.resolve()
  assert.deepEqual(h.sent.at(-1), { cmd: 'manifest_res', version: '1.1.4', items: [] })
})


test('native callbacks survive a failed initial state query', async () => {
  const h = interconnectHarness(2, { stateThrows: true })
  h.pageReady()
  assert.equal(typeof h.conn.onopen, 'function')
  assert.equal(typeof h.conn.onmessage, 'function')
  h.conn.onopen()
  assert.equal(h.sent.at(-1).cmd, 'ready')
  h.conn.onmessage({ data: JSON.stringify({ cmd: 'ping' }) })
  await Promise.resolve()
  assert.equal(h.sent.at(-1).cmd, 'pong')
})

test('messages delivered during getReadyState are handled', async () => {
  const h = interconnectHarness(1, { pendingMessage: { cmd: 'ping' } })
  await Promise.resolve()
  assert.equal(h.sent.at(-1).cmd, 'pong')
})

test('returning to an already connected app responds without reinstall', async () => {
  const h = interconnectHarness(1)
  h.pageReady()
  h.conn.onclose()
  h.conn.onopen()
  h.conn.onmessage({ data: JSON.stringify({ cmd: 'manifest_req' }) })
  await Promise.resolve()
  assert.equal(h.sent.at(-1).cmd, 'manifest_res')
})

test('release manifest explicitly declares the supported Vela API level', () => {
  const manifest = JSON.parse(readFileSync(new URL('../src/manifest.json', import.meta.url), 'utf8'))
  assert.equal(manifest.minAPILevel, 1)
  assert.equal(manifest.package, 'com.band11.notes')
})


test('launcher icon declared by the manifest is a valid square PNG', () => {
  const manifest = JSON.parse(readFileSync(new URL('../src/manifest.json', import.meta.url), 'utf8'))
  const icon = readFileSync(new URL('../src/' + manifest.icon.replace(/^\//, ''), import.meta.url))
  assert.deepEqual([...icon.subarray(0, 8)], [137, 80, 78, 71, 13, 10, 26, 10])
  assert.equal(icon.readUInt32BE(16), icon.readUInt32BE(20))
  assert.ok(icon.readUInt32BE(16) > 0)
})

test('saved notes can be read after app restart without a phone connection', async () => {
  const values = new Map()
  const files = new Map()
  const storage = {
    get({ key, default: fallback, success }) { success(values.get(key) ?? fallback) },
    set({ key, value, success }) { values.set(key, value); success() }
  }
  const file = {
    mkdir({ success }) { success() },
    writeText({ uri, text, success }) { files.set(uri, text); success() },
    writeArrayBuffer({ uri, buffer, success }) { files.set(uri, Buffer.from(buffer).toString('utf8')); success() },
    readText({ uri, success, fail }) { files.has(uri) ? success({ text: files.get(uri) }) : fail() }
  }
  const source = readFileSync(new URL('../src/common/noteStore.js', import.meta.url), 'utf8')
    .replace(/^import[\s\S]*?from ['"][^'"]+['"]\r?\n/gm, '')
    .replace(/^export /gm, '')
  const factory = new Function('storage', 'file', ...Object.keys(storeCore),
    source + '\nreturn { saveNoteDocument, loadIndex, loadNoteBody }')
  const openStore = () => factory(storage, file, ...Object.values(storeCore))
  const firstSession = openStore()
  const body = { id: 'offline-note', p: ['Ghi chú tiếng Việt lưu trên vòng'] }
  await firstSession.saveNoteDocument({ id: body.id, title: 'Đọc ngoại tuyến', tag: '', pin: 1, hash: 'test', updatedAt: 1, chars: 35 }, body)
  const restartedSession = openStore()
  assert.equal((await restartedSession.loadIndex())[0].title, 'Đọc ngoại tuyến')
  assert.deepEqual((await restartedSession.loadNoteBody(body.id)).paragraphs, body.p)
})
