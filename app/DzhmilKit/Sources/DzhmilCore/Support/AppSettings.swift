import Foundation

public enum Chattiness: String, Codable, CaseIterable, Sendable {
    case rare, normal, often

    public var minGap: TimeInterval {
        switch self {
        case .rare: 7200
        case .normal: 2700
        case .often: 1200
        }
    }

    public var title: String {
        switch self {
        case .rare: "Rarely"
        case .normal: "Normal"
        case .often: "Often"
        }
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public static let key = "dzhmil.settings"
    public static let models = Provider.anthropic.suggestedModels
    public static let efforts = ["low", "medium", "high"]

    public var provider = Provider.anthropic
    public var chosenModels: [String: String] = [:]
    public var effort = "low"
    public var chattiness = Chattiness.normal
    public var voiceEnabled = true
    public var voiceVolume = 0.8
    public var propellerSound = false
    public var launchAtLogin = false
    public var language = Language.english
    public var droneColor = DronePaint.turquoise
    public var armColor = DronePaint.frame
    public var propellerColor = DronePaint.frame
    public var checkForUpdates = true
    public var hornetSound = true
    public var showFriend = true
    public var assistant = AssistantCharacter.drone
    public var crabShellColor = DronePaint.turquoise
    public var crabClawColor = DronePaint.turquoise
    public var crabLegColor = DronePaint.frame
    public var crabStepSound = false

    public var showCrab: Bool {
        get { showFriend }
        set { showFriend = newValue }
    }

    public init() {}

    public var model: String {
        get {
            let m = chosenModels[provider.rawValue]?.trimmingCharacters(in: .whitespaces) ?? ""
            guard !m.isEmpty, provider != .anthropic || Self.models.contains(m) else { return provider.defaultModel }
            return m
        }
        set { chosenModels[provider.rawValue] = newValue }
    }

    enum CodingKeys: String, CodingKey {
        case provider, chosenModels, model, effort, chattiness, voiceEnabled, voiceVolume, propellerSound, launchAtLogin, language, droneColor, armColor, propellerColor, checkForUpdates, hornetSound, showCrab
        case showFriend, assistant, crabShellColor, crabClawColor, crabLegColor, crabStepSound
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        provider = (try? c.decodeIfPresent(Provider.self, forKey: .provider)) ?? d.provider
        chosenModels = (try? c.decodeIfPresent([String: String].self, forKey: .chosenModels)) ?? [:]
        if chosenModels.isEmpty, let legacy = try? c.decodeIfPresent(String.self, forKey: .model) {
            chosenModels[Provider.anthropic.rawValue] = legacy
        }
        effort = (try? c.decodeIfPresent(String.self, forKey: .effort)) ?? d.effort
        chattiness = (try? c.decodeIfPresent(Chattiness.self, forKey: .chattiness)) ?? d.chattiness
        voiceEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .voiceEnabled)) ?? d.voiceEnabled
        voiceVolume = (try? c.decodeIfPresent(Double.self, forKey: .voiceVolume)) ?? d.voiceVolume
        propellerSound = (try? c.decodeIfPresent(Bool.self, forKey: .propellerSound)) ?? d.propellerSound
        launchAtLogin = (try? c.decodeIfPresent(Bool.self, forKey: .launchAtLogin)) ?? d.launchAtLogin
        language = (try? c.decodeIfPresent(Language.self, forKey: .language)) ?? d.language
        func color(_ key: CodingKeys, _ fallback: UInt32) -> UInt32 {
            guard let hex = try? c.decodeIfPresent(UInt32.self, forKey: key), hex <= 0xFFFFFF else { return fallback }
            return hex
        }
        droneColor = color(.droneColor, d.droneColor)
        armColor = color(.armColor, d.armColor)
        propellerColor = color(.propellerColor, d.propellerColor)
        checkForUpdates = (try? c.decodeIfPresent(Bool.self, forKey: .checkForUpdates)) ?? d.checkForUpdates
        hornetSound = (try? c.decodeIfPresent(Bool.self, forKey: .hornetSound)) ?? d.hornetSound
        showFriend = (try? c.decodeIfPresent(Bool.self, forKey: .showFriend))
            ?? (try? c.decodeIfPresent(Bool.self, forKey: .showCrab)) ?? d.showFriend
        assistant = (try? c.decodeIfPresent(AssistantCharacter.self, forKey: .assistant)) ?? d.assistant
        crabShellColor = color(.crabShellColor, d.crabShellColor)
        crabClawColor = color(.crabClawColor, d.crabClawColor)
        crabLegColor = color(.crabLegColor, d.crabLegColor)
        crabStepSound = (try? c.decodeIfPresent(Bool.self, forKey: .crabStepSound)) ?? d.crabStepSound
        if !Self.efforts.contains(effort) { effort = d.effort }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(provider, forKey: .provider)
        try c.encode(chosenModels, forKey: .chosenModels)
        try c.encode(effort, forKey: .effort)
        try c.encode(chattiness, forKey: .chattiness)
        try c.encode(voiceEnabled, forKey: .voiceEnabled)
        try c.encode(voiceVolume, forKey: .voiceVolume)
        try c.encode(propellerSound, forKey: .propellerSound)
        try c.encode(launchAtLogin, forKey: .launchAtLogin)
        try c.encode(language, forKey: .language)
        try c.encode(droneColor, forKey: .droneColor)
        try c.encode(armColor, forKey: .armColor)
        try c.encode(propellerColor, forKey: .propellerColor)
        try c.encode(checkForUpdates, forKey: .checkForUpdates)
        try c.encode(hornetSound, forKey: .hornetSound)
        try c.encode(showFriend, forKey: .showFriend)
        try c.encode(assistant, forKey: .assistant)
        try c.encode(crabShellColor, forKey: .crabShellColor)
        try c.encode(crabClawColor, forKey: .crabClawColor)
        try c.encode(crabLegColor, forKey: .crabLegColor)
        try c.encode(crabStepSound, forKey: .crabStepSound)
    }

    public var look: DroneLook {
        DroneLook(body: droneColor, arms: armColor, propellers: propellerColor)
    }

    public var crabLook: CrabLook {
        CrabLook(shell: crabShellColor, claws: crabClawColor, legs: crabLegColor)
    }

    public var conversation: ConversationSettings {
        ConversationSettings(model: model, effort: effort, provider: provider, language: language,
                             color: DronePaint.name(of: assistant == .crab ? crabShellColor : droneColor), character: assistant)
    }

    public static func load(from defaults: UserDefaults) -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    public func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
