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

    public enum Claw: CaseIterable, Sendable { case rest, open, closed, folded, raised, raisedOpen, half }

    public enum Eye: Hashable, Sendable {
        case open(pupil: Cell)
        case squint
        case closed
        case wide(pupil: Cell)
    }

    public static let pixel: CGFloat = 3
    public static let columns = 28
    public static let rows = 13

    public static let palette = palette(for: CrabLook())

    public static func palette(for look: CrabLook) -> [Character: UInt32] {
        let paint = CrabPaint(look)
        return ["B": paint.shell, "H": paint.highlight, "D": paint.underside, "C": paint.claws, "A": paint.arms,
                "S": paint.stalks, "W": 0xFFFFFF, "P": CrabPaint.ink, "M": CrabPaint.ink, "L": paint.legs]
    }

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

    private static let shellOpen = parse("""
        .BBBBBBBBBBBBBB.
        BBHHHHHHHHHHHHBB
        BBBBBBBBBBBBBBBB
        BBBBBBMMMMBBBBBB
        BBBBBBMMMMBBBBBB
        DDDDDDDDDDDDDDDD
        """)

    private static let legsSpread = parse("""
        ..LLLL................LLLL..
        .L......L..........L......L.
        L........L........L........L
        """)

    public static let paper = parse("""
        WWWW
        WLLW
        WWWW
        WLLW
        WWWW
        """)

    private static let shellBall = parse("""
        ...BBBB...
        .BBHHBBBB.
        .BHHBBBBB.
        BBHBBBBBBB
        BBBBBBBBBB
        BBBBBBBBBB
        BBBBBBBBDB
        .BBBBBBDD.
        .BBBBDDDB.
        ...BBBB...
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
        .half: parse("""
            ......
            .C..C.
            .C..CC
            .CC.CC
            ..CCCC
            ...CC.
            ...AA.
            ...AA.
            ...AA.
            ...AA.
            ....A.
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
        rgba(grid, palette: palette)
    }

    public static func rgba(_ grid: Grid, palette: [Character: UInt32]) -> [UInt8] {
        grid.flatMap { row in
            row.flatMap { key -> [UInt8] in
                guard let hex = palette[key] else { return [0, 0, 0, 0] }
                return [UInt8(hex >> 16 & 0xFF), UInt8(hex >> 8 & 0xFF), UInt8(hex & 0xFF), 0xFF]
            }
        }
    }

    public static func shell(happy: Bool, open: Bool = false) -> Grid {
        open ? shellOpen : happy ? shellHappy : shellFlat
    }

    public static func legs(_ frame: Int, spread: Bool = false) -> Grid {
        spread ? legsSpread : legFrames[frame % legFrames.count]
    }

    public static func flippedVertically(_ grid: Grid) -> Grid {
        grid.reversed()
    }

    public static func rotated(_ grid: Grid) -> Grid {
        guard let width = grid.first?.count else { return grid }
        return (0..<width).map { c in grid.indices.reversed().map { r in grid[r][c] } }
    }

    public static func shellSpin(_ frame: Int) -> Grid {
        (0..<(frame % 4)).reduce(shellBall) { grid, _ in rotated(grid) }
    }

    public static func shellTuck(_ frame: Int) -> Grid {
        let folded = [(claw(.folded, right: false), clawOrigin(right: false)), (claw(.folded, right: true), clawOrigin(right: true))]
        switch frame {
        case 0:
            return compose([(legs(0), legsOrigin), (shell(happy: false), shellOrigin)] + folded
                           + eyeOrigins.map { (eye(.closed), $0) }, columns: columns, rows: rows)
        case 1:
            return compose([(shell(happy: false), shellOrigin)] + folded, columns: columns, rows: rows)
        default:
            return compose([(shellBall, Cell(col: 9, row: 3))], columns: columns, rows: rows)
        }
    }

    public static func claw(_ claw: Claw, right: Bool) -> Grid {
        let grid = claws[claw] ?? []
        return right ? mirrored(grid) : grid
    }

    public static func eye(_ eye: Eye, stretch: Int = 0) -> Grid {
        let grid: Grid
        switch eye {
        case .squint: grid = eyeSquint
        case .closed: grid = eyeClosed
        case .open(let pupil):
            var open = eyeOpen
            open[min(1, max(0, pupil.row))][min(1, max(0, pupil.col))] = "P"
            grid = open
        case .wide(let pupil):
            var wide = [["W", "W"], ["W", "W"], ["W", "W"], ["S", "S"], ["S", "S"]] as Grid
            wide[1][min(1, max(0, pupil.col))] = "P"
            grid = wide
        }
        return grid + Array(repeating: ["S", "S"], count: max(0, stretch))
    }

    public static func pupil(looking offset: CGVector, leftEye: Bool) -> Cell {
        let col = offset.dx >= 1 ? 1 : offset.dx <= -1 ? 0 : (leftEye ? 1 : 0)
        return Cell(col: col, row: offset.dy >= 1 ? 0 : 1)
    }
}
