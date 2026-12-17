import AppKit

final class CrabPanel: NSPanel {
    static var size: CGSize { CrabLayerView.size }

    init() {
        super.init(contentRect: CGRect(origin: .zero, size: Self.size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        ScreenPrivacy.apply(to: self)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    func origin(forFeet feet: CGPoint) -> CGPoint {
        CGPoint(x: (feet.x - Self.size.width / 2).rounded(), y: (feet.y - CrabLayerView.feetY).rounded())
    }

    var eyesPoint: CGPoint {
        CGPoint(x: frame.minX + CrabLayerView.eyesPoint.x, y: frame.minY + CrabLayerView.eyesPoint.y)
    }
}
