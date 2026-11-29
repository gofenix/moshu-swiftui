import AVFoundation
import CryptoKit
import Foundation
import MoshuCore

@MainActor @Observable
final class AudioService {
    private static let configureSession = Task<Void, Never>.detached {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
    }

    private let player = WordAudioPlayer()
    private let speech = AVSpeechSynthesizer()
    private let directory: URL
    private var generation = 0
    private(set) var busy = false

    init(directory: URL) {
        self.directory = directory
    }

    func stop() {
        generation += 1
        let token = generation
        Task { [player] in await player.stop(before: token) }
        speech.stopSpeaking(at: .immediate)
        busy = false
    }

    func speak(_ text: String, accent: String, system: Bool) async throws {
        try Task.checkCancellation()
        stop()
        let token = generation
        busy = !system
        defer { if token == generation { busy = false } }

        do {
            let bytes = system ? nil : try await audioData(for: text, accent: accent, token: token)
            await Self.configureSession.value
            try checkCurrent(token)

            if let bytes {
                try await player.play(bytes, generation: token)
            } else {
                await player.stop(before: token)
                try checkCurrent(token)
                let activated = try await AVAudioSession.sharedInstance().activate()
                try checkCurrent(token)
                guard activated else { throw MoshuError.message("音频会话启动失败。") }

                let utterance = AVSpeechUtterance(string: text)
                utterance.voice = AVSpeechSynthesisVoice(language: accent == "uk" ? "en-GB" : "en-US")
                utterance.rate = 0.42
                speech.speak(utterance)
            }
        } catch {
            try checkCurrent(token)
            throw error
        }
    }

    private func checkCurrent(_ token: Int) throws {
        try Task.checkCancellation()
        guard token == generation else { throw CancellationError() }
    }

    private func audioData(for text: String, accent: String, token: Int) async throws -> Data {
        let hash = SHA256.hash(data: Data("\(accent):\(text)".utf8)).map { String(format: "%02x", $0) }.joined()
        let file = directory.appendingPathComponent(hash + ".mp3")
        if FileManager.default.fileExists(atPath: file.path) { return try Data(contentsOf: file) }

        var components = URLComponents(string: "https://dict.youdao.com/dictvoice")!
        components.queryItems = [URLQueryItem(name: "audio", value: text), URLQueryItem(name: "type", value: accent == "uk" ? "1" : "2")]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 8
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.value(forHTTPHeaderField: "Content-Type")?.contains("audio") == true,
              !data.isEmpty, data.count < 2_000_000 else { throw MoshuError.message("音频服务响应无效。") }
        try checkCurrent(token)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        return data
    }
}

// AVAudioPlayer starts and releases the audio hardware synchronously.
private actor WordAudioPlayer {
    private var player: AVAudioPlayer?
    private var generation = 0

    func stop(before token: Int) {
        guard token > generation else { return }
        generation = token
        player?.stop()
        player = nil
    }

    func play(_ bytes: Data, generation token: Int) throws {
        try Task.checkCancellation()
        guard token >= generation else { throw CancellationError() }
        stop(before: token)

        let player = try AVAudioPlayer(data: bytes)
        guard player.play() else { throw MoshuError.message("音频播放失败。") }
        self.player = player
    }
}
