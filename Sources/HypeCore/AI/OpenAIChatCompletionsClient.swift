import Foundation

public actor OpenAIChatCompletionsClient: HypeAIClient {
    public struct Configuration: Sendable, Equatable {
        public var baseURL: URL
        public var apiKey: String?
        public var model: String
        public var providerName: String
        public var chatCompletionsPath: String
        public var modelListPath: String?
        public var keepAlive: String?
        /// Ollama only: the context window (`num_ctx`) to load the model
        /// with. `nil` leaves Ollama's own default in place.
        public var contextWindowTokens: Int?
        /// Sent as `reasoning_effort` when set (Ollama: `none`, `low`,
        /// `medium`, `high`). `nil` leaves the model's default thinking.
        public var reasoningEffort: String?
        public var requestTimeout: TimeInterval
        public var resourceTimeout: TimeInterval

        public init(
            baseURL: URL,
            apiKey: String? = nil,
            model: String,
            providerName: String? = nil,
            chatCompletionsPath: String = "v1/chat/completions",
            modelListPath: String? = nil,
            keepAlive: String? = nil,
            contextWindowTokens: Int? = nil,
            reasoningEffort: String? = nil,
            requestTimeout: TimeInterval = 120,
            resourceTimeout: TimeInterval = 180
        ) {
            self.baseURL = baseURL
            self.apiKey = apiKey
            self.model = model
            self.providerName = providerName ?? (apiKey == nil ? "ollama" : "openai")
            self.chatCompletionsPath = chatCompletionsPath
            self.modelListPath = modelListPath
            self.keepAlive = keepAlive
            self.contextWindowTokens = contextWindowTokens
            self.reasoningEffort = reasoningEffort
            self.requestTimeout = requestTimeout
            self.resourceTimeout = resourceTimeout
        }

        public static let openAI = Configuration(
            baseURL: URL(string: "https://api.openai.com")!,
            model: HypeAIConfiguration.defaultOpenAIModel
        )

        public static func ollama(host: String, port: String, model: String, contextWindowTokens: Int? = nil, reasoningEffort: String? = nil) -> Configuration {
            let baseURL = URL(string: "http://\(host):\(port)")!
            return Configuration(
                baseURL: baseURL,
                apiKey: nil,
                model: model,
                providerName: "ollama",
                keepAlive: "30m",
                contextWindowTokens: contextWindowTokens,
                reasoningEffort: reasoningEffort,
                // Local models answer non-streaming requests in one blob
                // after prompt evaluation; with long-context prompts that
                // can take minutes, so allow far more idle time than a
                // cloud API needs.
                requestTimeout: 900,
                resourceTimeout: 1800
            )
        }

        public static func openAICompatible(
            baseURL: URL,
            apiKey: String? = nil,
            model: String,
            providerName: String,
            chatCompletionsPath: String = "v1/chat/completions",
            modelListPath: String? = nil,
            keepAlive: String? = nil
        ) -> Configuration {
            Configuration(
                baseURL: baseURL,
                apiKey: apiKey,
                model: model,
                providerName: providerName,
                chatCompletionsPath: chatCompletionsPath,
                modelListPath: modelListPath,
                keepAlive: keepAlive
            )
        }
    }

    public enum StreamingError: Error, LocalizedError, Sendable {
        case noAPIKey
        case invalidResponse
        case requestFailed(String)
        case parsingFailed(String)

        public var errorDescription: String? {
            switch self {
            case .noAPIKey: return "API key is required"
            case .invalidResponse: return "Invalid response from server"
            case .requestFailed(let message): return message
            case .parsingFailed(let message): return "Parse error: \(message)"
            }
        }
    }

    private let configuration: Configuration
    private let session: URLSession
    private let logger: HypeLogger

    public init(
        configuration: Configuration,
        session: URLSession? = nil,
        logger: HypeLogger = .shared
    ) {
        self.configuration = configuration
        self.logger = logger

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = configuration.requestTimeout
        config.timeoutIntervalForResource = configuration.resourceTimeout
        config.waitsForConnectivity = false
        self.session = session ?? URLSession(configuration: config)
    }

    public nonisolated var providerName: String {
        configuration.providerName
    }

    public nonisolated var modelName: String {
        configuration.model
    }

    public nonisolated var supportsChatStreaming: Bool { true }

    public func availableModels() async throws -> [String] {
        if let modelListPath = configuration.modelListPath {
            return try await fetchOpenAICompatibleModels(path: modelListPath)
        }

        switch configuration.providerName {
        case "openai":
            return HypeAIConfiguration.openAITextModels
        case "z.ai":
            return HypeAIConfiguration.zAITextModels
        case "minimax":
            return HypeAIConfiguration.miniMaxTextModels
        default:
            break
        }
        return try await fetchOllamaModels()
    }

    private func fetchOpenAICompatibleModels(path: String) async throws -> [String] {
        let url = Self.endpoint(path, baseURL: configuration.baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        Self.applyProviderHeaders(to: &request, configuration: configuration)
        try Self.applyAuthorizationHeader(to: &request, configuration: configuration)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            let errorText = String(data: data, encoding: .utf8) ?? "Unknown error"
            logger.error("Model list request failed: \(Self.describeFailure(response: response, data: data))", source: providerName)
            throw StreamingError.requestFailed(errorText)
        }

        struct ModelListResponse: Decodable {
            struct Model: Decodable {
                let id: String
            }
            let data: [Model]
        }
        return try JSONDecoder().decode(ModelListResponse.self, from: data).data.map(\.id)
    }

    private func fetchOllamaModels() async throws -> [String] {
        let url = Self.endpoint("api/tags", baseURL: configuration.baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw StreamingError.requestFailed("Failed to fetch Ollama models")
        }

        struct TagsResponse: Decodable { let models: [ModelInfo] }
        struct ModelInfo: Decodable { let name: String }
        let decoded = try JSONDecoder().decode(TagsResponse.self, from: data)
        return decoded.models.map { $0.name }
    }

    public func generate(prompt: String, model overrideModel: String?, system: String?) async throws -> String {
        let messages: [OllamaMessage] = [
            system.map { OllamaMessage(role: "system", content: $0) },
            OllamaMessage(role: "user", content: prompt)
        ].compactMap { $0 }

        let requestModel = overrideModel ?? configuration.model
        await ensureOllamaContextWindow(model: requestModel)
        let url = Self.endpoint(configuration.chatCompletionsPath, baseURL: configuration.baseURL)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        Self.applyProviderHeaders(to: &request, configuration: configuration)
        try Self.applyAuthorizationHeader(to: &request, configuration: configuration)

        var body: [String: Any] = [
            "model": requestModel,
            "messages": try Self.messagesToOpenAIFormat(from: messages),
            "stream": false
        ]
        if let effort = effectiveReasoningEffort {
            body["reasoning_effort"] = effort
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            let failure = Self.describeFailure(response: response, data: data)
            logger.error("Generate request failed: \(failure)", source: providerName)
            throw StreamingError.requestFailed(failure)
        }

        let decoded = try decodeChatCompletionsResponse(data)
        return decoded.message.content ?? ""
    }

    public func chat(
        messages: [OllamaMessage],
        tools: [OllamaTool],
        format: OllamaResponseFormat?
    ) async throws -> OllamaChatResponse {
        await ensureOllamaContextWindow(model: configuration.model)
        let url = Self.endpoint(configuration.chatCompletionsPath, baseURL: configuration.baseURL)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        Self.applyProviderHeaders(to: &request, configuration: configuration)
        try Self.applyAuthorizationHeader(to: &request, configuration: configuration)

        let body = try chatCompletionBody(model: configuration.model, messages: messages, tools: tools, stream: false)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        logger.aiInput(describeChatRequest(url: url, model: configuration.model, messages: messages, tools: tools), source: providerName)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            let errorText = String(data: data, encoding: .utf8) ?? "Unknown error"
            logger.error("Chat request failed: \(Self.describeFailure(response: response, data: data))", source: providerName)
            throw StreamingError.requestFailed(errorText)
        }

        let decoded = try decodeChatCompletionsResponse(data)
        logger.aiOutput(describeChatResponse(decoded), source: providerName)
        return decoded
    }

    /// Progress of a streamed completion: how much the model has thought so
    /// far and the reply text received so far.
    public struct CompletionProgress: Sendable, Equatable {
        public var reasoningCharacters: Int
        public var content: String
    }

    /// One chat turn, streamed. Reports progress as reasoning and content
    /// arrive (Ollama's OpenAI endpoint streams thinking in
    /// `delta.reasoning`) and returns the final reply with any inline
    /// `<think>` blocks removed. Streaming keeps a long generation from
    /// tripping idle timeouts and lets the UI show live progress.
    public func streamCompletion(
        messages: [OllamaMessage],
        progress: @escaping @Sendable (CompletionProgress) async -> Void
    ) async throws -> String {
        await ensureOllamaContextWindow(model: configuration.model)
        let url = Self.endpoint(configuration.chatCompletionsPath, baseURL: configuration.baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        Self.applyProviderHeaders(to: &request, configuration: configuration)
        try Self.applyAuthorizationHeader(to: &request, configuration: configuration)
        let body = try chatCompletionBody(model: configuration.model, messages: messages, tools: [], stream: true)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        logger.aiInput(describeChatRequest(url: url, model: configuration.model, messages: messages, tools: []), source: providerName)

        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            var data = Data()
            for try await byte in bytes { data.append(byte); if data.count > 64_000 { break } }
            throw StreamingError.requestFailed(Self.describeFailure(response: response, data: data))
        }

        var state = CompletionProgress(reasoningCharacters: 0, content: "")
        var lastReport = Date.distantPast
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let delta = Self.streamDelta(payload) else { continue }
            state.reasoningCharacters += delta.reasoning.count
            state.content += delta.content
            if Date().timeIntervalSince(lastReport) > 0.12 {
                lastReport = Date()
                await progress(state)
            }
        }
        await progress(state)
        let cleaned = Self.extractThinkingBlocks(from: state.content).content ?? ""
        logger.aiOutput("streamed reply: \(cleaned.count) chars, \(state.reasoningCharacters) reasoning chars", source: providerName)
        return cleaned
    }

    static func streamDelta(_ json: String) -> (content: String, reasoning: String)? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let delta = choices.first?["delta"] as? [String: Any] else { return nil }
        let content = delta["content"] as? String ?? ""
        let reasoning = ["reasoning", "reasoning_content", "thinking"]
            .compactMap { delta[$0] as? String }
            .joined()
        return (content, reasoning)
    }

    public nonisolated func chatStream(messages: [OllamaMessage], tools: [OllamaTool]) -> AsyncStream<String> {
        let config = self.configuration
        let session = self.session
        return AsyncStream { continuation in
            Task {
                do {
                    if let tokens = config.contextWindowTokens {
                        await OllamaContextWindow.ensureLoaded(
                            baseURL: config.baseURL,
                            model: config.model,
                            requestedTokens: tokens,
                            keepAlive: config.keepAlive ?? "30m"
                        )
                    }
                    let url = Self.endpoint(config.chatCompletionsPath, baseURL: config.baseURL)

                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.timeoutInterval = config.requestTimeout
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    Self.applyProviderHeaders(to: &request, configuration: config)
                    guard let token = Self.authorizationTokenForStreaming(configuration: config) else {
                        continuation.finish()
                        return
                    }
                    if !token.isEmpty {
                        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                    }

                    var body: [String: Any] = [
                        "model": config.model,
                        "stream": true,
                        "messages": (try? Self.messagesToOpenAIFormat(from: messages)) ?? []
                    ]

                    if let keepAlive = config.keepAlive {
                        body["keep_alive"] = keepAlive
                    }
                    if let effort = config.reasoningEffort {
                        let sendEffort: Bool
                        if config.contextWindowTokens == nil {
                            sendEffort = true
                        } else {
                            sendEffort = await OllamaContextWindow.supportsThinking(
                                baseURL: config.baseURL, model: config.model, session: session
                            )
                        }
                        if sendEffort { body["reasoning_effort"] = effort }
                    }

                    if !tools.isEmpty {
                        body["tools"] = Self.buildToolsPayload(tools)
                        body["tool_choice"] = "auto"
                    }

                    request.httpBody = try? JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await session.bytes(for: request)

                    guard let httpResponse = response as? HTTPURLResponse,
                          (200..<300).contains(httpResponse.statusCode) else {
                        continuation.finish()
                        return
                    }

                    var buffer = Data()
                    for try await byteChunk in bytes {
                        buffer.append(byteChunk)

                        while let newlineIndex = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                            let lineData = Data(buffer[..<newlineIndex])
                            buffer = Data(buffer[buffer.index(after: newlineIndex)...])

                            guard let line = String(data: lineData, encoding: .utf8),
                                  line.hasPrefix("data: ") else { continue }

                            let jsonString = String(line.dropFirst(6))
                            if jsonString == "[DONE]" {
                                continuation.finish()
                                return
                            }

                            if let token = Self.parseSSEDataStatic(jsonString) {
                                continuation.yield(token)
                            }
                        }
                    }

                    if !buffer.isEmpty, let remaining = String(data: buffer, encoding: .utf8) {
                        for line in remaining.components(separatedBy: "\n") {
                            guard line.hasPrefix("data: ") else { continue }
                            let jsonString = String(line.dropFirst(6))
                            if jsonString == "[DONE]" { break }
                            if let token = Self.parseSSEDataStatic(jsonString) {
                                continuation.yield(token)
                            }
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish()
                }
            }
        }
    }

    private static func parseSSEDataStatic(_ jsonString: String) -> String? {
        guard let data = jsonString.data(using: .utf8) else { return nil }

        do {
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

            if let choices = json?["choices"] as? [[String: Any]],
               let firstChoice = choices.first,
               let delta = firstChoice["delta"] as? [String: Any],
               let content = delta["content"] as? String {
                return content
            }
        } catch {
        }

        return nil
    }

    /// Ollama only: make sure the model is resident with the configured
    /// context window before a request goes out (see `OllamaContextWindow`).
    /// `configuration.reasoningEffort`, but only for models that can think
    /// (sending one to a model without thinking can be rejected).
    private var effectiveReasoningEffort: String?

    private func ensureOllamaContextWindow(model: String) async {
        if let effort = configuration.reasoningEffort, configuration.contextWindowTokens != nil {
            effectiveReasoningEffort = await OllamaContextWindow.supportsThinking(
                baseURL: configuration.baseURL, model: model, session: session
            ) ? effort : nil
        } else {
            effectiveReasoningEffort = configuration.reasoningEffort
        }
        guard let tokens = configuration.contextWindowTokens else { return }
        await OllamaContextWindow.ensureLoaded(
            baseURL: configuration.baseURL,
            model: model,
            requestedTokens: tokens,
            session: session,
            keepAlive: configuration.keepAlive ?? "30m"
        )
    }

    private func chatCompletionBody(
        model: String,
        messages: [OllamaMessage],
        tools: [OllamaTool],
        stream: Bool
    ) throws -> [String: Any] {
        var body: [String: Any] = [
            "model": model,
            "stream": stream
        ]

        if let keepAlive = configuration.keepAlive {
            body["keep_alive"] = keepAlive
        }
        if let effort = effectiveReasoningEffort {
            body["reasoning_effort"] = effort
        }
        if let tokens = configuration.contextWindowTokens {
            // Ignored by Ollama's OpenAI-compatible endpoint today
            // (`ensureOllamaContextWindow` does the real work), but kept so
            // the request states the window it expects.
            body["options"] = OllamaContextWindow.options(tokens: tokens)
        }

        body["messages"] = try Self.messagesToOpenAIFormat(from: messages)

        if !tools.isEmpty {
            body["tools"] = Self.buildToolsPayload(tools)
            body["tool_choice"] = "auto"
        }

        return body
    }

    private static func buildToolsPayload(_ tools: [OllamaTool]) -> [[String: Any]] {
        tools.map { tool in
            [
                "type": tool.type,
                "function": [
                    "name": tool.function.name,
                    "description": tool.function.description,
                    "parameters": [
                        "type": tool.function.parameters.type,
                        "properties": tool.function.parameters.properties.mapValues { prop in
                            var obj: [String: Any] = [
                                "type": prop.type,
                                "description": prop.description
                            ]
                            if let enumValues = prop.enum {
                                obj["enum"] = enumValues
                            }
                            return obj
                        },
                        "required": tool.function.parameters.required
                    ]
                ]
            ]
        }
    }

    private static func messagesToOpenAIFormat(from ollamaMessages: [OllamaMessage]) throws -> [[String: Any]] {
        var messages: [[String: Any]] = []
        var pendingFunctionCalls: [(id: String, name: String, arguments: String)] = []

        for message in ollamaMessages {
            switch message.role {
            case "system":
                messages.append(["role": "system", "content": message.content ?? ""])

            case "assistant":
                var assistantMessage: [String: Any] = ["role": "assistant"]
                if let content = message.content, !content.isEmpty {
                    assistantMessage["content"] = content
                }

                if let toolCalls = message.tool_calls {
                    var calls: [[String: Any]] = []
                    for call in toolCalls {
                        let callId = call.id ?? "call_\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
                        let argumentSummary = call.function.arguments
                            .map { "\($0.key): \($0.value)" }
                            .joined(separator: ", ")
                        pendingFunctionCalls.append((callId, call.function.name, argumentSummary.isEmpty ? "{}" : argumentSummary))
                        calls.append([
                            "id": callId,
                            "type": "function",
                            "function": [
                                "name": call.function.name,
                                "arguments": call.function.arguments.jsonString ?? "{}"
                            ]
                        ])
                    }
                    if !calls.isEmpty {
                        assistantMessage["tool_calls"] = calls
                    }
                }

                messages.append(assistantMessage)

            case "tool":
                guard let content = message.content, !content.isEmpty else { continue }
                if let first = pendingFunctionCalls.first {
                    pendingFunctionCalls.removeFirst()
                    messages.append([
                        "role": "tool",
                        "tool_call_id": first.id,
                        "content": content
                    ])
                } else {
                    messages.append(["role": "user", "content": "Tool result: \(content)"])
                }

            default:
                var userMessage: [String: Any] = ["role": message.role == "assistant" ? "user" : message.role]

                if let images = message.images, !images.isEmpty {
                    var parts: [[String: Any]] = []
                    if let content = message.content, !content.isEmpty {
                        parts.append(["type": "text", "text": content])
                    }
                    for image in images {
                        parts.append([
                            "type": "image_url",
                            "image_url": ["url": "data:image/png;base64,\(image)"]
                        ])
                    }
                    userMessage["content"] = parts
                } else {
                    userMessage["content"] = message.content ?? ""
                }

                messages.append(userMessage)
            }
        }

        if messages.isEmpty {
            messages.append(["role": "user", "content": ""])
        }

        return messages
    }

    private func decodeChatCompletionsResponse(_ data: Data) throws -> OllamaChatResponse {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw StreamingError.invalidResponse
        }

        guard let choices = json["choices"] as? [[String: Any]], let firstChoice = choices.first else {
            throw StreamingError.invalidResponse
        }

        var content: String?
        var thinking: String?
        var toolCalls: [OllamaToolCall] = []

        if let message = firstChoice["message"] as? [String: Any] {
            content = message["content"] as? String
            let taggedThinking = content.map(Self.extractThinkingBlocks)
            if let taggedThinking {
                content = taggedThinking.content
            }
            let explicitThinking = ["reasoning_content", "thinking", "reasoning"]
                .compactMap { message[$0] as? String }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            let thinkingText = [explicitThinking, taggedThinking?.thinking]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n\n")
            thinking = thinkingText.isEmpty ? nil : thinkingText

            if let calls = message["tool_calls"] as? [[String: Any]] {
                for call in calls {
                    guard let function = call["function"] as? [String: Any],
                          let name = function["name"] as? String else { continue }
                    let arguments = (function["arguments"] as? String) ?? "{}"
                    let callId = call["id"] as? String
                    toolCalls.append(OllamaToolCall(
                        id: callId,
                        function: OllamaToolCallFunction(name: name, arguments: parseArguments(arguments))
                    ))
                }
            }
        }

        return OllamaChatResponse(
            message: OllamaMessage(
                role: "assistant",
                content: content,
                thinking: thinking,
                tool_calls: toolCalls.isEmpty ? nil : toolCalls
            ),
            done: true
        )
    }

    private func parseArguments(_ jsonString: String) -> [String: String] {
        guard let data = jsonString.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }

        var result: [String: String] = [:]
        for (key, value) in json {
            if let str = value as? String {
                result[key] = str
            } else if let num = value as? NSNumber {
                result[key] = String(describing: num)
            } else if let dict = value as? [String: Any],
                      let jsonData = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]),
                      let str = String(data: jsonData, encoding: .utf8) {
                result[key] = str
            }
        }
        return result
    }

    static func extractThinkingBlocks(from content: String) -> (content: String?, thinking: String?) {
        var remaining = content
        var blocks: [String] = []

        while let openRange = remaining.range(of: "<think>", options: [.caseInsensitive]),
              let closeRange = remaining.range(of: "</think>", options: [.caseInsensitive], range: openRange.upperBound..<remaining.endIndex) {
            let block = String(remaining[openRange.upperBound..<closeRange.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !block.isEmpty {
                blocks.append(block)
            }
            remaining.removeSubrange(openRange.lowerBound..<closeRange.upperBound)
        }

        let trimmedContent = remaining.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedThinking = blocks.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (
            content: trimmedContent.isEmpty ? nil : trimmedContent,
            thinking: trimmedThinking.isEmpty ? nil : trimmedThinking
        )
    }

    public func preloadModel() async throws {
        if configuration.apiKey != nil { return }

        let url = Self.endpoint("api/generate", baseURL: configuration.baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "model": configuration.model,
            "prompt": "",
            "keep_alive": "30m",
            "stream": false
        ]
        if let tokens = configuration.contextWindowTokens {
            // Load with the full window now so the first chat request
            // neither pays the load nor gets Ollama's smaller default.
            body["options"] = OllamaContextWindow.options(tokens: tokens)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = max(configuration.requestTimeout, 900)

        _ = try await session.data(for: request)
    }

    public func structuredChat<Response: Decodable & Sendable>(
        messages: [OllamaMessage],
        tools: [OllamaTool],
        format: OllamaResponseFormat
    ) async throws -> (response: OllamaChatResponse, decoded: Response) {
        let response = try await chat(messages: messages, tools: tools, format: format)
        let (decoded, _) = try OllamaToolClient.decodeStructuredResponse(Response.self, from: response)
        return (response, decoded)
    }

    private func describeChatRequest(model: String, messages: [OllamaMessage], tools: [OllamaTool]) -> String {
        describeChatRequest(url: Self.endpoint(configuration.chatCompletionsPath, baseURL: configuration.baseURL), model: model, messages: messages, tools: tools)
    }

    private func describeChatRequest(url: URL, model: String, messages: [OllamaMessage], tools: [OllamaTool]) -> String {
        var lines = [
            "POST \(url.absoluteString)",
            "model=\(model)",
            "messages=\(messages.count)",
            "tools=\(tools.map { $0.function.name }.joined(separator: ", "))"
        ]
        for (index, message) in messages.enumerated() {
            lines.append("MESSAGE \(index) \(message.role.uppercased()): \(message.content ?? "(empty)")")
        }
        return lines.joined(separator: "\n")
    }

    private static func describeFailure(response: URLResponse?, data: Data) -> String {
        let status = (response as? HTTPURLResponse).map { "HTTP \($0.statusCode)" } ?? "No HTTP response"
        let body = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(800) ?? ""
        return body.isEmpty ? status : "\(status): \(body)"
    }

    private func describeChatResponse(_ response: OllamaChatResponse) -> String {
        var lines = ["model=\(modelName)", "done=\(response.done)", "CONTENT: \(response.message.content ?? "(empty)")"]
        if let toolCalls = response.message.tool_calls {
            lines.append("TOOL CALLS: \(toolCalls.map { $0.function.name }.joined(separator: ", "))")
        }
        return lines.joined(separator: "\n")
    }

    private static func endpoint(_ path: String, baseURL: URL) -> URL {
        var components = path.split(separator: "/").map(String.init)
        if baseURL.path.split(separator: "/").last == "v1", components.first == "v1" {
            components.removeFirst()
        }
        return components.reduce(baseURL) { url, component in
            url.appendingPathComponent(component)
        }
    }

    private static func applyProviderHeaders(to request: inout URLRequest, configuration: Configuration) {
        if configuration.providerName == HypeAIProvider.zAI.rawValue {
            request.setValue("en-US,en", forHTTPHeaderField: "Accept-Language")
        }
    }

    private static func applyAuthorizationHeader(to request: inout URLRequest, configuration: Configuration) throws {
        if let token = try authorizationToken(configuration: configuration) {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    private static func authorizationToken(configuration: Configuration) throws -> String? {
        if let token = HypeAIConfiguration.normalized(configuration.apiKey) {
            return token
        }
        if requiresAPIKey(configuration) {
            throw StreamingError.noAPIKey
        }
        return nil
    }

    private static func authorizationTokenForStreaming(configuration: Configuration) -> String? {
        if let token = HypeAIConfiguration.normalized(configuration.apiKey) {
            return token
        }
        return requiresAPIKey(configuration) ? nil : ""
    }

    private static func requiresAPIKey(_ configuration: Configuration) -> Bool {
        switch configuration.providerName {
        case HypeAIProvider.openAI.rawValue,
             HypeAIProvider.zAI.rawValue,
             HypeAIProvider.miniMax.rawValue:
            return true
        default:
            return false
        }
    }
}

private extension Dictionary where Key == String, Value == String {
    var jsonString: String? {
        guard let data = try? JSONSerialization.data(withJSONObject: self as [String: Any], options: [.sortedKeys]) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }
}
