import Foundation

public actor HearingLoader {
    public enum Status: Equatable, Sendable { case idle, loading, ready, failed }

    public private(set) var status = Status.idle
    private let load: @Sendable () async throws -> Void
    private var task: Task<Void, Error>?

    public init(load: @escaping @Sendable () async throws -> Void) {
        self.load = load
    }

    @discardableResult
    public func start() -> Status {
        guard status == .idle || status == .failed else { return status }
        status = .loading
        let load = self.load
        task = Task {
            do {
                try await load()
                status = .ready
            } catch {
                status = .failed
                throw error
            }
        }
        return status
    }

    public func waitUntilReady() async throws {
        start()
        try await task?.value
    }
}

public enum VoiceHearing {
    public enum Decision: Equatable, Sendable { case transcribe, warmingUp, downloading }

    public static func decide(_ status: HearingLoader.Status, modelDownloaded: Bool) -> Decision {
        if status == .ready { return .transcribe }
        return modelDownloaded ? .warmingUp : .downloading
    }
}
