import AppKit
import QuartzCore
import SwiftUI
import DzhmilCore

enum CrabDrag { case began, moved, ended }

final class CrabLayerView: NSView {
    static let canvas = CrabSprite.Cell(col: 40, row: 36)
    static let spriteOrigin = CrabSprite.Cell(col: 6, row: 22)
    static let crabHeight: CGFloat = 56
    static let paperOrigin = CrabSprite.Cell(col: 22, row: -2)

    static var size: CGSize {
        CGSize(width: CGFloat(canvas.col) * CrabSprite.pixel, height: CGFloat(canvas.row) * CrabSprite.pixel)
    }
    static var feetY: CGFloat { CGFloat(canvas.row - spriteOrigin.row - CrabSprite.rows) * CrabSprite.pixel }
    static var crabRect: CGRect {
        CGRect(x: CGFloat(spriteOrigin.col) * CrabSprite.pixel, y: feetY,
               width: CGFloat(CrabSprite.columns) * CrabSprite.pixel, height: crabHeight)
    }
    static var eyesPoint: CGPoint {
        let row = spriteOrigin.row + CrabSprite.eyeOrigins[0].row + 1
        return CGPoint(x: size.width / 2, y: size.height - CGFloat(row) * CrabSprite.pixel)
    }

    static func feetY(for orientation: CrabPose.Orientation) -> CGFloat {
        orientation == .ceiling ? size.height - feetY : feetY
    }

    static func crabRect(for orientation: CrabPose.Orientation) -> CGRect {
        guard orientation == .ceiling else { return crabRect }
        var r = crabRect
        r.origin.y = size.height - crabRect.maxY
        return r
    }

    static func eyesPoint(for orientation: CrabPose.Orientation) -> CGPoint {
        orientation == .ceiling ? CGPoint(x: eyesPoint.x, y: size.height - eyesPoint.y) : eyesPoint
    }

    static func clawTip(right: Bool) -> CGPoint {
        let origin = CrabSprite.clawOrigin(right: right)
        let col = CGFloat(spriteOrigin.col + origin.col) + 3
        let row = CGFloat(spriteOrigin.row + origin.row)
        return CGPoint(x: col * CrabSprite.pixel, y: size.height - row * CrabSprite.pixel)
    }

    var onDrag: ((CrabDrag, CGPoint) -> Void)?
    var onClick: ((Int) -> Void)?

    private let canvasLayer = CALayer()
    private let action = CALayer()
    private let crab = CALayer()
    private let legs = CALayer()
    private let shell = CALayer()
    private let paper = CALayer()
    private let flash = CALayer()
    private var claws: [CALayer] = []
    private var eyes: [CALayer] = []
    private var eyesOpen: [CALayer] = []
    private var eyesSquint: [CALayer] = []
    private var eyesClosed: [CALayer] = []
    private var eyesWide: [CALayer] = []
    private let zzz = CALayer()
    private var tracked: [CrabSprite.Cell] = [CrabSprite.pupil(looking: .zero, leftEye: true), CrabSprite.pupil(looking: .zero, leftEye: false)]
    private var images: [CrabSprite.Grid: CGImage] = [:]
    private var palette = CrabSprite.palette
    private var currentPose: CrabPose?
    private var pointingSide: Int?
    private var stretch = 0
    private var downAt: CGPoint?
    private var dragging = false
    private let zoom: CGFloat

    var look = CrabLook() {
        didSet {
            guard look != oldValue else { return }
            palette = CrabSprite.palette(for: look)
            images.removeAll()
            refresh()
        }
    }

    init(scale: CGFloat = 1, look: CrabLook = CrabLook()) {
        zoom = scale
        self.look = look
        palette = CrabSprite.palette(for: look)
        super.init(frame: CGRect(origin: .zero, size: CGSize(width: Self.size.width * scale, height: Self.size.height * scale)))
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
        if dragging {
            onDrag?(.ended, NSEvent.mouseLocation)
        } else if downAt != nil {
            onClick?(event.clickCount)
        }
        dragging = false
        downAt = nil
    }

    private func build() {
        guard let root = layer else { return }
        canvasLayer.bounds = CGRect(x: 0, y: 0, width: Self.canvas.col, height: Self.canvas.row)
        canvasLayer.anchorPoint = .zero
        canvasLayer.position = .zero
        silence(canvasLayer)
        setOrientation(.ground)
        root.addSublayer(canvasLayer)
        for l in [action, crab] {
            l.bounds = .zero
            l.anchorPoint = .zero
            silence(l)
        }
        crab.position = point(Self.spriteOrigin)
        canvasLayer.addSublayer(action)
        action.addSublayer(crab)

        place(legs, CrabSprite.legs(0), at: CrabSprite.legsOrigin)
        place(shell, CrabSprite.shell(happy: false), at: CrabSprite.shellOrigin)
        for origin in CrabSprite.eyeOrigins {
            let eye = CALayer()
            eye.bounds = .zero
            eye.anchorPoint = .zero
            eye.position = point(origin)
            silence(eye)
            crab.addSublayer(eye)
            eyes.append(eye)
            let open = CALayer(), squint = CALayer(), closed = CALayer(), wide = CALayer()
            for (l, frame) in [(open, CrabSprite.Eye.open(pupil: CrabSprite.Cell(col: 0, row: 1))), (squint, .squint), (closed, .closed)] {
                place(l, CrabSprite.eye(frame), at: CrabSprite.Cell(col: 0, row: 0), in: eye)
            }
            place(wide, CrabSprite.eye(.wide(pupil: CrabSprite.Cell(col: 0, row: 1))), at: CrabSprite.Cell(col: 0, row: -1), in: eye)
            wide.opacity = 0
            eyesOpen.append(open)
            eyesSquint.append(squint)
            eyesClosed.append(closed)
            eyesWide.append(wide)
        }
        for right in [false, true] {
            let claw = CALayer()
            place(claw, CrabSprite.claw(.rest, right: right), at: CrabSprite.clawOrigin(right: right))
            claws.append(claw)
        }
        place(paper, CrabSprite.paper, at: Self.paperOrigin)
        paper.isHidden = true
        place(zzz, CrabSprite.zzz, at: CrabSprite.Cell(col: 21, row: -3))
        zzz.opacity = 0.8
        flash.anchorPoint = .zero
        flash.bounds = canvasLayer.bounds
        flash.position = .zero
        flash.backgroundColor = NSColor.white.cgColor
        flash.opacity = 0
        silence(flash)
        canvasLayer.addSublayer(flash)
        updateEyes()
    }

    private func point(_ cell: CrabSprite.Cell) -> CGPoint {
        CGPoint(x: cell.col, y: cell.row)
    }

    private func silence(_ layer: CALayer) {
        layer.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull(), "opacity": NSNull(),
                         "hidden": NSNull(), "transform": NSNull(), "sublayers": NSNull()]
    }

    private func place(_ layer: CALayer, _ grid: CrabSprite.Grid, at origin: CrabSprite.Cell, in parent: CALayer? = nil) {
        layer.anchorPoint = .zero
        layer.bounds = CGRect(x: 0, y: 0, width: grid.first?.count ?? 0, height: grid.count)
        layer.position = point(origin)
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .nearest
        layer.contents = image(grid)
        silence(layer)
        (parent ?? crab).addSublayer(layer)
    }

    private func setContents(_ layer: CALayer, _ grid: CrabSprite.Grid) {
        layer.bounds = CGRect(x: 0, y: 0, width: grid.first?.count ?? 0, height: grid.count)
        layer.contents = image(grid)
    }

    private func image(_ grid: CrabSprite.Grid) -> CGImage? {
        if let cached = images[grid] { return cached }
        let width = grid.first?.count ?? 0, height = grid.count
        guard width > 0, let provider = CGDataProvider(data: Data(CrabSprite.rgba(grid, palette: palette)) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        images[grid] = image
        return image
    }

    private func claw(_ frame: CrabSprite.Claw, _ index: Int) -> CGImage? {
        image(CrabSprite.claw(frame, right: index == 1))
    }

    private func setOrientation(_ orientation: CrabPose.Orientation) {
        let k = CrabSprite.pixel * zoom
        if orientation == .ceiling {
            canvasLayer.transform = CATransform3DMakeScale(k, -k, 1)
            canvasLayer.position = CGPoint(x: 0, y: Self.size.height * zoom)
        } else {
            canvasLayer.transform = CATransform3DMakeScale(k, k, 1)
            canvasLayer.position = .zero
        }
    }

    func setPointing(side: Int?) {
        guard side != pointingSide else { return }
        pointingSide = side
        refresh()
    }

    private func refresh() {
        guard let pose = currentPose else { return }
        currentPose = nil
        apply(pose: pose)
    }

    func apply(pose p: CrabPose) {
        guard p != currentPose else { return }
        currentPose = p
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        setOrientation(p.orientation)
        shell.contents = image(CrabSprite.shell(happy: p.happyMouth))
        setLoop(shell, "talk", p.talking
                ? discrete("contents", [image(CrabSprite.shell(happy: false, open: true)) as Any, image(CrabSprite.shell(happy: false)) as Any], 0.32) : nil)

        stretch = p.stalksUp ? 1 : 0
        for (i, eye) in eyes.enumerated() {
            eye.position = CGPoint(x: CrabSprite.eyeOrigins[i].col, y: CrabSprite.eyeOrigins[i].row - stretch + (p.droopy ? 1 : 0))
            setContents(eyesSquint[i], CrabSprite.eye(.squint, stretch: stretch))
            setContents(eyesClosed[i], CrabSprite.eye(.closed, stretch: stretch))
            eyesOpen[i].isHidden = p.eyes != .open
            eyesSquint[i].isHidden = p.eyes != .squint
            eyesClosed[i].isHidden = p.eyes == .squint
            eyesClosed[i].opacity = p.eyes == .closed ? 1 : 0
            setLoop(eyesOpen[i], "blink", p.eyes == .open ? blink(closed: false) : nil)
            setLoop(eyesClosed[i], "blink", p.eyes == .open ? blink(closed: true) : nil)
        }
        updateEyes()

        var frames: [CrabSprite.Claw] = switch p.claws {
        case .rest, .clap, .tap: [.rest, .rest]
        case .wave: [.rest, .raised]
        case .folded: [.folded, .folded]
        case .open: [.open, .open]
        case .half: [.half, .half]
        case .hold: [.raisedOpen, .raisedOpen]
        }
        if let side = pointingSide { frames[side] = .raised }
        for (i, layer) in claws.enumerated() {
            layer.contents = claw(frames[i], i)
            let clap: CAAnimation? = p.claws == .clap
                ? group([discrete("contents", [claw(.closed, i) as Any, claw(.rest, i) as Any], 0.4),
                         discrete("transform.translation.x", [i == 0 ? 2 : -2, 0], 0.4)], 0.4)
                : nil
            setLoop(layer, "clap", clap)
            setLoop(layer, "snip", p.claws == .open && p.legs == .wiggle
                    ? discrete("contents", [claw(.open, i) as Any, claw(.closed, i) as Any], 0.28) : nil)
        }
        setLoop(claws[1], "wave", p.claws == .wave && pointingSide == nil
                ? discrete("contents", [claw(.raised, 1) as Any, claw(.raisedOpen, 1) as Any], 0.5) : nil)
        setLoop(claws[1], "tap", p.claws == .tap && pointingSide == nil
                ? discrete("contents", [claw(.open, 1) as Any, claw(.closed, 1) as Any], 2.0 / 3) : nil)
        paper.isHidden = !p.paper

        legs.contents = image(CrabSprite.legs(0, spread: p.legs == .spread))
        let legFrames = [image(CrabSprite.legs(0)) as Any, image(CrabSprite.legs(1)) as Any]
        let walk: CAAnimation? = switch p.legs {
        case .still, .spread: nil
        case .walk: discrete("contents", legFrames, 0.25)
        case .wiggle: discrete("contents", legFrames, 2.0 / 12)
        }
        setLoop(legs, "legs", walk)

        setLoop(action, "sway", p.sway ? discrete("transform.translation.x", [-1, 0, 1, 0], 1.6) : nil)
        zzz.isHidden = !p.zzz
        setLoop(zzz, "zzz", p.zzz ? group([discrete("transform.translation.x", [0, 1, 1, 2, 2, 3], 2.4),
                                           discrete("transform.translation.y", [0, -1, -2, -3, -4, -5], 2.4),
                                           discrete("opacity", [0.8, 0.8, 0.8, 0.8, 0.5, 0.25], 2.4)], 2.4) : nil)
        CATransaction.commit()
    }

    func play(_ effect: CrabEffect) {
        switch effect {
        case .show:
            break
        case .hop:
            action.add(discrete("transform.translation.y", [-2, -4, -5, -4, -2, 0, -1, 0], 0.6), forKey: "hop")
        case .droop:
            for eye in eyes { eye.add(discrete("transform.translation.y", [1], 2), forKey: "droop") }
        case .stretch:
            for i in claws.indices {
                claws[i].add(discrete("contents", [claw(.raised, i) as Any, claw(.raisedOpen, i) as Any, claw(.raised, i) as Any], 1.1),
                             forKey: "stretch")
            }
        case .land:
            action.add(discrete("transform.translation.y", [1, -2, -1, 0], 0.45), forKey: "land")
        case .lookAround:
            for eye in eyes {
                eye.add(discrete("transform.translation.x", [-1, 0, 1, 0], 1.4, times: [0, 0.35, 0.5, 0.85, 1]), forKey: "look")
            }
        case .bubbles(let count):
            for i in 0..<count { floatBubble(delay: Double(i) * 0.3) }
        case .smile:
            shell.add(discrete("contents", [image(CrabSprite.shell(happy: true)) as Any], 1.2), forKey: "smile")
        case .fastSway:
            action.add(discrete("transform.translation.x", [-1, 1, -1, 1, -1, 1, -1, 1, 0], 1.2), forKey: "fastSway")
        case .sway:
            action.add(discrete("transform.translation.x", [-1, 0, 1, 0], 1.6), forKey: "tilt")
        case .wideEyes:
            for (i, wide) in eyesWide.enumerated() {
                wide.contents = image(CrabSprite.eye(.wide(pupil: tracked[i])))
                wide.add(discrete("opacity", [1], 0.8), forKey: "wide")
                eyesOpen[i].add(discrete("opacity", [0], 0.8), forKey: "wide")
            }
        case .jumpBack:
            action.add(group([discrete("transform.translation.x", [-1, -2, -3, -3, -2, -1, 0], 0.6),
                              discrete("transform.translation.y", [-2, -3, -3, -2, -1, 0, 0], 0.6)], 0.6), forKey: "jumpBack")
        case .tapClaw:
            claws[1].add(discrete("contents", [claw(.open, 1) as Any, claw(.closed, 1) as Any, claw(.open, 1) as Any, claw(.closed, 1) as Any], 1.4),
                         forKey: "tapOnce")
        case .yawn:
            shell.add(discrete("contents", [image(CrabSprite.shell(happy: false, open: true)) as Any], 1.2), forKey: "yawn")
        case .doubleSnip:
            for i in claws.indices {
                claws[i].add(discrete("contents", [claw(.open, i) as Any, claw(.closed, i) as Any, claw(.open, i) as Any, claw(.closed, i) as Any], 0.5),
                             forKey: "snipTwice")
            }
        }
    }

    func playFlash() {
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [0.9, 0]
        a.duration = 0.25
        flash.add(a, forKey: "flash")
        play(.doubleSnip)
    }

    func setPupils(_ offset: CGVector) {
        let next = [CrabSprite.pupil(looking: offset, leftEye: true), CrabSprite.pupil(looking: offset, leftEye: false)]
        guard next != tracked else { return }
        tracked = next
        updateEyes()
    }

    private func updateEyes() {
        let up = currentPose?.pupilsUp == true
        for (i, open) in eyesOpen.enumerated() {
            var cell = tracked[i]
            if up { cell.row = 0 }
            setContents(open, CrabSprite.eye(.open(pupil: cell), stretch: stretch))
        }
    }

    private func blink(closed: Bool) -> CAKeyframeAnimation {
        let shut: [Double] = [3.4, 3.52, 7.9, 8.02, 13.38, 13.5]
        let values: [Double] = closed ? [0, 1, 0, 1, 0, 1] : [1, 0, 1, 0, 1, 0]
        return discrete("opacity", values, 13.5, times: ([0] + shut).map { NSNumber(value: $0 / 13.5) })
    }

    private func floatBubble(delay: Double) {
        let bubble = CALayer()
        place(bubble, CrabSprite.bubble, at: CrabSprite.Cell(col: Int.random(in: 11...14), row: 6))
        bubble.opacity = 0
        let steps = 12
        let rise = discrete("transform.translation.y", (0..<steps).map { -Double($0) }, 1.8)
        let drift = discrete("transform.translation.x", (0..<steps).map { [0.0, 1, 1, 0, -1, -1][$0 % 6] }, 1.8)
        let fade = discrete("opacity", (0..<steps).map { $0 < steps - 2 ? 1.0 : 0.5 }, 1.8)
        let g = group([rise, drift, fade], 1.8)
        g.beginTime = CACurrentMediaTime() + delay
        CATransaction.begin()
        CATransaction.setCompletionBlock { bubble.removeFromSuperlayer() }
        bubble.add(g, forKey: "float")
        CATransaction.commit()
    }

    private func discrete(_ keyPath: String, _ values: [Any], _ duration: Double, times: [NSNumber]? = nil) -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: keyPath)
        a.calculationMode = .discrete
        a.values = values
        a.keyTimes = times ?? (0...values.count).map { NSNumber(value: Double($0) / Double(values.count)) }
        a.duration = duration
        return a
    }

    private func group(_ animations: [CAAnimation], _ duration: Double) -> CAAnimationGroup {
        let g = CAAnimationGroup()
        g.animations = animations
        g.duration = duration
        return g
    }

    private func setLoop(_ layer: CALayer, _ key: String, _ animation: CAAnimation?) {
        layer.removeAnimation(forKey: key)
        guard let animation else { return }
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: key)
    }

    func renderImage(scale: CGFloat = 2) -> NSImage? {
        guard let root = layer else { return nil }
        let size = bounds.size
        guard let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .none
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
    let pose: CrabPose
    var effect: CrabEffectRequest? = nil
    var pupils: CGVector = .zero
    var scale: CGFloat = 1
    var look = CrabLook()

    init(state: CrabState, effect: CrabEffectRequest? = nil, pupils: CGVector = .zero, scale: CGFloat = 1, look: CrabLook = CrabLook()) {
        self.init(pose: CrabPose.pose(for: state), effect: effect, pupils: pupils, scale: scale, look: look)
    }

    init(pose: CrabPose, effect: CrabEffectRequest? = nil, pupils: CGVector = .zero, scale: CGFloat = 1, look: CrabLook = CrabLook()) {
        self.pose = pose
        self.effect = effect
        self.pupils = pupils
        self.scale = scale
        self.look = look
    }

    func makeNSView(context: Context) -> CrabLayerView {
        let v = CrabLayerView(scale: scale, look: look)
        v.apply(pose: pose)
        return v
    }

    func updateNSView(_ view: CrabLayerView, context: Context) {
        view.look = look
        view.apply(pose: pose)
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
        CGSize(width: CrabLayerView.size.width * scale, height: CrabLayerView.size.height * scale)
    }
}
