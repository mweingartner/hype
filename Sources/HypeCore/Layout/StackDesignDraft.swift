import Foundation

/// Local, cancellable setup state. A profile is a starting size, not an
/// instruction to resize the document when its target list changes.
public struct StackDesignDraft {
    public enum Resize: String, CaseIterable, Sendable {
        case keep = "Keep Current Size"
        case canvas = "Resize Canvas"
        case fit = "Resize and Fit Parts"
    }

    public let isNew: Bool
    public let originalWidth: Int
    public let originalHeight: Int
    public private(set) var profile: HypeDeviceProfile
    public private(set) var custom: Bool
    public var widthText: String
    public var heightText: String
    public var additional: Set<HypeTargetPlatform>
    public var resize: Resize
    public var policy: TargetLayoutPolicy
    private var chosePolicy: Bool
    private var profileChosen: Bool

    public init(stack: Stack) {
        let targets = stack.deploymentTargets
        isNew = !targets.selectionPromptAcknowledged
        originalWidth = stack.width
        originalHeight = stack.height
        widthText = String(stack.width)
        heightText = String(stack.height)
        profile = targets.primaryProfile
        custom = targets.primaryPlatform == .macOS && (stack.width != 800 || stack.height != 600)
        additional = Set(targets.selectedPlatforms).subtracting([targets.primaryPlatform])
        resize = isNew ? .canvas : .keep
        policy = targets.layoutPolicy
        chosePolicy = !isNew
        profileChosen = targets.designProfileId != nil
    }

    public var platforms: [HypeTargetPlatform] {
        HypeTargetPlatform.allCases.filter { $0 == profile.platform || additional.contains($0) }
    }

    public var effectivePolicy: TargetLayoutPolicy {
        platforms == [.macOS] ? .fixed : (!chosePolicy ? .adaptive : policy)
    }

    public mutating func choosePolicy(_ policy: TargetLayoutPolicy) {
        self.policy = policy
        chosePolicy = true
    }

    public mutating func select(_ next: HypeDeviceProfile, custom: Bool = false) {
        if !isNew, next.platform != profile.platform { additional.insert(profile.platform) }
        profile = next
        self.custom = custom
        profileChosen = !custom
        additional.remove(next.platform)
    }

    public var width: Int { custom ? Int(widthText) ?? 0 : profile.usableWidth }
    public var height: Int { custom ? Int(heightText) ?? 0 : profile.usableHeight }
    public var isValid: Bool {
        resize == .keep || !custom || ((64...8192).contains(width) && (64...8192).contains(height))
    }

    public func applying(to original: HypeDocument) -> HypeDocument {
        guard isValid else { return original }
        var result = original
        let touch = platforms.contains(.iPhone) || platforms.contains(.iPad)
        var orientations: [HypeTargetOrientation] = []
        if touch { orientations.append(.portrait) }
        if touch || platforms.contains(.tvOS) { orientations.append(.landscape) }
        if platforms.contains(.macOS) { orientations.append(.resizable) }
        result.stack.deploymentTargets = .init(
            selectedPlatforms: platforms, primaryPlatform: profile.platform,
            designProfileId: profileChosen ? profile.id : nil, selectionPromptAcknowledged: true,
            supportedOrientations: orientations, layoutPolicy: effectivePolicy
        )
        guard resize != .keep, width != originalWidth || height != originalHeight else { return result }
        result.stack.width = width
        result.stack.height = height
        guard resize == .fit, originalWidth > 0, originalHeight > 0 else { return result }
        let scale = min(Double(width) / Double(originalWidth), Double(height) / Double(originalHeight))
        let dx = (Double(width) - Double(originalWidth) * scale) / 2
        let dy = (Double(height) - Double(originalHeight) * scale) / 2
        for i in result.parts.indices {
            result.parts[i].left = result.parts[i].left * scale + dx
            result.parts[i].top = result.parts[i].top * scale + dy
            result.parts[i].width *= scale
            result.parts[i].height *= scale
            result.parts[i].textSize *= scale
        }
        // Pins to the canvas retain their authored margins. Distances within
        // a group follow the group when the author explicitly scales parts.
        for i in result.constraints.indices where result.constraints[i].targetType != .canvas {
            result.constraints[i].distance *= scale
        }
        return result
    }
}
