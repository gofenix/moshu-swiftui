import SwiftUI
import MoshuCore

struct LearnView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: LearningSession?
    var body: some View {
        Group {
            if let session { SessionView(session: session) }
            else { ProgressView("加载词书…") }
        }
        .background(Theme.paper)
        .navigationTitle("单词").navigationBarTitleDisplayMode(.inline)
        .onAppear { if session == nil { session = LearningSession(model: model) } }
        .onChange(of: model.state.selectedVocabId) { session = LearningSession(model: model) }
        .onChange(of: model.dataGeneration) { session = LearningSession(model: model) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, session?.finished == true, !Learning.eligible(words: model.words, state: model.state).isEmpty { session = LearningSession(model: model) }
        }
    }
}

struct SessionView: View {
    @Environment(AppModel.self) private var model
    @Bindable var session: LearningSession
    @State private var removing = false
    @State private var detail: Word?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                HStack {
                    Button { model.destination = .books } label: { Label(model.book?.name ?? "选择词书", systemImage: "book.closed") }
                    Spacer()
                    Text("已答 \(session.answered) · 正确 \(session.correct)").font(.caption).foregroundStyle(.secondary).monospacedDigit().accessibilityIdentifier("session-progress")
                }
                Picker("学习模式", selection: Binding(get: { model.state.preferences.learningMode }, set: { mode in model.commit { $0.preferences.learningMode = mode } })) {
                    Text("测验").tag("quiz"); Text("卡片").tag("swipe")
                }.pickerStyle(.segmented).disabled(session.wrong).accessibilityIdentifier("learning-mode")
            }.padding(.horizontal, 20).padding(.vertical, 12)
            if let question = session.current {
                if model.state.preferences.learningMode == "swipe" { card(question) }
                else { quiz(question) }
            } else {
                ContentUnavailableView("当前没有待学单词", systemImage: "checkmark.seal", description: Text("到期词与未学词都完成了，可以阅读复现或选择另一本词书。"))
                HStack {
                    Button("去阅读") { model.destination = .reading }
                    Button("选词书") { model.destination = .books }
                }.buttonStyle(.borderedProminent).padding()
            }
        }
        .onChange(of: model.state.preferences) { session.preferencesChanged() }
        .onChange(of: model.state.removed) { session.removedChanged() }
        .onDisappear { model.audio.stop() }
        .sheet(item: $detail) { WordDetail(word: $0) }
        .confirmationDialog("将此词移出学习队列？", isPresented: $removing) {
            Button("移出", role: .destructive) { if let q = session.current { model.remove(q.word.id) } }
        } message: { Text("学习记录会保留。清理学习数据会同时清除已移出列表。") }
    }

    private func wordActions(_ q: Question) -> some View {
        HStack {
            Text(q.retry ? "巩固重现" : model.state.reviews[q.word.id] == nil ? "新词" : "复习").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button { model.favorite(q.word.id) } label: { Image(systemName: model.state.favorites.contains(q.word.id) ? "star.fill" : "star") }.accessibilityLabel("收藏当前词")
            Button { removing = true } label: { Image(systemName: "minus.circle") }.accessibilityLabel("移出当前词").padding(.leading, 14)
        }.padding(.vertical, 4)
    }

    private func quiz(_ q: Question) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 18) {
                    wordActions(q).id("top")
                    Text(q.kind.label).font(.caption).foregroundStyle(.secondary)
                    if q.kind == .listening {
                        Button { model.speak(q.word) } label: { Image(systemName: "speaker.wave.2.fill").font(.largeTitle).padding(26) }
                            .buttonStyle(.bordered).accessibilityLabel("播放听音题")
                    } else {
                        Text(q.kind == .meaning ? q.word.word : Learning.compactMeaning(q.word.translation))
                            .font(q.kind == .meaning ? .system(size: 38, weight: .semibold, design: .rounded) : .title3)
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 70).accessibilityIdentifier("question-prompt")
                        if q.kind == .meaning, !q.word.phonetic.isEmpty { Text(q.word.phonetic).foregroundStyle(.secondary) }
                    }
                    if q.kind == .spelling {
                        TextField("输入英文单词", text: $session.typed).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder).font(.title3).focused($typing).submitLabel(.done)
                            .onSubmit { submit(q) }.disabled(session.wrong).accessibilityIdentifier("spelling-answer")
                        Button("提交") { typing = false; submit(q) }.buttonStyle(.borderedProminent).disabled(session.wrong || session.typed.trimmingCharacters(in: .whitespaces).isEmpty)
                    } else {
                        ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                            Button { session.answer(i == q.correctIndex ? (q.retry ? 3 : 4) : 0) } label: {
                                HStack(spacing: 14) {
                                    Text(String(UnicodeScalar(65 + i)!)).font(.caption.bold()).foregroundStyle(.secondary)
                                    Text(option).foregroundStyle(.primary).multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }.padding(16).frame(maxWidth: .infinity, minHeight: 56).background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
                            }.buttonStyle(.plain).disabled(session.wrong).accessibilityIdentifier("answer-\(i)")
                        }
                    }
                    if session.wrong {
                        VStack(alignment: .leading, spacing: 16) {
                            Label("再记一次", systemImage: "arrow.clockwise").font(.headline).foregroundStyle(.orange)
                            Text(q.word.word).font(.title2.bold())
                            Text(q.word.translation)
                            audio(q.word)
                            Button("继续，稍后重试") { session.continueAfterWrong() }.buttonStyle(.borderedProminent)
                            Button("跳过重试") { session.continueAfterWrong(skip: true) }
                        }.paperCard().id("wrong-detail")
                    } else {
                        Button("不知道，查看解析") { typing = false; session.answer(0) }.font(.callout).padding(.vertical, 8)
                    }
                    if let message = model.audioMessage { Text(message).font(.caption).foregroundStyle(.secondary) }
                }.padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: session.wrong) { _, wrong in if wrong { withAnimation { proxy.scrollTo("wrong-detail", anchor: .bottom) } } }
            .onChange(of: session.current?.id) { _, _ in withAnimation { proxy.scrollTo("top", anchor: .top) } }
        }
    }

    private func card(_ q: Question) -> some View {
        GeometryReader { geometry in
            VStack(spacing: 24) {
                wordActions(q)
                Spacer(minLength: 8)
                Text(q.word.word).font(.system(size: 40, weight: .semibold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(2)
                if !q.word.phonetic.isEmpty { Text(q.word.phonetic).foregroundStyle(.secondary) }
                Text(q.word.translation).font(.title3).multilineTextAlignment(.center).lineLimit(6).minimumScaleFactor(0.8)
                audio(q.word)
                Button("详细释义") { detail = q.word }.font(.caption)
                Spacer(minLength: 8)
                HStack {
                    Button("上一个", systemImage: "arrow.down") { session.back() }.disabled(session.history.isEmpty)
                    Spacer()
                    Button("下一个", systemImage: "arrow.up") { nextCard(q) }.buttonStyle(.borderedProminent)
                }
                Text("上滑下一词 · 下滑回看\n停留时间用于判断熟悉程度").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 24).onEnded { value in
                    if value.translation.height < -geometry.size.height * 0.3 || value.velocity.height < -500 { nextCard(q) }
                    else if value.translation.height > geometry.size.height * 0.3 || value.velocity.height > 500 { session.back() }
                })
                .accessibilityAction(named: Text("下一个")) { session.answer(Learning.swipeQuality(milliseconds: 5000, review: model.state.reviews[q.word.id]), objective: false) }
                .accessibilityAction(named: Text("上一个")) { session.back() }
        }
    }
    private func nextCard(_ q: Question) { session.answer(Learning.swipeQuality(milliseconds: Int(Date().timeIntervalSince(session.startedAt) * 1000), review: model.state.reviews[q.word.id]), objective: false) }
    private func submit(_ q: Question) {
        guard !session.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        session.answer(Learning.typedCorrect(session.typed, word: q.word) ? (q.retry ? 3 : 4) : 0)
    }
    private func audio(_ word: Word) -> some View {
        HStack {
            Button("词音", systemImage: "speaker.wave.2") { model.speak(word) }
            Button("系统朗读") { model.speak(word, system: true) }
        }.buttonStyle(.bordered)
    }
}
