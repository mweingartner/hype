import SwiftUI
import HypeCore

/// Compact "Thinking: Light" menu shared by Script AI and the AI assistant.
/// Thinking models can spend minutes reasoning before they answer; this
/// trades depth for speed for every Ollama request Hype makes.
struct AIThinkingMenu: View {
    @AppStorage(HypeAIReasoning.defaultsKey) private var reasoningRaw: String = HypeAIReasoning.defaultLevel.rawValue
    var isDisabled = false

    private var level: HypeAIReasoning {
        HypeAIReasoning(rawValue: reasoningRaw) ?? HypeAIReasoning.defaultLevel
    }

    var body: some View {
        Menu {
            Picker("Thinking", selection: $reasoningRaw) {
                ForEach(HypeAIReasoning.allCases) { option in
                    Text(option.title).tag(option.rawValue)
                }
            }
            .pickerStyle(.inline)
            Divider()
            Text(level.help)
        } label: {
            Label("Thinking: \(level.title)", systemImage: "brain")
                .font(.system(size: 11))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(isDisabled)
        .help("How long a thinking model may reason before it answers (Ollama). Off is fastest; Full can take minutes. Now: \(level.help)")
        .accessibilityLabel("Thinking: \(level.title)")
        .accessibilityIdentifier("ai.thinking")
    }
}
