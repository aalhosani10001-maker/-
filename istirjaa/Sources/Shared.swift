import Foundation

/// حالة المحرك — يكتبها المحرك (بصلاحية المدير) في ملف، ويقرؤها التطبيق كل نصف ثانية.
struct EngineStatus: Codable {
    var stage = "prepare"          // prepare | image | scan | finish
    var progress = 0.0             // 0...1 للمرحلة الحالية
    var pass = 0                   // دورة البحث الحالية
    var bytesDone: Int64 = 0
    var bytesTotal: Int64 = 0
    var rate = 0.0                 // بايت في الثانية
    var found = 0                  // عدد الملفات التي وُجدت حتى الآن
    var bad = 0                    // عدد القطاعات التالفة التي تعذّرت قراءتها
    var imagePath: String?
    var error: String?
    var errorCode: String?         // perm | missing | space | engine | stopped
    var done = false
    var stopped = false
    var started = Date().timeIntervalSince1970
    var updated = Date().timeIntervalSince1970
}

/// أسماء الملفات والمجلدات داخل مجلد الاسترجاع
enum Names {
    static let status = ".status.json"
    static let stop = ".stop"
    static let engineLog = ".engine.log"
    static let raw = ".raw-recup"
    static let result = ".result.json"
    static let image = "نسخة البطاقة.img"
    static let photos = "الصور"
    static let videos = "الفيديو"
    static let audio = "الصوت"
    static let others = "ملفات أخرى"
    static let thumbs = "صور مصغرة من الكاميرا"
    static let partial = "قد تكون ناقصة"
    static let dups = "مكررات"
    static let noDate = "بدون تاريخ"
}

enum Fmt {
    /// الحجم بالعربي بأرقام عادية
    static func size(_ b: Int64) -> String {
        let d = Double(b)
        if d >= 1e12 { return String(format: "%.2f تيرابايت", d / 1e12) }
        if d >= 1e9 { return String(format: "%.1f غيغابايت", d / 1e9) }
        if d >= 1e6 { return String(format: "%.1f ميغابايت", d / 1e6) }
        if d >= 1e3 { return String(format: "%.0f كيلوبايت", d / 1e3) }
        return "\(b) بايت"
    }

    static func duration(_ s: Double) -> String {
        guard s.isFinite, s > 0 else { return "—" }
        let m = Int(s / 60), h = m / 60
        if h > 0 { return "\(h) ساعة و\(m % 60) دقيقة" }
        if m > 0 { return "\(m) دقيقة" }
        return "أقل من دقيقة"
    }

    static func percent(_ p: Double) -> String { "\(Int((max(0, min(1, p)) * 100).rounded()))٪" }

    static let fileStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return f
    }()

    static let dayStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}

/// قراءة وكتابة ملف الحالة بأمان
enum StatusFile {
    static func read(_ url: URL) -> EngineStatus? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(EngineStatus.self, from: d)
    }

    static func write(_ s: EngineStatus, to url: URL) {
        var s = s
        s.updated = Date().timeIntervalSince1970
        guard let d = try? JSONEncoder().encode(s) else { return }
        try? d.write(to: url, options: .atomic)
        chmod(url.path, 0o644)
    }
}

/// تشغيل أمر وإرجاع مخرجاته
@discardableResult
func runTool(_ path: String, _ args: [String]) -> (code: Int32, out: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = pipe
    p.standardInput = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, "\(error)") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus, String(decoding: data, as: UTF8.self))
}

/// تهريب نص لاستخدامه داخل أمر الطرفية
func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
