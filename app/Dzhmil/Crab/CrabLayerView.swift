import AppKit
import QuartzCore
import SwiftUI
import DzhmilCore

enum CrabPalette {
    static let shell = DronePalette.cg(0xF0544F)
    static let shine = DronePalette.cg(0xFF8A7A)
    static let rim = DronePalette.cg(0xB8322E)
    static let eye = DronePalette.cg(0xFFFFFF)
    static let pupil = DronePalette.cg(0x1B1B22)
    static let ink = DronePalette.cg(0x5A1A18)
    static let bubble = DronePalette.cg(0x9ED8F0)
}

enum CrabDrag { case began, moved, ended }

final class CrabLayerView: NSView {
    static let canvas = CGSize(width: 240, height: 208)
    static let crabSize = CGSize(width: 168, height: 112)
    static let crabOrigin = CGPoint(x: 36, y: 92)
    static let feetLine: CGFloat = 110
    static let eyeLine: CGFloat = 26
    static let scale: CGFloat = 0.5

    static var size: CGSize { CGSize(width: canvas.width * scale, height: canvas.height * scale) }
    static var crabRect: CGRect {
        CGRect(x: crabOrigin.x * scale, y: (canvas.height - crabOrigin.y - crabSize.height) * scale,
               width: crabSize.width * scale, height: crabSize.height * scale)
    }
    static var feetY: CGFloat { (canvas.height - crabOrigin.y - feetLine) * scale }
    static var eyesPoint: CGPoint { CGPoint(x: size.width / 2, y: (canvas.height - crabOrigin.y - eyeLine) * scale) }

    var onDrag: ((CrabDrag, CGPoint) -> Void)?

    private let pose = CALayer()
    private let action = CALayer()
    private let bob = CALayer()
    private let canvasLayer = CALayer()
    private let crab = CALayer()
    private var legs: [(pivot: CALayer, index: Int, side: CGFloat)] = []
    private var stalks: [CALayer] = []
    private var eyesOpen: [CALayer] = []
    private var eyesClosed: [CALayer] = []
    private var eyesSquint: [CALayer] = []
    private var pupils: [CALayer] = []
    private var pupilBase: [CGPoint] = []
    private var arms: [CALayer] = []
    private var jaws: [CALayer] = []
    private let mouth = CAShapeLayer()
    private let mouthHappy = CAShapeLayer()
    private let zzz = CATextLayer()
    private var currentPose: CrabPose?
    private var downAt: CGPoint?
    private var dragging = false
    private let screenScale = NSScreen.main?.backingScaleFactor ?? 2
    private let drawScale: CGFloat

    init(scale: CGFloat = CrabLayerView.scale) {
        drawScale = scale
        super.init(frame: CGRect(origin: .zero, size: CGSize(width: Self.canvas.width * scale, height: Self.canvas.height * scale)))
        wantsLayer = true
        layer?.isGeometryFlipped = true
        layer?.masksToBounds = false
        build()
        apply(pose: CrabPose.pose(for: .idle))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        downAt = NSEvent.mouseLocation
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        let p = NSEvent.mouseLocation
        if !dragging, let start = downAt, hypot(p.x - start.x, p.y - start.y) >= 3 {
            dragging = true
            onDrag?(.began, start)
        }
        if dragging { onDrag?(.moved, p) }
    }

    override func mouseUp(with event: NSEvent) {
        if dragging { onDrag?(.ended, NSEvent.mouseLocation) }
        dragging = false
        downAt = nil
    }

    private func build() {
        guard let root = layer else { return }
        let size = bounds.size
        let anchor = CGPoint(x: 0.5, y: (Self.crabOrigin.y + Self.feetLine) / Self.canvas.height)
        for l in [pose, action, bob] {
            l.bounds = CGRect(origin: .zero, size: size)
            l.anchorPoint = anchor
            l.position = CGPoint(x: size.width * anchor.x, y: size.height * anchor.y)
        }
        root.addSublayer(pose)
        pose.addSublayer(action)
        action.addSublayer(bob)

        canvasLayer.bounds = CGRect(origin: .zero, size: Self.canvas)
        canvasLayer.anchorPoint = .zero
        canvasLayer.position = .zero
        canvasLayer.transform = CATransform3DMakeScale(drawScale, drawScale, 1)
        bob.addSublayer(canvasLayer)
        crab.position = Self.crabOrigin
        canvasLayer.addSublayer(crab)

        buildStalks()
        buildLegs()
        buildShell()
        buildClaws()

        zzz.string = "z z"
        zzz.font = NSFont.monospacedSystemFont(ofSize: 18, weight: .semibold)
        zzz.fontSize = 18
        zzz.foregroundColor = DronePalette.cg(0x20343A, alpha: 0.75)
        zzz.contentsScale = screenScale
        zzz.bounds = CGRect(x: 0, y: 0, width: 60, height: 24)
        zzz.position = CGPoint(x: 140, y: 6)
        crab.addSublayer(zzz)
    }

    private func pivot(_ x: CGFloat, _ y: CGFloat) -> CALayer {
        let l = CALayer()
        l.bounds = .zero
        l.position = CGPoint(x: x, y: y)
        return l
    }

    private func shape(_ path: CGPath, fill: CGColor?, stroke: CGColor? = nil, width: CGFloat = 0) -> CAShapeLayer {
        let l = CAShapeLayer()
        l.path = path
        l.fillColor = fill
        l.strokeColor = stroke
        l.lineWidth = width
        l.lineCap = .round
        l.lineJoin = .round
        l.contentsScale = screenScale
        return l
    }

    private func line(_ points: [CGPoint]) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: points)
        return p
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2), transform: nil)
    }

    private func buildStalks() {
        for (side, baseX) in [(CGFloat(-1), CGFloat(70)), (1, 98)] {
            let stalk = pivot(baseX, 56)
            stalk.addSublayer(shape(line([.zero, CGPoint(x: side * 4, y: -26)]), fill: nil, stroke: CrabPalette.rim, width: 4.5))
            let c = CGPoint(x: side * 5, y: -32)

            let open = CALayer()
            open.bounds = .zero
            open.position = c
            open.addSublayer(shape(circle(.zero, 10), fill: CrabPalette.eye, stroke: CrabPalette.rim, width: 1.8))
            let pupil = CALayer()
            pupil.bounds = CGRect(x: 0, y: 0, width: 9, height: 9)
            let base = CGPoint(x: side * 1.5, y: 1)
            pupil.position = base
            pupil.addSublayer(shape(circle(CGPoint(x: 4.5, y: 4.5), 4.5), fill: CrabPalette.pupil))
            pupil.addSublayer(shape(circle(CGPoint(x: 3, y: 3), 1.4), fill: CrabPalette.eye))
            open.addSublayer(pupil)
            stalk.addSublayer(open)

            let closed = CALayer()
            closed.bounds = .zero
            closed.position = c
            closed.addSublayer(shape(circle(.zero, 10), fill: CrabPalette.shell, stroke: CrabPalette.rim, width: 1.8))
            let lid = CGMutablePath()
            lid.move(to: CGPoint(x: -6, y: 0))
            lid.addQuadCurve(to: CGPoint(x: 6, y: 0), control: CGPoint(x: 0, y: 6))
            closed.addSublayer(shape(lid, fill: nil, stroke: CrabPalette.ink, width: 2.4))
            stalk.addSublayer(closed)

            let squint = CALayer()
            squint.bounds = .zero
            squint.position = c
            squint.addSublayer(shape(circle(.zero, 10), fill: CrabPalette.shell, stroke: CrabPalette.rim, width: 1.8))
            squint.addSublayer(shape(line([CGPoint(x: -6, y: 3), CGPoint(x: 0, y: -3), CGPoint(x: 6, y: 3)]), fill: nil, stroke: CrabPalette.ink, width: 2.4))
            stalk.addSublayer(squint)

            crab.addSublayer(stalk)
            stalks.append(stalk)
            eyesOpen.append(open)
            eyesClosed.append(closed)
            eyesSquint.append(squint)
            pupils.append(pupil)
            pupilBase.append(base)
        }
    }

    private func buildLegs() {
        for side: CGFloat in [-1, 1] {
            for i in 0..<3 {
                let fi = CGFloat(i)
                let hip = pivot(84 + side * (30 + fi * 10), 84 + fi * 2)
                let knee = CGPoint(x: side * (14 + fi * 2), y: 4 - fi)
                let foot = CGPoint(x: side * (18 + fi * 4), y: 26 - fi * 2)
                hip.addSublayer(shape(line([.zero, knee, foot]), fill: nil, stroke: CrabPalette.rim, width: 4.5))
                crab.addSublayer(hip)
                legs.append((hip, i, side))
            }
        }
    }

    private func buildShell() {
        crab.addSublayer(shape(CGPath(ellipseIn: CGRect(x: 30, y: 46, width: 108, height: 50), transform: nil),
                               fill: CrabPalette.shell, stroke: CrabPalette.rim, width: 3))
        crab.addSublayer(shape(CGPath(ellipseIn: CGRect(x: 52, y: 52, width: 50, height: 13), transform: nil), fill: CrabPalette.shine))
        for (c, r) in [(CGPoint(x: 112, y: 60), CGFloat(3)), (CGPoint(x: 120, y: 66), 2), (CGPoint(x: 50, y: 70), 2.2)] {
            crab.addSublayer(shape(circle(c, r), fill: CrabPalette.shine))
        }
        mouth.path = line([CGPoint(x: 77, y: 80), CGPoint(x: 91, y: 80)])
        let happy = CGMutablePath()
        happy.move(to: CGPoint(x: 75, y: 77))
        happy.addQuadCurve(to: CGPoint(x: 93, y: 77), control: CGPoint(x: 84, y: 88))
        mouthHappy.path = happy
        for m in [mouth, mouthHappy] {
            m.fillColor = nil
            m.strokeColor = CrabPalette.ink
            m.lineWidth = 2.6
            m.lineCap = .round
            m.contentsScale = screenScale
            crab.addSublayer(m)
        }
    }

    private func buildClaws() {
        for (side, x, size) in [(CGFloat(1), CGFloat(38), CGFloat(1)), (-1, 130, 1.15)] {
            let shoulder = pivot(x, 74)
            shoulder.sublayerTransform = CATransform3DMakeScale(side * size, size, 1)
            let arm = pivot(0, 0)
            let path = [CGPoint.zero, CGPoint(x: -9, y: -6), CGPoint(x: -14, y: -18)]
            arm.addSublayer(shape(line(path), fill: nil, stroke: CrabPalette.rim, width: 8))
            arm.addSublayer(shape(line(path), fill: nil, stroke: CrabPalette.shell, width: 4.5))
            arm.addSublayer(shape(CGPath(ellipseIn: CGRect(x: -27, y: -36, width: 22, height: 18), transform: nil),
                                  fill: CrabPalette.shell, stroke: CrabPalette.rim, width: 2.4))

            let fixed = CGMutablePath()
            fixed.move(to: CGPoint(x: -10, y: -33))
            fixed.addQuadCurve(to: CGPoint(x: -13, y: -50), control: CGPoint(x: -4, y: -42))
            fixed.addQuadCurve(to: CGPoint(x: -19, y: -33), control: CGPoint(x: -17, y: -42))
            fixed.closeSubpath()
            arm.addSublayer(shape(fixed, fill: CrabPalette.shell, stroke: CrabPalette.rim, width: 2.2))

            let jaw = pivot(-21, -32)
            let moving = CGMutablePath()
            moving.move(to: CGPoint(x: 3, y: 0))
            moving.addQuadCurve(to: CGPoint(x: -6, y: -16), control: CGPoint(x: 3, y: -10))
            moving.addQuadCurve(to: CGPoint(x: -5, y: 2), control: CGPoint(x: -10, y: -6))
            moving.closeSubpath()
            jaw.addSublayer(shape(moving, fill: CrabPalette.shell, stroke: CrabPalette.rim, width: 2.2))
            arm.addSublayer(jaw)

            shoulder.addSublayer(arm)
            crab.addSublayer(shoulder)
            arms.append(arm)
            jaws.append(jaw)
        }
    }

    func apply(pose p: CrabPose) {
        guard p != currentPose else { return }
        currentPose = p
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for (i, open) in eyesOpen.enumerated() {
            open.isHidden = p.eyes != .open
            eyesClosed[i].isHidden = p.eyes != .closed
            eyesSquint[i].isHidden = p.eyes != .squint
        }
        mouth.isHidden = p.happyMouth
        mouthHappy.isHidden = !p.happyMouth
        zzz.isHidden = !p.zzz

        let armAngles: [Double], jawAngle: Double
        switch p.claws {
        case .rest: (armAngles, jawAngle) = ([0, 0], 10)
        case .wave: (armAngles, jawAngle) = ([0, 34], 20)
        case .clap: (armAngles, jawAngle) = ([30, 30], 0)
        case .folded: (armAngles, jawAngle) = ([-75, -75], 0)
        case .open: (armAngles, jawAngle) = ([25, 25], 40)
        }
        for (i, arm) in arms.enumerated() { arm.transform = rotation(armAngles[i]) }
        for jaw in jaws { jaw.transform = rotation(-jawAngle) }

        for leg in legs {
            let phase = Double((leg.index + (leg.side > 0 ? 1 : 0)) % 2)
            let animation: CAAnimation? = switch p.legs {
            case .still: nil
            case .walk: delayed(pingPong("transform.rotation.z", radians(-14), radians(14), 0.16), by: phase * 0.16)
            case .wiggle: delayed(pingPong("transform.rotation.z", radians(-24), radians(24), 0.09), by: phase * 0.09)
            }
            setLoop(leg.pivot, "legs", animation)
        }
        setLoop(bob, "bob", p.legs == .walk ? pingPong("transform.translation.y", 0, -2.5, 0.16)
                                            : pingPong("transform.translation.y", 0, -1.2, 1.8))
        for (i, open) in eyesOpen.enumerated() {
            setLoop(open, "blink", p.eyes == .open ? {
                let a = CAKeyframeAnimation(keyPath: "transform.scale.y")
                a.values = [1, 1, 0.1, 1]
                a.keyTimes = [0, 0.94, 0.97, 1]
                a.duration = 4.6 + Double(i) * 0.02
                return a
            }() : nil)
        }
        setLoop(arms[1], "wave", p.claws == .wave ? pingPong("transform.rotation.z", radians(14), radians(52), 0.28) : nil)
        for arm in arms {
            setLoop(arm, "clap", p.claws == .clap ? pingPong("transform.rotation.z", radians(5), radians(48), 0.2) : nil)
        }
        for jaw in jaws {
            setLoop(jaw, "snip", p.legs == .wiggle ? pingPong("transform.rotation.z", 0, radians(-40), 0.14) : nil)
        }
        setLoop(action, "sway", p.sway ? pingPong("transform.rotation.z", radians(-5), radians(5), 0.8) : nil)
        setLoop(zzz, "zzz", p.zzz ? {
            let move = CABasicAnimation(keyPath: "transform.translation")
            move.fromValue = NSValue(size: CGSize(width: -8, height: 0))
            move.toValue = NSValue(size: CGSize(width: 8, height: -24))
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            let g = CAAnimationGroup()
            g.animations = [move, fade]
            g.duration = 2.4
            return g
        }() : nil)

        CATransaction.commit()
    }

    func play(_ effect: CrabEffect) {
        switch effect {
        case .show:
            break
        case .hop:
            action.add(keyframes("transform.translation.y", [0, -16, 0, -5, 0], [0, 0.3, 0.6, 0.8, 1], 0.6), forKey: "hop")
        case .droop:
            for (i, stalk) in stalks.enumerated() {
                let side = i == 0 ? -1.0 : 1.0
                stalk.add(group([keyframes("transform.scale.y", [1, 0.6, 0.6, 1], [0, 0.2, 0.8, 1], 2),
                                 additive(keyframes("transform.rotation.z", [0, side * radians(-18), side * radians(-18), 0], [0, 0.2, 0.8, 1], 2))], 2),
                          forKey: "droop")
            }
        case .stretch:
            for arm in arms {
                arm.add(additive(keyframes("transform.rotation.z", [0, radians(70), radians(70), 0], [0, 0.35, 0.65, 1], 1.1)), forKey: "stretch")
            }
            bob.add(keyframes("transform.scale.y", [1, 1.1, 1.1, 1], [0, 0.35, 0.65, 1], 1.1), forKey: "stretch")
        case .land:
            pose.add(group([keyframes("transform.scale.y", [1, 0.75, 1.1, 0.96, 1], nil, 0.45),
                            keyframes("transform.scale.x", [1, 1.14, 0.94, 1.02, 1], nil, 0.45)], 0.45), forKey: "land")
        case .lookAround:
            for stalk in stalks {
                stalk.add(additive(keyframes("transform.rotation.z", [0, radians(-12), radians(-12), radians(12), radians(12), 0],
                                             [0, 0.15, 0.4, 0.55, 0.8, 1], 1.4)), forKey: "look")
            }
        case .bubbles(let count):
            for i in 0..<count { floatBubble(delay: Double(i) * 0.3) }
        }
    }

    func setPupils(_ offset: CGVector) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.15)
        for (i, pupil) in pupils.enumerated() {
            pupil.position = CGPoint(x: pupilBase[i].x + offset.dx, y: pupilBase[i].y - offset.dy)
        }
        CATransaction.commit()
    }

    private func floatBubble(delay: Double) {
        let r = CGFloat.random(in: 3...5)
        let bubble = shape(circle(CGPoint(x: r, y: r), r), fill: DronePalette.cg(0x9ED8F0, alpha: 0.3), stroke: CrabPalette.bubble, width: 1.4)
        bubble.bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2)
        let x = CGFloat.random(in: 80...98)
        bubble.position = CGPoint(x: x, y: 78)
        bubble.opacity = 0
        crab.addSublayer(bubble)
        let rise = keyframes("position.y", [78, -10], nil, 1.8)
        let drift = keyframes("position.x", [x, x + 6, x - 5, x + 3], nil, 1.8)
        let fade = keyframes("opacity", [0, 1, 1, 0], [0, 0.1, 0.7, 1], 1.8)
        let g = group([rise, drift, fade], 1.8)
        g.beginTime = CACurrentMediaTime() + delay
        g.fillMode = .backwards
        CATransaction.begin()
        CATransaction.setCompletionBlock { bubble.removeFromSuperlayer() }
        bubble.add(g, forKey: "float")
        CATransaction.commit()
    }

    private func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }

    private func rotation(_ degrees: Double) -> CATransform3D {
        CATransform3DMakeRotation(CGFloat(radians(degrees)), 0, 0, 1)
    }

    private func pingPong(_ keyPath: String, _ from: Double, _ to: Double, _ duration: Double) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: keyPath)
        a.fromValue = from
        a.toValue = to
        a.duration = duration
        a.autoreverses = true
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return a
    }

    private func delayed(_ animation: CAAnimation, by seconds: Double) -> CAAnimation {
        animation.timeOffset = seconds
        return animation
    }

    private func keyframes(_ keyPath: String, _ values: [Double], _ times: [NSNumber]?, _ duration: Double) -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: keyPath)
        a.values = values
        a.keyTimes = times
        a.duration = duration
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return a
    }

    private func additive(_ animation: CAPropertyAnimation) -> CAPropertyAnimation {
        animation.isAdditive = true
        return animation
    }

    private func group(_ animations: [CAAnimation], _ duration: Double) -> CAAnimationGroup {
        let g = CAAnimationGroup()
        g.animations = animations
        g.duration = duration
        return g
    }

    private func setLoop(_ layer: CALayer, _ key: String, _ animation: CAAnimation?) {
        guard let animation else {
            layer.removeAnimation(forKey: key)
            return
        }
        layer.removeAnimation(forKey: key)
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: key)
    }

    func renderImage(scale: CGFloat = 2) -> NSImage? {
        guard let root = layer else { return nil }
        let size = bounds.size
        guard let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        root.render(in: ctx)
        return ctx.makeImage().map { NSImage(cgImage: $0, size: size) }
    }
}

struct CrabEffectRequest: Equatable {
    let id: Int
    let effect: CrabEffect
}

struct CrabView: NSViewRepresentable {
    let state: CrabState
    var effect: CrabEffectRequest? = nil
    var pupils: CGVector = .zero
    var scale: CGFloat = CrabLayerView.scale

    func makeNSView(context: Context) -> CrabLayerView {
        let v = CrabLayerView(scale: scale)
        v.apply(pose: CrabPose.pose(for: state))
        return v
    }

    func updateNSView(_ view: CrabLayerView, context: Context) {
        view.apply(pose: CrabPose.pose(for: state))
        view.setPupils(pupils)
        if let effect, effect.id != context.coordinator.lastEffect {
            context.coordinator.lastEffect = effect.id
            view.play(effect.effect)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var lastEffect: Int?
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: CrabLayerView, context: Context) -> CGSize? {
        CGSize(width: CrabLayerView.canvas.width * scale, height: CrabLayerView.canvas.height * scale)
    }
}
