struct TransformTool: SafeTool {
    let transform: @Sendable () async -> Bool
    var character: AssistantCharacter = .drone

    var name: String { character == .crab ? "transform_into_shell" : "transform_into_hornet" }

    var description: String {
        switch character {
        case .drone:
            "Transform into Hornet (Шершень), your villain fighter jet form, and fly around the screen for half a minute. Call it only when the user asks you to transform or to become Hornet."
        case .crab:
            "Tuck into your Shell (Панцирь) and ricochet around the screen for half a minute. Call it only when the user asks you to transform, to hide in your shell or to become Shell."
        }
    }

    let inputSchema = Schema.object([:])

    func run(_ input: JSONValue) async throws -> String {
        guard await transform() else {
            switch character {
            case .drone:
                throw ToolError.message("Hornet can't take off now: not while you are hidden, in Quiet Mode, over a fullscreen app or already flying.")
            case .crab:
                throw ToolError.message("Shell can't start now: not while you are hidden, in Quiet Mode, over a fullscreen app or already rolling.")
            }
        }
        switch character {
        case .drone:
            return "You will turn into Hornet right after this reply. Say one short, theatrical villain line as Hornet, nothing menacing towards the user."
        case .crab:
            return "You will tuck into your Shell right after this reply. Say one short, playful line as you tuck in, nothing menacing towards the user."
        }
    }
}
