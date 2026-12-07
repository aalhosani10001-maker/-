import SwiftUI
import AppKit

/// نقطة البداية: نفس الملف يعمل كتطبيق، أو كمحرك (--engine)، أو كأداة ترتيب للاختبار (--organize)
@main
enum Entry {
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--engine") {
            exit(Engine.main(Array(args.dropFirst())))
        }
        if let i = args.firstIndex(of: "--organize"), i + 1 < args.count {
            let dir = URL(fileURLWithPath: args[i + 1])
            let sem = DispatchSemaphore(value: 0)
            Task.detached {
                let r = await Organizer.organize(out: dir) { _, _ in }
                print("photos=\(r.photos) videos=\(r.videos) audio=\(r.audio) others=\(r.others) thumbs=\(r.thumbs) partial=\(r.partial) dups=\(r.dups)")
                sem.signal()
            }
            sem.wait()
            exit(0)
        }
        IstirjaaApp.main()
    }
}

struct IstirjaaApp: App {
    @StateObject private var model = AppModel()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup("استرجاع") {
            RootView()
                .environmentObject(model)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
                .frame(minWidth: 920, minHeight: 660)
        }
        .windowResizability(.contentMinSize)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct RootView: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            switch m.screen {
            case .home: HomeView()
            case .running: RunView()
            case .organizing: OrganizeView()
            case .results: ResultsView()
            case .failed: FailView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: m.screen)
    }
}

enum Theme {
    static let bgTop = Color(red: 0.07, green: 0.09, blue: 0.13)
    static let bgBottom = Color(red: 0.04, green: 0.05, blue: 0.08)
    static let card = Color.white.opacity(0.06)
    static let cardHi = Color.white.opacity(0.11)
    static let accent = Color(red: 0.25, green: 0.78, blue: 0.62)
    static let warn = Color(red: 0.98, green: 0.72, blue: 0.25)
    static let danger = Color(red: 0.95, green: 0.38, blue: 0.38)
    static let dim = Color.white.opacity(0.6)
}

struct Panel<Content: View>: View {
    var highlight = false
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(highlight ? Theme.cardHi : Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(highlight ? Theme.accent : Color.white.opacity(0.08), lineWidth: highlight ? 2 : 1))
    }
}

struct BigButton: View {
    var title: String
    var icon: String
    var color: Color = Theme.accent
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                Text(title).font(.system(size: 16, weight: .bold))
            }
            .foregroundColor(.black)
            .padding(.horizontal, 26).padding(.vertical, 13)
            .background(Capsule().fill(color))
        }
        .buttonStyle(.plain)
    }
}

struct SoftButton: View {
    var title: String
    var icon: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { Image(systemName: icon); Text(title) }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(Capsule().fill(Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
    }
}
