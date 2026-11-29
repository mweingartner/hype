import Foundation

/// Context-window size Hype asks Ollama to load models with.
///
/// Ollama does not size a model's context from the model's own maximum: it
/// uses a VRAM-based default (e.g. 262,144 tokens on a 128 GB Mac) unless a
/// request supplies `options.num_ctx` **when the model is loaded**. Hype's
/// chat traffic goes through Ollama's OpenAI-compatible endpoint, which
/// ignores `options`, so a model loaded by a chat request silently gets the
/// default window. `ensureLoaded` closes that gap: before Ollama requests it
/// checks `/api/ps` and, if the model is not resident with the requested
/// window, loads it through the native `/api/generate` endpoint with
/// `num_ctx`. Every native request Hype sends carries the same `num_ctx`, so
/// Ollama never reloads the model with a smaller window.
///
/// The default is 1,048,576 tokens (1M). The requested size is clamped to the
/// model's own trained context length (from `/api/show`), so smaller models
/// load at their maximum instead of failing.
public enum OllamaContextWindow {
    /// `UserDefaults` override for the requested window, in tokens.
    public static let defaultsKey = "hype.ollama.contextWindowTokens"
    /// 1M tokens.
    public static let defaultTokens = 1_048_576

    public static func configuredTokens(defaults: UserDefaults = .standard) -> Int {
        let value = defaults.integer(forKey: defaultsKey)
        return value > 0 ? value : defaultTokens
    }

    /// `options` payload for native Ollama requests.
    public static func options(tokens: Int) -> [String: Any] {
        ["num_ctx": tokens]
    }

    /// Prompt budget (tokens) to trim conversations to for a window of
    /// `tokens`: 90% of the window, leaving room for the model's reply.
    public static func promptBudgetTokens(forWindow tokens: Int) -> Int {
        Int(Double(tokens) * 0.9)
    }

    // MARK: - Ensuring the loaded window

    private actor State {
        var maxContextByModel: [String: Int] = [:]
        var thinkingByModel: [String: Bool] = [:]
        var lastVerified: [String: Date] = [:]

        func supportsThinking(_ model: String) -> Bool? { thinkingByModel[model] }
        func setSupportsThinking(_ value: Bool, for model: String) { thinkingByModel[model] = value }

        func maxContext(for model: String) -> Int? { maxContextByModel[model] }
        func setMaxContext(_ value: Int, for model: String) { maxContextByModel[model] = value }
        func recentlyVerified(_ key: String, within interval: TimeInterval) -> Bool {
            guard let date = lastVerified[key] else { return false }
            return Date().timeIntervalSince(date) < interval
        }
        func markVerified(_ key: String) { lastVerified[key] = Date() }
    }

    private static let state = State()

    /// Make sure `model` is resident in Ollama with (at least) the requested
    /// window. Never throws: on any failure the request proceeds with
    /// whatever Ollama has loaded, and the problem is logged.
    public static func ensureLoaded(
        baseURL: URL,
        model: String,
        requestedTokens: Int,
        session: URLSession = .shared,
        keepAlive: String = "30m"
    ) async {
        let key = "\(baseURL.absoluteString)|\(model)|\(requestedTokens)"
        // `/api/ps` is cheap, but a chat turn can issue many requests in a
        // row; re-verify at most every 20 seconds.
        if await state.recentlyVerified(key, within: 20) { return }

        let target = await targetTokens(baseURL: baseURL, model: model, requested: requestedTokens, session: session)
        if let loaded = await loadedContextLength(baseURL: baseURL, model: model, session: session), loaded >= target {
            await state.markVerified(key)
            return
        }

        // Load (or reload) through the native endpoint, which honors
        // `num_ctx` at load time. An empty prompt is a pure load.
        var request = URLRequest(url: baseURL.appendingPathComponent("api/generate"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 900  // a cold load of a large model can be slow
        let body: [String: Any] = [
            "model": model,
            "prompt": "",
            "stream": false,
            "keep_alive": keepAlive,
            "options": options(tokens: target),
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (_, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                await state.markVerified(key)
                HypeLogger.shared.info("Loaded \(model) with a \(target)-token context window", source: "Ollama")
            } else {
                HypeLogger.shared.error("Ollama refused to load \(model) with num_ctx \(target)", source: "Ollama")
            }
        } catch {
            HypeLogger.shared.error("Could not load \(model) with num_ctx \(target): \(error.localizedDescription)", source: "Ollama")
        }
    }

    /// The requested window clamped to the model's trained context length.
    static func targetTokens(baseURL: URL, model: String, requested: Int, session: URLSession) async -> Int {
        if let cached = await state.maxContext(for: model) {
            return min(requested, cached)
        }
        var request = URLRequest(url: baseURL.appendingPathComponent("api/show"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["model": model])
        guard let (data, _) = try? await session.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return requested
        }
        if let capabilities = json["capabilities"] as? [String] {
            await state.setSupportsThinking(capabilities.contains("thinking"), for: model)
        }
        guard let maxContext = modelMaxContext(fromShowResponse: json) else {
            return requested
        }
        await state.setMaxContext(maxContext, for: model)
        return min(requested, maxContext)
    }

    /// Whether `model` can think (its `/api/show` capabilities include
    /// "thinking"). Sending a thinking level to a model without that
    /// capability can make Ollama reject the request, so callers only send
    /// one when this is true. Unknown (show failed) counts as false.
    public static func supportsThinking(baseURL: URL, model: String, session: URLSession = .shared) async -> Bool {
        if let cached = await state.supportsThinking(model) { return cached }
        var request = URLRequest(url: baseURL.appendingPathComponent("api/show"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["model": model])
        guard let (data, _) = try? await session.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let capabilities = json["capabilities"] as? [String] else {
            return false
        }
        let thinks = capabilities.contains("thinking")
        await state.setSupportsThinking(thinks, for: model)
        return thinks
    }

    /// `<family>.context_length` from an `/api/show` response's `model_info`.
    static func modelMaxContext(fromShowResponse json: [String: Any]) -> Int? {
        guard let info = json["model_info"] as? [String: Any] else { return nil }
        let values = info.compactMap { key, value -> Int? in
            guard key.hasSuffix(".context_length") else { return nil }
            return (value as? Int) ?? (value as? NSNumber)?.intValue
        }
        return values.max()
    }

    /// The context length the model is currently loaded with, if resident.
    static func loadedContextLength(baseURL: URL, model: String, session: URLSession) async -> Int? {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/ps"))
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        guard let (data, _) = try? await session.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return loadedContextLength(fromPSResponse: json, model: model)
    }

    static func loadedContextLength(fromPSResponse json: [String: Any], model: String) -> Int? {
        guard let models = json["models"] as? [[String: Any]] else { return nil }
        let match = models.first { entry in
            (entry["name"] as? String) == model || (entry["model"] as? String) == model
        }
        guard let match else { return nil }
        return (match["context_length"] as? Int) ?? (match["context_length"] as? NSNumber)?.intValue
    }
}
