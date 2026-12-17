import Testing
@testable import DzhmilCore

@Suite struct StepClickTests {
    @Test func isAShortSoftClick() {
        let samples = StepClick.samples(sampleRate: 48_000)
        #expect(samples.count == 1_440)
        #expect(samples.allSatisfy { abs($0) <= StepClick.peak + 1e-6 })
        #expect(samples.map(abs).max()! > StepClick.peak * 0.5)
    }

    @Test func decays() {
        let samples = StepClick.samples(sampleRate: 44_100)
        let tenth = samples.count / 10
        let head = samples.prefix(tenth).map(abs).reduce(0, +)
        let tail = samples.suffix(tenth).map(abs).reduce(0, +)
        #expect(tail < head * 0.1)
    }

    @Test func isTheSameEveryTime() {
        #expect(StepClick.samples(sampleRate: 48_000) == StepClick.samples(sampleRate: 48_000))
    }

    @Test func stepsComeEveryFewPixelsOfWalking() {
        var meter = StepMeter()
        var clicks = 0
        for _ in 0..<70 { if meter.advance(by: 1) { clicks += 1 } }
        #expect(clicks == Int(70 / StepMeter.stride))
        let still = meter.advance(by: 0)
        #expect(!still)
    }
}
