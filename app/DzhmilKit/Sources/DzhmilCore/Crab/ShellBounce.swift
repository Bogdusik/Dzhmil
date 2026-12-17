import CoreGraphics
import Foundation

public struct ShellBounce: Sendable {
    public enum Phase: Sendable { case bouncing, returning, home }

    public static let speed: CGFloat = 900
    public static let duration: TimeInterval = 30
    public static let maxStep: TimeInterval = 0.05
    static let spinStep: CGFloat = 30

    public let home: CGPoint
    public let bounds: CGRect
    public private(set) var position: CGPoint
    public private(set) var velocity: CGVector
    public private(set) var phase = Phase.bouncing
    public private(set) var elapsed: TimeInterval = 0
    private var travelled: CGFloat = 0

    public init(home: CGPoint, bounds: CGRect, angle: Double) {
        self.home = CGPoint(x: min(max(home.x, bounds.minX), bounds.maxX), y: min(max(home.y, bounds.minY), bounds.maxY))
        self.bounds = bounds
        position = self.home
        velocity = CGVector(dx: CGFloat(cos(angle)) * Self.speed, dy: CGFloat(sin(angle)) * Self.speed)
    }

    public var spinFrame: Int { Int(travelled / Self.spinStep) % 4 }

    public mutating func comeHome() {
        if phase == .bouncing { phase = .returning }
    }

    public mutating func step(dt: TimeInterval) {
        let dt = min(Self.maxStep, max(0, dt))
        elapsed += dt
        switch phase {
        case .bouncing:
            var p = CGPoint(x: position.x + velocity.dx * dt, y: position.y + velocity.dy * dt)
            if p.x < bounds.minX { p.x = min(bounds.maxX, 2 * bounds.minX - p.x); velocity.dx = abs(velocity.dx) }
            if p.x > bounds.maxX { p.x = max(bounds.minX, 2 * bounds.maxX - p.x); velocity.dx = -abs(velocity.dx) }
            if p.y < bounds.minY { p.y = min(bounds.maxY, 2 * bounds.minY - p.y); velocity.dy = abs(velocity.dy) }
            if p.y > bounds.maxY { p.y = max(bounds.minY, 2 * bounds.maxY - p.y); velocity.dy = -abs(velocity.dy) }
            position = p
            travelled += Self.speed * dt
            if elapsed >= Self.duration { phase = .returning }
        case .returning:
            let dx = home.x - position.x, dy = home.y - position.y
            let distance = hypot(dx, dy)
            let reach = Self.speed * dt
            if distance <= reach {
                position = home
                phase = .home
            } else {
                velocity = CGVector(dx: dx / distance * Self.speed, dy: dy / distance * Self.speed)
                position = CGPoint(x: position.x + dx / distance * reach, y: position.y + dy / distance * reach)
            }
            travelled += min(reach, distance)
        case .home:
            break
        }
    }
}
