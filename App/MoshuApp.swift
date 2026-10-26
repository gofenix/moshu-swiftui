import SwiftUI
import MoshuCore

@main struct MoshuApp: App {
    @State private var model: AppModel
    @State private var navigation = AppNavigation()
    init() { _model = State(initialValue: AppModel.bootstrap()) }
    var body: some Scene { WindowGroup { RootView().environment(model).environment(navigation) } }
}

enum Destination: String, CaseIterable, Identifiable {
    case learn = "单词", reading = "阅读", statistics = "图表", books = "词书", settings = "设置"
    var id: String { rawValue }
    var glyph: String {
        switch self { case .learn: "style_outlined"; case .reading: "menu_book_outlined"; case .statistics: "insert_chart_outlined"; case .books: "library_books_outlined"; case .settings: "settings_outlined" }
    }
    var selectedGlyph: String {
        switch self { case .learn: "style"; case .reading: "menu_book"; case .statistics: "insert_chart"; case .books: "library_books"; case .settings: "settings" }
    }
}

enum AppRoute: Hashable { case aiSettings, composer, article }
@MainActor @Observable final class AppNavigation {
    var path: [AppRoute] = []
    var article: Article?
    var readingCandidates: [Word] = []
    var readingSelection: Set<String> = []
    var readingRotation = 0
    func back() { if !path.isEmpty { path.removeLast() } }
    func showArticle(_ value: Article) { article = value; path.append(.article) }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppNavigation.self) private var navigation
    var body: some View {
        @Bindable var navigation = navigation
        NavigationStack(path: $navigation.path) {
            VStack(spacing: 0) {
                ZStack {
                    tab(.learn) { LearnView() }
                    tab(.reading) { ReadingView() }
                    tab(.statistics) { StatisticsView() }
                    tab(.books) { BooksView() }
                    tab(.settings) { SettingsView() }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(spacing: 0) {
                    ForEach(Destination.allCases) { item in
                        let selected = model.destination == item
                        Button { model.destination = item; model.audio.stop() } label: {
                            VStack(spacing: 4) {
                                MIcon(name: selected ? item.selectedGlyph : item.glyph, size: 24)
                                    .foregroundStyle(Theme.ink)
                                    .frame(width: 64, height: 32)
                                    .background(selected ? Theme.primary.opacity(0.12) : .clear, in: Capsule())
                                Text(verbatim: item.rawValue).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.ink)
                            }.frame(maxWidth: .infinity).frame(height: 80)
                        }.buttonStyle(.plain).accessibilityLabel(item.rawValue).accessibilityIdentifier("tab-" + item.id)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }.background(Theme.surface.ignoresSafeArea(edges: .bottom))
            }
            .background(Theme.canvas.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppRoute.self) { route in
                Group {
                    switch route {
                    case .aiSettings: AISettingsView()
                    case .composer: ReadingComposerView()
                    case .article: if let article = navigation.article { ArticleReader(article: article) }
                    }
                }.glassChromeGroup().background(Theme.canvas.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)
            }
        }.tint(Theme.primary).foregroundStyle(Theme.ink)
        .overlay(alignment: .bottom) {
            if let notice = model.notice { Text(verbatim: notice).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.surface).padding(.horizontal, 20).padding(.vertical, 12).background(Theme.ink, in: Capsule()).padding(.horizontal, 24).padding(.bottom, 92).allowsHitTesting(false) }
        }
        .task(id: model.notice) { if model.notice != nil { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { model.notice = nil } } }
        .alert("操作未完成", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("好") { model.error = nil }
        } message: { Text(verbatim: model.error ?? "") }
    }
    private func tab<Content: View>(_ destination: Destination, @ViewBuilder content: () -> Content) -> some View {
        content().glassChromeGroup().offset(x: model.destination == destination ? 0 : UIScreen.main.bounds.width * 2).opacity(model.destination == destination ? 1 : 0).allowsHitTesting(model.destination == destination).accessibilityHidden(model.destination != destination)
    }
}
