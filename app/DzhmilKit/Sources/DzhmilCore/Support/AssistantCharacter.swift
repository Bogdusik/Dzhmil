public enum AssistantCharacter: String, Codable, CaseIterable, Sendable {
    case drone, crab

    public var displayName: String {
        switch self {
        case .drone: "Dzhmil"
        case .crab: "Krabik"
        }
    }
}
