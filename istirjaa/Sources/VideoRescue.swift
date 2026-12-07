import Foundation

/// إنقاذ الفيديو: محرك البحث أحياناً يقطع الفيديو أو يخلطه عندما يجد داخله بداية تشبه ملفاً آخر.
/// فيديوهات الكاميرا غالباً مكتوبة متصلة على البطاقة، فنقرأ هيكل الفيديو نفسه (صناديقه وأطوالها)
/// من نفس مكان بدايته على البطاقة/النسخة، فإذا كان الهيكل سليماً ومتصلاً نستخرجه كاملاً بدل نسخة المحرك.
enum VideoRescue {
    static let videoExt: Set<String> = ["mov", "mp4", "m4v", "3gp", "3g2", "insv", "lrv", "m4a"]
    static let knownAtoms: Set<String> = ["ftyp", "moov", "mdat", "free", "skip", "wide", "uuid", "pnot", "meta", "moof", "mfra", "sidx", "styp", "pdin", "junk", "PICT", "prfl", "udta"]

    struct Entry { var name = ""; var size: Int64 = 0; var runs: [(Int64, Int64)] = [] }

    /// يقرأ تقرير المحرك في كل مجلد ناتج ويصلح الفيديوهات. يرجع عدد الفيديوهات التي أُصلحت.
    static func run(source: String, raw: URL, log: (String) -> Void) -> Int {
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: raw, includingPropertiesForKeys: nil) else { return 0 }
        let fd = open(source, O_RDONLY)
        guard fd >= 0 else { log("إنقاذ الفيديو: تعذّر فتح المصدر"); return 0 }
        defer { close(fd) }
        var fixed = 0
        for dir in dirs where dir.hasDirectoryPath {
            let report = dir.appendingPathComponent("report.xml")
            guard let data = try? Data(contentsOf: report) else { continue }
            for e in parse(data) {
                let ext = (e.name as NSString).pathExtension.lowercased()
                guard videoExt.contains(ext), let first = e.runs.first else { continue }
                let start = first.0
                guard let total = walk(fd: fd, start: start), total > 0 else { continue }
                let fragmented = e.runs.count > 1
                if !fragmented && total == e.size { continue }   // نسخة المحرك سليمة أصلاً
                if total > 8 << 30 { continue }
                let target = dir.appendingPathComponent(e.name)
                let tmp = dir.appendingPathComponent(".rescue-" + e.name)
                if extract(fd: fd, start: start, length: total, to: tmp.path) {
                    // نحتفظ بنسخة المحرك احتياطاً باسم مختلف
                    let alt = dir.appendingPathComponent((e.name as NSString).deletingPathExtension + "_alt." + ext)
                    try? fm.moveItem(at: target, to: alt)
                    try? fm.moveItem(at: tmp, to: target)
                    fixed += 1
                    log("أُنقذ فيديو \(e.name): \(e.size) ← \(total) بايت (أجزاء \(e.runs.count))")
                } else { try? fm.removeItem(at: tmp) }
            }
        }
        return fixed
    }

    /// يمشي على الصناديق العليا للفيديو من نقطة البداية ويرجع الطول الكلي إذا كان الهيكل سليماً
    static func walk(fd: Int32, start: Int64) -> Int64? {
        var off: Int64 = 0
        var seen = Set<String>()
        var buf = [UInt8]()
        for _ in 0..<64 {
            buf = readAt(fd, start + off, 16)
            let n = buf.count
            if n < 8 { break }
            var size = Int64(buf[0]) << 24 | Int64(buf[1]) << 16 | Int64(buf[2]) << 8 | Int64(buf[3])
            let type = String(bytes: buf[4..<8], encoding: .ascii) ?? ""
            if !knownAtoms.contains(type) { break }
            if off == 0 && type != "ftyp" { return nil }
            if size == 1 {
                if n < 16 { return nil }
                size = 0
                for i in 8..<16 { size = size << 8 | Int64(buf[i]) }
            } else if size == 0 { return nil }   // حتى نهاية الملف — لا نعرف الطول
            if size < 8 { return nil }
            seen.insert(type)
            off += size
            if seen.contains("moov") && (seen.contains("mdat") || seen.contains("moof")) {
                // تحقق خفيف: هل بعده صندوق معروف؟ إن لا فقد انتهى الملف هنا
                let nb = readAt(fd, start + off, 8)
                if nb.count < 8 { return off }
                let next = String(bytes: nb[4..<8], encoding: .ascii) ?? ""
                if !knownAtoms.contains(next) || next == "ftyp" { return off }
            }
        }
        return (seen.contains("moov") && seen.contains("mdat")) ? off : nil
    }

    /// قراءة بايتات من أي موضع (الجهاز الخام لا يقبل إلا مواضع على حدود القطاع)
    static func readAt(_ fd: Int32, _ pos: Int64, _ count: Int) -> [UInt8] {
        let aStart = pos & ~4095
        let skip = Int(pos - aStart)
        let len = (skip + count + 4095) & ~4095
        let p = UnsafeMutableRawPointer.allocate(byteCount: len, alignment: 4096)
        defer { p.deallocate() }
        let n = pread(fd, p, len, aStart)
        if n <= skip { return [] }
        let use = min(n - skip, count)
        return Array(UnsafeRawBufferPointer(start: p + skip, count: use))
    }

    static func extract(fd: Int32, start: Int64, length: Int64, to path: String) -> Bool {
        let out = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard out >= 0 else { return false }
        defer { close(out) }
        let chunk = 4 << 20
        let buf = UnsafeMutableRawPointer.allocate(byteCount: chunk, alignment: 4096)
        defer { buf.deallocate() }
        var done: Int64 = 0
        while done < length {
            let want = Int(min(Int64(chunk), length - done))
            // القراءة من الجهاز الخام تحتاج حدوداً من مضاعفات القطاع
            let aStart = (start + done) & ~511
            let skip = Int((start + done) - aStart)
            let aLen = (skip + want + 511) & ~511
            if aLen > chunk { // نادر: نقسم
                let n = pread(fd, buf, chunk, aStart)
                if n <= skip { return false }
                let use = min(n - skip, want)
                if write(out, buf + skip, use) != use { return false }
                done += Int64(use); continue
            }
            let n = pread(fd, buf, aLen, aStart)
            if n <= skip { return false }
            let use = min(n - skip, want)
            if write(out, buf + skip, use) != use { return false }
            done += Int64(use)
        }
        return true
    }

    static func parse(_ data: Data) -> [Entry] {
        let d = ReportParser()
        let p = XMLParser(data: data)
        p.delegate = d
        p.parse()
        return d.entries
    }
}

final class ReportParser: NSObject, XMLParserDelegate {
    var entries: [VideoRescue.Entry] = []
    var cur: VideoRescue.Entry?
    var text = ""
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
        text = ""
        if name == "fileobject" { cur = VideoRescue.Entry() }
        if name == "byte_run", let o = a["img_offset"], let l = a["len"], let oo = Int64(o), let ll = Int64(l) { cur?.runs.append((oo, ll)) }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name == "filename" { cur?.name = t }
        if name == "filesize" { cur?.size = Int64(t) ?? 0 }
        if name == "fileobject", let c = cur { entries.append(c); cur = nil }
    }
}
