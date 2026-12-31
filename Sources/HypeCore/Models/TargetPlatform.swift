import Foundation

/// Deployment platforms a stack can target.
///
/// `iPhone` and `iPad` are intentionally separate even though both are iOS
/// family runtimes: their default form factors, safe areas, and layout
/// expectations are different enough that Hype treats them as distinct design
/// targets.
public enum HypeTargetPlatform: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case macOS
    case iPhone
    case iPad
    case tvOS

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .macOS: return "macOS"
        case .iPhone: return "iPhone"
        case .iPad: return "iPad"
        case .tvOS: return "tvOS"
        }
    }

    public var defaultProfileId: String {
        switch self {
        case .macOS: return "macos-default"
        case .iPhone: return "iphone-portrait"
        case .iPad: return "ipad-portrait"
        case .tvOS: return "tvos-1080p"
        }
    }

    public static func parse(_ raw: String) -> HypeTargetPlatform? {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch normalized {
        case "macos", "mac":
            return .macOS
        case "iphone", "iosphone":
            return .iPhone
        case "ipad", "iospad":
            return .iPad
        case "tvos", "tv":
            return .tvOS
        default:
            return nil
        }
    }

    public static func parseList(_ raw: String) -> [HypeTargetPlatform]? {
        let platforms = raw
            .split { $0 == "," || $0 == ";" || $0 == " " || $0 == "\n" || $0 == "\t" }
            .map(String.init)
        guard !platforms.isEmpty else { return nil }
        let parsed = platforms.compactMap(parse)
        guard parsed.count == platforms.count else { return nil }
        return parsed
    }
}

public enum HypeTargetOrientation: String, Codable, CaseIterable, Sendable, Hashable {
    case portrait
    case landscape
    case resizable
}

public enum HypeInputModel: String, Codable, CaseIterable, Sendable, Hashable {
    case pointerKeyboard
    case touch
    case focusRemote
}

public enum TargetLayoutPolicy: String, Codable, CaseIterable, Sendable, Hashable {
    /// Preserve persisted absolute coordinates, only offsetting into target safe areas.
    case fixed
    /// Uniformly scale the authored card into the target safe area and center it.
    case scaleToFit
    /// Scale X and Y independently so the authored card fills the target safe area.
    case stretchToFill
    /// Preserve control sizes and relative positions, then honor explicit pins.
    case adaptive

    public static func parse(_ raw: String) -> TargetLayoutPolicy? {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch normalized {
        case "adaptive", "adapt":
            return .adaptive
        case "fixed", "absolute":
            return .fixed
        case "scaletofit", "fit", "uniform":
            return .scaleToFit
        case "stretchtofill", "stretch", "fill":
            return .stretchToFill
        default:
            return nil
        }
    }
}

public struct HypeSafeAreaInsets: Codable, Sendable, Equatable {
    public var top: Double
    public var left: Double
    public var bottom: Double
    public var right: Double

    public init(top: Double = 0, left: Double = 0, bottom: Double = 0, right: Double = 0) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }
}

public struct HypeDeviceProfile: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var platform: HypeTargetPlatform
    public var displayName: String
    public var width: Int
    public var height: Int
    public var orientation: HypeTargetOrientation
    public var inputModel: HypeInputModel
    public var safeArea: HypeSafeAreaInsets
    public var scale: Double

    public init(
        id: String,
        platform: HypeTargetPlatform,
        displayName: String,
        width: Int,
        height: Int,
        orientation: HypeTargetOrientation,
        inputModel: HypeInputModel,
        safeArea: HypeSafeAreaInsets = HypeSafeAreaInsets(),
        scale: Double = 1
    ) {
        self.id = id
        self.platform = platform
        self.displayName = displayName
        self.width = width
        self.height = height
        self.orientation = orientation
        self.inputModel = inputModel
        self.safeArea = safeArea
        self.scale = scale
    }
}

public extension HypeDeviceProfile {
    /// Standalone Mac windows start at the authored size. The catalog's
    /// 800 × 600 default is only a starting point for new documents.
    func sizedForCanvas(_ stack: Stack) -> Self {
        guard platform == .macOS else { return self }
        var result = self
        result.width = max(1, stack.width)
        result.height = max(1, stack.height)
        result.displayName = "Mac"
        return result
    }

    var deviceName: String {
        displayName.replacingOccurrences(of: " Landscape", with: "").replacingOccurrences(of: " Portrait", with: "")
    }

    var rotated: Self? {
        guard inputModel == .touch else { return nil }
        let suffix = orientation == .portrait ? "-landscape" : "-portrait"
        return HypeDeviceProfileCatalog.profile(id: String(id.dropLast(orientation.rawValue.count + 1)) + suffix)
    }

    var usableWidth: Int { max(1, width - Int((safeArea.left + safeArea.right).rounded())) }
    var usableHeight: Int { max(1, height - Int((safeArea.top + safeArea.bottom).rounded())) }
}

public enum HypeDeviceProfileCatalog {
    // Logical points from CoreSimulator. Insets are for full-screen windows
    // with system bars visible. Runtime windows always supply their live bounds.
    public static let standardProfiles: [HypeDeviceProfile] = {
        var profiles = [
            HypeDeviceProfile(id: "macos-default", platform: .macOS, displayName: "macOS Default Card",
                              width: 800, height: 600, orientation: .resizable, inputModel: .pointerKeyboard)
        ]
        func mobile(_ id: String, _ name: String, _ width: Int, _ height: Int, top: Double = 32,
                    portrait: HypeSafeAreaInsets? = nil, landscape: HypeSafeAreaInsets? = nil) {
            let phone = id.hasPrefix("iphone")
            let tall = portrait ?? HypeSafeAreaInsets(top: top, bottom: phone ? 34 : 20)
            let wide = landscape ?? (phone ? HypeSafeAreaInsets(left: top, bottom: 20, right: top) : tall)
            for rotated in [false, true] {
                profiles.append(HypeDeviceProfile(
                    id: id + (rotated ? "-landscape" : "-portrait"), platform: phone ? .iPhone : .iPad,
                    displayName: name + (rotated ? " Landscape" : " Portrait"),
                    width: rotated ? height : width, height: rotated ? width : height,
                    orientation: rotated ? .landscape : .portrait, inputModel: .touch,
                    safeArea: rotated ? wide : tall, scale: phone ? 3 : 2
                ))
            }
        }
        mobile("iphone", "iPhone", 393, 852, top: 59)
        mobile("ipad", "iPad", 820, 1180)
        mobile("iphone-18-pro", "iPhone 18 Pro", 402, 874, top: 62)
        mobile("iphone-18-pro-max", "iPhone 18 Pro Max", 440, 956, top: 62)
        mobile("iphone-duo", "iPhone Duo", 466, 678, portrait: .init(bottom: 34, right: 84),
               landscape: .init(left: 84, bottom: 34))
        mobile("iphone-17-pro", "iPhone 17 Pro", 402, 874, top: 62)
        mobile("iphone-17-pro-max", "iPhone 17 Pro Max", 440, 956, top: 62)
        mobile("iphone-air", "iPhone Air", 420, 912, top: 68)
        mobile("iphone-17", "iPhone 17", 402, 874, top: 62)
        mobile("iphone-17e", "iPhone 17e", 390, 844, top: 47)
        mobile("iphone-16", "iPhone 16", 393, 852, top: 59)
        mobile("iphone-16-plus", "iPhone 16 Plus", 430, 932, top: 59)
        mobile("ipad-pro-13-m5", "iPad Pro 13-inch (M5)", 1032, 1376)
        mobile("ipad-pro-11-m5", "iPad Pro 11-inch (M5)", 834, 1210)
        mobile("ipad-air-13-m4", "iPad Air 13-inch (M4)", 1024, 1366)
        mobile("ipad-air-11-m4", "iPad Air 11-inch (M4)", 820, 1180)
        mobile("ipad-a16", "iPad (A16)", 820, 1180)
        mobile("ipad-mini-a20-pro", "iPad mini (A20 Pro)", 756, 1158)
        mobile("ipad-mini-a17-pro", "iPad mini (A17 Pro)", 744, 1133)
        profiles.append(HypeDeviceProfile(
            id: "tvos-1080p", platform: .tvOS, displayName: "tvOS 1080p",
            width: 1920, height: 1080, orientation: .landscape, inputModel: .focusRemote,
            safeArea: .init(top: 60, left: 80, bottom: 60, right: 80)
        ))
        return profiles
    }()

    public static func profile(id: String) -> HypeDeviceProfile? {
        standardProfiles.first { $0.id == id }
    }

    public static func defaultProfile(for platform: HypeTargetPlatform) -> HypeDeviceProfile {
        profile(id: platform.defaultProfileId) ?? standardProfiles[0]
    }

    public static func profiles(for platforms: [HypeTargetPlatform]) -> [HypeDeviceProfile] {
        let selected = Set(platforms)
        return standardProfiles.filter { selected.contains($0.platform) }
    }
}

public struct StackDeploymentTargets: Codable, Sendable, Equatable {
    public var selectedPlatforms: [HypeTargetPlatform]
    public var primaryPlatform: HypeTargetPlatform
    public var designProfileId: String?
    public var selectionPromptAcknowledged: Bool
    public var supportedOrientations: [HypeTargetOrientation]
    /// The active layout policy for this deployment target set.
    ///
    /// This property stores the value verbatim at decode time — the caller is
    /// responsible for clamping or defaulting via `clampedLayoutPolicy(_:)` or
    /// `defaultedLayoutPolicy(_:)` at mutation sites. Do not apply policy
    /// normalization inside `init`, `decode`, or `normalize()`.
    public var layoutPolicy: TargetLayoutPolicy

    public init(
        selectedPlatforms: [HypeTargetPlatform] = [.macOS],
        primaryPlatform: HypeTargetPlatform = .macOS,
        designProfileId: String? = nil,
        selectionPromptAcknowledged: Bool = false,
        supportedOrientations: [HypeTargetOrientation] = [.resizable],
        layoutPolicy: TargetLayoutPolicy = .fixed
    ) {
        self.selectedPlatforms = Self.normalized(selectedPlatforms)
        self.primaryPlatform = self.selectedPlatforms.contains(primaryPlatform) ? primaryPlatform : self.selectedPlatforms[0]
        self.designProfileId = designProfileId
        self.selectionPromptAcknowledged = selectionPromptAcknowledged
        self.supportedOrientations = supportedOrientations.isEmpty ? [.resizable] : supportedOrientations
        self.layoutPolicy = layoutPolicy
    }

    enum CodingKeys: String, CodingKey {
        case selectedPlatforms
        case primaryPlatform
        case designProfileId
        case selectionPromptAcknowledged
        case supportedOrientations
        case layoutPolicy
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        selectedPlatforms = try c.decodeIfPresent([HypeTargetPlatform].self, forKey: .selectedPlatforms) ?? [.macOS]
        primaryPlatform = try c.decodeIfPresent(HypeTargetPlatform.self, forKey: .primaryPlatform) ?? .macOS
        designProfileId = try c.decodeIfPresent(String.self, forKey: .designProfileId)
        selectionPromptAcknowledged = try c.decodeIfPresent(Bool.self, forKey: .selectionPromptAcknowledged) ?? false
        supportedOrientations = try c.decodeIfPresent([HypeTargetOrientation].self, forKey: .supportedOrientations) ?? [.resizable]
        layoutPolicy = try c.decodeIfPresent(TargetLayoutPolicy.self, forKey: .layoutPolicy) ?? .fixed
        normalize()
    }

    public static func macOSDefault(selectionPromptAcknowledged: Bool) -> StackDeploymentTargets {
        StackDeploymentTargets(selectionPromptAcknowledged: selectionPromptAcknowledged)
    }

    public static func automationDefault(
        selectedPlatforms: [HypeTargetPlatform] = [.macOS],
        primaryPlatform: HypeTargetPlatform? = nil
    ) -> StackDeploymentTargets {
        let normalized = normalized(selectedPlatforms)
        return StackDeploymentTargets(
            selectedPlatforms: normalized,
            primaryPlatform: primaryPlatform.flatMap { normalized.contains($0) ? $0 : nil } ?? normalized[0],
            selectionPromptAcknowledged: true
        )
    }

    public var primaryProfile: HypeDeviceProfile {
        if let designProfileId, let profile = HypeDeviceProfileCatalog.profile(id: designProfileId),
           profile.platform == primaryPlatform { return profile }
        return HypeDeviceProfileCatalog.defaultProfile(for: primaryPlatform)
    }

    public var selectedProfiles: [HypeDeviceProfile] {
        HypeDeviceProfileCatalog.profiles(for: selectedPlatforms)
    }

    public mutating func normalize() {
        selectedPlatforms = Self.normalized(selectedPlatforms)
        if !selectedPlatforms.contains(primaryPlatform) {
            primaryPlatform = selectedPlatforms[0]
        }
        if let designProfileId, primaryProfile.id != designProfileId { self.designProfileId = nil }
        if supportedOrientations.isEmpty {
            supportedOrientations = [.resizable]
        }
    }

    private static func normalized(_ platforms: [HypeTargetPlatform]) -> [HypeTargetPlatform] {
        let unique = Array(Set(platforms.isEmpty ? [.macOS] : platforms))
        return HypeTargetPlatform.allCases.filter { unique.contains($0) }
    }

    // MARK: - Layout policy helpers

    /// Returns the layout policy clamped to what this target selection permits.
    ///
    /// When the selected platforms are exclusively macOS (resizable window with
    /// no fixed safe area to scale into), `.scaleToFit` and `.stretchToFill`
    /// are not meaningful, so the policy is clamped to `.fixed`. Any other
    /// platform combination respects the requested policy unchanged.
    ///
    /// **Caller contract**: invoke this at mutation sites only — do NOT call
    /// from `init`, `decode`, or `normalize()`. Loaded documents must decode
    /// their stored policy verbatim.
    public func clampedLayoutPolicy(_ requested: TargetLayoutPolicy) -> TargetLayoutPolicy {
        if selectedPlatforms == [.macOS] {
            return .fixed
        }
        return requested
    }

    /// Returns the layout policy defaulted for multi-target authoring.
    ///
    /// Applies the same macOS-only clamp as `clampedLayoutPolicy`, then
    /// additionally promotes `.fixed` to `.scaleToFit` when more than one
    /// platform is selected — a convenient default that prevents authored
    /// parts from overflowing smaller target safe areas.
    ///
    /// Use this only in layout-authoring tools (e.g. HIG layout apply) where
    /// the multi-target → scaleToFit contract is a known convenience. For
    /// explicit user-driven policy changes, use `clampedLayoutPolicy` instead.
    ///
    /// **Caller contract**: same as `clampedLayoutPolicy` — mutation sites only.
    public func defaultedLayoutPolicy(_ requested: TargetLayoutPolicy) -> TargetLayoutPolicy {
        let clamped = clampedLayoutPolicy(requested)
        if selectedPlatforms.count > 1, clamped == .fixed {
            return .scaleToFit
        }
        return clamped
    }
}

public extension Stack {
    /// Default device used when no live window or explicit preview overrides it.
    func deploymentProfile(for platform: HypeTargetPlatform) -> HypeDeviceProfile {
        var targets = deploymentTargets
        targets.normalize()
        let profile = platform == targets.primaryPlatform
            ? targets.primaryProfile : HypeDeviceProfileCatalog.defaultProfile(for: platform)
        return profile.sizedForCanvas(self)
    }
}

public enum PartTargetAvailability: String, Codable, Sendable, Equatable {
    case native
    case emulated
    case unsupported

    public var isUsable: Bool {
        self == .native || self == .emulated
    }
}

public struct PartTargetSupport: Codable, Sendable, Equatable {
    public var partType: PartType
    public var platform: HypeTargetPlatform
    public var availability: PartTargetAvailability
    public var reason: String

    public init(
        partType: PartType,
        platform: HypeTargetPlatform,
        availability: PartTargetAvailability,
        reason: String = ""
    ) {
        self.partType = partType
        self.platform = platform
        self.availability = availability
        self.reason = reason
    }
}

/// Conservative target compatibility catalog used by both UI and AI tools.
///
/// The default rule is strict: a part appears in the object palette only when
/// it is usable on every selected deployment target. tvOS is intentionally
/// narrower because its focus-remote interaction model does not support
/// arbitrary pointer, drag, or text-entry controls the same way macOS/iOS do.
public enum PartAvailabilityCatalog {
    public static func support(for partType: PartType, on platform: HypeTargetPlatform) -> PartTargetSupport {
        switch platform {
        case .macOS:
            return PartTargetSupport(partType: partType, platform: platform, availability: macOSAvailability(partType))
        case .iPhone, .iPad:
            return PartTargetSupport(
                partType: partType,
                platform: platform,
                availability: iOSFamilyAvailability(partType),
                reason: TargetRuntimeAdapterCatalog.supportReason(for: partType, on: platform)
            )
        case .tvOS:
            return tvOSSupport(partType)
        }
    }

    public static func supports(_ partType: PartType, across platforms: [HypeTargetPlatform]) -> Bool {
        let targets = platforms.isEmpty ? [.macOS] : platforms
        return targets.allSatisfy { support(for: partType, on: $0).availability.isUsable }
    }

    public static func unsupportedReasons(for partType: PartType, across platforms: [HypeTargetPlatform]) -> [String] {
        let targets = platforms.isEmpty ? [.macOS] : platforms
        return targets
            .map { support(for: partType, on: $0) }
            .filter { !$0.availability.isUsable }
            .map { "\($0.platform.displayName): \($0.reason)" }
    }

    private static func macOSAvailability(_ partType: PartType) -> PartTargetAvailability {
        TargetRuntimeAdapterCatalog.availability(for: partType, on: .macOS)
    }

    private static func iOSFamilyAvailability(_ partType: PartType) -> PartTargetAvailability {
        TargetRuntimeAdapterCatalog.availability(for: partType, on: .iPhone)
    }

    private static func tvOSSupport(_ partType: PartType) -> PartTargetSupport {
        PartTargetSupport(
            partType: partType,
            platform: .tvOS,
            availability: TargetRuntimeAdapterCatalog.availability(for: partType, on: .tvOS),
            reason: TargetRuntimeAdapterCatalog.supportReason(for: partType, on: .tvOS)
        )
    }
}
