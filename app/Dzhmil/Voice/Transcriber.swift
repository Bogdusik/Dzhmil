import Foundation
@preconcurrency import WhisperKit
import DzhmilCore

actor Transcriber {
    static let defaultModel = "openai_whisper-large-v3-v20240930_turbo_632MB"
    static var modelsDirectory: URL { ProfileStore.defaultDirectory.appendingPathComponent("models", isDirectory: true) }

    private let model: String
    private var pipe: WhisperKit?
    private var loader: HearingLoader?

    init(model: String = Transcriber.defaultModel) {
        self.model = model
    }

    static var isModelDownloaded: Bool {
        let root = modelsDirectory.path
        guard let e = FileManager.default.enumerator(atPath: root) else { return false }
        for case let path as String in e where path.hasSuffix(defaultModel) { return true }
        return false
    }

    private var hearing: HearingLoader {
        if let loader { return loader }
        let created = HearingLoader { [weak self] in try await self?.load() }
        loader = created
        return created
    }

    func startLoading() async -> HearingLoader.Status {
        await hearing.start()
    }

    func prepare() async throws {
        try await hearing.waitUntilReady()
    }

    private func load() async throws {
        let started = Date()
        Log.app.notice("Hearing: loading \(self.model, privacy: .public)")
        do {
            try FileManager.default.createDirectory(at: Self.modelsDirectory, withIntermediateDirectories: true)
            let config = WhisperKitConfig(model: model, downloadBase: Self.modelsDirectory, verbose: false, logLevel: .error, prewarm: true, load: true, download: true)
            pipe = try await WhisperKit(config)
            Log.app.notice("Hearing: ready after \(Date().timeIntervalSince(started), format: .fixed(precision: 0))s")
        } catch {
            Log.app.error("Hearing: load failed after \(Date().timeIntervalSince(started), format: .fixed(precision: 0))s: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    func transcribe(_ samples: [Float], language: Language = .english) async throws -> String {
        try await prepare()
        guard let pipe else { return "" }
        let options = DecodingOptions(task: .transcribe, language: language.rawValue, detectLanguage: false, skipSpecialTokens: true, withoutTimestamps: true)
        let results: [TranscriptionResult] = try await pipe.transcribe(audioArray: samples, decodeOptions: options)
        return results.map(\.text).joined(separator: " ")
    }

    static func loadAudio(path: String) throws -> [Float] {
        try AudioProcessor.loadAudioAsFloatArray(fromPath: path)
    }
}
