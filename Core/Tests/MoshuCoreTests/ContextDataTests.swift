import Foundation
import Testing
@testable import MoshuCore

/// Verifies the bundled context data actually reaches the app bundle and decodes
/// into the shape the learning UI expects. The files are generated offline by
/// `tools/contexts/build_contexts.py`; this test is the guard that a bad rebuild
/// (missing translation, empty array, broken JSON) fails the build instead of
/// silently shipping dead weight.
struct ContextDataTests {
    struct Cue: Decodable {
        let id: String
        let text: String
        let translation: String
        let ref: String
    }

    let books = ["qwerty_cet4", "qwerty_kaoyan", "qwerty_ielts", "qwerty_coca_20000"]

    @Test func everyBookFileDecodes() throws {
        var files = 0
        for name in Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: "contexts") ?? [] {
            let data = try Data(contentsOf: name)
            let payload = try JSONDecoder().decode([String: [Cue]].self, from: data)
            #expect(!payload.isEmpty, "\(name.lastPathComponent) decodes to an empty payload")
            for (wordId, cues) in payload {
                #expect(!wordId.isEmpty)
                #expect(!cues.isEmpty)
                #expect(cues.count <= 3, "\(wordId) has \(cues.count) cues")
                for cue in cues {
                    #expect(cue.id.hasPrefix("ctx_"))
                    #expect(cue.ref.hasPrefix("tatoeba:"))
                    #expect(cue.text.hasSuffix(".") || cue.text.hasSuffix("!") || cue.text.hasSuffix("?"))
                    #expect(!cue.translation.isEmpty, "\(wordId) cue has no Chinese gloss")
                    #expect(cue.text.split(separator: " ").count <= 15, "\(wordId): \(cue.text)")
                }
            }
            files += 1
        }
        #expect(files >= 40, "expected the full context set in the bundle, found \(files) files")
    }

    @Test func sampleWordsResolveToUsableCues() throws {
        for book in books {
            let url = try #require(
                Bundle.module.url(forResource: book, withExtension: "json", subdirectory: "contexts"),
                "\(book) is missing from the bundle"
            )
            let payload = try JSONDecoder().decode([String: [Cue]].self, from: Data(contentsOf: url))
            #expect(payload.count > 1_000, "\(book) only covers \(payload.count) words")
            for (wordId, cues) in payload.prefix(20) {
                let first = try #require(cues.first)
                #expect(!first.text.isEmpty && !first.translation.isEmpty)
                #expect(first.text.split(separator: " ").count <= 15, "\(wordId): \(first.text)")
            }
        }
    }
}
