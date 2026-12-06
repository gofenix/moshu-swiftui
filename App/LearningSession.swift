import SwiftUI
import MoshuCore

@MainActor @Observable
final class LearningSession {
    let model: AppModel
    var questions: [Question] = []
    var index = 0
    var correct = 0
    var answered = 0
    var wrong = false
    var typed = ""
    var scored: Set<String> = []
    var startedAt = Date()
    var lastInteraction: Date?
    var activeSeconds = 0
    var history: [Question] = []
    var kindSerial = 0
    var queued: Set<String> = []
    private(set) var previousMode: String

    init(model: AppModel) {
        self.model = model
        previousMode = model.state.preferences.learningMode
        fillBuffer()
        resetPrompt()
    }

    var current: Question? { questions.indices.contains(index) ? questions[index] : nil }
    var finished: Bool { current == nil }

    private func nextKind(_ kinds: [QuestionKind]) -> QuestionKind {
        defer { kindSerial += 1 }
        return kinds[kindSerial % kinds.count]
    }

    func fillBuffer() {
        guard questions.count - index <= 5 else { return }
        let remaining = model.available.filter { !queued.contains($0.id) }
        let words = Learning.eligible(words: remaining, state: model.state, limit: 16 - questions.count + index)
        let kinds = Learning.kinds(model.state.preferences)
        questions += words.map { makeQuestion($0, kind: nextKind(kinds)) }
        queued.formUnion(words.map(\.id))
    }

    func preferencesChanged() {
        let mode = model.state.preferences.learningMode
        let returningFromCards = previousMode == "swipe"
        previousMode = mode
        guard mode != "swipe" else { return }
        let kinds = Learning.kinds(model.state.preferences)
        for i in index..<questions.count {
            if i == index && (!returningFromCards || wrong) { continue }
            let old = questions[i]
            questions[i] = makeQuestion(old.word, kind: nextKind(kinds), retry: old.retry)
        }
        if returningFromCards { typed = ""; startedAt = Date() }
    }

    func answer(_ quality: Int, objective: Bool = true) {
        guard let q = current, !wrong else { return }
        let now = Date()
        let elapsed = lastInteraction.map { max(1, min(60, Int(now.timeIntervalSince($0)))) } ?? 0
        let newSeconds = activeSeconds + elapsed
        if !q.retry && !scored.contains(q.word.id) {
            let day = Codec.dayKey(now)
            let saved = model.commit {
                $0.reviews[q.word.id] = ($0.reviews[q.word.id] ?? Review(wordId: q.word.id)).scheduled(quality: quality, now: now)
                $0.activity[day, default: 0] += 1
                $0.studyMinutes[day, default: 0] += newSeconds / 60
            }
            guard saved else { return }
            scored.insert(q.word.id); activeSeconds = newSeconds % 60
        }
        lastInteraction = now
        let countsAsAttempt = objective || !q.retry
        if countsAsAttempt { answered += 1 }
        if quality >= 3 && countsAsAttempt { correct += 1 }
        if quality < 3 && objective { wrong = true }
        else { advance() }
    }

    func continueAfterWrong(skip: Bool = false) {
        guard let q = current, wrong else { return }
        if !skip {
            let kinds = Learning.kinds(model.state.preferences).filter { $0 != q.kind }
            let retry = makeQuestion(q.word, kind: kinds.first ?? .spelling, retry: true)
            questions.insert(retry, at: min(questions.count, index + Int.random(in: 4...6)))
        }
        advance()
    }

    func back() {
        guard !wrong, let previous = history.popLast() else { return }
        let revisited = makeQuestion(previous.word, kind: previous.kind, retry: true)
        questions.insert(revisited, at: index)
        resetPrompt()
    }

    private func makeQuestion(_ word: Word, kind: QuestionKind, retry: Bool = false) -> Question {
        Learning.question(word, kind: kind, index: model.questionIndex, retry: retry)
    }

    private func advance() {
        if let q = current { history.append(q); if history.count > 64 { history.removeFirst() } }
        index += 1
        if index > 64 { questions.removeFirst(index); index = 0 }
        fillBuffer()
        resetPrompt()
    }
    private func resetPrompt() {
        wrong = false; typed = ""; startedAt = Date(); model.audio.stop()
        if let word = current?.word { model.speak(word) }
    }

    func removedChanged() {
        let old = current?.id
        if index < questions.count {
            questions.replaceSubrange(index..., with: questions[index...].filter { !model.state.removed.contains($0.word.id) })
        }
        fillBuffer()
        if old != current?.id { resetPrompt() }
    }
}
