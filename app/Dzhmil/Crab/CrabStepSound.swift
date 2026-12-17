import AVFoundation
import DzhmilCore

@MainActor
final class CrabStepSound {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var buffer: AVAudioPCMBuffer?
    private var stopTask: Task<Void, Never>?

    var enabled = false {
        didSet {
            guard enabled != oldValue, !enabled else { return }
            stop()
        }
    }

    func step() {
        guard enabled else { return }
        start()
        guard let buffer else { return }
        player.scheduleBuffer(buffer, at: nil)
        if !player.isPlaying { player.play() }
        stopTask?.cancel()
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    private func start() {
        guard buffer == nil else { return }
        let rate = engine.outputNode.inputFormat(forBus: 0).sampleRate
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return }
        let samples = StepClick.samples(sampleRate: rate)
        guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = pcm.floatChannelData?[0] else { return }
        pcm.frameLength = AVAudioFrameCount(samples.count)
        for (i, s) in samples.enumerated() { channel[i] = s }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
            buffer = pcm
        } catch {
            engine.detach(player)
        }
    }

    private func stop() {
        stopTask?.cancel()
        guard buffer != nil else { return }
        player.stop()
        engine.stop()
        engine.detach(player)
        buffer = nil
    }
}
