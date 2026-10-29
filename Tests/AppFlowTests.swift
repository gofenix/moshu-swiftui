import Foundation
import Testing
import MoshuCore
import UIKit
import CoreText
@testable import Moshu

@MainActor struct AppFlowTests {
    @Test func bundledPaperFontUsesRealVariationWeights() throws {
        // Inspect the font CoreText actually resolves, not just our input descriptor.
        let body = Theme.paperUIFont(17)
        let emphasis = Theme.paperUIFont(17, weight: .medium)
        let display = Theme.paperUIFont(28)
        let axis = NSNumber(value: 0x77676874)
        let bodyAxes = try #require(CTFontCopyVariation(body as CTFont) as? [NSNumber: NSNumber])
        let emphasisAxes = try #require(CTFontCopyVariation(emphasis as CTFont) as? [NSNumber: NSNumber])
        let displayAxes = try #require(CTFontCopyVariation(display as CTFont) as? [NSNumber: NSNumber])
        #expect(body.fontName.contains("NotoSerifSC"))
        #expect(bodyAxes[axis]?.doubleValue == 400)
        #expect(emphasisAxes[axis]?.doubleValue == 500)
        // CoreText omits an axis from the instance dictionary when it equals
        // the font's default. Resolve that default from the bundled font itself.
        let axes = try #require(CTFontCopyVariationAxes(display as CTFont) as? [[String: Any]])
        let weightAxis = try #require(axes.first { ($0[kCTFontVariationAxisIdentifierKey as String] as? NSNumber) == axis })
        let defaultWeight = try #require(weightAxis[kCTFontVariationAxisDefaultValueKey as String] as? NSNumber)
        #expect((displayAxes[axis] ?? defaultWeight).doubleValue == 200)
        #expect(CTFontGetGlyphCount(body as CTFont) > 20000)
    }
    @Test func wrongRetryAndBackNeverDoubleCount() throws {
        let root = temporary(); defer { try? FileManager.default.removeItem(at: root) }
        let model = AppModel(directory: root, audioEnabled: false)
        let session = LearningSession(model: model)
        let first = try #require(session.current)
        session.answer(0)
        #expect(session.wrong)
        #expect(model.state.reviews[first.word.id]?.repetitions == 0)
        session.continueAfterWrong()
        let retryIndex = try #require(session.questions.firstIndex { $0.word.id == first.word.id && $0.retry })
        let retry = session.questions[retryIndex]
        #expect(retry.kind != first.kind)
        while session.index < retryIndex { session.answer(4) }
        let before = model.state
        session.answer(3)
        #expect(model.state == before)
        let attempts = session.answered, correct = session.correct
        session.back()
        session.answer(4, objective: false)
        #expect(model.state == before)
        #expect(session.answered == attempts && session.correct == correct)
        #expect(try model.disk.load() == model.state)
    }

    @Test func queueRefillsBeyondFirstSixteenAndModesStayValid() throws {
        let root = temporary(); defer { try? FileManager.default.removeItem(at: root) }
        let model = AppModel(directory: root, audioEnabled: false)
        let session = LearningSession(model: model)
        #expect(session.questions.count == 16)
        for _ in 0..<25 { session.answer(4) }
        #expect(!session.finished && session.scored.count == 25)
        #expect(model.state.activity[Codec.dayKey(Date())] == 25)
        model.commit { $0.preferences.learningMode = "swipe" }
        let currentID = session.current?.id
        session.preferencesChanged()
        #expect(session.current?.id == currentID && session.previousMode == "swipe")
        model.commit { $0.preferences.learningMode = "quiz"; $0.preferences.spellingEnabled = true; $0.preferences.listeningEnabled = true }
        session.preferencesChanged()
        for q in session.questions.dropFirst(session.index) {
            #expect(q.kind == .spelling || q.options.count == 4)
        }
    }

    @Test func saveFailureDoesNotAdvanceOrPublishAnswer() throws {
        let root = temporary(); defer { try? FileManager.default.removeItem(at: root) }
        let model = AppModel(directory: root, audioEnabled: false)
        let session = LearningSession(model: model)
        let before = model.state
        try FileManager.default.removeItem(at: root)
        try Data("not-a-directory".utf8).write(to: root)
        session.answer(4)
        #expect(model.state == before && session.index == 0 && session.scored.isEmpty)
        #expect(model.error != nil)
    }

    @Test func clearIsAtomicBackedUpAndKeepsConfiguration() throws {
        let root = temporary(); defer { try? FileManager.default.removeItem(at: root) }
        let model = AppModel(directory: root, audioEnabled: false)
        let session = LearningSession(model: model); session.answer(4)
        model.commit { $0.preferences.spellingEnabled = true; $0.ai.baseURL = "http://localhost:11434/v1"; $0.ai.model = "test"; $0.favorites.insert("one"); $0.removed.insert("two") }
        let before = model.state
        model.clearLearning()
        #expect(model.state.reviews.isEmpty && model.state.activity.isEmpty && model.state.favorites.isEmpty && model.state.removed.isEmpty)
        #expect(model.state.ai == before.ai && model.state.preferences == before.preferences && model.state.selectedVocabId == before.selectedVocabId)
        #expect(try model.disk.load() == model.state)
        let backups = try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("Backups"), includingPropertiesForKeys: nil)
        let backup = try Codec.decoder().decode(UserState.self, from: Data(contentsOf: backups[0].appendingPathComponent("moshu-native.json")))
        #expect(backup == before)
    }

    @Test func corruptLaunchQuarantinesBytesAndStartsEmpty() throws {
        let root = temporary(); defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let stateURL = root.appendingPathComponent("moshu-native.json")
        let raw = Data("{damaged".utf8); try raw.write(to: stateURL)
        let model = AppModel(directory: root, audioEnabled: false)
        #expect(!model.locked && model.notice != nil)
        #expect(model.books.count == 43)
        #expect(model.state.reviews.isEmpty && model.state.favorites.isEmpty)
        let quarantined = try #require(FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).first { $0.lastPathComponent.contains(".corrupted-") })
        #expect(try Data(contentsOf: quarantined) == raw)
        #expect(model.commit { $0.favorites.insert("one") })
    }

    @Test func keychainFakeKeyIsIsolatedByEndpoint() throws {
        // A unique test account: never load or clear any user's configured key.
        let endpoint = "https://moshu-keychain-test.invalid/" + UUID().uuidString
        defer { try? Keychain.delete(for: endpoint) }
        try Keychain.save("fake-key-for-local-testing-only", for: endpoint)
        #expect(Keychain.contains(for: endpoint))
        #expect(Keychain.mask(for: endpoint) == "fake••••only")
        #expect(try Keychain.load(for: endpoint) == "fake-key-for-local-testing-only")
        #expect(try Keychain.load(for: endpoint + "/other-provider").isEmpty)
        try Keychain.delete(for: endpoint)
        #expect(!Keychain.contains(for: endpoint))
    }

    private func temporary() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("moshu-app-test-" + UUID().uuidString) }
    @Test func legacyImportIsAutomaticBackedUpAndOnlyRunsOnce() throws {
        let root = temporary(); defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("LegacyImport")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let bytes = Data(#"{"schemaVersion":2,"favorites":["qwerty_coder_ab"],"selectedVocabId":"qwerty_ai"}"#.utf8)
        try bytes.write(to: source.appendingPathComponent("codeword_user_data.json"))
        let first = AppModel(directory: root, audioEnabled: false)
        #expect(first.state.selectedVocabId == "qwerty_ai")
        #expect(first.state.favorites.contains("qwerty_coder_ab"))
        #expect(try Data(contentsOf: source.appendingPathComponent("codeword_user_data.json")) == bytes)
        let backups = try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("Backups"), includingPropertiesForKeys: nil)
        #expect(backups.count == 1)
        #expect(try Data(contentsOf: backups[0].appendingPathComponent("codeword_user_data.json")) == bytes)
        first.clearLearning()
        let reopened = AppModel(directory: root, audioEnabled: false)
        #expect(reopened.state.favorites.isEmpty)
        #expect(reopened.state.selectedVocabId == "qwerty_ai")
    }

    @Test func readingPoolSpansBooksAndKeepsDueWordsWhenRotating() throws {
        let root = temporary(); defer { try? FileManager.default.removeItem(at: root) }
        let model = AppModel(directory: root, audioEnabled: false)
        let coder = Array(model.words.filter { Learning.vocabID(from: $0.id) == "qwerty_coder" }.prefix(8)), other = try Catalog.words("qwerty_cet4")[0], now = Date()
        var overdue = Review(wordId: other.id).scheduled(quality: 4, now: now.addingTimeInterval(-2 * 86400))
        overdue.dueAt = now.addingTimeInterval(-86400)
        model.commit { state in
            for word in coder { state.reviews[word.id] = Review(wordId: word.id).scheduled(quality: 4, now: now) }
            state.reviews[other.id] = overdue
        }
        let candidates = model.readingCandidates(now: now)
        #expect(candidates.count == 9 && candidates.first?.id == other.id)
        let first = selectReadingWords(candidates, reviews: model.state.reviews, now: now)
        let rotated = selectReadingWords(candidates, reviews: model.state.reviews, rotation: 1, now: now)
        #expect(first.count == 6 && rotated.count == 6)
        #expect(first.first?.id == other.id && rotated.first?.id == other.id)
        #expect(Set(first.map(\.id)) != Set(rotated.map(\.id)))
        model.remove(other.id)
        #expect(!model.readingCandidates(now: now).contains { $0.id == other.id })
    }

}
