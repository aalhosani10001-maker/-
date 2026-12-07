import Foundation

/// محرك الاسترجاع — يعمل كعملية مستقلة (بصلاحية المدير عند القراءة من البطاقة مباشرة).
/// المراحل: تجهيز البطاقة ← نسخة كاملة منها (حماية) ← البحث عن الملفات بمحرك فوتوريك ← تسليم الملكية للمستخدم.
/// لا يكتب أي شيء على البطاقة إطلاقاً: يفتحها للقراءة فقط.
final class Engine {
    let opts: [String: String]
    let out: URL
    let statusURL: URL
    let stopURL: URL
    var st = EngineStatus()
    var lastWrite = Date.distantPast
    var photorec: Process?

    init(_ opts: [String: String]) {
        self.opts = opts
        out = URL(fileURLWithPath: opts["out"] ?? FileManager.default.currentDirectoryPath)
        statusURL = out.appendingPathComponent(Names.status)
        stopURL = out.appendingPathComponent(Names.stop)
    }

    static func main(_ args: [String]) -> Int32 {
        FileHandle.standardError.write("المحرك بدأ (المستخدم \(getuid()))\n".data(using: .utf8)!)
        var o: [String: String] = [:]
        var i = 0
        while i < args.count {
            if args[i].hasPrefix("--"), i + 1 < args.count, !args[i + 1].hasPrefix("--") {
                o[String(args[i].dropFirst(2))] = args[i + 1]; i += 2
            } else { o[String(args[i].dropFirst(2))] = "1"; i += 1 }
        }
        signal(SIGPIPE, SIG_IGN)
        let e = Engine(o)
        return e.run()
    }

    func log(_ s: String) {
        let line = "[\(Fmt.fileStamp.string(from: Date()))] \(s)\n"
        FileHandle.standardError.write(line.data(using: .utf8)!)
    }

    func save(force: Bool = false) {
        if !force && Date().timeIntervalSince(lastWrite) < 0.4 { return }
        lastWrite = Date()
        StatusFile.write(st, to: statusURL)
    }

    var stopRequested: Bool { FileManager.default.fileExists(atPath: stopURL.path) }

    func fail(_ code: String, _ msg: String) -> Int32 {
        log("خطأ: \(msg)")
        st.error = msg; st.errorCode = code; st.done = true
        giveOwnership()
        save(force: true)
        return 1
    }

    func run() -> Int32 {
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: stopURL)
        st.stage = "prepare"; save(force: true)
        log("بدء المحرك: \(opts)")

        // المصدر: بطاقة (diskN) أو ملف نسخة موجود
        var source: String
        let blockSize = Int(opts["block"] ?? "512") ?? 512
        if let disk = opts["disk"], !disk.isEmpty {
            let r = runTool("/usr/sbin/diskutil", ["unmountDisk", "force", "/dev/\(disk)"])
            log("فصل البطاقة: \(r.code) \(r.out.trimmingCharacters(in: .whitespacesAndNewlines))")
            source = "/dev/r\(disk)"
        } else if let file = opts["source"] {
            source = file
        } else { return fail("engine", "لم يُحدد مصدر") }

        var total = Int64(opts["size"] ?? "0") ?? 0
        if total <= 0, let a = try? FileManager.default.attributesOfItem(atPath: source),
           let s = a[.size] as? NSNumber { total = s.int64Value }

        let useAuthopen = opts["authopen"] == "1" && opts["disk"] != nil
        // تأكد من إمكانية القراءة قبل أي شيء (بأداة النظام الرسمية لا نحتاج هذا الفحص)
        let probe = useAuthopen ? open("/dev/null", O_RDONLY) : open(source, O_RDONLY)
        if probe < 0 {
            let e = errno
            if e == EPERM || e == EACCES {
                return fail("perm", "النظام منع قراءة البطاقة (\(e)). يحتاج التطبيق إذن الوصول الكامل للقرص.")
            }
            return fail("missing", "تعذّر فتح البطاقة — تأكد أنها ما زالت موصولة (\(e)).")
        }
        close(probe)

        // ١) نسخة كاملة من البطاقة
        if opts["image"] == "1" {
            let img = out.appendingPathComponent(Names.image)
            st.stage = "image"; st.imagePath = img.path; st.bytesTotal = total; save(force: true)
            let err = useAuthopen ? makeImageAuthopen(device: source, to: img.path, total: total)
                                  : makeImage(from: source, to: img.path, total: total, block: blockSize)
            if let err {
                return fail(err.0, err.1)
            }
            chown(img.path, uid, gid)
            if stopRequested { return finishStopped() }
            source = img.path
        }

        // ٢) البحث عن الملفات المحذوفة
        st.stage = "scan"; st.progress = 0; st.bytesDone = 0; st.rate = 0; save(force: true)
        if let err = scan(source: source) { return fail(err.0, err.1) }
        if stopRequested { return finishStopped() }

        // إنقاذ الفيديوهات التي خلطها المحرك
        st.stage = "finish"; st.progress = 0.5; save(force: true)
        let fixed = VideoRescue.run(source: source, raw: out.appendingPathComponent(Names.raw), log: log)
        log("فيديوهات أُنقذت: \(fixed)")

        // ٣) الإنهاء
        st.stage = "finish"; st.progress = 1; save(force: true)
        giveOwnership()
        st.done = true; save(force: true)
        log("انتهى: \(st.found) ملف")
        return 0
    }

    func finishStopped() -> Int32 {
        giveOwnership()
        st.stopped = true; st.done = true; save(force: true)
        log("أُوقف بطلب المستخدم")
        return 0
    }

    var uid: uid_t { uid_t(opts["uid"] ?? "") ?? getuid() }
    var gid: gid_t { gid_t(opts["gid"] ?? "") ?? getgid() }

    func giveOwnership() {
        guard getuid() == 0 else { return }
        runTool("/usr/sbin/chown", ["-R", "\(uid):\(gid)", out.path])
    }

    // MARK: النسخة الكاملة

    /// تقرأ البطاقة كتلة كتلة؛ عند خطأ قراءة تنزل لقراءة قطاع قطاع وتملأ التالف بأصفار وتكمل.
    func makeImage(from src: String, to dst: String, total: Int64, block: Int) -> (String, String)? {
        let fd = open(src, O_RDONLY)
        guard fd >= 0 else { return ("missing", "تعذّر فتح البطاقة للنسخ (\(errno)).") }
        defer { close(fd) }
        let ofd = open(dst, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard ofd >= 0 else { return ("space", "تعذّر إنشاء ملف النسخة في المجلد المختار (\(errno)).") }
        defer { close(ofd) }

        let chunk = 4 << 20
        let buf = UnsafeMutableRawPointer.allocate(byteCount: chunk, alignment: 4096)
        let zero = UnsafeMutableRawPointer.allocate(byteCount: max(block, 4096), alignment: 4096)
        memset(zero, 0, max(block, 4096))
        defer { buf.deallocate(); zero.deallocate() }

        var off: Int64 = 0
        let t0 = Date()
        var consecutiveFails = 0
        while total <= 0 || off < total {
            if stopRequested { return nil }
            let want = total > 0 ? Int(min(Int64(chunk), total - off)) : chunk
            let n = pread(fd, buf, want, off)
            if n > 0 {
                if pwrite(ofd, buf, n, off) != n { return ("space", "امتلأت المساحة أثناء نسخ البطاقة. اختر مكاناً فيه مساحة أكبر، أو ألغِ خيار النسخة.") }
                off += Int64(n)
                consecutiveFails = 0
                if n < want && total <= 0 { break }
            } else if n == 0 {
                break
            } else {
                let e = errno
                if e == ENXIO || e == ENODEV || e == ENOENT { return ("missing", "انفصلت البطاقة أثناء النسخ. أعد توصيلها وابدأ من جديد.") }
                // قراءة قطاع قطاع داخل هذه الكتلة
                var sub: Int64 = 0
                let sector = buf
                while sub < Int64(want) {
                    if stopRequested { return nil }
                    let r = pread(fd, sector, block, off + sub)
                    if r == block {
                        _ = pwrite(ofd, sector, block, off + sub)
                        consecutiveFails = 0
                    } else {
                        _ = pwrite(ofd, zero, block, off + sub)
                        st.bad += 1; consecutiveFails += 1
                        if errno == ENXIO || errno == ENODEV { return ("missing", "انفصلت البطاقة أثناء النسخ.") }
                        // منطقة تالفة كبيرة: نتخطّى بقية الكتلة لنكمل بسرعة
                        if consecutiveFails > 256 {
                            let rest = Int64(want) - sub - Int64(block)
                            if rest > 0 { st.bad += Int(rest / Int64(block)) }
                            log("منطقة تالفة عند \(off + sub) — تخطّي \(rest) بايت")
                            break
                        }
                    }
                    sub += Int64(block)
                    save()
                }
                off += Int64(want)
            }
            st.bytesDone = off
            let el = Date().timeIntervalSince(t0)
            st.rate = el > 0.5 ? Double(off) / el : 0
            st.progress = total > 0 ? Double(off) / Double(total) : 0
            save()
        }
        if total > 0 && off < total { ftruncate(ofd, off_t(total)) }
        fsync(ofd)
        st.progress = 1; st.bytesDone = max(off, total); save(force: true)
        log("اكتمل النسخ: \(off) بايت، قطاعات تالفة: \(st.bad)")
        return nil
    }

    /// قراءة البطاقة عبر أداة النظام الرسمية لفتح الأقراص (تطلب كلمة المرور بنفسها وتتجاوز منع الخصوصية)
    func makeImageAuthopen(device: String, to dst: String, total: Int64) -> (String, String)? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/libexec/authopen")
        p.arguments = [device]
        let outPipe = Pipe(), errPipe = Pipe()
        p.standardOutput = outPipe; p.standardError = errPipe; p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return ("engine", "تعذّر تشغيل أداة فتح القرص: \(error.localizedDescription)") }
        log("قراءة البطاقة بأداة النظام: \(device)")
        let ofd = open(dst, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard ofd >= 0 else { p.terminate(); return ("space", "تعذّر إنشاء ملف النسخة (\(errno)).") }
        defer { close(ofd) }
        let rfd = outPipe.fileHandleForReading.fileDescriptor
        let chunk = 4 << 20
        let buf = UnsafeMutableRawPointer.allocate(byteCount: chunk, alignment: 4096)
        defer { buf.deallocate() }
        var off: Int64 = 0
        let t0 = Date()
        while true {
            if stopRequested { p.terminate(); break }
            let n = read(rfd, buf, chunk)
            if n < 0 { if errno == EINTR { continue }; break }
            if n == 0 { break }
            var w = 0
            while w < n {
                let r = write(ofd, buf + w, n - w)
                if r <= 0 { p.terminate(); return ("space", "امتلأت المساحة أثناء نسخ البطاقة.") }
                w += r
            }
            off += Int64(n)
            st.bytesDone = off
            let el = Date().timeIntervalSince(t0)
            st.rate = el > 0.5 ? Double(off) / el : 0
            st.progress = total > 0 ? Double(off) / Double(total) : 0
            save()
        }
        p.waitUntilExit()
        let errText = String(decoding: errPipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        log("انتهت القراءة: \(off) من \(total) بايت، رمز \(p.terminationStatus) \(errText)")
        if stopRequested { return nil }
        if off == 0 {
            if p.terminationStatus != 0 && errText.isEmpty {
                return ("cancel", "أُلغي طلب الإذن أو رُفض — البدء يحتاج كلمة مرور الماك.")
            }
            return ("perm", "تعذّرت قراءة البطاقة: \(errText.isEmpty ? "رمز \(p.terminationStatus)" : errText)")
        }
        if total > 0 && off < total {
            // توقفت القراءة قبل النهاية (غالباً جزء تالف): نكمل بما قُرئ
            st.bad += Int((total - off) / 512)
            ftruncate(ofd, off_t(total))
            log("قراءة ناقصة — يكمل البحث بما قُرئ")
        }
        fsync(ofd)
        st.progress = 1; st.bytesDone = max(off, total); save(force: true)
        return nil
    }

    // MARK: البحث

    func scan(source: String) -> (String, String)? {
        // نسخ المحرك المرفق إلى مكان مؤقت بلا علامة الحجر حتى يسمح النظام بتشغيله
        guard let bundled = opts["photorec"], FileManager.default.fileExists(atPath: bundled) else {
            return ("engine", "محرك البحث غير موجود داخل التطبيق.")
        }
        let binDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("istirjaa-bin-\(getuid())")
        try? FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        let bin = binDir.appendingPathComponent("photorec")
        try? FileManager.default.removeItem(at: bin)
        do { try FileManager.default.copyItem(atPath: bundled, toPath: bin.path) } catch {
            return ("engine", "تعذّر تجهيز محرك البحث: \(error.localizedDescription)")
        }
        runTool("/usr/bin/xattr", ["-c", bin.path])
        chmod(bin.path, 0o755)

        let raw = out.appendingPathComponent(Names.raw)
        try? FileManager.default.createDirectory(at: raw, withIntermediateDirectories: true)
        let deep = opts["deep"] == "1"
        let cmd = "partition_none,options,keep_corrupted_file,\(deep ? "paranoid_bf," : "")fileopt,everything,enable,fat,disable,dovecot,disable,wholespace,search"

        let p = Process()
        p.executableURL = bin
        p.arguments = ["/log", "/d", raw.appendingPathComponent("f").path, "/cmd", source, cmd]
        p.currentDirectoryURL = raw
        var env = ProcessInfo.processInfo.environment
        env["TERM"] = "xterm-256color"; env["LINES"] = "40"; env["COLUMNS"] = "120"
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe

        let lock = NSLock()
        var tail = ""
        var lastPass = -1
        let sectorRx = try! NSRegularExpression(pattern: "Pass ([0-9]+) - Reading sector +([0-9]+)/([0-9]+)")
        let foundRx = try! NSRegularExpression(pattern: "([0-9]+) files? found")
        pipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { return }
            lock.lock(); defer { lock.unlock() }
            var s = String(decoding: d, as: UTF8.self)
            s = s.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: " ", options: .regularExpression)
            tail = String((tail + s).suffix(4000))
            let ns = tail as NSString
            let r = NSRange(location: 0, length: ns.length)
            if let m = sectorRx.matches(in: tail, range: r).last {
                let pass = Int(ns.substring(with: m.range(at: 1))) ?? 0
                let cur = Double(ns.substring(with: m.range(at: 2))) ?? 0
                let all = Double(ns.substring(with: m.range(at: 3))) ?? 0
                if pass != lastPass { lastPass = pass }
                self.st.pass = pass
                self.st.progress = all > 0 ? cur / all : 0
                self.st.bytesDone = Int64(cur * 512)
                self.st.bytesTotal = Int64(all * 512)
            }
            if let m = foundRx.matches(in: tail, range: r).last {
                self.st.found = max(self.st.found, Int(ns.substring(with: m.range(at: 1))) ?? 0)
            }
            self.save()
        }

        log("تشغيل البحث: \(source) \(cmd)")
        do { try p.run() } catch { return ("engine", "تعذّر تشغيل محرك البحث: \(error.localizedDescription)") }
        photorec = p
        let t0 = Date()
        while p.isRunning {
            usleep(300_000)
            lock.lock()
            if stopRequested { p.terminate() }
            let el = Date().timeIntervalSince(t0)
            if el > 2 { st.rate = Double(st.bytesDone) / el }
            save()
            lock.unlock()
        }
        pipe.fileHandleForReading.readabilityHandler = nil
        st.found = max(st.found, countFiles(raw))
        log("انتهى البحث برمز \(p.terminationStatus)، الملفات: \(st.found)")
        if p.terminationStatus != 0 && !stopRequested && st.found == 0 {
            let last = tail.suffix(300).trimmingCharacters(in: .whitespacesAndNewlines)
            return ("engine", "توقف محرك البحث بشكل غير متوقع (\(p.terminationStatus)). \(last)")
        }
        return nil
    }

    func countFiles(_ dir: URL) -> Int {
        var n = 0
        if let e = FileManager.default.enumerator(atPath: dir.path) {
            while let f = e.nextObject() as? String {
                if !f.hasSuffix("report.xml") && !f.hasSuffix(".log") && f.contains("/") { n += 1 }
            }
        }
        return n
    }
}
