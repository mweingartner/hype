import Foundation

/// A Hype stack — the top-level document containing backgrounds and cards.
public struct Stack: Identifiable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var width: Int
    public var height: Int
    public var createdAt: Date
    public var modifiedAt: Date
    public var script: String
    /// The default font applied to every newly created button and
    /// field. Settable at runtime via HypeTalk:
    ///   `set the defaultFont of stack to "Helvetica"`
    ///   `put the defaultFont of stack into f`
    /// The value is written into `Part.textFont` at part-creation
    /// time in both the UI tool-drop path and the AI tool-call
    /// path. Existing parts are not retroactively changed —
    /// only new parts pick up the default.
    public var defaultFont: String
    public var networkManifest: StackNetworkManifest
    /// Whether the AI web-asset search feature is allowed for this stack.
    /// Defaults to `false` for all stacks, including those created before
    /// the web-asset feature was introduced (backward-compatible decode).
    /// Toggle in Preferences → Web Asset Search → Current Stack.
    public var webAssetsAllowed: Bool

    /// Whether stack-scoped AI Context Library snippets may be sent to cloud
    /// model providers such as OpenAI. Local Ollama models can use context
    /// without this flag; cloud use is opt-in because attached files may contain
    /// private project rules, source text, or customer assets.
    public var aiContextCloudSharingAllowed: Bool

    /// Whether the Meshy.ai 3D-model-generation feature is enabled for this
    /// stack. Defaults to `false`, including for stacks created before Meshy
    /// support shipped (backward-compatible decode). Toggled in Preferences
    /// → Meshy.ai → Enable for Current Stack, or via the first-run prompt
    /// raised by the Asset Repository's "Generate 3D…" button.
    ///
    /// Gates BOTH the Generate-3D sheet AND any future Meshy AI tool surface
    /// (Phase 2 adds `generate_3d_model_from_text` etc., which must check
    /// this flag exactly the way the web-asset tools check
    /// `webAssetsAllowed`).
    public var meshyEnabled: Bool

    /// Whether Apple Music catalog/library access is enabled for this stack.
    /// This gates MusicKit AI tools and HypeTalk commands because the user's
    /// Apple Music library and playback state are personal data and externally
    /// licensed content.
    public var appleMusicAllowed: Bool

    /// Whether HypeTalk `read from file` and `write to file` commands are
    /// enabled for this stack. Defaults to `false` (opt-in, backward-compatible).
    /// When `false`, all file-access commands throw a script error via
    /// `StubFileAccessProvider`. When `true`, access is confined to a
    /// per-stack sandbox directory by `SandboxedFileAccessProvider`.
    public var fileAccessAllowed: Bool

    /// Whether this stack should open in end-user runtime mode.
    ///
    /// This is stack data, not an application preference: a stack distributed
    /// as a runnable experience should carry that mode with the `.hype` file
    /// instead of inheriting whatever the last local editor window used.
    public var runtimeModeEnabled: Bool

    /// HyperCard-compatible authoring capability level for this stack.
    ///
    /// Defaults to Scripting (5) to preserve Hype's existing full-authoring
    /// behavior for newly created and legacy stacks. Lower values hide or
    /// disable authoring surfaces progressively.
    public var userLevel: Int

    /// The deployment target contract for this stack.
    ///
    /// New stacks default to macOS but must ask the user to confirm/select
    /// targets before normal authoring continues. Existing decoded stacks that
    /// predate this field default to macOS with the prompt already acknowledged
    /// so older documents do not get blocked by the new wizard.
    public var deploymentTargets: StackDeploymentTargets

    /// Runtime AI policy for standalone/deployed stack runtimes.
    ///
    /// This is intentionally separate from the macOS authoring assistant's
    /// provider preferences. Non-macOS deployed targets use this policy to
    /// prefer Apple on-device AI when available and to avoid shipping editor
    /// API keys or local model endpoints inside a runtime app.
    public var runtimeAISettings: RuntimeAISettings

    /// The stack-level theme name. NEVER nil — the cascade
    /// (card → background → stack) needs a guaranteed terminating
    /// reference, so newly-created stacks default to
    /// `BuiltInThemes.fallbackName` ("System"). When a user deletes
    /// a theme that the stack was using, this resets to "System"
    /// rather than going nil. See ThemeResolver.swift for the full
    /// cascade contract.
    public var themeName: String

    private enum CodingKeys: String, CodingKey {
        case id, name, width, height, createdAt, modifiedAt, script
        case defaultFont, networkManifest
        case webAssetsAllowed
        case aiContextCloudSharingAllowed
        case meshyEnabled
        case appleMusicAllowed
        case fileAccessAllowed
        case runtimeModeEnabled
        case userLevel
        case deploymentTargets
        case runtimeAISettings
        case themeName
    }

    public init(
        id: UUID = UUID(),
        name: String = "Untitled",
        width: Int = 800,
        height: Int = 600,
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        script: String = "",
        defaultFont: String = "Apple Braille",
        networkManifest: StackNetworkManifest = StackNetworkManifest(),
        webAssetsAllowed: Bool = false,
        aiContextCloudSharingAllowed: Bool = false,
        meshyEnabled: Bool = false,
        appleMusicAllowed: Bool = false,
        fileAccessAllowed: Bool = false,
        runtimeModeEnabled: Bool = false,
        userLevel: Int = HypeUserLevel.scripting.rawValue,
        deploymentTargets: StackDeploymentTargets = .macOSDefault(selectionPromptAcknowledged: false),
        runtimeAISettings: RuntimeAISettings = .defaultRuntime,
        themeName: String = "System"
    ) {
        self.id = id
        self.name = name
        self.width = width
        self.height = height
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.script = script
        self.defaultFont = defaultFont
        self.networkManifest = networkManifest
        self.webAssetsAllowed = webAssetsAllowed
        self.aiContextCloudSharingAllowed = aiContextCloudSharingAllowed
        self.meshyEnabled = meshyEnabled
        self.appleMusicAllowed = appleMusicAllowed
        self.fileAccessAllowed = fileAccessAllowed
        self.runtimeModeEnabled = runtimeModeEnabled
        self.userLevel = HypeUserLevel.clamped(userLevel).rawValue
        self.deploymentTargets = deploymentTargets
        self.runtimeAISettings = runtimeAISettings
        self.themeName = themeName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Untitled"
        width = try c.decodeIfPresent(Int.self, forKey: .width) ?? 800
        height = try c.decodeIfPresent(Int.self, forKey: .height) ?? 600
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        modifiedAt = try c.decodeIfPresent(Date.self, forKey: .modifiedAt) ?? Date()
        script = try c.decodeIfPresent(String.self, forKey: .script) ?? ""
        defaultFont = try c.decodeIfPresent(String.self, forKey: .defaultFont) ?? "Apple Braille"
        networkManifest = try c.decodeIfPresent(StackNetworkManifest.self, forKey: .networkManifest) ?? StackNetworkManifest()
        // Backward-compatible: pre-v2 stacks have no webAssetsAllowed field.
        webAssetsAllowed = try c.decodeIfPresent(Bool.self, forKey: .webAssetsAllowed) ?? false
        aiContextCloudSharingAllowed = try c.decodeIfPresent(Bool.self, forKey: .aiContextCloudSharingAllowed) ?? false
        // Backward-compatible: pre-Meshy stacks have no meshyEnabled field.
        // Defaults to false (opt-in), matching the existing privacy-on-by-default
        // pattern for webAssetsAllowed.
        meshyEnabled = try c.decodeIfPresent(Bool.self, forKey: .meshyEnabled) ?? false
        appleMusicAllowed = try c.decodeIfPresent(Bool.self, forKey: .appleMusicAllowed) ?? false
        // Backward-compatible: pre-file-access stacks default to disabled (opt-in).
        fileAccessAllowed = try c.decodeIfPresent(Bool.self, forKey: .fileAccessAllowed) ?? false
        // Backward-compatible: pre-runtime-mode stacks open in edit mode.
        runtimeModeEnabled = try c.decodeIfPresent(Bool.self, forKey: .runtimeModeEnabled) ?? false
        // Backward-compatible: pre-userLevel stacks keep full authoring access.
        userLevel = HypeUserLevel.clamped(
            try c.decodeIfPresent(Int.self, forKey: .userLevel) ?? HypeUserLevel.scripting.rawValue
        ).rawValue
        // Backward-compatible: existing stacks are macOS-only and should not be
        // forced through the new-stack target wizard on first open.
        deploymentTargets = try c.decodeIfPresent(StackDeploymentTargets.self, forKey: .deploymentTargets)
            ?? .macOSDefault(selectionPromptAcknowledged: true)
        deploymentTargets.normalize()
        runtimeAISettings = try c.decodeIfPresent(RuntimeAISettings.self, forKey: .runtimeAISettings)
            ?? .defaultRuntime
        runtimeAISettings.normalize()
        // Backward-compatible: pre-theme stacks default to "System".
        themeName = try c.decodeIfPresent(String.self, forKey: .themeName) ?? "System"
    }
}
extension Stack: Equatable {}
