import SwiftUI
import MoshuCore

struct ReadingView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: Set<String> = []
    @State private var article: Article?
    @State private var generating = false
    @State private var request: Task<Void, Never>?
    @State private var requestID = UUID()
    @State private var message: String?
    @State private var rotation = 0
    private var candidates: [Word] {
        Array(model.learned.sorted {
            let a = model.state.reviews[$0.id]!, b = model.state.reviews[$1.id]!
            let ad = (a.dueAt ?? .distantFuture) <= Date(), bd = (b.dueAt ?? .distantFuture) <= Date()
            if ad != bd { return ad }
            return (a.lastReviewedAt ?? .distantPast) > (b.lastReviewedAt ?? .distantPast)
        }.prefix(24))
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack { Text("用学过的词，读一篇故事").font(.headline); Spacer(); Text("\(selected.count)/10").font(.caption).foregroundStyle(.secondary) }
                    if candidates.count < 3 {
                        Text("先学习至少 3 个词，再来生成阅读。").foregroundStyle(.secondary).padding(.vertical)
                        Button("去学习") { model.destination = .learn }.buttonStyle(.bordered)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], alignment: .leading, spacing: 10) {
                            ForEach(candidates) { word in
                                Button {
                                    if selected.contains(word.id) { selected.remove(word.id) }
                                    else if selected.count < 10 { selected.insert(word.id) }
                                } label: {
                                    HStack(spacing: 6) { Image(systemName: selected.contains(word.id) ? "checkmark.circle.fill" : "circle"); Text(word.word).lineLimit(1) }
                                        .font(.subheadline).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(selected.contains(word.id) ? Theme.accent.opacity(0.12) : Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                }.buttonStyle(.plain).disabled(generating).accessibilityLabel("选择词：\(word.word)")
                            }
                        }
                        HStack {
                            Button("换一批") { rotate() }.disabled(generating)
                            Spacer()
                            Button(generating ? "正在生成…" : "生成阅读", systemImage: "sparkles") { generate() }
                                .buttonStyle(.borderedProminent).disabled(generating || selected.count < 3 || !model.aiConfigured)
                                .accessibilityIdentifier("generate-reading")
                        }.padding(.top, 8)
                        if generating { HStack { ProgressView(); Button("取消") { cancel() } } }
                    }
                    if !model.aiConfigured {
                        Button("先配置自己的 AI 服务") { model.destination = .settings }.font(.subheadline)
                        Text("模型费用由服务商收取。").font(.caption).foregroundStyle(.secondary)
                    }
                    if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
                }.paperCard()
                HStack { Text("阅读书架").font(.title2.bold()); Spacer(); Text("\(model.state.articles.count)/20 篇").font(.caption).foregroundStyle(.secondary) }
                if model.state.articles.isEmpty { ContentUnavailableView("还没有保存的阅读", systemImage: "doc.text", description: Text("生成的文章会自动保存，之后可以离线阅读。")) }
                ForEach(model.state.articles) { item in
                    Button { article = item } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(item.title.isEmpty ? "单词短文" : item.title).font(.headline).foregroundStyle(.primary)
                            Text(item.articleText).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                            Text("\(item.vocabName) · \(item.createdAt.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary)
                        }.paperCard()
                    }.buttonStyle(.plain)
                }
            }.padding(20)
        }.background(Theme.paper).navigationTitle("阅读")
        .onAppear { if selected.isEmpty { selected = Set(candidates.prefix(10).map(\.id)) } }
        .onDisappear { cancel() }
        .onChange(of: model.state.selectedVocabId) { cancel(); selected = Set(candidates.prefix(10).map(\.id)) }
        .onChange(of: model.dataGeneration) { cancel(); selected = Set(candidates.prefix(10).map(\.id)) }
        .sheet(item: $article) { ArticleReader(article: $0) }
    }
    private func cancel() { request?.cancel(); requestID = UUID(); generating = false }
    private func rotate() {
        let due = candidates.filter { (model.state.reviews[$0.id]?.dueAt ?? .distantFuture) <= Date() }
        let ids = Set(due.map(\.id)), rest = candidates.filter { !ids.contains($0.id) }
        rotation += max(1, 10 - due.count)
        let rotated = rest.isEmpty ? [] : Array(rest.dropFirst(rotation % rest.count) + rest.prefix(rotation % rest.count))
        let next = Set((due + rotated).prefix(10).map(\.id))
        if next == selected { message = "已经是当前最适合复现的词" } else { selected = next; message = nil }
    }
    private func generate() {
        guard !generating, let book = model.book else { return }
        let words = candidates.filter { selected.contains($0.id) }, generation = model.dataGeneration, config = model.state.ai
        let token = UUID(); requestID = token; generating = true; message = nil
        request = Task { @MainActor in
            defer { if requestID == token { generating = false } }
            do {
                let key = model.keyStored ? try Keychain.load(for: config.baseURL) : ""
                let result = try await model.readerClient.generate(settings: config, key: key, words: words, theme: book.name)
                try Task.checkCancellation()
                guard requestID == token, generation == model.dataGeneration, config == model.state.ai else { return }
                let item = Article(title: result.title, text: result.article, translation: result.translation, book: book, words: words, questions: result.questions)
                if model.commit({ $0.articles.insert(item, at: 0); $0.articles = Array($0.articles.prefix(20)) }) { article = item }
            } catch is CancellationError {}
            catch { if requestID == token { message = "生成失败。\(error.localizedDescription)" } }
        }
    }
}

struct ArticleReader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let article: Article
    @State private var translation = false
    @State private var answers: [Int: Int] = [:]
    @State private var detail: Word?
    private var highlighted: AttributedString {
        var result = AttributedString(article.articleText)
        for entry in article.wordPool {
            guard let text = entry["word"], !text.isEmpty, let regex = try? NSRegularExpression(pattern: "(?i)(?<![A-Za-z])" + NSRegularExpression.escapedPattern(for: text) + "(?![A-Za-z])") else { continue }
            let source = article.articleText
            for match in regex.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                guard let range = Range(match.range, in: source), let start = AttributedString.Index(range.lowerBound, within: result), let end = AttributedString.Index(range.upperBound, within: result) else { continue }
                var c = URLComponents(); c.scheme = "moshu"; c.host = "word"; c.queryItems = [URLQueryItem(name: "id", value: entry["id"] ?? text)]
                result[start..<end].link = c.url; result[start..<end].foregroundColor = Theme.accent
            }
        }
        return result
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(article.title.isEmpty ? "单词短文" : article.title).font(.largeTitle.bold())
                    Text("\(article.vocabName) · \(article.level)").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button(translation ? "收起译文" : "中文翻译") { translation.toggle() }
                        Spacer()
                        Button("朗读", systemImage: "speaker.wave.2") { Task { try? await model.audio.speak(article.articleText, accent: "us", system: true) } }
                        Button("停止") { model.audio.stop() }
                    }.buttonStyle(.bordered).font(.subheadline)
                    Text(highlighted).font(.system(size: 19)).lineSpacing(10).textSelection(.enabled)
                        .environment(\.openURL, OpenURLAction { url in
                            guard url.scheme == "moshu", let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value else { return .discarded }
                            if let entry = article.wordPool.first(where: { ($0["id"] ?? $0["word"]) == id }) { show(entry) }
                            return .handled
                        })
                    if translation { Text(article.translationText.isEmpty ? "这篇历史文章没有保存译文" : article.translationText).lineSpacing(6).paperCard() }
                    Text("目标词").font(.headline)
                    ForEach(Array(article.wordPool.enumerated()), id: \.offset) { _, entry in
                        Button { show(entry) } label: {
                            VStack(alignment: .leading, spacing: 6) { Text(entry["word"] ?? "").bold(); Text(entry["translation"] ?? "").font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity, alignment: .leading)
                        }.accessibilityLabel("查看释义：\(entry["word"] ?? "")")
                    }
                    Divider()
                    Text("理解练习").font(.title2.bold())
                    ForEach(Array((article.questions ?? []).enumerated()), id: \.offset) { i, q in
                        VStack(alignment: .leading, spacing: 12) {
                            Text("\(i + 1). \(q.q)").font(.headline)
                            ForEach(Array(q.options.enumerated()), id: \.offset) { j, option in
                                Button { if answers[i] == nil { answers[i] = j } } label: {
                                    HStack {
                                        Text(option).foregroundStyle(.primary); Spacer()
                                        if answers[i] != nil, j == q.correct { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                        else if answers[i] == j { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                                    }.padding(14).background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                                }.buttonStyle(.plain)
                            }
                            if let answer = answers[i] { Text(answer == q.correct ? "回答正确" : "正确答案：\(q.options[q.correct])").font(.caption).foregroundStyle(answer == q.correct ? .green : .orange) }
                        }
                    }
                    if !answers.isEmpty { Button("重新练习") { answers = [:] } }
                    Text("内容由你选择的 AI 服务生成。").font(.caption).foregroundStyle(.secondary)
                }.padding(20)
            }.background(Theme.paper).navigationTitle("阅读").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
                .sheet(item: $detail) { WordDetail(word: $0) }
                .onDisappear { model.audio.stop() }
        }
    }
    private func show(_ entry: [String: String]) {
        let id = entry["id"] ?? entry["word"] ?? ""
        detail = model.words.first { $0.id == id } ?? Word(id: id, word: entry["word"] ?? "", translation: entry["translation"] ?? "", domain: article.vocabId)
    }
}
