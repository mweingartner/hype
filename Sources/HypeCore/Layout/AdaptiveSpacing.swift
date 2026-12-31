import Foundation

/// Repair only new collisions. Work in safe-area coordinates, with the same
/// one-dimensional solver for rows and columns (transpose for columns).
enum AdaptiveSpacing {
    private enum Anchor {
        case free, start, end, center, fixed
    }

    private struct Item {
        let id: UUID
        let source: CGRect
        let control: Bool
        var frame: CGRect
        var anchor: Anchor = .free
    }

    private struct Link {
        let next: Int
        let gap: CGFloat
    }

    static func newOverlap(_ a: Part, _ b: Part, _ first: PartResolvedGeometry,
                           _ second: PartResolvedGeometry) -> Bool {
        let f = CGRect(x: first.left, y: first.top, width: first.width, height: first.height)
        let g = CGRect(x: second.left, y: second.top, width: second.width, height: second.height)
        return f.overlaps(g) && !sourceRect(a).overlaps(sourceRect(b))
    }

    private static func sourceRect(_ part: Part) -> CGRect {
        CGRect(x: part.left, y: part.top, width: part.width, height: part.height)
    }

    // Sweep only the projected frames first. A clear design never builds a
    // constraint graph, and a successful pass avoids all remaining passes.
    private static func hasCollision(_ items: [Item]) -> Bool {
        var active: [Item] = []
        for b in items.sorted(by: { $0.frame.minX < $1.frame.minX }) {
            active.removeAll { $0.frame.maxX <= b.frame.minX }
            if active.contains(where: {
                ($0.control || b.control) && $0.frame.overlaps(b.frame) && !$0.source.overlaps(b.source)
            }) { return true }
            active.append(b)
        }
        return false
    }

    static func repair(parts: [Part], constraints: [LayoutConstraint], metrics: HIGLayoutMetrics,
                       size: CGSize, frames: inout [UUID: PartResolvedGeometry]) {
        guard size.width.isFinite, size.height.isFinite else { return }
        var items = parts.compactMap { part -> Item? in
            guard part.visible, let g = frames[part.id], part.width > 0, part.height > 0,
                  g.width > 0, g.height > 0 else { return nil }
            let source = sourceRect(part)
            let frame = CGRect(x: g.left, y: g.top, width: g.width, height: g.height)
            guard source.isFiniteRect, frame.isFiniteRect else { return nil }
            return Item(id: part.id, source: source, control: HIGLayoutCatalog.isInteractive(part.partType),
                        frame: frame)
        }
        guard items.count > 1, items.contains(where: \.control) else { return }
        guard hasCollision(items) else { return }
        let ids = Set(frames.keys)
        let horizontalPins = anchors(for: constraints, ids: ids, horizontal: true)
        let verticalPins = anchors(for: constraints, ids: ids, horizontal: false)
        wrapGrid(&items, parts: parts, anchors: Set(horizontalPins.keys).union(verticalPins.keys),
                 size: size, metrics: metrics)
        // Keep the authored axis first. If a row or column can't fit even at
        // minimum hit sizes, try separating the remaining pairs across it.
        for (horizontal, wrap) in [(true, false), (false, false), (false, true), (true, true)] {
            guard hasCollision(items) else { break }
            let anchors = horizontal ? horizontalPins : verticalPins
            items = items.map {
                Item(id: $0.id, source: $0.source.oriented(horizontal), control: $0.control,
                     frame: $0.frame.oriented(horizontal), anchor: anchors[$0.id] ?? .free)
            }
            let extent = horizontal ? size.width : size.height
            let minimum = horizontal ? metrics.minimumHitWidth : metrics.minimumHitHeight
            separate(&items, extent: extent, minimum: minimum, spacing: metrics.defaultSpacing,
                     horizontal: horizontal, wrap: wrap)
            items = items.map {
                Item(id: $0.id, source: $0.source.oriented(horizontal), control: $0.control,
                     frame: $0.frame.oriented(horizontal))
            }
        }
        for item in items {
            let f = item.frame
            frames[item.id] = PartResolvedGeometry(partId: item.id, left: f.minX, top: f.minY,
                                                   width: f.width, height: f.height)
        }
    }

    /// A regular set of equal controls can need more than one line in both
    /// dimensions. Only infer a grid for complete, non-overlapping source
    /// rows. A pinned footer or a different authoring group stays independent.
    private static func wrapGrid(_ items: inout [Item], parts: [Part], anchors: Set<UUID>,
                                 size: CGSize, metrics: HIGLayoutMetrics) {
        struct Cell: Hashable {
            let group: UUID?
            let type: PartType
            let width, height: Double
        }
        var groups: [Cell: [Int]] = [:]
        var index: [UUID: Int] = [:]
        for i in items.indices where items[i].control && !anchors.contains(items[i].id) {
            index[items[i].id] = i
        }
        for p in parts {
            guard let i = index[p.id] else { continue }
            let key = Cell(group: p.groupId, type: p.partType, width: p.width, height: p.height)
            groups[key, default: []].append(i)
        }
        let maxColumns = Int(min(CGFloat(items.count), size.width / metrics.minimumHitWidth))
        let maxRows = Int(min(CGFloat(items.count), size.height / metrics.minimumHitHeight))
        guard maxColumns > 0, maxRows > 0 else { return }

        func track(_ count: Int, _ limit: CGFloat, _ minimum: CGFloat, _ preferred: CGFloat,
                   _ center: CGFloat) -> (start: CGFloat, step: CGFloat, length: CGFloat) {
            let n = CGFloat(count)
            let gap = n == 1 ? 0 : min(metrics.defaultSpacing, (limit - n * minimum) / (n - 1))
            let length = min(preferred, (limit - (n - 1) * gap) / n)
            let span = n * length + (n - 1) * gap
            return (max(0, min(center - span / 2, limit - span)), length + gap, length)
        }

        for (cell, indices) in groups where indices.count >= 3 {
            let count = indices.count
            let xs = Set(indices.map { items[$0].source.minX }).sorted()
            let ys = Set(indices.map { items[$0].source.minY }).sorted()
            guard xs.count > maxColumns || ys.count > maxRows,
                  xs.count * ys.count == count, (count - 1) / maxColumns < maxRows,
                  zip(xs, xs.dropFirst()).allSatisfy({ $1 - $0 >= cell.width }),
                  zip(ys, ys.dropFirst()).allSatisfy({ $1 - $0 >= cell.height }) else { continue }
            let ordered = indices.sorted {
                let a = items[$0].source, b = items[$1].source
                return a.minY == b.minY ? a.minX < b.minX : a.minY < b.minY
            }
            guard zip(ordered, ordered.dropFirst()).allSatisfy({
                items[$0].source.origin != items[$1].source.origin
            }) else { continue }
            // Preserve row-major reading order for a grid, even if it
            // runs out of height. Only a single authored column flows down.
            let narrow = xs.count > maxColumns
            let lines = 1 + (count - 1) / (narrow ? maxColumns : maxRows)
            let across = 1 + (count - 1) / lines
            let columns = narrow ? across : lines
            let rows = narrow ? lines : across
            let bounds = indices.reduce(CGRect.null) { $0.union(items[$1].frame) }
            let preferred = items[ordered[0]].frame
            let x = track(columns, size.width, metrics.minimumHitWidth, preferred.width, bounds.midX)
            let y = track(rows, size.height, metrics.minimumHitHeight, preferred.height, bounds.midY)
            for (k, i) in ordered.enumerated() {
                let column = xs.count == 1 ? k / rows : k % columns
                let row = xs.count == 1 ? k % rows : k / columns
                items[i].frame = CGRect(x: x.start + CGFloat(column) * x.step, y: y.start + CGFloat(row) * y.step,
                                        width: x.length, height: y.length)
            }
        }
    }

    /// A single canvas pin permits resizing around the anchored edge. Freeze
    /// the affected axes of linked parts, including targets of hidden parts,
    /// so moving a neighbor can never invalidate a solved relationship.
    private static func anchors(for constraints: [LayoutConstraint], ids: Set<UUID>,
                                horizontal: Bool) -> [UUID: Anchor] {
        var result: [UUID: Anchor] = [:]
        for c in constraints where ids.contains(c.sourcePartId) {
            if c.targetType == .part {
                guard let target = c.targetPartId, ids.contains(target) else { continue }
                if c.targetEdge.isHorizontal == horizontal { result[target] = .fixed }
                if c.sourceEdge.isHorizontal == horizontal { result[c.sourcePartId] = .fixed }
            } else if c.sourceEdge.isHorizontal == horizontal {
                let pin: Anchor
                switch c.sourceEdge {
                case .left, .top: pin = .start
                case .right, .bottom: pin = .end
                case .centerX, .centerY: pin = .center
                }
                let prior = result[c.sourcePartId] ?? pin
                result[c.sourcePartId] = prior == pin ? pin : .fixed
            }
        }
        return result
    }

    /// Connect neighbors that share space on the other axis. Including the
    /// next clear neighbor lets pressure travel down a row, without pushing
    /// its last button out of bounds. Only solve components with collisions.
    private static func separate(_ items: inout [Item], extent: CGFloat, minimum: CGFloat,
                                 spacing: CGFloat, horizontal: Bool, wrap: Bool) {
        items.sort {
            if $0.source.minX != $1.source.minX { return $0.source.minX < $1.source.minX }
            if $0.source.minY != $1.source.minY { return $0.source.minY < $1.source.minY }
            return $0.id < $1.id
        }
        var outgoing = Array(repeating: [Link](), count: items.count)
        var incoming = Array(repeating: [Int](), count: items.count)
        var collisions = Set<Int>()
        var active: [Int] = []
        // Bound graph storage on dense imported cards. An unresolved pair
        // still receives the same validation warning as a pin conflict.
        var remainingLinks = max(8192, items.count * 64)
        for index in items.indices.sorted(by: { items[$0].frame.minY < items[$1].frame.minY }) {
            active.removeAll { items[$0].frame.maxY <= items[index].frame.minY }
            for other in active {
                let i = min(index, other), j = max(index, other)
                let a = items[i], b = items[j]
                guard a.control || b.control else { continue }
                let gap = b.source.minX - a.source.maxX
                let overlap = min(a.frame.maxX, b.frame.maxX) - max(a.frame.minX, b.frame.minX)
                if horizontal && !wrap && gap >= 0 && overlap > 0,
                   a.source.maxY <= b.source.minY || b.source.maxY <= a.source.minY {
                    // Diagonal neighbors have two valid directions. Prefer
                    // the shorter correction over a large sideways jump.
                    let dx = a.frame.maxX - b.frame.minX
                    let dy = a.source.minY < b.source.minY
                        ? a.frame.maxY - b.frame.minY : b.frame.maxY - a.frame.minY
                    if dx > dy { continue }
                }
                if gap < 0 {
                    // Deliberately layered artwork and controls stay layered.
                    guard wrap, overlap > 0.0001, !a.source.overlaps(b.source) else { continue }
                } else if a.frame.minX >= b.frame.maxX {
                    // Pins can explicitly reverse the order of two controls.
                    continue
                }
                if overlap > 0.0001 { collisions.insert(i) }
                guard remainingLinks > 0 else { return }
                remainingLinks -= 1
                outgoing[i].append(Link(next: j, gap: gap < 0 ? spacing : min(gap, spacing)))
                incoming[j].append(i)
            }
            active.append(index)
        }
        var visited = Set<Int>()
        for root in collisions.sorted() where !visited.contains(root) {
            var group = [root]
            visited.insert(root)
            var cursor = 0
            while cursor < group.count {
                let i = group[cursor]
                cursor += 1
                for edge in outgoing[i] where visited.insert(edge.next).inserted { group.append(edge.next) }
                for prev in incoming[i] where visited.insert(prev).inserted { group.append(prev) }
            }
            fit(group.sorted(), items: &items, edges: outgoing, extent: extent, minimum: minimum)
        }
    }

    /// Backward bounds reserve room for successors. The forward pass can
    /// then keep each item as close as possible to its preferred position.
    private static func fit(_ group: [Int], items: inout [Item], edges: [[Link]],
                            extent: CGFloat, minimum: CGFloat) {
        func solution(sizeScale: CGFloat, gapScale: CGFloat) -> [Int: CGRect]? {
            var frames: [Int: CGRect] = [:]
            var latest: [Int: CGFloat] = [:]
            for i in group.reversed() {
                let item = items[i]
                var frame = item.frame
                if item.control && item.anchor != .fixed && frame.width > minimum {
                    let shrink = (frame.width - minimum) * (1 - sizeScale)
                    frame.size.width -= shrink
                    switch item.anchor {
                    case .end: frame.origin.x += shrink
                    case .center, .free: frame.origin.x += shrink / 2
                    case .start, .fixed: break
                    }
                }
                var limit = extent
                for link in edges[i] {
                    guard let bound = latest[link.next] else { return nil }
                    limit = min(limit, bound - link.gap * gapScale)
                }
                let last = limit - frame.width
                if item.anchor == .free {
                    guard last >= -0.0001 else { return nil }
                    latest[i] = max(0, last)
                } else {
                    guard frame.minX >= -0.0001, frame.minX <= last + 0.0001 else { return nil }
                    latest[i] = frame.minX
                }
                frames[i] = frame
            }
            var earliest: [Int: CGFloat] = [:]
            for i in group {
                guard var frame = frames[i], let bound = latest[i] else { return nil }
                if items[i].anchor == .free {
                    frame.origin.x = min(bound, max(earliest[i, default: 0], frame.minX))
                    frames[i] = frame
                }
                for link in edges[i] {
                    earliest[link.next] = max(earliest[link.next, default: 0], frame.maxX + link.gap * gapScale)
                }
            }
            return frames
        }

        // Search only when translation alone fails. Prefer the full tap
        // targets with a smaller gap, then share any necessary shrinkage.
        var best = solution(sizeScale: 1, gapScale: 1)
        if best == nil {
            let keepSize = solution(sizeScale: 1, gapScale: 1 / 3) != nil
            let keepGap = !keepSize && solution(sizeScale: 0, gapScale: 1) != nil
            func trial(_ t: CGFloat) -> [Int: CGRect]? {
                solution(sizeScale: keepSize ? 1 : keepGap ? t : 0,
                         gapScale: keepGap ? 1 : t)
            }
            guard let smallest = trial(0) else { return }
            best = smallest
            var lower: CGFloat = 0, upper: CGFloat = 1
            for _ in 0..<18 {
                let mid = (lower + upper) / 2
                if let result = trial(mid) { lower = mid; best = result }
                else { upper = mid }
            }
        }
        if let best {
            for (index, frame) in best { items[index].frame = frame }
        }
    }
}

private extension CGRect {
    func oriented(_ horizontal: Bool) -> CGRect {
        horizontal ? self : CGRect(x: minY, y: minX, width: height, height: width)
    }

    var isFiniteRect: Bool { minX.isFinite && minY.isFinite && maxX.isFinite && maxY.isFinite }

    func overlaps(_ other: CGRect) -> Bool {
        min(maxX, other.maxX) - max(minX, other.minX) > 0.0001 &&
        min(maxY, other.maxY) - max(minY, other.minY) > 0.0001
    }
}
