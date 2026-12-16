import Foundation
import Testing
@testable import DzhmilCore

@Suite struct TradePlanTests {
    @Test func shortRewardToRiskAndContracts() throws {
        let plan = TradePlan(direction: .short, entry: 2650, stop: 2652.5, target: 2638)
        try plan.validate()
        #expect(plan.riskPoints == 2.5)
        #expect(plan.rewardPoints == 12)
        #expect(abs(plan.rewardToRisk - 4.8) < 1e-9)
        #expect(plan.contracts(riskDollars: 150, pointValue: 10) == 6)
    }

    @Test func contractsRoundDown() {
        let plan = TradePlan(direction: .long, entry: 2650, stop: 2647.7, target: 2670)
        #expect(plan.contracts(riskDollars: 150, pointValue: 10) == 6)
        #expect(plan.contracts(riskDollars: 10, pointValue: 10) == 0)
        #expect(plan.contracts(riskDollars: 0, pointValue: 10) == 0)
    }

    @Test func pricesMustBeInTradeOrder() {
        #expect(throws: ToolError.self) { try TradePlan(direction: .long, entry: 2650, stop: 2655, target: 2670).validate() }
        #expect(throws: ToolError.self) { try TradePlan(direction: .long, entry: 2650, stop: 2645, target: 2640).validate() }
        #expect(throws: ToolError.self) { try TradePlan(direction: .short, entry: 2650, stop: 2645, target: 2630).validate() }
        #expect(throws: ToolError.self) { try TradePlan(direction: .short, entry: 2650, stop: 2650, target: 2630).validate() }
        #expect(throws: ToolError.self) { try TradePlan(direction: .long, entry: -1, stop: -2, target: 5).validate() }
    }
}

@Suite struct TradeMathToolTests {
    let tool = TradeMathTool()

    @Test func fullAnswerForAShort() async throws {
        let out = try await tool.run(["direction": "short", "entry": 2650, "stop": 2652.5, "target": 2638, "risk_usd": 150, "point_value": 10])
        #expect(out.contains("Short: entry 2650, stop 2652.5 (2.5 points away), target 2638 (12 points away)."))
        #expect(out.contains("Reward to risk: 4.8R."))
        #expect(out.contains("One contract risks $25.00 and makes $120.00 at the target."))
        #expect(out.contains("For $150.00 that's 6 contracts, risking $150.00 to make $720.00."))
        #expect(tool.risk(for: [:]) == .safe)
    }

    @Test func zeroMeansUnknownSoNoSizing() async throws {
        let out = try await tool.run(["direction": "long", "entry": 2650, "stop": 2648, "target": 2660, "risk_usd": 0, "point_value": 0])
        #expect(out.contains("Reward to risk: 5.0R."))
        #expect(!out.contains("contract"))
    }

    @Test func stopTooWideForTheBudget() async throws {
        let out = try await tool.run(["direction": "long", "entry": 2650, "stop": 2630, "target": 2750, "risk_usd": 150, "point_value": 10])
        #expect(out.contains("Even one contract risks more than the $150.00 budget"))
    }

    @Test func acceptsNumbersSentAsStrings() async throws {
        let out = try await tool.run(["direction": "LONG", "entry": "2650,5", "stop": "2649.5", "target": "2655.5", "risk_usd": 0, "point_value": 0])
        #expect(out.contains("Reward to risk: 5.0R."))
    }

    @Test func rejectsBadInput() async {
        await #expect(throws: ToolError.self) { try await tool.run(["direction": "sideways", "entry": 1, "stop": 0.5, "target": 2]) }
        await #expect(throws: ToolError.self) { try await tool.run(["direction": "long", "entry": "abc", "stop": 0.5, "target": 2]) }
        await #expect(throws: ToolError.self) { try await tool.run(["direction": "long", "entry": 10, "stop": 11, "target": 12]) }
    }

    @Test func schemaRequiresEveryField() {
        let required = Set(tool.inputSchema["required"]?.arrayValue?.compactMap(\.stringValue) ?? [])
        #expect(required == ["direction", "entry", "stop", "target", "risk_usd", "point_value"])
    }
}

@Suite struct TradingStrategyToolTests {
    func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("dzhmil-\(UUID().uuidString)")
    }

    func store(_ text: String?) throws -> StrategyStore {
        let dir = directory()
        let store = StrategyStore(directory: dir)
        if let text {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try text.write(to: store.fileURL, atomically: true, encoding: .utf8)
        }
        return store
    }

    @Test func newYorkClockFollowsDaylightSaving() {
        #expect(MarketClock.newYorkTime(Date(timeIntervalSince1970: 1_797_426_000)) == "Wednesday 16 December, 08:00")
        #expect(MarketClock.newYorkTime(Date(timeIntervalSince1970: 1_782_907_200)) == "Wednesday 1 July, 08:00")
    }

    @Test func returnsTimeRulesAndTheStrategy() async throws {
        let tool = TradingStrategyTool(store: try store("# My rules\nOnly trade 7:50–9:00.\n"),
                                       now: { Date(timeIntervalSince1970: 1_797_426_000) })
        let out = try await tool.run([:])
        #expect(out.hasPrefix("Time in New York now: Wednesday 16 December, 08:00."))
        #expect(out.contains("You only give advice."))
        #expect(out.hasSuffix("The user's strategy:\n# My rules\nOnly trade 7:50–9:00."))
        #expect(tool.risk(for: [:]) == .safe)
        #expect(!tool.readsUntrustedContent)
    }

    @Test func missingOrEmptyFileIsAClearError() async throws {
        await #expect(throws: ToolError.self) { try await TradingStrategyTool(store: try store(nil)).run([:]) }
        await #expect(throws: ToolError.self) { try await TradingStrategyTool(store: try store("  \n")).run([:]) }
        await #expect(throws: ToolError.self) {
            try await TradingStrategyTool(store: try store(String(repeating: "a", count: StrategyStore.maxCharacters + 1))).run([:])
        }
    }

    @Test func toolsAppearOnlyWhenTheFileExists() throws {
        let base = MacToolbox.all(timers: TimerStore()).map(\.name)
        let missing = MacToolbox.all(timers: TimerStore(), strategy: try store(nil)).map(\.name)
        #expect(missing == base)
        let present = MacToolbox.all(timers: TimerStore(), strategy: try store("rules")).map(\.name)
        #expect(present.count == base.count + 2)
        #expect(present.contains("trading_strategy"))
        #expect(present.contains("trade_math"))
    }
}

@Suite struct TradingPromptTests {
    func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("dzhmil-\(UUID().uuidString)")
    }

    func collect(_ stream: AsyncStream<ConversationEvent>) async {
        for await _ in stream {}
    }

    @Test func promptMentionsTheStrategyOnlyWhenAsked() {
        let plain = PromptBuilder.system(profile: "")
        #expect(plain == PromptBuilder.system(profile: "", trading: false))
        #expect(!plain.contains("trading_strategy"))
        let trading = PromptBuilder.system(profile: "", trading: true)
        #expect(trading.contains("call trading_strategy first, then look_at_screen"))
        #expect(trading.contains("inside their trading window"))
        #expect(trading.contains("up to six sentences"))
        #expect(trading.replacingOccurrences(of: PromptBuilder.tradingRule, with: "") == plain)
    }

    @Test func conversationTellsTheModelWhenTheStrategyToolIsOffered() async throws {
        let dir = directory()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = StrategyStore(directory: dir)
        try "rules".write(to: store.fileURL, atomically: true, encoding: .utf8)

        for (tools, expected) in [(MacToolbox.all(timers: TimerStore(), strategy: store), true), (MacToolbox.all(timers: TimerStore()), false)] {
            let executor = ToolExecutor(tools: tools, confirmer: ScriptedConfirmer(mode: .no))
            #expect(executor.offers("trading_strategy") == expected)
            let client = FakeChatClient([Fixtures.text("Hi.")])
            let conversation = Conversation(client: client, executor: executor,
                                            settings: { ConversationSettings(model: "claude-opus-5-5", effort: "low") },
                                            profile: { "" })
            await collect(await conversation.send("hello"))
            #expect(client.requests[0].system.contains("call trading_strategy first") == expected)
        }
    }
}
