import CoreGraphics
import Foundation

public struct CrabPerch: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case ground
        case windowTop(CGRect)
        case ceiling
        case glass
    }

    public let kind: Kind
    public let line: CrabGround.Line

    public var orientation: CrabPose.Orientation {
        switch kind {
        case .ceiling: .ceiling
        case .glass: .glass
        case .ground, .windowTop: .ground
        }
    }

    public static func ground(_ line: CrabGround.Line) -> CrabPerch {
        CrabPerch(kind: .ground, line: line)
    }

    public static func ground(screen: ScreenGeometry, crabWidth: CGFloat) -> CrabPerch {
        ground(CrabGround.line(screen: screen, crabWidth: crabWidth))
    }

    public static func windowTop(_ rect: CGRect, screen: ScreenGeometry, crabWidth: CGFloat) -> CrabPerch? {
        let v = screen.visibleFrame
        let minX = max(rect.minX, v.minX) + crabWidth / 2
        let maxX = min(rect.maxX, v.maxX) - crabWidth / 2
        guard minX <= maxX, rect.maxY > v.minY, rect.maxY < v.maxY else { return nil }
        return CrabPerch(kind: .windowTop(rect), line: CrabGround.Line(y: rect.maxY, minX: minX, maxX: maxX, onDock: false))
    }

    public static func ceiling(screen: ScreenGeometry, crabWidth: CGFloat) -> CrabPerch {
        let v = screen.visibleFrame
        let minX = v.minX + crabWidth / 2, maxX = v.maxX - crabWidth / 2
        return CrabPerch(kind: .ceiling, line: CrabGround.Line(y: v.maxY, minX: min(minX, v.midX), maxX: max(maxX, v.midX), onDock: false))
    }

    public static func glass(at point: CGPoint) -> CrabPerch {
        CrabPerch(kind: .glass, line: CrabGround.Line(y: point.y, minX: point.x, maxX: point.x, onDock: false))
    }

    public static func candidates(screen: ScreenGeometry, windowTops: [CGRect], crabWidth: CGFloat) -> [CrabPerch] {
        [ground(screen: screen, crabWidth: crabWidth), ceiling(screen: screen, crabWidth: crabWidth)]
            + windowTops.compactMap { windowTop($0, screen: screen, crabWidth: crabWidth) }
    }

    public func stillThere(windowTops: [CGRect]) -> Bool {
        guard case .windowTop(let rect) = kind else { return true }
        return windowTops.contains {
            abs($0.minX - rect.minX) < 1 && abs($0.maxX - rect.maxX) < 1 && abs($0.maxY - rect.maxY) < 1
        }
    }
}

public struct CrabJump: Equatable, Sendable {
    public static let durationRange: ClosedRange<TimeInterval> = 0.35...0.9
    public static let delayRange: ClosedRange<TimeInterval> = 30...90

    public let from: CGPoint
    public let to: CGPoint
    public let duration: TimeInterval
    public let height: CGFloat

    public init(from: CGPoint, to: CGPoint) {
        self.from = from
        self.to = to
        let distance = hypot(to.x - from.x, to.y - from.y)
        duration = min(Self.durationRange.upperBound, max(Self.durationRange.lowerBound, Double(distance) / 900))
        height = min(220, 36 + distance * 0.25)
    }

    public func position(at t: TimeInterval) -> CGPoint {
        guard t > 0 else { return from }
        guard t < duration else { return to }
        let s = CGFloat(t / duration)
        let x = (to.x - from.x) * s
        let y = (to.y - from.y) * s + 4 * height * s * (1 - s)
        func snap(_ v: CGFloat) -> CGFloat { (v / CrabSprite.pixel).rounded() * CrabSprite.pixel }
        return CGPoint(x: from.x + snap(x), y: from.y + snap(y))
    }

    public static func nextDelay(using rng: inout some RandomNumberGenerator) -> TimeInterval {
        .random(in: delayRange, using: &rng)
    }
}
