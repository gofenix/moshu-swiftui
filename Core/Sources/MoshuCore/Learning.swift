import Foundation
import os

public enum QuestionKind: String, CaseIterable, Sendable {
    case meaning, word, listening, spelling
}

public struct Question: Identifiable, Sendable {
    public let id = UUID()
    public let word: Word
    public let kind: QuestionKind
    public let options: [String]
    public let correctIndex: Int
    public let retry: Bool
}

public enum Learning {
    public static func vocabID(from wordID: String) -> String {
        var id = wordID
        if let prefix = id.withUTF8({ bytes -> String? in
            guard bytes.count >= 10, bytes.starts(with: "qwerty_".utf8) else { return nil }
            var separator = 6
            for i in 7..<bytes.count {
                if bytes[i] >= 128 { return nil }
                guard bytes[i] == 95 else { continue }
                if i == separator + 1 { return nil }
                separator = i
            }
            return separator > 6 && separator < bytes.count - 1 ? String(decoding: bytes[..<separator], as: UTF8.self) : nil
        }) { return prefix }
        let parts = wordID.split(separator: "_")
        guard parts.count >= 3, parts[0] == "qwerty" else { return wordID }
        return parts.dropLast().joined(separator: "_")
    }

    public static func eligible(words: [Word], state: UserState, now: Date = Date(), limit: Int = 16) -> [Word] {
        let available = words.filter { !state.removed.contains($0.id) }
        let due = available.filter { vocabID(from: $0.id) == state.selectedVocabId && (state.reviews[$0.id]?.dueAt ?? .distantFuture) <= now }
            .sorted { (state.reviews[$0.id]?.dueAt ?? .distantFuture) < (state.reviews[$1.id]?.dueAt ?? .distantFuture) }
        let new = available.filter { state.reviews[$0.id] == nil }
        return Array((due + new).prefix(limit))
    }

    public static func kinds(_ p: Preferences) -> [QuestionKind] {
        if p.learningMode == "swipe" { return [.spelling] }
        return [.meaning, .word] + (p.listeningEnabled ? [.listening] : []) + (p.spellingEnabled ? [.spelling] : [])
    }

    public static func question(_ word: Word, kind: QuestionKind, pool: [Word], retry: Bool = false) -> Question {
        question(word, kind: kind, index: index(for: pool), retry: retry)
    }

    private static let recentPool = OSAllocatedUnfairLock<WordPoolIndex?>(initialState: nil)

    private static func index(for pool: [Word]) -> WordPoolIndex {
        recentPool.withLock { cached in
            if let cached, sameStorage(cached.pool, pool) { return cached }
            let index = WordPoolIndex(pool)
            cached = index
            return index
        }
    }

    public static func question(_ word: Word, kind: QuestionKind, index: @autoclosure () -> WordPoolIndex, retry: Bool = false) -> Question {
        if kind == .spelling { return Question(word: word, kind: kind, options: [], correctIndex: 0, retry: retry) }
        let useWord = kind == .word
        let index = index()
        let target = WordPoolIndex.Entry(word)
        let correct = useWord ? word.word : target.meaning
        var options = [correct] + index.options(for: target, asWord: useWord)
        if options.count < 4 {
            let fallback = useWord ? ["input", "output", "buffer", "module", "runtime"]
                : ["文件或数据集合", "执行操作的指令", "程序中的输入值", "系统返回的结果", "可复用的代码单元"]
            var seen = Set(options.map { $0.lowercased() })
            for value in fallback where options.count < 4 && seen.insert(value.lowercased()).inserted {
                options.append(value)
            }
        }
        options.shuffle()
        return Question(word: word, kind: kind, options: options, correctIndex: options.firstIndex(of: correct)!, retry: retry)
    }

    public static func compactMeaning(_ raw: String) -> String {
        let prefix = raw.prefix { $0 != "【" }.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = prefix.isEmpty ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : prefix
        let first = base.split { $0 == ";" || $0 == "；" }.lazy
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? base
        return first.count > 48 ? String(first.prefix(47)) + "…" : first
    }

    public static func displayMeaning(_ raw: String) -> String {
        let text = cjkPunctuation(raw)
        let marked = posMarker.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "\n$1")
        let lines = marked.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return lines.isEmpty ? marked : lines.joined(separator: "\n")
    }

    private static let posMarker = try! NSRegularExpression(
        pattern: #" (adj\.|adv\.|n\.|v\.|vt\.|vi\.|prep\.|conj\.|pron\.|num\.|art\.|aux\.|int\.)"#
    )
    private static let cjkComma = try! NSRegularExpression(pattern: #"(?<=[一-鿿]), ?|,(?=[一-鿿])"#)
    private static let cjkSemicolon = try! NSRegularExpression(pattern: #"(?<=[一-鿿]); ?|;(?=[一-鿿])"#)

    public static func cjkPunctuation(_ raw: String) -> String {
        [ (cjkComma, "，"), (cjkSemicolon, "；") ].reduce(raw.trimmingCharacters(in: .whitespacesAndNewlines)) { text, rule in
            rule.0.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: rule.1)
        }
    }

    public static func typedCorrect(_ answer: String, word: Word) -> Bool {
        answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == word.word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public static func swipeQuality(milliseconds: Int, review: Review?) -> Int {
        let familiar = review.map { $0.repetitions >= 2 || $0.easiness >= 230 } ?? false
        if familiar && milliseconds < 3000 { return 5 }
        if milliseconds < 8000 { return 4 }
        if milliseconds < 18000 { return 3 }
        return 0
    }
}

/// Retaining both arrays while comparing storage makes copy-on-write a safe cache key.
func sameStorage<T>(_ lhs: [T], _ rhs: [T]) -> Bool {
    lhs.withUnsafeBufferPointer { a in
        rhs.withUnsafeBufferPointer { b in a.count == b.count && a.baseAddress == b.baseAddress }
    }
}

public struct WordPoolIndex: Sendable {
    struct Entry: Sendable {
        let id: String
        let word: String
        let bytes: [UInt8]
        let meaning: String
        let pos: String

        init(_ word: Word) {
            id = word.id
            self.word = word.word
            bytes = Array(word.word.lowercased().utf8)
            meaning = Learning.compactMeaning(word.translation)
            pos = word.pos.trimmingCharacters(in: .whitespaces).lowercased()
        }
    }

    let pool: [Word]
    private typealias Buckets = [Int: [Entry]]
    private let words: Buckets
    private let wordsByPrefix: [UInt8: Buckets]
    private let meanings: [String: [Int: [Entry]]]
    private let allMeanings: [Int: [Entry]]
    private let maxLength: Int

    public init(_ pool: [Word]) {
        self.pool = pool
        let entries = pool.map(Entry.init)
        let spellings = entries.filter { !$0.bytes.isEmpty }
        words = Dictionary(grouping: spellings, by: \.bytes.count)
        wordsByPrefix = Dictionary(grouping: spellings, by: { $0.bytes[0] })
            .mapValues { Dictionary(grouping: $0, by: \.bytes.count) }
        let defined = entries.filter { !$0.meaning.isEmpty }
        allMeanings = Dictionary(grouping: defined, by: \.meaning.count)
        meanings = Dictionary(grouping: defined, by: \.pos).mapValues { Dictionary(grouping: $0, by: \.meaning.count) }
        maxLength = words.keys.max() ?? 0
    }

    func options(for target: Entry, asWord: Bool) -> [String] {
        let answer = (asWord ? target.word : target.meaning).lowercased()
        let length = asWord ? target.bytes.count : target.meaning.count
        let groups = asWord ? [(wordsByPrefix[target.bytes.first ?? 0] ?? [:], 0), (words, 0)]
            : [(meanings[target.pos] ?? [:], 0), (allMeanings, 80)]
        var best: [(value: String, key: String, score: Int)] = []
        // Rotate large spelling buckets per question to keep common lengths diverse.
        let seed = target.id.utf8.reduce(UInt(0)) { ($0 &* 31) &+ UInt($1) }
        withUnsafeTemporaryAllocation(of: Int.self, capacity: maxLength + 1) { row in
            for (buckets, penalty) in groups where !buckets.isEmpty {
                let maximum = asWord ? maxLength : 48
                for delta in 0...max(length, maximum - length) {
                    let cutoff = best.count == 3 ? best[2].score : Int.max
                    if (asWord ? delta * 5 - 5 : delta + penalty) >= cutoff { break }
                    for size in delta == 0 ? [length] : [length - delta, length + delta] {
                        guard let bucket = buckets[size] else { continue }
                        let offset = asWord ? Int(seed % UInt(bucket.count)) : 0
                        for i in 0..<(asWord ? min(40, bucket.count) : bucket.count) {
                            let entry = bucket[(offset + i) % bucket.count]
                            let limit = best.count == 3 ? best[2].score : Int.max
                            if !asWord && delta + penalty >= limit { break }
                            let value = asWord ? entry.word : entry.meaning
                            let key = value.lowercased()
                            guard entry.id != target.id, key != answer, !best.contains(where: { $0.key == key }) else { continue }
                            var score = delta + penalty
                            if asWord {
                                let prefix = target.bytes.first == entry.bytes.first ? 3 : 0
                                let suffix = length > 2 && size > 2 && target.bytes.suffix(2).elementsEqual(entry.bytes.suffix(2)) ? 2 : 0
                                let adjustment = delta - prefix - suffix
                                let bound = limit == .max ? max(length, size) : (limit - adjustment - 1) / 4
                                guard bound >= delta else { continue }
                                score = Self.distance(target.bytes, entry.bytes, limit: bound, row: row) * 4 + adjustment
                            }
                            if score >= limit {
                                if !asWord { break }
                                continue
                            }
                            best.insert((value, key, score), at: best.firstIndex { $0.score > score } ?? best.endIndex)
                            if best.count > 3 { best.removeLast() }
                        }
                    }
                }
            }
        }
        return best.map(\.value)
    }

    private static func distance(_ a: [UInt8], _ b: [UInt8], limit: Int, row: UnsafeMutableBufferPointer<Int>) -> Int {
        for j in 0...b.count { row[j] = j }
        for (i, byte) in a.enumerated() {
            var diagonal = row[0]
            row[0] = i + 1
            var minimum = row[0]
            for (j, other) in b.enumerated() {
                let above = row[j + 1]
                let next = min(row[j] + 1, above + 1, diagonal + (byte == other ? 0 : 1))
                row[j + 1] = next
                diagonal = above
                minimum = min(minimum, next)
            }
            if minimum > limit { return limit + 1 }
        }
        return row[b.count]
    }
}
