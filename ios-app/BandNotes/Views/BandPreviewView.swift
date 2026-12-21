import SwiftUI

public struct BandPreviewView: View {
    public let note: NoteItem
    @State private var fontSize: BandFontSize = .medium
    @State private var showSafeAreaGuides: Bool = true

    public init(note: NoteItem) {
        self.note = note
    }

    private var prepared: PreparedBandNote {
        TextProcessor.prepareForBand(note: note)
    }

    private var estimatedChunks: Int {
        let b64Len = prepared.bodyJsonData.base64EncodedString().count
        return max(1, (b64Len + BandSyncEngine.chunkBase64Length - 1) / BandSyncEngine.chunkBase64Length)
    }

    private var estimatedSeconds: Double {
        Double(estimatedChunks) * 0.065 + 0.25
    }

    public var body: some View {
        VStack(spacing: 14) {
            // Controls row
            HStack(spacing: 12) {
                Picker("Cỡ chữ", selection: $fontSize) {
                    ForEach(BandFontSize.allCases) { size in
                        Text("Cỡ \(size.rawValue)").tag(size)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 190)

                Toggle("Khung an toàn", isOn: $showSafeAreaGuides)
                    .font(.caption)
                    .toggleStyle(.button)
            }

            // Xiaomi Smart Band 11 Pill Screen Simulator (exact 212 x 520 proportion)
            ZStack {
                // Bezel
                RoundedRectangle(cornerRadius: 106, style: .continuous)
                    .fill(Color(white: 0.14))
                    .frame(width: 228, height: 536)
                    .shadow(color: .black.opacity(0.45), radius: 14, y: 6)

                // Active AMOLED 212 x 520 Screen
                VStack(spacing: 0) {
                    // Header inside top safe area
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 26, height: 26)
                            .background(Color(white: 0.12))
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 3) {
                                if prepared.pin == 1 {
                                    Text("★")
                                        .font(.system(size: 13))
                                        .foregroundColor(Color(red: 0.96, green: 0.77, blue: 0.32))
                                }
                                Text(prepared.title)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                            if !prepared.tag.isEmpty {
                                Text("#\(prepared.tag)")
                                    .font(.system(size: 11))
                                    .foregroundColor(Color(red: 0.22, green: 0.74, blue: 0.97))
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 32)
                    .padding(.bottom, 8)
                    .padding(.horizontal, 10)

                    Divider().background(Color(white: 0.18))

                    // Scrollable block-rendered body matching Band reader.ux
                    if prepared.blocks.isEmpty {
                        Spacer()
                        Text("Văn bản trống")
                            .font(.system(size: 15))
                            .foregroundColor(.gray)
                        Spacer()
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVStack(alignment: .leading, spacing: 9) {
                                ForEach(Array(prepared.blocks.enumerated()), id: \.offset) { _, block in
                                    bandBlockView(block)
                                }
                                Text("— Hết —")
                                    .font(.system(size: 13))
                                    .foregroundColor(.gray)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                        }
                    }

                    // Bottom bar matching Band reader.ux
                    HStack(spacing: 8) {
                        Button {
                            let all = BandFontSize.allCases
                            if let idx = all.firstIndex(of: fontSize) {
                                fontSize = all[(idx + 1) % all.count]
                            }
                        } label: {
                            Text("Cỡ \(fontSize.rawValue)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                                .frame(width: 90, height: 32)
                                .background(Color(white: 0.12))
                                .clipShape(Capsule())
                        }
                        Text("☀ Tự tắt")
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
                            .frame(width: 90, height: 32)
                            .background(Color(white: 0.12))
                            .clipShape(Capsule())
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 26)
                }
                .frame(width: 212, height: 520)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 98, style: .continuous))
                .overlay {
                    if showSafeAreaGuides {
                        VStack {
                            Rectangle()
                                .fill(Color.cyan.opacity(0.35))
                                .frame(height: 1)
                                .padding(.top, 32)
                            Spacer()
                            Rectangle()
                                .fill(Color.cyan.opacity(0.35))
                                .frame(height: 1)
                                .padding(.bottom, 28)
                        }
                        .frame(width: 212, height: 520)
                        .allowsHitTesting(false)
                    }
                }
            }

            // Lightweight payload metrics
            HStack(spacing: 16) {
                Label("\(prepared.blocks.count) khối", systemImage: "text.alignleft")
                Label("\(prepared.bodyJsonData.count) B", systemImage: "internaldrive")
                Label(String(format: "~%.1fs BLE", estimatedSeconds), systemImage: "bolt.horizontal")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func bandBlockView(_ block: BandBlock) -> some View {
        let base = fontSize.pointSize
        let cyan = Color(red: 0.22, green: 0.74, blue: 0.97)
        let amber = Color(red: 0.96, green: 0.77, blue: 0.32)
        let mint = Color(red: 0.53, green: 0.94, blue: 0.67)

        switch block.kind {
        case .h1:
            VStack(alignment: .leading, spacing: 4) {
                Text(block.text)
                    .font(.system(size: base + 3, weight: .bold))
                    .foregroundColor(cyan)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Rectangle()
                    .fill(cyan.opacity(0.35))
                    .frame(height: 1)
            }
            .padding(.top, 4)

        case .h2:
            Text(block.text)
                .font(.system(size: base + 1, weight: .bold))
                .foregroundColor(amber)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 3)

        case .h3:
            Text(block.text)
                .font(.system(size: base, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 2)

        case .bold:
            Text(block.text)
                .font(.system(size: base, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .p:
            VStack(alignment: .leading, spacing: 2) {
                if !block.label.isEmpty {
                    Text(block.label)
                        .font(.system(size: base, weight: .bold))
                        .foregroundColor(cyan)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(block.text)
                    .font(.system(size: base))
                    .lineSpacing(fontSize.lineSpacing)
                    .foregroundColor(Color(white: 0.90))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .li:
            HStack(alignment: .top, spacing: 5) {
                Text(block.marker.isEmpty ? "•" : block.marker)
                    .font(.system(size: max(13, base - 2), weight: .bold))
                    .foregroundColor(block.indent > 0 ? amber : cyan)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 1) {
                    if !block.label.isEmpty {
                        Text(block.label)
                            .font(.system(size: base - 1, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Text(block.text)
                        .font(.system(size: base - 1))
                        .lineSpacing(max(3, fontSize.lineSpacing - 1))
                        .foregroundColor(Color(white: 0.90))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.leading, block.indent > 0 ? 12 : 0)

        case .todo:
            HStack(alignment: .top, spacing: 6) {
                Text(block.checked ? "✓" : "○")
                    .font(.system(size: max(14, base - 1), weight: .bold))
                    .foregroundColor(block.checked ? .green : .gray)
                Text(block.text)
                    .font(.system(size: base - 1))
                    .foregroundColor(block.checked ? Color(white: 0.52) : Color(white: 0.92))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, block.indent > 0 ? 12 : 0)

        case .quote:
            HStack(alignment: .top, spacing: 0) {
                Rectangle()
                    .fill(cyan)
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: 2) {
                    if !block.label.isEmpty {
                        Text(block.label)
                            .font(.system(size: max(13, base - 2), weight: .bold))
                            .foregroundColor(cyan)
                    }
                    Text(block.text)
                        .font(.system(size: max(13, base - 2)))
                        .foregroundColor(Color(white: 0.80))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .background(Color(red: 0.07, green: 0.10, blue: 0.14))
            .clipShape(RoundedRectangle(cornerRadius: 8))

        case .code:
            Text(block.text)
                .font(.system(size: max(12, base - 4), design: .monospaced))
                .foregroundColor(mint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color(white: 0.10))
                .clipShape(RoundedRectangle(cornerRadius: 8))

        case .table:
            VStack(alignment: .leading, spacing: 3) {
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            ForEach(Array(block.headers.enumerated()), id: \.offset) { ci, cell in
                                let w = ci < block.colWidths.count ? CGFloat(block.colWidths[ci]) : 68
                                Text(cell)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(cyan)
                                    .frame(width: w, alignment: .leading)
                                    .padding(.vertical, 5)
                                    .padding(.horizontal, 4)
                                    .border(Color(white: 0.22), width: 0.5)
                            }
                        }
                        .background(Color(red: 0.08, green: 0.14, blue: 0.20))

                        ForEach(Array(block.rows.enumerated()), id: \.offset) { ri, row in
                            HStack(spacing: 0) {
                                ForEach(Array(row.enumerated()), id: \.offset) { ci, cell in
                                    let w = ci < block.colWidths.count ? CGFloat(block.colWidths[ci]) : 68
                                    Text(cell)
                                        .font(.system(size: 12))
                                        .foregroundColor(Color(white: 0.90))
                                        .frame(width: w, alignment: .leading)
                                        .padding(.vertical, 5)
                                        .padding(.horizontal, 4)
                                        .border(Color(white: 0.20), width: 0.5)
                                }
                            }
                            .background(ri % 2 == 1 ? Color(white: 0.08) : Color(white: 0.04))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                if block.totalTableWidth > 188 {
                    Text("← Vuốt ngang xem bảng →")
                        .font(.system(size: 10))
                        .foregroundColor(.gray)
                }
            }

        case .hr:
            Rectangle()
                .fill(Color(white: 0.25))
                .frame(height: 1)
                .padding(.vertical, 4)
        }
    }
}
