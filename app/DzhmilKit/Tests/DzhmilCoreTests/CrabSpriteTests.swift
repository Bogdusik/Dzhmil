import CoreGraphics
import Testing
@testable import DzhmilCore

@Suite struct CrabSpriteTests {
    typealias Cell = CrabSprite.Cell

    var allGrids: [CrabSprite.Grid] {
        var grids = [CrabSprite.base, CrabSprite.shell(happy: false), CrabSprite.shell(happy: true),
                     CrabSprite.legs(0), CrabSprite.legs(1), CrabSprite.bubble, CrabSprite.zzz,
                     CrabSprite.eye(.squint), CrabSprite.eye(.closed)]
        for claw in CrabSprite.Claw.allCases {
            grids += [CrabSprite.claw(claw, right: false), CrabSprite.claw(claw, right: true)]
        }
        for col in 0...1 { for row in 0...1 { grids.append(CrabSprite.eye(.open(pupil: Cell(col: col, row: row)))) } }
        return grids
    }

    func count(_ key: Character, in grid: CrabSprite.Grid) -> Int {
        grid.reduce(0) { $0 + $1.filter { $0 == key }.count }
    }

    func top(_ grid: CrabSprite.Grid, _ key: Character) -> Int? {
        grid.firstIndex { $0.contains(key) }
    }

    func bottom(_ grid: CrabSprite.Grid, _ key: Character) -> Int? {
        grid.lastIndex { $0.contains(key) }
    }

    @Test func parsesIndentedGridsIntoRows() {
        let grid = CrabSprite.parse("""

            .B.
            BWB

            """)
        #expect(grid == [[".", "B", "."], ["B", "W", "B"]])
    }

    @Test func baseSpriteIs28By13() {
        #expect(CrabSprite.base.count == 13)
        #expect(CrabSprite.base.allSatisfy { $0.count == 28 })
        #expect(CrabSprite.columns == 28 && CrabSprite.rows == 13)
        #expect(CrabSprite.pixel == 3)
        #expect(CGFloat(CrabSprite.columns) * CrabSprite.pixel == 84)
        #expect(CGFloat(CrabSprite.rows) * CrabSprite.pixel == 39)
    }

    @Test func paletteMatchesTheSpec() {
        let expected: [Character: UInt32] = [
            "B": 0x00D4AA, "H": 0x7FF0D6, "D": 0x00A383, "C": 0x00D4AA, "A": 0x00A383,
            "S": 0x00A383, "W": 0xFFFFFF, "P": 0x0A1B20, "M": 0x0A1B20, "L": 0x20343A,
        ]
        #expect(CrabSprite.palette == expected)
        #expect(CrabSprite.palette["B"] == DronePaint.turquoise)
        #expect(CrabSprite.palette["L"] == DronePaint.frame)
    }

    @Test func everyGridIsRectangularAndUsesOnlyPaletteKeys() {
        for grid in allGrids {
            #expect(!grid.isEmpty)
            #expect(Set(grid.map(\.count)).count == 1)
            for row in grid { for key in row { #expect(key == "." || CrabSprite.palette[key] != nil) } }
        }
    }

    @Test func restingPartsRebuildTheBaseSprite() {
        let parts: [(CrabSprite.Grid, Cell)] = [
            (CrabSprite.legs(0), CrabSprite.legsOrigin),
            (CrabSprite.shell(happy: false), CrabSprite.shellOrigin),
            (CrabSprite.claw(.rest, right: false), CrabSprite.clawOrigin(right: false)),
            (CrabSprite.claw(.rest, right: true), CrabSprite.clawOrigin(right: true)),
            (CrabSprite.eye(.open(pupil: CrabSprite.pupil(looking: .zero, leftEye: true))), CrabSprite.eyeOrigins[0]),
            (CrabSprite.eye(.open(pupil: CrabSprite.pupil(looking: .zero, leftEye: false))), CrabSprite.eyeOrigins[1]),
        ]
        #expect(CrabSprite.compose(parts, columns: 28, rows: 13) == CrabSprite.base)
    }

    @Test func composeClipsOutsideTheCanvas() {
        let grid = CrabSprite.compose([([["B", "B"], ["B", "W"]], Cell(col: -1, row: -1))], columns: 2, rows: 2)
        #expect(grid == [["W", "."], [".", "."]])
    }

    @Test func spriteIsMirrorSymmetricApartFromThePupils() {
        let strip: (CrabSprite.Grid) -> CrabSprite.Grid = { $0.map { $0.map { $0 == "P" ? "W" : $0 } } }
        #expect(strip(CrabSprite.mirrored(CrabSprite.base)) == strip(CrabSprite.base))
    }

    @Test func rightClawMirrorsTheLeftInEveryFrame() {
        for claw in CrabSprite.Claw.allCases {
            #expect(CrabSprite.claw(claw, right: true) == CrabSprite.mirrored(CrabSprite.claw(claw, right: false)))
            #expect(CrabSprite.claw(claw, right: false).count == 11)
            #expect(CrabSprite.claw(claw, right: false).allSatisfy { $0.count == 6 })
        }
        #expect(CrabSprite.clawOrigin(right: false) == Cell(col: 1, row: -3))
        #expect(CrabSprite.clawOrigin(right: true) == Cell(col: 21, row: -3))
    }

    @Test func openPincerHasAGapOnePixelWider() {
        func gap(_ claw: CrabSprite.Claw) -> Int {
            let row = CrabSprite.claw(claw, right: false)[top(CrabSprite.claw(claw, right: false), "C")!]
            let first = row.firstIndex(of: "C")!, last = row.lastIndex(of: "C")!
            return row[first...last].filter { $0 == "." }.count
        }
        #expect(gap(.open) == gap(.rest) + 1)
        #expect(gap(.raisedOpen) == gap(.raised) + 1)
        #expect(gap(.closed) == 0)
    }

    @Test func raisedClawSitsThreePixelsHigherOnALongerArm() {
        let rest = CrabSprite.claw(.rest, right: false)
        let raised = CrabSprite.claw(.raised, right: false)
        #expect(top(raised, "C")! == top(rest, "C")! - 3)
        #expect(Array(raised[0..<5]) == Array(rest[3..<8]))
        #expect(bottom(raised, "A") == bottom(rest, "A"))
        #expect(count("A", in: raised) > count("A", in: rest))
    }

    @Test func foldedClawIsClosedLoweredAndArmless() {
        let rest = CrabSprite.claw(.rest, right: false)
        let folded = CrabSprite.claw(.folded, right: false)
        #expect(count("A", in: folded) == 0)
        #expect(top(folded, "C")! > top(rest, "C")!)
        let closed = CrabSprite.claw(.closed, right: false).filter { $0.contains("C") }
        #expect(folded.filter { $0.contains("C") } == closed)
    }

    @Test func eyeFrames() {
        for col in 0...1 {
            for row in 0...1 {
                let eye = CrabSprite.eye(.open(pupil: Cell(col: col, row: row)))
                #expect(eye.count == 4 && eye.allSatisfy { $0.count == 2 })
                #expect(count("P", in: eye) == 1)
                #expect(count("W", in: eye) == 3)
                #expect(eye[row][col] == "P")
            }
        }
        #expect(CrabSprite.eye(.squint)[0] == ["P", "P"])
        #expect(CrabSprite.eye(.squint)[1] == [".", "."])
        #expect(CrabSprite.eye(.closed)[0] == [".", "."])
        #expect(CrabSprite.eye(.closed)[1] == ["P", "P"])
        for eye in [CrabSprite.Eye.squint, .closed, .open(pupil: Cell(col: 0, row: 0))] {
            #expect(Array(CrabSprite.eye(eye)[2...]) == [["S", "S"], ["S", "S"]])
        }
        #expect(CrabSprite.eyeOrigins == [Cell(col: 9, row: 1), Cell(col: 17, row: 1)])
    }

    @Test func pupilsLookInwardAtRestAndFollowTheTarget() {
        #expect(CrabSprite.pupil(looking: .zero, leftEye: true) == Cell(col: 1, row: 1))
        #expect(CrabSprite.pupil(looking: .zero, leftEye: false) == Cell(col: 0, row: 1))
        for left in [true, false] {
            #expect(CrabSprite.pupil(looking: CGVector(dx: 3, dy: 2), leftEye: left) == Cell(col: 1, row: 0))
            #expect(CrabSprite.pupil(looking: CGVector(dx: -3, dy: 2), leftEye: left) == Cell(col: 0, row: 0))
            #expect(CrabSprite.pupil(looking: CGVector(dx: -1, dy: -2), leftEye: left) == Cell(col: 0, row: 1))
        }
        #expect(CrabSprite.pupil(looking: CGVector(dx: 0.5, dy: 1), leftEye: false) == Cell(col: 0, row: 0))
    }

    @Test func happyMouthLiftsBothEnds() {
        let flat = CrabSprite.shell(happy: false)
        let happy = CrabSprite.shell(happy: true)
        #expect(count("M", in: flat) == 4 && count("M", in: happy) == 4)
        #expect(flat[4] == Array("BBBBBBMMMMBBBBBB"))
        #expect(happy[3] == Array("BBBBBBMBBMBBBBBB"))
        #expect(happy[4] == Array("BBBBBBBMMBBBBBBB"))
        #expect(CrabSprite.shellOrigin == Cell(col: 6, row: 5))
    }

    @Test func walkFramesSwapTheBentLegs() {
        let a = CrabSprite.legs(0), b = CrabSprite.legs(1)
        #expect(a != b)
        #expect(a[0] == b[0])
        #expect(a.count == 3 && b.count == 3)
        for frame in [a, b] {
            #expect(frame.allSatisfy { $0.count == 28 })
            #expect(Set(frame.joined()).isSubset(of: [".", "L"]))
            #expect(CrabSprite.mirrored(frame) == frame)
        }
        #expect(CrabSprite.legs(2) == a)
        #expect(CrabSprite.legsOrigin == Cell(col: 0, row: 10))
    }

    @Test func rgbaFillsOpaquePaletteColoursAndClearDots() {
        let bytes = CrabSprite.rgba([["B", "."], ["P", "W"]])
        #expect(bytes == [0x00, 0xD4, 0xAA, 0xFF, 0, 0, 0, 0, 0x0A, 0x1B, 0x20, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])
        #expect(CrabSprite.rgba(CrabSprite.base).count == 28 * 13 * 4)
    }
}
