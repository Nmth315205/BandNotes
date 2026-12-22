// Register receive callbacks before querying optional runtime capabilities.
// Older runtimes may omit getReadyState or throw when the phone is disconnected.
export function attachConnectionHandlers(conn, handlers, onReady) {
  conn.onopen = handlers.onopen
  conn.onclose = handlers.onclose
  conn.onerror = handlers.onerror
  conn.onmessage = handlers.onmessage
  try {
    if (typeof conn.getReadyState === 'function') {
      conn.getReadyState({ success: onReady })
    }
  } catch (e) {
    // Keep the receive handlers active so a later phone connection can recover.
  }
}
