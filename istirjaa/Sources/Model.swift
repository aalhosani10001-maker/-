import Foundation
import AppKit
import SwiftUI

enum Screen: Equatable {
    case home, running, organizing, results, failed
}

@MainActor
final class AppModel: ObservableObject {
    @Published var screen: Screen = .home
    @Published var disks: [CardDisk] = []
    @Published var selectedID: String?
    @Published var makeImage = true
    @Published var deep = false
    @Published var outBase: URL
    @Published var status = EngineStatus()
    @Published var organizeProgress = 0.0
    @Published var organizeText = ""
    @Published var result: OrganizeResult?
    @Published var errorText = ""
    @Published var errorCode = ""
    @Published var notice = ""
    @Published var stale = false
    @Published var jobDir: URL?
    var finalDir: URL?

    private var diskTimer: Timer?
    private var pollTimer: Timer?
    private var jobDiskID: String?
    private var jobImage: String?
    var isDeepJob: Bool { jobImage != nil }

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        outBase = home.appendingPathComponent("الملفات المسترجعة")
        if let saved = UserDefaults.standard.string(forKey: "outBase") { outBase = URL(fileURLWithPath: saved) }
        refreshDisks()
        diskTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in if self?.screen == .home { self?.refreshDisks() } }
        }
        resumeIfRunning()
    }

    var selected: CardDisk? { disks.first { $0.id == selectedID } }
    /// مجلد العمل المؤقت: المحرك يعمل بصلاحية المدير، والنظام يمنعه من مجلدات المستندات وسطح المكتب والتنزيلات والأقراص الخارجية،
    /// لذلك يكتب في مجلد مخفي داخل مجلد المستخدم، ثم ينقل التطبيق النتائج للمكان المختار.
    static var workRoot: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".istirjaa-work") }
    var freeSpace: Int64 { min(Disks.freeSpace(at: outBase), Disks.freeSpace(at: FileManager.default.homeDirectoryForCurrentUser)) }
    var isTranslocated: Bool { Bundle.main.bundlePath.contains("/AppTranslocation/") }

    func refreshDisks() {
        let list = Disks.list()
        if list != disks { disks = list }
        if selectedID == nil || !list.contains(where: { $0.id == selectedID }) {
            selectedID = list.count == 1 ? list[0].id : nil
            adjustImageOption()
        }
    }

    /// النسخة الاحتياطية تُفعّل تلقائياً فقط إذا كانت المساحة تكفي لها وللملفات المسترجعة
    func adjustImageOption() {
        guard let d = selected else { return }
        makeImage = true
    }

    var spaceWarning: String? {
        guard let d = selected else { return nil }
        let free = freeSpace
        if makeImage && free < d.size * 2 {
            return "المساحة الفارغة \(Fmt.size(free)) — النسخة الاحتياطية تحتاج \(Fmt.size(d.size)) إضافة لمساحة الملفات المسترجعة. اختر مكاناً فيه مساحة أكبر."
        }
        if !makeImage && free < d.size / 2 {
            return "المساحة الفارغة \(Fmt.size(free)) قد لا تكفي لكل الملفات المسترجعة."
        }
        return nil
    }

    func chooseFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true
        p.prompt = "اختيار"
        p.message = "اختر مكان حفظ الملفات المسترجعة (لا تختر بطاقة الذاكرة نفسها)"
        if p.runModal() == .OK, let u = p.url {
            outBase = u
            UserDefaults.standard.set(u.path, forKey: "outBase")
            adjustImageOption()
        }
    }

    // MARK: التشغيل

    func start() {
        guard let d = selected else { return }
        notice = ""
        // منع الحفظ على البطاقة نفسها
        let outPath = outBase.resolvingSymlinksInPath().path
        for v in d.volumes where outPath.hasPrefix("/Volumes/\(v)") {
            notice = "لا يمكن حفظ الملفات المسترجعة على نفس البطاقة — هذا يمسحها نهائياً. اختر مكاناً على الماك."
            return
        }
        let stamp = Fmt.fileStamp.string(from: Date())
        let dir = outBase.appendingPathComponent("\(d.title) \(stamp)")
        // القراءة عبر أداة النظام الرسمية لفتح الأقراص: تطلب كلمة المرور وتتجاوز منع الخصوصية، والنسخة الاحتياطية إلزامية
        makeImage = true
        launch(dir: dir, args: ["--disk", d.id, "--size", "\(d.size)", "--block", "\(d.blockSize)",
                                "--image", "1", "--authopen", "1", "--deep", deep ? "1" : "0"], asRoot: false)
        jobDiskID = d.id
    }

    /// بحث أعمق في نسخة البطاقة المحفوظة — لا يحتاج البطاقة ولا كلمة مرور
    func deepRescan() {
        guard let img = result?.imagePath, let base = jobDir else { return }
        let dir = base.deletingLastPathComponent().appendingPathComponent(base.lastPathComponent + " بحث عميق")
        launch(dir: dir, args: ["--source", img, "--image", "0", "--deep", "1"], asRoot: false)
    }

    func launch(dir finalTarget: URL, args: [String], asRoot: Bool) {
        let dir = AppModel.workRoot.appendingPathComponent(finalTarget.lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: finalTarget, withIntermediateDirectories: true)
        } catch {
            fail("perm", "تعذّر إنشاء مجلد الحفظ: \(error.localizedDescription)"); return
        }
        finalDir = finalTarget
        UserDefaults.standard.set(finalTarget.path, forKey: "lastFinal")
        let exe = Bundle.main.executablePath ?? CommandLine.arguments[0]
        let photorec = Bundle.main.resourceURL!.appendingPathComponent("bin/photorec").path
        let all = ["--engine", "--out", dir.path, "--uid", "\(getuid())", "--gid", "\(getgid())", "--photorec", photorec] + args
        let statusURL = dir.appendingPathComponent(Names.status)
        try? FileManager.default.removeItem(at: statusURL)
        jobDir = dir
        UserDefaults.standard.set(dir.path, forKey: "lastJob")
        status = EngineStatus(); stale = false
        if let i = args.firstIndex(of: "--source"), i + 1 < args.count { jobImage = args[i + 1] } else { jobImage = nil }
        result = nil

        let log = dir.appendingPathComponent(Names.engineLog).path
        let cmd = ([exe] + all).map(shellQuote).joined(separator: " ")
        if asRoot {
            // نسخة من المحرك داخل مجلد العمل بلا علامة الحجر، ونسجل كل خطوة ورمز خروج المحرك للتشخيص
            let bin = dir.appendingPathComponent(".bin")
            let engineCopy = bin.appendingPathComponent("engine").path
            let prCopy = bin.appendingPathComponent("photorec").path
            var rootArgs = all
            if let i = rootArgs.firstIndex(of: "--photorec") { rootArgs[i + 1] = prCopy }
            let rootCmd = ([engineCopy] + rootArgs).map(shellQuote).joined(separator: " ")
            let L = shellQuote(log)
            let script = """
            #!/bin/bash
            echo "تشغيل: $(date) المستخدم $(id -u)" >> \(L)
            /bin/mkdir -p \(shellQuote(bin.path)) >> \(L) 2>&1
            /bin/cp -f \(shellQuote(exe)) \(shellQuote(engineCopy)) >> \(L) 2>&1
            /bin/cp -f \(shellQuote(photorec)) \(shellQuote(prCopy)) >> \(L) 2>&1
            /usr/bin/xattr -c \(shellQuote(engineCopy)) \(shellQuote(prCopy)) >> \(L) 2>&1
            /bin/chmod 755 \(shellQuote(engineCopy)) \(shellQuote(prCopy)) >> \(L) 2>&1
            ( \(rootCmd) ; echo "رمز خروج المحرك: $?" ) >> \(L) 2>&1 < /dev/null &
            exit 0
            """
            _ = cmd
            let sh = dir.appendingPathComponent(".run.sh")
            try? script.write(to: sh, atomically: true, encoding: .utf8)
            let prompt = "يحتاج «استرجاع» إذنك لقراءة بطاقة الذاكرة مباشرة. البطاقة تُقرأ فقط ولا يُكتب عليها أي شيء."
            let src = "do shell script \"/bin/bash \" & quoted form of \"\(sh.path.replacingOccurrences(of: "\"", with: "\\\""))\" with prompt \"\(prompt)\" with administrator privileges"
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            if let err {
                let code = err[NSAppleScript.errorNumber] as? Int ?? 0
                screen = .home
                notice = code == -128 ? "أُلغي الطلب — البدء يحتاج كلمة مرور الماك." : "تعذّر البدء: \(err[NSAppleScript.errorMessage] ?? "")"
                return
            }
        } else {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            p.arguments = all
            FileManager.default.createFile(atPath: log, contents: nil)
            if let h = FileHandle(forWritingAtPath: log) { p.standardError = h; p.standardOutput = h }
            do { try p.run() } catch { fail("engine", "تعذّر تشغيل البحث: \(error.localizedDescription)"); return }
        }
        screen = .running
        startPolling()
    }

    func resumeIfRunning() {
        guard let path = UserDefaults.standard.string(forKey: "lastJob") else { return }
        let dir = URL(fileURLWithPath: path)
        guard let s = StatusFile.read(dir.appendingPathComponent(Names.status)) else { return }
        jobDir = dir
        finalDir = UserDefaults.standard.string(forKey: "lastFinal").map { URL(fileURLWithPath: $0) }
        if !s.done && Date().timeIntervalSince1970 - s.updated < 30 {
            status = s; screen = .running; startPolling()
        } else if s.done, let d = try? Data(contentsOf: dir.appendingPathComponent(Names.result)),
                  let r = try? JSONDecoder().decode(OrganizeResult.self, from: d) {
            _ = r // النتيجة السابقة متاحة عند الطلب، الشاشة الرئيسية تبقى للبداية
        }
    }

    func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    func poll() {
        guard let dir = jobDir else { return }
        guard let s = StatusFile.read(dir.appendingPathComponent(Names.status)) else {
            // المحرك لم يكتب بعد؛ إن طال الانتظار فهناك مشكلة
            if Date().timeIntervalSince(launchTime(dir)) > 25 {
                fail("engine", "لم يبدأ المحرك. " + engineLogTail())
            }
            return
        }
        status = s
        stale = !s.done && Date().timeIntervalSince1970 - s.updated > 45
        if s.done {
            pollTimer?.invalidate()
            if let e = s.error, !s.stopped {
                if s.errorCode == "cancel" { screen = .home; notice = e; return }
                fail(s.errorCode ?? "engine", e); return
            }
            organize()
        }
    }

    func launchTime(_ dir: URL) -> Date {
        (try? dir.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date()
    }

    func engineLogTail() -> String {
        guard let dir = jobDir, let s = try? String(contentsOf: dir.appendingPathComponent(Names.engineLog), encoding: .utf8) else { return "" }
        return String(s.suffix(600))
    }

    func stop() {
        guard let dir = jobDir else { return }
        FileManager.default.createFile(atPath: dir.appendingPathComponent(Names.stop).path, contents: Data())
    }

    func organize() {
        guard let dir = jobDir else { return }
        screen = .organizing
        organizeProgress = 0
        let s = status
        Task {
            var r = await Organizer.organize(out: dir) { p, t in
                Task { @MainActor in self.organizeProgress = p; self.organizeText = t }
            }
            r.imagePath = s.imagePath ?? (FileManager.default.fileExists(atPath: dir.appendingPathComponent(Names.image).path) ? dir.appendingPathComponent(Names.image).path : nil)
            if r.imagePath == nil { r.imagePath = self.jobImage }
            r.deep = self.jobImage != nil
            r.stopped = s.stopped
            r.bad = s.bad
            // نقل النتائج من مجلد العمل إلى المكان المختار
            if let final = self.finalDir, final.path != dir.path {
                self.organizeText = "نقل الملفات إلى المجلد المختار…"
                let snapshot = r
                r = await Task.detached { AppModel.moveResults(snapshot, from: dir, to: final) }.value
                self.jobDir = final
            }
            let outDir = self.jobDir ?? dir
            if let d = try? JSONEncoder().encode(r) { try? d.write(to: outDir.appendingPathComponent(Names.result)) }
            self.result = r
            self.screen = .results
            NSApp.requestUserAttention(.informationalRequest)
        }
    }

    nonisolated static func moveResults(_ res: OrganizeResult, from src: URL, to dst: URL) -> OrganizeResult {
        let fm = FileManager.default
        var r = res
        let items = (try? fm.contentsOfDirectory(atPath: src.path)) ?? []
        for name in items where name != Names.raw && name != Names.stop && name != Names.status {
            let from = src.appendingPathComponent(name), to = dst.appendingPathComponent(name)
            if fm.fileExists(atPath: to.path) { continue }
            do { try fm.moveItem(at: from, to: to) } catch { continue }
        }
        let a = src.path + "/", b = dst.path + "/"
        r.items = r.items.map { var x = $0; if x.path.hasPrefix(a) { x.path = b + x.path.dropFirst(a.count) }; return x }
        if let p = r.imagePath, p.hasPrefix(a) { r.imagePath = b + p.dropFirst(a.count) }
        try? fm.copyItem(at: src.appendingPathComponent(Names.status), to: dst.appendingPathComponent(Names.status))
        try? fm.removeItem(at: src)
        return r
    }

    func fail(_ code: String, _ text: String) {
        pollTimer?.invalidate()
        errorCode = code; errorText = text
        screen = .failed
    }

    func openFolder() { if let d = jobDir { NSWorkspace.shared.open(d) } }

    func deleteImage() {
        guard let p = result?.imagePath else { return }
        try? FileManager.default.trashItem(at: URL(fileURLWithPath: p), resultingItemURL: nil)
        result?.imagePath = nil
    }

    func openFullDiskSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }

    func diagnostics() -> String {
        var t = "استرجاع \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "")\n"
        t += "النظام: \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
        if let s = try? JSONEncoder().encode(status) { t += String(decoding: s, as: UTF8.self) + "\n" }
        t += engineLogTail()
        return t
    }

    func backHome() {
        pollTimer?.invalidate()
        screen = .home
        refreshDisks()
    }
}
