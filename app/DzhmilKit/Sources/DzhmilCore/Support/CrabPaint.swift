public struct CrabLook: Equatable, Sendable {
    public var shell: UInt32
    public var claws: UInt32
    public var legs: UInt32

    public init(shell: UInt32 = DronePaint.turquoise, claws: UInt32 = DronePaint.turquoise, legs: UInt32 = DronePaint.frame) {
        self.shell = shell
        self.claws = claws
        self.legs = legs
    }
}

public struct CrabPaint: Equatable, Sendable {
    static let turquoiseHighlight: UInt32 = 0x7FF0D6
    static let turquoiseShade: UInt32 = 0x00A383
    static let ink: UInt32 = 0x0A1B20

    public let shell, highlight, underside, stalks, claws, arms, legs: UInt32

    public init(_ look: CrabLook) {
        shell = look.shell
        claws = look.claws
        legs = look.legs
        if look.shell == DronePaint.turquoise {
            highlight = Self.turquoiseHighlight
            underside = Self.turquoiseShade
        } else {
            highlight = Self.lighter(look.shell)
            underside = Self.darker(look.shell)
        }
        stalks = underside
        arms = look.claws == DronePaint.turquoise ? Self.turquoiseShade : Self.darker(look.claws)
    }

    static func lighter(_ hex: UInt32) -> UInt32 {
        DronePaint.mix(hex, 0xFFFFFF, 0.5)
    }

    static func darker(_ hex: UInt32) -> UInt32 {
        DronePaint.mix(hex, 0x000000, 0.23)
    }
}
