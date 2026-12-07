import SwiftUI
import AppKit

/// شاشة التقدم: المراحل الأربع مع النسبة والسرعة والوقت المتبقي
struct RunView: View {
    @EnvironmentObject var m: AppModel
    @State private var confirmStop = false

    var stages: [(String, String, String)] {
        var s = [("prepare", "تجهيز البطاقة", "فصلها عن النظام حتى لا يكتب عليها شيء")]
        if m.status.imagePath != nil || (m.makeImage && !m.isDeepJob) {
            s.append(("image", "نسخ البطاقة إلى الماك", "قراءة كل البطاقة مرة واحدة لحمايتها"))
        }
        s.append(("scan", "البحث عن الملفات المحذوفة", "فحص كل جزء من البطاقة عن صور وفيديوهات وأصوات"))
        s.append(("finish", "تسليم الملفات", "تجهيز الملفات للترتيب"))
        return s
    }

    func index(_ stage: String) -> Int { stages.firstIndex { $0.0 == stage } ?? 0 }

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 10)
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 14)
                Circle().trim(from: 0, to: m.status.progress)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.5), value: m.status.progress)
                VStack(spacing: 4) {
                    Text(Fmt.percent(m.status.progress)).font(.system(size: 40, weight: .heavy)).foregroundColor(.white)
                    Text(stages[index(m.status.stage)].1).font(.system(size: 13)).foregroundColor(Theme.dim)
                }
            }
            .frame(width: 210, height: 210)

            HStack(spacing: 14) {
                Stat(title: "ملفات وُجدت", value: "\(m.status.found)", icon: "photo.on.rectangle.angled")
                if m.status.bytesTotal > 0 {
                    Stat(title: "تمت قراءة", value: "\(Fmt.size(m.status.bytesDone)) من \(Fmt.size(m.status.bytesTotal))", icon: "internaldrive")
                }
                if m.status.rate > 0 && m.status.bytesTotal > 0 {
                    let left = Double(m.status.bytesTotal - m.status.bytesDone) / m.status.rate
                    Stat(title: "المتبقي تقريباً", value: Fmt.duration(left), icon: "clock")
                }
                if m.status.bad > 0 {
                    Stat(title: "أجزاء تالفة تُخطّيت", value: "\(m.status.bad)", icon: "exclamationmark.triangle", color: Theme.warn)
                }
            }
            .frame(maxWidth: 760)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(stages.enumerated()), id: \.offset) { i, s in
                    let cur = index(m.status.stage)
                    HStack(spacing: 12) {
                        Image(systemName: i < cur ? "checkmark.circle.fill" : (i == cur ? "circle.dotted.circle" : "circle"))
                            .foregroundColor(i <= cur ? Theme.accent : Theme.dim).font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.1 + (s.0 == "scan" && i == cur && m.status.pass > 0 ? " — الجولة \(m.status.pass + 1)" : ""))
                                .foregroundColor(i <= cur ? .white : Theme.dim).font(.system(size: 13, weight: .semibold))
                            Text(s.2).foregroundColor(Theme.dim).font(.system(size: 11))
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: 520, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))

            if m.stale {
                Banner(icon: "hourglass", color: Theme.warn, text: "لم يصل تحديث منذ فترة — قد تكون البطاقة بطيئة في جزء تالف. انتظر قليلاً، وإن طال الأمر جداً أوقف العملية.")
                    .frame(maxWidth: 620)
            }

            HStack(spacing: 12) {
                SoftButton(title: "إيقاف وترتيب ما وُجد", icon: "stop.circle") { confirmStop = true }
            }
            Text("تقدر تستخدم الماك عادي أثناء العمل. لا تفصل البطاقة حتى ينتهي " + (m.makeImage ? "النسخ." : "البحث."))
                .font(.system(size: 12)).foregroundColor(Theme.dim)
            Spacer(minLength: 10)
        }
        .padding(28)
        .alert("إيقاف الاسترجاع؟", isPresented: $confirmStop) {
            Button("إيقاف", role: .destructive) { m.stop() }
            Button("متابعة", role: .cancel) {}
        } message: {
            Text("الملفات التي وُجدت حتى الآن ستُرتّب وتُحفظ.")
        }
    }
}

struct Stat: View {
    var title: String
    var value: String
    var icon: String
    var color: Color = Theme.accent
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon).foregroundColor(color)
            Text(value).font(.system(size: 15, weight: .bold)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.system(size: 11)).foregroundColor(Theme.dim)
        }
        .padding(.vertical, 14).padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
    }
}

struct OrganizeView: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "square.grid.3x3.square").font(.system(size: 48)).foregroundColor(Theme.accent)
            Text("ترتيب الملفات المسترجعة").font(.system(size: 22, weight: .bold)).foregroundColor(.white)
            Text("تصنيف الصور والفيديو والصوت، تسميتها بتاريخ التصوير، فحص الفيديوهات، وفصل المكرر والناقص")
                .font(.system(size: 13)).foregroundColor(Theme.dim).multilineTextAlignment(.center)
            ProgressView(value: m.organizeProgress).tint(Theme.accent).frame(width: 420)
            Text(m.organizeText).font(.system(size: 12)).foregroundColor(Theme.dim)
        }
        .padding(40)
    }
}

struct FailView: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "xmark.octagon.fill").font(.system(size: 48)).foregroundColor(Theme.danger)
            Text("توقف الاسترجاع").font(.system(size: 22, weight: .bold)).foregroundColor(.white)
            Text(m.errorText).font(.system(size: 14)).foregroundColor(.white).multilineTextAlignment(.center).frame(maxWidth: 620)
            if m.errorCode == "perm" {
                Banner(icon: "lock.shield", color: Theme.warn, text: "افتح الإعدادات ← الخصوصية والأمان ← الوصول الكامل للقرص، فعّل «استرجاع» (أو أضفه بزر +)، ثم أغلق البرنامج وافتحه وابدأ من جديد.")
                    .frame(maxWidth: 620)
            }
            HStack(spacing: 12) {
                if m.errorCode == "perm" { BigButton(title: "افتح إعدادات الإذن", icon: "gearshape") { m.openFullDiskSettings() } }
                SoftButton(title: "رجوع للبداية", icon: "arrow.uturn.backward") { m.backHome() }
                SoftButton(title: "نسخ سجل التشخيص", icon: "doc.on.doc") {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(m.diagnostics(), forType: .string)
                }
                if m.jobDir != nil { SoftButton(title: "افتح المجلد", icon: "folder") { m.openFolder() } }
            }
        }
        .padding(40)
    }
}
