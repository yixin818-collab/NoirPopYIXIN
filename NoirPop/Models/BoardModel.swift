import Foundation

/// Pure, UI-independent 8x8 Match-3 game logic engine for NOIR POP.
///
/// Responsibilities:
/// - Match-free, playable initial board generation
/// - Valid move discovery (`findValidMoves()`) and deadlock shuffling (`shuffleBoard()`)
///   that preserves all existing special tiles and gold-foil layers
/// - Complete player swap resolution including all 6 dual-special combos and `magicCore + normal`
/// - BFS chain detonation guarded by `Set<GridPos>` to prevent infinite detonation loops
/// - Multi-wave cascade resolution emitting structured `[ResolutionWave]` timelines
final class BoardModel {
    private final class AnyRNG: RandomNumberGenerator {
        private var nextValue: () -> UInt64

        init<R: RandomNumberGenerator>(_ generator: R) {
            var copy = generator
            self.nextValue = { copy.next() }
        }

        func next() -> UInt64 {
            nextValue()
        }
    }

    let rows: Int
    let cols: Int

    private(set) var tiles: [[Tile?]]
    private(set) var foils: [[CellFoil]]

    /// Number of tile colors used when spawning new falling tiles (default 5; Trainer sets 3 for 3-Color Frenzy).
    var activeColorCount: Int = TileColor.allCases.count {
        didSet {
            let clamped = min(max(activeColorCount, 3), TileColor.allCases.count)
            if clamped != activeColorCount {
                activeColorCount = clamped
            }
        }
    }

    private var rng: AnyRNG

    // MARK: - Initializers

    /// Creates a new board guaranteed to have zero initial 3-matches and at least 1 valid move.
    convenience init(
        rows: Int = BoardConstants.rows,
        cols: Int = BoardConstants.cols,
        foils: [[CellFoil]]? = nil
    ) {
        self.init(rows: rows, cols: cols, foils: foils, rng: SystemRandomNumberGenerator())
    }

    /// Creates a new board using a custom/seeded RNG, guaranteed zero initial matches and >= 1 valid move.
    init<R: RandomNumberGenerator>(
        rows: Int = BoardConstants.rows,
        cols: Int = BoardConstants.cols,
        foils: [[CellFoil]]? = nil,
        rng: R
    ) {
        precondition(rows >= 3 && cols >= 3, "Board must be at least 3x3")
        self.rows = rows
        self.cols = cols
        self.rng = AnyRNG(rng)
        self.tiles = Array(repeating: Array(repeating: nil, count: cols), count: rows)
        if let foils = foils {
            precondition(
                foils.count == rows && foils.allSatisfy { $0.count == cols },
                "Foil grid dimensions must match board dimensions"
            )
            self.foils = foils
        } else {
            self.foils = Array(repeating: Array(repeating: .none, count: cols), count: rows)
        }
        generateInitialBoard()
    }

    /// Creates a board with an explicit tile layout (useful for deterministic unit tests and preset levels).
    convenience init(
        customTiles: [[Tile?]],
        foils: [[CellFoil]]? = nil
    ) {
        self.init(customTiles: customTiles, foils: foils, rng: SystemRandomNumberGenerator())
    }

    /// Creates a board with an explicit tile layout and custom/seeded RNG.
    init<R: RandomNumberGenerator>(
        customTiles: [[Tile?]],
        foils: [[CellFoil]]? = nil,
        rng: R
    ) {
        precondition(!customTiles.isEmpty && !customTiles[0].isEmpty, "Custom board cannot be empty")
        let rCount = customTiles.count
        let cCount = customTiles[0].count
        precondition(customTiles.allSatisfy { $0.count == cCount }, "Custom board must be rectangular")
        self.rows = rCount
        self.cols = cCount
        self.tiles = customTiles
        self.rng = AnyRNG(rng)
        if let foils = foils {
            precondition(
                foils.count == rCount && foils.allSatisfy { $0.count == cCount },
                "Foil grid dimensions must match board dimensions"
            )
            self.foils = foils
        } else {
            self.foils = Array(repeating: Array(repeating: .none, count: cCount), count: rCount)
        }
    }

    // MARK: - Queries

    func tile(at pos: GridPos) -> Tile? {
        guard pos.isValid(rows: rows, cols: cols) else { return nil }
        return tiles[pos.row][pos.col]
    }

    func foil(at pos: GridPos) -> CellFoil {
        guard pos.isValid(rows: rows, cols: cols) else { return .none }
        return foils[pos.row][pos.col]
    }

    /// Total remaining gold-foil layers across the entire board.
    var remainingFoilLayers: Int {
        var total = 0
        for r in 0..<rows {
            for c in 0..<cols {
                total += foils[r][c].remainingLayers
            }
        }
        return total
    }

    var isAllFoilCleared: Bool {
        remainingFoilLayers == 0
    }

    /// Checks whether swapping two tiles triggers a direct special interaction without requiring a 3-match.
    func isDirectSpecialSwap(_ a: Tile, _ b: Tile) -> Bool {
        if a.special.isWildCore || b.special.isWildCore {
            return true
        }
        return a.special.isSpecial && b.special.isSpecial
    }

    // MARK: - Valid Move Discovery & Deadlock Shuffling

    /// Returns all currently playable adjacent moves (both normal match moves and direct special swaps).
    func findValidMoves() -> [Move] {
        var validMoves: [Move] = []

        for r in 0..<rows {
            for c in 0..<cols {
                let posA = GridPos(row: r, col: c)
                guard let tileA = tiles[r][c] else { continue }

                // Check horizontal neighbor (r, c + 1)
                if c + 1 < cols, let tileB = tiles[r][c + 1] {
                    let posB = GridPos(row: r, col: c + 1)
                    if isMoveValid(posA: posA, tileA: tileA, posB: posB, tileB: tileB) {
                        validMoves.append(Move(from: posA, to: posB))
                    }
                }

                // Check vertical neighbor (r + 1, c)
                if r + 1 < rows, let tileB = tiles[r + 1][c] {
                    let posB = GridPos(row: r + 1, col: c)
                    if isMoveValid(posA: posA, tileA: tileA, posB: posB, tileB: tileB) {
                        validMoves.append(Move(from: posA, to: posB))
                    }
                }
            }
        }

        return validMoves
    }

    private func isMoveValid(posA: GridPos, tileA: Tile, posB: GridPos, tileB: Tile) -> Bool {
        if isDirectSpecialSwap(tileA, tileB) {
            return true
        }
        if tileA.color == tileB.color {
            return false
        }
        // Temporarily swap and test for any 3-in-a-row match.
        tiles[posA.row][posA.col] = tileB
        tiles[posB.row][posB.col] = tileA
        let createsMatch = MatchDetector.hasAnyMatch(in: tiles)
        tiles[posA.row][posA.col] = tileA
        tiles[posB.row][posB.col] = tileB
        return createsMatch
    }

    /// Shuffles ONLY normal tile colors to break a deadlock while strictly preserving:
    /// - all existing special tiles (position, id, color, special)
    /// - all cell gold-foil layers (`foils`)
    /// Guarantees zero immediate 3-matches and at least 1 valid move when normal tiles allow it.
    @discardableResult
    func shuffleBoard() -> Bool {
        var normalPositions: [GridPos] = []
        var originalColors: [TileColor] = []

        for r in 0..<rows {
            for c in 0..<cols {
                if let tile = tiles[r][c], tile.special == .none {
                    normalPositions.append(GridPos(row: r, col: c))
                    originalColors.append(tile.color)
                }
            }
        }

        guard !normalPositions.isEmpty else {
            return false
        }

        // Phase 1: Permute the existing multiset of normal tile colors (preserves board color balance).
        var candidateColors = originalColors
        for _ in 0..<80 {
            fisherYatesShuffle(&candidateColors)
            applyNormalColors(candidateColors, to: normalPositions)
            if !MatchDetector.hasAnyMatch(in: tiles) && !findValidMoves().isEmpty {
                return true
            }
        }

        // Phase 2: Fresh match-free color assignment for normal tiles (handles skewed color multisets).
        for _ in 0..<80 {
            fillNormalPositionsMatchFree(normalPositions)
            if !MatchDetector.hasAnyMatch(in: tiles) && !findValidMoves().isEmpty {
                return true
            }
        }

        // Phase 3: Constructive fallback guaranteeing a playable pattern among normal cells.
        if constructPlayableNormalLayout(normalPositions: normalPositions) {
            return true
        }

        // Fallback if board is almost completely filled with specials and cannot be re-colored cleanly.
        applyNormalColors(originalColors, to: normalPositions)
        return !MatchDetector.hasAnyMatch(in: tiles) && !findValidMoves().isEmpty
    }

    // MARK: - Initial Board Generation

    private func generateInitialBoard() {
        for _ in 0..<100 {
            fillEntireBoardMatchFree()
            if !findValidMoves().isEmpty {
                return
            }
        }
        // Guaranteed constructive fallback (never loops indefinitely).
        let allPositions = (0..<rows).flatMap { r in
            (0..<cols).map { c in GridPos(row: r, col: c) }
        }
        _ = constructPlayableNormalLayout(normalPositions: allPositions)
    }

    private func fillEntireBoardMatchFree() {
        let allColors = TileColor.allCases
        for r in 0..<rows {
            for c in 0..<cols {
                var forbidden = Set<TileColor>()
                if c >= 2,
                   let t1 = tiles[r][c - 1], let t2 = tiles[r][c - 2],
                   t1.color == t2.color {
                    forbidden.insert(t1.color)
                }
                if r >= 2,
                   let t1 = tiles[r - 1][c], let t2 = tiles[r - 2][c],
                   t1.color == t2.color {
                    forbidden.insert(t1.color)
                }
                let choices = allColors.filter { !forbidden.contains($0) }
                let chosen = randomElement(from: choices) ?? .pearlWhite
                tiles[r][c] = Tile(color: chosen, special: .none)
            }
        }
    }

    private func applyNormalColors(_ colors: [TileColor], to positions: [GridPos]) {
        for (idx, pos) in positions.enumerated() {
            tiles[pos.row][pos.col]?.color = colors[idx]
        }
    }

    private func fillNormalPositionsMatchFree(_ normalPositions: [GridPos]) {
        // Clear normal cells' colors logically by tracking which normal cells are assigned so far,
        // while respecting all fixed special tiles already on the board.
        let normalSet = Set(normalPositions)
        var assigned = Set<GridPos>()
        let allColors = TileColor.allCases

        for pos in normalPositions {
            var candidates = allColors
            fisherYatesShuffle(&candidates)
            var picked = candidates[0]

            for candidate in candidates {
                tiles[pos.row][pos.col]?.color = candidate
                if !formsMatchAt(pos, ignoringUnassignedNormals: normalSet.subtracting(assigned).subtracting([pos])) {
                    picked = candidate
                    break
                }
            }
            tiles[pos.row][pos.col]?.color = picked
            assigned.insert(pos)
        }
    }

    private func constructPlayableNormalLayout(normalPositions: [GridPos]) -> Bool {
        let normalSet = Set(normalPositions)
        let allColors = TileColor.allCases

        // Build candidate 4-cell playable motifs (p0, p1, p3 = colorX; p2 = colorY).
        // Swapping p2 <-> p3 forms a 3-in-a-row of colorX at (p0, p1, p2).
        var motifs: [(GridPos, GridPos, GridPos, GridPos)] = []
        for r in 0..<(rows - 1) {
            for c in 0..<(cols - 2) {
                motifs.append((
                    GridPos(row: r, col: c),
                    GridPos(row: r, col: c + 1),
                    GridPos(row: r, col: c + 2),
                    GridPos(row: r + 1, col: c + 2)
                ))
            }
        }
        for r in 0..<(rows - 2) {
            for c in 0..<(cols - 1) {
                motifs.append((
                    GridPos(row: r, col: c),
                    GridPos(row: r + 1, col: c),
                    GridPos(row: r + 2, col: c),
                    GridPos(row: r + 2, col: c + 1)
                ))
            }
        }

        for (p0, p1, p2, p3) in motifs {
            guard normalSet.contains(p0),
                  normalSet.contains(p1),
                  normalSet.contains(p2),
                  normalSet.contains(p3) else {
                continue
            }

            let pinned: Set<GridPos> = [p0, p1, p2, p3]
            let remaining = normalPositions.filter { !pinned.contains($0) }
            let unassigned = Set(remaining)

            for colorX in allColors {
                for colorY in allColors where colorY != colorX {
                    tiles[p0.row][p0.col]?.color = colorX
                    tiles[p1.row][p1.col]?.color = colorX
                    tiles[p2.row][p2.col]?.color = colorY
                    tiles[p3.row][p3.col]?.color = colorX

                    if formsMatchAt(p0, ignoringUnassignedNormals: unassigned)
                        || formsMatchAt(p1, ignoringUnassignedNormals: unassigned)
                        || formsMatchAt(p2, ignoringUnassignedNormals: unassigned)
                        || formsMatchAt(p3, ignoringUnassignedNormals: unassigned) {
                        continue
                    }

                    fillNormalPositionsMatchFree(remaining)
                    if !MatchDetector.hasAnyMatch(in: tiles) && !findValidMoves().isEmpty {
                        return true
                    }
                }
            }
        }
        return false
    }

    private func formsMatchAt(_ pos: GridPos, ignoringUnassignedNormals ignored: Set<GridPos>) -> Bool {
        guard let centerTile = tiles[pos.row][pos.col], centerTile.special != .magicCore else {
            return false
        }
        let targetColor = centerTile.color

        // Count contiguous horizontal same-color tiles through `pos`
        var hCount = 1
        var c = pos.col - 1
        while c >= 0 {
            let p = GridPos(row: pos.row, col: c)
            guard !ignored.contains(p),
                  let t = tiles[pos.row][c],
                  t.special != .magicCore,
                  t.color == targetColor else { break }
            hCount += 1
            c -= 1
        }
        c = pos.col + 1
        while c < cols {
            let p = GridPos(row: pos.row, col: c)
            guard !ignored.contains(p),
                  let t = tiles[pos.row][c],
                  t.special != .magicCore,
                  t.color == targetColor else { break }
            hCount += 1
            c += 1
        }
        if hCount >= 3 { return true }

        // Count contiguous vertical same-color tiles through `pos`
        var vCount = 1
        var r = pos.row - 1
        while r >= 0 {
            let p = GridPos(row: r, col: pos.col)
            guard !ignored.contains(p),
                  let t = tiles[r][pos.col],
                  t.special != .magicCore,
                  t.color == targetColor else { break }
            vCount += 1
            r -= 1
        }
        r = pos.row + 1
        while r < rows {
            let p = GridPos(row: r, col: pos.col)
            guard !ignored.contains(p),
                  let t = tiles[r][pos.col],
                  t.special != .magicCore,
                  t.color == targetColor else { break }
            vCount += 1
            r += 1
        }
        return vCount >= 3
    }

    // MARK: - Player Swap & Resolution Pipeline

    /// Attempts to swap two adjacent cells and resolves all resulting waves (initial + cascades).
    ///
    /// - Parameters:
    ///   - from: Origin coordinate of the player's swipe.
    ///   - to: Destination coordinate of the player's swipe (used as special spawn / combo center).
    ///   - autoShuffleOnDeadlock: If `true`, automatically calls `shuffleBoard()` when post-cascade
    ///     board has no valid moves left.
    func performSwap(
        from: GridPos,
        to: GridPos,
        autoShuffleOnDeadlock: Bool = true,
        allowForcedFreeSwap: Bool = false
    ) -> SwapResult {
        guard from.isValid(rows: rows, cols: cols),
              to.isValid(rows: rows, cols: cols),
              from.isAdjacent(to: to),
              let originTile = tiles[from.row][from.col],
              let destTile = tiles[to.row][to.col] else {
            return SwapResult(isValid: false, from: from, to: to, waves: [], didAutoShuffle: false)
        }

        // Apply swap: originTile is now at `to`, destTile is now at `from`.
        tiles[from.row][from.col] = destTile
        tiles[to.row][to.col] = originTile

        var waves: [ResolutionWave] = []
        let swapMove = Move(from: from, to: to)

        if isDirectSpecialSwap(originTile, destTile) {
            let firstWave = resolveSpecialComboWave(
                from: from,
                to: to,
                tileAtFrom: destTile,
                tileAtTo: originTile,
                comboIndex: 1
            )
            waves.append(firstWave)
        } else {
            let initialMatches = MatchDetector.detectMatches(in: tiles, swapContext: swapMove)
            guard !initialMatches.isEmpty else {
                if allowForcedFreeSwap {
                    // Trainer Forced Free Move: keep swapped positions without consuming a move.
                    return SwapResult(
                        isValid: true,
                        from: from,
                        to: to,
                        waves: [],
                        didAutoShuffle: false,
                        isForcedFreeMove: true
                    )
                }
                // Revert invalid swap cleanly.
                tiles[from.row][from.col] = originTile
                tiles[to.row][to.col] = destTile
                return SwapResult(isValid: false, from: from, to: to, waves: [], didAutoShuffle: false)
            }
            let firstWave = resolveMatchWave(matches: initialMatches, comboIndex: 1)
            waves.append(firstWave)
        }

        // Resolve automatic cascade waves until board settles (with safety upper bound).
        var comboIndex = 2
        let maxCascadeWaves = 100
        while comboIndex <= maxCascadeWaves {
            let cascadeMatches = MatchDetector.detectMatches(in: tiles, swapContext: nil)
            if cascadeMatches.isEmpty {
                break
            }
            let wave = resolveMatchWave(matches: cascadeMatches, comboIndex: comboIndex)
            waves.append(wave)
            comboIndex += 1
        }

        var didAutoShuffle = false
        if autoShuffleOnDeadlock && findValidMoves().isEmpty {
            didAutoShuffle = shuffleBoard()
        }

        return SwapResult(
            isValid: true,
            from: from,
            to: to,
            waves: waves,
            didAutoShuffle: didAutoShuffle
        )
    }

    // MARK: - Trainer Mutations (Built-in Hidden Trainer)

    /// Directly transforms the tile at `pos` into the specified special type in place.
    @discardableResult
    func setSpecial(_ special: SpecialType, at pos: GridPos) -> Tile? {
        guard pos.isValid(rows: rows, cols: cols), var tile = tiles[pos.row][pos.col] else {
            return nil
        }
        tile.special = special
        tiles[pos.row][pos.col] = tile
        return tile
    }

    /// Drops a Hyper Nova prism core in the center region of the board.
    @discardableResult
    func dropHyperNovaAtCenter() -> (position: GridPos, tile: Tile)? {
        let centerCandidates = [
            GridPos(row: rows / 2 - 1, col: cols / 2 - 1),
            GridPos(row: rows / 2 - 1, col: cols / 2),
            GridPos(row: rows / 2, col: cols / 2 - 1),
            GridPos(row: rows / 2, col: cols / 2)
        ]
        let chosen = centerCandidates.first(where: { tiles[$0.row][$0.col]?.special != .hyperNova })
            ?? centerCandidates[0]
        guard let updated = setSpecial(.hyperNova, at: chosen) else { return nil }
        return (chosen, updated)
    }

    /// Drops two adjacent Magic Cores in the center of the board for instant dual-core combo testing.
    @discardableResult
    func dropDualMagicCoresAtCenter() -> [(position: GridPos, tile: Tile)] {
        let p1 = GridPos(row: rows / 2 - 1, col: cols / 2 - 1)
        let p2 = GridPos(row: rows / 2 - 1, col: cols / 2)
        var result: [(GridPos, Tile)] = []
        if let t1 = setSpecial(.magicCore, at: p1) { result.append((p1, t1)) }
        if let t2 = setSpecial(.magicCore, at: p2) { result.append((p2, t2)) }
        return result
    }

    /// Converts up to `count` random normal tiles on the board into striped or bomb specials.
    @discardableResult
    func triggerBombParty(count: Int = 6) -> [(position: GridPos, tile: Tile)] {
        var candidates: [GridPos] = []
        for r in 0..<rows {
            for c in 0..<cols {
                if let t = tiles[r][c], t.special == .none {
                    candidates.append(GridPos(row: r, col: c))
                }
            }
        }
        fisherYatesShuffle(&candidates)
        let choices: [SpecialType] = [.stripedH, .stripedV, .bomb]
        var converted: [(GridPos, Tile)] = []
        for pos in candidates.prefix(count) {
            let special = randomElement(from: choices) ?? .bomb
            if let updated = setSpecial(special, at: pos) {
                converted.append((pos, updated))
            }
        }
        return converted
    }

    // MARK: - Bonus Time Fireworks Support

    /// Converts one random normal tile into a striped or bomb special for Bonus Time.
    func convertRandomNormalTileToBonusSpecial() -> (position: GridPos, tile: Tile)? {
        var candidates: [GridPos] = []
        for r in 0..<rows {
            for c in 0..<cols {
                if let tile = tiles[r][c], tile.special == .none {
                    candidates.append(GridPos(row: r, col: c))
                }
            }
        }
        guard let pos = randomElement(from: candidates),
              var tile = tiles[pos.row][pos.col] else {
            return nil
        }

        let specialChoices: [SpecialType] = [.stripedH, .stripedV, .bomb]
        tile.special = randomElement(from: specialChoices) ?? .stripedH
        tiles[pos.row][pos.col] = tile
        return (pos, tile)
    }

    /// Returns all currently active special tile coordinates on the board (sorted).
    func allSpecialPositions() -> [GridPos] {
        var positions: [GridPos] = []
        for r in 0..<rows {
            for c in 0..<cols {
                if let tile = tiles[r][c], tile.special.isSpecial {
                    positions.append(GridPos(row: r, col: c))
                }
            }
        }
        return positions
    }

    /// Detonates a single special tile at `pos` via BFS + resolves any resulting cascades.
    func detonateSpecialAt(_ pos: GridPos, startingComboIndex: Int = 1) -> [ResolutionWave] {
        guard pos.isValid(rows: rows, cols: cols),
              let tile = tiles[pos.row][pos.col],
              tile.special.isSpecial else {
            return []
        }

        var clearedSet: Set<GridPos> = [pos]
        var triggered: Set<GridPos> = [pos]
        var queue: [GridPos] = [pos]
        var detonations: [DetonationEvent] = []

        drainDetonationQueue(
            queue: &queue,
            triggered: &triggered,
            clearedSet: &clearedSet,
            detonations: &detonations
        )

        var waves: [ResolutionWave] = [
            finalizeWave(
                comboIndex: startingComboIndex,
                clearedSet: clearedSet,
                detonations: detonations,
                spawnedSpecials: []
            )
        ]

        var comboIndex = startingComboIndex + 1
        let maxCascadeWaves = startingComboIndex + 60
        while comboIndex <= maxCascadeWaves {
            let cascadeMatches = MatchDetector.detectMatches(in: tiles, swapContext: nil)
            if cascadeMatches.isEmpty {
                break
            }
            waves.append(resolveMatchWave(matches: cascadeMatches, comboIndex: comboIndex))
            comboIndex += 1
        }

        return waves
    }

    // MARK: - Wave Resolution: Direct Special Swaps (All Combinations + Hyper Nova)

    private func resolveSpecialComboWave(
        from: GridPos,
        to: GridPos,
        tileAtFrom: Tile,
        tileAtTo: Tile,
        comboIndex: Int
    ) -> ResolutionWave {
        var clearedSet = Set<GridPos>()
        var triggered = Set<GridPos>()
        var queue: [GridPos] = []
        var detonations: [DetonationEvent] = []

        // Mark both participating swap cells as already triggered so they never re-detonate individually.
        triggered.insert(from)
        triggered.insert(to)
        clearedSet.insert(from)
        clearedSet.insert(to)

        func enqueueIfSpecial(_ pos: GridPos) {
            guard pos.isValid(rows: rows, cols: cols) else { return }
            clearedSet.insert(pos)
            if let t = tiles[pos.row][pos.col], t.special.isSpecial, !triggered.contains(pos) {
                triggered.insert(pos)
                queue.append(pos)
            }
        }

        let sA = tileAtTo.special
        let sB = tileAtFrom.special

        if sA == .hyperNova || sB == .hyperNova {
            // Trainer Hyper Nova: 1-swipe full 8x8 nuclear wipe (every cell cleared once, all foils -1).
            var allPositions: [GridPos] = []
            for r in 0..<rows {
                for c in 0..<cols {
                    let pos = GridPos(row: r, col: c)
                    allPositions.append(pos)
                    clearedSet.insert(pos)
                    triggered.insert(pos)
                }
            }
            detonations.append(
                DetonationEvent(
                    center: to,
                    kind: .hyperNova,
                    affectedPositions: allPositions
                )
            )
        } else if sA == .magicCore && sB == .magicCore {
            // Combo 1: magicCore + magicCore -> Full 8x8 board clear (each cell cleared once, foil -1).
            var allPositions: [GridPos] = []
            for r in 0..<rows {
                for c in 0..<cols {
                    let pos = GridPos(row: r, col: c)
                    allPositions.append(pos)
                    clearedSet.insert(pos)
                    triggered.insert(pos)
                }
            }
            detonations.append(
                DetonationEvent(
                    center: to,
                    kind: .comboMagicMagic,
                    affectedPositions: allPositions
                )
            )
        } else if (sA == .magicCore && sB.isStriped) || (sB == .magicCore && sA.isStriped) {
            // Combo 2: magicCore + striped -> Convert all target-color normal tiles to random striped & detonate.
            let preferredColor = (sA == .magicCore) ? tileAtFrom.color : tileAtTo.color
            let (targetColor, transformed) = selectTargetColorNormalPositions(
                preferredColor: preferredColor,
                excluding: [from, to]
            )
            for pos in transformed {
                let randomStriped: SpecialType = randomBool() ? .stripedH : .stripedV
                tiles[pos.row][pos.col]?.special = randomStriped
                clearedSet.insert(pos)
                triggered.insert(pos)
                queue.append(pos)
            }
            // Also chain any pre-existing specials of that targetColor.
            for r in 0..<rows {
                for c in 0..<cols {
                    let pos = GridPos(row: r, col: c)
                    guard pos != from, pos != to, !triggered.contains(pos),
                          let t = tiles[r][c],
                          t.special != .magicCore,
                          t.color == targetColor else { continue }
                    enqueueIfSpecial(pos)
                }
            }
            let affected = Set([from, to] + transformed).sorted()
            detonations.append(
                DetonationEvent(
                    center: to,
                    kind: .comboMagicStriped(targetColor: targetColor, transformedPositions: transformed),
                    affectedPositions: affected
                )
            )
        } else if (sA == .magicCore && sB == .bomb) || (sB == .magicCore && sA == .bomb) {
            // Combo 3: magicCore + bomb -> Convert all target-color normal tiles to bombs & detonate.
            let preferredColor = (sA == .magicCore) ? tileAtFrom.color : tileAtTo.color
            let (targetColor, transformed) = selectTargetColorNormalPositions(
                preferredColor: preferredColor,
                excluding: [from, to]
            )
            for pos in transformed {
                tiles[pos.row][pos.col]?.special = .bomb
                clearedSet.insert(pos)
                triggered.insert(pos)
                queue.append(pos)
            }
            // Also chain any pre-existing specials of that targetColor.
            for r in 0..<rows {
                for c in 0..<cols {
                    let pos = GridPos(row: r, col: c)
                    guard pos != from, pos != to, !triggered.contains(pos),
                          let t = tiles[r][c],
                          t.special != .magicCore,
                          t.color == targetColor else { continue }
                    enqueueIfSpecial(pos)
                }
            }
            let affected = Set([from, to] + transformed).sorted()
            detonations.append(
                DetonationEvent(
                    center: to,
                    kind: .comboMagicBomb(targetColor: targetColor, transformedPositions: transformed),
                    affectedPositions: affected
                )
            )
        } else if sA == .magicCore || sB == .magicCore {
            // Direct trigger: magicCore + normal -> Clear all tiles of that normal tile's color.
            let targetColor = (sA == .magicCore) ? tileAtFrom.color : tileAtTo.color
            var affectedSet: Set<GridPos> = [from, to]
            for r in 0..<rows {
                for c in 0..<cols {
                    let pos = GridPos(row: r, col: c)
                    guard pos != from, pos != to,
                          let t = tiles[r][c],
                          t.special != .magicCore,
                          t.color == targetColor else { continue }
                    affectedSet.insert(pos)
                    enqueueIfSpecial(pos)
                }
            }
            detonations.append(
                DetonationEvent(
                    center: to,
                    kind: .magicCore(targetColor: targetColor),
                    affectedPositions: affectedSet.sorted()
                )
            )
        } else if sA.isStriped && sB.isStriped {
            // Combo 4: striped + striped -> Full cross (entire row + entire column at `to`).
            var affectedSet: Set<GridPos> = [from, to]
            for c in 0..<cols {
                let pos = GridPos(row: to.row, col: c)
                affectedSet.insert(pos)
                enqueueIfSpecial(pos)
            }
            for r in 0..<rows {
                let pos = GridPos(row: r, col: to.col)
                affectedSet.insert(pos)
                enqueueIfSpecial(pos)
            }
            detonations.append(
                DetonationEvent(
                    center: to,
                    kind: .comboStripedStriped,
                    affectedPositions: affectedSet.sorted()
                )
            )
        } else if (sA.isStriped && sB == .bomb) || (sB.isStriped && sA == .bomb) {
            // Combo 5: striped + bomb -> Giant cross (3 rows + 3 columns centered at `to`).
            var affectedSet: Set<GridPos> = [from, to]
            let rowStart = max(0, to.row - 1)
            let rowEnd = min(rows - 1, to.row + 1)
            let colStart = max(0, to.col - 1)
            let colEnd = min(cols - 1, to.col + 1)

            for r in rowStart...rowEnd {
                for c in 0..<cols {
                    let pos = GridPos(row: r, col: c)
                    affectedSet.insert(pos)
                    enqueueIfSpecial(pos)
                }
            }
            for c in colStart...colEnd {
                for r in 0..<rows {
                    let pos = GridPos(row: r, col: c)
                    affectedSet.insert(pos)
                    enqueueIfSpecial(pos)
                }
            }
            detonations.append(
                DetonationEvent(
                    center: to,
                    kind: .comboStripedBomb,
                    affectedPositions: affectedSet.sorted()
                )
            )
        } else {
            // Combo 6: bomb + bomb -> 5x5 heavy blast centered at `to`.
            var affectedSet: Set<GridPos> = [from, to]
            let rowStart = max(0, to.row - 2)
            let rowEnd = min(rows - 1, to.row + 2)
            let colStart = max(0, to.col - 2)
            let colEnd = min(cols - 1, to.col + 2)

            for r in rowStart...rowEnd {
                for c in colStart...colEnd {
                    let pos = GridPos(row: r, col: c)
                    affectedSet.insert(pos)
                    enqueueIfSpecial(pos)
                }
            }
            detonations.append(
                DetonationEvent(
                    center: to,
                    kind: .comboBombBomb,
                    affectedPositions: affectedSet.sorted()
                )
            )
        }

        // Drain all chain-triggered specials via BFS (anti-infinite-loop guarded by `triggered`).
        drainDetonationQueue(
            queue: &queue,
            triggered: &triggered,
            clearedSet: &clearedSet,
            detonations: &detonations
        )

        return finalizeWave(
            comboIndex: comboIndex,
            clearedSet: clearedSet,
            detonations: detonations,
            spawnedSpecials: []
        )
    }

    // MARK: - Wave Resolution: Standard & Cascade Matches

    private func resolveMatchWave(matches: [MatchGroup], comboIndex: Int) -> ResolutionWave {
        var clearedSet = Set<GridPos>()
        var triggered = Set<GridPos>()
        var queue: [GridPos] = []
        var detonations: [DetonationEvent] = []
        var spawnedSpecials: [SpawnedSpecial] = []
        var usedAnchors = Set<GridPos>()

        for group in matches {
            for pos in group.positions {
                clearedSet.insert(pos)
                if let tile = tiles[pos.row][pos.col], tile.special.isSpecial, !triggered.contains(pos) {
                    triggered.insert(pos)
                    queue.append(pos)
                }
            }

            if group.spawnedSpecial != .none,
               let anchor = group.anchorPosition,
               !usedAnchors.contains(anchor) {
                usedAnchors.insert(anchor)
                let forgedTile = Tile(color: group.color, special: group.spawnedSpecial)
                let sources = group.positions.filter { $0 != anchor }
                spawnedSpecials.append(
                    SpawnedSpecial(position: anchor, tile: forgedTile, sourcePositions: sources)
                )
            }
        }

        // Drain BFS detonation queue for any special tiles matched or struck by blasts.
        drainDetonationQueue(
            queue: &queue,
            triggered: &triggered,
            clearedSet: &clearedSet,
            detonations: &detonations
        )

        return finalizeWave(
            comboIndex: comboIndex,
            clearedSet: clearedSet,
            detonations: detonations,
            spawnedSpecials: spawnedSpecials
        )
    }

    // MARK: - BFS Chain Detonation Engine (Cycle-Proof)

    private func recordHit(
        _ pos: GridPos,
        queue: inout [GridPos],
        triggered: inout Set<GridPos>,
        clearedSet: inout Set<GridPos>
    ) {
        guard pos.isValid(rows: rows, cols: cols) else { return }
        clearedSet.insert(pos)
        if let hitTile = tiles[pos.row][pos.col],
           hitTile.special.isSpecial,
           !triggered.contains(pos) {
            triggered.insert(pos)
            queue.append(pos)
        }
    }

    private func drainDetonationQueue(
        queue: inout [GridPos],
        triggered: inout Set<GridPos>,
        clearedSet: inout Set<GridPos>,
        detonations: inout [DetonationEvent]
    ) {
        var head = 0
        while head < queue.count {
            let center = queue[head]
            head += 1

            guard let tile = tiles[center.row][center.col] else { continue }

            switch tile.special {
            case .none:
                break

            case .stripedH:
                let affected = (0..<cols).map { GridPos(row: center.row, col: $0) }
                for pos in affected {
                    recordHit(pos, queue: &queue, triggered: &triggered, clearedSet: &clearedSet)
                }
                detonations.append(
                    DetonationEvent(center: center, kind: .stripedH, affectedPositions: affected)
                )

            case .stripedV:
                let affected = (0..<rows).map { GridPos(row: $0, col: center.col) }
                for pos in affected {
                    recordHit(pos, queue: &queue, triggered: &triggered, clearedSet: &clearedSet)
                }
                detonations.append(
                    DetonationEvent(center: center, kind: .stripedV, affectedPositions: affected)
                )

            case .bomb:
                var affected: [GridPos] = []
                let rStart = max(0, center.row - 1)
                let rEnd = min(rows - 1, center.row + 1)
                let cStart = max(0, center.col - 1)
                let cEnd = min(cols - 1, center.col + 1)
                for r in rStart...rEnd {
                    for c in cStart...cEnd {
                        let pos = GridPos(row: r, col: c)
                        affected.append(pos)
                        recordHit(pos, queue: &queue, triggered: &triggered, clearedSet: &clearedSet)
                    }
                }
                detonations.append(
                    DetonationEvent(center: center, kind: .bomb, affectedPositions: affected)
                )

            case .magicCore:
                let targetColor = mostFrequentColorOnBoard(excluding: triggered) ?? tile.color
                var affectedSet: Set<GridPos> = [center]
                for r in 0..<rows {
                    for c in 0..<cols {
                        let pos = GridPos(row: r, col: c)
                        guard let other = tiles[r][c],
                              !other.special.isWildCore,
                              other.color == targetColor else { continue }
                        affectedSet.insert(pos)
                        recordHit(pos, queue: &queue, triggered: &triggered, clearedSet: &clearedSet)
                    }
                }
                detonations.append(
                    DetonationEvent(
                        center: center,
                        kind: .magicCore(targetColor: targetColor),
                        affectedPositions: affectedSet.sorted()
                    )
                )

            case .hyperNova:
                var allPositions: [GridPos] = []
                for r in 0..<rows {
                    for c in 0..<cols {
                        let pos = GridPos(row: r, col: c)
                        allPositions.append(pos)
                        clearedSet.insert(pos)
                        triggered.insert(pos)
                    }
                }
                detonations.append(
                    DetonationEvent(
                        center: center,
                        kind: .hyperNova,
                        affectedPositions: allPositions
                    )
                )
            }
        }
    }

    // MARK: - Finalize Wave (Clear -> Foil Damage -> Spawn Specials -> Gravity -> Refill)

    private func finalizeWave(
        comboIndex: Int,
        clearedSet: Set<GridPos>,
        detonations: [DetonationEvent],
        spawnedSpecials: [SpawnedSpecial]
    ) -> ResolutionWave {
        let sortedCleared = clearedSet.sorted()
        var damagedFoils: [FoilDamageEvent] = []

        // 1. Remove cleared tiles & decrement gold foil once per cleared cell.
        for pos in sortedCleared {
            tiles[pos.row][pos.col] = nil
            let currentFoil = foils[pos.row][pos.col]
            if currentFoil != .none {
                let updatedFoil = currentFoil.damaged()
                foils[pos.row][pos.col] = updatedFoil
                damagedFoils.append(
                    FoilDamageEvent(
                        position: pos,
                        previousFoil: currentFoil,
                        newFoil: updatedFoil
                    )
                )
            }
        }

        // 2. Place newly forged special tiles at their match anchors (surviving this wave's clear).
        for spawn in spawnedSpecials {
            tiles[spawn.position.row][spawn.position.col] = spawn.tile
        }

        // 3. Apply downward gravity & refill empty top slots.
        let (fallMoves, newTiles) = applyGravityAndRefill()

        return ResolutionWave(
            comboIndex: comboIndex,
            clearedPositions: sortedCleared,
            detonations: detonations,
            spawnedSpecials: spawnedSpecials,
            damagedFoils: damagedFoils,
            fallMoves: fallMoves,
            newTiles: newTiles
        )
    }

    private func applyGravityAndRefill() -> ([TileFallMove], [TileSpawnMove]) {
        var fallMoves: [TileFallMove] = []
        var newTiles: [TileSpawnMove] = []

        for c in 0..<cols {
            var writeRow = rows - 1
            for r in stride(from: rows - 1, through: 0, by: -1) {
                guard let tile = tiles[r][c] else { continue }
                if r != writeRow {
                    tiles[writeRow][c] = tile
                    tiles[r][c] = nil
                    fallMoves.append(
                        TileFallMove(
                            tileID: tile.id,
                            from: GridPos(row: r, col: c),
                            to: GridPos(row: writeRow, col: c)
                        )
                    )
                }
                writeRow -= 1
            }

            // Refill empty cells from bottom of vacant top zone upward so all drop identically in parallel.
            if writeRow >= 0 {
                var spawnRow = -1
                for targetRow in stride(from: writeRow, through: 0, by: -1) {
                    let color = randomColor()
                    let tile = Tile(color: color, special: .none)
                    tiles[targetRow][c] = tile
                    newTiles.append(
                        TileSpawnMove(
                            tile: tile,
                            spawnRow: spawnRow,
                            to: GridPos(row: targetRow, col: c)
                        )
                    )
                    spawnRow -= 1
                }
            }
        }

        return (fallMoves, newTiles)
    }

    // MARK: - Helpers

    private func selectTargetColorNormalPositions(
        preferredColor: TileColor,
        excluding excluded: Set<GridPos>
    ) -> (TileColor, [GridPos]) {
        let preferredMatches = normalPositions(ofColor: preferredColor, excluding: excluded)
        if !preferredMatches.isEmpty {
            return (preferredColor, preferredMatches)
        }
        // Fallback to the most frequent normal color currently on the board.
        if let fallbackColor = mostFrequentNormalColor(excluding: excluded) {
            return (fallbackColor, normalPositions(ofColor: fallbackColor, excluding: excluded))
        }
        return (preferredColor, [])
    }

    private func normalPositions(ofColor color: TileColor, excluding excluded: Set<GridPos>) -> [GridPos] {
        var result: [GridPos] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let pos = GridPos(row: r, col: c)
                guard !excluded.contains(pos),
                      let t = tiles[r][c],
                      t.special == .none,
                      t.color == color else { continue }
                result.append(pos)
            }
        }
        return result
    }

    private func mostFrequentNormalColor(excluding excluded: Set<GridPos>) -> TileColor? {
        var counts: [TileColor: Int] = [:]
        for r in 0..<rows {
            for c in 0..<cols {
                let pos = GridPos(row: r, col: c)
                guard !excluded.contains(pos),
                      let t = tiles[r][c],
                      t.special == .none else { continue }
                counts[t.color, default: 0] += 1
            }
        }
        return TileColor.allCases.max { lhs, rhs in
            let lCount = counts[lhs, default: 0]
            let rCount = counts[rhs, default: 0]
            if lCount != rCount { return lCount < rCount }
            return lhs.rawValue > rhs.rawValue
        }.flatMap { counts[$0, default: 0] > 0 ? $0 : nil }
    }

    private func mostFrequentColorOnBoard(excluding excluded: Set<GridPos>) -> TileColor? {
        var counts: [TileColor: Int] = [:]
        for r in 0..<rows {
            for c in 0..<cols {
                let pos = GridPos(row: r, col: c)
                guard !excluded.contains(pos),
                      let t = tiles[r][c],
                      !t.special.isWildCore else { continue }
                counts[t.color, default: 0] += 1
            }
        }
        return TileColor.allCases.max { lhs, rhs in
            let lCount = counts[lhs, default: 0]
            let rCount = counts[rhs, default: 0]
            if lCount != rCount { return lCount < rCount }
            return lhs.rawValue > rhs.rawValue
        }.flatMap { counts[$0, default: 0] > 0 ? $0 : nil }
    }

    private func randomColor() -> TileColor {
        let all = TileColor.allCases
        let poolCount = min(max(activeColorCount, 3), all.count)
        let index = Int(rng.next() % UInt64(poolCount))
        return all[index]
    }

    private func randomBool() -> Bool {
        (rng.next() & 1) == 0
    }

    private func randomElement<T>(from array: [T]) -> T? {
        guard !array.isEmpty else { return nil }
        let index = Int(rng.next() % UInt64(array.count))
        return array[index]
    }

    private func fisherYatesShuffle<T>(_ array: inout [T]) {
        guard array.count > 1 else { return }
        for i in stride(from: array.count - 1, through: 1, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            if i != j {
                array.swapAt(i, j)
            }
        }
    }
}
