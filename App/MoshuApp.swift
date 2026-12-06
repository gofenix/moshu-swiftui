import SwiftUI
import UIKit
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
        switch self {
        case .learn: "book"
        case .reading: "doc.text"
        case .statistics: "chart.bar"
        case .books: "books.vertical"
        case .settings: "gearshape"
        }
    }
}

enum AppRoute: Hashable { case aiSettings, composer, article }
@MainActor @Observable final class AppNavigation {
    var path: [AppRoute] = []
    var article: Article?
    var readingCandidates: [Word] = []
    var readingSelection: Set<String> = []
    var readingRotation = 0
    var readingPreviewRotation = 0
    func back() { if !path.isEmpty { path.removeLast() } }
    func showArticle(_ value: Article) { article = value; path.append(.article) }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppNavigation.self) private var navigation
    @State private var bookSearch = ""
    @State private var bookCategory = "全部"
    @State private var statisticsMinutes = false
    @State private var statisticsDay = 13
    @State private var keyboardOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Namespace private var tabInk
    private let tabBarHeight: CGFloat = 72

    var body: some View {
        @Bindable var navigation = navigation
        NavigationStack(path: $navigation.path) {
            ZStack(alignment: .bottom) {
                ZStack {
                    let learning = model.destination == .learn
                    LearnView()
                        .offset(x: learning ? 0 : Screen.width * 2)
                        .opacity(learning ? 1 : 0)
                        .allowsHitTesting(learning)
                        .accessibilityHidden(!learning)
                        .padding(.bottom, keyboardOpen ? 0 : tabBarHeight)
                    switch model.destination {
                    case .reading: ReadingView()
                    case .statistics: StatisticsView(minutes: $statisticsMinutes, selectedDay: $statisticsDay)
                    case .books: BooksView(search: $bookSearch, category: $bookCategory)
                    case .settings: SettingsView()
                    case .learn, nil: EmptyView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                tabBar
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                    .opacity(keyboardOpen ? 0 : 1)
                    .allowsHitTesting(!keyboardOpen)
                    .accessibilityHidden(keyboardOpen)
            }
            .glassChromeGroup()
            .paperPage()
            .navigationDestination(for: AppRoute.self) { route in
                Group {
                    switch route {
                    case .aiSettings: AISettingsView()
                    case .composer: ReadingComposerView()
                    case .article: if let article = navigation.article { ArticleReader(article: article) }
                    }
                }.glassChromeGroup().paperPage()
            }
        }.tint(Theme.primary).foregroundStyle(Theme.ink)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
            keyboardOpen = keyboardOccludesBottom(notification)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardOpen = false
        }
        .overlay(alignment: .bottom) {
            if let notice = model.notice { Text(verbatim: notice).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.surface).padding(.horizontal, 20).padding(.vertical, 12).background(Theme.ink, in: Capsule()).padding(.horizontal, 24).padding(.bottom, 92).allowsHitTesting(false) }
        }
        .task(id: model.notice) { if model.notice != nil { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { model.notice = nil } } }
        .alert("操作未完成", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("好") { model.error = nil }
        } message: { Text(verbatim: model.error ?? "") }
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(Destination.allCases) { item in
                let selected = model.destination == item
                Button {
                    Haptics.select()
                    model.destination = item
                    model.audio.stop()
                } label: {
                    VStack(spacing: 4) {
                        let icon = Image(systemName: selected ? item.glyph + ".fill" : item.glyph)
                            .font(.system(size: 24, weight: .regular))
                        Group {
                            if reduceMotion { icon }
                            else { icon.symbolEffect(.bounce, value: selected) }
                        }.frame(width: 44, height: 30)
                        Text(verbatim: item.rawValue).font(.system(size: 10, weight: .medium))
                    }.foregroundStyle(selected ? Theme.primary : Theme.muted)
                        .frame(maxWidth: .infinity).frame(height: tabBarHeight)
                        .background {
                            if selected {
                                Capsule().fill(Theme.ink.opacity(scheme == .dark ? 0.12 : 0.065))
                                    .matchedGeometryEffect(id: "active-tab", in: tabInk)
                                    .padding(.vertical, 6).padding(.horizontal, 2)
                                    .allowsHitTesting(false).accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                }.buttonStyle(ReplicaPressStyle())
                    .accessibilityLabel(item.rawValue).accessibilityIdentifier("tab-" + item.id)
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6)
        .frame(height: tabBarHeight)
        .animation(reduceMotion ? nil : Motion.swap, value: model.destination)
        .chromeSurface(in: Capsule(), interactive: true)
        .padding(.horizontal, 16)
    }

    private func keyboardOccludesBottom(_ notification: Notification) -> Bool {
        guard let endFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive && $0.keyWindow != nil }),
              let window = scene.keyWindow else { return false }

        let screen = notification.object as? UIScreen ?? scene.screen
        guard screen === scene.screen else { return false }
        let frame = window.convert(endFrame, from: screen.coordinateSpace)
        let overlap = window.bounds.intersection(frame)
        return !overlap.isEmpty && overlap.height > 10 && overlap.maxY >= window.bounds.maxY - 10
    }
}

private extension View {
    func paperPage() -> some View {
        background {
            Theme.paper.overlay { PaperFibers() }
                .allowsHitTesting(false).accessibilityHidden(true).ignoresSafeArea()
        }
            .toolbar(.hidden, for: .navigationBar)
    }
}
