import Foundation

public enum TextProcessor {
    public static let defaultMaxParagraphChars = 160

    // MARK: - Markdown Cleaner -> Readable Plain Text
    public static func cleanMarkdown(_ input: String) -> String {
        var text = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        // 1. Strip Obsidian / YAML frontmatter (--- ... ---) at top of file
        if text.hasPrefix("---\n") {
            if let endRange = text.range(of: "\n---\n", range: text.index(text.startIndex, offsetBy: 4)..<text.endIndex) {
                text = String(text[endRange.upperBound...])
            }
        }

        // 2. Remove HTML comments
        text = replacing(text, pattern: #"<!--[\s\S]*?-->"#, with: "")

        var outputLines: [String] = []
        var inCodeFence = false

        for rawLine in text.components(separatedBy: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            // Code fence markers ```lang
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inCodeFence.toggle()
                continue
            }

            if inCodeFence {
                outputLines.append(rawLine.trimmingCharacters(in: .whitespaces))
                continue
            }

            // Horizontal rules (---, ***, ___)
            if matches(trimmed, pattern: #"^([-*_]\s*){3,}$"#) {
                outputLines.append("────────")
                continue
            }

            // Markdown table separator row (| --- | :---: |)
            if matches(trimmed, pattern: #"^\|?(\s*:?-{3,}:?\s*\|)+\s*:?-{3,}:?\s*\|?$"#) {
                continue
            }

            var line = trimmed

            // Markdown table data row -> clean dot-separated text
            if line.hasPrefix("|") && line.hasSuffix("|") && line.count > 2 {
                let cells = line
                    .trimmingCharacters(in: CharacterSet(charactersIn: "|"))
                    .components(separatedBy: "|")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                line = cells.joined(separator: " · ")
            }

            // Blockquote prefix >
            line = replacing(line, pattern: #"^(>\s*)+"#, with: "")

            // Headings # .. ######
            line = replacing(line, pattern: #"^#{1,6}\s+"#, with: "")

            // Task list checkboxes
            if matches(line, pattern: #"^[-*+]\s+\[[xX]\]\s+"#) {
                line = "☑ " + replacing(line, pattern: #"^[-*+]\s+\[[xX]\]\s+"#, with: "")
            } else if matches(line, pattern: #"^[-*+]\s+\[\s\]\s+"#) {
                line = "☐ " + replacing(line, pattern: #"^[-*+]\s+\[\s\]\s+"#, with: "")
            } else if matches(line, pattern: #"^[-*+]\s+"#) {
                line = "• " + replacing(line, pattern: #"^[-*+]\s+"#, with: "")
            }

            // Images ![alt](url) -> alt (if non-empty)
            line = replacing(line, pattern: #"!\[([^\]]*)\]\([^)]+\)"#, with: "$1")

            // Markdown links [label](url) -> label
            line = replacing(line, pattern: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1")

            // Obsidian wiki links [[Page|Alias]] -> Alias, [[Page]] -> Page
            line = replacing(line, pattern: #"\[\[[^|\]]+\|([^\]]+)\]\]"#, with: "$1")
            line = replacing(line, pattern: #"\[\[([^\]]+)\]\]"#, with: "$1")

            // Inline formatting: bold, italic, strikethrough, highlight, inline code
            line = replacing(line, pattern: #"`([^`]+)`"#, with: "$1")
            line = replacing(line, pattern: #"\*\*\*([^*]+)\*\*\*"#, with: "$1")
            line = replacing(line, pattern: #"___([^_]+)___"#, with: "$1")
            line = replacing(line, pattern: #"\*\*([^*]+)\*\*"#, with: "$1")
            line = replacing(line, pattern: #"__([^_]+)__"#, with: "$1")
            line = replacing(line, pattern: #"(?<!\w)\*([^*]+)\*(?!\w)"#, with: "$1")
            line = replacing(line, pattern: #"(?<!\w)_([^_]+)_(?!\w)"#, with: "$1")
            line = replacing(line, pattern: #"~~([^~]+)~~"#, with: "$1")
            line = replacing(line, pattern: #"==([^=]+)=="#, with: "$1")

            // Escape sequences \* \# \[
            line = replacing(line, pattern: #"\\([\\`*_{}\[\]()#+\-.!|>~])"#, with: "$1")

            // Collapse multiple spaces
            line = replacing(line, pattern: #"[ \t]{2,}"#, with: " ").trimmingCharacters(in: .whitespaces)
            outputLines.append(line)
        }

        // Collapse 2+ consecutive blank lines into single blank line
        var collapsed: [String] = []
        var prevBlank = true
        for l in outputLines {
            if l.isEmpty {
                if !prevBlank {
                    collapsed.append("")
                }
                prevBlank = true
            } else {
                collapsed.append(l)
                prevBlank = false
            }
        }
        while collapsed.last == "" { collapsed.removeLast() }
        return collapsed.joined(separator: "\n")
    }

    // MARK: - Split into Lightweight Paragraphs for Band <list>
    public static func chunkIntoParagraphs(_ text: String, maxChars: Int = defaultMaxParagraphChars) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalized.isEmpty else { return [] }

        let rawLines = normalized.components(separatedBy: "\n")
        var result: [String] = []

        for rawLine in rawLines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.count <= maxChars {
                result.append(line)
            } else {
                result.append(contentsOf: splitLongLine(line, maxChars: maxChars))
            }
        }
        return result
    }

    private static func splitLongLine(_ line: String, maxChars: Int) -> [String] {
        var chunks: [String] = []
        var remaining = line[...]

        while remaining.count > maxChars {
            let limitIdx = remaining.index(remaining.startIndex, offsetBy: maxChars)
            let window = remaining[..<limitIdx]

            // Prefer splitting at sentence end, then whitespace, else hard cut
            let splitIdx: Substring.Index
            if let punct = window.lastIndex(where: { $0 == "." || $0 == "!" || $0 == "?" || $0 == ";" }),
               remaining.distance(from: remaining.startIndex, to: punct) > maxChars / 2 {
                splitIdx = remaining.index(after: punct)
            } else if let space = window.lastIndex(where: { $0.isWhitespace }) {
                splitIdx = space
            } else {
                splitIdx = limitIdx
            }

            let piece = String(remaining[..<splitIdx]).trimmingCharacters(in: .whitespaces)
            if !piece.isEmpty {
                chunks.append(piece)
            }
            remaining = remaining[splitIdx...].drop(while: { $0.isWhitespace })
        }

        let tail = String(remaining).trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty {
            chunks.append(tail)
        }
        return chunks
    }

    // MARK: - Prepare Full Payload & Hash for Delta Sync
    public static func prepareForBand(note: NoteItem) -> PreparedBandNote {
        let cleaned = note.stripMarkdown ? cleanMarkdown(note.rawContent) : note.rawContent
        let paragraphs = chunkIntoParagraphs(cleaned)
        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Không tiêu đề"
            : note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let tag = note.tag.trimmingCharacters(in: .whitespacesAndNewlines)
        let pin = note.isPinned ? 1 : 0

        let bodyObj: [String: Any] = ["id": note.id, "p": paragraphs]
        let bodyData = (try? JSONSerialization.data(withJSONObject: bodyObj, options: [.sortedKeys])) ?? Data("{\"p\":[]}".utf8)

        let contentHash = shortHash(bodyData)
        let metaSeed = "\(title)|\(tag)|\(pin)|\(contentHash)"
        let fullHash = shortHash(Data(metaSeed.utf8))
        let charCount = paragraphs.reduce(0) { $0 + $1.count }

        return PreparedBandNote(
            id: note.id,
            title: title,
            tag: tag,
            pin: pin,
            paragraphs: paragraphs,
            contentHash: contentHash,
            fullHash: fullHash,
            charCount: charCount,
            bodyJsonData: bodyData
        )
    }

    /// Composite hash format: "<contentHash>:<metaHash>" so Delta Sync can distinguish
    /// content changes (requiring full chunk upload) from metadata-only changes (fast doc_meta).
    public static func encodeCombinedHash(_ note: PreparedBandNote) -> String {
        "\(note.contentHash):\(note.fullHash)"
    }

    public static func splitCombinedHash(_ combined: String) -> (content: String, full: String) {
        let parts = combined.split(separator: ":", maxSplits: 1)
        if parts.count == 2 {
            return (String(parts[0]), String(parts[1]))
        }
        return (combined, combined)
    }

    private static func shortHash(_ data: Data) -> String {
        MiWearCrypto.hexString(MiWearCrypto.sha256(data).prefix(8))
    }

    private static func replacing(_ input: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: template)
    }

    private static func matches(_ input: String, pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return regex.firstMatch(in: input, options: [], range: range) != nil
    }
}
