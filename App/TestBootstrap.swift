import Foundation
import MoshuCore

@MainActor extension AppModel {
    static func bootstrap() -> AppModel {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--uitesting") {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("moshu-ui-" + UUID().uuidString)
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [UITestReadingProtocol.self]
            let model = AppModel(directory: root, audioEnabled: false, readerClient: ReadingClient(session: URLSession(configuration: config)))
            if let book = model.book {
                let words = Array(model.words.dropFirst().prefix(3))
                model.commit { s in
                    if ProcessInfo.processInfo.arguments.contains("--all-question-types") {
                        s.preferences.listeningEnabled = true
                        s.preferences.spellingEnabled = true
                    }
                    for word in words { s.reviews[word.id] = Review(wordId: word.id).scheduled(quality: 4, now: Date()) }
                    if ProcessInfo.processInfo.arguments.contains("--long-card"),
                       let index = model.words.firstIndex(where: { $0.word == "aboveboard" }) {
                        // Isolated UI fixture: reproduce the previously clipped
                        // two-line definition without altering real progress.
                        s.removed.formUnion(model.words.prefix(index).map(\.id))
                        s.preferences.learningMode = "swipe"
                    }
                    if !ProcessInfo.processInfo.arguments.contains("--without-ai") { s.ai.baseURL = "http://localhost:11434/v1"; s.ai.model = "ui-test-model" }
                    s.articles = [Article(title: "离线阅读夹具", text: "We abbreviate a name. An abbreviation shows our ability to communicate.", translation: "我们缩写名字。缩写体现沟通能力。", book: book, words: words, questions: [ReadingQuestion(q: "本文讨论什么？", options: ["缩写", "天气", "旅行", "运动"], correct: 0)])]
                }
            }
            return model
        }
        #endif
        return AppModel()
    }
}

#if DEBUG
private final class UITestReadingProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let article: [String: Any] = ["title": "模拟生成的阅读", "article": "We abbreviate a name. An abbreviation shows our ability to communicate. This ab tool helps us work.", "translation": "这是一篇仅用于界面验收的模拟阅读。", "questions": (0..<3).map { ["q": "理解题 \($0 + 1)", "options": ["正确答案", "选项二", "选项三", "选项四"], "correct": 0] as [String: Any] }]
        let content = String(decoding: try! JSONSerialization.data(withJSONObject: article), as: UTF8.self)
        let data = try! JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": content]]]])
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
#endif
