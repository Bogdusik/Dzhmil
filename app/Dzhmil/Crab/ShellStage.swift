import AppKit
import QuartzCore
import DzhmilCore

@MainActor
final class ShellStage: NSObject {
    private static let tuckFrame: Double = 0.14
    private static let trailSeconds: Double = 0.3
    private static let ballCenter = CGPoint(x: 14, y: 8)

    var onFinished: (() -> Void)?
    private(set) var isActive = false

    private let sound = CrabStepSound()
    private var panel: NSPanel?
    private let root = CALayer()
    private let body = CALayer()
    private let ball = CALayer()
    private let trail = CAShapeLayer()
    private var points: [(time: Double, point: CGPoint)] = []
    private var bounce: ShellBounce?
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var sequence: Task<Void, Never>?
    private var palette = CrabSprite.palette
    private var tuck: [CGImage] = []
    private var spin: [CGImage] = []
    private var feet = CGPoint.zero
    private var origin = CGPoint.zero
    private var ticks = 0
    private var lastFrame = -1

    var ballCenter: CGPoint? {
        bounce.map { CGPoint(x: $0.position.x + origin.x, y: $0.position.y + origin.y) }
    }

    func start(atFeet feetPoint: CGPoint, look: CrabLook, soundOn: Bool) {
        guard !isActive, let screen = NSScreen.screens.first(where: { $0.frame.contains(feetPoint) }) ?? NSScreen.main else { return }
        isActive = true
        let panel = self.panel ?? makePanel()
        panel.setFrame(screen.frame, display: false)
        origin = screen.frame.origin
        feet = CGPoint(x: feetPoint.x - origin.x, y: feetPoint.y - origin.y)
        palette = CrabSprite.palette(for: look)
        tuck = (0..<3).compactMap { image(CrabSprite.shellTuck($0)) }
        spin = (0..<4).compactMap { image(CrabSprite.shellSpin($0)) }

        let k = CrabSprite.pixel
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.frame = CGRect(origin: .zero, size: screen.frame.size)
        body.bounds = CGRect(x: 0, y: 0, width: CGFloat(CrabSprite.columns) * k, height: CGFloat(CrabSprite.rows) * k)
        body.anchorPoint = CGPoint(x: 0.5, y: 0)
        body.position = feet
        body.contents = tuck.first
        body.isHidden = false
        ball.isHidden = true
        trail.path = nil
        trail.strokeColor = DronePalette.cg(look.shell, alpha: 0.3)
        points = []
        CATransaction.commit()
        panel.orderFrontRegardless()

        sound.enabled = soundOn
        sequence = Task { [weak self] in
            for frame in 1..<3 {
                try? await Task.sleep(for: .seconds(Self.tuckFrame))
                guard !Task.isCancelled else { return }
                self?.showTuck(frame)
            }
            try? await Task.sleep(for: .seconds(Self.tuckFrame))
            guard !Task.isCancelled else { return }
            self?.roll(on: screen.visibleFrame)
        }
    }

    func returnHome() {
        guard isActive else { return }
        if bounce == nil { abort() } else { bounce?.comeHome() }
    }

    func abort() {
        guard isActive else { return }
        finish()
    }

    private var home: CGPoint {
        let k = CrabSprite.pixel
        let top = feet.y + CGFloat(CrabSprite.rows) * k
        return CGPoint(x: feet.x - CGFloat(CrabSprite.columns) * k / 2 + Self.ballCenter.x * k, y: top - Self.ballCenter.y * k)
    }

    private func showTuck(_ frame: Int) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body.contents = tuck[frame]
        CATransaction.commit()
    }

    private func roll(on visible: CGRect) {
        guard let view = panel?.contentView else { return }
        let k = CrabSprite.pixel
        let radius = 5 * k
        let local = visible.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: radius, dy: radius)
        bounce = ShellBounce(home: home, bounds: local, angle: .random(in: 0.3...(.pi - 0.3)))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body.isHidden = true
        ball.bounds = CGRect(x: 0, y: 0, width: 10 * k, height: 10 * k)
        ball.position = home
        ball.contents = spin.first
        ball.isHidden = false
        CATransaction.commit()
        ticks = 0
        lastFrame = -1
        lastTimestamp = nil
        let link = view.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard var bounce else { return }
        let now = link.timestamp
        let dt = lastTimestamp.map { now - $0 } ?? 1.0 / 60
        lastTimestamp = now
        let before = bounce.velocity
        bounce.step(dt: dt)
        self.bounce = bounce
        if bounce.phase == .bouncing, before.dx.sign != bounce.velocity.dx.sign || before.dy.sign != bounce.velocity.dy.sign {
            sound.step()
        }

        points.append((now, bounce.position))
        points.removeAll { now - $0.time > Self.trailSeconds }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ball.position = CGPoint(x: bounce.position.x.rounded(), y: bounce.position.y.rounded())
        if bounce.spinFrame != lastFrame, bounce.spinFrame < spin.count {
            lastFrame = bounce.spinFrame
            ball.contents = spin[lastFrame]
        }
        let path = CGMutablePath()
        if points.count > 1 { path.addLines(between: points.map(\.point)) }
        trail.path = path
        CATransaction.commit()

        ticks += 1
        if ticks % 60 == 0, ScreenEnvironment.isFrontmostFullscreen() {
            abort()
            return
        }
        if bounce.phase == .home { unfold() }
    }

    private func unfold() {
        link?.invalidate()
        link = nil
        bounce = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trail.path = nil
        ball.isHidden = true
        body.contents = tuck.last
        body.isHidden = false
        CATransaction.commit()
        sound.step()
        sequence = Task { [weak self] in
            for frame in [1, 0] {
                try? await Task.sleep(for: .seconds(Self.tuckFrame))
                guard !Task.isCancelled else { return }
                self?.showTuck(frame)
            }
            try? await Task.sleep(for: .seconds(Self.tuckFrame))
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func finish() {
        sequence?.cancel()
        sequence = nil
        link?.invalidate()
        link = nil
        bounce = nil
        sound.enabled = false
        panel?.orderOut(nil)
        isActive = false
        onFinished?()
    }

    private func image(_ grid: CrabSprite.Grid) -> CGImage? {
        let width = grid.first?.count ?? 0, height = grid.count
        guard width > 0, let provider = CGDataProvider(data: Data(CrabSprite.rgba(grid, palette: palette)) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        ScreenPrivacy.apply(to: p)
        let view = NSView()
        view.layer = root
        view.wantsLayer = true
        p.contentView = view

        trail.fillColor = nil
        trail.lineWidth = 12
        trail.lineCap = .round
        trail.lineJoin = .round
        root.addSublayer(trail)
        for layer in [body, ball] {
            layer.magnificationFilter = .nearest
            layer.minificationFilter = .nearest
            layer.actions = ["contents": NSNull(), "position": NSNull(), "hidden": NSNull()]
            root.addSublayer(layer)
        }
        panel = p
        return p
    }
}
