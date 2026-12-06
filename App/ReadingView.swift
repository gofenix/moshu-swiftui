import SwiftUI
import MoshuCore

struct ReadingView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppNavigation.self) private var navigation
    var body: some View {
        TabPage(title: "阅读") {
            if !model.aiConfigured {
                VStack(alignment: .leading, spacing: 0) {
                    Image(systemName: "text.book.closed").font(.system(size: 32, weight: .light)).foregroundStyle(Theme.primary).padding(.bottom, 28).accessibilityHidden(true)
                    paperText("让单词回到语境里", 26, weight: .medium)
                    paperText("连接你自己的 AI，用学过的词生成一篇短文。", 16).foregroundStyle(Theme.muted).lineSpacing(8).padding(.top, 16)
                    PrimaryButton(title: "配置 AI 阅读") { navigation.path.append(.aiSettings) }.padding(.top, 32)
                    Text(verbatim: "API Key 只保存在此设备。生成时，目标词和文章请求会发送给你选择的模型服务商，相关费用由服务商收取。").font(.system(size: 13)).foregroundStyle(Theme.muted).lineSpacing(6).padding(.top, 16)
                }.padding(.vertical, 24)
                typesettingPreview
            } else {
                let candidates = model.readingCandidates()
                let rotation = navigation.readingPreviewRotation
                let preview = selectReadingWords(candidates, reviews: model.state.reviews, rotation: rotation)
                PaperCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            paperText("今日阅读", 20, weight: .medium).frame(maxWidth: .infinity, alignment: .leading)
                            Button {
                                navigation.readingPreviewRotation += 1
                                let next = selectReadingWords(candidates, reviews: model.state.reviews,
                                                              rotation: navigation.readingPreviewRotation)
                                if Set(preview.map(\.id)) == Set(next.map(\.id)) {
                                    model.notice = "已经是当前最适合复现的词"
                                }
                            } label: {
                                HStack(spacing: 6) { symbol("arrow.clockwise", size: 18); Text(verbatim: "换一批").font(.system(size: 13, weight: .medium)) }
                                    .foregroundStyle(Theme.ink).padding(.horizontal, 10).frame(minHeight: 44)
                                    .background(Theme.mutedSurface.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("换一批目标词")
                        }
                        paperText("把今天的词放进一篇值得读完的文章", 14).foregroundStyle(Theme.muted).lineSpacing(6).padding(.top, 8)
                        paperText(candidates.isEmpty ? "先学习至少 3 个词，再把它们放进语境" : candidates.count < 3 ? "还差 \(3 - candidates.count) 个词即可生成今日阅读" : "优先复现到期词和最近学过的词", 12, weight: .medium).foregroundStyle(Theme.muted).padding(.top, 12)
                        if !preview.isEmpty { WordWrap(spacing: 6) { ForEach(preview.prefix(5)) { SoftTag(text: $0.word) }; if preview.count > 5 { SoftTag(text: "+\(preview.count - 5)") } }.padding(.top, 12) }
                        PrimaryButton(title: candidates.count < 3 ? "继续背词" : "选择目标词并生成", icon: "book", height: 46) {
                            if candidates.count < 3 { model.destination = .learn }
                            else { navigation.readingCandidates = candidates; navigation.readingRotation = rotation; navigation.readingSelection = Set(preview.map(\.id)); navigation.path.append(.composer) }
                        }.padding(.top, 16)
                    }.frame(minHeight: 158)
                }
                paperText("阅读记录", 17, weight: .bold).padding(.top, 20)
                if model.state.articles.isEmpty { EmptyHint(icon: "book", message: "生成第一篇文章，让今天的单词在语境里再出现一次。").padding(.top, 16) }
                else {
                    PaperCard(padding: 0, spacing: 8) {
                        ForEach(model.state.articles) { article in
                            Button { navigation.showArticle(article) } label: {
                                VStack(alignment: .leading, spacing: 0) {
                                    paperText(articleTitle(article), 20).lineSpacing(5).lineLimit(2).foregroundStyle(Theme.ink)
                                    paperText(article.articleText.replacingOccurrences(of: "\n", with: " "), 13, weight: .medium).foregroundStyle(Theme.muted).lineSpacing(5).lineLimit(3).padding(.top, 8)
                                    wordTags(article, limit: 4, spacing: 6).padding(.top, 12)
                                    HStack { paperText("\(Calendar.current.component(.month, from: article.createdAt))/\(Calendar.current.component(.day, from: article.createdAt)) · \(ArticleText.wordCount(article.articleText)) 词", 11, weight: .medium).foregroundStyle(Theme.muted); Spacer(); levelBadge(article.level) }.padding(.top, 16)
                                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("阅读 \(articleTitle(article))")
                        }
                    }.padding(.top, 16)
                }
            }
        }
    }

    private var typesettingPreview: some View {
        PaperCard(padding: 16, spacing: 12, alignment: .leading) {
            SoftTag(text: "排版预览")
            Text(previewParagraph).font(Theme.serif(16, bold: false)).lineSpacing(6)
            paperText("clarity · 清晰明澈   ephemeral · 转瞬即逝", 11).foregroundStyle(Theme.muted)
        }
    }

    private var previewParagraph: AttributedString {
        var passage = AttributedString("A quiet morning brings clarity. The light on the page is ephemeral.")
        for word in ["clarity", "ephemeral"] {
            if let range = passage.range(of: word) {
                passage[range].foregroundColor = Theme.primary
                passage[range].underlineStyle = .single
            }
        }
        return passage
    }

}

private func articleTitle(_ article: Article) -> String {
    let title = article.title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !title.isEmpty { return title }
    let firstLine = article.articleText.components(separatedBy: CharacterSet(charactersIn: "\n.!?")).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? "Today in Code"
    let words = firstLine.split(whereSeparator: { $0.isWhitespace }).prefix(7).joined(separator: " ")
    return words.count > 52 ? String(words.prefix(51)) + "…" : words
}
private func levelBadge(_ level: String) -> some View {
    Text(verbatim: level.isEmpty ? "B1" : level).font(.system(size: 12, weight: .medium))
        .foregroundStyle(Theme.primary).lineLimit(1).padding(.horizontal, 12).padding(.vertical, 4)
        .background(Theme.primarySoft, in: RoundedRectangle(cornerRadius: 4))
}

private func wordTags(_ article: Article, limit: Int, spacing: CGFloat = 8) -> some View {
    WordWrap(spacing: spacing) {
        ForEach(Array(article.wordPool.prefix(limit).enumerated()), id: \.offset) { _, entry in SoftTag(text: entry["word"] ?? "") }
    }
}

struct ReadingComposerView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppNavigation.self) private var navigation
    @State private var phase = 0
    @State private var article: Article?
    @State private var request: Task<Void, Never>?
    @State private var requestID = UUID()
    @State private var message: String?
    @State private var cancel = false
    private var selected: [Word] { navigation.readingCandidates.filter { navigation.readingSelection.contains($0.id) } }
    private var available: [Word] { navigation.readingCandidates.filter { !navigation.readingSelection.contains($0.id) } }
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "生成阅读", leading: "xmark", leadingLabel: "关闭") { if phase == 1 { cancel = true } else { navigation.back() } }
            if phase == 0 {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 8) { paperText("选择目标词", 34, weight: .bold); paperText("已选 \(selected.count) / 10 · 点按可移除", 13, weight: .medium).foregroundStyle(Theme.muted) }
                            Spacer(minLength: 0)
                            Button { refresh() } label: { HStack(spacing: 6) { symbol("arrow.clockwise", size: 19); paperText("换一批", 14, weight: .medium) }.foregroundStyle(Theme.primary).frame(minHeight: 44) }.buttonStyle(.plain)
                        }
                        chips(selected, selected: true).padding(.top, 20)
                        if !available.isEmpty { paperText("可替换词", 17, weight: .bold).padding(.top, 32); paperText("这些词都来自你已经学过的内容", 12, weight: .medium).foregroundStyle(Theme.muted).padding(.top, 8); chips(available, selected: false).padding(.top, 12) }
                        if let message { paperText(message, 13, weight: .semibold).foregroundStyle(Theme.danger).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Theme.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 8)).padding(.top, 20) }
                    }.padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 32)
                }
                FloatingBar { PrimaryButton(title: selected.count >= 3 ? "生成阅读 · \(selected.count) 词" : "至少选择 3 个词", icon: "sparkles", enabled: selected.count >= 3) { generate() } }
            } else if phase == 1 { InkLightForge(words: selected) }
            else if let article {
                ScrollView {
                    VStack(spacing: 24) {
                        Button { startReading(article) } label: {
                            PaperCard(padding: 24, spacing: 0, alignment: .leading) {
                                HStack { SectionLabel("书 成"); Spacer(); levelBadge(article.level) }
                                paperText(articleTitle(article), 28).lineSpacing(6).foregroundStyle(Theme.ink).padding(.top, 20)
                                paperText("AI 阅读 · \(ArticleText.wordCount(article.articleText)) 词", 13, weight: .medium).foregroundStyle(Theme.muted).padding(.top, 12)
                                wordTags(article, limit: 10).padding(.top, 20)
                            }
                        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("开始阅读 \(articleTitle(article))")
                        PrimaryButton(title: "开始阅读", icon: "book.fill") { startReading(article) }
                    }.padding(20).containerRelativeFrame(.vertical, alignment: .center)
                }
            }
        }.background(Color.clear).onDisappear { request?.cancel() }
            .alert("停止等待？", isPresented: $cancel) { Button("继续等待", role: .cancel) {}; Button("离开") { request?.cancel(); requestID = UUID(); navigation.back() } } message: { Text(verbatim: "离开后不会打开本次生成结果，服务商仍可能完成已经发出的请求。") }
    }
    private func chips(_ words: [Word], selected: Bool) -> some View {
        let dueIDs = selected ? model.dueIDs(in: words) : []
        return WordWrap {
            ForEach(words) { word in
                Button {
                    if selected { navigation.readingSelection.remove(word.id) }
                    else if navigation.readingSelection.count < 10 { navigation.readingSelection.insert(word.id) }
                } label: {
                    HStack(spacing: 8) { symbol(selected ? (dueIDs.contains(word.id) ? "clock" : "checkmark") : "plus", size: 16); paperText(word.word, 14, weight: .bold) }.foregroundStyle(Theme.ink).padding(.horizontal, 12).padding(.vertical, 8).background(selected ? Theme.primarySoft : Theme.surface, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? Theme.primary.opacity(0.28) : Theme.divider, lineWidth: 0.8))
                }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("\(selected ? "移除目标词" : "选择词")：\(word.word)")
            }
        }
    }
    private func refresh() {
        let all = navigation.readingCandidates
        guard !all.isEmpty else { return }; navigation.readingRotation += 1
        let next = Set(selectReadingWords(all, reviews: model.state.reviews, rotation: navigation.readingRotation).map(\.id))
        if next == navigation.readingSelection { model.notice = "已经是当前最适合复现的词" } else { navigation.readingSelection = next }
    }
    private func generate() {
        guard let book = model.book, phase == 0 else { return }
        let words = selected, config = model.state.ai, generation = model.dataGeneration, token = UUID()
        requestID = token; phase = 1; message = nil
        request = Task { @MainActor in
            do {
                let key = model.keyStored ? try Keychain.load(for: config.baseURL) : ""
                let result = try await model.readerClient.generate(settings: config, key: key, words: words, theme: book.name)
                try Task.checkCancellation()
                guard requestID == token, generation == model.dataGeneration, config == model.state.ai else { return }
                let item = Article(title: result.title, text: result.article, translation: result.translation, book: book, words: words, questions: result.questions)
                if model.commit({ $0.articles.insert(item, at: 0); $0.articles = Array($0.articles.prefix(20)) }) { article = item; withAnimation(.easeOut(duration: 0.42)) { phase = 2 } }
            } catch is CancellationError {} catch { if requestID == token { phase = 0; message = "生成失败，请稍后重试" } }
        }
    }
    private func startReading(_ article: Article) { navigation.article = article; navigation.path[navigation.path.count - 1] = .article }
}

struct InkLightForge: View {
    let words: [Word]
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ProgressView().tint(Theme.primary).accessibilityLabel("正在生成阅读")
            paperText("正在写入语境", 26, weight: .medium)
            paperText("正在准备短文、翻译和理解题，请稍候。", 15).foregroundStyle(Theme.muted).lineSpacing(8)
            WordWrap(spacing: 8) { ForEach(words) { SoftTag(text: $0.word) } }
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct ArticleReader: View {
    @Environment(AppModel.self) private var model
    @Environment(AppNavigation.self) private var navigation
    let article: Article
    @State private var translation = false
    @State private var answers: [Int: Int] = [:]
    @State private var detail: Word?
    @State private var wordList = false
    @State private var definitionHeight: CGFloat = 200
    var body: some View {
        let layout = ArticleText.layout(text: article.articleText, pool: article.wordPool)
        VStack(spacing: 0) {
            PageHeader(title: "阅读", leading: "chevron.backward") { navigation.back() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    paperText(articleTitle(article), 30, weight: .bold).lineSpacing(3)
                    HStack(spacing: 12) { levelBadge(article.level); paperText("AI 阅读 · \(layout.wordCount) 词", 14, weight: .medium).foregroundStyle(Theme.muted) }.padding(.top, 16)
                    ArticleBodyView(tokens: layout.tokens, onWord: show).padding(.top, 24)
                    if translation { paperText(article.translationText.isEmpty ? "这篇历史文章没有保存译文。重新生成文章后可使用逐篇译文。" : article.translationText, 15, weight: .medium).foregroundStyle(Theme.muted).lineSpacing(12).padding(.top, 20) }
                    if !(article.questions ?? []).isEmpty { comprehension.padding(.top, 24) }
                }.padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 40)
            }
            FloatingBar {
                HStack(spacing: 0) {
                    readerAction("speaker.wave.2", "朗读", Theme.primary) { Task { try? await model.audio.speak(article.articleText, accent: "us", system: true) } }
                    readerAction("doc.text", "生词表", Theme.muted) { wordList = true }
                    readerAction(translation ? "eye.slash" : "eye", "翻译", translation ? Theme.primary : Theme.muted) { translation.toggle() }
                }
            }
        }.background(Color.clear).onDisappear { model.audio.stop() }
            .sheet(item: $detail) { WordDefinitionSheet(word: $0).fixedSize(horizontal: false, vertical: true).background(GeometryReader { Color.clear.preference(key: DefinitionHeight.self, value: $0.size.height) }).onPreferenceChange(DefinitionHeight.self) { definitionHeight = $0 }.paperSheet([.height(definitionHeight)]) }
            .sheet(isPresented: $wordList) { wordsSheet.paperSheet([.fraction(0.68)]) }
    }
    private func readerAction(_ icon: String, _ text: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { VStack(spacing: 4) { symbol(icon, size: 23).foregroundStyle(color); paperText(text, 12, weight: .medium).foregroundStyle(Theme.ink) }.frame(maxWidth: .infinity, minHeight: 58) }.buttonStyle(ReplicaPressStyle())
    }
    private var wordsSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            paperText("本篇生词", 17, weight: .bold).padding(.top, 28)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(article.wordPool.enumerated()), id: \.offset) { _, entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) { paperText(entry["word"] ?? "", 19); paperText(entry["translation"] ?? "", 14).foregroundStyle(Theme.muted).lineLimit(2) }.frame(maxWidth: .infinity, alignment: .leading)
                            Button { Haptics.tap(); model.speak(resolve(entry)) } label: { symbol("speaker.wave.2").foregroundStyle(Theme.primary).frame(width: 44, height: 44) }.accessibilityLabel("播放发音")
                        }.padding(.vertical, 12)
                    }
                }
            }
        }.padding(.horizontal, 20).padding(.bottom, 20)
    }
    private var comprehension: some View {
        let questions = article.questions ?? []
        let correct = answers.filter { questions.indices.contains($0.key) && questions[$0.key].correct == $0.value }.count
        return PaperCard(spacing: 16, alignment: .leading) {
            HStack(spacing: 6) { symbol("questionmark.circle", size: 18).foregroundStyle(Theme.primary); paperText("阅读理解", 17, weight: .bold); Spacer(); if answers.count == questions.count { paperText("\(correct) / \(questions.count)", 13, weight: .bold).foregroundStyle(correct == questions.count ? Theme.primary : Theme.warning) } }
            ForEach(Array(questions.enumerated()), id: \.offset) { i, q in
                VStack(alignment: .leading, spacing: 6) {
                    paperText("\(i + 1). \(q.q)", 14, weight: .semibold).padding(.bottom, 2)
                    ForEach(Array(q.options.enumerated()), id: \.offset) { j, option in
                        let chosen = answers[i] == j, revealed = answers[i] != nil
                        Button { if answers[i] == nil { answers[i] = j } } label: {
                            HStack {
                                paperText(option, 13, weight: .medium); Spacer(minLength: 0)
                                if chosen { symbol(j == q.correct ? "checkmark.circle.fill" : "xmark.circle.fill", size: 16) }
                            }.foregroundStyle(chosen && j != q.correct ? Theme.danger : Theme.ink).padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 44).background(chosen ? (j == q.correct ? Theme.primarySoft : Theme.danger.opacity(0.08)) : revealed && j == q.correct ? Theme.primarySoft.opacity(0.3) : Theme.surface, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(chosen ? j == q.correct ? Theme.primary : Theme.danger : Theme.subtle.opacity(0.2), lineWidth: 0.8))
                        }.buttonStyle(.plain).accessibilityIdentifier("reading-answer-\(i)-\(j)")
                    }
                }
            }
        }
    }
    private func resolve(_ entry: [String: String]) -> Word {
        let id = entry["id"] ?? entry["word"] ?? ""
        return model.wordByID[id] ?? Word(id: id, word: entry["word"] ?? "",
                                          translation: entry["translation"] ?? "", domain: article.vocabId)
    }

    private func show(_ entry: [String: String]) { detail = resolve(entry) }
}

struct WordDefinitionSheet: View {
    @Environment(AppModel.self) private var model
    let word: Word
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) { paperText(word.word, 28).frame(maxWidth: .infinity, alignment: .leading); Button { Haptics.tap(); model.speak(word) } label: { symbol("speaker.wave.2", size: 22).foregroundStyle(Theme.muted).frame(width: 44, height: 44) }.accessibilityLabel("播放发音") }
            if !word.phonetic.isEmpty { paperText(word.phonetic, 15).foregroundStyle(Theme.muted).padding(.top, 6) }
            Text(verbatim: word.translation.isEmpty ? "暂无释义" : word.translation).font(.system(size: word.translation.isEmpty ? 14 : 17, weight: word.translation.isEmpty ? .medium : .bold)).foregroundStyle(word.translation.isEmpty ? Theme.muted : Theme.ink).lineSpacing(7).padding(.top, 12)
            Color.clear.frame(height: 12)
        }.padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 20)
    }
}

func selectReadingWords(_ candidates: [Word], reviews: [String: Review], rotation: Int = 0, now: Date = Date()) -> [Word] {
    guard !candidates.isEmpty else { return [] }
    let due = candidates.filter { (reviews[$0.id]?.dueAt ?? .distantFuture) <= now }
    let fillers = candidates.filter { (reviews[$0.id]?.dueAt ?? .distantFuture) > now }
    let count = min(candidates.count, min(10, max(6, due.count)))
    if candidates.count <= count { return candidates }
    var chosen = Array(due.prefix(count))
    guard chosen.count < count, !fillers.isEmpty else { return chosen }
    for i in 0..<fillers.count where chosen.count < count { chosen.append(fillers[(rotation + i) % fillers.count]) }
    return chosen
}

private struct DefinitionHeight: PreferenceKey {
    static let defaultValue: CGFloat = 200
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
