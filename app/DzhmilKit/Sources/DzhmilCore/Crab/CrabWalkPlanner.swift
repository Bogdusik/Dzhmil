import CoreGraphics
import Foundation

public enum CrabWalkPlanner {
    public static let speed: CGFloat = 70
    public static let pauseRange: ClosedRange<TimeInterval> = 6...20
    public static let distanceRange: ClosedRange<CGFloat> = 80...400
    public static let maxDwellOnDock: TimeInterval = 4
    public static let shuffleRange: ClosedRange<CGFloat> = 60...90

    public static func pause(using rng: inout some RandomNumberGenerator) -> TimeInterval {
        .random(in: pauseRange, using: &rng)
    }

    public static func target(from x: CGFloat, line: CrabGround.Line, using rng: inout some RandomNumberGenerator) -> CGFloat {
        step(from: x, line: line, distances: distanceRange, using: &rng)
    }

    public static func shuffle(from x: CGFloat, line: CrabGround.Line, using rng: inout some RandomNumberGenerator) -> CGFloat {
        step(from: x, line: line, distances: shuffleRange, using: &rng)
    }

    private static func step(from x: CGFloat, line: CrabGround.Line, distances: ClosedRange<CGFloat>,
                             using rng: inout some RandomNumberGenerator) -> CGFloat {
        let start = line.clamp(x)
        let room: [CGFloat] = [start - line.minX, line.maxX - start]
        var side = Bool.random(using: &rng) ? 1 : 0
        if room[side] < distances.lowerBound { side = 1 - side }
        let sign: CGFloat = side == 0 ? -1 : 1
        guard room[side] >= distances.lowerBound else {
            let far = room[0] > room[1] ? line.minX : line.maxX
            return far
        }
        let distance = CGFloat.random(in: distances.lowerBound...min(distances.upperBound, room[side]), using: &rng)
        return line.clamp(start + sign * distance)
    }
}
