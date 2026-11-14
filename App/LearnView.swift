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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .body) private var metaClearance: CGFloat = 28
    @ScaledMetric(relativeTo: .title) private var headingHeight: CGFloat = 96
    @Bindable var session: LearningSession
    @State private var removing = false
    @State private var selected: Int?
    @State private var dragDy: CGFloat = 0
    @State private var turningPage = false
    @State private var answerTask: Task<Void, Never>?
    @FocusState private var typing: Bool
    private var cards: Bool { model.state.preferences.learningMode == "swipe" }
    /// One key per visible state, so every switch has a decided transition
    /// instead of the default hard swap.
    private var stageKey: String {
        guard let q = session.current else { return "empty" }
        return "\(q.id)-\(session.wrong ? "correct" : "ask")"
    }
    var body: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                if let q = session.current {
                    if session.wrong { wrongDetail(q).transition(reduceMotion ? .identity : .paperReveal) }
                    else if cards { card(q).transition(.opacity) }
                    else { quiz(q).transition(.opacity) }
                } else { empty.transition(.opacity) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reduceMotion || cards ? nil : session.wrong ? Motion.reveal : Motion.swap, value: stageKey)
            .animation(reduceMotion ? nil : Motion.swap, value: cards)
            if session.current != nil {
                GlassIconButton(icon: cards ? "quiz_outlined" : "swipe_vertical_rounded", label: cards ? "切换到选择题" : "切换到卡片", color: Theme.muted) {
                    guard !turningPage else { return }
                    answerTask?.cancel(); selected = nil
                    model.commit { $0.preferences.learningMode = cards ? "quiz" : "swipe" }
                }
                .contentTransition(.symbolEffect(.replace))
                .animation(reduceMotion ? nil : Motion.chrome, value: cards)
                .padding(.trailing, 12).padding(.top, 8)
                .transition(.opacity)
            }
        }.padding(.bottom, metaClearance)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { cardMeta }
            .onChange(of: model.state.preferences) { session.preferencesChanged() }
            .onChange(of: model.state.removed) { session.removedChanged() }
            .onChange(of: session.current?.id) { dragDy = 0; turningPage = false; selected = nil; typing = session.current?.kind == .spelling && !cards }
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
            MIcon(name: "inbox_outlined", size: 38).foregroundStyle(Theme.subtle)
            Text(verbatim: "当前没有待学单词").font(Theme.paperFont(20, weight: .semibold)).padding(.top, 16)
            Text(verbatim: "可以去阅读巩固，或选择其他词书").font(Theme.paperFont(14)).foregroundStyle(Theme.muted).padding(.top, 8)
            HStack(spacing: 12) {
                OutlineButton(title: "去阅读", icon: "menu_book_outlined") { model.destination = .reading }
                PrimaryButton(title: "选择词书", icon: "library_books_outlined") { model.destination = .books }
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
                                    MIcon(name: "keyboard_rounded").foregroundStyle(Theme.muted)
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
                                            HStack(spacing: 12) {
                                                Text(verbatim: String(UnicodeScalar(65 + i)!)).font(Theme.serif(18, bold: false))
                                                    .foregroundStyle((picked || (revealed && isCorrect)) ? Theme.surface : Theme.ink)
                                                    .frame(width: 36, height: 36)
                                                    .background((picked || (revealed && isCorrect)) ? tone : Theme.mutedSurface, in: Circle())
                                                Text(verbatim: Learning.cjkPunctuation(option)).font(Theme.paperFont(17)).lineSpacing(4).multilineTextAlignment(.leading)
                                                    .foregroundStyle((picked || (revealed && isCorrect)) ? tone : Theme.ink)
                                                Spacer(minLength: 0)
                                                if revealed && isCorrect {
                                                    MIcon(name: "check_circle_rounded", size: 20).foregroundStyle(Theme.section)
                                                } else if picked {
                                                    MIcon(name: "cancel_rounded", size: 20).foregroundStyle(Theme.danger)
                                                }
                                            }.padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 64)
                                                .contentShape(RoundedRectangle(cornerRadius: 14))
                                                .background {
                                                    ZStack {
                                                        PaperSurface(cornerRadius: 14)
                                                        if revealed && isCorrect {
                                                            RoundedRectangle(cornerRadius: 14).fill(Theme.section.opacity(0.14))
                                                        } else if picked {
                                                            RoundedRectangle(cornerRadius: 14).fill(Theme.danger.opacity(0.12))
                                                        }
                                                    }
                                                }
                                                .overlay(RoundedRectangle(cornerRadius: 14).stroke((picked || (revealed && isCorrect)) ? tone : .clear, lineWidth: 1.1))
                                                .opacity(revealed && !picked && !isCorrect ? 0.4 : 1)
                                                .animation(reduceMotion ? nil : Motion.selection, value: selected)
                                        }.buttonStyle(ReplicaPressStyle()).disabled(selected != nil).accessibilityIdentifier("answer-\(i)")
                                    }
                                }
                            }
                        }
                    }.id(q.id).transition(reduceMotion ? .identity : .paperForward)
                }.padding(.bottom, 24).frame(maxHeight: .infinity)
            }
        }.padding(.horizontal, 24)
    }
    @ViewBuilder private func prompt(_ q: Question) -> some View {
        switch q.kind {
        case .meaning:
            VStack(spacing: 0) {
                wordHeader(q.word)
                Text(verbatim: "最符合该单词意思的是？").font(Theme.paperFont(16)).foregroundStyle(Theme.ink).padding(.top, 20)
            }
        case .word:
            VStack(spacing: 12) { meaning(q.word).frame(height: headingHeight); Text(verbatim: "选择对应的英文").font(Theme.paperFont(13, weight: .medium)).foregroundStyle(Theme.subtle) }
        case .listening:
            VStack(spacing: 16) { largePlay(q.word).frame(height: headingHeight); Text(verbatim: "点击播放发音").font(Theme.paperFont(13, weight: .medium)).foregroundStyle(Theme.subtle) }
        case .spelling:
            if typing {
                HStack(spacing: 8) {
                    meaning(q.word)
                    play(q.word)
                }.frame(minHeight: 60)
            } else {
                VStack(spacing: 0) {
                    meaning(q.word).frame(height: headingHeight); largePlay(q.word).padding(.top, 16)
                    Text(verbatim: "听音或根据释义拼写").font(Theme.paperFont(13, weight: .medium)).foregroundStyle(Theme.muted).padding(.top, 12)
                }
            }
        }
    }
    private func wordTitle(_ word: Word, identifier: String = "question-prompt") -> some View {
        Text(verbatim: word.word).font(Theme.serif(Theme.fittedSize(word.word))).tracking(-Theme.fittedSize(word.word) * 0.021)
            .lineLimit(1).minimumScaleFactor(0.3).frame(maxWidth: .infinity).accessibilityIdentifier(identifier)
    }
    /// Shared optical header: word → phonetic → play. Quiz, card, and reveal keep this stack fixed.
    private func wordHeader(_ word: Word, identifier: String = "question-prompt") -> some View {
        VStack(spacing: 0) {
            wordTitle(word, identifier: identifier).frame(height: headingHeight * 0.62, alignment: .bottom)
            if !word.phonetic.isEmpty {
                Text(verbatim: word.phonetic)
                    .font(Theme.paperFont(15))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 8)
            }
            play(word).padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
    }
    /// Control-layer advance: glass capsule over the paper, not another body sentence.
    private var continueControl: some View {
        Group {
            if !reduceTransparency, contrast != .increased {
                Button { session.continueAfterWrong() } label: {
                    Text(verbatim: "继续")
                        .font(Theme.paperFont(17, weight: .semibold))
                        .tracking(2)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 52)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
            } else {
                Button { session.continueAfterWrong() } label: {
                    Text(verbatim: "继续")
                        .font(Theme.paperFont(17, weight: .semibold))
                        .tracking(2)
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 52)
                        .chromeSurface(in: Capsule(), interactive: true, tintOpacity: 0.06)
                }
                .buttonStyle(ReplicaPressStyle())
            }
        }
        .accessibilityLabel("继续")
        .accessibilityIdentifier("continue-after-wrong")
    }
    private func meaning(_ word: Word) -> some View {
        let text = Learning.displayMeaning(word.translation)
        return Text(verbatim: text).font(Theme.paperFont(Theme.fittedSize(text, base: 26, reference: 12), weight: .medium)).lineSpacing(8)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16).accessibilityIdentifier("question-prompt")
    }
    private func play(_ word: Word) -> some View { GlassIconButton(icon: "volume_up_outlined", label: "播放发音") { model.speak(word) } }
    private func largePlay(_ word: Word) -> some View {
        Button { model.speak(word) } label: {
            MIcon(name: "volume_up_rounded", size: 48).foregroundStyle(Theme.primary).frame(width: 120, height: 120)
                .chromeSurface(in: Circle(), interactive: true)
        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("播放发音")
    }
    private func wrongDetail(_ q: Question) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)
            VStack(spacing: 0) {
                wordHeader(q.word)
                // Quiet book page: no diagnostic banners. Miss/correct already lived on the options.
                Text(verbatim: Learning.displayMeaning(q.word.translation))
                    .font(Theme.paperFont(18, weight: .medium)).lineSpacing(7)
                    .multilineTextAlignment(.center)
                    .padding(.top, 28)
                    .accessibilityIdentifier("reveal-meaning")
                example(q.word)
                HStack(spacing: 0) {
                    Button { model.favorite(q.word.id) } label: {
                        Text(verbatim: model.state.favorites.contains(q.word.id) ? "已收藏" : "收藏")
                            .font(Theme.paperFont(14, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.section)
                    .accessibilityIdentifier("favorite-word")
                    Text(verbatim: "  ·  ").font(Theme.paperFont(14)).foregroundStyle(Theme.subtle)
                    Button { removing = true } label: {
                        Text(verbatim: "移出本轮").font(Theme.paperFont(14, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("remove-word")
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

    private func card(_ q: Question) -> some View {
        GeometryReader { geometry in
            let height = geometry.size.height, previous = session.history.last
            let next = session.questions.indices.contains(session.index + 1) ? session.questions[session.index + 1] : nil
            ZStack {
                if let previous { cardPage(previous.word, animated: false).offset(y: -height + dragDy).accessibilityHidden(true) }
                cardPage(q.word, animated: true).offset(y: dragDy)
                if let next { cardPage(next.word, animated: false).offset(y: height + dragDy).accessibilityHidden(true) }
            }.frame(width: geometry.size.width, height: height).clipped().contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 6).onChanged { value in
                    guard !turningPage else { return }
                    let raw = value.translation.height
                    let atEdge = raw > 0 && previous == nil || raw < 0 && next == nil
                    dragDy = atEdge ? (raw < 0 ? -1 : 1) * (1 - 1 / (abs(raw) * 0.34 / height + 1)) * height : raw
                }.onEnded { value in
                    guard !turningPage else { return }
                    // Need real travel so a 18pt nudge cannot turn the page, but
                    // keep ordinary flicks (XCTest swipeUp included) decisive.
                    let travel = value.translation.height
                    let projected = travel + value.velocity.height * 0.22
                    let forward = next != nil && travel < -20 && (projected < -height * 0.18 || value.velocity.height < -580)
                    let backward = previous != nil && travel > 20 && (projected > height * 0.18 || value.velocity.height > 580)
                    guard forward || backward else { withAnimation(reduceMotion ? nil : Motion.pageReturn) { dragDy = 0 }; return }
                    turningPage = true
                    withAnimation(reduceMotion ? nil : Motion.pageTurn, completionCriteria: .removed) {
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
    private func cardPage(_ word: Word, animated: Bool) -> some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: geometry.size.height * 0.14)
                    wordHeader(word, identifier: animated ? "question-prompt" : "adjacent-word")
                    if !word.pos.isEmpty { Text(verbatim: word.pos).font(Theme.paperFont(13)).foregroundStyle(Theme.subtle).padding(.top, 10) }
                    VStack(spacing: 0) { ForEach(word.translations.isEmpty ? [word.translation] : word.translations, id: \.self) { Text(verbatim: Learning.displayMeaning($0)).font(Theme.paperFont(18, weight: .medium)).lineSpacing(6).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, 4) } }.padding(.top, 24)
                    example(word, top: 20)
                }.frame(maxWidth: .infinity)
            }.scrollDisabled(true)
        }.padding(.horizontal, 24)
    }
    @ViewBuilder private func example(_ word: Word, top: CGFloat = 24) -> some View {
        if !word.exampleEn.isEmpty {
            PaperCard(padding: 16) { VStack(alignment: .leading, spacing: 8) { Text(verbatim: word.exampleEn).font(Theme.serif(14, bold: false)).lineSpacing(6); if !word.exampleCn.isEmpty { Text(verbatim: word.exampleCn).font(Theme.paperFont(13)).foregroundStyle(Theme.muted).lineSpacing(5) } } }.padding(.top, top)
        }
    }
    // Correct = ochre seal; wrong = muted brick. Same ink family, opposite temperature.
    private func feedbackTone(correct: Bool) -> Color { correct ? Theme.section : Theme.danger }
    private func optionColor(_ i: Int, _ q: Question) -> Color { selected == i ? feedbackTone(correct: i == q.correctIndex) : Theme.muted }
    private func choose(_ i: Int, _ q: Question) {
        guard selected == nil else { return }; selected = i
        let correct = i == q.correctIndex
        UIImpactFeedbackGenerator(style: correct ? .light : .heavy).impactOccurred()
        answerTask = Task { @MainActor in
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(correct ? 480 : 320)) }
            guard !Task.isCancelled, session.current?.id == q.id else { return }
            session.answer(correct ? (q.retry ? 3 : 4) : 0)
        }
    }
    private func nextCard(_ q: Question) { session.answer(Learning.swipeQuality(milliseconds: Int(Date().timeIntervalSince(session.startedAt) * 1000), review: model.state.reviews[q.word.id]), objective: false) }
    private func submit(_ q: Question) { guard !session.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }; typing = false; session.answer(Learning.typedCorrect(session.typed, word: q.word) ? (q.retry ? 3 : 4) : 0) }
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
            Text(verbatim: label)
                .font(Theme.paperFont(11.5))
                .tracking(1.8)
                .foregroundStyle(contrast == .increased ? Theme.ink : mastered ? Theme.section.opacity(0.9) : Theme.muted)
            Text(verbatim: "·").font(Theme.paperFont(11.5)).foregroundStyle(contrast == .increased ? Theme.ink : Theme.divider)
            Text(verbatim: "\(position) / \(total)")
                .font(Theme.paperFont(11.5))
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
