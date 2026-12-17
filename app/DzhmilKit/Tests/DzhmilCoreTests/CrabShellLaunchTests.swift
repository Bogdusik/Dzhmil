import CoreGraphics
import Foundation
import Testing
@testable import DzhmilCore

@Suite struct CrabShellLaunchTests {
    let ground = CrabGround.Line(y: 80, minX: 42, maxX: 1398, onDock: false)
    let screen = ScreenGeometry(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 80, width: 1440, height: 795))

    func run(_ b: inout CrabBrain, from: TimeInterval, to: TimeInterval, step: TimeInterval = 0.02) {
        var t = from
        while t <= to + 1e-9 {
            _ = b.handle(.tick, now: t)
            t += step
        }
    }

    func brain() -> CrabBrain {
        var b = CrabBrain(line: ground, x: 700, seed: 1, now: 0)
        _ = b.handle(.tick, now: 0)
        return b
    }

    func onCeiling() -> CrabBrain {
        var b = brain()
        _ = b.handle(.jump(to: .ceiling(screen: screen, crabWidth: 84), x: 500), now: 1)
        run(&b, from: 1, to: 2.2)
        return b
    }

    @Test func readyOnTheGround() {
        var b = brain()
        #expect(b.shellReadiness == .ready)
        let effects = b.handle(.toGround, now: 1)
        #expect(effects.isEmpty)
        #expect(b.state != .jumping)
    }

    @Test func readyOnAWindowTop() throws {
        var b = brain()
        let top = try #require(CrabPerch.windowTop(CGRect(x: 100, y: 200, width: 600, height: 400), screen: screen, crabWidth: 84))
        _ = b.handle(.jump(to: top, x: 400), now: 1)
        #expect(b.shellReadiness == .waiting)
        run(&b, from: 1, to: 2.2)
        #expect(b.shellReadiness == .ready)
    }

    @Test func ceilingNeedsTheGroundFirst() {
        var b = onCeiling()
        #expect(b.perch.kind == .ceiling)
        #expect(b.shellReadiness == .needsGround)
        _ = b.handle(.toGround, now: 3)
        #expect(b.state == .jumping)
        #expect(b.shellReadiness == .waiting)
        run(&b, from: 3, to: 4.2)
        #expect(b.perch.kind == .ground)
        #expect(b.position == CGPoint(x: 500, y: ground.y))
        #expect(b.shellReadiness == .ready)
    }

    @Test func toGroundWhileHeadingThereDoesNotRestartTheJump() {
        var b = onCeiling()
        _ = b.handle(.toGround, now: 3)
        run(&b, from: 3, to: 3.2)
        let midAir = b.position
        _ = b.handle(.toGround, now: 3.2)
        _ = b.handle(.tick, now: 3.2)
        #expect(b.position == midAir)
        run(&b, from: 3.2, to: 4.2)
        #expect(b.shellReadiness == .ready)
    }

    @Test func midJumpToTheCeilingTurnsBackToTheGround() {
        var b = brain()
        _ = b.handle(.jump(to: .ceiling(screen: screen, crabWidth: 84), x: 500), now: 1)
        run(&b, from: 1, to: 1.2)
        #expect(b.shellReadiness == .needsGround)
        _ = b.handle(.toGround, now: 1.2)
        run(&b, from: 1.2, to: 2.4)
        #expect(b.perch.kind == .ground)
        #expect(b.shellReadiness == .ready)
    }

    @Test func clingingFromTheCeilingDropsToTheGroundNotBackUp() {
        var b = onCeiling()
        _ = b.handle(.cling(at: CGPoint(x: 900, y: 500)), now: 3)
        run(&b, from: 3, to: 4.2)
        #expect(b.state == .clinging)
        #expect(b.shellReadiness == .needsGround)
        _ = b.handle(.toGround, now: 5)
        run(&b, from: 5, to: 6.2)
        #expect(b.perch.kind == .ground)
        #expect(b.position == CGPoint(x: 900, y: ground.y))
        _ = b.handle(.letGo, now: 7)
        #expect(b.state != .jumping)
        #expect(b.shellReadiness == .ready)
    }

    @Test func carriedOrFallingWaits() {
        var b = brain()
        _ = b.handle(.dragStarted, now: 1)
        #expect(b.shellReadiness == .waiting)
        _ = b.handle(.dragged(to: CGPoint(x: 700, y: 500)), now: 1)
        _ = b.handle(.dragEnded, now: 1)
        #expect(b.state == .falling)
        #expect(b.shellReadiness == .waiting)
        _ = b.handle(.toGround, now: 1)
        #expect(b.state == .falling)
        run(&b, from: 1, to: 3)
        #expect(b.shellReadiness == .ready)
    }
}
