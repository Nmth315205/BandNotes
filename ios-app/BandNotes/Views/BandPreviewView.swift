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

                    // Scrollable chunked plain-text body
                    if prepared.paragraphs.isEmpty {
                        Spacer()
                        Text("Văn bản trống")
                            .font(.system(size: 15))
                            .foregroundColor(.gray)
                        Spacer()
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVStack(alignment: .leading, spacing: 11) {
                                ForEach(Array(prepared.paragraphs.enumerated()), id: \.offset) { _, para in
                                    Text(para)
                                        .font(.system(size: fontSize.pointSize))
                                        .lineSpacing(fontSize.lineSpacing)
                                        .foregroundColor(Color(white: 0.90))
                                        .frame(maxWidth: .infinity, alignment: .leading)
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
                Label("\(prepared.paragraphs.count) đoạn", systemImage: "text.alignleft")
                Label("\(prepared.bodyJsonData.count) B", systemImage: "internaldrive")
                Label(String(format: "~%.1fs BLE", estimatedSeconds), systemImage: "bolt.horizontal")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(.vertical, 8)
    }
}
