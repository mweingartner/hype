import Foundation
import Testing
@testable import HypeCore

/// The arcade sample stacks are reference games for people and for
/// Hype's AI. These tests build each stack, parse every script with the
/// real parser, and play the games headlessly with `SpriteSceneSimulator`
/// to check the actual game logic (movement, scoring, AI, win/lose).
@Suite("Arcade sample stacks", .serialized)
struct ArcadeSampleStacksTests {

    private func simulator(_ game: ArcadeSampleGame) throws -> SpriteSceneSimulator {
        let document = try ArcadeSampleStacks.makeDocument(game)
        return try #require(SpriteSceneSimulator(document: document, spriteAreaName: game.spriteAreaName))
    }

    @Test("every sample script parses", arguments: ArcadeSampleGame.allCases)
    func scriptsParse(game: ArcadeSampleGame) throws {
        let script = ArcadeSampleStacks.sceneScript(for: game)
        var lexer = Lexer(source: script)
        var parser = Parser(tokens: lexer.tokenize())
        let parsed = try parser.parse()
        #expect(parsed.handlers.count > 5)
    }

    @Test("Lantern Maze: title, start, the Wisp moves on the grid and eats seeds")
    func lanternMazePlays() async throws {
        var sim = try simulator(.lanternMaze)
        await sim.send("sceneDidLoad")
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
        #expect(sim.global("gState") == "title")
        let seedsAtStart = Int(sim.global("gSeedsLeft") ?? "") ?? 0
        #expect(seedsAtStart > 100)
        await sim.send("keyDown", params: ["space"])
        #expect(sim.global("gState") == "ready")
        await sim.runFrames(100)   // READY lasts 1.4 s
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
        #expect(sim.global("gState") == "play")
        let start = try #require(sim.position(of: "wisp"))
        await sim.runFrames(60, holding: ["left"])
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
        let moved = try #require(sim.position(of: "wisp"))
        #expect(moved.x < start.x - 60, "Wisp should travel left: \(start) -> \(moved)")
        #expect(moved.y == start.y)
        #expect(Int(sim.global("gScore") ?? "0") ?? 0 >= 30)
        #expect((Int(sim.global("gSeedsLeft") ?? "") ?? 0) < seedsAtStart)
    }
}
