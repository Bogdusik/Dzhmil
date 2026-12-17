import CoreGraphics

public struct CrabPose: Equatable, Sendable {
    public enum Eyes: Sendable { case open, squint, closed }
    public enum Claws: Sendable { case rest, wave, clap, folded, open }
    public enum Legs: Sendable { case still, walk, wiggle }

    public var eyes: Eyes
    public var claws: Claws
    public var legs: Legs
    public var happyMouth: Bool
    public var zzz: Bool
    public var sway: Bool

    public init(eyes: Eyes, claws: Claws, legs: Legs, happyMouth: Bool, zzz: Bool, sway: Bool) {
        self.eyes = eyes
        self.claws = claws
        self.legs = legs
        self.happyMouth = happyMouth
        self.zzz = zzz
        self.sway = sway
    }

    public static func pose(for state: CrabState) -> CrabPose {
        var p = CrabPose(eyes: .open, claws: .rest, legs: .still, happyMouth: false, zzz: false, sway: false)
        switch state {
        case .idle, .watching:
            break
        case .walking:
            p.legs = .walk
        case .waving:
            p.claws = .wave
            p.happyMouth = true
        case .clapping:
            p.claws = .clap
            p.happyMouth = true
        case .sleeping:
            p.eyes = .closed
            p.claws = .folded
            p.zzz = true
        case .petted:
            p.eyes = .squint
            p.happyMouth = true
            p.sway = true
        case .carried:
            p.claws = .open
            p.legs = .wiggle
        case .falling:
            p.claws = .open
        }
        return p
    }
}

public enum CrabEyes {
    static let maxX: CGFloat = 3
    static let maxY: CGFloat = 2
    static let fullAt: CGFloat = 120

    public static func offset(eyes: CGPoint, target: CGPoint) -> CGVector {
        let dx = (target.x - eyes.x) / fullAt * maxX
        let dy = (target.y - eyes.y) / fullAt * maxY
        return CGVector(dx: min(maxX, max(-maxX, dx)), dy: min(maxY, max(-maxY, dy)))
    }
}
