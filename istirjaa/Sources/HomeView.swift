import SwiftUI

struct HomeView: View {
    @EnvironmentObject var m: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if m.isTranslocated {
                    Banner(icon: "folder.badge.questionmark", color: Theme.warn,
                           text: "انقل «استرجاع» إلى مجلد التطبيقات ثم افتحه من هناك، حتى يعمل محرك البحث بدون مشاكل.")
                }
                Banner(icon: "exclamationmark.triangle.fill", color: Theme.warn,
                       text: "لا تصوّر ولا تنسخ أي شيء على البطاقة قبل الاسترجاع — أي كتابة جديدة قد تمسح الملفات المحذوفة نهائياً.")

                Text("1 — اختر بطاقة الذاكرة").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                if m.disks.isEmpty {
                    Panel {
                        HStack(spacing: 14) {
                            ProgressView().controlSize(.small)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("بانتظار توصيل البطاقة…").foregroundColor(.white).font(.system(size: 14, weight: .semibold))
                                Text("أدخل البطاقة في القارئ أو في فتحة الماك، وستظهر هنا تلقائياً. إذا طلب الماك تهيئتها اضغط «تجاهل».")
                                    .foregroundColor(Theme.dim).font(.system(size: 12))
                            }
                        }
                    }
                } else {
                    ForEach(m.disks) { d in DiskRow(disk: d, selected: d.id == m.selectedID) { m.selectedID = d.id; m.adjustImageOption() } }
                }

                Text("2 — الإعدادات").font(.system(size: 15, weight: .bold)).foregroundColor(.white).padding(.top, 6)
                Panel {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Image(systemName: "folder.fill").foregroundColor(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("مكان حفظ الملفات المسترجعة").foregroundColor(.white).font(.system(size: 13, weight: .semibold))
                                Text("\u{2066}" + m.outBase.path + "\u{2069}").foregroundColor(Theme.dim).font(.system(size: 11)).lineLimit(1).truncationMode(.middle)
                                Text("المساحة الفارغة: \(Fmt.size(m.freeSpace))").foregroundColor(Theme.dim).font(.system(size: 11))
                            }
                            Spacer()
                            SoftButton(title: "تغيير", icon: "folder.badge.gearshape") { m.chooseFolder() }
                        }
                        Divider().overlay(Color.white.opacity(0.08))
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "externaldrive.badge.checkmark").foregroundColor(Theme.accent).font(.system(size: 18))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("نسخة كاملة من البطاقة أولاً").foregroundColor(.white).font(.system(size: 13, weight: .semibold))
                                Text("يقرأ البطاقة مرة واحدة ويحفظ نسخة منها على الماك، ثم يبحث في النسخة. يحمي البطاقة لو كانت ضعيفة، ويسمح ببحث أعمق لاحقاً بدونها.")
                                    .foregroundColor(Theme.dim).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        OptionRow(isOn: $m.deep, title: "بحث عميق للصور المتقطعة",
                                  detail: "يحاول تركيب الصور المقسّمة على أجزاء متفرقة. أبطأ بكثير — استخدمه إذا كانت النتيجة الأولى ناقصة.")
                        if let w = m.spaceWarning { Banner(icon: "externaldrive.badge.exclamationmark", color: Theme.warn, text: w) }
                    }
                }

                if !m.notice.isEmpty { Banner(icon: "info.circle.fill", color: Theme.danger, text: m.notice) }

                HStack {
                    Spacer()
                    BigButton(title: "ابدأ الاسترجاع", icon: "arrow.counterclockwise.circle.fill") { m.start() }
                        .disabled(m.selected == nil)
                        .opacity(m.selected == nil ? 0.4 : 1)
                    Spacer()
                }.padding(.top, 8)

                Text("بعد الضغط سيطلب الماك كلمة المرور مرة واحدة فقط، ثم يعمل البرنامج وحده حتى النهاية: يحمي البطاقة، ينسخها، يبحث عن الصور والفيديوهات المحذوفة، ويرتّبها بتاريخ التصوير.")
                    .font(.system(size: 12)).foregroundColor(Theme.dim).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
            .padding(28)
        }
    }

    var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "sdcard.fill").font(.system(size: 34)).foregroundColor(Theme.accent)
            VStack(alignment: .leading, spacing: 3) {
                Text("استرجاع").font(.system(size: 28, weight: .heavy)).foregroundColor(.white)
                Text("استعادة الصور والفيديوهات المحذوفة من بطاقات الذاكرة").font(.system(size: 13)).foregroundColor(Theme.dim)
            }
            Spacer()
            SoftButton(title: "تحديث", icon: "arrow.clockwise") { m.refreshDisks() }
        }
    }
}

struct DiskRow: View {
    var disk: CardDisk
    var selected: Bool
    var tap: () -> Void
    var body: some View {
        Button(action: tap) {
            Panel(highlight: selected) {
                HStack(spacing: 14) {
                    Image(systemName: disk.isCardSlot ? "sdcard.fill" : "externaldrive.fill")
                        .font(.system(size: 26)).foregroundColor(selected ? Theme.accent : .white)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(disk.title).font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                        Text("السعة \(Fmt.size(disk.size))" + (disk.name.isEmpty ? "" : " — \(disk.name)"))
                            .font(.system(size: 12)).foregroundColor(Theme.dim)
                    }
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22)).foregroundColor(selected ? Theme.accent : Theme.dim)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct OptionRow: View {
    @Binding var isOn: Bool
    var title: String
    var detail: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Toggle("", isOn: $isOn).toggleStyle(.switch).labelsHidden().tint(Theme.accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundColor(.white).font(.system(size: 13, weight: .semibold))
                Text(detail).foregroundColor(Theme.dim).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct Banner: View {
    var icon: String
    var color: Color
    var text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundColor(color)
            Text(text).font(.system(size: 12, weight: .medium)).foregroundColor(.white).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(color.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(color.opacity(0.4), lineWidth: 1))
    }
}
