import SwiftUI
import MoshuCore

@main struct MoshuApp: App {
    @State private var model: AppModel
    init() { _model = State(initialValue: AppModel.bootstrap()) }
    var body: some Scene { WindowGroup { RootView().environment(model) } }
}

enum Destination: String, CaseIterable, Identifiable {
    case learn = "单词", reading = "阅读", statistics = "图表", books = "词书", settings = "设置"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .learn: "character.book.closed"
        case .reading: "doc.text"
        case .statistics: "chart.bar.xaxis"
        case .books: "books.vertical"
        case .settings: "gearshape"
        }
    }
}

enum Theme {
    static let paper = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 24/255, green: 23/255, blue: 20/255, alpha: 1) : UIColor(red: 244/255, green: 240/255, blue: 231/255, alpha: 1) })
    static let surface = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 34/255, green: 32/255, blue: 28/255, alpha: 1) : UIColor(red: 251/255, green: 249/255, blue: 243/255, alpha: 1) })
    static let accent = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 196/255, green: 176/255, blue: 137/255, alpha: 1) : UIColor(red: 128/255, green: 106/255, blue: 70/255, alpha: 1) })
    static let sage = Color(red: 101/255, green: 119/255, blue: 95/255)
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        TabView(selection: Binding(get: { model.destination ?? .learn }, set: { model.destination = $0; model.audio.stop() })) {
            NavigationStack { LearnView() }.tabItem { Label("单词", systemImage: Destination.learn.icon) }.tag(Destination.learn)
            NavigationStack { ReadingView() }.tabItem { Label("阅读", systemImage: Destination.reading.icon) }.tag(Destination.reading)
            NavigationStack { StatisticsView() }.tabItem { Label("图表", systemImage: Destination.statistics.icon) }.tag(Destination.statistics)
            NavigationStack { BooksView() }.tabItem { Label("词书", systemImage: Destination.books.icon) }.tag(Destination.books)
            NavigationStack { SettingsView() }.tabItem { Label("设置", systemImage: Destination.settings.icon) }.tag(Destination.settings)
        }
        .tint(Theme.accent)
        .toolbarBackground(Theme.paper, for: .tabBar)
        .alert("操作未完成", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("好") { model.error = nil }
        } message: { Text(model.error ?? "") }
        .safeAreaInset(edge: .top) {
            if let notice = model.notice {
                HStack { Text(notice).font(.caption); Spacer(); Button("关闭") { model.notice = nil } }.padding(10).background(Theme.surface)
            }
        }
    }
}

struct WordDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let word: Word
    @State private var removing = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(word.word).font(.largeTitle.bold()).textSelection(.enabled)
                    if !word.phonetic.isEmpty { Text(word.phonetic).foregroundStyle(.secondary) }
                    Text(word.translation).textSelection(.enabled)
                    if !word.exampleEn.isEmpty { Text(word.exampleEn); Text(word.exampleCn).foregroundStyle(.secondary) }
                    Button("播放词音", systemImage: "speaker.wave.2") { model.speak(word) }
                    Button("系统朗读") { model.speak(word, system: true) }
                }
                if let r = model.state.reviews[word.id] {
                    Section("学习进度") {
                        LabeledContent("掌握程度", value: r.mastery)
                        LabeledContent("复习间隔", value: "\(r.interval) 天")
                        if let due = r.dueAt { LabeledContent("下次复习", value: due.formatted(date: .abbreviated, time: .shortened)) }
                    }
                }
                Section {
                    Button(model.state.favorites.contains(word.id) ? "取消收藏" : "收藏", systemImage: "star") { model.favorite(word.id) }
                    Button(model.state.removed.contains(word.id) ? "已移出学习" : "移出学习", role: .destructive) { removing = true }.disabled(model.state.removed.contains(word.id))
                }
            }
            .scrollContentBackground(.hidden).background(Theme.paper)
            .navigationTitle("单词详情").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .confirmationDialog("将此词移出学习队列？", isPresented: $removing) {
                Button("移出", role: .destructive) { model.remove(word.id); dismiss() }
            } message: { Text("学习记录保留；清理学习数据会同时清除移出列表。") }
        }
    }
}

extension View {
    func paperScreen() -> some View { scrollContentBackground(.hidden).background(Theme.paper) }
    func paperCard() -> some View { padding(20).frame(maxWidth: .infinity, alignment: .leading).background(Theme.surface, in: RoundedRectangle(cornerRadius: 20)) }
}
