import Foundation

/// A connected cluster of matched same-color tiles and its resulting special spawn (if any).
struct MatchGroup: Equatable {
    let color: TileColor
    /// Sorted list of all coordinates belonging to this match cluster.
    let positions: [GridPos]
    /// Special tile earned by this match (`.none` for basic 3-match).
    let spawnedSpecial: SpecialType
    /// Target coordinate where `spawnedSpecial` should be forged (`nil` when `.none`).
    let anchorPosition: GridPos?
}

/// Pure, stateless match detector enforcing NOIR POP match priorities, directions, and anchors:
/// 1. Straight 5+ -> `.magicCore`
/// 2. L / T / intersecting 5+ -> `.bomb`
/// 3. Straight 4 -> `.stripedH` / `.stripedV`
///    - Player swap: horizontal swipe -> `.stripedH`, vertical swipe -> `.stripedV`
///    - Automatic cascade: follows the matched line's orientation
/// 4. Basic 3 -> `.none`
///
/// Spawn anchor:
/// - Player swap: strictly at `swap.to` (or `swap.from` if the match only includes `from`)
/// - Automatic cascade: intersection cell if any, otherwise midpoint of the longest run
enum MatchDetector {
    private struct Run {
        let color: TileColor
        let isHorizontal: Bool
        let positions: [GridPos]
    }

    /// Fast boolean check used by initialization, `findValidMoves()`, and `shuffleBoard()`.
    static func hasAnyMatch(in grid: [[Tile?]]) -> Bool {
        let rows = grid.count
        guard rows > 0 else { return false }
        let cols = grid[0].count

        // Horizontal 3-in-a-row check
        for r in 0..<rows {
            var runLength = 0
            var lastColor: TileColor?
            for c in 0..<cols {
                if let tile = grid[r][c], tile.special != .magicCore {
                    if tile.color == lastColor {
                        runLength += 1
                        if runLength >= 3 { return true }
                    } else {
                        lastColor = tile.color
                        runLength = 1
                    }
                } else {
                    lastColor = nil
                    runLength = 0
                }
            }
        }

        // Vertical 3-in-a-row check
        for c in 0..<cols {
            var runLength = 0
            var lastColor: TileColor?
            for r in 0..<rows {
                if let tile = grid[r][c], tile.special != .magicCore {
                    if tile.color == lastColor {
                        runLength += 1
                        if runLength >= 3 { return true }
                    } else {
                        lastColor = tile.color
                        runLength = 1
                    }
                } else {
                    lastColor = nil
                    runLength = 0
                }
            }
        }

        return false
    }

    /// Detects all match groups on the board with strict priority classification.
    static func detectMatches(in grid: [[Tile?]], swapContext: Move? = nil) -> [MatchGroup] {
        let rows = grid.count
        guard rows > 0 else { return [] }
        let cols = grid[0].count

        var allRuns: [Run] = []

        // 1. Collect maximal horizontal runs of length >= 3 (excluding magicCore).
        for r in 0..<rows {
            var c = 0
            while c < cols {
                guard let tile = grid[r][c], tile.special != .magicCore else {
                    c += 1
                    continue
                }
                let color = tile.color
                var end = c + 1
                while end < cols,
                      let nextTile = grid[r][end],
                      nextTile.special != .magicCore,
                      nextTile.color == color {
                    end += 1
                }
                if end - c >= 3 {
                    let positions = (c..<end).map { GridPos(row: r, col: $0) }
                    allRuns.append(Run(color: color, isHorizontal: true, positions: positions))
                }
                c = end
            }
        }

        // 2. Collect maximal vertical runs of length >= 3 (excluding magicCore).
        for c in 0..<cols {
            var r = 0
            while r < rows {
                guard let tile = grid[r][c], tile.special != .magicCore else {
                    r += 1
                    continue
                }
                let color = tile.color
                var end = r + 1
                while end < rows,
                      let nextTile = grid[end][c],
                      nextTile.special != .magicCore,
                      nextTile.color == color {
                    end += 1
                }
                if end - r >= 3 {
                    let positions = (r..<end).map { GridPos(row: $0, col: c) }
                    allRuns.append(Run(color: color, isHorizontal: false, positions: positions))
                }
                r = end
            }
        }

        guard !allRuns.isEmpty else { return [] }

        // 3. Map each position to the indices of runs containing it, then cluster connected runs.
        var posToRuns: [GridPos: [Int]] = [:]
        for (idx, run) in allRuns.enumerated() {
            for pos in run.positions {
                posToRuns[pos, default: []].append(idx)
            }
        }

        var visited = Array(repeating: false, count: allRuns.count)
        var groups: [MatchGroup] = []

        for startIdx in 0..<allRuns.count where !visited[startIdx] {
            var componentIndices: [Int] = []
            var queue: [Int] = [startIdx]
            var head = 0
            visited[startIdx] = true

            while head < queue.count {
                let current = queue[head]
                head += 1
                componentIndices.append(current)

                for pos in allRuns[current].positions {
                    for neighbor in posToRuns[pos] ?? [] {
                        if !visited[neighbor] && allRuns[neighbor].color == allRuns[current].color {
                            visited[neighbor] = true
                            queue.append(neighbor)
                        }
                    }
                }
            }

            let componentRuns = componentIndices.map { allRuns[$0] }
            groups.append(classifyComponent(runs: componentRuns, swapContext: swapContext))
        }

        return groups.sorted { lhs, rhs in
            guard let lFirst = lhs.positions.first, let rFirst = rhs.positions.first else {
                return lhs.positions.count < rhs.positions.count
            }
            return lFirst < rFirst
        }
    }

    private static func classifyComponent(runs: [Run], swapContext: Move?) -> MatchGroup {
        let color = runs[0].color
        let hRuns = runs.filter { $0.isHorizontal }
        let vRuns = runs.filter { !$0.isHorizontal }

        var positionSet = Set<GridPos>()
        for run in runs {
            for pos in run.positions {
                positionSet.insert(pos)
            }
        }
        let sortedPositions = positionSet.sorted()

        let maxH = hRuns.map { $0.positions.count }.max() ?? 0
        let maxV = vRuns.map { $0.positions.count }.max() ?? 0
        let maxStraight = max(maxH, maxV)

        let triggeredBySwap: Bool
        if let swap = swapContext {
            triggeredBySwap = positionSet.contains(swap.to) || positionSet.contains(swap.from)
        } else {
            triggeredBySwap = false
        }

        // Strict priority:
        // 1) Straight 5+ -> magicCore
        // 2) L / T intersecting 5+ -> bomb
        // 3) Straight 4 -> stripedH / stripedV
        // 4) Basic 3 -> none
        let spawnedSpecial: SpecialType
        if maxStraight >= 5 {
            spawnedSpecial = .magicCore
        } else if !hRuns.isEmpty && !vRuns.isEmpty && positionSet.count >= 5 {
            spawnedSpecial = .bomb
        } else if maxStraight == 4 {
            if let swap = swapContext, triggeredBySwap {
                spawnedSpecial = (swap.axis == .horizontal) ? .stripedH : .stripedV
            } else {
                spawnedSpecial = (maxH >= maxV) ? .stripedH : .stripedV
            }
        } else {
            spawnedSpecial = .none
        }

        let anchor: GridPos?
        if spawnedSpecial == .none {
            anchor = nil
        } else {
            anchor = resolveAnchor(
                positionSet: positionSet,
                hRuns: hRuns,
                vRuns: vRuns,
                allRuns: runs,
                swapContext: swapContext
            )
        }

        return MatchGroup(
            color: color,
            positions: sortedPositions,
            spawnedSpecial: spawnedSpecial,
            anchorPosition: anchor
        )
    }

    private static func resolveAnchor(
        positionSet: Set<GridPos>,
        hRuns: [Run],
        vRuns: [Run],
        allRuns: [Run],
        swapContext: Move?
    ) -> GridPos {
        // Player swap: strictly anchor at swipe destination `to` (or `from` if `to` isn't part of this match).
        if let swap = swapContext {
            if positionSet.contains(swap.to) {
                return swap.to
            }
            if positionSet.contains(swap.from) {
                return swap.from
            }
        }

        // Automatic cascade: prefer an intersection cell if horizontal and vertical runs intersect.
        if !hRuns.isEmpty && !vRuns.isEmpty {
            let hSet = Set(hRuns.flatMap { $0.positions })
            let vSet = Set(vRuns.flatMap { $0.positions })
            let intersections = hSet.intersection(vSet).sorted()
            if let firstIntersection = intersections.first {
                return firstIntersection
            }
        }

        // Otherwise, midpoint of the longest run (deterministic tie-break).
        let longestRun = allRuns.sorted { lhs, rhs in
            if lhs.positions.count != rhs.positions.count {
                return lhs.positions.count > rhs.positions.count
            }
            return (lhs.positions.first ?? GridPos(row: 0, col: 0)) < (rhs.positions.first ?? GridPos(row: 0, col: 0))
        }.first!

        return longestRun.positions[longestRun.positions.count / 2]
    }
}
