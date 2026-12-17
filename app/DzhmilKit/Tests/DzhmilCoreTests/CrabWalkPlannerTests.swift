import CoreGraphics
import Foundation
import Testing
@testable import DzhmilCore

@Suite struct CrabWalkPlannerTests {
    let line = CrabGround.Line(y: 80, minX: 42, maxX: 1398, onDock: true)

    @Test func targetsStayInRangeAndAtWalkingDistance() {
        var rng = SeededRNG(state: 21)
        var x: CGFloat = 700
        for _ in 0..<500 {
            let next = CrabWalkPlanner.target(from: x, line: line, using: &rng)
            #expect(next >= line.minX && next <= line.maxX)
            #expect(CrabWalkPlanner.distanceRange.contains(abs(next - x)))
            x = next
        }
    }

    @Test func sameSeedSameWalk() {
        func walk(_ seed: UInt64) -> [CGFloat] {
            var rng = SeededRNG(state: seed)
            var x: CGFloat = 300
            return (0..<50).map { _ in
                x = CrabWalkPlanner.target(from: x, line: line, using: &rng)
                return x
            }
        }
        #expect(walk(5) == walk(5))
        #expect(walk(5) != walk(6))
    }

    @Test func pauseBetweenWalks() {
        var rng = SeededRNG(state: 22)
        for _ in 0..<200 {
            #expect((6...20).contains(CrabWalkPlanner.pause(using: &rng)))
        }
    }

    @Test func narrowGroundStillStaysInside() {
        let narrow = CrabGround.Line(y: 0, minX: 100, maxX: 160, onDock: false)
        var rng = SeededRNG(state: 23)
        var x: CGFloat = 130
        for _ in 0..<100 {
            x = CrabWalkPlanner.target(from: x, line: narrow, using: &rng)
            #expect(x >= 100 && x <= 160)
        }
    }

    @Test func shuffleIsAShortSidestepInRange() {
        var rng = SeededRNG(state: 24)
        for start: CGFloat in [42, 700, 1398] {
            for _ in 0..<100 {
                let x = CrabWalkPlanner.shuffle(from: start, line: line, using: &rng)
                #expect(x >= line.minX && x <= line.maxX)
                #expect(CrabWalkPlanner.shuffleRange.contains(abs(x - start)))
            }
        }
    }
}
