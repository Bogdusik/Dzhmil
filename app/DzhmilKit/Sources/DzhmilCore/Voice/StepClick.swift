import Foundation

public enum StepClick {
    public static let duration: Double = 0.03
    public static let peak: Float = 0.18

    public static func samples(sampleRate: Double) -> [Float] {
        let count = Int((sampleRate * duration).rounded())
        return (0..<count).map { i in
            let t = Double(i) / sampleRate
            let envelope = exp(-t * 260)
            let tone = sin(2 * .pi * 2_300 * t) * 0.7 + sin(2 * .pi * 3_700 * t) * 0.3
            return Float(tone * envelope) * peak
        }
    }
}

public struct StepMeter: Sendable {
    public static let stride: CGFloat = 18

    private var distance: CGFloat = 0

    public init() {}

    public mutating func advance(by step: CGFloat) -> Bool {
        distance += abs(step)
        guard distance >= Self.stride else { return false }
        distance -= Self.stride
        return true
    }
}
