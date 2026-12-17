import Foundation
import Testing
@testable import DzhmilCore

@Suite struct KrabikAssistantSettingsTests {
    func decode(_ json: String) throws -> AppSettings {
        try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
    }

    @Test func defaultsKeepTheDroneAsAssistantWithKrabikAsFriend() throws {
        for s in [AppSettings(), try decode("{}")] {
            #expect(s.assistant == .drone)
            #expect(s.showFriend)
            #expect(s.crabShellColor == DronePaint.turquoise)
            #expect(s.crabClawColor == DronePaint.turquoise)
            #expect(s.crabLegColor == DronePaint.frame)
            #expect(!s.crabStepSound)
            #expect(s.crabLook == CrabLook())
        }
    }

    @Test func everyNewFieldRoundTrips() throws {
        var s = AppSettings()
        s.assistant = .crab
        s.showFriend = false
        s.crabShellColor = 0xFF5FA2
        s.crabClawColor = 0xFFC21A
        s.crabLegColor = 0xFFFFFF
        s.crabStepSound = true
        let back = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        #expect(back == s)
        #expect(back.crabLook == CrabLook(shell: 0xFF5FA2, claws: 0xFFC21A, legs: 0xFFFFFF))
    }

    @Test func storedShowCrabBecomesShowFriend() throws {
        #expect(try decode(#"{"showCrab": false}"#).showFriend == false)
        #expect(try decode(#"{"showCrab": false, "showFriend": true}"#).showFriend)
        let json = try #require(String(data: JSONEncoder().encode(try decode(#"{"showCrab": false}"#)), encoding: .utf8))
        #expect(json.contains("\"showFriend\":false"))
        #expect(!json.contains("showCrab"))
    }

    @Test func showCrabIsAnAliasOfShowFriend() {
        var s = AppSettings()
        s.showCrab = false
        #expect(!s.showFriend)
        s.showFriend = true
        #expect(s.showCrab)
    }

    @Test func garbageFallsBackToDefaults() throws {
        let s = try decode(#"{"assistant": "octopus", "showFriend": "yes", "crabShellColor": 99999999, "crabClawColor": -1, "crabStepSound": 3}"#)
        #expect(s.assistant == .drone)
        #expect(s.showFriend)
        #expect(s.crabShellColor == DronePaint.turquoise)
        #expect(s.crabClawColor == DronePaint.turquoise)
        #expect(!s.crabStepSound)
    }

    @Test func conversationFollowsTheAssistant() {
        var s = AppSettings()
        s.droneColor = 0xFFC21A
        s.crabShellColor = 0xFF5FA2
        #expect(s.conversation.character == .drone)
        #expect(s.conversation.color == "yellow")
        s.assistant = .crab
        #expect(s.conversation.character == .crab)
        #expect(s.conversation.color == "pink")
    }

    @Test func charactersHaveNames() {
        #expect(AssistantCharacter.drone.displayName == "Dzhmil")
        #expect(AssistantCharacter.crab.displayName == "Krabik")
        #expect(AssistantCharacter.allCases.count == 2)
    }
}

@Suite struct CrabPaintTests {
    func luminance(_ hex: UInt32) -> Double {
        let r = Double((hex >> 16) & 0xFF), g = Double((hex >> 8) & 0xFF), b = Double(hex & 0xFF)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    var spriteKeys: Set<Character> {
        var grids = [CrabSprite.base, CrabSprite.paper, CrabSprite.legs(2, spread: true)]
        grids += (0..<3).map { CrabSprite.shellTuck($0) } + (0..<4).map { CrabSprite.shellSpin($0) }
        grids += CrabSprite.Claw.allCases.map { CrabSprite.claw($0, right: false) }
        grids.append(CrabSprite.eye(.wide(pupil: CrabSprite.Cell(col: 0, row: 1))))
        return Set(grids.joined().joined()).subtracting(["."])
    }

    @Test func defaultLookIsTheSpecPalette() {
        #expect(CrabSprite.palette(for: CrabLook()) == CrabSprite.palette)
        let paint = CrabPaint(CrabLook())
        #expect(paint.highlight == 0x7FF0D6)
        #expect(paint.underside == 0x00A383)
        #expect(paint.arms == 0x00A383)
        #expect(paint.stalks == 0x00A383)
    }

    @Test func derivedColoursAreLighterAndDarker() {
        for preset in DroneColorPreset.all {
            let paint = CrabPaint(CrabLook(shell: preset.hex, claws: preset.hex, legs: DronePaint.frame))
            #expect(luminance(paint.highlight) > luminance(paint.shell))
            #expect(luminance(paint.underside) < luminance(paint.shell))
            #expect(luminance(paint.arms) < luminance(paint.claws))
            #expect(paint.stalks == paint.underside)
        }
    }

    @Test func paletteCoversEverySpriteKeyForAnyLook() {
        var rng = SeededRNG(state: 7)
        var looks = DroneColorPreset.all.map { CrabLook(shell: $0.hex, claws: $0.hex, legs: $0.hex) }
        for _ in 0..<50 {
            looks.append(CrabLook(shell: UInt32.random(in: 0...0xFFFFFF, using: &rng),
                                  claws: UInt32.random(in: 0...0xFFFFFF, using: &rng),
                                  legs: UInt32.random(in: 0...0xFFFFFF, using: &rng)))
        }
        for look in looks {
            let palette = CrabSprite.palette(for: look)
            #expect(spriteKeys.isSubset(of: Set(palette.keys)))
            #expect(palette["B"] == look.shell && palette["C"] == look.claws && palette["L"] == look.legs)
            #expect(palette.values.allSatisfy { $0 <= 0xFFFFFF })
        }
    }

    @Test func rgbaUsesTheGivenPalette() {
        let pink = CrabSprite.palette(for: CrabLook(shell: 0xFF5FA2))
        #expect(CrabSprite.rgba([["B"]], palette: pink) == [0xFF, 0x5F, 0xA2, 0xFF])
        #expect(CrabSprite.rgba([["B"]]) == [0x00, 0xD4, 0xAA, 0xFF])
    }
}

@Suite struct KrabikPromptTests {
    @Test func droneOutputIsUnchanged() {
        #expect(PromptBuilder.system(profile: "p", character: .drone) == PromptBuilder.system(profile: "p"))
        #expect(PromptBuilder.proactive(profile: "p", character: .drone) == PromptBuilder.proactive(profile: "p"))
        let now = Date(timeIntervalSince1970: 0)
        #expect(PromptBuilder.userTurn("hi", now: now, timeZone: .gmt, remark: "x", character: .drone)
                == PromptBuilder.userTurn("hi", now: now, timeZone: .gmt, remark: "x"))
    }

    @Test func krabikHasItsOwnNameAndBody() {
        for s in [PromptBuilder.system(profile: "", color: "pink", character: .crab),
                  PromptBuilder.proactive(profile: "", color: "pink", character: .crab)] {
            #expect(s.contains("You are Krabik, a small pink pixel crab"))
            #expect(s.contains("walk"))
            #expect(s.contains("jump"))
            #expect(s.contains("Shell"))
            #expect(!s.contains("Dzhmil"))
            #expect(!s.contains("quadcopter"))
            #expect(!s.contains("fly around"))
        }
        let ru = PromptBuilder.system(profile: "", language: .russian, character: .crab)
        #expect(ru.contains("Крабик"))
        #expect(!ru.contains("Джмиль"))
    }

    @Test func everythingElseIsShared() {
        let drone = PromptBuilder.system(profile: "Alex", character: .drone)
        let crab = PromptBuilder.system(profile: "Alex", character: .crab)
        for line in ["look_at_screen", "point_at", "read_clipboard", "remember", "Alex", "<happy>"] {
            #expect(drone.contains(line) && crab.contains(line))
        }
    }

    @Test func remarkNamesTheAssistant() {
        let turn = PromptBuilder.userTurn("hi", now: Date(timeIntervalSince1970: 0), timeZone: .gmt, remark: "Hello", character: .crab)
        #expect(turn.contains("Krabik just said"))
    }

    @Test func transformToolDependsOnTheAssistant() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let drone = MacToolbox.all(timers: TimerStore(file: file), transform: { true })
        let crab = MacToolbox.all(timers: TimerStore(file: file), transform: { true }, transformCharacter: .crab)
        #expect(drone.contains { $0.name == "transform_into_hornet" })
        #expect(!drone.contains { $0.name == "transform_into_shell" })
        #expect(crab.contains { $0.name == "transform_into_shell" })
        #expect(!crab.contains { $0.name == "transform_into_hornet" })
        let shell = try #require(crab.first { $0.name == "transform_into_shell" })
        #expect(shell.description.contains("Shell"))
        #expect(try await shell.run([:]).contains("Shell"))
        let grounded = try #require(MacToolbox.all(timers: TimerStore(file: file), transform: { false }, transformCharacter: .crab).first { $0.name == "transform_into_shell" })
        await #expect(throws: ToolError.self) { try await grounded.run([:]) }
    }

    @Test func switchingCharacterStartsAFreshSession() {
        let a = ConversationSettings(model: "m", effort: "low")
        var b = a
        b.character = .crab
        #expect(a.character == .drone)
        #expect(a != b)
    }
}
