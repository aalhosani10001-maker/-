import SwiftUI
import AppKit
import QuickLookThumbnailing

struct ResultsView: View {
    @EnvironmentObject var m: AppModel
    @State private var filter = "all"
    @State private var confirmDelete = false

    var items: [RecoveredItem] {
        guard let r = m.result else { return [] }
        switch filter {
        case "photo": return r.items.filter { $0.kind == "photo" && !$0.partial }
        case "video": return r.items.filter { $0.kind == "video" && !$0.partial }
        case "audio": return r.items.filter { $0.kind == "audio" }
        case "partial": return r.items.filter { $0.partial }
        case "thumb": return r.items.filter { $0.kind == "thumb" }
        default: return r.items.filter { $0.kind != "thumb" && $0.kind != "other" }
        }
    }

    var body: some View {
        let r = m.result ?? OrganizeResult()
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: r.photos + r.videos > 0 ? "checkmark.seal.fill" : "magnifyingglass")
                    .font(.system(size: 34)).foregroundColor(Theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.photos + r.videos + r.audio > 0 ? "تم استرجاع \(r.photos + r.videos + r.audio) ملف" : "لم يُعثر على صور أو فيديوهات")
                        .font(.system(size: 24, weight: .heavy)).foregroundColor(.white)
                    Text("الحجم الكلي \(Fmt.size(r.totalBytes))" + (r.stopped ? " — أُوقف قبل النهاية" : "") + (r.deep ? " — بحث عميق" : ""))
                        .font(.system(size: 12)).foregroundColor(Theme.dim)
                }
                Spacer()
                BigButton(title: "افتح المجلد", icon: "folder.fill") { m.openFolder() }
            }

            HStack(spacing: 10) {
                Chip(title: "الكل", count: r.photos + r.videos + r.audio + r.partial, id: "all", sel: $filter)
                Chip(title: "الصور", count: r.photos, id: "photo", sel: $filter)
                Chip(title: "الفيديو", count: r.videos, id: "video", sel: $filter)
                if r.audio > 0 { Chip(title: "الصوت", count: r.audio, id: "audio", sel: $filter) }
                if r.partial > 0 { Chip(title: "قد تكون ناقصة", count: r.partial, id: "partial", sel: $filter) }
                if r.thumbs > 0 { Chip(title: "مصغرات الكاميرا", count: r.thumbs, id: "thumb", sel: $filter) }
                Spacer()
            }

            if r.partial > 0 || r.bad > 0 || r.dups > 0 || r.others > 0 {
                Text(notes(r)).font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 12)], spacing: 12) {
                    ForEach(items.prefix(3000)) { it in Tile(item: it) }
                }
                .padding(.vertical, 4)
            }
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.2)))

            HStack(spacing: 10) {
                if r.imagePath != nil && !r.deep {
                    SoftButton(title: "بحث أعمق في نسخة البطاقة", icon: "sparkle.magnifyingglass") { m.deepRescan() }
                }
                if let p = r.imagePath {
                    SoftButton(title: "احذف نسخة البطاقة (\(Fmt.size(fileSize(p))))", icon: "trash") { confirmDelete = true }
                }
                Spacer()
                SoftButton(title: "استرجاع بطاقة أخرى", icon: "sdcard") { m.backHome() }
            }
        }
        .padding(24)
        .alert("حذف نسخة البطاقة؟", isPresented: $confirmDelete) {
            Button("انقلها إلى سلة المهملات", role: .destructive) { m.deleteImage() }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("بعدها لن يكون البحث الأعمق ممكناً إلا من البطاقة نفسها.")
        }
    }

    func notes(_ r: OrganizeResult) -> String {
        var t: [String] = []
        if r.partial > 0 { t.append("\(r.partial) ملف قد يكون ناقصاً أو مقطوعاً — في مجلد «\(Names.partial)»، جرّب فتحها فبعضها يعمل جزئياً.") }
        if r.dups > 0 { t.append("\(r.dups) ملف مكرر نُقل إلى «\(Names.dups)».") }
        if r.others > 0 { t.append("\(r.others) ملف من أنواع أخرى في «\(Names.others)».") }
        if r.bad > 0 { t.append("البطاقة فيها \(r.bad) جزء تالف لم يُقرأ.") }
        t.append("الأسماء الأصلية لا تُسترجع، لذلك سُمّيت الملفات بتاريخ التصوير.")
        return t.joined(separator: " ")
    }

    func fileSize(_ p: String) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: p))?[.size] as? NSNumber)?.int64Value ?? 0
    }
}

struct Chip: View {
    var title: String
    var count: Int
    var id: String
    @Binding var sel: String
    var body: some View {
        Button { sel = id } label: {
            Text("\(title) \(count)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(sel == id ? .black : .white)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(Capsule().fill(sel == id ? Theme.accent : Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }
}

/// مربع ملف واحد بصورة مصغرة من نظام المعاينة السريعة
struct Tile: View {
    var item: RecoveredItem
    @State private var thumb: NSImage?

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05))
                if let t = thumb {
                    Image(nsImage: t).resizable().aspectRatio(contentMode: .fill)
                        .frame(height: 110).clipped().cornerRadius(10)
                } else {
                    Image(systemName: icon).font(.system(size: 30)).foregroundColor(Theme.dim)
                }
                if item.kind == "video" {
                    Image(systemName: "play.circle.fill").font(.system(size: 20)).foregroundColor(.white).shadow(radius: 3).padding(6)
                }
                if item.partial {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 14)).foregroundColor(Theme.warn).padding(6)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(height: 110)
            Text(URL(fileURLWithPath: item.path).deletingPathExtension().lastPathComponent)
                .font(.system(size: 10)).foregroundColor(.white).lineLimit(1).truncationMode(.middle)
            Text(Fmt.size(item.size)).font(.system(size: 10)).foregroundColor(Theme.dim)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .onTapGesture(count: 2) { NSWorkspace.shared.open(URL(fileURLWithPath: item.path)) }
        .contextMenu {
            Button("فتح") { NSWorkspace.shared.open(URL(fileURLWithPath: item.path)) }
            Button("إظهار في المجلد") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)]) }
        }
        .task(id: item.path) { await load() }
    }

    var icon: String {
        switch item.kind { case "video": return "film"; case "audio": return "waveform"; default: return "photo" }
    }

    func load() async {
        let req = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: item.path), size: CGSize(width: 180, height: 120),
                                               scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail)
        if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) {
            thumb = rep.nsImage
        }
    }
}
