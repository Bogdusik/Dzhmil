import CoreGraphics

public struct CrabPose: Equatable, Sendable {
    public enum Eyes: Sendable { case open, squint, closed }
    public enum Claws: Sendable { case rest, wave, clap, folded, open, half, tap, hold }
    public enum Legs: Sendable { case still, walk, wiggle, spread }
    public enum Orientation: Sendable { case ground, ceiling, glass }

    public var eyes: Eyes
    public var claws: Claws
    public var legs: Legs
    public var happyMouth: Bool
    public var zzz: Bool
    public var sway: Bool
    public var stalksUp = false
    public var pupilsUp = false
    public var talking = false
    public var droopy = false
    public var paper = false
    public var orientation = Orientation.ground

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
        case .falling, .jumping:
            p.claws = .open
        case .clinging:
            p.legs = .spread
            p.orientation = .glass
        }
        return p
    }

    public static func pose(for state: DroneState, holdingBubble: Bool = false) -> CrabPose {
        var p = pose(for: CrabState.idle)
        switch state {
        case .hover:
            break
        case .flying:
            p.legs = .walk
        case .listening:
            p.stalksUp = true
            p.claws = .half
        case .thinking:
            p.pupilsUp = true
            p.claws = .tap
        case .speaking:
            p.talking = true
            p.claws = .hold
        case .confirming:
            p.claws = .hold
            p.pupilsUp = true
        case .celebrating:
            p.claws = .clap
            p.happyMouth = true
        case .error:
            p.droopy = true
            p.claws = .folded
        case .sleeping:
            return pose(for: CrabState.sleeping)
        }
        if holdingBubble, p.claws == .rest { p.claws = .hold }
        return p
    }
}

public enum CrabReaction {
    public static let startle: [CrabEffect] = [.wideEyes, .hop]
    public static let screenshot: [CrabEffect] = [.doubleSnip]

    public static func effects(for emotion: Emotion) -> [CrabEffect] {
        switch emotion {
        case .happy: [.hop, .smile]
        case .laugh: [.fastSway, .smile]
        case .surprised: [.wideEyes, .jumpBack]
        case .thinking: [.tapClaw]
        case .sad: [.droop]
        }
    }

    public static func effects(for gesture: IdleGesture) -> [CrabEffect] {
        switch gesture {
        case .lookAround: [.lookAround]
        case .tilt: [.sway]
        case .hop: [.hop]
        case .yawn: [.yawn]
        case .barrelRoll: [.doubleSnip]
        }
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
