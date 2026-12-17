import Foundation
import Testing
@testable import DzhmilCore

private actor Calls {
    var count = 0
    func hit() { count += 1 }
}

private struct LoadFailed: Error {}

@Suite struct HearingLoaderTests {
    @Test func startReturnsAtOnceWhileTheLoadIsStillRunning() async throws {
        let calls = Calls()
        let (gate, open) = AsyncStream<Void>.makeStream()
        let loader = HearingLoader {
            await calls.hit()
            for await _ in gate { return }
        }
        #expect(await loader.status == .idle)
        #expect(await loader.start() == .loading)
        #expect(await loader.start() == .loading)
        open.yield()
        try await loader.waitUntilReady()
        #expect(await loader.status == .ready)
        #expect(await loader.start() == .ready)
        #expect(await calls.count == 1)
    }

    @Test func aFailedLoadIsRetriedOnTheNextStart() async throws {
        let calls = Calls()
        let loader = HearingLoader {
            await calls.hit()
            if await calls.count == 1 { throw LoadFailed() }
        }
        await #expect(throws: LoadFailed.self) { try await loader.waitUntilReady() }
        #expect(await loader.status == .failed)
        try await loader.waitUntilReady()
        #expect(await loader.status == .ready)
        #expect(await calls.count == 2)
    }

    @Test func voiceTranscribesOnlyWhenHearingIsReady() {
        #expect(VoiceHearing.decide(.ready, modelDownloaded: true) == .transcribe)
        #expect(VoiceHearing.decide(.loading, modelDownloaded: true) == .warmingUp)
        #expect(VoiceHearing.decide(.idle, modelDownloaded: true) == .warmingUp)
        #expect(VoiceHearing.decide(.failed, modelDownloaded: true) == .warmingUp)
        #expect(VoiceHearing.decide(.loading, modelDownloaded: false) == .downloading)
    }
}
