import Testing
import Foundation
@testable import HypeCore

@Suite("AI thinking level and streamed replies")
struct HypeAIReasoningTests {

    @Test("thinking levels map to Ollama's reasoning_effort and native think values")
    func levelMapping() {
        #expect(HypeAIReasoning.off.ollamaReasoningEffort == "none")
        #expect(HypeAIReasoning.light.ollamaReasoningEffort == "low")
        #expect(HypeAIReasoning.full.ollamaReasoningEffort == nil)
        #expect(HypeAIReasoning.off.ollamaNativeThink as? Bool == false)
        #expect(HypeAIReasoning.light.ollamaNativeThink as? String == "low")
        #expect(HypeAIReasoning.full.ollamaNativeThink == nil)
    }

    @Test("the default level is Light and an unknown stored value falls back to it")
    func defaultLevel() {
        let defaults = UserDefaults(suiteName: "HypeAIReasoningTests-\(UUID().uuidString)")!
        #expect(HypeAIReasoning.current(defaults: defaults) == .light)
        defaults.set("bogus", forKey: HypeAIReasoning.defaultsKey)
        #expect(HypeAIReasoning.current(defaults: defaults) == .light)
        defaults.set("off", forKey: HypeAIReasoning.defaultsKey)
        #expect(HypeAIReasoning.current(defaults: defaults) == .off)
    }

    @Test("the Ollama client sends the configured level as reasoning_effort")
    func configurationCarriesEffort() {
        let config = OpenAIChatCompletionsClient.Configuration.ollama(
            host: "localhost", port: "11434", model: "m", contextWindowTokens: 4096, reasoningEffort: "low"
        )
        #expect(config.reasoningEffort == "low")
    }

    @Test("stream deltas separate reasoning from content")
    func streamDeltaParsing() {
        let thinking = #"{"choices":[{"index":0,"delta":{"role":"assistant","content":"","reasoning":"Let me"}}]}"#
        let writing = #"{"choices":[{"index":0,"delta":{"content":"on mouseUp"}}]}"#
        let a = OpenAIChatCompletionsClient.streamDelta(thinking)
        #expect(a?.reasoning == "Let me")
        #expect(a?.content == "")
        let b = OpenAIChatCompletionsClient.streamDelta(writing)
        #expect(b?.content == "on mouseUp")
        #expect(b?.reasoning == "")
        #expect(OpenAIChatCompletionsClient.streamDelta("not json") == nil)
    }

    @Test("inline <think> blocks are removed from a streamed reply")
    func thinkBlocksStripped() {
        let cleaned = OpenAIChatCompletionsClient.extractThinkingBlocks(from: "<think>plan</think>\nanswer")
        #expect(cleaned.content == "answer")
        #expect(cleaned.thinking == "plan")
    }
}
