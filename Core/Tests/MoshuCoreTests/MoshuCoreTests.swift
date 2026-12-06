import Foundation
import Testing
@testable import MoshuCore

struct MoshuCoreTests {
    let now = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func sm2GoldenSequenceAndFailure() {
        var r = Review(wordId: "one")
        r = r.scheduled(quality: 4, now: now)
        #expect(r.interval == 1 && r.repetitions == 1 && r.easiness == 250)
        #expect(r.firstReviewedAt == now)
        r = r.scheduled(quality: 4, now: now.addingTimeInterval(86400))
        #expect(r.interval == 6 && r.repetitions == 2)
        r = r.scheduled(quality: 3, now: now.addingTimeInterval(7 * 86400))
        #expect(r.interval == 14 && r.easiness == 236 && r.repetitions == 3)
        r = r.scheduled(quality: 0, now: now)
        #expect(r.interval == 0 && r.repetitions == 0 && r.easiness == 156 && r.dueAt == now)
        #expect(r.firstReviewedAt == self.now)
        r = r.scheduled(quality: 0, now: now)
        #expect(r.easiness == 130)
        for _ in 0..<30 { r = r.scheduled(quality: 5, now: now) }
        #expect(r.interval == 365 && r.easiness == 250)
    }

    @Test func legacyPrefixRuleKeepsCrossBookProgressWithoutResurfacing() {
        let crossBook = Word(id: "qwerty_linuxcommand_00001", word: "ab", translation: "测试工具", domain: "qwerty_coder")
        let new = Word(id: "new", word: "new", translation: "新")
        let removed = Word(id: "removed", word: "removed", translation: "移除")
        var s = UserState(); s.removed = [removed.id]
        s.reviews[crossBook.id] = Review(wordId: crossBook.id).scheduled(quality: 0, now: now)
        let queue = Learning.eligible(words: [new, removed, crossBook], state: s, now: now)
        #expect(queue.map(\.id) == [new.id])
        #expect(s.reviews[crossBook.id] != nil)
        #expect(Learning.vocabID(from: crossBook.id) == "qwerty_linuxcommand")
        #expect(Learning.eligible(words: [new], state: s, now: now).map(\.id) == [new.id])
    }

    @Test func preferencesAndQuestionUniqueness() {
        var p = Preferences()
        #expect(Learning.kinds(p) == [.meaning, .word])
        p.listeningEnabled = true; p.spellingEnabled = true
        #expect(Learning.kinds(p) == QuestionKind.allCases)
        p.learningMode = "swipe"
        #expect(Learning.kinds(p) == [.spelling])
        let words = [Word(id: "a", word: "Apple", translation: "苹果"), Word(id: "b", word: "banana", translation: "香蕉"), Word(id: "c", word: "alias", translation: "苹果"), Word(id: "d", word: "orange", translation: "橙子")]
        let q = Learning.question(words[0], kind: .meaning, pool: words)
        #expect(q.options.count == 4 && Set(q.options).count == 4)
        #expect(q.options[q.correctIndex] == "苹果")
        #expect(Learning.typedCorrect("  APPLE\n", word: words[0]))
        #expect(!Learning.typedCorrect("ap ple", word: words[0]))
        #expect(Learning.compactMeaning("； first; second") == "first")
        #expect(!Learning.compactMeaning("【医】注释").isEmpty)
    }

    @Test func displayMeaningKeepsSensesAndUsesCJKPunctuation() {
        #expect(Learning.displayMeaning("adj. 能干的, 有能力的") == "adj. 能干的，有能力的")
        #expect(Learning.displayMeaning("adv. 光明正大地, 率直地 adj. 光明正大的") == "adv. 光明正大地，率直地\nadj. 光明正大的")
        // ASCII punctuation inside an English gloss must stay ASCII.
        #expect(Learning.displayMeaning("a, b; c") == "a, b; c")
        #expect(Learning.displayMeaning("   ") == "")
    }

    @Test func swipeThresholdsMatchLegacy() {
        #expect(Learning.swipeQuality(milliseconds: 1000, review: nil) == 4)
        #expect(Learning.swipeQuality(milliseconds: 8000, review: nil) == 3)
        #expect(Learning.swipeQuality(milliseconds: 18000, review: nil) == 0)
        let familiar = Review(wordId: "a")
        #expect(Learning.swipeQuality(milliseconds: 2999, review: familiar) == 5)
        #expect(Learning.swipeQuality(milliseconds: 3000, review: familiar) == 4)
    }

    @Test func allBundledBooksLoadAndKeepCounts() throws {
        let books = try Catalog.books()
        #expect(books.count == 43)
        #expect(Set(books.map(\.id)).count == books.count)
        for book in books {
            let words = try Catalog.words(book.id)
            #expect(words.count == book.wordCount, "\(book.id) count")
            #expect(Set(words.map(\.id)).count == words.count, "\(book.id) IDs")
            #expect(words.allSatisfy { !$0.word.isEmpty && !$0.translation.isEmpty })
            #expect(words.allSatisfy { !Learning.compactMeaning($0.translation).isEmpty })
        }
    }

    @Test func atomicRoundTripAndCorruptionProtection() throws {
        let root = temporary()
        defer { try? FileManager.default.removeItem(at: root) }
        let disk = DiskStore(directory: root)
        var s = UserState(); s.reviews["a"] = Review(wordId: "a").scheduled(quality: 4, now: now)
        s.favorites = ["a"]; s.activity = ["2026-01-01": 1]; s.preferences.spellingEnabled = true
        try disk.save(s)
        let attributes = try FileManager.default.attributesOfItem(atPath: disk.stateURL.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect(try disk.load() == s)
        let saved = try Data(contentsOf: disk.stateURL)
        var invalid = s; invalid.schemaVersion = 20
        #expect(throws: (any Error).self) { try disk.save(invalid) }
        #expect(try Data(contentsOf: disk.stateURL) == saved)
        try Data("{broken".utf8).write(to: disk.stateURL)
        #expect(throws: (any Error).self) { try disk.load() }
        #expect(try Data(contentsOf: disk.stateURL) == Data("{broken".utf8))
    }

    @Test func saveCreatesMissingNestedDirectory() throws {
        let root = temporary()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent("nested/state")
        let disk = DiskStore(directory: directory)
        var state = UserState()
        state.appearance = "dark"
        #expect(!FileManager.default.fileExists(atPath: root.path))
        try disk.save(state)
        #expect(try disk.load() == state)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["moshu-native.json"])
    }

    @Test func failedSaveCannotCreatePartialDocument() throws {
        let root = temporary()
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("occupied".utf8).write(to: root)
        let disk = DiskStore(directory: root)
        #expect(throws: (any Error).self) { try disk.save(UserState()) }
        #expect(try Data(contentsOf: root) == Data("occupied".utf8))
    }

    @Test func nativeExportHasNoSecretFieldAndCanRestore() throws {
        let root = temporary(), imported = temporary()
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: imported) }
        var s = UserState(); s.ai.baseURL = "https://example.com/v1"; s.ai.model = "local-model"
        let data = try Codec.encoder().encode(s)
        #expect(!String(decoding: data, as: UTF8.self).contains("apiKey"))
        try data.write(to: imported)
        let plan = try DiskStore(directory: root).prepareNativeImport(from: imported)
        #expect(plan.incoming == s)
    }

    @Test func readingValidationAndEndpoints() throws {
        let valid = readingJSON
        #expect(try GeneratedReading.parse(valid).questions.count == 3)
        #expect(try GeneratedReading.parse("```json\n" + valid + "\n```").title == "Story")
        #expect(try GeneratedReading.parse(valid.replacingOccurrences(of: "\"correct\":0", with: "\"correct\":9")).questions.isEmpty)
        #expect(try GeneratedReading.parse("intro\n" + valid + "\nend").title == "Story")
        #expect(try GeneratedReading.parse("A plain article.").article == "A plain article.")
        #expect(throws: (any Error).self) { try GeneratedReading.parse(#"{"article":""}"#) }
        #expect(try ReadingClient.endpoint("https://example.com/v1/", path: "chat/completions").absoluteString == "https://example.com/v1/chat/completions")
        #expect(try ReadingClient.endpoint("http://localhost:11434/v1", path: "models").host == "localhost")
        for url in ["http://example.com/v1", "https://user:pass@example.com/v1", "https://example.com/v1?key=secret", "file:///tmp/foo"] {
            #expect(throws: (any Error).self) { try ReadingClient.endpoint(url, path: "models") }
        }
    }

    @Test func questionPoolCacheTracksMutatedCopies() {
        let target = Word(id: "target", word: "apple", translation: "苹果")
        var pool = ["ample", "apply", "apples"].map { Word(id: $0, word: $0, translation: $0) }
        #expect(Learning.question(target, kind: .word, pool: pool).options.contains("ample"))
        pool[0] = Word(id: "amply", word: "amply", translation: "充分地")
        let updated = Learning.question(target, kind: .word, pool: pool)
        #expect(updated.options.contains("amply"))
        #expect(!updated.options.contains("ample"))
    }

    @Test func dayKeyMatchesPOSIXLocalDates() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        for seconds in [-0.25, 0, 1_741_507_199, 1_741_507_200, 1_762_063_199, 1_762_063_200, 1_795_996_800] {
            let date = Date(timeIntervalSince1970: seconds)
            #expect(Codec.dayKey(date) == formatter.string(from: date))
        }
    }

    @Test func statisticsExpiresAtDueTimeAndIgnoresRemovedReviews() {
        let first = "qwerty_coca_20000_123"
        let second = "qwerty_coder_123"
        var due = Review(wordId: first).scheduled(quality: 4, now: now)
        due.dueAt = now.addingTimeInterval(1)
        let removed = Review(wordId: second).scheduled(quality: 4, now: now.addingTimeInterval(-172_800))
        let reviews = [first: due, second: removed]
        let zone = Calendar.current.timeZone
        let initial = StudyStatistics(reviews: reviews, removed: [second], now: now)
        #expect(initial["qwerty_coca_20000"].learned == 1)
        #expect(initial["qwerty_coder"].total(2) == 1)
        #expect(initial.reviewed == 1 && initial.due == 0 && initial.newToday == 1)
        #expect(initial.isCurrent(at: now, in: zone))
        let deadline = now.addingTimeInterval(1)
        #expect(!initial.isCurrent(at: deadline, in: zone))
        let updated = StudyStatistics(reviews: reviews, removed: [second], now: deadline)
        #expect(updated["qwerty_coca_20000"].due == 1 && updated.due == 1)
    }

    @Test func articleLayoutMatchesPhrasesAndInvalidatesWhenPoolChanges() {
        let text = "Look up a look-alike.\nCan't double'join'words."
        let layout = ArticleText.layout(text: text, pool: [["word": "look"], ["word": "look up"]])
        #expect(layout.tokens.filter { $0.entry != nil }.map(\.text) == ["Look up", "look"])
        #expect(layout.tokens.filter(\.newline).count == 1)
        #expect(layout.wordCount == 8)
        let updated = ArticleText.layout(text: text, pool: [["word": "double"]])
        #expect(updated.tokens.compactMap { $0.entry?["word"] } == ["double"])
        #expect(updated.wordCount == layout.wordCount)
    }

    @Test func articleLayoutRetainsMetadataChangesAndUnicodeBoundaries() {
        let text = "café's gîte\r\nCAFÉ or cafe."
        var pool = [["word": "café", "translation": "old"]]
        #expect(ArticleText.layout(text: text, pool: pool).tokens.compactMap { $0.entry?["translation"] } == ["old", "old"])
        pool[0]["translation"] = "new"
        let updated = ArticleText.layout(text: text, pool: pool)
        #expect(updated.tokens.compactMap { $0.entry?["translation"] } == ["new", "new"])
        #expect(updated.tokens.filter(\.newline).count == 1)
    }

    @Test func statisticsUsesTheProvidedCalendarAcrossDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        let day = try #require(calendar.dateInterval(of: .day, for: now))
        let id = "qwerty_coder_123"
        var review = Review(wordId: id).scheduled(quality: 4, now: day.start)
        review.dueAt = nil
        let snapshot = StudyStatistics(reviews: [id: review], removed: [], now: now, calendar: calendar)
        #expect(day.duration == 23 * 3600)
        #expect(snapshot.newToday == 1)
        #expect(snapshot.isCurrent(at: day.end.addingTimeInterval(-1), in: calendar.timeZone))
        #expect(!snapshot.isCurrent(at: day.end, in: calendar.timeZone))
    }

    private var readingJSON: String {
        #"{"title":"Story","article":"apple banana orange","translation":"苹果香蕉橙子","questions":[{"q":"一","options":["a","b","c","d"],"correct":0},{"q":"二","options":["a","b","c","d"],"correct":0},{"q":"三","options":["a","b","c","d"],"correct":0}]}"#
    }

    private func temporary() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("moshu-test-" + UUID().uuidString) }
}
