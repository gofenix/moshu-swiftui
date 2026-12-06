import SwiftUI
import MoshuCore

struct LearnView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: LearningSession?
    var body: some View {
        Group { if let session { SessionView(session: session) } else { ProgressView().tint(Theme.primary) } }
            .background(Color.clear)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var metaClearance: CGFloat = 28
    @ScaledMetric(relativeTo: .title) private var headingHeight: CGFloat = 96
    @Bindable var session: LearningSession
    @State private var removing = false
    @State private var selected: Int?
    @State private var dragDy: CGFloat = 0
    @State private var crossedDetent = false
    @State private var turningPage = false
    @State private var answerTask: Task<Void, Never>?
    @FocusState private var typing: Bool
    private var cards: Bool { model.state.preferences.learningMode == "swipe" }
    private let paperForward = AnyTransition.asymmetric(insertion: .offset(y: 26).combined(with: .opacity),
                                                        removal: .offset(y: -18).combined(with: .opacity))
    private let paperReveal = AnyTransition.asymmetric(insertion: .scale(scale: 0.985).combined(with: .opacity), removal: .opacity)
    private var stageKey: String {
        guard let q = session.current else { return "empty" }
        return "\(q.id)-\(session.wrong ? "correct" : "ask")"
    }
    var body: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                if let q = session.current {
                    if session.wrong { wrongDetail(q).transition(reduceMotion ? .identity : paperReveal) }
                    else if cards { card(q).transition(.opacity) }
                    else { quiz(q).transition(.opacity) }
                } else { empty.transition(.opacity) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reduceMotion || cards ? nil : Motion.swap, value: stageKey)
            .animation(reduceMotion ? nil : Motion.swap, value: cards)
            if session.current != nil {
                GlassIconButton(icon: cards ? "questionmark.circle" : "hand.draw", label: cards ? "切换到选择题" : "切换到卡片", color: Theme.muted) {
                    guard !turningPage else { return }
                    Haptics.select()
                    answerTask?.cancel(); selected = nil; dragDy = 0; crossedDetent = false
                    model.commit { $0.preferences.learningMode = cards ? "quiz" : "swipe" }
                }
                .contentTransition(.symbolEffect(.replace))
                .animation(reduceMotion ? nil : Motion.chrome, value: cards)
                .padding(.trailing, 24).padding(.top, 16)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 6) {
                paperText("墨书", 28, weight: .medium)
                Text(verbatim: model.book?.name ?? "单词").font(.system(size: 12)).foregroundStyle(Theme.muted).lineLimit(1)
            }.padding(.leading, 24).padding(.trailing, 72).padding(.top, 12).allowsHitTesting(false)
        }.padding(.bottom, metaClearance)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { cardMeta }
            .onChange(of: model.state.preferences) { session.preferencesChanged() }
            .onChange(of: model.state.removed) { session.removedChanged() }
            .onChange(of: session.current?.id) { dragDy = 0; crossedDetent = false; turningPage = false; selected = nil; typing = session.current?.kind == .spelling && !cards }
            .onDisappear { answerTask?.cancel(); model.audio.stop() }
            .alert("移除该词？", isPresented: $removing) {
                Button("取消", role: .cancel) {}
                Button("移除", role: .destructive) { if let q = session.current { model.remove(q.word.id) } }
            } message: { Text(verbatim: "「\(session.current?.word.word ?? "")」将不再出现在学习队列中，可在设置中恢复。") }
    }
    @ViewBuilder private var cardMeta: some View {
        if let q = session.current, !session.wrong {
            CardMetaLine(label: model.state.reviews[q.word.id]?.mastery ?? "新词", position: session.index + 1, total: session.questions.count)
                .animation(reduceMotion ? nil : Motion.swap, value: session.index)
                .allowsHitTesting(false)
        }
    }
    private var empty: some View {
        VStack(spacing: 0) {
            symbol("tray", size: 38).foregroundStyle(Theme.subtle)
            paperText("当前没有待学单词", 20, weight: .semibold).padding(.top, 16)
            paperText("可以去阅读巩固，或选择其他词书", 14).foregroundStyle(Theme.muted).padding(.top, 8)
            HStack(spacing: 12) {
                Button { model.destination = .reading } label: {
                    HStack(spacing: 8) {
                        symbol("book", size: 18)
                        Text("去阅读").font(.system(size: 14, weight: .medium))
                    }.foregroundStyle(Theme.primary).padding(.horizontal, 16).frame(minHeight: 44).paperOutline()
                }.buttonStyle(ReplicaPressStyle())
                PrimaryButton(title: "选择词书", icon: "books.vertical") { model.destination = .books }
            }.padding(.top, 24)
        }.padding(.horizontal, 24).padding(.bottom, 32).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func quiz(_ q: Question) -> some View {
        GeometryReader { geometry in
            let compactSpelling = typing && q.kind == .spelling
            let promptHeight = compactSpelling
                ? max(112, geometry.size.height * 0.28)
                : max(geometry.size.height * 0.34, headingHeight + 110)
            // Every question kind and the card share the primary line's center.
            // Supporting copy flows below it; it never changes the page anchor.
            VStack(spacing: 0) {
                Color.clear.frame(height: compactSpelling ? 80 : geometry.size.height * 0.14)
                ScrollView {
                    ZStack(alignment: .top) {
                        prompt(q).id(q.id).transition(.opacity)
                    }.frame(maxWidth: .infinity)
                }.frame(height: promptHeight)
                ZStack {
                    Group {
                        if q.kind == .spelling {
                            VStack(spacing: 12) {
                                Spacer(minLength: 0)
                                HStack {
                                    symbol("keyboard").foregroundStyle(Theme.muted)
                                    TextField("输入英文单词", text: $session.typed).multilineTextAlignment(.center).focused($typing)
                                        .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done)
                                        .onSubmit { submit(q) }.accessibilityIdentifier("spelling-answer")
                                }.padding(16).background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.divider, lineWidth: 0.8))
                                PrimaryButton(title: "确认", height: 52, enabled: selected == nil) { submit(q) }
                            }
                        } else {
                            ScrollView {
                                VStack(spacing: 12) {
                                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                                        Button { choose(i, q) } label: {
                                            let isCorrect = i == q.correctIndex
                                            let picked = selected == i
                                            let revealed = selected != nil
                                            let tone = feedbackTone(correct: isCorrect)
                                            let highlighted = picked || (revealed && isCorrect)
                                            HStack(spacing: 10) {
                                                Text(verbatim: String(UnicodeScalar(65 + i)!)).font(Theme.serif(17, bold: highlighted))
                                                    .foregroundStyle(highlighted ? tone : Theme.subtle)
                                                    .frame(width: 24)
                                                Rectangle().fill(Theme.divider.opacity(0.7)).frame(width: 0.5, height: 18)
                                                    .accessibilityHidden(true)
                                                paperText(Learning.cjkPunctuation(option), 17).lineSpacing(4).multilineTextAlignment(.leading)
                                                    .foregroundStyle(highlighted ? tone : Theme.ink)
                                                Spacer(minLength: 0)
                                                if revealed && isCorrect {
                                                    symbol("checkmark.circle.fill", size: 20).foregroundStyle(Theme.primary)
                                                } else if picked {
                                                    symbol("xmark.circle.fill", size: 20).foregroundStyle(Theme.danger)
                                                }
                                            }.padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 64)
                                                .contentShape(RoundedRectangle(cornerRadius: 10))
                                                .background {
                                                    PaperSurface(cornerRadius: 10, tint: highlighted ? tone.opacity(0.08) : .clear)
                                                }
                                                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(highlighted ? tone : .clear, lineWidth: 1) }
                                                .opacity(revealed && !picked && !isCorrect ? 0.4 : 1)
                                                .animation(reduceMotion ? nil : Motion.selection, value: selected)
                                                .modifier(IncorrectAnswerShake(progress: !reduceMotion && picked && !isCorrect ? 1 : 0))
                                                .animation(reduceMotion ? nil : .linear(duration: 0.24), value: picked && !isCorrect)
                                        }.buttonStyle(ReplicaPressStyle()).disabled(selected != nil).accessibilityIdentifier("answer-\(i)")
                                    }
                                }
                            }
                        }
                    }.id(q.id).transition(reduceMotion ? .identity : paperForward)
                }.padding(.bottom, 24).frame(maxHeight: .infinity)
            }
        }.padding(.horizontal, 24)
    }
    @ViewBuilder private func prompt(_ q: Question) -> some View {
        switch q.kind {
        case .meaning:
            VStack(spacing: 0) {
                wordHeader(q.word)
                paperText("最符合该单词意思的是？", 16).foregroundStyle(Theme.ink).padding(.top, 20)
            }
        case .word:
            VStack(spacing: 12) { meaning(q.word).frame(height: headingHeight); paperText("选择对应的英文", 13, weight: .medium).foregroundStyle(Theme.subtle) }
        case .listening:
            VStack(spacing: 16) { largePlay(q.word).frame(height: headingHeight); paperText("点击播放发音", 13, weight: .medium).foregroundStyle(Theme.subtle) }
        case .spelling:
            if typing {
                HStack(spacing: 8) {
                    meaning(q.word)
                    play(q.word)
                }.frame(minHeight: 60)
            } else {
                VStack(spacing: 0) {
                    meaning(q.word).frame(height: headingHeight); largePlay(q.word).padding(.top, 16)
                    paperText("听音或根据释义拼写", 13, weight: .medium).foregroundStyle(Theme.muted).padding(.top, 12)
                }
            }
        }
    }
    private func wordTitle(_ word: Word, identifier: String = "question-prompt") -> some View {
        Text(verbatim: word.word).font(Theme.serif(Theme.fittedSize(word.word, base: 48), bold: false)).tracking(-Theme.fittedSize(word.word) * 0.021)
            .lineLimit(1).minimumScaleFactor(0.3).frame(maxWidth: .infinity).accessibilityIdentifier(identifier)
    }
    /// Quiz and card share the title slot; accessories only occupy space below it.
    private func wordHeader(_ word: Word, identifier: String = "question-prompt", interactive: Bool = true) -> some View {
        VStack(spacing: 0) {
            wordTitle(word, identifier: identifier).frame(height: headingHeight * 0.62, alignment: .bottom)
            PronunciationPill(phonetic: word.phonetic, interactive: interactive) { model.speak(word) }
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
    }
    private var continueControl: some View {
        PrimaryButton(title: "继续") { session.continueAfterWrong() }.accessibilityIdentifier("continue-after-wrong")
    }
    private func meaning(_ word: Word) -> some View {
        let text = Learning.displayMeaning(word.translation)
        return paperText(text, Theme.fittedSize(text, base: 26, reference: 12), weight: .medium).lineSpacing(8)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16).accessibilityIdentifier("question-prompt")
    }
    private func play(_ word: Word) -> some View { PronunciationPill(phonetic: "") { model.speak(word) } }
    private func largePlay(_ word: Word) -> some View {
        Button { Haptics.tap(); model.speak(word) } label: {
            symbol("speaker.wave.2.fill", size: 48).foregroundStyle(Theme.primary).frame(width: 120, height: 120)
                .contentShape(Circle())
                .chromeSurface(in: Circle(), interactive: true)
        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("播放发音")
    }
    private func wrongDetail(_ q: Question) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)
            VStack(spacing: 0) {
                wordHeader(q.word)
                Rectangle().fill(Theme.ink.opacity(0.25)).frame(width: 36, height: 0.5)
                    .padding(.top, 16).accessibilityHidden(true)
                // Miss/correct already lived on the options.
                paperText(Learning.displayMeaning(q.word.translation), 18, weight: .medium).lineSpacing(7)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
                    .accessibilityIdentifier("reveal-meaning")
                example(q.word)
                HStack(spacing: 0) {
                    detailAction(model.state.favorites.contains(q.word.id) ? "已收藏" : "收藏", color: Theme.primary, id: "favorite-word") {
                        model.favorite(q.word.id)
                    }
                    paperText("  ·  ", 14).foregroundStyle(Theme.subtle)
                    detailAction("移出本轮", color: Theme.muted, id: "remove-word") { removing = true }
                }
                .padding(.top, 20)
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 8)
            continueControl
                .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
    }

    private func detailAction(_ title: String, color: Color, id: String, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            paperText(title, 14, weight: .medium).padding(.horizontal, 8)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
            .buttonStyle(.plain).foregroundStyle(color).accessibilityIdentifier(id)
    }

    private func card(_ q: Question) -> some View {
        GeometryReader { geometry in
            let height = geometry.size.height, previous = session.history.last
            let next = session.questions.indices.contains(session.index + 1) ? session.questions[session.index + 1] : nil
            let p = min(1, abs(dragDy) / max(1, height))
            ZStack {
                if let previous { adjacentPage(previous.word, progress: p, offset: -height + dragDy) }
                cardPage(q.word, animated: true)
                    .scaleEffect(reduceMotion ? 1 : 1 - p * 0.035)
                    .opacity(reduceMotion ? 1 : 1 - p * 0.14)
                    .offset(y: dragDy)
                if let next { adjacentPage(next.word, progress: p, offset: height + dragDy) }
            }.frame(width: geometry.size.width, height: height).clipped().contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 6).onChanged { value in
                    guard !turningPage else { return }
                    let raw = value.translation.height
                    let atEdge = raw > 0 && previous == nil || raw < 0 && next == nil
                    dragDy = atEdge ? (raw < 0 ? -1 : 1) * (1 - 1 / (abs(raw) * 0.34 / max(1, height) + 1)) * height : raw
                    if !atEdge && !crossedDetent && abs(dragDy) > height * 0.14 {
                        crossedDetent = true
                        Haptics.pageDetent()
                    }
                }.onEnded { value in
                    crossedDetent = false
                    guard !turningPage else { return }
                    // Need real travel so a 18pt nudge cannot turn the page, but
                    // keep ordinary flicks (XCTest swipeUp included) decisive.
                    let travel = value.translation.height
                    let projected = travel + value.velocity.height * 0.22
                    let forward = next != nil && travel < -20 && (projected < -height * 0.18 || value.velocity.height < -580)
                    let backward = previous != nil && travel > 20 && (projected > height * 0.18 || value.velocity.height > 580)
                    guard forward || backward else { withAnimation(reduceMotion ? nil : Motion.pageReturn) { dragDy = 0 }; return }
                    turningPage = true
                    withAnimation(reduceMotion ? nil : Motion.swap, completionCriteria: .removed) {
                        dragDy = forward ? -height : height
                    } completion: {
                        if forward { nextCard(q) } else { session.back() }
                        var transaction = Transaction(); transaction.disablesAnimations = true
                        withTransaction(transaction) { dragDy = 0; turningPage = false }
                    }
                })
                .accessibilityAction(named: Text(verbatim: "下一个")) { session.answer(Learning.swipeQuality(milliseconds: 5000, review: model.state.reviews[q.word.id]), objective: false) }
                .accessibilityAction(named: Text(verbatim: "上一个")) { session.back() }
        }
    }
    private func adjacentPage(_ word: Word, progress: CGFloat, offset: CGFloat) -> some View {
        cardPage(word, animated: false)
            .scaleEffect(reduceMotion ? 1 : 0.965 + progress * 0.035)
            .opacity(reduceMotion ? 1 : 0.72 + progress * 0.28)
            .offset(y: offset).allowsHitTesting(false).accessibilityHidden(true)
    }

    private func cardPage(_ word: Word, animated: Bool) -> some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: geometry.size.height * 0.14)
                    wordHeader(word, identifier: animated ? "question-prompt" : "adjacent-word", interactive: animated)
                    if !word.pos.isEmpty { paperText(word.pos, 13).foregroundStyle(Theme.subtle).padding(.top, 10) }
                    VStack(spacing: 0) { ForEach(word.translations.isEmpty ? [word.translation] : word.translations, id: \.self) { paperText(Learning.displayMeaning($0), 18, weight: .medium).lineSpacing(6).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, 4) } }.padding(.top, 24)
                    example(word, top: 20)
                }.frame(maxWidth: .infinity)
            }.scrollDisabled(true)
        }.padding(.horizontal, 24)
    }
    @ViewBuilder private func example(_ word: Word, top: CGFloat = 24) -> some View {
        if !word.exampleEn.isEmpty {
            PaperCard(padding: 16, spacing: 8, alignment: .leading) {
                Text(verbatim: word.exampleEn).font(Theme.serif(14, bold: false)).lineSpacing(6)
                if !word.exampleCn.isEmpty { paperText(word.exampleCn, 13).foregroundStyle(Theme.muted).lineSpacing(5) }
            }.padding(.top, top)
        }
    }
    // Ink blue confirms; a warm red plus the result icon marks a mistake.
    private func feedbackTone(correct: Bool) -> Color { correct ? Theme.primary : Theme.danger }
    private func choose(_ i: Int, _ q: Question) {
        guard selected == nil else { return }; selected = i
        let correct = i == q.correctIndex
        Haptics.answer(correct: correct)
        answerTask = Task { @MainActor in
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(correct ? 120 : 250)) }
            guard !Task.isCancelled, session.current?.id == q.id else { return }
            session.answer(correct ? (q.retry ? 3 : 4) : 0)
        }
    }
    private func nextCard(_ q: Question) { session.answer(Learning.swipeQuality(milliseconds: Int(Date().timeIntervalSince(session.startedAt) * 1000), review: model.state.reviews[q.word.id]), objective: false) }
    private func submit(_ q: Question) {
        guard !session.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        typing = false
        let correct = Learning.typedCorrect(session.typed, word: q.word)
        Haptics.answer(correct: correct)
        session.answer(correct ? (q.retry ? 3 : 4) : 0)
    }
}

// Transform the existing option label in place, preserving its accessible text.
private struct IncorrectAnswerShake: GeometryEffect {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let x = -4 * sin(progress * .pi * 6) * (1 - progress)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: 0))
    }
}

private struct PronunciationPill: View {
    let phonetic: String
    var interactive = true
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = 0

    var body: some View {
        if interactive {
            Button {
                Haptics.tap()
                if !reduceMotion { pulse += 1 }
                action()
            } label: {
                label.chromeSurface(in: Capsule(), interactive: true)
            }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("播放发音")
        } else {
            label.background(Theme.surface, in: Capsule())
        }
    }

    private var label: some View {
        HStack(spacing: 8) {
            if !phonetic.isEmpty { paperText(phonetic, 14.5).foregroundStyle(Theme.muted) }
            let speaker = symbol("speaker.wave.2", size: 15).foregroundStyle(Theme.primary)
            if reduceMotion { speaker }
            else { speaker.symbolEffect(.variableColor.iterative, options: .repeat(1), value: pulse) }
            if phonetic.isEmpty { paperText("发音", 14.5).foregroundStyle(Theme.muted) }
        }
        .padding(.horizontal, phonetic.isEmpty ? 14 : 16)
        .frame(minHeight: 44).contentShape(Capsule())
    }
}

// 掌握程度是页脚的批注，不是卡片里的仪表：
// 一行宋体小字（档位 · 第几 / 共几），没有进度条、没有三色灯、不做涨满动画。
private struct CardMetaLine: View {
    let label: String
    let position: Int
    let total: Int
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var mastered: Bool { ["认识", "熟悉"].contains(label) }
    var body: some View {
        HStack(spacing: 8) {
            paperText(label, 11.5)
                .tracking(1.8)
                .foregroundStyle(contrast == .increased ? Theme.ink : mastered ? Theme.primary.opacity(0.9) : Theme.muted)
            paperText("·", 11.5).foregroundStyle(contrast == .increased ? Theme.ink : Theme.divider)
            paperText("\(position) / \(total)", 11.5)
                .monospacedDigit()
                .tracking(0.6)
                .foregroundStyle(contrast == .increased ? Theme.ink : Theme.subtle)
                // The queue number slides, it never blinks: digits roll like a page counter.
                .contentTransition(.numericText())
        }
        .padding(.bottom, 10)
        // Refresh the UIKit variable-font instance when Dynamic Type changes.
        .id(dynamicTypeSize)
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("掌握程度：\(label)")
        .accessibilityValue("队列第 \(position) 张，当前共 \(total) 张")
        .accessibilityIdentifier("learning-meta-line")
    }
}
