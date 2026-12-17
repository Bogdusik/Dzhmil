import CoreGraphics
import Foundation
import Testing
@testable import DzhmilCore

@Suite struct KrabikAssistantPoseTests {
    @Test(arguments: DroneState.allCases)
    func everyDroneStateHasAPose(_ state: DroneState) {
        let pose = CrabPose.pose(for: state)
        switch state {
        case .hover:
            #expect(pose == CrabPose.pose(for: CrabState.idle))
        case .flying:
            #expect(pose.legs == .walk)
        case .listening:
            #expect(pose.stalksUp && pose.claws == .half && pose.legs == .still)
        case .thinking:
            #expect(pose.pupilsUp && pose.claws == .tap)
        case .speaking:
            #expect(pose.talking && pose.claws == .hold)
        case .confirming:
            #expect(pose.claws == .hold && pose.pupilsUp)
        case .celebrating:
            #expect(pose.claws == .clap && pose.happyMouth)
        case .error:
            #expect(pose.droopy && pose.claws == .folded)
        case .sleeping:
            #expect(pose == CrabPose.pose(for: CrabState.sleeping))
        }
    }

    @Test func aShownBubbleIsHeldLikeASign() {
        #expect(CrabPose.pose(for: .hover, holdingBubble: true).claws == .hold)
        #expect(CrabPose.pose(for: .hover, holdingBubble: false).claws == .rest)
        #expect(CrabPose.pose(for: .sleeping, holdingBubble: true).claws == .folded)
        #expect(CrabPose.pose(for: .error, holdingBubble: true).claws == .folded)
    }

    @Test func oldPosesKeepTheirShape() {
        #expect(CrabPose(eyes: .open, claws: .rest, legs: .still, happyMouth: false, zzz: false, sway: false).orientation == .ground)
        #expect(CrabPose.pose(for: CrabState.jumping).claws == .open)
        #expect(CrabPose.pose(for: CrabState.clinging).legs == .spread)
        #expect(CrabPose.pose(for: CrabState.clinging).orientation == .glass)
    }

    @Test(arguments: Emotion.allCases)
    func everyEmotionHasAReaction(_ emotion: Emotion) {
        let effects = CrabReaction.effects(for: emotion)
        #expect(!effects.isEmpty)
        switch emotion {
        case .happy: #expect(effects == [.hop, .smile])
        case .laugh: #expect(effects == [.fastSway, .smile])
        case .surprised: #expect(effects == [.wideEyes, .jumpBack])
        case .thinking: #expect(effects == [.tapClaw])
        case .sad: #expect(effects == [.droop])
        }
    }

    @Test(arguments: IdleGesture.allCases)
    func everyIdleGestureHasAReaction(_ gesture: IdleGesture) {
        let effects = CrabReaction.effects(for: gesture)
        switch gesture {
        case .lookAround: #expect(effects == [.lookAround])
        case .tilt: #expect(effects == [.sway])
        case .hop: #expect(effects == [.hop])
        case .yawn: #expect(effects == [.yawn])
        case .barrelRoll: #expect(effects == [.doubleSnip])
        }
    }

    @Test func startleIsWideEyesAndAHop() {
        #expect(CrabReaction.startle == [.wideEyes, .hop])
        #expect(CrabReaction.screenshot == [.doubleSnip])
    }
}

@Suite struct KrabikSpriteFrameTests {
    func count(_ key: Character, _ grid: CrabSprite.Grid) -> Int { grid.joined().filter { $0 == key }.count }

    @Test func halfRaisedClawSitsBetweenRestAndRaised() {
        func top(_ c: CrabSprite.Claw) -> Int { CrabSprite.claw(c, right: false).firstIndex { $0.contains("C") }! }
        #expect(top(.half) < top(.rest) && top(.half) > top(.raised))
        let half = CrabSprite.claw(.half, right: false)
        #expect(half.count == 11 && half.allSatisfy { $0.count == 6 })
        #expect(half.lastIndex { $0.contains("A") } == 10)
        #expect(CrabSprite.claw(.half, right: true) == CrabSprite.mirrored(half))
    }

    @Test func stretchedStalksAreOnePixelLonger() {
        let eye = CrabSprite.eye(.open(pupil: CrabSprite.Cell(col: 0, row: 1)))
        let tall = CrabSprite.eye(.open(pupil: CrabSprite.Cell(col: 0, row: 1)), stretch: 1)
        #expect(tall.count == eye.count + 1)
        #expect(count("S", tall) == count("S", eye) + 2)
        #expect(Array(tall[0..<2]) == Array(eye[0..<2]))
    }

    @Test func wideEyesAreTallerWithOnePupil() {
        let wide = CrabSprite.eye(.wide(pupil: CrabSprite.Cell(col: 1, row: 1)))
        #expect(wide.count == 5 && wide.allSatisfy { $0.count == 2 })
        #expect(count("P", wide) == 1 && count("W", wide) == 5)
        #expect(wide[1][1] == "P")
        #expect(Array(wide[3...]) == [["S", "S"], ["S", "S"]])
    }

    @Test func openMouthAndSpreadLegs() {
        let open = CrabSprite.shell(happy: false, open: true)
        #expect(count("M", open) > count("M", CrabSprite.shell(happy: false)))
        #expect(open.count == 6 && open.allSatisfy { $0.count == 16 })
        let spread = CrabSprite.legs(0, spread: true)
        #expect(spread != CrabSprite.legs(0))
        #expect(spread.count == 3 && spread.allSatisfy { $0.count == 28 })
        #expect(CrabSprite.mirrored(spread) == spread)
    }

    @Test func paperIsASmallSheet() {
        let paper = CrabSprite.paper
        #expect(paper.count >= 4 && paper.count <= 6)
        #expect(Set(paper.joined()).isSubset(of: ["W", "L", "."]))
    }

    @Test func ceilingFlipTurnsTheSpriteUpsideDown() {
        let flipped = CrabSprite.flippedVertically(CrabSprite.base)
        #expect(flipped.first == CrabSprite.base.last)
        #expect(CrabSprite.flippedVertically(flipped) == CrabSprite.base)
    }

    @Test func shellFrames() {
        for i in 0..<3 {
            let frame = CrabSprite.shellTuck(i)
            #expect(frame.count == CrabSprite.rows && frame.allSatisfy { $0.count == CrabSprite.columns })
        }
        #expect(count("L", CrabSprite.shellTuck(0)) > 0)
        #expect(count("L", CrabSprite.shellTuck(2)) == 0)
        #expect(count("W", CrabSprite.shellTuck(1)) == 0)
        let spins = (0..<4).map { CrabSprite.shellSpin($0) }
        #expect(Set(spins.map { $0 }).count == 4)
        for spin in spins { #expect(spin.count == spin[0].count) }
        #expect(CrabSprite.rotated(spins[0]) == spins[1])
        #expect(CrabSprite.shellSpin(4) == spins[0])
    }
}

@Suite struct CrabPerchTests {
    let screen = ScreenGeometry(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 80, width: 1440, height: 795))

    @Test func groundUsesTheGroundLine() {
        let perch = CrabPerch.ground(screen: screen, crabWidth: 84)
        #expect(perch.line == CrabGround.line(screen: screen, crabWidth: 84))
        #expect(perch.orientation == .ground)
    }

    @Test func windowTopWalksOnTheTopEdgeInsideTheScreen() throws {
        let perch = try #require(CrabPerch.windowTop(CGRect(x: -100, y: 200, width: 600, height: 400), screen: screen, crabWidth: 84))
        #expect(perch.line.y == 600)
        #expect(perch.line.minX == 42)
        #expect(perch.line.maxX == 458)
        #expect(perch.orientation == .ground)
        #expect(CrabPerch.windowTop(CGRect(x: 2000, y: 200, width: 600, height: 400), screen: screen, crabWidth: 84) == nil)
        #expect(CrabPerch.windowTop(CGRect(x: 100, y: 200, width: 50, height: 400), screen: screen, crabWidth: 84) == nil)
    }

    @Test func ceilingHangsUnderTheMenuBarUpsideDown() {
        let perch = CrabPerch.ceiling(screen: screen, crabWidth: 84)
        #expect(perch.line.y == 875)
        #expect(perch.orientation == .ceiling)
        #expect(perch.line.minX == 42 && perch.line.maxX == 1398)
    }

    @Test func glassIsASinglePoint() {
        let perch = CrabPerch.glass(at: CGPoint(x: 300, y: 400))
        #expect(perch.orientation == .glass)
        #expect(perch.line.minX == 300 && perch.line.maxX == 300 && perch.line.y == 400)
    }

    @Test func windowTopIsLostWhenTheWindowMovesOrCloses() throws {
        let rect = CGRect(x: 100, y: 200, width: 600, height: 400)
        let perch = try #require(CrabPerch.windowTop(rect, screen: screen, crabWidth: 84))
        #expect(perch.stillThere(windowTops: [rect]))
        #expect(!perch.stillThere(windowTops: [rect.offsetBy(dx: 0, dy: 40)]))
        #expect(!perch.stillThere(windowTops: []))
        #expect(CrabPerch.ground(screen: screen, crabWidth: 84).stillThere(windowTops: []))
        #expect(CrabPerch.ceiling(screen: screen, crabWidth: 84).stillThere(windowTops: []))
    }

    @Test func candidatesIncludeEveryReachableSurface() {
        let tops = [CGRect(x: 100, y: 200, width: 600, height: 400), CGRect(x: 3000, y: 200, width: 600, height: 400)]
        let all = CrabPerch.candidates(screen: screen, windowTops: tops, crabWidth: 84)
        #expect(all.count == 3)
        #expect(all.contains(CrabPerch.ground(screen: screen, crabWidth: 84)))
        #expect(all.contains(CrabPerch.ceiling(screen: screen, crabWidth: 84)))
    }
}

@Suite struct CrabJumpTests {
    @Test func arcStartsAndEndsOnThePerches() {
        let jump = CrabJump(from: CGPoint(x: 100.5, y: 80), to: CGPoint(x: 700.25, y: 600))
        #expect(jump.position(at: 0) == CGPoint(x: 100.5, y: 80))
        #expect(jump.position(at: jump.duration) == CGPoint(x: 700.25, y: 600))
        #expect(jump.position(at: jump.duration + 1) == CGPoint(x: 700.25, y: 600))
    }

    @Test func durationGrowsWithDistanceInsideTheRange() {
        let short = CrabJump(from: .zero, to: CGPoint(x: 10, y: 0))
        let mid = CrabJump(from: .zero, to: CGPoint(x: 500, y: 0))
        let long = CrabJump(from: .zero, to: CGPoint(x: 5000, y: 0))
        #expect(short.duration == 0.35)
        #expect(mid.duration > short.duration && mid.duration < long.duration)
        #expect(long.duration == 0.9)
    }

    @Test func positionsSnapToWholeSpritePixels() {
        let from = CGPoint(x: 100.5, y: 80)
        let jump = CrabJump(from: from, to: CGPoint(x: 700.25, y: 600))
        var t = 0.01
        while t < jump.duration {
            let p = jump.position(at: t)
            let dx = (p.x - from.x) / CrabSprite.pixel, dy = (p.y - from.y) / CrabSprite.pixel
            #expect(dx == dx.rounded() && dy == dy.rounded())
            t += 0.01
        }
    }

    @Test func arcRisesAboveBothEnds() {
        let jump = CrabJump(from: CGPoint(x: 0, y: 100), to: CGPoint(x: 400, y: 100))
        #expect(jump.position(at: jump.duration / 2).y > 130)
    }

    @Test func jumpsComeEvery30To90Seconds() {
        var rng = SeededRNG(state: 3)
        for _ in 0..<200 { #expect((30...90).contains(CrabJump.nextDelay(using: &rng))) }
    }
}

@Suite struct CrabBrainPerchTests {
    let ground = CrabGround.Line(y: 80, minX: 42, maxX: 1398, onDock: false)
    let screen = ScreenGeometry(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 80, width: 1440, height: 795))
    let window = CGRect(x: 100, y: 200, width: 600, height: 400)

    func run(_ b: inout CrabBrain, from: TimeInterval, to: TimeInterval, step: TimeInterval = 0.02) -> [CrabEffect] {
        var all: [CrabEffect] = []
        var t = from
        while t <= to + 1e-9 {
            all += b.handle(.tick, now: t)
            t += step
        }
        return all
    }

    func brain() -> CrabBrain {
        var b = CrabBrain(line: ground, x: 700, seed: 1, now: 0)
        _ = b.handle(.tick, now: 0)
        return b
    }

    @Test func jumpsOntoAWindowAndLands() throws {
        var b = brain()
        let top = try #require(CrabPerch.windowTop(window, screen: screen, crabWidth: 84))
        _ = b.handle(.jump(to: top, x: 400), now: 1)
        #expect(b.state == .jumping)
        #expect(b.isMoving)
        let effects = run(&b, from: 1, to: 2.2)
        #expect(effects.contains(.land))
        #expect(b.position == CGPoint(x: 400, y: 600))
        #expect(b.perch == top)
        #expect(b.line == top.line)
        #expect(b.state == .idle)
    }

    @Test func losingTheWindowMakesItFallToTheGround() throws {
        var b = brain()
        let top = try #require(CrabPerch.windowTop(window, screen: screen, crabWidth: 84))
        _ = b.handle(.jump(to: top, x: 400), now: 1)
        _ = run(&b, from: 1, to: 2.2)
        _ = b.handle(.perches([CrabPerch.ground(screen: screen, crabWidth: 84)]), now: 3)
        #expect(b.state == .falling)
        let effects = run(&b, from: 3, to: 5)
        #expect(effects.contains(.land))
        #expect(b.position.y == ground.y)
        #expect(b.perch.kind == .ground)
    }

    @Test func clingsToGlassAndReturnsToTheOldPerch() {
        var b = brain()
        _ = b.handle(.cling(at: CGPoint(x: 900, y: 500)), now: 1)
        _ = run(&b, from: 1, to: 2.2)
        #expect(b.state == .clinging)
        #expect(b.position == CGPoint(x: 900, y: 500))
        #expect(CrabPose.pose(for: b.state).orientation == .glass)
        _ = b.handle(.letGo, now: 3)
        _ = run(&b, from: 3, to: 4.2)
        #expect(b.position == CGPoint(x: 700, y: 80))
        #expect(b.perch.kind == .ground)
        #expect(b.state == .idle)
    }

    @Test func wanderJumpsOnlyWhenAllowedAndNeverInQuietMode() throws {
        let top = try #require(CrabPerch.windowTop(window, screen: screen, crabWidth: 84))
        var friend = brain()
        _ = friend.handle(.perches([top]), now: 0)
        var jumped = false
        var t = 0.0
        while t < 200 { _ = friend.handle(.tick, now: t); if friend.state == .jumping { jumped = true }; t += 0.1 }
        #expect(!jumped)

        var assistant = brain()
        assistant.jumps = true
        _ = assistant.handle(.perches([top]), now: 0)
        t = 0
        while t < 200 { _ = assistant.handle(.tick, now: t); if assistant.state == .jumping { jumped = true }; t += 0.1 }
        #expect(jumped)

        var quiet = brain()
        quiet.jumps = true
        _ = quiet.handle(.quiet(true), now: 0)
        _ = quiet.handle(.perches([top]), now: 0)
        jumped = false
        t = 0
        while t < 200 { _ = quiet.handle(.tick, now: t); if quiet.state == .jumping { jumped = true }; t += 0.1 }
        #expect(!jumped)
    }

    @Test func sleepsOnTheGroundAtTheDockSpot() throws {
        var b = brain()
        let top = try #require(CrabPerch.windowTop(window, screen: screen, crabWidth: 84))
        _ = b.handle(.jump(to: top, x: 400), now: 1)
        _ = run(&b, from: 1, to: 2.2)
        _ = b.handle(.sleepAt(1000), now: 3)
        _ = run(&b, from: 3, to: 12)
        #expect(b.state == .sleeping)
        #expect(b.position == CGPoint(x: 1000, y: 80))
        _ = b.handle(.active, now: 13)
        let effects = run(&b, from: 13, to: 14.5)
        #expect(effects.contains(.stretch))
        #expect(b.state == .idle)
    }

    @Test func throwKeepsHorizontalSpeedAndBouncesOnce() {
        var b = brain()
        _ = b.handle(.dragStarted, now: 1)
        _ = b.handle(.dragged(to: CGPoint(x: 700, y: 500)), now: 1)
        _ = b.handle(.thrown(CGVector(dx: 600, dy: 0)), now: 1)
        #expect(b.state == .falling)
        let effects = run(&b, from: 1, to: 4)
        #expect(effects.filter { $0 == .land }.count == 2)
        #expect(b.position.x > 900)
        #expect(b.position.y == ground.y)
        #expect(b.state == .idle)
    }

    @Test func sidestepWalksAwayFromTheCursor() {
        var b = brain()
        _ = b.handle(.sidestep(awayFrom: 750), now: 1)
        guard case .walking(let x) = b.state else {
            Issue.record("not walking")
            return
        }
        #expect(x < 700)
    }
}

@Suite struct CrabPointerTests {
    let visible = CGRect(x: 0, y: 80, width: 1440, height: 795)
    let size = CGSize(width: 84, height: 56)

    @Test func staysOnScreenAndOffTheTarget() {
        var rng = SeededRNG(state: 11)
        var targets = [CGPoint(x: 1, y: 81), CGPoint(x: 1439, y: 81), CGPoint(x: 1, y: 874), CGPoint(x: 1439, y: 874), CGPoint(x: 720, y: 480)]
        for _ in 0..<300 { targets.append(CGPoint(x: .random(in: 0...1440, using: &rng), y: .random(in: 80...875, using: &rng))) }
        for target in targets {
            let spot = PointerLayout.crabSpot(target: target, visibleFrame: visible, crabSize: size)
            let rect = CGRect(x: spot.x - size.width / 2, y: spot.y - size.height / 2, width: size.width, height: size.height)
            #expect(visible.contains(rect))
            #expect(!rect.insetBy(dx: -PointerLayout.crabClearance, dy: -PointerLayout.crabClearance).contains(target))
        }
    }

    @Test func usesTheDroneRuleWhenThereIsRoom() {
        let target = CGPoint(x: 700, y: 400)
        #expect(PointerLayout.crabSpot(target: target, visibleFrame: visible, crabSize: size)
                == PointerLayout.droneSpot(target: target, visibleFrame: visible, droneSize: size))
    }
}

@Suite struct ShellBounceTests {
    let bounds = CGRect(x: 0, y: 80, width: 1440, height: 795)

    @Test func staysInsideAndReflects() {
        var shell = ShellBounce(home: CGPoint(x: 700, y: 120), bounds: bounds, angle: 0.7)
        var flips = 0
        var last = shell.velocity
        for _ in 0..<3000 {
            shell.step(dt: 1.0 / 120)
            #expect(bounds.insetBy(dx: -0.001, dy: -0.001).contains(shell.position))
            if (shell.velocity.dx > 0) != (last.dx > 0) || (shell.velocity.dy > 0) != (last.dy > 0) { flips += 1 }
            last = shell.velocity
            if shell.phase != .bouncing { break }
        }
        #expect(flips > 4)
        #expect(abs(hypot(shell.velocity.dx, shell.velocity.dy) - ShellBounce.speed) < 1)
    }

    @Test func isDeterministicAndClampsDt() {
        var a = ShellBounce(home: CGPoint(x: 700, y: 120), bounds: bounds, angle: 2)
        var b = a
        for _ in 0..<500 { a.step(dt: 1.0 / 60); b.step(dt: 1.0 / 60) }
        #expect(a.position == b.position)
        var c = ShellBounce(home: CGPoint(x: 700, y: 120), bounds: bounds, angle: 2)
        let before = c.position
        c.step(dt: 10)
        #expect(hypot(c.position.x - before.x, c.position.y - before.y) <= ShellBounce.speed * ShellBounce.maxStep + 0.001)
    }

    @Test func rollsHomeAfterThirtySeconds() {
        var shell = ShellBounce(home: CGPoint(x: 700, y: 120), bounds: bounds, angle: 1.1)
        var t = 0.0
        while shell.phase != .home && t < 60 {
            shell.step(dt: 1.0 / 60)
            t += 1.0 / 60
        }
        #expect(t >= ShellBounce.duration)
        #expect(t < ShellBounce.duration + 5)
        #expect(shell.position == CGPoint(x: 700, y: 120))
    }

    @Test func comeHomeEndsEarly() {
        var shell = ShellBounce(home: CGPoint(x: 700, y: 120), bounds: bounds, angle: 1.1)
        for _ in 0..<60 { shell.step(dt: 1.0 / 60) }
        shell.comeHome()
        #expect(shell.phase == .returning)
        for _ in 0..<600 { shell.step(dt: 1.0 / 60) }
        #expect(shell.phase == .home)
    }

    @Test func spinFramesCycle() {
        var shell = ShellBounce(home: CGPoint(x: 700, y: 120), bounds: bounds, angle: 0.3)
        var frames = Set<Int>()
        for _ in 0..<120 { shell.step(dt: 1.0 / 60); frames.insert(shell.spinFrame) }
        #expect(frames == [0, 1, 2, 3])
    }
}

@Suite struct FriendPolicyTests {
    @Test func aDroneFriendNeverEntersConversationStates() {
        let events: [BehaviorEvent] = [.wanderStarted, .arrived, .pttDown, .pttUp, .transcriptReady, .transcriptEmpty, .textSubmitted,
                                       .replyStarted, .replyFinished(didAct: true), .confirmationRequested, .confirmationResolved,
                                       .failed, .animationDone, .userIdle, .userActive, .quietChanged(true), .quietChanged(false),
                                       .fullscreenChanged(true), .fullscreenChanged(false), .interrupted]
        var rng = SeededRNG(state: 5)
        var m = BehaviorMachine()
        let talking: Set<DroneState> = [.listening, .thinking, .speaking, .confirming, .celebrating, .error]
        for _ in 0..<5000 {
            let e = events.randomElement(using: &rng)!
            if FriendPolicy.allows(e) { _ = m.handle(e) }
            #expect(!talking.contains(m.state))
        }
    }

    @Test func blocksOnlyConversationEvents() {
        #expect(!FriendPolicy.allows(.pttDown))
        #expect(!FriendPolicy.allows(.textSubmitted))
        #expect(!FriendPolicy.allows(.confirmationRequested))
        #expect(FriendPolicy.allows(.userIdle))
        #expect(FriendPolicy.allows(.wanderStarted))
        #expect(FriendPolicy.allows(.quietChanged(true)))
    }

    @Test func reactsToTheAssistant() {
        #expect(FriendPolicy.reaction(from: .speaking, to: .celebrating) == .hop)
        #expect(FriendPolicy.reaction(from: .celebrating, to: .celebrating) == nil)
        #expect(FriendPolicy.reaction(from: .hover, to: .sleeping) == .sleep)
        #expect(FriendPolicy.reaction(from: .sleeping, to: .hover) == .wake)
        #expect(FriendPolicy.reaction(from: .hover, to: .thinking) == nil)
    }
}
