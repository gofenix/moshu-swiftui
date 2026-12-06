import SwiftUI
import MoshuCore
import Security
import LocalAuthentication

@MainActor @Observable
final class AppModel {
    var state = UserState() {
        didSet {
            let removalsChanged = state.removed != oldValue.removed
            if removalsChanged { poolCache = nil }
            if removalsChanged || state.reviews != oldValue.reviews {
                statisticsCache = nil
            }
        }
    }
    var books: [Book] = []
    private(set) var words: [Word] = [] {
        didSet {
            wordByID = Dictionary(words.lazy.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            poolCache = nil
        }
    }
    private(set) var wordByID: [String: Word] = [:]
    var error: String?
    var notice: String?
    var locked = false
    var dataGeneration = 0
    var destination: Destination? = .learn
    var keyStored = false
    var keyMask = ""
    let disk: DiskStore
    let audio: AudioService
    let readerClient: ReadingClient
    @ObservationIgnored private var readingWordCache: [String: [String: Word]] = [:]
    @ObservationIgnored private var poolCache: (words: [Word], index: WordPoolIndex?)?
    @ObservationIgnored private var statisticsCache: StudyStatistics?
    private let audioEnabled: Bool

    init(directory: URL? = nil, audioEnabled: Bool = true, readerClient: ReadingClient = ReadingClient()) {
        self.readerClient = readerClient
        self.audioEnabled = audioEnabled && ProcessInfo.processInfo.environment["MOSHU_DISABLE_AUDIO_NETWORK"] != "1"
        let root = directory ?? ProcessInfo.processInfo.environment["MOSHU_DATA_DIRECTORY"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? URL.documentsDirectory.appendingPathComponent("Moshu", isDirectory: true)
        disk = DiskStore(directory: root)
        audio = AudioService(directory: root.appendingPathComponent("tts_cache", isDirectory: true))
        do {
            state = try disk.load()
            refreshKeyStatus()
        } catch is DecodingError {
            do {
                let quarantined = disk.stateURL.appendingPathExtension("corrupted-" + UUID().uuidString)
                try FileManager.default.moveItem(at: disk.stateURL, to: quarantined)
                notice = "损坏的数据已隔离为 .corrupted 文件，原始字节已保留。当前使用空数据，可从设置导入备份。"
            } catch {
                locked = true
                self.error = "无法隔离损坏数据。为保护原文件，写入已暂停。"
            }
        } catch {
            locked = true
            self.error = "无法读取学习数据。为保护原文件，写入已暂停。请导出备份或修复后重新启动。\n\(error.localizedDescription)"
        }
        do {
            books = try Catalog.books()
            if !books.contains(where: { $0.id == state.selectedVocabId }) {
                // Keep unknown legacy IDs in storage; fall back only for display.
                notice = "原词书不在当前目录中，进度已保留。请在词书页选择词书。"
            }
            words = try Catalog.words(book?.id ?? "qwerty_coder")
            if !locked { commit { $0.openCounts[Codec.dayKey(Date()), default: 0] += 1 } }
        } catch {
            locked = true
            self.error = "无法读取数据或词书。为保护原文件，写入已暂停。请导出备份或修复后重新启动。\n\(error.localizedDescription)"
        }
    }

    var book: Book? { books.first { $0.id == state.selectedVocabId } ?? books.first }
    var available: [Word] {
        if let poolCache { return poolCache.words }
        let pool = state.removed.isEmpty ? words : words.filter { !state.removed.contains($0.id) }
        poolCache = (pool, nil)
        return pool
    }

    var questionIndex: WordPoolIndex {
        if let index = poolCache?.index { return index }
        let index = WordPoolIndex(available)
        poolCache?.index = index
        return index
    }

    var statistics: StudyStatistics {
        // Read observable state even on a cache hit so SwiftUI tracks changes.
        let reviews = state.reviews
        let removed = state.removed
        let now = Date()
        if let statisticsCache, statisticsCache.isCurrent(at: now, in: .current) {
            return statisticsCache
        }
        let snapshot = StudyStatistics(reviews: reviews, removed: removed, now: now)
        statisticsCache = snapshot
        return snapshot
    }

    func dueIDs(in candidates: [Word], now: Date = Date()) -> Set<String> {
        Set(candidates.lazy.map(\.id).filter { id in
            self.wordByID[id] != nil && !self.state.removed.contains(id)
                && Learning.vocabID(from: id) == self.state.selectedVocabId
                && (self.state.reviews[id]?.dueAt ?? .distantFuture) <= now
        })
    }

    var aiConfigured: Bool { !state.ai.baseURL.isEmpty && !state.ai.model.isEmpty && (state.ai.isLocal || keyStored) }

    func readingCandidates(limit: Int = 24, now: Date = Date()) -> [Word] {
        let today = Calendar.current.startOfDay(for: now)
        let entries = state.reviews.filter { !state.removed.contains($0.key) && $0.value.lastReviewedAt != nil }.sorted { a, b in
            let ad = (a.value.dueAt ?? .distantFuture) <= now, bd = (b.value.dueAt ?? .distantFuture) <= now
            if ad != bd { return ad }
            if ad && a.value.dueAt != b.value.dueAt { return a.value.dueAt! < b.value.dueAt! }
            let at = a.value.lastReviewedAt! >= today, bt = b.value.lastReviewedAt! >= today
            if at != bt { return at }
            if a.value.lastReviewedAt != b.value.lastReviewedAt { return a.value.lastReviewedAt! > b.value.lastReviewedAt! }
            return a.key < b.key
        }
        return entries.prefix(limit).compactMap { entry in
            let bookID = Learning.vocabID(from: entry.key)
            if readingWordCache[bookID] == nil {
                readingWordCache[bookID] = (try? Catalog.words(bookID)).map { Dictionary($0.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) } ?? [:]
            }
            return readingWordCache[bookID]?[entry.key]
        }
    }

    @discardableResult
    func commit(_ edit: (inout UserState) -> Void) -> Bool {
        guard !locked else { error = "数据保护模式下不能写入。请先修复数据文件并重新启动。"; return false }
        var candidate = state
        edit(&candidate)
        do { try disk.save(candidate); state = candidate; return true }
        catch { self.error = "保存失败，本次操作未提交。\(error.localizedDescription)"; return false }
    }

    func select(_ book: Book) {
        do {
            let loaded = try Catalog.words(book.id)
            if commit({ $0.selectedVocabId = book.id }) { words = loaded; destination = .learn }
        } catch { self.error = error.localizedDescription }
    }

    func favorite(_ id: String) {
        commit { if $0.favorites.contains(id) { $0.favorites.remove(id) } else { $0.favorites.insert(id) } }
    }

    func remove(_ id: String) {
        commit { $0.removed.insert(id) }
    }

    func clearLearning() {
        do {
            _ = try disk.backup()
            if commit({
                $0.reviews = [:]; $0.activity = [:]; $0.studyMinutes = [:]; $0.favorites = []; $0.removed = []
                $0.openCounts = [:]; $0.articles = []
            }) { dataGeneration += 1; notice = "学习数据已清理" }
        } catch { self.error = "备份失败，未清理数据。" }
    }

    func refreshKeyStatus() {
        let mask = Keychain.savedMask(for: state.ai.baseURL)
        keyStored = mask != nil
        keyMask = mask ?? "••••••••"
    }

    func speak(_ word: Word, system: Bool = false) {
        guard audioEnabled else { return }
        Task {
            do { try await audio.speak(word.word, accent: state.accent, system: system) }
            catch is CancellationError {}
            catch { try? await audio.speak(word.word, accent: state.accent, system: true) }
        }
    }
}

enum Keychain {
    private static let service = "com.codeword.moshu.swiftui.ai"
    private static func query(_ baseURL: String? = nil) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        if let baseURL { q[kSecAttrAccount as String] = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
        return q
    }
    static func load(for baseURL: String) throws -> String {
        var q = query(baseURL)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
            throw MoshuError.message("无法访问钥匙串，请检查系统授权。")
        }
        return value
    }
    static func contains(for baseURL: String) -> Bool { savedMask(for: baseURL) != nil }
    static func mask(for baseURL: String) -> String { savedMask(for: baseURL) ?? "••••••••" }

    static func save(_ value: String, for baseURL: String) throws {
        if value.isEmpty {
            try delete(for: baseURL)
            return
        }
        let masked = value.count > 8 ? String(value.prefix(4)) + "••••" + String(value.suffix(4)) : "••••••••"
        let update: [String: Any] = [kSecValueData as String: Data(value.utf8), kSecAttrGeneric as String: Data(masked.utf8)]
        let status = SecItemUpdate(query(baseURL) as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var q = query(baseURL).merging(update) { _, value in value }
            q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw MoshuError.message("密钥保存失败。") }
        } else if status != errSecSuccess { throw MoshuError.message("密钥保存失败。") }
    }
    static func savedMask(for baseURL: String) -> String? {
        let context = LAContext()
        context.interactionNotAllowed = true
        var q = query(baseURL)
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        q[kSecUseAuthenticationContext as String] = context
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess else { return nil }
        guard let data = (result as? [String: Any])?[kSecAttrGeneric as String] as? Data else { return "••••••••" }
        return String(decoding: data, as: UTF8.self)
    }
    static func clear() throws { try delete(for: nil) }

    static func delete(for baseURL: String?) throws {
        let status = SecItemDelete(query(baseURL) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw MoshuError.message("删除密钥失败。") }
    }
}
