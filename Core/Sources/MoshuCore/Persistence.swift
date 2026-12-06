import Darwin
import Foundation

public struct ImportPlan: Identifiable, Sendable {
    public let incoming: UserState
    public let backupURL: URL
    public let files: [String]
    public var id: URL { backupURL }
}

/// One atomic document is the commit boundary for the native application.
/// All UI mutations use a candidate copy and publish only after the write succeeds.
public struct DiskStore: Sendable {
    public let directory: URL
    public var stateURL: URL { directory.appendingPathComponent("moshu-native.json") }

    public init(directory: URL) { self.directory = directory }

    public func load() throws -> UserState {
        guard FileManager.default.fileExists(atPath: stateURL.path) else { return UserState() }
        let s = try Codec.decoder().decode(UserState.self, from: Data(contentsOf: stateURL))
        try Self.validate(s)
        return s
    }

    public func save(_ state: UserState) throws {
        try Self.validate(state)
        let data = try Codec.encoder().encode(state)
        let target = stateURL.path
        let template = Array(directory.appendingPathComponent(".moshu-XXXXXX").path.utf8CString)
        var temporary = template
        var descriptor = mkstemp(&temporary)
        if descriptor < 0, errno == ENOENT {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            temporary = template
            descriptor = mkstemp(&temporary)
        }
        guard descriptor >= 0 else { throw Self.fileError() }

        // mkstemp creates a private file. Close it before the atomic rename
        // so every throwing step leaves the previous document untouched.
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try file.write(contentsOf: data)
            try file.close()
            guard rename(temporary, target) == 0 else { throw Self.fileError() }
        } catch {
            unlink(temporary)
            throw error
        }
    }

    private static func fileError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    public func backup() throws -> URL {
        let url = directory.appendingPathComponent("Backups/\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if FileManager.default.fileExists(atPath: stateURL.path) {
            try FileManager.default.copyItem(at: stateURL, to: url.appendingPathComponent("moshu-native.json"))
        }
        return url
    }

    public static func validate(_ s: UserState) throws {
        guard s.schemaVersion == 1 else { throw MoshuError.message("此备份的数据版本高于当前应用，请先升级应用。") }
        for (key, r) in s.reviews {
            guard key == r.wordId, (130...250).contains(r.easiness), (0...365).contains(r.interval), r.repetitions >= 0 else {
                throw MoshuError.message("学习进度包含无效记录，未修改当前数据。")
            }
        }
        for map in [s.activity, s.studyMinutes, s.openCounts] {
            guard map.values.allSatisfy({ $0 >= 0 }) else { throw MoshuError.message("统计中存在负数，未修改当前数据。") }
        }
        guard ["quiz", "swipe"].contains(s.preferences.learningMode) else { throw MoshuError.message("未知学习模式。") }
        for a in s.articles {
            guard !a.articleText.isEmpty, (a.questions ?? []).allSatisfy({ $0.options.count == 4 && (0..<4).contains($0.correct) }) else {
                throw MoshuError.message("阅读内容或题目格式无效，未修改当前数据。")
            }
        }
    }

    public func prepareNativeImport(from source: URL) throws -> ImportPlan {
        let backupURL = try backup()
        let target = backupURL.appendingPathComponent("imported-native.json")
        try FileManager.default.copyItem(at: source, to: target)
        let incoming = try Codec.decoder().decode(UserState.self, from: Data(contentsOf: target))
        try Self.validate(incoming)
        return ImportPlan(incoming: incoming, backupURL: backupURL, files: [source.lastPathComponent])
    }
}
