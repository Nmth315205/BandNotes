// Band 9 compatibility: render tables as wrapped rows without the API 2 scroll component.
export function legacyReaderBlocks(blocks) {
  const result = []
  for (let i = 0; i < blocks.length; i++) {
    const block = blocks[i]
    if (block.t !== 'table') {
      result.push(block)
      continue
    }
    const headers = block.hc || []
    const rows = block.rc || []
    if (headers.length > 0) {
      result.push({ t: 'bold', l: '', x: headers.map(cell => cell.txt).join(' | ') })
    }
    for (let row = 0; row < rows.length; row++) {
      const cells = rows[row].cells || []
      const text = cells.map((cell, col) => {
        const label = headers[col] && headers[col].txt
        return label ? label + ': ' + cell.txt : cell.txt
      }).join('\n')
      result.push({ t: 'p', l: '', x: text })
    }
  }
  return result
}
