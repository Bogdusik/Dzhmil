import CoreGraphics

public enum CrabGround {
    static let dockThreshold: CGFloat = 8
    static let floorLift: CGFloat = 2

    public struct Line: Equatable, Sendable {
        public var y: CGFloat
        public var minX: CGFloat
        public var maxX: CGFloat
        public var onDock: Bool

        public init(y: CGFloat, minX: CGFloat, maxX: CGFloat, onDock: Bool) {
            self.y = y
            self.minX = minX
            self.maxX = maxX
            self.onDock = onDock
        }

        public func clamp(_ x: CGFloat) -> CGFloat {
            min(max(x, minX), maxX)
        }
    }

    public static func line(screen: ScreenGeometry, crabWidth: CGFloat) -> Line {
        let f = screen.frame, v = screen.visibleFrame
        let onDock = v.minY - f.minY > dockThreshold
        let half = crabWidth / 2
        var minX = v.minX + half, maxX = v.maxX - half
        if minX > maxX {
            minX = v.midX
            maxX = v.midX
        }
        return Line(y: onDock ? v.minY : f.minY + floorLift, minX: minX, maxX: maxX, onDock: onDock)
    }
}
