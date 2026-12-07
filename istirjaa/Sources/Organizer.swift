import Foundation
import AVFoundation
import ImageIO
import CryptoKit

/// ملف واحد بعد الترتيب
struct RecoveredItem: Codable, Hashable, Identifiable {
    var id: String { path }
    var path: String
    var kind: String        // photo | video | audio | other | thumb
    var size: Int64
    var date: Double?
    var partial: Bool
}

struct OrganizeResult: Codable {
    var photos = 0, videos = 0, audio = 0, others = 0, thumbs = 0, partial = 0, dups = 0
    var totalBytes: Int64 = 0
    var items: [RecoveredItem] = []
    var imagePath: String?
    var deep = false
    var stopped = false
    var bad = 0
}

/// يرتّب ناتج البحث: تصنيف حسب النوع، تسمية بتاريخ التصوير، فصل المصغرات والمكررات والملفات الناقصة.
enum Organizer {
    static let photoExt: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "gif", "bmp", "tif", "tiff", "webp",
        "cr2", "cr3", "crw", "nef", "nrw", "arw", "sr2", "srf", "dng", "raf", "orf", "rw2", "pef", "x3f", "srw", "3fr", "mrw", "kdc", "psd"]
    static let videoExt: Set<String> = ["mp4", "mov", "m4v", "3gp", "3g2", "avi", "mts", "m2ts", "ts", "mkv", "mpg", "mpeg",
        "mxf", "wmv", "flv", "webm", "insv", "lrv", "r3d", "braw", "mod", "tod", "vob", "dv"]
    static let audioExt: Set<String> = ["mp3", "wav", "m4a", "aac", "flac", "ogg", "wma", "amr", "aif", "aiff", "opus", "caf"]
    static let avPlayable: Set<String> = ["mp4", "mov", "m4v", "3gp", "3g2"]

    static func organize(out: URL, progress: @escaping (Double, String) -> Void) async -> OrganizeResult {
        let fm = FileManager.default
        let raw = out.appendingPathComponent(Names.raw)
        let files = listFiles(raw)
        var res = OrganizeResult()
        var seen: [String: Bool] = [:]
        var usedNames = Set<String>()
        var noDateCounter = [String: Int]()

        for (i, f) in files.enumerated() {
            progress(Double(i) / Double(max(files.count, 1)), "ترتيب \(i + 1) من \(files.count)")
            let ext = f.pathExtension.lowercased()
            let size = Int64((try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            if size == 0 { try? fm.removeItem(at: f); continue }

            var kind = "other"
            if photoExt.contains(ext) { kind = "photo" } else if videoExt.contains(ext) { kind = "video" } else if audioExt.contains(ext) { kind = "audio" }

            // المكررات
            if let key = fingerprint(f, size: size) {
                if seen[key] != nil {
                    // نسخ مكررة من ملفات غير الوسائط غالباً بقايا نظام — تُحذف بدل أن تزحم المجلد
                    if kind == "other" { try? fm.removeItem(at: f); continue }
                    res.dups += 1
                    _ = move(f, to: out.appendingPathComponent(Names.dups), base: f.deletingPathExtension().lastPathComponent, ext: ext, used: &usedNames)
                    continue
                }
                seen[key] = true
            }

            var date: Date?
            // نسخة المحرك الأصلية لفيديو أُنقذ: تبقى احتياطاً مع الناقص
            var partial = f.deletingPathExtension().lastPathComponent.hasSuffix("_alt")
            var isThumb = false
            if kind == "photo" {
                let info = imageInfo(f)
                date = info.date
                if !info.valid { partial = true }
                if ["jpg", "jpeg"].contains(ext), size < 60_000, info.maxSide > 0, info.maxSide <= 640 { isThumb = true }
            } else if kind == "video" && avPlayable.contains(ext) {
                let info = await videoInfo(f)
                date = info.date
                if !info.ok { partial = true }
            } else if kind == "audio" && ["m4a", "mp3", "wav", "aac", "caf", "aif", "aiff"].contains(ext) {
                let info = await videoInfo(f)
                date = info.date
            }

            // اسم ومكان جديد
            let label = ["photo": "صورة", "video": "فيديو", "audio": "صوت"][kind] ?? "ملف"
            var folder: URL
            var base: String
            if isThumb {
                kind = "thumb"; res.thumbs += 1
                folder = out.appendingPathComponent(Names.thumbs)
                base = "مصغرة " + (date.map { Fmt.fileStamp.string(from: $0) } ?? String(format: "%05d", i + 1))
            } else {
                let top: String
                switch kind {
                case "photo": top = Names.photos; res.photos += 1
                case "video": top = Names.videos; res.videos += 1
                case "audio": top = Names.audio; res.audio += 1
                default: top = Names.others; res.others += 1
                }
                if partial {
                    res.partial += 1
                    folder = out.appendingPathComponent(Names.partial).appendingPathComponent(top)
                } else if kind == "other" {
                    folder = out.appendingPathComponent(top).appendingPathComponent(ext.isEmpty ? "بدون امتداد" : ext)
                } else {
                    folder = out.appendingPathComponent(top).appendingPathComponent(date.map { Fmt.dayStamp.string(from: $0) } ?? Names.noDate)
                }
                if let d = date {
                    base = "\(label) \(Fmt.fileStamp.string(from: d))"
                } else {
                    let c = (noDateCounter[kind] ?? 0) + 1
                    noDateCounter[kind] = c
                    base = "\(label) " + String(format: "%04d", c)
                }
            }
            if let dest = move(f, to: folder, base: base, ext: ext, used: &usedNames) {
                res.items.append(RecoveredItem(path: dest.path, kind: kind, size: size, date: date?.timeIntervalSince1970, partial: partial))
                res.totalBytes += size
            }
        }
        // حذف مجلد الناتج الخام إن فرغ من الملفات (يبقى السجل)
        let leftovers = (fm.enumerator(atPath: raw.path)?.allObjects as? [String] ?? [])
            .filter { !$0.hasSuffix("report.xml") && !$0.hasSuffix(".log") && $0.contains("/") }
        if leftovers.isEmpty {
            let logs = out.appendingPathComponent(".logs")
            try? fm.createDirectory(at: logs, withIntermediateDirectories: true)
            let all = fm.enumerator(atPath: raw.path)?.allObjects as? [String] ?? []
            for p in all where p.hasSuffix(".log") || p.hasSuffix("report.xml") {
                try? fm.moveItem(atPath: raw.appendingPathComponent(p).path, toPath: logs.appendingPathComponent(p.replacingOccurrences(of: "/", with: "-")).path)
            }
            try? fm.removeItem(at: raw)
        }
        res.items.sort { ($0.date ?? 0) > ($1.date ?? 0) }
        progress(1, "اكتمل الترتيب")
        if let d = try? JSONEncoder().encode(res) { try? d.write(to: out.appendingPathComponent(Names.result)) }
        return res
    }

    static func listFiles(_ raw: URL) -> [URL] {
        var files: [URL] = []
        let all = FileManager.default.enumerator(at: raw, includingPropertiesForKeys: [.isRegularFileKey])?.allObjects as? [URL] ?? []
        for u in all {
            let name = u.lastPathComponent.lowercased()
            if name == "report.xml" || name.hasSuffix(".log") { continue }
            if (try? u.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { files.append(u) }
        }
        return files.sorted { $0.path < $1.path }
    }

    static func move(_ f: URL, to folder: URL, base: String, ext: String, used: inout Set<String>) -> URL? {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var n = 1
        var dest: URL
        repeat {
            let name = (n == 1 ? base : "\(base) (\(n))") + (ext.isEmpty ? "" : ".\(ext)")
            dest = folder.appendingPathComponent(name)
            n += 1
        } while used.contains(dest.path) || fm.fileExists(atPath: dest.path)
        used.insert(dest.path)
        do { try fm.moveItem(at: f, to: dest); return dest } catch { return nil }
    }

    /// بصمة سريعة: الحجم + بداية الملف ونهايته
    static func fingerprint(_ f: URL, size: Int64) -> String? {
        guard let h = try? FileHandle(forReadingFrom: f) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        hasher.update(data: h.readData(ofLength: 65536))
        if size > 131072 {
            try? h.seek(toOffset: UInt64(size - 65536))
            hasher.update(data: h.readData(ofLength: 65536))
        }
        return "\(size)-" + hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func imageInfo(_ f: URL) -> (date: Date?, valid: Bool, maxSide: Int) {
        guard let src = CGImageSourceCreateWithURL(f as CFURL, nil), CGImageSourceGetCount(src) > 0 else { return (nil, false, 0) }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
        let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0
        let h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        var date: Date?
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let s = (exif?[kCGImagePropertyExifDateTimeOriginal] as? String) ?? (tiff?[kCGImagePropertyTIFFDateTime] as? String)
        if let s {
            let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "yyyy:MM:dd HH:mm:ss"
            date = df.date(from: s)
        }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 64]
        let ok = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) != nil
        return (date, ok && (w > 0 || h > 0), max(w, h))
    }

    static func videoInfo(_ f: URL) async -> (date: Date?, ok: Bool) {
        let a = AVURLAsset(url: f)
        var date: Date?
        var ok = false
        do {
            let (dur, playable) = try await a.load(.duration, .isPlayable)
            let secs = CMTimeGetSeconds(dur)
            ok = playable && secs.isFinite && secs > 0
            if let item = try await a.load(.creationDate) { date = try? await item.load(.dateValue) }
        } catch { ok = false }
        if let d = date, d.timeIntervalSince1970 < 946_684_800 { date = nil } // تواريخ كاميرا غير مضبوطة قبل ٢٠٠٠
        return (date, ok)
    }
}
