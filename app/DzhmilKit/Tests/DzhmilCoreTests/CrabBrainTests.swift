import CoreGraphics
import Foundation
import Testing
@testable import DzhmilCore

private let ground = CrabGround.Line(y: 80, minX: 42, maxX: 1398, onDock: false)

private func crab(x: CGFloat = 700, line: CrabGround.Line = ground, seed: UInt64 = 1) -> CrabBrain {
    var b = CrabBrain(line: line, x: x, seed: seed, now: 0)
    _ = b.handle(.tick, now: 0)
    return b
}

private func ticks(_ b: inout CrabBrain, from: TimeInterval, to: TimeInterval, step: TimeInterval = 0.05,
                   each: ((TimeInterval, [CrabEffect], CrabBrain) -> Void)? = nil) -> [CrabEffect] {
    var all: [CrabEffect] = []
    var t = from
    while t <= to + 1e-9 {
        let effects = b.handle(.tick, now: t)
        all += effects
        each?(t, effects, b)
        t += step
    }
    return all
}

private func walkingTarget(_ state: CrabState) -> CGFloat? {
    if case .walking(let x) = state { return x }
    return nil
}

@Suite struct CrabBrainTests {
    @Test func startsIdleOnTheGround() {
        let b = crab()
        #expect(b.state == .idle)
        #expect(b.position == CGPoint(x: 700, y: 80))
        #expect(b.isVisible && !b.isMoving)
    }

    @Test func walksAfterThePauseAtSeventyPointsPerSecond() throws {
        var b = crab()
        _ = ticks(&b, from: 0.05, to: 5.95)
        #expect(b.state == .idle)
        var started: TimeInterval?
        var arrived: TimeInterval?
        var target: CGFloat?
        _ = ticks(&b, from: 6, to: 30) { t, effects, brain in
            if started == nil, let x = walkingTarget(brain.state) {
                started = t
                target = x
            }
            if started != nil, arrived == nil, effects.contains(.lookAround) { arrived = t }
        }
        let start = try #require(started)
        let end = try #require(arrived)
        let goal = try #require(target)
        #expect(start <= 20.05)
        #expect(CrabWalkPlanner.distanceRange.contains(abs(goal - 700)))
        #expect(abs((end - start) - Double(abs(goal - 700)) / 70) < 0.15)
    }

    @Test func wavesWhenTheDroneIsCloseAndLow() {
        var near = crab()
        _ = near.handle(.droneMoved(CGPoint(x: 919, y: 80 + 259)), now: 1)
        #expect(near.state == .waving)

        var wide = crab()
        _ = wide.handle(.droneMoved(CGPoint(x: 921, y: 120)), now: 1)
        #expect(wide.state == .idle)

        var high = crab()
        _ = high.handle(.droneMoved(CGPoint(x: 700, y: 80 + 261)), now: 1)
        #expect(high.state == .idle)
    }

    @Test func waveLastsAMomentAndHasACooldown() {
        var b = crab()
        _ = b.handle(.droneMoved(CGPoint(x: 650, y: 200)), now: 1)
        #expect(b.state == .waving)
        _ = b.handle(.tick, now: 2.1)
        #expect(b.state == .waving)
        _ = b.handle(.tick, now: 2.25)
        #expect(b.state != .waving)
        _ = b.handle(.droneMoved(CGPoint(x: b.position.x + 10, y: 200)), now: 20)
        #expect(b.state != .waving)
        _ = b.handle(.droneMoved(CGPoint(x: b.position.x - 10, y: 200)), now: 21.5)
        #expect(b.state == .waving)
    }

    @Test func noWaveWhileTheDroneSleeps() {
        var b = crab()
        _ = b.handle(.droneState(.sleeping), now: 1)
        _ = b.handle(.droneMoved(CGPoint(x: 700, y: 120)), now: 1)
        #expect(b.state != .waving)
    }

    @Test func clapsOnCelebrateTransitionOnly() {
        var b = crab()
        _ = b.handle(.droneState(.celebrating), now: 1)
        #expect(b.state == .clapping)
        _ = b.handle(.tick, now: 2.3)
        #expect(b.state == .idle)
        _ = b.handle(.droneState(.celebrating), now: 3)
        #expect(b.state == .idle)
        _ = b.handle(.droneState(.hover), now: 4)
        _ = b.handle(.droneState(.celebrating), now: 5)
        #expect(b.state == .clapping)
    }

    @Test func sleepsBesideTheDroneAndWakesAfterIt() {
        var b = crab()
        _ = b.handle(.droneMoved(CGPoint(x: 400, y: 120)), now: 1)
        _ = b.handle(.droneState(.sleeping), now: 1)
        _ = b.handle(.idle, now: 1)
        #expect(b.state == .walking(to: 470))
        _ = ticks(&b, from: 1.05, to: 7)
        #expect(b.state == .sleeping)
        #expect(b.position.x == 470)
        _ = ticks(&b, from: 7.05, to: 60)
        #expect(b.state == .sleeping)

        _ = b.handle(.droneState(.hover), now: 61)
        _ = b.handle(.active, now: 61)
        #expect(b.state == .sleeping)
        #expect(b.handle(.tick, now: 61.5).isEmpty)
        #expect(b.state == .sleeping)
        #expect(b.handle(.tick, now: 61.85) == [.stretch])
        #expect(b.state == .idle)
    }

    @Test func sleepsOnTheOtherSideWhenThereIsNoRoom() {
        var b = crab(x: 1398)
        _ = b.handle(.droneState(.sleeping), now: 1)
        _ = b.handle(.droneMoved(CGPoint(x: 1380, y: 120)), now: 1)
        _ = b.handle(.idle, now: 1)
        #expect(b.state == .walking(to: 1310))
    }

    @Test func quietStopsWalking() {
        var b = crab()
        var t = 0.05
        while walkingTarget(b.state) == nil, t < 21 {
            _ = b.handle(.tick, now: t)
            t += 0.05
        }
        #expect(walkingTarget(b.state) != nil)
        _ = b.handle(.quiet(true), now: 20.1)
        #expect(b.state == .idle)
        let x = b.position.x
        _ = ticks(&b, from: 20.15, to: 80) { _, _, brain in
            #expect(walkingTarget(brain.state) == nil)
        }
        #expect(b.position.x == x)

        _ = b.handle(.quiet(false), now: 80)
        var walked = false
        _ = ticks(&b, from: 80.05, to: 101) { _, _, brain in
            if walkingTarget(brain.state) != nil { walked = true }
        }
        #expect(walked)
    }

    @Test func quietSleepsInPlace() {
        var b = crab()
        _ = b.handle(.quiet(true), now: 1)
        _ = b.handle(.droneMoved(CGPoint(x: 300, y: 120)), now: 1)
        _ = b.handle(.idle, now: 1)
        #expect(b.state == .sleeping)
        #expect(b.position.x == 700)
    }

    @Test func fullscreenHidesAndSilences() {
        var b = crab()
        #expect(b.handle(.fullscreen(true), now: 1) == [.show(false)])
        #expect(!b.isVisible)
        _ = b.handle(.droneMoved(CGPoint(x: 700, y: 150)), now: 2)
        #expect(b.state == .idle)
        #expect(b.handle(.emotion(.happy), now: 2).isEmpty)
        #expect(b.handle(.fullscreen(true), now: 3).isEmpty)
        #expect(b.handle(.fullscreen(false), now: 4) == [.show(true)])
        #expect(b.isVisible)
    }

    @Test func hidesWithTheDrone() {
        var b = crab()
        #expect(b.handle(.droneHidden(true), now: 1) == [.show(false)])
        #expect(b.handle(.fullscreen(true), now: 2).isEmpty)
        #expect(b.handle(.droneHidden(false), now: 3).isEmpty)
        #expect(b.handle(.fullscreen(false), now: 4) == [.show(true)])
    }

    @Test func hiddenWhileCarriedDropsBackToTheGround() {
        var b = crab()
        _ = b.handle(.dragStarted, now: 1)
        _ = b.handle(.dragged(to: CGPoint(x: 600, y: 400)), now: 1.1)
        _ = b.handle(.droneHidden(true), now: 1.2)
        #expect(b.state == .idle)
        #expect(b.position.y == 80)
    }

    @Test func watchesTheHornetAndHopsWhenItLands() {
        var b = crab()
        _ = ticks(&b, from: 0.05, to: 20.05)
        _ = b.handle(.hornet(true), now: 20.1)
        #expect(b.state == .watching)
        let x = b.position.x
        _ = ticks(&b, from: 20.15, to: 50)
        #expect(b.state == .watching)
        #expect(b.position.x == x)
        #expect(b.handle(.hornet(false), now: 50.1) == [.hop])
        #expect(b.state == .idle)
    }

    @Test func clapReturnsToWatchingDuringTheHornet() {
        var b = crab()
        _ = b.handle(.hornet(true), now: 1)
        _ = b.handle(.droneState(.celebrating), now: 2)
        #expect(b.state == .clapping)
        _ = b.handle(.tick, now: 3.3)
        #expect(b.state == .watching)
    }

    @Test func echoesTheDronesEmotions() {
        var b = crab()
        #expect(b.handle(.emotion(.happy), now: 1) == [.hop])
        #expect(b.handle(.emotion(.laugh), now: 2) == [.hop])
        #expect(b.handle(.emotion(.sad), now: 3) == [.droop])
        #expect(b.handle(.emotion(.surprised), now: 4).isEmpty)
    }

    @Test func pettingSquintsAndBlowsBubbles() {
        var b = crab()
        #expect(b.handle(.pet(.started), now: 1) == [.bubbles(3)])
        #expect(b.state == .petted)
        _ = ticks(&b, from: 1.05, to: 40)
        #expect(b.state == .petted)
        #expect(b.handle(.pet(.heart), now: 40) == [.bubbles(2)])
        _ = b.handle(.pet(.ended), now: 41)
        #expect(b.state == .idle)
    }

    @Test func carryAndDrop() {
        var b = crab()
        _ = b.handle(.dragStarted, now: 1)
        #expect(b.state == .carried)
        _ = b.handle(.dragged(to: CGPoint(x: 900, y: 400)), now: 1.1)
        #expect(b.position == CGPoint(x: 900, y: 400))
        _ = b.handle(.dragEnded, now: 1.2)
        #expect(b.state == .falling)
        #expect(b.isMoving)
        var landed = false
        _ = ticks(&b, from: 1.25, to: 3) { _, effects, _ in
            if effects.contains(.land) { landed = true }
        }
        #expect(landed)
        #expect(b.state == .idle)
        #expect(b.position == CGPoint(x: 900, y: 80))
    }

    @Test func dropOutsideTheGroundClampsBack() {
        var b = crab()
        _ = b.handle(.dragStarted, now: 1)
        _ = b.handle(.dragged(to: CGPoint(x: 2000, y: 50)), now: 1.1)
        #expect(b.handle(.dragEnded, now: 1.2) == [.land])
        #expect(b.position == CGPoint(x: 1398, y: 80))
        #expect(b.state == .idle)
    }

    @Test func neverDwellsOverOneDockIconForLong() {
        var b = crab(line: CrabGround.Line(y: 80, minX: 42, maxX: 1398, onDock: true))
        var lastX = b.position.x
        var since: TimeInterval = 0
        var longest: TimeInterval = 0
        _ = ticks(&b, from: 0.05, to: 120) { t, _, brain in
            if brain.position.x != lastX {
                lastX = brain.position.x
                since = t
            }
            longest = max(longest, t - since)
        }
        #expect(longest <= CrabWalkPlanner.maxDwellOnDock + 0.11)
    }

    @Test func groundChangeClampsPosition() {
        var b = crab()
        _ = b.handle(.ground(CrabGround.Line(y: 2, minX: 42, maxX: 500, onDock: false)), now: 1)
        #expect(b.position == CGPoint(x: 500, y: 2))
    }

    @Test func sameSeedSameLife() {
        func life(_ seed: UInt64) -> [String] {
            var b = crab(seed: seed)
            var log: [String] = []
            _ = ticks(&b, from: 0.05, to: 90) { _, effects, brain in
                log.append("\(brain.state) \(brain.position.x) \(effects)")
            }
            return log
        }
        #expect(life(7) == life(7))
        #expect(life(7) != life(8))
    }
}

@Suite struct CrabPoseTests {
    @Test func idleIsCalm() {
        #expect(CrabPose.pose(for: .idle) == CrabPose(eyes: .open, claws: .rest, legs: .still, happyMouth: false, zzz: false, sway: false))
    }

    @Test func walkingMovesLegs() {
        #expect(CrabPose.pose(for: .walking(to: 10)).legs == .walk)
    }

    @Test func waveAndClapAreHappy() {
        #expect(CrabPose.pose(for: .waving).claws == .wave)
        #expect(CrabPose.pose(for: .clapping).claws == .clap)
        #expect(CrabPose.pose(for: .waving).happyMouth && CrabPose.pose(for: .clapping).happyMouth)
    }

    @Test func sleepingFoldsAndSnores() {
        let p = CrabPose.pose(for: .sleeping)
        #expect(p.eyes == .closed && p.claws == .folded && p.zzz)
    }

    @Test func pettedSquintsAndSways() {
        let p = CrabPose.pose(for: .petted)
        #expect(p.eyes == .squint && p.sway && p.happyMouth)
    }

    @Test func carriedWigglesWithOpenClaws() {
        let p = CrabPose.pose(for: .carried)
        #expect(p.legs == .wiggle && p.claws == .open)
        #expect(CrabPose.pose(for: .falling).claws == .open)
    }
}

@Suite struct CrabEyesTests {
    @Test func looksTowardTheTarget() {
        #expect(CrabEyes.offset(eyes: .zero, target: CGPoint(x: 1000, y: 1000)) == CGVector(dx: 3, dy: 2))
        #expect(CrabEyes.offset(eyes: .zero, target: CGPoint(x: -1000, y: -1000)) == CGVector(dx: -3, dy: -2))
        #expect(CrabEyes.offset(eyes: CGPoint(x: 5, y: 5), target: CGPoint(x: 5, y: 5)) == .zero)
    }

    @Test func nearTargetsMoveThePupilsLess() {
        let o = CrabEyes.offset(eyes: .zero, target: CGPoint(x: 60, y: 0))
        #expect(o.dx > 0 && o.dx < 3 && o.dy == 0)
    }
}

@Suite struct CrabSettingsTests {
    @Test func crabIsShownByDefaultAndCanBeTurnedOff() throws {
        var s = AppSettings()
        #expect(s.showCrab)
        s.showCrab = false
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s)).showCrab == false)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).showCrab)
    }
}
