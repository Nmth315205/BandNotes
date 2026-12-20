// Pure JS Base64 & UTF-8 decoder for Xiaomi Vela JS engine (no atob / TextDecoder).

const B64_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
const B64_LOOKUP = new Int16Array(256)
for (let i = 0; i < 256; i++) B64_LOOKUP[i] = -1
for (let i = 0; i < B64_CHARS.length; i++) B64_LOOKUP[B64_CHARS.charCodeAt(i)] = i

export function decodeBase64ToUint8Array(base64) {
  if (!base64 || typeof base64 !== 'string') {
    return new Uint8Array(0)
  }
  const clean = base64.replace(/[\r\n\s]/g, '')
  const len = clean.length
  if (len === 0) return new Uint8Array(0)

  let padding = 0
  if (clean.charCodeAt(len - 1) === 61) padding++
  if (len > 1 && clean.charCodeAt(len - 2) === 61) padding++

  const byteLength = Math.max(0, ((len * 3) >> 2) - padding)
  const out = new Uint8Array(byteLength)

  let p = 0
  for (let i = 0; i < len; i += 4) {
    const c1 = B64_LOOKUP[clean.charCodeAt(i) & 0xff]
    const c2 = i + 1 < len ? B64_LOOKUP[clean.charCodeAt(i + 1) & 0xff] : 0
    const c3 = i + 2 < len ? B64_LOOKUP[clean.charCodeAt(i + 2) & 0xff] : 0
    const c4 = i + 3 < len ? B64_LOOKUP[clean.charCodeAt(i + 3) & 0xff] : 0

    if (c1 < 0 || c2 < 0) continue

    const triplet = (c1 << 18) | (c2 << 12) | ((c3 > 0 ? c3 : 0) << 6) | (c4 > 0 ? c4 : 0)
    if (p < byteLength) out[p++] = (triplet >> 16) & 0xff
    if (p < byteLength) out[p++] = (triplet >> 8) & 0xff
    if (p < byteLength) out[p++] = triplet & 0xff
  }
  return out
}

export function utf8BytesToString(bytes) {
  if (!bytes || bytes.length === 0) return ''
  let result = ''
  let i = 0
  const len = bytes.length

  while (i < len) {
    const b0 = bytes[i++]
    if (b0 < 0x80) {
      result += String.fromCharCode(b0)
    } else if ((b0 & 0xe0) === 0xc0 && i < len) {
      const b1 = bytes[i++]
      const cp = ((b0 & 0x1f) << 6) | (b1 & 0x3f)
      result += String.fromCharCode(cp)
    } else if ((b0 & 0xf0) === 0xe0 && i + 1 < len) {
      const b1 = bytes[i++]
      const b2 = bytes[i++]
      const cp = ((b0 & 0x0f) << 12) | ((b1 & 0x3f) << 6) | (b2 & 0x3f)
      result += String.fromCharCode(cp)
    } else if ((b0 & 0xf8) === 0xf0 && i + 2 < len) {
      const b1 = bytes[i++]
      const b2 = bytes[i++]
      const b3 = bytes[i++]
      let cp = ((b0 & 0x07) << 18) | ((b1 & 0x3f) << 12) | ((b2 & 0x3f) << 6) | (b3 & 0x3f)
      cp -= 0x10000
      result += String.fromCharCode(0xd800 + (cp >> 10), 0xdc00 + (cp & 0x3ff))
    } else {
      result += '\uFFFD'
    }
  }
  return result
}

export function decodeBase64ToUtf8(base64) {
  return utf8BytesToString(decodeBase64ToUint8Array(base64))
}
