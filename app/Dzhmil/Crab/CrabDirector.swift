import AppKit
import QuartzCore
import SwiftUI
import DzhmilCore

@MainActor
final class CrabDirector: NSObject, CharacterStage {
    private struct DroneSnapshot: Equatable {
        var center: CGPoint
        var state: DroneState
        var hidden: Bool
        var quiet: Bool
        var fullscreen: Bool
        var hornet: Bool
    }

    static let dayIdle: TimeInterval = 600
    static let nightIdle: TimeInterval = 180
    static let cursorSpeed: CGFloat = 800
    static let reach: CGFloat = 48
    static let farAway = CGPoint(x: -1e9, y: -1e9)

    var role: StageRole = .friend {
        didSet { if role != oldValue { roleChanged() } }
    }
    private(set) var machine = BehaviorMachine()
    let model = CompanionViewModel()
    let pointer = PointerOverlay()
    var chattiness: () -> Chattiness = { .normal }
    var idleOverride: TimeInterval?
    var onGrounded: (() -> Void)?
    private(set) var isHidden = false
    private(set) var isEnabled = false
    var look = CrabLook() {
        didSet { view?.look = look }
    }

    private let drone: DroneDirector
    private let hornet: HornetStage
    private let bubblePanel = CrabBubblePanel()
    private let bubbleLayout = CrabBubbleLayout()
    private var crabPanel: CrabPanel?
    private var view: CrabLayerView?
    private var brain: CrabBrain?
    private var timer: Timer?
    private var link: CADisplayLink?
    private var petDetector = PetDetector()
    private var dragStart: (mouse: CGPoint, feet: CGPoint)?
    private var dragSamples: [Fling.Sample] = []
    private var observed: DroneSnapshot?
    private var lastSlowTick: TimeInterval = 0
    private var lastGroundLine: CrabGround.Line?
    private var slowTicks = 0
    private var pupils = CGVector.zero
    private let hum = PropellerHum()
    private let steps = CrabStepSound()
    private var stepMeter = StepMeter()
    private var lastX: CGFloat?
    private var userQuiet = false
    private var brainQuiet = false
    private var isTransformed = false
    private var isFullscreen = false
    private var pointingAt: CGPoint?
    private var arrowShown = false
    private var holdingPaper = false
    private var pendingShell: (() -> Void)?
    private var idleAnimator = IdleAnimator()
    private var nextGestureAt = Date().addingTimeInterval(10)
    private var lastMouse: (point: CGPoint, time: TimeInterval)?
    private var startleCooldownUntil = Date.distantPast
    private var dodgeCooldownUntil = Date.distantPast
    private var lastFeet: CGPoint?

    var panel: StagePanel { bubblePanel }

    var center: CGPoint {
        guard let crabPanel else { return lastFeet ?? .zero }
        let rect = CrabLayerView.crabRect(for: orientation)
        return CGPoint(x: crabPanel.frame.minX + rect.midX, y: crabPanel.frame.minY + rect.midY)
    }

    private var orientation: CrabPose.Orientation { brain.map { currentPose($0).orientation } ?? .ground }

    init(drone: DroneDirector, hornet: HornetStage) {
        self.drone = drone
        self.hornet = hornet
        super.init()
        drone.model.addGestureObserver { [weak self] gesture in
            guard let self, role == .friend, case .emotion(let e) = gesture else { return }
            sendCrab(.emotion(e))
        }
        model.addGestureObserver { [weak self] gesture in
            self?.playGesture(gesture)
        }
        let host = ClickThroughHostingView(rootView: CrabBubbleView(model: model, layout: bubbleLayout))
        host.frame = CGRect(origin: .zero, size: CrabBubblePanel.size)
        host.sizingOptions = []
        bubblePanel.contentView = host
    }

    func setEnabled(_ on: Bool) {
        on ? start() : stop()
    }

    func start() {
        guard !isEnabled else { return }
        isEnabled = true
        let panel = crabPanel ?? makePanel()
        let now = CACurrentMediaTime()
        let line = groundLine()
        let x = lastFeet?.x ?? (role == .friend ? drone.center.x + (Bool.random() ? 160 : -160) : line.minX + (line.maxX - line.minX) * 0.7)
        var b = CrabBrain(line: line, x: x, seed: .random(in: 0...UInt64.max), now: now)
        b.jumps = role == .assistant
        brain = b
        lastGroundLine = line
        observed = nil
        lastSlowTick = now
        petDetector = PetDetector()
        dragStart = nil
        brainQuiet = false
        view?.apply(pose: CrabPose.pose(for: .idle))
        if role == .assistant { applyAssistantInputs() }
        sync()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        poll()
        if brain?.isVisible == true { showPanels(panel) }
    }

    func stop() {
        guard isEnabled else { return }
        pendingShell = nil
        clearPointer()
        isEnabled = false
        timer?.invalidate()
        timer = nil
        link?.invalidate()
        link = nil
        crabPanel?.orderOut(nil)
        crabPanel?.ignoresMouseEvents = true
        bubblePanel.orderOut(nil)
        bubblePanel.ignoresMouseEvents = true
        lastFeet = brain.map { CGPoint(x: $0.position.x, y: $0.line.y) }
        brain = nil
        dragStart = nil
        hum.setPurring(false)
        steps.enabled = false
    }

    private func roleChanged() {
        guard isEnabled else { return }
        brain?.jumps = role == .assistant
        observed = nil
        brainQuiet = false
        if role == .assistant {
            applyAssistantInputs()
            if brain?.isVisible == true, let crabPanel { showPanels(crabPanel) }
        } else {
            clearPointer()
            machine = BehaviorMachine()
            model.state = machine.state
            model.bubble = nil
            bubblePanel.orderOut(nil)
            bubblePanel.ignoresMouseEvents = true
            sendCrab(.quiet(false))
            sendCrab(.active)
        }
        sync()
    }

    private func applyAssistantInputs() {
        sendCrab(.hornet(false))
        sendCrab(.fullscreen(false))
        sendCrab(.droneMoved(Self.farAway))
        sendCrab(.droneState(.hover))
        sendCrab(.active)
        sendCrab(.droneHidden(isHidden || isTransformed))
        updateBrainQuiet()
    }

    private func makePanel() -> CrabPanel {
        let panel = CrabPanel()
        let view = CrabLayerView(look: look)
        view.onDrag = { [weak self] phase, mouse in self?.handleDrag(phase, mouse: mouse) }
        view.onClick = { [weak self] count in
            guard let self, role == .assistant else { return }
            if count >= 2 { model.onDoubleClick?() } else { model.onTap?() }
        }
        panel.contentView = view
        crabPanel = panel
        self.view = view
        return panel
    }

    private func screenGeometry() -> ScreenGeometry {
        let anchor = role == .friend ? drone.center : (brain?.position ?? lastFeet ?? NSEvent.mouseLocation)
        return ScreenEnvironment.geometry(for: ScreenEnvironment.screen(containing: anchor))
    }

    private func groundLine() -> CrabGround.Line {
        CrabGround.line(screen: screenGeometry(), crabWidth: CrabLayerView.crabRect.width)
    }

    // MARK: CharacterStage

    @discardableResult
    func send(_ event: BehaviorEvent) -> [BehaviorEffect] {
        let effects = machine.handle(event)
        model.state = machine.state
        var rest: [BehaviorEffect] = []
        for effect in effects {
            switch effect {
            case .flyToDock:
                let dock = PerchPlanner.dockSpot(screen: screenGeometry(), droneSize: CrabLayerView.crabRect.size)
                sendCrab(.sleepAt(dock.x))
            case .wakeUp:
                sendCrab(.active)
            default:
                rest.append(effect)
            }
        }
        updateBrainQuiet()
        sync()
        return rest
    }

    func setHidden(_ hidden: Bool) {
        guard hidden != isHidden else { return }
        isHidden = hidden
        if hidden {
            pendingShell = nil
            clearPointer()
            stopPetting()
            if machine.state == .sleeping { send(.userActive) }
        }
        sendCrab(.droneHidden(isHidden || isTransformed))
    }

    func setQuiet(_ quiet: Bool) {
        send(.quietChanged(quiet))
        userQuiet = quiet
        if role == .assistant { updateBrainQuiet() }
        if quiet {
            hum.setPurring(false)
            onGrounded?()
        }
    }

    func setTransformed(_ on: Bool) {
        guard on != isTransformed else { return }
        isTransformed = on
        if on {
            clearPointer()
            stopPetting()
            if machine.state == .sleeping { send(.userActive) }
        }
        sendCrab(.droneHidden(isHidden || isTransformed))
        if !on, !isHidden { view?.play(.hop) }
    }

    func ensureBubbleFits() {
        guard role == .assistant, !isHidden, let brain, orientation == .ground, brain.state != .clinging else { return }
        let visible = screenGeometry().visibleFrame
        let bubble = model.bubbleRect?.height ?? 160
        guard brain.position.y + Self.reach + CrabBubblePanel.gap + bubble > visible.maxY else { return }
        sendCrab(.jump(to: .ground(groundLine()), x: brain.position.x))
    }

    func revealForCapture() {
        crabPanel?.alphaValue = 1
        bubblePanel.alphaValue = 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, isFullscreen else { return }
            crabPanel?.animator().alphaValue = 0.25
            bubblePanel.animator().alphaValue = 0.25
        }
    }

    func point(at target: CGPoint, label: String) -> Bool {
        guard role == .assistant, !isHidden, brain != nil, let crabPanel else { return false }
        let screen = NSScreen.screens.first { $0.frame.contains(target) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return false }
        let rect = CrabLayerView.crabRect
        let spot = PointerLayout.crabSpot(target: target, visibleFrame: visible, crabSize: rect.size)
        let feet = CGPoint(x: spot.x, y: spot.y - (rect.midY - CrabLayerView.feetY))
        pointingAt = target
        arrowShown = false
        view?.setPointing(side: nil)
        pointer.show(target: target, label: label, below: crabPanel)
        updateBrainQuiet()
        sendCrab(.cling(at: feet))
        return true
    }

    func clearPointer() {
        guard dropPointer() else { return }
        sendCrab(.letGo)
        updateBrainQuiet()
    }

    @discardableResult
    private func dropPointer() -> Bool {
        let was = pointingAt != nil
        pointingAt = nil
        arrowShown = false
        pointer.hide()
        view?.setPointing(side: nil)
        return was
    }

    func whenReadyForShell(_ start: @escaping () -> Void) {
        guard role == .assistant, brain != nil else { return start() }
        if dropPointer() { updateBrainQuiet() }
        pendingShell = start
        checkShellLaunch()
    }

    func cancelShellLaunch() {
        pendingShell = nil
    }

    private func checkShellLaunch() {
        guard pendingShell != nil, let brain else { return }
        switch brain.shellReadiness {
        case .ready:
            let start = pendingShell
            pendingShell = nil
            start?()
        case .needsGround:
            sendCrab(.toGround)
        case .waiting:
            break
        }
    }

    func renderImage() -> NSImage? {
        let portrait = CrabLayerView(scale: 1, look: look)
        portrait.apply(pose: CrabPose.pose(for: .idle))
        return portrait.renderImage()
    }

    func setMotionSound(_ on: Bool) {
        steps.enabled = on
    }

    func setHoldingPaper(_ on: Bool) {
        holdingPaper = on
        sync()
    }

    // MARK: Brain

    private func sendCrab(_ event: CrabEvent) {
        guard brain != nil, let effects = brain?.handle(event, now: CACurrentMediaTime()) else { return }
        for effect in effects {
            if case .show(let visible) = effect {
                if let crabPanel { visible ? showPanels(crabPanel) : hidePanels(crabPanel) }
            } else {
                view?.play(effect)
            }
        }
        sync()
    }

    private func updateBrainQuiet() {
        guard role == .assistant, brain != nil else { return }
        let busy = ![DroneState.hover, .sleeping].contains(machine.state) || model.bubble != nil || pointingAt != nil
        let quiet = userQuiet || busy
        guard quiet != brainQuiet else { return }
        brainQuiet = quiet
        sendCrab(.quiet(quiet))
    }

    private func showPanels(_ panel: CrabPanel) {
        if role == .friend, drone.panel.isVisible {
            panel.order(.below, relativeTo: drone.panel.windowNumber)
        } else {
            panel.orderFrontRegardless()
        }
        if role == .assistant { bubblePanel.orderFrontRegardless() }
    }

    private func hidePanels(_ panel: CrabPanel) {
        panel.orderOut(nil)
        panel.ignoresMouseEvents = true
        bubblePanel.orderOut(nil)
        bubblePanel.ignoresMouseEvents = true
        stopPetting()
        dragStart = nil
    }

    private func currentPose(_ brain: CrabBrain) -> CrabPose {
        var p: CrabPose
        if role == .assistant, brain.state == .idle || brain.state == .watching {
            let holding: Bool = switch model.bubble {
            case .text?, .question?: true
            default: false
            }
            p = CrabPose.pose(for: machine.state, holdingBubble: holding)
        } else {
            p = CrabPose.pose(for: brain.state)
        }
        if p.orientation == .ground, brain.perch.orientation == .ceiling { p.orientation = .ceiling }
        p.paper = role == .assistant && holdingPaper
        return p
    }

    private func sync() {
        guard let brain, let crabPanel else { return }
        let pose = currentPose(brain)
        view?.apply(pose: pose)
        let origin = CGPoint(x: (brain.position.x - CrabPanel.size.width / 2).rounded(),
                             y: (brain.position.y - CrabLayerView.feetY(for: pose.orientation)).rounded())
        if crabPanel.frame.origin != origin { crabPanel.setFrameOrigin(origin) }
        if role == .assistant {
            placeBubble(feet: brain.position, orientation: pose.orientation)
            showArrowIfClinging(brain: brain, panel: crabPanel)
        }
        if case .walking = brain.state, let lastX, stepMeter.advance(by: brain.position.x - lastX), !userQuiet, !brain.quiet || role == .friend {
            steps.step()
        }
        lastX = brain.position.x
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

    private func placeBubble(feet: CGPoint, orientation: CrabPose.Orientation) {
        let below = orientation == .ceiling
        if bubbleLayout.below != below { bubbleLayout.below = below }
        let visible = screenGeometry().visibleFrame
        var origin = bubblePanel.origin(feet: feet, crabTop: Self.reach, below: below, visible: visible)
        if let rect = model.bubbleRect {
            if below {
                origin.y = max(origin.y, visible.minY - rect.minY)
            } else {
                origin.y = min(origin.y, visible.maxY - rect.maxY)
            }
        }
        if bubblePanel.frame.origin != origin { bubblePanel.setFrameOrigin(origin) }
        let anchorX = feet.x - origin.x
        if bubbleLayout.anchorX != anchorX { bubbleLayout.anchorX = anchorX }
    }

    private func showArrowIfClinging(brain: CrabBrain, panel: CrabPanel) {
        guard let target = pointingAt, !arrowShown, brain.state == .clinging else { return }
        arrowShown = true
        let side = target.x < brain.position.x ? 0 : 1
        view?.setPointing(side: side)
        let tip = CrabLayerView.clawTip(right: side == 1)
        pointer.showArrow(from: CGPoint(x: panel.frame.minX + tip.x, y: panel.frame.minY + tip.y), radius: 6)
    }

    @objc private func frame(_ link: CADisplayLink) {
        sendCrab(.tick)
    }

    // MARK: Polling

    private func poll() {
        if role == .friend { observeDrone() }
        let now = CACurrentMediaTime()
        if now - lastSlowTick >= 1 {
            lastSlowTick = now
            slowTick()
        }
        if link == nil || link?.isPaused == true { sendCrab(.tick) }
        if role == .assistant {
            updateBrainQuiet()
            sync()
            checkShellLaunch()
        }
        guard let brain, brain.isVisible, let crabPanel else { return }
        let mouse = NSEvent.mouseLocation
        let over = updateHover(panel: crabPanel, brain: brain, mouse: mouse)
        updateEyes(panel: crabPanel, brain: brain, mouse: mouse)
        if role == .assistant { reactToCursor(mouse: mouse, over: over, brain: brain) }
    }

    private func slowTick() {
        slowTicks += 1
        let line = groundLine()
        if line != lastGroundLine {
            lastGroundLine = line
            sendCrab(.ground(line))
        }
        guard role == .assistant, !isHidden, !isTransformed else { return }
        let screen = screenGeometry()
        sendCrab(.perches(CrabPerch.candidates(screen: screen, windowTops: ScreenEnvironment.windowTops(on: screen),
                                               crabWidth: CrabLayerView.crabRect.width)))
        lifeTick()
    }

    private func lifeTick() {
        let sinceInput = ScreenEnvironment.secondsSinceUserInput()
        let hour = Calendar.current.component(.hour, from: Date())
        let threshold = idleOverride ?? ((hour >= 23 || hour < 7) ? Self.nightIdle : Self.dayIdle)
        if machine.state == .sleeping {
            if sinceInput < 2 { send(.userActive) }
        } else if machine.state == .hover, sinceInput >= threshold, model.bubble == nil, dragStart == nil {
            send(.userIdle)
        }
        if slowTicks % 2 == 0 {
            let fs = ScreenEnvironment.isFrontmostFullscreen()
            if fs != isFullscreen {
                isFullscreen = fs
                send(.fullscreenChanged(fs))
                crabPanel?.animator().alphaValue = fs ? 0.25 : 1
                bubblePanel.animator().alphaValue = fs ? 0.25 : 1
            }
        }
        let now = Date()
        guard let brain, machine.state == .hover, !userQuiet, !isFullscreen, brain.state == .idle, model.bubble == nil,
              dragStart == nil, !petDetector.isPetting, now >= nextGestureAt else { return }
        var rng = SystemRandomNumberGenerator()
        let gesture = idleAnimator.pick(now: now, hour: hour, using: &rng)
        model.play(.idle(gesture))
        nextGestureAt = now.addingTimeInterval(IdleAnimator.delay(using: &rng))
    }

    private func observeDrone() {
        let s = DroneSnapshot(center: drone.center, state: drone.machine.state, hidden: drone.isHidden,
                              quiet: drone.machine.quiet, fullscreen: drone.machine.fullscreen, hornet: hornet.isActive)
        let old = observed
        observed = s
        if old?.hidden != s.hidden { sendCrab(.droneHidden(s.hidden)) }
        if old?.fullscreen != s.fullscreen { sendCrab(.fullscreen(s.fullscreen)) }
        if old?.quiet != s.quiet { sendCrab(.quiet(s.quiet)) }
        if old?.hornet != s.hornet { sendCrab(.hornet(s.hornet)) }
        if old?.center != s.center { sendCrab(.droneMoved(s.center)) }
        if old?.state != s.state {
            sendCrab(.droneState(s.state))
            if s.state == .sleeping {
                sendCrab(.idle)
            } else if old?.state == .sleeping {
                sendCrab(.active)
            }
        }
    }

    private func updateHover(panel: CrabPanel, brain: CrabBrain, mouse: CGPoint) -> Bool {
        let local = CGPoint(x: mouse.x - panel.frame.minX, y: mouse.y - panel.frame.minY)
        let rect = CrabLayerView.crabRect(for: orientation)
        let over = panel.frame.contains(mouse) && HitShape(droneRect: rect, bubbleRect: nil).contains(local)
        if dragStart == nil, panel.ignoresMouseEvents == over { panel.ignoresMouseEvents = !over }
        if role == .assistant {
            let bubbleLocal = CGPoint(x: mouse.x - bubblePanel.frame.minX, y: mouse.y - bubblePanel.frame.minY)
            let overBubble = bubblePanel.frame.contains(mouse) && HitShape(droneRect: .zero, bubbleRect: model.bubbleRect).contains(bubbleLocal)
            if bubblePanel.ignoresMouseEvents == overBubble { bubblePanel.ignoresMouseEvents = !overBubble }
        }
        let calm = role == .friend || machine.state == .hover
        let eligible = over && dragStart == nil && !brain.isMoving && calm
        for event in petDetector.update(x: mouse.x, time: CACurrentMediaTime(), overDrone: eligible, buttonDown: NSEvent.pressedMouseButtons != 0) {
            sendCrab(.pet(event))
            switch event {
            case .started: hum.setPurring(!brain.quiet && !userQuiet)
            case .ended: hum.setPurring(false)
            case .heart: break
            }
        }
        return over
    }

    private func stopPetting() {
        if petDetector.isPetting { sendCrab(.pet(.ended)) }
        petDetector = PetDetector()
        hum.setPurring(false)
    }

    private func updateEyes(panel: CrabPanel, brain: CrabBrain, mouse: CGPoint) {
        let eyes = CrabLayerView.eyesPoint(for: orientation)
        let point = CGPoint(x: panel.frame.minX + eyes.x, y: panel.frame.minY + eyes.y)
        let offset: CGVector
        if role == .assistant {
            let raw = EyeTracker.offset(droneCenter: point, cursor: pointingAt ?? mouse)
            offset = CGVector(dx: raw.dx / 2, dy: raw.dy / 2)
        } else {
            let target = (brain.isWatching ? hornet.jetCenter : nil) ?? drone.center
            offset = CrabEyes.offset(eyes: point, target: target)
        }
        guard abs(offset.dx - pupils.dx) > 0.1 || abs(offset.dy - pupils.dy) > 0.1 else { return }
        pupils = offset
        view?.setPupils(offset)
    }

    private func reactToCursor(mouse: CGPoint, over: Bool, brain: CrabBrain) {
        let now = ProcessInfo.processInfo.systemUptime
        let speed = lastMouse.map { hypot(mouse.x - $0.point.x, mouse.y - $0.point.y) / max(0.001, now - $0.time) } ?? 0
        lastMouse = (mouse, now)
        guard !over, speed > Self.cursorSpeed, !userQuiet, !isFullscreen, model.bubble == nil, machine.state == .hover,
              dragStart == nil, !petDetector.isPetting else { return }
        let c = center
        let distance = hypot(mouse.x - c.x, mouse.y - c.y)
        if distance < 150, Date() >= startleCooldownUntil {
            startleCooldownUntil = Date().addingTimeInterval(5)
            model.play(.startle)
        }
        if distance < 90, brain.state == .idle, Date() >= dodgeCooldownUntil {
            dodgeCooldownUntil = Date().addingTimeInterval(5)
            sendCrab(.sidestep(awayFrom: mouse.x))
        }
    }

    private func playGesture(_ gesture: DroneGesture) {
        guard role == .assistant else { return }
        let effects: [CrabEffect] = switch gesture {
        case .emotion(let e): CrabReaction.effects(for: e)
        case .idle(let g): CrabReaction.effects(for: g)
        case .startle: CrabReaction.startle
        case .wiggle: [.hop]
        case .heart: [.bubbles(2)]
        case .cameraFlash, .steady: []
        }
        if case .cameraFlash = gesture { view?.playFlash() }
        for effect in effects { view?.play(effect) }
    }

    // MARK: Drag

    private func handleDrag(_ phase: CrabDrag, mouse: CGPoint) {
        guard let brain else { return }
        let now = ProcessInfo.processInfo.systemUptime
        switch phase {
        case .began:
            if role == .assistant { clearPointer() }
            dragStart = (mouse, brain.position)
            dragSamples = [Fling.Sample(time: now, point: mouse)]
            sendCrab(.dragStarted)
        case .moved:
            guard let start = dragStart else { return }
            dragSamples.append(Fling.Sample(time: now, point: mouse))
            dragSamples.removeAll { now - $0.time > 0.3 }
            sendCrab(.dragged(to: CGPoint(x: start.feet.x + mouse.x - start.mouse.x, y: start.feet.y + mouse.y - start.mouse.y)))
        case .ended:
            dragStart = nil
            let velocity = Fling.releaseVelocity(dragSamples, now: now)
            dragSamples = []
            if hypot(velocity.dx, velocity.dy) >= 300 {
                sendCrab(.thrown(velocity))
            } else {
                sendCrab(.dragEnded)
            }
        }
    }
}
