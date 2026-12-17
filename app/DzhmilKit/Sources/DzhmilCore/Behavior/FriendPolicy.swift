public enum FriendPolicy {
    public enum Reaction: Equatable, Sendable { case hop, sleep, wake }

    public static func allows(_ event: BehaviorEvent) -> Bool {
        switch event {
        case .pttDown, .pttUp, .transcriptReady, .transcriptEmpty, .textSubmitted, .replyStarted, .replyFinished,
             .confirmationRequested, .confirmationResolved, .failed:
            false
        default:
            true
        }
    }

    public static func reaction(from old: DroneState, to new: DroneState) -> Reaction? {
        if new == .celebrating, old != .celebrating { return .hop }
        if new == .sleeping, old != .sleeping { return .sleep }
        if old == .sleeping, new != .sleeping { return .wake }
        return nil
    }
}
