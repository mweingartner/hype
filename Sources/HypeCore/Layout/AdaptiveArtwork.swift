import Foundation

/// Project a drawing as one footprint. Projecting the center of each stroke
/// independently stretches the gaps between strokes on tall or wide screens.
struct AdaptiveArtwork {
    private struct Drawing {
        let bounds: CGRect
        let members: [(id: UUID, rect: CGRect)]
    }

    private var drawings: [UUID: Drawing] = [:]
    private var children: Set<UUID> = []

    mutating func collect(_ parts: [Part], constraints: [LayoutConstraint], canvas: CGSize, spacing: CGFloat) {
        let pinned = Set(constraints.map(\.sourcePartId) + constraints.compactMap(\.targetPartId))
        var candidates: [Int] = []
        var controls: [CGRect] = []
        func rect(_ i: Int) -> CGRect {
            let p = parts[i]
            return CGRect(x: p.left, y: p.top, width: p.width, height: p.height)
        }
        for i in parts.indices {
            let p = parts[i]
            guard p.visible, p.width > 0, p.height > 0 else { continue }
            if HIGLayoutCatalog.isInteractive(p.partType) {
                controls.append(rect(i))
            } else if p.partType == .shape, p.width < canvas.width, p.height < canvas.height,
                      !pinned.contains(p.id), p.left.isFinite, p.top.isFinite {
                candidates.append(i)
            }
        }
        guard candidates.count > 1 else { return }

        // Flood only through actual neighbors. The bounding box of an L
        // shape can contain unrelated graphics. Cap work on dense imports.
        candidates.sort {
            let a = parts[$0], b = parts[$1]
            return a.left == b.left ? a.id > b.id : a.left > b.left
        }
        var budget = max(8192, parts.count * 64)
        while let seed = candidates.popLast() {
            let first = parts[seed]
            var members = [seed]
            var bounds = rect(seed)
            var cursor = 0
            while cursor < members.count, !candidates.isEmpty {
                budget -= candidates.count
                guard budget >= 0 else { return }
                let near = rect(members[cursor]).insetBy(dx: -spacing, dy: -spacing)
                cursor += 1
                candidates.removeAll { i in
                    let p = parts[i]
                    guard p.cardId == first.cardId, p.backgroundId == first.backgroundId,
                          p.groupId == first.groupId, near.intersects(rect(i)) else { return false }
                    members.append(i)
                    bounds = bounds.union(rect(i))
                    return true
                }
            }
            guard members.count > 1, bounds.width.isFinite, bounds.height.isFinite else { continue }
            // A control within the footprint needs its original, per-part
            // overlap relationships. Do not mask those with a synthetic box.
            budget -= controls.count
            guard budget >= 0 else { return }
            guard !controls.contains(where: { bounds.intersects($0) }) else { continue }
            drawings[first.id] = Drawing(bounds: bounds, members: members.map { (parts[$0].id, rect($0)) })
            children.formUnion(members.dropFirst().map { parts[$0].id })
        }
    }

    func footprints(_ parts: [Part]) -> [Part] {
        guard !drawings.isEmpty else { return parts }
        return parts.compactMap { part in
            if children.contains(part.id) { return nil }
            guard let box = drawings[part.id]?.bounds else { return part }
            var result = part
            result.left = box.minX
            result.top = box.minY
            result.width = box.width
            result.height = box.height
            return result
        }
    }

    func scale(for id: UUID, canvas: CGSize, safe: CGSize) -> CGFloat? {
        guard let box = drawings[id]?.bounds else { return nil }
        return min(1, safe.width / max(canvas.width, box.width), safe.height / max(canvas.height, box.height))
    }

    func expand(in frames: inout [UUID: PartResolvedGeometry]) {
        for (id, drawing) in drawings {
            guard let frame = frames[id] else { continue }
            let scale = min(frame.width / drawing.bounds.width, frame.height / drawing.bounds.height)
            for (member, rect) in drawing.members {
                frames[member] = PartResolvedGeometry(
                    partId: member, left: frame.left + (rect.minX - drawing.bounds.minX) * scale,
                    top: frame.top + (rect.minY - drawing.bounds.minY) * scale,
                    width: rect.width * scale, height: rect.height * scale
                )
            }
        }
    }
}
