import Foundation
import os

public struct Book: Codable, Identifiable, Hashable, Sendable {
    public let id, name, description, category: String
    public let wordCount: Int
}

public struct Word: Codable, Identifiable, Hashable, Sendable {
    public let id, word, phonetic, pos, translation: String
    public let translations: [String]
    public let exampleEn, exampleCn, domain, level: String

    public init(id: String, word: String, translation: String, domain: String = "test") {
        self.id = id; self.word = word; self.translation = translation; self.domain = domain
        phonetic = ""; pos = ""; translations = [translation]; exampleEn = ""; exampleCn = ""
        level = ""
    }

    enum CodingKeys: String, CodingKey {
        case id, word, phonetic, pos, translation, translations, exampleEn, exampleCn, domain, level
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        word = try c.decode(String.self, forKey: .word)
        translation = try c.decode(String.self, forKey: .translation)
        phonetic = try c.decodeIfPresent(String.self, forKey: .phonetic) ?? ""
        pos = try c.decodeIfPresent(String.self, forKey: .pos) ?? ""
        translations = try c.decodeIfPresent([String].self, forKey: .translations) ?? [translation]
        exampleEn = try c.decodeIfPresent(String.self, forKey: .exampleEn) ?? ""
        exampleCn = try c.decodeIfPresent(String.self, forKey: .exampleCn) ?? ""
        domain = try c.decodeIfPresent(String.self, forKey: .domain) ?? ""
        level = try c.decodeIfPresent(String.self, forKey: .level) ?? ""
    }
}

public struct Review: Codable, Hashable, Sendable {
    public var wordId: String
    public var easiness = 250
    public var interval = 0
    public var repetitions = 0
    public var dueAt, lastReviewedAt, firstReviewedAt: Date?

    public init(wordId: String) { self.wordId = wordId }

    public func scheduled(quality: Int, now: Date) -> Review {
        precondition((0...5).contains(quality))
        var r = self
        let diff = Double(5 - quality)
        r.easiness = Int((min(2.5, max(1.3, Double(easiness) / 100 + 0.1 - diff * (0.08 + diff * 0.02))) * 100).rounded())
        if quality < 3 { r.repetitions = 0; r.interval = 0 }
        else {
            r.repetitions += 1
            r.interval = r.repetitions == 1 ? 1 : r.repetitions == 2 ? 6 : min(365, max(1, Int((Double(interval * r.easiness) / 100).rounded())))
        }
        r.dueAt = now.addingTimeInterval(Double(r.interval) * 86400)
        r.lastReviewedAt = now
        r.firstReviewedAt = firstReviewedAt ?? now
        return r
    }

    public var mastery: String {
        if lastReviewedAt == nil { return "待学习" }
        if repetitions == 0 { return "陌生" }
        if easiness >= 250 && repetitions >= 3 { return "熟悉" }
        if easiness >= 230 && repetitions >= 2 { return "认识" }
        return "模糊"
    }
}

public struct Preferences: Codable, Equatable, Sendable {
    public var spellingEnabled = false
    public var listeningEnabled = false
    public var learningMode = "quiz"
    public init() {}
}

public struct AISettings: Codable, Equatable, Sendable {
    public var baseURL = "https://api.minimaxi.com/anthropic"
    public var model = "MiniMax-M2.7"
    public var isLocal: Bool { ["localhost", "127.0.0.1", "::1", "[::1]"].contains(URLComponents(string: baseURL)?.host ?? "") }
    public init() {}
}

public struct ReadingQuestion: Codable, Hashable, Sendable {
    public let q: String
    public let options: [String]
    public let correct: Int
    public init(q: String, options: [String], correct: Int) {
        self.q = q; self.options = options; self.correct = correct
    }
}

public struct Article: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var createdAt: Date
    public var title, articleText, translationText: String
    public var level, vocabId, vocabName: String
    public var wordPool: [[String: String]]
    public var questions: [ReadingQuestion]?

    enum CodingKeys: String, CodingKey {
        case id, createdAt, title, articleText, translationText, level, vocabId, vocabName, wordPool, questions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        articleText = try c.decode(String.self, forKey: .articleText)
        translationText = try c.decodeIfPresent(String.self, forKey: .translationText) ?? ""
        level = try c.decodeIfPresent(String.self, forKey: .level) ?? ""
        vocabId = try c.decode(String.self, forKey: .vocabId)
        vocabName = try c.decodeIfPresent(String.self, forKey: .vocabName) ?? ""
        wordPool = try c.decode([[String: String]].self, forKey: .wordPool)
        questions = try c.decodeIfPresent([ReadingQuestion].self, forKey: .questions)
    }

    public init(title: String, text: String, translation: String, book: Book, words: [Word], questions: [ReadingQuestion]) {
        id = UUID().uuidString; createdAt = Date(); self.title = title
        articleText = text; translationText = translation
        level = words.map(\.level).first { ["A1", "A2", "B1", "B2", "C1", "C2"].contains($0) } ?? "B1"
        vocabId = book.id; vocabName = book.name
        wordPool = words.map { ["id": $0.id, "word": $0.word, "translation": $0.translation, "vocabId": book.id, "level": $0.level] }
        self.questions = questions
    }
}

public struct UserState: Codable, Equatable, Sendable {
    public var schemaVersion = 1
    public var reviews: [String: Review] = [:]
    public var activity: [String: Int] = [:]
    public var favorites: Set<String> = []
    public var removed: Set<String> = []
    public var openCounts: [String: Int] = [:]
    public var studyMinutes: [String: Int] = [:]
    public var selectedVocabId = "qwerty_coder"
    public var preferences = Preferences()
    public var ai = AISettings()
    public var appearance = "system"
    public var accent = "us"
    public var articles: [Article] = []
    public init() {}
}

public enum MoshuError: LocalizedError {
    case message(String)
    public var errorDescription: String? { switch self { case .message(let text): text } }
}

public enum Codec {
    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer()
            if let seconds = try? value.decode(Double.self) {
                return Date(timeIntervalSinceReferenceDate: seconds)
            }
            let raw = try value.decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(raw) { return date }
            return try Date.ISO8601FormatStyle().parse(raw)
        }
        return decoder
    }

    public static func encoder() -> JSONEncoder { JSONEncoder() }

    public static func dayKey(_ date: Date) -> String {
        let seconds = date.timeIntervalSince1970.rounded(.down)
        if var timestamp = time_t(exactly: seconds) {
            var local = tm()
            if localtime_r(&timestamp, &local) != nil, (1583...9999).contains(Int(local.tm_year) + 1900) {
                let year = UInt16(local.tm_year + 1900)
                let month = UInt8(local.tm_mon + 1)
                let day = UInt8(local.tm_mday)
                return withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 10) { bytes in
                    bytes[0] = 48 + UInt8(year / 1000)
                    bytes[1] = 48 + UInt8(year / 100 % 10)
                    bytes[2] = 48 + UInt8(year / 10 % 10)
                    bytes[3] = 48 + UInt8(year % 10)
                    bytes[4] = 45
                    bytes[5] = 48 + month / 10
                    bytes[6] = 48 + month % 10
                    bytes[7] = 45
                    bytes[8] = 48 + day / 10
                    bytes[9] = 48 + day % 10
                    return String(decoding: bytes, as: UTF8.self)
                }
            }
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

public enum Catalog {
    private struct Cache {
        var words: [String: [Word]] = [:]
        var recent: [String] = []
    }

    private static let cache = OSAllocatedUnfairLock(initialState: Cache())

    private static let bookIndex = Result { try JSONDecoder().decode([Book].self, from: data("_qwerty_index")) }
    public static func books() throws -> [Book] { try bookIndex.get() }

    public static func words(_ id: String) throws -> [Word] {
        guard !id.contains("/"), !id.contains("..") else { throw MoshuError.message("词书 ID 无效。") }
        return try cache.withLock { cache in
            let words = try cache.words[id] ?? JSONDecoder().decode([Word].self, from: data(id))
            if cache.recent.last != id {
                cache.recent.removeAll { $0 == id }
                cache.recent.append(id)
            }
            cache.words[id] = words
            // Bound retained decoded vocabulary when browsing many large books.
            if cache.recent.count > 4 { cache.words.removeValue(forKey: cache.recent.removeFirst()) }
            return words
        }
    }

    static func data(_ name: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "vocab") else {
            throw MoshuError.message("词书资源缺失：\(name)。请重新构建完整应用包。")
        }
        return try Data(contentsOf: url)
    }
}

/// Counts visible reviews using their original vocabulary ID prefix.
public struct StudyStatistics: Sendable {
    public struct BookProgress: Sendable {
        public fileprivate(set) var learned = 0
        public fileprivate(set) var reviewed = 0
        public fileprivate(set) var mastered = 0
        public fileprivate(set) var due = 0
        fileprivate var removed = 0

        fileprivate mutating func record(_ review: Review, due isDue: Bool) {
            reviewed += 1
            if review.repetitions > 0 { learned += 1 }
            if review.easiness >= 230 && review.repetitions >= 2 { mastered += 1 }
            if isDue { due += 1 }
        }

        public func total(_ wordCount: Int) -> Int { max(0, wordCount - removed) }
    }

    private var books: [String: BookProgress] = [:]
    private let generatedAt: Date
    private let timeZone: TimeZone
    private var validUntil: Date
    public private(set) var reviewed = 0
    public private(set) var due = 0
    public private(set) var newToday = 0

    public init(reviews: [String: Review], removed: Set<String>, now: Date = Date(), calendar: Calendar? = nil) {
        generatedAt = now
        timeZone = calendar?.timeZone ?? .current
        let day = (calendar == nil ? Self.civilDay(now, zone: timeZone) : nil)
            ?? (calendar ?? .current).dateInterval(of: .day, for: now)
        let start = day?.start ?? now, end = day?.end ?? now
        validUntil = end
        let hasRemoved = !removed.isEmpty
        for id in removed {
            books[Learning.vocabID(from: id), default: BookProgress()].removed += 1
        }
        for review in reviews.values {
            guard review.lastReviewedAt != nil, !hasRemoved || !removed.contains(review.wordId) else { continue }
            let isDue = review.dueAt.map { $0 <= now } ?? false
            reviewed += 1
            if isDue { due += 1 } else if let date = review.dueAt { validUntil = min(validUntil, date) }
            if let first = review.firstReviewedAt, first >= start, first < end { newToday += 1 }
            books[Learning.vocabID(from: review.wordId), default: BookProgress()].record(review, due: isDue)
        }
    }

    // Same-offset civil days are cheap. Let Calendar resolve DST and custom calendars.
    private static func civilDay(_ now: Date, zone: TimeZone) -> DateInterval? {
        let offset = zone.secondsFromGMT(for: now)
        let local = now.timeIntervalSince1970 + Double(offset)
        guard local.isFinite else { return nil }
        let midnight = floor(local / 86_400) * 86_400 - Double(offset)
        let start = Date(timeIntervalSince1970: midnight), end = start.addingTimeInterval(86_400)
        guard zone.secondsFromGMT(for: start.addingTimeInterval(-1)) == offset,
              zone.secondsFromGMT(for: end) == offset else { return nil }
        return DateInterval(start: start, end: end)
    }

    public subscript(bookID: String) -> BookProgress { books[bookID] ?? BookProgress() }

    public func isCurrent(at date: Date, in zone: TimeZone) -> Bool {
        date >= generatedAt && date < validUntil && zone == timeZone
    }
}
