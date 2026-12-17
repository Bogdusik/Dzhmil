import AppKit
import AVFoundation
import SwiftUI
import DzhmilCore

final class SettingsBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: AppSettings
    init(_ v: AppSettings) { value = v }
    var current: AppSettings {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

@MainActor
final class Companion {
    let director = DroneDirector()
    private(set) lazy var stage: any CharacterStage = settings.assistant == .crab ? crab : director
    let profileStore = ProfileStore()
    let timers = TimerStore(file: TimerStore.defaultFile)
    let settingsBox = SettingsBox(AppSettings.load(from: .standard))
    let speaker = Speaker()
    let transcriber = Transcriber()

    private(set) lazy var confirmer = BubbleConfirmer(stage: stage)
    private(set) lazy var client = RoutingClient(apiKey: { try KeychainStore(account: $0.keyAccount).lookup().value() })
    private(set) lazy var conversation: Conversation = makeConversation()

    private func makeConversation() -> Conversation {
        let box = settingsBox
        let profile = profileStore
        let beforeCapture: @Sendable () async -> Bool = { [weak self] in
            let shown = await MainActor.run { () -> Bool in
                guard let self, !self.stage.isHidden else { return false }
                self.stage.revealForCapture()
                self.model.play(.cameraFlash)
                self.show(.text(self.language.pick("Looking at your screen…", "Смотрю на твой экран…")))
                return true
            }
            guard shown else { return false }
            try? await Task.sleep(for: .milliseconds(400))
            return true
        }
        let pointer: @Sendable (PointRequest) async -> Bool = { [weak self] request in
            await MainActor.run { self?.stage.point(at: request.point, label: request.label) ?? false }
        }
        let beforeClipboard: @Sendable () async -> Bool = { [weak self] in
            await MainActor.run { () -> Bool in
                guard let self, !self.stage.isHidden else { return false }
                self.show(.text(self.language.pick("Looking at what you copied…", "Смотрю, что в буфере обмена…")))
                self.stage.setHoldingPaper(true)
                return true
            }
        }
        let transform: @Sendable () async -> Bool = { [weak self] in
            await MainActor.run { self?.requestHornet() ?? false }
        }
        let tools = MacToolbox.all(timers: timers, screen: SCKScreenCapturer(), beforeCapture: beforeCapture, pointer: pointer,
                                   profile: profile, clipboard: PasteboardReader(), beforeClipboard: beforeClipboard, transform: transform,
                                   transformCharacter: settings.assistant, strategy: StrategyStore())
        return Conversation(client: client,
                            executor: ToolExecutor(tools: tools, confirmer: confirmer),
                            settings: { box.current.conversation },
                            profile: { profile.load() })
    }
    private(set) lazy var proactive = ProactiveDriver(companion: self)
    private(set) lazy var updates = UpdateDriver(companion: self)
    let hornet = HornetStage()
    let shell = ShellStage()
    private(set) lazy var crab = CrabDirector(drone: director, hornet: hornet)

    private let recorder = AudioRecorder()
    private var gate = PushToTalkGate()
    private var turnTask: Task<Void, Never>?
    private var pendingCancel: Task<Void, Never>?
    private var hideTask: Task<Void, Never>?
    private var clickMonitor: Any?
    private(set) var replyFinished = false
    private var autoStopTimer: Timer?
    private var utteranceGeneration = 0
    private var answeringConfirmation: Int?
    private var lastReply: String?
    private var hornetRequested = false
    private var hornetLaunch: Task<Void, Never>?

    var onboardingSubmit: ((String) -> Void)?

    var settings: AppSettings {
        get { settingsBox.current }
        set {
            settingsBox.current = newValue
            newValue.save(to: .standard)
            applySettings()
        }
    }

    var assistant: AssistantCharacter { stage === crab ? .crab : .drone }

    var accent: UInt32 {
        assistant == .crab ? settings.crabShellColor : settings.droneColor
    }

    var keychain: KeychainStore { KeychainStore(account: settings.provider.keyAccount) }
    var model: CompanionViewModel { stage.model }
    var isListening: Bool { gate.isDown }
    var language: Language { settings.language }

    var isBusy: Bool {
        let bubbleBusy = model.bubble != nil && !replyFinished
        return ![DroneState.hover, .flying, .sleeping].contains(stage.machine.state) || bubbleBusy || isListening || isTransformed
    }

    var canTransform: Bool {
        !isTransformed && !stage.isHidden && !stage.machine.quiet && !stage.machine.fullscreen
            && !stage.machine.pendingConfirmation && !isListening
    }

    var isTransformed: Bool { hornet.isActive || shell.isActive }

    func abortTransformation() {
        crab.cancelShellLaunch()
        hornet.abort()
        shell.abort()
    }

    func endTransformation() {
        hornet.returnHome()
        shell.returnHome()
    }

    func transform() {
        guard canTransform else { return }
        show(nil)
        if stage === crab {
            crab.whenReadyForShell { [weak self] in self?.startShell() }
            return
        }
        guard let image = stage.renderImage() else { return }
        let center = stage.center
        stage.setTransformed(true)
        hornet.start(at: center, droneImage: image, soundOn: settings.hornetSound)
    }

    private func startShell() {
        guard stage === crab, canTransform else {
            speaker.pitch = 1
            return
        }
        let center = stage.center
        stage.setTransformed(true)
        shell.start(atFeet: CGPoint(x: center.x, y: center.y - CrabLayerView.crabRect.height / 2), look: settings.crabLook,
                    soundOn: settings.hornetSound)
    }

    func announceTransformation() {
        guard canTransform else { return }
        transform()
        speaker.pitch = Speaker.hornetPitch
        speaker.enqueue(assistant == .crab
            ? language.pick("I am Shell. Nothing can stop me now!", "Я — Панцирь. Теперь меня не остановить!")
            : language.pick("I am Hornet. The sky is mine now!", "Я — Шершень. Теперь небо моё!"))
    }

    private func requestHornet() -> Bool {
        guard !isTransformed, !stage.isHidden, !stage.machine.quiet, !stage.machine.fullscreen else { return false }
        hornetRequested = true
        speaker.pitch = Speaker.hornetPitch
        return true
    }

    private var downloadNotice: String {
        language.pick("Downloading my hearing. This happens once and takes a few minutes…", "Скачиваю свой слух. Это нужно один раз и займёт несколько минут…")
    }

    private var warmingUpNotice: String {
        language.pick("My hearing is still warming up. The first start after an install or update can take a few minutes, so type to me meanwhile.",
                      "Мой слух ещё просыпается. Первый запуск после установки или обновления может занять несколько минут, а пока напиши мне.")
    }

    private var notHeardMessage: String { language.pick("Sorry, I didn't catch that.", "Прости, не расслышал.") }

    func start() {
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.bubbleClicked(.elsewhere) }
        }
        confirmer.showBubble = { [weak self] in self?.show($0) }
        director.model.look = settings.look
        hornet.onFinished = { [weak self] in
            self?.speaker.pitch = 1
            self?.stage.setTransformed(false)
        }
        shell.onFinished = { [weak self] in
            self?.speaker.pitch = 1
            self?.stage.setTransformed(false)
        }
        wire(stage)
        stage.role = .assistant
        if stage === crab {
            director.role = .friend
            crab.look = settings.crabLook
        }
        stage.start()
        applySettings()
        HotkeyBindings.install(onDown: { [weak self] in self?.pttDown() }, onUp: { [weak self] in self?.pttUp() })
        if Transcriber.isModelDownloaded { prepareHearing() }
        proactive.start()
        updates.start()
    }

    private func wire(_ stage: any CharacterStage) {
        let model = stage.model
        model.bubbleContent = { [weak self] bubble in
            AnyView(BubbleView(bubble: bubble,
                               language: self?.language ?? .english,
                               color: self?.accent ?? DronePaint.turquoise,
                               onUpdate: { self?.updates.openUpdate() },
                               onAnswer: { self?.confirmer.answerFromButton($0) },
                               onSubmit: { self?.submit($0, from: bubble) },
                               onReply: { self?.replyToQuestion() },
                               onLater: { self?.closeBubble() },
                               onCancel: { self?.closeBubble() }))
        }
        model.onDoubleClick = { [weak self] in self?.openTextInput() }
        model.onTap = { [weak self] in self?.bubbleClicked(.drone) }
        stage.panel.onResignKey = { [weak self] in
            guard let self, case .input? = self.model.bubble else { return }
            show(nil)
        }
        stage.chattiness = { [weak self] in self?.settings.chattiness ?? .normal }
        stage.onGrounded = { [weak self] in self?.abortTransformation() }
    }

    private func unwire(_ stage: any CharacterStage) {
        let model = stage.model
        model.bubbleContent = nil
        model.onDoubleClick = nil
        model.onTap = nil
        stage.panel.onResignKey = nil
        stage.onGrounded = nil
    }

    func applySettings() {
        let s = settings
        speaker.enabled = s.voiceEnabled
        speaker.volume = Float(s.voiceVolume)
        speaker.language = s.language
        if s.assistant != assistant { switchAssistant(to: s.assistant) }
        director.model.look = s.look
        crab.look = s.crabLook
        stage.pointer.color = accent
        updateFriend()
        director.setMotionSound(s.propellerSound)
        crab.setMotionSound(s.crabStepSound)
    }

    private func updateFriend() {
        let show = settings.showFriend
        if stage === director {
            director.leader = nil
            crab.role = .friend
            crab.setEnabled(show)
        } else {
            director.role = .friend
            director.leader = stage
            if show, !director.isRunning {
                director.start()
                if stage.machine.quiet { director.setQuiet(true) }
                if stage.isHidden { director.setHidden(true) }
            } else if !show, director.isRunning {
                director.stop()
            }
        }
    }

    private func switchAssistant(to character: AssistantCharacter) {
        let next: any CharacterStage = character == .crab ? crab : director
        let old = stage
        guard next !== old else { return }
        abortTransformation()
        interruptTurn()
        old.clearPointer()
        let hidden = old.isHidden
        let quiet = old.machine.quiet
        if hidden { old.setHidden(false) }
        unwire(old)
        old.role = .friend
        stage = next
        next.idleOverride = old.idleOverride
        next.role = .assistant
        wire(next)
        confirmer.stage = next
        next.start()
        if next.machine.quiet != quiet { next.setQuiet(quiet) }
        if hidden { next.setHidden(true) }
        conversation = makeConversation()
    }

    private func interruptTurn() {
        utteranceGeneration += 1
        autoStopTimer?.invalidate()
        autoStopTimer = nil
        gate = PushToTalkGate()
        if case .confirm? = model.bubble { confirmer.resolve(false, id: confirmer.currentID) }
        perform(stage.send(.interrupted))
        speaker.stop()
        show(nil)
    }

    func setQuiet(_ quiet: Bool) {
        stage.setQuiet(quiet)
        if stage !== director, director.isRunning { director.setQuiet(quiet) }
    }

    func checkKey() async -> ChatError? {
        let request = MessagesRequest(model: settings.model, system: "Answer in one word.",
                                      messages: [["role": "user", "content": "ping"]], tools: [], effort: "low", maxTokens: 512,
                                      provider: settings.provider)
        do {
            for try await _ in client.stream(request) {}
            return nil
        } catch let error as ChatError {
            Log.app.error("Key check failed: \(String(describing: error), privacy: .public)")
            return error
        } catch {
            return .network
        }
    }

    func profileChanged() {
        let conversation = self.conversation
        Task { await conversation.resetSession() }
    }

    func setHidden(_ hidden: Bool) {
        if hidden {
            abortTransformation()
            interruptTurn()
        }
        stage.setHidden(hidden)
        if stage !== director, director.isRunning { director.setHidden(hidden) }
    }

    func show(_ bubble: Bubble?) {
        if bubble != nil { abortTransformation() }
        hideTask?.cancel()
        replyFinished = false
        model.bubble = bubble
        if bubble == nil {
            stage.clearPointer()
            stage.setHoldingPaper(false)
        }
        let panel = stage.panel
        switch bubble {
        case .input?, .onboardingKey?:
            panel.allowsKey = true
            panel.makeKey()
        default:
            panel.allowsKey = false
            if panel.isKeyWindow {
                panel.orderOut(nil)
                panel.orderFrontRegardless()
            }
        }
        if bubble != nil { stage.ensureBubbleFits() }
    }

    func pttDown() {
        guard !gate.isDown, !stage.isHidden else { return }
        hornetLaunch?.cancel()
        abortTransformation()
        switch AVAudioPermission.status {
        case .denied:
            say(language.pick("I need microphone access. Open System Settings → Privacy & Security → Microphone.", "Мне нужен доступ к микрофону. Открой «Системные настройки» → «Конфиденциальность и безопасность» → «Микрофон»."))
            return
        case .unknown:
            Task {
                if await AudioRecorder.requestPermission() {
                    say(language.pick("Thanks! Now hold the key again and talk.", "Спасибо! Теперь снова зажми клавишу и говори."))
                } else {
                    say(language.pick("Without the microphone I can't hear you. You can type to me: double-click me.", "Без микрофона я тебя не слышу. Но мне можно написать: дважды кликни по мне."))
                }
            }
            return
        case .granted:
            break
        }

        prepareHearing()
        utteranceGeneration += 1
        answeringConfirmation = stage.machine.pendingConfirmation ? confirmer.currentID : nil
        if answeringConfirmation == nil { show(nil) } else { confirmer.startAnswering() }
        gate.down(at: Date())
        perform(stage.send(.pttDown))
        guard gate.isDown else { return }
        autoStopTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.gate.shouldAutoStop(now: Date()) else { return }
                self.pttUp()
            }
        }
    }

    private func prepareHearing() {
        Task.detached(priority: .utility) { [transcriber] in _ = await transcriber.startLoading() }
    }

    func pttUp() {
        guard gate.isDown else { return }
        autoStopTimer?.invalidate()
        autoStopTimer = nil
        let outcome = gate.up(at: Date())
        let samples = recorder.isRecording ? recorder.stop() : []
        _ = stage.send(.pttUp)
        guard outcome == .accept else {
            transcriptMissing()
            return
        }
        let seconds = Double(samples.count) / 16_000
        Log.app.notice("Voice: \(seconds, format: .fixed(precision: 1))s recorded, peak level \(AudioLevel.peak(samples), format: .fixed(precision: 4)), speech above \(AudioLevel.threshold, format: .fixed(precision: 4))")
        guard AudioLevel.hasSpeech(samples) else {
            notHeard()
            return
        }
        let generation = utteranceGeneration
        let confirmID = answeringConfirmation
        let language = self.language
        Task {
            let hearing = VoiceHearing.decide(await transcriber.startLoading(), modelDownloaded: Transcriber.isModelDownloaded)
            guard hearing == .transcribe else {
                Log.app.notice("Voice: hearing not ready (\(String(describing: hearing), privacy: .public)), turn dropped")
                guard generation == utteranceGeneration else { return }
                confirmer.stopAnswering()
                _ = stage.send(.failed)
                say(hearing == .downloading ? downloadNotice : warmingUpNotice)
                finishAnimation()
                return
            }
            Log.app.notice("Voice: transcribing")
            let raw: String
            do {
                raw = try await transcriber.transcribe(samples, language: language)
            } catch {
                Log.app.error("Transcription failed: \(error.localizedDescription, privacy: .public)")
                guard generation == utteranceGeneration else { return }
                confirmer.stopAnswering()
                _ = stage.send(.failed)
                say(language.pick("I couldn't recognise that. The first time, I need the internet to download the speech model.", "Не получилось распознать речь. В первый раз мне нужен интернет, чтобы скачать модель распознавания."))
                finishAnimation()
                return
            }
            guard generation == utteranceGeneration, !gate.isDown else {
                Log.app.notice("Voice: transcript dropped, a newer turn started")
                return
            }
            guard let text = TranscriptFilter.clean(raw) else {
                Log.app.notice("Voice: transcript of \(raw.count) characters had nothing usable")
                notHeard()
                return
            }
            handleUtterance(text, confirmID: confirmID)
        }
    }

    func submitText(_ text: String) {
        abortTransformation()
        if stage.machine.pendingConfirmation {
            if let yes = YesNoParser.parse(text) {
                confirmer.resolve(yes, id: confirmer.currentID)
            } else {
                speaker.enqueue(language.pick("Please answer yes or no.", "Ответь, пожалуйста: да или нет."))
            }
            return
        }
        utteranceGeneration += 1
        perform(stage.send(.textSubmitted))
        startTurn(text)
    }

    func say(_ text: String, asQuestion: Bool = false) {
        show(asQuestion ? .question(text) : .text(text))
        speaker.enqueue(text)
        if asQuestion {
            hideTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self, case .question? = model.bubble else { return }
                show(nil)
            }
        } else {
            speaker.finish { [weak self] in self?.markReplyFinished() }
        }
    }

    func offerUpdate(_ message: String) {
        show(.update(message))
        speaker.enqueue(message)
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(120))
            guard !Task.isCancelled, let self, case .update? = model.bubble else { return }
            show(nil)
        }
    }

    func showOnboarding(_ message: String) {
        show(.onboardingKey(message))
    }

    func openTextInput() {
        guard !stage.machine.pendingConfirmation else { return }
        abortTransformation()
        show(.input)
    }

    private func perform(_ effects: [BehaviorEffect]) {
        for effect in effects {
            switch effect {
            case .stopSpeech:
                speaker.stop()
            case .cancelConversation:
                turnTask?.cancel()
                turnTask = nil
                let conversation = self.conversation
                let previous = pendingCancel
                pendingCancel = Task {
                    await previous?.value
                    await conversation.cancel()
                }
            case .startRecording:
                do {
                    try recorder.start()
                } catch {
                    Log.app.error("Microphone failed: \(error.localizedDescription, privacy: .public)")
                    gate = PushToTalkGate()
                    _ = stage.send(.failed)
                    say(language.pick("I couldn't turn the microphone on.", "Не получилось включить микрофон."))
                    finishAnimation()
                }
            case .stopRecording:
                _ = recorder.stop()
            case .flyToDock, .wakeUp:
                break
            }
        }
    }

    private func transcriptMissing() {
        confirmer.stopAnswering()
        _ = stage.send(.transcriptEmpty)
    }

    private func notHeard() {
        transcriptMissing()
        if stage.machine.pendingConfirmation {
            speaker.enqueue(notHeardMessage)
        } else {
            say(notHeardMessage)
        }
    }

    private func handleUtterance(_ text: String, confirmID: Int?) {
        confirmer.stopAnswering()
        if let confirmID {
            guard confirmer.currentID == confirmID else { return }
            if let yes = YesNoParser.parse(text) {
                confirmer.resolve(yes, id: confirmID)
            } else {
                _ = stage.send(.transcriptEmpty)
                speaker.enqueue(language.pick("Say yes or no.", "Скажи да или нет."))
            }
            return
        }
        if stage.machine.pendingConfirmation {
            _ = stage.send(.transcriptEmpty)
            return
        }
        startTurn(text)
    }

    private func startTurn(_ text: String) {
        hornetLaunch?.cancel()
        hornetRequested = false
        speaker.pitch = 1
        turnTask?.cancel()
        hideTask?.cancel()
        stage.clearPointer()
        speaker.stop()
        let conversation = self.conversation
        let cancelFirst = pendingCancel
        turnTask = Task { [weak self] in
            await cancelFirst?.value
            let stream = await conversation.send(text)
            var reply = ""
            var ended = false
            var emotion: Emotion?
            for await event in stream {
                guard let self, !Task.isCancelled else { return }
                switch event {
                case .sentence(let s):
                    if stage.machine.state == .thinking { _ = stage.send(.replyStarted) }
                    reply += reply.isEmpty ? s : " " + s
                    if !stage.machine.pendingConfirmation { show(.text(reply)) }
                    let pending = emotion
                    emotion = nil
                    speaker.enqueue(s, onStart: pending.map { e in { [weak self] in self?.model.play(.emotion(e)) } })
                case .emotion(let e):
                    emotion = e
                case .toolStarted, .toolFinished:
                    if let e = emotion { model.play(.emotion(e)) }
                    emotion = nil
                case .finished(_, let didAct):
                    if let e = emotion { model.play(.emotion(e)) }
                    emotion = nil
                    ended = true
                    if !reply.isEmpty { lastReply = reply }
                    speaker.finish { [weak self] in
                        guard let self else { return }
                        _ = stage.send(.replyFinished(didAct: didAct))
                        if didAct { finishAnimation() }
                        if reply.isEmpty, case .text? = model.bubble { show(nil) } else { markReplyFinished() }
                        if hornetRequested { launchRequestedHornet(readingTime: speaker.enabled ? 0.3 : 3) }
                    }
                case .failed(let error):
                    ended = true
                    hornetRequested = false
                    speaker.pitch = 1
                    speaker.stop()
                    _ = stage.send(.failed)
                    say(error.userMessage(in: language))
                    finishAnimation()
                }
            }
            guard let self, !ended, !Task.isCancelled else { return }
            perform(stage.send(.interrupted))
        }
    }

    private func launchRequestedHornet(readingTime: Double) {
        hornetRequested = false
        hornetLaunch = Task { [weak self] in
            try? await Task.sleep(for: .seconds(readingTime))
            guard let self, !Task.isCancelled else { return }
            guard canTransform else {
                speaker.pitch = 1
                return
            }
            transform()
        }
    }

    private func finishAnimation() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            _ = self?.stage.send(.animationDone)
        }
    }

    private func markReplyFinished() {
        guard case .text? = model.bubble else { return }
        replyFinished = true
    }

    private func bubbleClicked(_ click: BubbleClick) {
        if BubbleRecall.shouldRecall(bubbleVisible: model.bubble != nil, hasLastReply: lastReply != nil, click: click), let lastReply {
            show(.text(lastReply))
            markReplyFinished()
            return
        }
        let isReply: Bool
        if case .text? = model.bubble { isReply = true } else { isReply = false }
        guard BubbleDismissal.shouldDismiss(isReply: isReply, finished: replyFinished, click: click) else { return }
        show(nil)
    }

    private func closeBubble() {
        if case .confirm? = model.bubble { confirmer.resolve(false, id: confirmer.currentID) }
        show(nil)
    }

    private func submit(_ text: String, from bubble: Bubble) {
        show(nil)
        if case .onboardingKey = bubble {
            onboardingSubmit?(text)
        } else {
            submitText(text)
        }
    }

    private func replyToQuestion() {
        show(nil)
        pttDown()
    }
}

enum AVAudioPermission {
    case granted, denied, unknown

    static var status: AVAudioPermission {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .granted
        case .notDetermined: .unknown
        default: .denied
        }
    }
}
