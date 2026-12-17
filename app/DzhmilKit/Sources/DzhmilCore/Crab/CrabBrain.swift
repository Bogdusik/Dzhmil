import CoreGraphics
import Foundation

public enum CrabState: Equatable, Sendable {
    case idle, walking(to: CGFloat), waving, clapping, watching, sleeping, petted, carried, falling
}

public enum CrabEvent: Equatable, Sendable {
    case droneMoved(CGPoint), droneState(DroneState), emotion(Emotion), hornet(Bool)
    case idle, active
    case pet(PetDetector.Event)
    case dragStarted, dragged(to: CGPoint), dragEnded
    case ground(CrabGround.Line), quiet(Bool), fullscreen(Bool), droneHidden(Bool)
    case tick
}

public enum CrabEffect: Equatable, Sendable {
    case show(Bool)
    case hop, droop, stretch, land, lookAround
    case bubbles(Int)
}

public struct CrabBrain: Sendable {
    public static let waveReach: CGFloat = 220
    public static let waveHeight: CGFloat = 260
    public static let waveCooldown: TimeInterval = 20
    public static let waveDuration: TimeInterval = 1.2
    public static let clapDuration: TimeInterval = 1.2
    public static let sleepGap: CGFloat = 70
    public static let wakeDelay: TimeInterval = 0.8
    public static let gravity: CGFloat = 2200
    static let maxStep: TimeInterval = 0.1

    private enum Purpose: Sendable { case wander, shuffle, sleep }

    public private(set) var state: CrabState = .idle
    public private(set) var position: CGPoint
    public private(set) var quiet = false
    public private(set) var line: CrabGround.Line

    private var rng: SplitMix64
    private var fullscreen = false
    private var droneHidden = false
    private var hornetActive = false
    private var droneAsleep = false
    private var droneState: DroneState = .hover
    private var drone: CGPoint?
    private var purpose = Purpose.wander
    private var lastTick: TimeInterval?
    private var restUntil: TimeInterval
    private var idleSince: TimeInterval
    private var stateUntil: TimeInterval = 0
    private var waveReadyAt: TimeInterval = 0
    private var wakeAt: TimeInterval?
    private var fallSpeed: CGFloat = 0

    public init(line: CrabGround.Line, x: CGFloat? = nil, seed: UInt64, now: TimeInterval = 0) {
        self.line = line
        rng = SplitMix64(seed: seed)
        position = CGPoint(x: line.clamp(x ?? (line.minX + line.maxX) / 2), y: line.y)
        idleSince = now
        restUntil = now
        restUntil = now + CrabWalkPlanner.pause(using: &rng)
    }

    public var isVisible: Bool { !fullscreen && !droneHidden }

    public var isMoving: Bool {
        switch state {
        case .walking, .falling: true
        default: false
        }
    }

    public var isWatching: Bool { state == .watching }

    public mutating func handle(_ event: CrabEvent, now: TimeInterval) -> [CrabEffect] {
        switch event {
        case .fullscreen(let on):
            return setVisibility(now: now) { $0.fullscreen = on }
        case .droneHidden(let on):
            return setVisibility(now: now) { $0.droneHidden = on }
        case .ground(let new):
            setGround(new)
            return []
        case .quiet(let on):
            setQuiet(on, now: now)
            return []
        case .droneMoved(let p):
            drone = p
            guard isVisible else { return [] }
            tryWave(now: now)
            return []
        case .droneState(let s):
            let previous = droneState
            droneState = s
            guard isVisible, s == .celebrating, previous != .celebrating else { return [] }
            if canReact {
                state = .clapping
                stateUntil = now + Self.clapDuration
            }
            return []
        case .hornet(let on):
            hornetActive = on
            guard isVisible else { return [] }
            if on {
                if canReact { state = .watching }
                return []
            }
            guard state == .watching else { return [] }
            settle(now: now)
            return [.hop]
        case .idle:
            droneAsleep = true
            wakeAt = nil
            guard isVisible, canReact || state == .petted else { return [] }
            goToSleep(now: now)
            return []
        case .active:
            droneAsleep = false
            guard isVisible else { return [] }
            if state == .sleeping {
                wakeAt = now + Self.wakeDelay
            } else if case .walking = state, purpose == .sleep {
                settle(now: now)
            }
            return []
        case .emotion(let e):
            guard isVisible, isCalm || state == .watching else { return [] }
            switch e {
            case .happy, .laugh: return [.hop]
            case .sad: return [.droop]
            case .surprised, .thinking: return []
            }
        case .pet(let p):
            guard isVisible else { return [] }
            switch p {
            case .started:
                guard canReact else { return [] }
                state = .petted
                return [.bubbles(3)]
            case .heart:
                return state == .petted ? [.bubbles(2)] : []
            case .ended:
                guard state == .petted else { return [] }
                settle(now: now)
                return []
            }
        case .dragStarted:
            guard isVisible, state != .carried else { return [] }
            wakeAt = nil
            state = .carried
            return []
        case .dragged(let p):
            guard state == .carried else { return [] }
            position = p
            return []
        case .dragEnded:
            guard state == .carried else { return [] }
            position.x = line.clamp(position.x)
            fallSpeed = 0
            if position.y <= line.y { return land(now: now) }
            state = .falling
            return []
        case .tick:
            let dt = min(Self.maxStep, max(0, now - (lastTick ?? now)))
            lastTick = now
            guard isVisible else { return [] }
            return tick(now: now, dt: dt)
        }
    }

    private var isCalm: Bool {
        switch state {
        case .idle: true
        case .walking: purpose != .sleep
        default: false
        }
    }

    private var canReact: Bool {
        isCalm || [.waving, .clapping, .watching].contains(state)
    }

    private mutating func tick(now: TimeInterval, dt: TimeInterval) -> [CrabEffect] {
        switch state {
        case .walking(let target):
            return walk(toward: target, now: now, dt: dt)
        case .falling:
            fallSpeed += Self.gravity * CGFloat(dt)
            position.y -= fallSpeed * CGFloat(dt)
            return position.y <= line.y ? land(now: now) : []
        case .waving, .clapping:
            if now >= stateUntil { settle(now: now) }
            return []
        case .sleeping:
            guard let wake = wakeAt, now >= wake else { return [] }
            wakeAt = nil
            settle(now: now)
            return [.stretch]
        case .idle:
            if tryWave(now: now) { return [] }
            guard !quiet else { return [] }
            if now >= restUntil {
                return startWalk(to: CrabWalkPlanner.target(from: position.x, line: line, using: &rng), purpose: .wander, now: now, dt: dt)
            }
            if line.onDock, now - idleSince >= CrabWalkPlanner.maxDwellOnDock {
                return startWalk(to: CrabWalkPlanner.shuffle(from: position.x, line: line, using: &rng), purpose: .shuffle, now: now, dt: dt)
            }
            return []
        case .watching, .petted, .carried:
            return []
        }
    }

    private mutating func startWalk(to target: CGFloat, purpose: Purpose, now: TimeInterval, dt: TimeInterval) -> [CrabEffect] {
        self.purpose = purpose
        state = .walking(to: target)
        return walk(toward: target, now: now, dt: dt)
    }

    private mutating func walk(toward target: CGFloat, now: TimeInterval, dt: TimeInterval) -> [CrabEffect] {
        if purpose != .sleep, tryWave(now: now) { return [] }
        let step = CrabWalkPlanner.speed * CGFloat(dt)
        let gap = target - position.x
        guard abs(gap) <= step else {
            position.x += gap > 0 ? step : -step
            return []
        }
        position.x = target
        idleSince = now
        switch purpose {
        case .sleep:
            state = .sleeping
            return []
        case .shuffle:
            state = .idle
            return []
        case .wander:
            state = .idle
            restUntil = now + CrabWalkPlanner.pause(using: &rng)
            return [.lookAround]
        }
    }

    @discardableResult
    private mutating func tryWave(now: TimeInterval) -> Bool {
        guard let drone, isCalm, droneState != .sleeping, !droneAsleep, now >= waveReadyAt,
              abs(drone.x - position.x) <= Self.waveReach, drone.y - line.y < Self.waveHeight else { return false }
        state = .waving
        stateUntil = now + Self.waveDuration
        waveReadyAt = now + Self.waveCooldown
        return true
    }

    private mutating func goToSleep(now: TimeInterval) {
        guard !quiet, let droneX = drone?.x else {
            state = .sleeping
            return
        }
        let side: CGFloat = position.x <= droneX ? -1 : 1
        let wanted = droneX + side * Self.sleepGap
        var target = line.clamp(wanted)
        if target != wanted { target = line.clamp(droneX - side * Self.sleepGap) }
        if abs(target - position.x) < 0.5 {
            position.x = target
            state = .sleeping
        } else {
            purpose = .sleep
            state = .walking(to: target)
        }
    }

    private mutating func settle(now: TimeInterval) {
        idleSince = now
        if droneAsleep {
            goToSleep(now: now)
        } else if hornetActive {
            state = .watching
        } else {
            state = .idle
            restUntil = max(restUntil, now + CrabWalkPlanner.pause(using: &rng))
        }
    }

    private mutating func land(now: TimeInterval) -> [CrabEffect] {
        position.y = line.y
        fallSpeed = 0
        settle(now: now)
        return [.land]
    }

    private mutating func setVisibility(now: TimeInterval, _ change: (inout CrabBrain) -> Void) -> [CrabEffect] {
        let was = isVisible
        change(&self)
        guard isVisible != was else { return [] }
        position = CGPoint(x: line.clamp(position.x), y: line.y)
        wakeAt = nil
        fallSpeed = 0
        if isVisible {
            settle(now: now)
        } else {
            state = .idle
        }
        return [.show(isVisible)]
    }

    private mutating func setGround(_ new: CrabGround.Line) {
        line = new
        guard state != .carried else { return }
        position.x = line.clamp(position.x)
        if state != .falling || position.y < line.y { position.y = line.y }
        if case .walking(let target) = state { state = .walking(to: line.clamp(target)) }
    }

    private mutating func setQuiet(_ on: Bool, now: TimeInterval) {
        guard on != quiet else { return }
        quiet = on
        if on {
            guard case .walking = state else { return }
            if purpose == .sleep {
                state = .sleeping
            } else {
                state = .idle
                idleSince = now
            }
        } else {
            idleSince = now
            restUntil = now + CrabWalkPlanner.pause(using: &rng)
        }
    }
}
