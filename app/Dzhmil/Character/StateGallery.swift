#if DEBUG
import SwiftUI
import AppKit
import DzhmilCore

struct StateGalleryView: View {
    @State private var state: DroneState = .hover
    @State private var bank: Double = 0
    @State private var bubble: Bubble?
    @State private var speaker = Speaker()
    @State private var gesture: GestureRequest?
    @State private var eyeX: Double = 0
    @State private var eyeY: Double = 0
    @State private var character = 0

    static let gestures: [(String, DroneGesture)] = [
        ("Look around", .idle(.lookAround)), ("Tilt", .idle(.tilt)), ("Hop", .idle(.hop)), ("Yawn", .idle(.yawn)),
        ("Barrel roll", .idle(.barrelRoll)), ("Wiggle", .wiggle), ("Startle", .startle), ("Flash", .cameraFlash), ("Steady", .steady(fromLeft: true)),
        ("happy", .emotion(.happy)), ("laugh", .emotion(.laugh)), ("surprised", .emotion(.surprised)),
        ("thinking", .emotion(.thinking)), ("sad", .emotion(.sad)), ("Heart", .heart),
    ]

    static let samples: [(String, Bubble)] = [
        ("Text", .text("Hi! How's it going? Battery at 87%, all good.")),
        ("Question", .question("You've been at the computer for two hours. Time for a break?")),
        ("Confirm", .confirm(ConfirmationRequest(question: "Run this command in Terminal?", detail: "ls -la ~/Desktop/PROJECTS | head -20"))),
        ("Input", .input),
        ("Key", .onboardingKey(Onboarding.greeting(.english))),
        ("Update", .update("Version 0.4.0 of me is out. Update me?")),
    ]

    var body: some View {
        VStack(spacing: 18) {
            Picker("Character", selection: $character) {
                Text("Dzhmil").tag(0)
                Text("Krabik").tag(1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if character == 0 { droneGallery } else { CrabGalleryView() }
        }
        .padding(24)
        .frame(width: 560)
    }

    private var droneGallery: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                if let bubble { BubbleView(bubble: bubble, onAnswer: { _ in self.bubble = nil }, onSubmit: { _ in self.bubble = nil }, onReply: { self.bubble = nil }, onLater: { self.bubble = nil }, onCancel: { self.bubble = nil }) }
                DroneView(state: state, bankDegrees: bank, gesture: gesture, eyeOffset: CGVector(dx: eyeX, dy: eyeY))
            }
            .frame(width: 340, height: 320, alignment: .bottom)
            .background(LinearGradient(colors: [Color(hex: 0xCFE7F2), Color(hex: 0xE9F4EC)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 14))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                ForEach(DroneState.allCases, id: \.self) { s in
                    Button(s.rawValue) { state = s }
                        .buttonStyle(.bordered)
                        .tint(s == state ? .accentColor : .gray)
                }
            }
            HStack {
                Text("Bank")
                Slider(value: $bank, in: -14...14)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                ForEach(Self.gestures, id: \.0) { item in
                    Button(item.0) { gesture = GestureRequest(id: (gesture?.id ?? 0) + 1, gesture: item.1) }
                }
            }
            .buttonStyle(.bordered)
            HStack {
                Text("Eyes")
                Slider(value: $eyeX, in: -3...3)
                Slider(value: $eyeY, in: -2...2)
            }
            HStack {
                ForEach(Self.samples, id: \.0) { item in
                    Button(item.0) { bubble = item.1 }
                }
                Button("No bubble") { bubble = nil }
            }
            .buttonStyle(.bordered)
            HStack {
                Button("Speak") { speaker.enqueue("Hi! I'm Dzhmil, your little drone. How are you?") }
            }
            .buttonStyle(.bordered)
        }
    }
}

struct CrabGalleryView: View {
    @State private var pose = CrabPose.pose(for: .idle)
    @State private var effect: CrabEffectRequest?
    @State private var pupilX: Double = 0
    @State private var pupilY: Double = 0

    static let states: [(String, CrabState)] = [
        ("idle", .idle), ("walking", .walking(to: 0)), ("waving", .waving), ("clapping", .clapping), ("watching", .watching),
        ("sleeping", .sleeping), ("petted", .petted), ("carried", .carried), ("falling", .falling),
    ]

    static var poses: [(String, CrabPose)] {
        var list = states.map { ($0.0, CrabPose.pose(for: $0.1)) }
        list += DroneState.allCases.map { ("assistant-\($0.rawValue)", CrabPose.pose(for: $0)) }
        var ceiling = CrabPose.pose(for: .idle)
        ceiling.orientation = .ceiling
        var paper = CrabPose.pose(for: .hover)
        paper.paper = true
        list += [("perch-ground", CrabPose.pose(for: .idle)), ("perch-window", CrabPose.pose(for: .idle)), ("perch-ceiling", ceiling),
                 ("perch-glass", CrabPose.pose(for: .clinging)), ("jumping", CrabPose.pose(for: .jumping)),
                 ("holding-bubble", CrabPose.pose(for: .hover, holdingBubble: true)), ("paper", paper)]
        return list
    }

    static var effects: [(String, [CrabEffect])] {
        [("Hop", [.hop]), ("Droop", [.droop]), ("Stretch", [.stretch]), ("Bubbles", [.bubbles(3)]), ("Land", [.land]),
         ("Look around", [.lookAround]), ("Startle", CrabReaction.startle), ("Screenshot", CrabReaction.screenshot)]
            + Emotion.allCases.map { ("\($0.rawValue)".capitalized, CrabReaction.effects(for: $0)) }
            + IdleGesture.allCases.map { ("\($0)", CrabReaction.effects(for: $0)) }
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color(hex: 0xCFE7F2), Color(hex: 0xF6E7C8)], startPoint: .top, endPoint: .bottom)
                Rectangle().fill(Color(hex: 0xE2C994)).frame(height: 26)
                CrabView(pose: pose, effect: effect, pupils: CGVector(dx: pupilX, dy: pupilY), scale: 2)
                    .padding(.bottom, 26 - CrabLayerView.feetY * 2)
            }
            .frame(width: 340, height: 300)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                    ForEach(Self.poses, id: \.0) { item in
                        Button(item.0) { pose = item.1 }
                            .buttonStyle(.bordered)
                            .tint(item.1 == pose ? .accentColor : .gray)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                    ForEach(Self.effects, id: \.0) { item in
                        Button(item.0) {
                            for e in item.1 { effect = CrabEffectRequest(id: (effect?.id ?? 0) + 1, effect: e) }
                        }
                    }
                }
                .buttonStyle(.bordered)
                HStack(spacing: 10) {
                    ForEach(0..<7, id: \.self) { i in
                        if let image = StateGallery.shellFrame(i) { Image(nsImage: image).interpolation(.none) }
                    }
                }
            }
            .frame(height: 300)
            HStack {
                Text("Eyes")
                Slider(value: $pupilX, in: -3...3)
                Slider(value: $pupilY, in: -2...2)
            }
        }
    }
}

extension CrabLayerView {
    func freezeAnimations(at fraction: Double) {
        func freeze(_ layer: CALayer) {
            for key in layer.animationKeys() ?? [] {
                guard let animation = layer.animation(forKey: key) else { continue }
                let parts = (animation as? CAAnimationGroup)?.animations ?? [animation]
                for case let a as CAKeyframeAnimation in parts {
                    guard let values = a.values, !values.isEmpty, let path = a.keyPath else { continue }
                    layer.setValue(values[min(values.count - 1, Int(fraction * Double(values.count)))], forKeyPath: path)
                }
                layer.removeAnimation(forKey: key)
            }
            for sub in layer.sublayers ?? [] { freeze(sub) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let layer { freeze(layer) }
        CATransaction.commit()
    }
}

@MainActor
enum StateGallery {
    static func renderAll(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for s in DroneState.allCases {
            let view = DroneLayerView(width: 200)
            view.apply(state: s)
            view.setBank(s == .flying ? 10 : 0)
            if let img = view.renderImage(), let tiff = img.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: directory.appendingPathComponent("\(s.rawValue).png"))
            }
        }
        let looking = DroneLayerView(width: 200)
        looking.apply(state: .hover)
        looking.setEyeOffset(CGVector(dx: 3, dy: 2))
        if let img = looking.renderImage(), let tiff = img.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: directory.appendingPathComponent("eyes-up-right.png"))
        }
        for (name, pose) in CrabGalleryView.poses {
            let crab = CrabLayerView(scale: 2)
            crab.apply(pose: pose)
            if name == "perch-glass" { crab.setPointing(side: 1) }
            write(crab.renderImage(), to: directory.appendingPathComponent("crab-\(name).png"))
        }
        let crabLooking = CrabLayerView(scale: 2)
        crabLooking.setPupils(CGVector(dx: 3, dy: 2))
        write(crabLooking.renderImage(), to: directory.appendingPathComponent("crab-eyes-up-right.png"))
        let reactions: [(String, [CrabEffect], Double)] = Emotion.allCases.map { ("emotion-\($0.rawValue)", CrabReaction.effects(for: $0), 0.4) }
            + IdleGesture.allCases.map { ("idle-\($0)", CrabReaction.effects(for: $0), 0.0) }
            + [("startle", CrabReaction.startle, 0.4), ("screenshot", CrabReaction.screenshot, 0.4)]
        for (name, effects, fraction) in reactions {
            let crab = CrabLayerView(scale: 2)
            for e in effects { crab.play(e) }
            crab.freezeAnimations(at: fraction)
            write(crab.renderImage(), to: directory.appendingPathComponent("crab-\(name).png"))
        }
        let colored = CrabLayerView(scale: 2, look: CrabLook(shell: 0xFF6B5E, claws: 0xFFC21A, legs: 0x2FA8FF))
        write(colored.renderImage(), to: directory.appendingPathComponent("crab-look-custom.png"))
        for i in 0..<7 {
            write(shellFrame(i, scale: 6), to: directory.appendingPathComponent(i < 3 ? "shell-tuck-\(i).png" : "shell-spin-\(i - 3).png"))
        }
        let icon = MenuBarController.icon()
        if let tiff = icon.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: directory.appendingPathComponent("menu-icon.png"))
        }
        for (i, item) in StateGalleryView.samples.enumerated() {
            let r = ImageRenderer(content: BubbleView(bubble: item.1).padding(12).background(Color(hex: 0xE9F4EC)))
            r.scale = 2
            if let img = r.nsImage, let tiff = img.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: directory.appendingPathComponent("bubble-\(i).png"))
            }
        }
        let crabBubbles: [(String, BubbleTailAnchor)] = [("crab-bubble-above", .init(edge: .bottom, x: 60)),
                                                         ("crab-bubble-below", .init(edge: .top, x: 200)),
                                                         ("crab-bubble-below-clamped", .init(edge: .top, x: 4))]
        for (name, anchor) in crabBubbles {
            let view = BubbleView(bubble: .question("Hanging in there. Need a hand?"))
                .environment(\.bubbleTail, anchor)
                .padding(.horizontal, 12)
                .coordinateSpace(name: BubbleTailAnchor.space)
                .padding(.vertical, 12)
                .background(Color(hex: 0xE9F4EC))
            let r = ImageRenderer(content: view)
            r.scale = 2
            if let img = r.nsImage, let tiff = img.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: directory.appendingPathComponent("\(name).png"))
            }
        }
    }

    static func shellFrame(_ i: Int, scale: CGFloat = 3, look: CrabLook = CrabLook()) -> NSImage? {
        let grid = i < 3 ? CrabSprite.shellTuck(i) : CrabSprite.shellSpin(i - 3)
        let width = grid.first?.count ?? 0, height = grid.count
        guard width > 0, let provider = CGDataProvider(data: Data(CrabSprite.rgba(grid, palette: CrabSprite.palette(for: look))) as CFData),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let ctx = CGContext(data: nil, width: Int(CGFloat(width) * scale), height: Int(CGFloat(height) * scale), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .none
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: CGFloat(width) * scale, height: CGFloat(height) * scale))
        return ctx.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: CGFloat(width) * scale, height: CGFloat(height) * scale)) }
    }

    private static func write(_ image: NSImage?, to url: URL) {
        guard let tiff = image?.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }

    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: StateGalleryView()))
            w.title = "State Gallery"
            w.isReleasedWhenClosed = false
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
#endif
