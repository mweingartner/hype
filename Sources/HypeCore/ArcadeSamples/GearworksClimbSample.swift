import Foundation
#if canImport(AppKit)
import AppKit
#endif

public enum GearworksClimbSample {
    static let art: [ArcadeArtSpec] = []
    static func nodes(repository: AssetRepository) -> [HypeNodeSpec] { [] }
    public static var script: String { "on sceneDidLoad\nend sceneDidLoad" }
    #if canImport(AppKit)
    static func drawFallback(_ name: String, in rect: CGRect) {}
    #endif
}
