import AppKit
import DzhmilCore

enum StageRole { case assistant, friend }

@MainActor
protocol CharacterStage: AnyObject {
    var role: StageRole { get set }
    var machine: BehaviorMachine { get }
    var model: CompanionViewModel { get }
    var panel: StagePanel { get }
    var pointer: PointerOverlay { get }
    var center: CGPoint { get }
    var isHidden: Bool { get }
    var chattiness: () -> Chattiness { get set }
    var idleOverride: TimeInterval? { get set }
    var onGrounded: (() -> Void)? { get set }

    @discardableResult func send(_ event: BehaviorEvent) -> [BehaviorEffect]
    func setHidden(_ hidden: Bool)
    func setQuiet(_ quiet: Bool)
    func setTransformed(_ on: Bool)
    func ensureBubbleFits()
    func revealForCapture()
    func point(at target: CGPoint, label: String) -> Bool
    func clearPointer()
    func renderImage() -> NSImage?
    func setMotionSound(_ on: Bool)
    func setHoldingPaper(_ on: Bool)
    func start()
    func stop()
}

class StagePanel: NSPanel {
    var allowsKey = false
    var onResignKey: (() -> Void)?

    init(size: CGSize) {
        super.init(contentRect: CGRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        ScreenPrivacy.apply(to: self)
    }

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }
}
