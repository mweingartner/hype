import Testing
import AppKit
import SpriteKit
@testable import Hype
@testable import HypeCore

/// `SceneBridge.applyLiveUpdates` reconciles live SKNodes with a script
/// result. `previousSpec` is the live snapshot the dispatch started from,
/// so only what the script changed may be written to the live nodes —
/// simulation-owned state (position, velocity…) must never be stamped
/// back, and spawning must not rebuild the scene.
@MainActor
@Suite("SceneBridge live reconcile")
struct SceneBridgeReconcileTests {

    private let height = 400.0

    private func makeScene(_ nodes: [HypeNodeSpec]) -> (SceneBridge, SKScene, SceneSpec) {
        var spec = SceneSpec(name: "main", size: SizeSpec(width: 400, height: height))
        spec.nodes = nodes
        let scene = SKScene(size: CGSize(width: 400, height: height))
        let bridge = SceneBridge(sceneHeight: height)
        bridge.apply(spec: spec, to: scene, repository: AssetRepository())
        return (bridge, scene, spec)
    }

    private func dynamicBall(vx: Double? = nil, vy: Double? = nil) -> HypeNodeSpec {
        var ball = HypeNodeSpec(name: "ball", nodeType: .sprite, position: PointSpec(x: 100, y: 100), size: SizeSpec(width: 20, height: 20))
        ball.physicsBody = PhysicsBodySpec(bodyType: .circle, velocityX: vx, velocityY: vy)
        return ball
    }

    @Test("velocity the script did not change is never re-stamped (gravity keeps accumulating)")
    func velocityNotRestamped() throws {
        let (bridge, scene, spec) = makeScene([dynamicBall(vx: 50, vy: 0)])
        let node = try #require(bridge.registry.node(for: spec.nodes[0].id))
        // Simulation changed the velocity after the snapshot was taken.
        node.physicsBody?.velocity = CGVector(dx: 50, dy: -180)
        // Script result: same velocity as the snapshot, a label-ish change elsewhere.
        var result = spec
        result.nodes[0].alpha = 0.5
        let rebuild = bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository())
        #expect(rebuild == false)
        #expect(node.physicsBody?.velocity == CGVector(dx: 50, dy: -180))
        #expect(node.alpha == 0.5)
    }

    @Test("velocity the script changed is applied")
    func velocityChangedIsApplied() throws {
        let (bridge, scene, spec) = makeScene([dynamicBall(vx: 50, vy: 0)])
        let node = try #require(bridge.registry.node(for: spec.nodes[0].id))
        var result = spec
        result.nodes[0].physicsBody?.velocityY = 300
        _ = bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository())
        #expect(node.physicsBody?.velocity == CGVector(dx: 50, dy: 300))
    }

    @Test("a position the script did not change is not snapped back")
    func positionNotSnappedBack() throws {
        let (bridge, scene, spec) = makeScene([HypeNodeSpec(name: "walker", nodeType: .sprite, position: PointSpec(x: 10, y: 10), size: SizeSpec(width: 10, height: 10))])
        let node = try #require(bridge.registry.node(for: spec.nodes[0].id))
        node.position = CGPoint(x: 42, y: 300)   // moved by an action / physics
        var result = spec
        result.nodes[0].zPosition = 3
        _ = bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository())
        #expect(node.position == CGPoint(x: 42, y: 300))
        #expect(node.zPosition == 3)
    }

    @Test("a position the script set is applied in Hype coordinates")
    func positionChangedIsApplied() throws {
        let (bridge, scene, spec) = makeScene([HypeNodeSpec(name: "walker", nodeType: .sprite, position: PointSpec(x: 10, y: 10), size: SizeSpec(width: 10, height: 10))])
        let node = try #require(bridge.registry.node(for: spec.nodes[0].id))
        var result = spec
        result.nodes[0].position = PointSpec(x: 150, y: 100)
        _ = bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository())
        #expect(node.position == CGPoint(x: 150, y: height - 100))
    }

    @Test("spawned nodes attach incrementally without rebuilding existing ones")
    func spawnIsIncremental() throws {
        let walker = HypeNodeSpec(name: "walker", nodeType: .sprite, position: PointSpec(x: 10, y: 10), size: SizeSpec(width: 10, height: 10))
        let (bridge, scene, spec) = makeScene([walker])
        let existing = try #require(bridge.registry.node(for: walker.id))
        existing.run(SKAction.moveBy(x: 100, y: 0, duration: 10), withKey: "drift")
        var result = spec
        let bullet = HypeNodeSpec(name: "bullet_1", nodeType: .shape, position: PointSpec(x: 50, y: 50), size: SizeSpec(width: 4, height: 4), shapeSpec: ShapeNodeSpec(shapeType: .circle))
        result.nodes.append(bullet)
        let rebuild = bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository())
        #expect(rebuild == false)
        #expect(bridge.registry.node(for: walker.id) === existing, "existing node kept")
        #expect(existing.action(forKey: "drift") != nil, "its running action is not restarted")
        #expect(bridge.registry.node(for: bullet.id)?.parent === scene)
        #expect(bridge.lastLiveUpdateStats.addedNodeCount == 1)
        #expect(bridge.lastLiveUpdateStats.skippedNodeCount == 1, "the unchanged walker is skipped")
    }

    @Test("removed nodes leave the scene and the registry")
    func removalIsIncremental() throws {
        let a = HypeNodeSpec(name: "a", nodeType: .sprite, size: SizeSpec(width: 4, height: 4))
        let b = HypeNodeSpec(name: "b", nodeType: .sprite, size: SizeSpec(width: 4, height: 4))
        let (bridge, scene, spec) = makeScene([a, b])
        var result = spec
        result.nodes.removeAll { $0.id == a.id }
        let rebuild = bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository())
        #expect(rebuild == false)
        #expect(bridge.registry.node(for: a.id) == nil)
        #expect(scene.children.count == 1)
    }

    @Test("a physics body that appears in the spec is created on the live node")
    func physicsBodyCreatedLive() throws {
        let (bridge, scene, spec) = makeScene([HypeNodeSpec(name: "missile", nodeType: .sprite, size: SizeSpec(width: 6, height: 12))])
        let node = try #require(bridge.registry.node(for: spec.nodes[0].id))
        #expect(node.physicsBody == nil)
        var result = spec
        result.nodes[0].physicsBody = PhysicsBodySpec(bodyType: .rect, affectedByGravity: false, velocityX: 0, velocityY: 200)
        _ = bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository())
        #expect(node.physicsBody != nil)
        #expect(node.physicsBody?.velocity == CGVector(dx: 0, dy: 200))
        #expect(node.physicsBody?.affectedByGravity == false)
        #expect(bridge.lastLiveUpdateStats.rebuiltBodyCount == 1)
        // …and removed again.
        var cleared = result
        cleared.nodes[0].physicsBody = nil
        _ = bridge.applyLiveUpdates(spec: cleared, previousSpec: result, to: scene, repository: AssetRepository())
        #expect(node.physicsBody == nil)
    }

    @Test("an action appended by `run action` starts immediately")
    func appendedActionRuns() throws {
        let (bridge, scene, spec) = makeScene([HypeNodeSpec(name: "flash", nodeType: .sprite, size: SizeSpec(width: 4, height: 4))])
        let node = try #require(bridge.registry.node(for: spec.nodes[0].id))
        #expect(!node.hasActions())
        var result = spec
        result.nodes[0].actions.append(ActionSpec(actionType: .fadeOut, name: "fade", duration: 1))
        _ = bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository())
        #expect(node.action(forKey: "fade") != nil)
        #expect(bridge.lastLiveUpdateStats.startedActionCount == 1)
    }

    @Test("changing a tile map replaces just that node")
    func tileMapChangeReplacesNode() throws {
        var map = HypeNodeSpec(name: "maze", nodeType: .tileMap)
        var tiles = TileMapSpec(columns: 2, rows: 2, tileWidth: 8, tileHeight: 8)
        tiles.tileData = [[-1, -1], [-1, -1]]
        map.tileMapSpec = tiles
        let hero = HypeNodeSpec(name: "hero", nodeType: .sprite, size: SizeSpec(width: 4, height: 4))
        let (bridge, scene, spec) = makeScene([map, hero])
        let heroNode = try #require(bridge.registry.node(for: hero.id))
        let oldMap = try #require(bridge.registry.node(for: map.id))
        var result = spec
        result.nodes[0].tileMapSpec?.tileData = [[0, -1], [-1, -1]]
        let rebuild = bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository())
        #expect(rebuild == false)
        #expect(bridge.registry.node(for: map.id) !== oldMap)
        #expect(bridge.registry.node(for: hero.id) === heroNode)
        #expect(bridge.lastLiveUpdateStats.replacedNodeCount == 1)
    }

    @Test("joint changes still request a full rebuild")
    func jointChangeRebuilds() {
        let a = HypeNodeSpec(name: "a", nodeType: .sprite, size: SizeSpec(width: 4, height: 4))
        let b = HypeNodeSpec(name: "b", nodeType: .sprite, size: SizeSpec(width: 4, height: 4))
        let (bridge, scene, spec) = makeScene([a, b])
        var result = spec
        result.joints.append(JointSpec(jointType: .pin, nodeA: "a", nodeB: "b"))
        #expect(bridge.applyLiveUpdates(spec: result, previousSpec: spec, to: scene, repository: AssetRepository()) == true)
    }
}
