import Foundation
import Testing
@testable import HypeCore

@Suite("Ollama context window")
struct OllamaContextWindowTests {

    private func isolatedDefaults() -> UserDefaults {
        let name = "OllamaContextWindowTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("default window is 1M tokens and is overridable")
    func defaultAndOverride() {
        let defaults = isolatedDefaults()
        #expect(OllamaContextWindow.configuredTokens(defaults: defaults) == 1_048_576)
        defaults.set(262_144, forKey: OllamaContextWindow.defaultsKey)
        #expect(OllamaContextWindow.configuredTokens(defaults: defaults) == 262_144)
    }

    @Test("prompt budget follows the Ollama window; other providers keep 128k")
    func activeBudget() {
        let defaults = isolatedDefaults()
        defaults.set("ollama", forKey: HypeAIConfiguration.providerKey)
        let expected = Int(Double(OllamaContextWindow.promptBudgetTokens(forWindow: 1_048_576)) * AIPromptBudget.charactersPerToken)
        #expect(AIPromptBudget.activeBudgetCharacters(defaults: defaults) == expected)
        #expect(expected > 3_000_000)

        defaults.set("openai", forKey: HypeAIConfiguration.providerKey)
        #expect(AIPromptBudget.activeBudgetCharacters(defaults: defaults) == AIPromptBudget.promptBudgetCharacters)
    }

    @Test("model max context is read from /api/show model_info")
    func parsesShowResponse() {
        let json: [String: Any] = ["model_info": ["inkling2_loop.context_length": 1_048_576, "general.architecture": "x"]]
        #expect(OllamaContextWindow.modelMaxContext(fromShowResponse: json) == 1_048_576)
        #expect(OllamaContextWindow.modelMaxContext(fromShowResponse: [:]) == nil)
    }

    @Test("loaded context length is read from /api/ps for the matching model only")
    func parsesPSResponse() {
        let json: [String: Any] = ["models": [
            ["name": "other:7b", "context_length": 8192],
            ["name": "inkling-2-mini:26b-a5b-nvfp4", "model": "inkling-2-mini:26b-a5b-nvfp4", "context_length": 262_144],
        ]]
        #expect(OllamaContextWindow.loadedContextLength(fromPSResponse: json, model: "inkling-2-mini:26b-a5b-nvfp4") == 262_144)
        #expect(OllamaContextWindow.loadedContextLength(fromPSResponse: json, model: "missing") == nil)
    }

    @Test("native Ollama chat requests carry num_ctx")
    func nativeBodyHasNumCtx() throws {
        let body = try OllamaToolClient.requestBodyObject(
            model: "llama3.2",
            messages: [OllamaMessage(role: "user", content: "hi")],
            tools: [],
            format: nil
        )
        let options = body["options"] as? [String: Any]
        #expect(options?["num_ctx"] as? Int == OllamaContextWindow.configuredTokens())
    }

    @Test("Ollama client configuration from preferences requests the configured window")
    func factoryConfiguration() {
        let config = OpenAIChatCompletionsClient.Configuration.ollama(
            host: "localhost", port: "11434", model: "m", contextWindowTokens: 1_048_576
        )
        #expect(config.contextWindowTokens == 1_048_576)
        #expect(config.requestTimeout >= 600)
        #expect(OpenAIChatCompletionsClient.Configuration.ollama(host: "localhost", port: "11434", model: "m").contextWindowTokens == nil)
    }
}
