import UIKit
import CoreText

@MainActor
enum BandNotesFaceReader {
    static let modeKey = "BandNotes.faceReaderMode"
    struct Snapshot {
        let data: Data
        let version: UInt32
        let noteCount: Int
        let pageCount: Int
    }
    enum Failure: LocalizedError {
        case limit, render, template
        var errorDescription: String? {
            switch self {
            case .limit: return "Mặt đồng hồ chứa tối đa 10 bài và 40 trang. Hãy giảm số bài bật ‘Lên Band’. Nội dung chưa bị cắt và bản gốc vẫn ở iPhone."
            case .render: return "Không dàn được trang ghi chú. Chưa truyền nội dung lên vòng."
            case .template: return "Thiếu hoặc sai mẫu BandNotes Reader tích hợp. Chưa truyền tệp."
            }
        }
    }
    // Each range covers UTF-16 characters consumed by CoreText, including newlines.
    // Concatenating page strings must reproduce the entire input exactly.
    static func pages(_ text: String, limit: Int = 40) throws -> [String] {
        guard text.utf16.count <= 40_000 else { throw Failure.limit }
        let source = text as NSString
        if source.length == 0 { return [""] }
        let attributed = NSAttributedString(string: text, attributes: bodyAttributes)
        let setter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let path = CGPath(rect: CGRect(x: 0, y: 0, width: 156, height: 212), transform: nil)
        var start = 0, result: [String] = []
        while start < source.length {
            guard result.count < limit else { throw Failure.limit }
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), path, nil)
            let range = CTFrameGetVisibleStringRange(frame)
            guard range.location == start, range.length > 0, start + range.length <= source.length else { throw Failure.render }
            result.append(source.substring(with: NSRange(location: start, length: range.length)))
            start += range.length
        }
        return result
    }
    private static var bodyAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        paragraph.lineBreakMode = .byWordWrapping
        return [.font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.white, .paragraphStyle: paragraph]
    }
    private static func png(size: CGSize, drawing: (CGContext) -> Void) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.black.setFill(); context.fill(CGRect(origin: .zero, size: size))
            drawing(context.cgContext)
        }
        guard let result = image.pngData() else { throw Failure.render }
        return result
    }
    private static func label(_ text: String, rect: CGRect, size: CGFloat, color: UIColor = .white, centered: Bool = true) {
        let style = NSMutableParagraphStyle()
        style.alignment = centered ? .center : .left
        style.lineBreakMode = .byTruncatingTail
        (text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [
            .font: UIFont.systemFont(ofSize: size), .foregroundColor: color, .paragraphStyle: style
        ], context: nil)
    }
    static func make(notes: [NoteItem], now: Date = Date()) throws -> Snapshot {
        guard notes.count <= 10 else { throw Failure.limit }
        guard let url = Bundle.main.url(forResource: "BandNotes-Band9-reader", withExtension: "face") else { throw Failure.template }
        let template = try Data(contentsOf: url)
        guard BandNotesWatchface.hasExpectedHeader(template),
              MiWearCrypto.hexString(MiWearCrypto.sha256(template)) == BandNotesWatchface.sha256 else { throw Failure.template }
        let formatter = DateFormatter(); formatter.dateFormat = "dd/MM HH:mm"
        var images: [String: Data] = [:], counts: [Int] = []
        images["summary.png"] = try png(size: CGSize(width: 168,height: 44)) { _ in
            label("\(notes.count) bài • \(formatter.string(from: now))",rect: CGRect(x: 0,y: 1,width: 168,height: 21),size: 14)
            label("Đọc khi ngoại tuyến",rect: CGRect(x: 0,y: 23,width: 168,height: 21),size: 14,color: .cyan)
        }
        for (index,note) in notes.enumerated() {
            let text = note.effectiveRenderMode == .rawPlain ? note.rawContent : TextProcessor.cleanMarkdown(note.rawContent)
            let content = try pages(text, limit: 40 - counts.reduce(0,+))
            counts.append(content.count)
            let title = note.title.isEmpty ? "Không tiêu đề" : note.title
            images[String(format: "n%02d_title.png",index+1)] = try png(size: CGSize(width: 168,height: 180)) { _ in
                label("Bài \(index+1) / \(notes.count)",rect: CGRect(x: 0,y: 0,width: 168,height: 24),size: 17,color: .cyan)
                label(title,rect: CGRect(x: 2,y: 36,width: 164,height: 110),size: 19)
                label("\(content.count) trang",rect: CGRect(x: 0,y: 153,width: 168,height: 25),size: 16)
            }
            for (page,text) in content.enumerated() {
                images[String(format: "n%02d_%03d.png",index+1,page+1)] = try png(size: CGSize(width: 168,height: 284)) { context in
                    label(title,rect: CGRect(x: 3,y: 0,width: 162,height: 30),size: 12,color: .cyan,centered: false)
                    context.saveGState()
                    context.translateBy(x: 0,y: 252); context.scaleBy(x: 1,y: -1)
                    context.textMatrix = .identity
                    let setter = CTFramesetterCreateWithAttributedString(NSAttributedString(string: text,attributes: bodyAttributes) as CFAttributedString)
                    let path = CGPath(rect: CGRect(x: 6,y: 0,width: 156,height: 212),transform: nil)
                    CTFrameDraw(CTFramesetterCreateFrame(setter,CFRange(location: 0,length: 0),path,nil),context)
                    context.restoreGState()
                    label("\(page+1) / \(content.count)",rect: CGRect(x: 0,y: 260,width: 168,height: 23),size: 14,color: .lightGray)
                }
            }
            guard images.values.reduce(0, { $0 + $1.count }) <= FaceReaderContainer.maxBytes else { throw FaceReaderContainer.Failure.tooLarge }
        }
        let previous = UserDefaults.standard.integer(forKey: "BandNotes.readerVersion")
        let value = max(Int(now.timeIntervalSince1970),max(previous+1,Int(BandNotesWatchface.version)+1))
        guard let version = UInt32(exactly: value) else { throw Failure.render }
        let data = try FaceReaderContainer.repack(template: template,images: images,pageCounts: counts,version: version)
        UserDefaults.standard.set(value,forKey: "BandNotes.readerVersion")
        return Snapshot(data: data,version: version,noteCount: notes.count,pageCount: counts.reduce(0,+))
    }
}
