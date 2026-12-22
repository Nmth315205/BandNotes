import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { decodeBase64ToUint8Array, utf8BytesToString } from '../src/common/base64.js'
import { buildManifestItems, computeStorageStats, normalizeReaderBlocks } from '../src/common/storeCore.js'

function bridgeHarness(status = 2) {
  const sent = []
  const saved = []
  const conn = {
    getReadyState: ({ success }) => success({ status }),
    send: ({ data }) => sent.push(data)
  }
  const source = readFileSync(new URL('../src/common/interconnectBridge.js', import.meta.url), 'utf8')
    .replace(/^import[\s\S]*?from ['"][^'"]+['"]\r?\n/gm, '')
    .replace(/^export /gm, '')
  const factory = new Function('globalThis', 'interconnect', 'vibrator',
    'decodeBase64ToUint8Array', 'utf8BytesToString', 'buildManifestItems', 'computeStorageStats',
    'loadIndex', 'saveNoteDocument', 'updateNoteMeta', 'deleteNoteDocument', 'clearAllNotes', 'saveSyncStatus',
    source + '\nreturn { initInterconnect, handleMessage, markPageReady }')
  const noop = () => Promise.resolve()
  const bridge = factory({}, { instance: () => conn }, { vibrate() {} },
    decodeBase64ToUint8Array, utf8BytesToString, buildManifestItems, computeStorageStats,
    () => Promise.resolve([]), (...args) => { saved.push(args); return Promise.resolve() },
    noop, noop, noop, noop)
  bridge.initInterconnect()
  return { conn, sent, saved, message: bridge.handleMessage, pageReady: bridge.markPageReady }
}

test('QuickApp waits for both the page and connection before announcing readiness', () => {
  const h = bridgeHarness()
  assert.equal(h.sent.length, 0)
  h.conn.onopen()
  assert.equal(h.sent.length, 0)
  h.pageReady()
  assert.deepEqual(h.sent[0], { cmd: 'ready', version: '1.1.1' })
  const alreadyConnected = bridgeHarness(1)
  assert.equal(alreadyConnected.sent.length, 0)
  alreadyConnected.pageReady()
  assert.deepEqual(alreadyConnected.sent[0], h.sent[0])
})

test('receiver rejects oversized and invalid allocation requests', () => {
  for (const request of [
    { totalChunks: 2000000000, totalBytes: 1 },
    { totalChunks: 1, totalBytes: 65537 },
    { totalChunks: 1.5, totalBytes: 10 }
  ]) {
    const h = bridgeHarness()
    h.message({ cmd: 'doc_start', id: 'note', ...request })
    assert.equal(h.sent.at(-1).cmd, 'doc_error')
    h.message({ cmd: 'doc_commit', id: 'note' })
    assert.equal(h.sent.at(-1).reason, 'no_session')
  }
})

test('chunk retries preserve the document and receive an acknowledgement', async () => {
  const h = bridgeHarness()
  const body = { p: ['Ghi chú tiếng Việt '.repeat(40)] }
  const bytes = Buffer.from(JSON.stringify(body), 'utf8')
  const encoded = bytes.toString('base64')
  const chunks = encoded.match(/.{1,512}/g)
  h.message({ cmd: 'doc_start', id: 'note', totalBytes: bytes.length, totalChunks: chunks.length })
  for (let i = 0; i < chunks.length; i++) {
    const chunk = { cmd: 'doc_chunk', id: 'note', index: i, data: chunks[i] }
    h.message(chunk)
    h.message(chunk)
    assert.deepEqual(h.sent.at(-1), { cmd: 'chunk_ack', id: 'note', index: i })
  }
  h.message({ cmd: 'doc_commit', id: 'note' })
  await Promise.resolve()
  assert.equal(h.saved.length, 1)
  assert.deepEqual(h.saved[0][1], body)
  assert.equal(h.sent.at(-1).cmd, 'doc_done')
})

test('incomplete transfers and disconnects preserve stored notes', () => {
  const h = bridgeHarness()
  h.message({ cmd: 'doc_start', id: 'note', totalChunks: 2, totalBytes: 20 })
  h.message({ cmd: 'doc_commit', id: 'note' })
  assert.equal(h.sent.at(-1).reason, 'missing_chunk_0')
  assert.equal(h.saved.length, 0)
  h.message({ cmd: 'doc_start', id: 'next', totalChunks: 1, totalBytes: 4 })
  h.conn.onclose()
  h.message({ cmd: 'doc_commit', id: 'next' })
  assert.equal(h.sent.at(-1).reason, 'no_session')
})

test('long tables keep every row while limiting each rendered segment', () => {
  const rows = Array.from({ length: 33 }, (_, i) => [String(i)])
  const blocks = normalizeReaderBlocks({ b: [{ t: 'table', h: ['Row'], r: rows }] })
  assert.equal(blocks.length, 5)
  assert.ok(blocks.every(block => block.rc.length <= 8))
  assert.deepEqual(blocks.flatMap(block => block.rc.map(row => row.cells[0].txt)), rows.flat())
})

test('reader pagination preserves content while rendering twelve blocks at a time', () => {
  const ux = readFileSync(new URL('../src/pages/reader/reader.ux', import.meta.url), 'utf8')
  const script = ux.match(/<script>([\s\S]*?)<\/script>/)[1]
    .replace(/^import[^\n]+\r?\n/gm, '')
    .replace('export default', 'return')
  const definition = new Function('setTimeout', script)(callback => callback())
  const all = Array.from({ length: 31 }, (_, i) => ({ t: 'p', x: String(i) }))
  const reader = { ...definition, ...definition.private, allBlocks: all, pageCount: 3,
    $element: () => ({ scrollTo() {} }) }
  const seen = []
  for (let page = 0; page < reader.pageCount; page++) {
    reader.showPage(page)
    assert.ok(reader.blocks.length <= 12)
    seen.push(...reader.blocks)
  }
  assert.deepEqual(seen, all)
  reader.nextPage()
  assert.equal(reader.pageIndex, 2)
  reader.showPage(-1)
  assert.equal(reader.pageIndex, 0)
})
