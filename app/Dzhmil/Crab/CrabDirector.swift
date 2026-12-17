import AppKit
import QuartzCore
import DzhmilCore

@MainActor
final class CrabDirector: NSObject {
    private struct DroneSnapshot: Equatable {
        var center: CGPoint
        var state: DroneState
        var hidden: Bool
        var quiet: Bool
        var fullscreen: Bool
        var hornet: Bool
    }

    private let drone: DroneDirector
    private let hornet: HornetStage
    private var panel: CrabPanel?
    private var view: CrabLayerView?
    private var brain: CrabBrain?
    private var timer: Timer?
    private var link: CADisplayLink?
    private var petDetector = PetDetector()
    private var dragStart: (mouse: CGPoint, feet: CGPoint)?
    private var observed: DroneSnapshot?
    private var lastGroundCheck: TimeInterval = 0
    private var pupils = CGVector.zero
    private(set) var isEnabled = false

    init(drone: DroneDirector, hornet: HornetStage) {
        self.drone = drone
        self.hornet = hornet
        super.init()
        drone.model.addGestureObserver { [weak self] gesture in
            guard case .emotion(let e) = gesture else { return }
            self?.send(.emotion(e))
        }
    }

    func setEnabled(_ on: Bool) {
        guard on != isEnabled else { return }
        isEnabled = on
        on ? start() : stop()
    }

    private func start() {
        let panel = self.panel ?? makePanel()
        let now = CACurrentMediaTime()
        let line = groundLine()
        let x = drone.flight.droneCenter.x + (Bool.random() ? 160 : -160)
        brain = CrabBrain(line: line, x: x, seed: .random(in: 0...UInt64.max), now: now)
        observed = nil
        lastGroundCheck = now
        petDetector = PetDetector()
        dragStart = nil
        view?.apply(pose: CrabPose.pose(for: .idle))
        sync()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        poll()
        if brain?.isVisible == true { show(panel) }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        link?.invalidate()
        link = nil
        panel?.orderOut(nil)
        panel?.ignoresMouseEvents = true
        brain = nil
        dragStart = nil
    }

    private func makePanel() -> CrabPanel {
        let panel = CrabPanel()
        let view = CrabLayerView()
        view.onDrag = { [weak self] phase, mouse in self?.handleDrag(phase, mouse: mouse) }
        panel.contentView = view
        self.panel = panel
        self.view = view
        return panel
    }

    private func groundLine() -> CrabGround.Line {
        let screen = ScreenEnvironment.screen(containing: drone.flight.droneCenter)
        return CrabGround.line(screen: ScreenEnvironment.geometry(for: screen), crabWidth: CrabLayerView.crabRect.width)
    }

    private func send(_ event: CrabEvent) {
        guard brain != nil, let effects = brain?.handle(event, now: CACurrentMediaTime()) else { return }
        for effect in effects {
            if case .show(let visible) = effect {
                if let panel { visible ? show(panel) : hide(panel) }
            } else {
                view?.play(effect)
            }
        }
        sync()
    }

    private func show(_ panel: CrabPanel) {
        if drone.panel.isVisible {
            panel.order(.below, relativeTo: drone.panel.windowNumber)
        } else {
            panel.orderFrontRegardless()
        }
    }

    private func hide(_ panel: CrabPanel) {
        panel.orderOut(nil)
        panel.ignoresMouseEvents = true
        if petDetector.isPetting { send(.pet(.ended)) }
        petDetector = PetDetector()
        dragStart = nil
    }

    private func sync() {
        guard let brain, let panel else { return }
        view?.apply(pose: CrabPose.pose(for: brain.state))
        let origin = panel.origin(forFeet: brain.position)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        if brain.isMoving, brain.isVisible {
            if link == nil, let view {
                let l = view.displayLink(target: self, selector: #selector(frame(_:)))
                l.add(to: .main, forMode: .common)
                link = l
            }
            link?.isPaused = false
        } else {
            link?.isPaused = true
        }
    }

    @objc private func frame(_ link: CADisplayLink) {
        send(.tick)
    }

    private func poll() {
        observeDrone()
        let now = CACurrentMediaTime()
        if now - lastGroundCheck >= 1 {
            lastGroundCheck = now
            let line = groundLine()
            if line != brain?.line { send(.ground(line)) }
        }
        if link == nil || link?.isPaused == true { send(.tick) }
        guard let brain, brain.isVisible, let panel else { return }
        updateHover(panel: panel, brain: brain)
        updateEyes(panel: panel, brain: brain)
    }

    private func observeDrone() {
        let s = DroneSnapshot(center: drone.flight.droneCenter, state: drone.machine.state, hidden: drone.isHidden,
                              quiet: drone.machine.quiet, fullscreen: drone.machine.fullscreen, hornet: hornet.isActive)
        let old = observed
        observed = s
        if old?.hidden != s.hidden { send(.droneHidden(s.hidden)) }
        if old?.fullscreen != s.fullscreen { send(.fullscreen(s.fullscreen)) }
        if old?.quiet != s.quiet { send(.quiet(s.quiet)) }
        if old?.hornet != s.hornet { send(.hornet(s.hornet)) }
        if old?.center != s.center { send(.droneMoved(s.center)) }
        if old?.state != s.state {
            send(.droneState(s.state))
            if s.state == .sleeping {
                send(.idle)
            } else if old?.state == .sleeping {
                send(.active)
            }
        }
    }

    private func updateHover(panel: CrabPanel, brain: CrabBrain) {
        let mouse = NSEvent.mouseLocation
        let local = CGPoint(x: mouse.x - panel.frame.minX, y: mouse.y - panel.frame.minY)
        let over = panel.frame.contains(mouse) && HitShape(droneRect: CrabLayerView.crabRect, bubbleRect: nil).contains(local)
        if dragStart == nil, panel.ignoresMouseEvents == over { panel.ignoresMouseEvents = !over }
        let eligible = over && dragStart == nil && !brain.isMoving
        for event in petDetector.update(x: mouse.x, time: CACurrentMediaTime(), overDrone: eligible, buttonDown: NSEvent.pressedMouseButtons != 0) {
            send(.pet(event))
        }
    }

    private func updateEyes(panel: CrabPanel, brain: CrabBrain) {
        let target = (brain.isWatching ? hornet.jetCenter : nil) ?? drone.flight.droneCenter
        let offset = CrabEyes.offset(eyes: panel.eyesPoint, target: target)
        guard abs(offset.dx - pupils.dx) > 0.1 || abs(offset.dy - pupils.dy) > 0.1 else { return }
        pupils = offset
        view?.setPupils(offset)
    }

    private func handleDrag(_ phase: CrabDrag, mouse: CGPoint) {
        guard let brain else { return }
        switch phase {
        case .began:
            dragStart = (mouse, brain.position)
            send(.dragStarted)
        case .moved:
            guard let start = dragStart else { return }
            send(.dragged(to: CGPoint(x: start.feet.x + mouse.x - start.mouse.x, y: start.feet.y + mouse.y - start.mouse.y)))
        case .ended:
            dragStart = nil
            send(.dragEnded)
        }
    }
}
