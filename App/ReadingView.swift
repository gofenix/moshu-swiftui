import SwiftUI
import MoshuCore

struct ReadingView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppNavigation.self) private var navigation
    @State private var rotation = 0
    private var candidates: [Word] { model.readingCandidates() }
    private var preview: [Word] { selectReadingWords(candidates, reviews: model.state.reviews, rotation: rotation) }
    var body: some View {
        TabPage(title: "阅读") {
            if !model.aiConfigured {
                PaperCard {
                    VStack(spacing: 0) {
                        Image(systemName: "key").font(.system(size: 44, weight: .light)).foregroundStyle(Theme.ink).accessibilityHidden(true)
                        Text(verbatim: "连接你自己的 AI").font(Theme.paperFont(22, weight: .semibold)).tracking(0.25).frame(minHeight: 28).padding(.top, 20)
                        Text(verbatim: "API Key 只保存在此设备。生成时，目标词和文章请求会发送给你选择的模型服务商，相关费用由服务商收取。").font(Theme.paperFont(14)).foregroundStyle(Theme.muted).tracking(0.25).lineSpacing(7).multilineTextAlignment(.center).padding(.top, 16)
                        PrimaryButton(title: "配置 AI 阅读") { navigation.path.append(.aiSettings) }.padding(.top, 24)
                    }.frame(maxWidth: .infinity).padding(.vertical, 16)
                }
            } else {
                PaperCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 8) { Text(verbatim: "今日阅读").font(Theme.paperFont(17, weight: .bold)); Text(verbatim: "把今天的词放进一篇值得读完的文章").font(Theme.paperFont(12, weight: .medium)).foregroundStyle(Theme.muted) }.frame(maxWidth: .infinity, alignment: .leading)
                            Button { rotation += 1; if Set(preview.map(\.id)) == Set(selectReadingWords(candidates, reviews: model.state.reviews, rotation: max(0, rotation - 1)).map(\.id)) { model.notice = "已经是当前最适合复现的词" } } label: {
                                HStack(spacing: 6) { MIcon(name: "refresh_rounded", size: 18); Text(verbatim: "换一批目标词").font(Theme.paperFont(11)) }
                                    .foregroundStyle(Theme.ink).padding(.horizontal, 10).frame(minHeight: 44)
                                    .background(Theme.mutedSurface.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("换一批目标词")
                        }
                        Text(verbatim: candidates.isEmpty ? "先学习至少 3 个词，再把它们放进语境" : candidates.count < 3 ? "还差 \(3 - candidates.count) 个词即可生成今日阅读" : "优先复现到期词和最近学过的词").font(Theme.paperFont(12, weight: .medium)).foregroundStyle(Theme.muted).padding(.top, 12)
                        if !preview.isEmpty { WordWrap(spacing: 6) { ForEach(preview.prefix(5)) { SoftTag(text: $0.word) }; if preview.count > 5 { SoftTag(text: "+\(preview.count - 5)") } }.padding(.top, 12) }
                        PrimaryButton(title: candidates.count < 3 ? "继续背词" : "选择目标词并生成", icon: "auto_stories_outlined", height: 46, color: Theme.sage) {
                            if candidates.count < 3 { model.destination = .learn }
                            else { navigation.readingCandidates = candidates; navigation.readingRotation = rotation; navigation.readingSelection = Set(preview.map(\.id)); navigation.path.append(.composer) }
                        }.padding(.top, 16)
                    }.frame(minHeight: 158)
                }
                Text(verbatim: "阅读记录").font(Theme.paperFont(17, weight: .bold)).padding(.top, 20)
                if model.state.articles.isEmpty { EmptyHint(icon: "auto_stories_outlined", message: "生成第一篇文章，让今天的单词在语境里再出现一次。").padding(.top, 16) }
                else {
                    PaperCard(padding: 0) {
                        VStack(spacing: 8) {
                            ForEach(model.state.articles) { article in
                                Button { navigation.showArticle(article) } label: {
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(verbatim: articleTitle(article)).font(Theme.paperFont(20)).lineSpacing(5).lineLimit(2).foregroundStyle(Theme.ink)
                                        Text(verbatim: article.articleText.replacingOccurrences(of: "\n", with: " ")).font(Theme.paperFont(13, weight: .medium)).foregroundStyle(Theme.muted).lineSpacing(5).lineLimit(3).padding(.top, 8)
                                        WordWrap(spacing: 6) { ForEach(Array(article.wordPool.prefix(4).enumerated()), id: \.offset) { _, entry in SoftTag(text: entry["word"] ?? "", color: Theme.warning) } }.padding(.top, 12)
                                        HStack { Text(verbatim: "\(Calendar.current.component(.month, from: article.createdAt))/\(Calendar.current.component(.day, from: article.createdAt)) · \(wordCount(article)) 词").font(Theme.paperFont(11, weight: .medium)).foregroundStyle(Theme.muted); Spacer(); LevelBadge(level: article.level) }.padding(.top, 16)
                                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                                }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("阅读 \(articleTitle(article))")
                            }
                        }
                    }.padding(.top, 16)
                }
            }
        }
    }
}

private func articleTitle(_ article: Article) -> String {
    let title = article.title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !title.isEmpty { return title }
    let firstLine = article.articleText.components(separatedBy: CharacterSet(charactersIn: "\n.!?")).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? "Today in Code"
    let words = firstLine.split(whereSeparator: { $0.isWhitespace }).prefix(7).joined(separator: " ")
    return words.count > 52 ? String(words.prefix(51)) + "…" : words
}
private func wordCount(_ article: Article) -> Int { ((try? NSRegularExpression(pattern: "[A-Za-z]+(?:'[A-Za-z]+)?"))?.numberOfMatches(in: article.articleText, range: NSRange(article.articleText.startIndex..., in: article.articleText))) ?? 0 }
struct LevelBadge: View {
    let level: String
    var body: some View { Text(verbatim: level.isEmpty ? "B1" : level).font(Theme.paperFont(14, weight: .heavy)).foregroundStyle(.white).lineLimit(1).padding(.horizontal, 12).padding(.vertical, 4).background(Theme.primary, in: Capsule()) }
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
    @State private var rotation = 0
    private var selected: [Word] { navigation.readingCandidates.filter { navigation.readingSelection.contains($0.id) } }
    private var available: [Word] { navigation.readingCandidates.filter { !navigation.readingSelection.contains($0.id) } }
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "生成阅读", leading: "close_rounded", leadingLabel: "关闭") { if phase == 1 { cancel = true } else { navigation.back() } }
            if phase == 0 {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 8) { Text(verbatim: "选择目标词").font(Theme.paperFont(34, weight: .bold)); Text(verbatim: "已选 \(selected.count) / 10 · 点按可移除").font(Theme.paperFont(13, weight: .medium)).foregroundStyle(Theme.muted) }
                            Spacer(minLength: 0)
                            Button { refresh() } label: { HStack(spacing: 6) { MIcon(name: "refresh_rounded", size: 19); Text(verbatim: "换一批").font(Theme.paperFont(14, weight: .medium)) }.foregroundStyle(Theme.primary).frame(minHeight: 44) }.buttonStyle(.plain)
                        }
                        chips(selected, selected: true).padding(.top, 20)
                        if !available.isEmpty { Text(verbatim: "可替换词").font(Theme.paperFont(17, weight: .bold)).padding(.top, 32); Text(verbatim: "这些词都来自你已经学过的内容").font(Theme.paperFont(12, weight: .medium)).foregroundStyle(Theme.muted).padding(.top, 8); chips(available, selected: false).padding(.top, 12) }
                        if let message { Text(verbatim: message).font(Theme.paperFont(13, weight: .semibold)).foregroundStyle(Theme.danger).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Theme.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 12)).padding(.top, 20) }
                    }.padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 32)
                }
                FloatingBar { PrimaryButton(title: selected.count >= 3 ? "生成阅读 · \(selected.count) 词" : "至少选择 3 个词", icon: "auto_awesome_rounded", enabled: selected.count >= 3) { generate() } }
            } else if phase == 1 { InkLightForge(words: selected) }
            else if let article {
                ScrollView {
                    VStack(spacing: 24) {
                        Button { startReading(article) } label: {
                            PaperCard(padding: 24) {
                                VStack(alignment: .leading, spacing: 0) {
                                    HStack { SectionLabel("书 成"); Spacer(); LevelBadge(level: article.level) }
                                    Text(verbatim: articleTitle(article)).font(Theme.paperFont(28)).lineSpacing(6).foregroundStyle(Theme.ink).padding(.top, 20)
                                    Text(verbatim: "AI 阅读 · \(wordCount(article)) 词").font(Theme.paperFont(13, weight: .medium)).foregroundStyle(Theme.muted).padding(.top, 12)
                                    WordWrap { ForEach(Array(article.wordPool.prefix(10).enumerated()), id: \.offset) { _, entry in SoftTag(text: entry["word"] ?? "") } }.padding(.top, 20)
                                }
                            }
                        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("开始阅读 \(articleTitle(article))")
                        PrimaryButton(title: "开始阅读", icon: "auto_stories_rounded") { startReading(article) }
                    }.padding(20).containerRelativeFrame(.vertical, alignment: .center)
                }
            }
        }.background(Color.clear).onDisappear { request?.cancel() }
            .alert("停止等待？", isPresented: $cancel) { Button("继续等待", role: .cancel) {}; Button("离开") { request?.cancel(); requestID = UUID(); navigation.back() } } message: { Text(verbatim: "离开后不会打开本次生成结果，服务商仍可能完成已经发出的请求。") }
    }
    private func chips(_ words: [Word], selected: Bool) -> some View {
        WordWrap {
            ForEach(words) { word in
                Button {
                    if selected { navigation.readingSelection.remove(word.id) }
                    else if navigation.readingSelection.count < 10 { navigation.readingSelection.insert(word.id) }
                } label: {
                    HStack(spacing: 8) { MIcon(name: selected ? (model.due.contains(word) ? "schedule_rounded" : "check_rounded") : "add_rounded", size: 16); Text(verbatim: word.word).font(Theme.paperFont(14, weight: .bold)) }.foregroundStyle(Theme.ink).padding(.horizontal, 12).padding(.vertical, 8).background(selected ? Theme.primarySoft : Theme.surface, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? Theme.primary.opacity(0.28) : Theme.divider, lineWidth: 0.8))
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1 / 30)) { context in
            let elapsed = context.date.timeIntervalSince(started), glow = reduceMotion ? 0.45 : (sin(elapsed * .pi / 2) + 1) / 2
            VStack(spacing: 0) {
                WordWrap(spacing: 12) { ForEach(words) { Text(verbatim: $0.word).font(Theme.paperFont(14)).foregroundStyle(Theme.primary) } }.padding(.bottom, 20)
                VStack(spacing: 0) {
                    Capsule().fill(Theme.bronze).frame(width: 34, height: 3); Spacer()
                    VStack(spacing: 16) { ForEach(0..<5) { i in Rectangle().fill(Theme.primary.opacity(0.08 + Double(i) * 0.012)).frame(height: 1) } }; Spacer()
                    MIcon(name: "auto_stories_outlined").foregroundStyle(Theme.primary.opacity(0.28))
                }.padding(24).frame(width: 206, height: 244).background(Theme.card, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.primary.opacity(0.26 + glow * 0.32))).shadow(color: Theme.primary.opacity(0.14 + glow * 0.18), radius: 22 + glow * 18).scaleEffect(1 + glow * 0.008)
                Text(verbatim: ["正在构思自然语境", "正在让目标词自然出现", "正在准备翻译和理解题"][Int(elapsed / 1.6) % 3]).font(Theme.paperFont(17, weight: .bold)).padding(.top, 20)
                Text(verbatim: "墨光正把这些词写进一篇值得读完的短文").font(Theme.paperFont(13, weight: .medium)).foregroundStyle(Theme.muted).multilineTextAlignment(.center).padding(.top, 8)
                if reduceMotion { ProgressView().tint(Theme.primary).padding(.top, 20) }
            }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { if !reduceMotion { EmberField(progress: elapsed.truncatingRemainder(dividingBy: 2.2) / 2.2) } }
        }
    }
}

private struct EmberField: View {
    let progress: Double
    private func random(_ seed: Int) -> Double { let x = sin(Double(seed) * 12.9898 + 78.233) * 43758.5453; return abs(x - floor(x)) }
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height * 0.43)
            for i in 0..<28 {
                let staggered = (progress + Double(i) / 28 * 0.82).truncatingRemainder(dividingBy: 1)
                // Flutter's cubic-bezier(0.77, 0, 0.175, 1), inverted by bisection.
                var lo = 0.0, hi = 1.0
                for _ in 0..<18 { let m = (lo + hi) / 2; let x = 3 * (1-m) * (1-m) * m * 0.77 + 3 * (1-m) * m * m * 0.175 + m*m*m; if x < staggered { lo = m } else { hi = m } }
                let m = (lo + hi) / 2, t = 3 * (1-m) * m * m + m*m*m
                let along = 0.08 + random(i + 17) * 0.84
                let start: CGPoint
                switch i % 4 { case 0: start = CGPoint(x: size.width * along, y: -8); case 1: start = CGPoint(x: size.width + 8, y: size.height * along); case 2: start = CGPoint(x: size.width * along, y: size.height + 8); default: start = CGPoint(x: -8, y: size.height * along) }
                let dx = center.x - start.x, dy = center.y - start.y, length = max(1, hypot(dx, dy)), bend = Double(i.isMultiple(of: 2) ? 1 : -1) * (18 + random(i + 81) * 46)
                let control = CGPoint(x: (start.x + center.x) / 2 - dy / length * bend, y: (start.y + center.y) / 2 + dx / length * bend)
                let point = CGPoint(x: (1-t)*(1-t)*start.x + 2*(1-t)*t*control.x + t*t*center.x, y: (1-t)*(1-t)*start.y + 2*(1-t)*t*control.y + t*t*center.y)
                let radius = 1.2 + random(i + 143) * 2.1, opacity = 0.18 + sin(staggered * .pi) * 0.62
                let core = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
                context.drawLayer { glow in glow.addFilter(.blur(radius: 7)); glow.fill(Path(ellipseIn: core.insetBy(dx: -radius * 2.2, dy: -radius * 2.2)), with: .color(Theme.color(0xD8C39E).opacity(opacity * 0.52))) }
                context.fill(Path(ellipseIn: core), with: .color(Theme.color(0xA8966E).opacity(opacity)))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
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
        VStack(spacing: 0) {
            PageHeader(title: "阅读", leading: "arrow_back_ios_new_rounded") { navigation.back() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: articleTitle(article)).font(Theme.paperFont(30, weight: .bold)).lineSpacing(3)
                    HStack(spacing: 12) { LevelBadge(level: article.level); Text(verbatim: "AI 阅读 · \(wordCount(article)) 词").font(Theme.paperFont(14, weight: .medium)).foregroundStyle(Theme.muted) }.padding(.top, 16)
                    ArticleBodyView(text: article.articleText, pool: article.wordPool, onWord: show).padding(.top, 24)
                    if translation { Text(verbatim: article.translationText.isEmpty ? "这篇历史文章没有保存译文。重新生成文章后可使用逐篇译文。" : article.translationText).font(Theme.paperFont(15, weight: .medium)).foregroundStyle(Theme.muted).lineSpacing(12).padding(.top, 20) }
                    if !(article.questions ?? []).isEmpty { comprehension.padding(.top, 24) }
                }.padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 40)
            }
            FloatingBar {
                HStack(spacing: 0) {
                    readerAction("volume_up_outlined", "朗读", Theme.primary) { Task { try? await model.audio.speak(article.articleText, accent: "us", system: true) } }
                    readerAction("article_outlined", "生词表", Theme.sage) { wordList = true }
                    readerAction(translation ? "visibility_off_outlined" : "visibility_outlined", "翻译", translation ? Theme.primary : Theme.muted) { translation.toggle() }
                }
            }
        }.background(Color.clear).onDisappear { model.audio.stop() }
            .sheet(item: $detail) { WordDefinitionSheet(word: $0).fixedSize(horizontal: false, vertical: true).background(GeometryReader { Color.clear.preference(key: DefinitionHeight.self, value: $0.size.height) }).onPreferenceChange(DefinitionHeight.self) { definitionHeight = $0 }.presentationDetents([.height(definitionHeight)]).presentationDragIndicator(.visible).presentationBackground(Theme.surface).presentationCornerRadius(16) }
            .sheet(isPresented: $wordList) { wordsSheet.presentationDetents([.fraction(0.68)]).presentationDragIndicator(.visible).presentationBackground(Theme.surface).presentationCornerRadius(16) }
    }
    private func readerAction(_ icon: String, _ text: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { VStack(spacing: 4) { MIcon(name: icon, size: 23).foregroundStyle(color); Text(verbatim: text).font(Theme.paperFont(12, weight: .medium)).foregroundStyle(Theme.ink) }.frame(maxWidth: .infinity, minHeight: 58) }.buttonStyle(ReplicaPressStyle())
    }
    private var wordsSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "本篇生词").font(Theme.paperFont(17, weight: .bold)).padding(.top, 28)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(article.wordPool.enumerated()), id: \.offset) { _, entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) { Text(verbatim: entry["word"] ?? "").font(Theme.paperFont(19)); Text(verbatim: entry["translation"] ?? "").font(Theme.paperFont(14)).foregroundStyle(Theme.muted).lineLimit(2) }.frame(maxWidth: .infinity, alignment: .leading)
                            Button { if let word = resolve(entry) { model.speak(word) } } label: { MIcon(name: "volume_up_outlined").foregroundStyle(Theme.primary).frame(width: 44, height: 44) }.accessibilityLabel("播放发音")
                        }.padding(.vertical, 12)
                    }
                }
            }
        }.padding(.horizontal, 20).padding(.bottom, 20)
    }
    private var comprehension: some View {
        let questions = article.questions ?? []
        let correct = answers.filter { questions.indices.contains($0.key) && questions[$0.key].correct == $0.value }.count
        return PaperCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 6) { MIcon(name: "quiz_outlined", size: 18).foregroundStyle(Theme.primary); Text(verbatim: "阅读理解").font(Theme.paperFont(17, weight: .bold)); Spacer(); if answers.count == questions.count { Text(verbatim: "\(correct) / \(questions.count)").font(Theme.paperFont(13, weight: .bold)).foregroundStyle(correct == questions.count ? Theme.primary : Theme.warning) } }
                ForEach(Array(questions.enumerated()), id: \.offset) { i, q in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: "\(i + 1). \(q.q)").font(Theme.paperFont(14, weight: .semibold)).padding(.bottom, 2)
                        ForEach(Array(q.options.enumerated()), id: \.offset) { j, option in
                            let chosen = answers[i] == j, revealed = answers[i] != nil
                            Button { if answers[i] == nil { answers[i] = j } } label: {
                                HStack {
                                    Text(verbatim: option).font(Theme.paperFont(13, weight: .medium)); Spacer(minLength: 0)
                                    if chosen { MIcon(name: j == q.correct ? "check_circle_rounded" : "cancel_rounded", size: 16) }
                                }.foregroundStyle(chosen && j != q.correct ? Theme.danger : Theme.ink).padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 44).background(chosen ? (j == q.correct ? Theme.primarySoft : Theme.danger.opacity(0.08)) : revealed && j == q.correct ? Theme.primarySoft.opacity(0.3) : Theme.surface, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(chosen ? j == q.correct ? Theme.primary : Theme.danger : Theme.subtle.opacity(0.2), lineWidth: 0.8))
                            }.buttonStyle(.plain).accessibilityIdentifier("reading-answer-\(i)-\(j)")
                        }
                    }
                }
            }
        }
    }
    private func resolve(_ entry: [String: String]) -> Word? { let id = entry["id"] ?? entry["word"] ?? ""; return model.words.first { $0.id == id } ?? Word(id: id, word: entry["word"] ?? "", translation: entry["translation"] ?? "", domain: article.vocabId) }
    private func show(_ entry: [String: String]) { detail = resolve(entry) }
}

struct WordDefinitionSheet: View {
    @Environment(AppModel.self) private var model
    let word: Word
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) { Text(verbatim: word.word).font(Theme.paperFont(28)).frame(maxWidth: .infinity, alignment: .leading); Button { model.speak(word) } label: { MIcon(name: "volume_up_outlined", size: 22).foregroundStyle(Theme.muted).frame(width: 44, height: 44) }.accessibilityLabel("播放发音") }
            if !word.phonetic.isEmpty { Text(verbatim: word.phonetic).font(Theme.paperFont(15)).foregroundStyle(Theme.muted).padding(.top, 6) }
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
