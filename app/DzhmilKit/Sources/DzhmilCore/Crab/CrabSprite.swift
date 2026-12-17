import CoreGraphics

public enum CrabSprite {
    public typealias Grid = [[Character]]

    public struct Cell: Hashable, Sendable {
        public var col: Int
        public var row: Int
        public init(col: Int, row: Int) {
            self.col = col
            self.row = row
        }
    }

    public enum Claw: CaseIterable, Sendable { case rest, open, closed, folded, raised, raisedOpen }

    public enum Eye: Hashable, Sendable {
        case open(pupil: Cell)
        case squint
        case closed
    }

    public static let pixel: CGFloat = 3
    public static let columns = 28
    public static let rows = 13

    public static let palette: [Character: UInt32] = [
        "B": DronePaint.turquoise, "H": 0x7FF0D6, "D": 0x00A383, "C": DronePaint.turquoise, "A": 0x00A383,
        "S": 0x00A383, "W": 0xFFFFFF, "P": 0x0A1B20, "M": 0x0A1B20, "L": DronePaint.frame,
    ]

    public static let base = parse("""
        ..C..C................C..C..
        ..C..CC..WW......WW..CC..C..
        ..CC.CC..WP......PW..CC.CC..
        ...CCCC..SS......SS..CCCC...
        ....CC...SS......SS...CC....
        ....AA.BBBBBBBBBBBBBB.AA....
        ....AABBHHHHHHHHHHHHBBAA....
        .....ABBBBBBBBBBBBBBBBA.....
        ......BBBBBBBBBBBBBBBB......
        ......BBBBBBMMMMBBBBBB......
        ....LLDDDDDDDDDDDDDDDDLL....
        ...L..LL.L........L.LL..L...
        ..L..L...L........L...L..L..
        """)

    public static let shellOrigin = Cell(col: 6, row: 5)
    public static let legsOrigin = Cell(col: 0, row: 10)
    public static let eyeOrigins = [Cell(col: 9, row: 1), Cell(col: 17, row: 1)]

    public static func clawOrigin(right: Bool) -> Cell {
        Cell(col: right ? 21 : 1, row: -3)
    }

    private static let shellFlat = parse("""
        .BBBBBBBBBBBBBB.
        BBHHHHHHHHHHHHBB
        BBBBBBBBBBBBBBBB
        BBBBBBBBBBBBBBBB
        BBBBBBMMMMBBBBBB
        DDDDDDDDDDDDDDDD
        """)

    private static let shellHappy = parse("""
        .BBBBBBBBBBBBBB.
        BBHHHHHHHHHHHHBB
        BBBBBBBBBBBBBBBB
        BBBBBBMBBMBBBBBB
        BBBBBBBMMBBBBBBB
        DDDDDDDDDDDDDDDD
        """)

    private static let legFrames = [
        parse("""
            ....LL................LL....
            ...L..LL.L........L.LL..L...
            ..L..L...L........L...L..L..
            """),
        parse("""
            ....LL................LL....
            ...L..L.L..........L.L..L...
            ....L..L.L........L.L..L....
            """),
    ]

    private static let claws: [Claw: Grid] = [
        .rest: parse("""
            ......
            ......
            ......
            .C..C.
            .C..CC
            .CC.CC
            ..CCCC
            ...CC.
            ...AA.
            ...AA.
            ....A.
            """),
        .open: parse("""
            ......
            ......
            ......
            C...C.
            C...CC
            .CC.CC
            ..CCCC
            ...CC.
            ...AA.
            ...AA.
            ....A.
            """),
        .closed: parse("""
            ......
            ......
            ......
            ..CC..
            .C.CCC
            .CCCCC
            ..CCCC
            ...CC.
            ...AA.
            ...AA.
            ....A.
            """),
        .folded: parse("""
            ......
            ......
            ......
            ......
            ......
            ......
            ..CC..
            .C.CCC
            .CCCCC
            ..CCCC
            ...CC.
            """),
        .raised: parse("""
            .C..C.
            .C..CC
            .CC.CC
            ..CCCC
            ...CC.
            ...AA.
            ...AA.
            ...AA.
            ...AA.
            ...AA.
            ....A.
            """),
        .raisedOpen: parse("""
            C...C.
            C...CC
            .CC.CC
            ..CCCC
            ...CC.
            ...AA.
            ...AA.
            ...AA.
            ...AA.
            ...AA.
            ....A.
            """),
    ]

    private static let eyeOpen = parse("""
        WW
        WW
        SS
        SS
        """)

    private static let eyeSquint = parse("""
        PP
        ..
        SS
        SS
        """)

    private static let eyeClosed = parse("""
        ..
        PP
        SS
        SS
        """)

    public static let bubble = parse("""
        .H.
        H.H
        .H.
        """)

    public static let zzz = parse("""
        LLL
        ..L
        .L.
        LLL
        """)

    public static func parse(_ text: String) -> Grid {
        text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map(Array.init)
    }

    public static func mirrored(_ grid: Grid) -> Grid {
        grid.map { $0.reversed() }
    }

    public static func compose(_ parts: [(Grid, Cell)], columns: Int, rows: Int) -> Grid {
        var canvas = Grid(repeating: Array(repeating: ".", count: columns), count: rows)
        for (grid, origin) in parts {
            for (r, row) in grid.enumerated() {
                for (c, key) in row.enumerated() where key != "." {
                    let x = origin.col + c, y = origin.row + r
                    guard (0..<columns).contains(x), (0..<rows).contains(y) else { continue }
                    canvas[y][x] = key
                }
            }
        }
        return canvas
    }

    public static func rgba(_ grid: Grid) -> [UInt8] {
        grid.flatMap { row in
            row.flatMap { key -> [UInt8] in
                guard let hex = palette[key] else { return [0, 0, 0, 0] }
                return [UInt8(hex >> 16 & 0xFF), UInt8(hex >> 8 & 0xFF), UInt8(hex & 0xFF), 0xFF]
            }
        }
    }

    public static func shell(happy: Bool) -> Grid {
        happy ? shellHappy : shellFlat
    }

    public static func legs(_ frame: Int) -> Grid {
        legFrames[frame % legFrames.count]
    }

    public static func claw(_ claw: Claw, right: Bool) -> Grid {
        let grid = claws[claw] ?? []
        return right ? mirrored(grid) : grid
    }

    public static func eye(_ eye: Eye) -> Grid {
        switch eye {
        case .squint: return eyeSquint
        case .closed: return eyeClosed
        case .open(let pupil):
            var grid = eyeOpen
            grid[min(1, max(0, pupil.row))][min(1, max(0, pupil.col))] = "P"
            return grid
        }
    }

    public static func pupil(looking offset: CGVector, leftEye: Bool) -> Cell {
        let col = offset.dx >= 1 ? 1 : offset.dx <= -1 ? 0 : (leftEye ? 1 : 0)
        return Cell(col: col, row: offset.dy >= 1 ? 0 : 1)
    }
}
