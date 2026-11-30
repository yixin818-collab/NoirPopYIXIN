import XCTest
@testable import NoirPop

final class BoardLogicTests: XCTestCase {

    // MARK: - Helpers

    /// Generates an 8x8 algebraic lattice `(2*r + c) % 5` with zero matches and zero valid moves.
    private func makeDeadlockTiles() -> [[Tile?]] {
        let colors = TileColor.allCases
        return (0..<BoardConstants.rows).map { r in
            (0..<BoardConstants.cols).map { c in
                Tile(color: colors[(r * 2 + c) % colors.count], special: .none)
            }
        }
    }

    private func makeEmptyFoils() -> [[CellFoil]] {
        Array(
            repeating: Array(repeating: CellFoil.none, count: BoardConstants.cols),
            count: BoardConstants.rows
        )
    }

    private func setTile(
        _ grid: inout [[Tile?]],
        row: Int,
        col: Int,
        color: TileColor,
        special: SpecialType = .none
    ) {
        grid[row][col] = Tile(color: color, special: special)
    }

    // MARK: - 1. Initialization & Deadlock Protection

    func testInitialBoardsHaveZeroMatchesAndAtLeastOneValidMove() {
        for seed in UInt64(1)...UInt64(50) {
            let board = BoardModel(rng: SeededRandomNumberGenerator(seed: seed))
            XCTAssertEqual(board.rows, 8)
            XCTAssertEqual(board.cols, 8)

            // Every cell must be occupied by a non-nil normal tile.
            for r in 0..<8 {
                for c in 0..<8 {
                    let tile = board.tile(at: GridPos(row: r, col: c))
                    XCTAssertNotNil(tile, "Seed \(seed): cell (\(r),\(c)) should not be nil")
                    XCTAssertEqual(tile?.special, .none)
                }
            }

            XCTAssertFalse(
                MatchDetector.hasAnyMatch(in: board.tiles),
                "Seed \(seed): initial board must have zero 3-matches"
            )
            XCTAssertFalse(
                board.findValidMoves().isEmpty,
                "Seed \(seed): initial board must have at least 1 valid move"
            )
        }
    }

    func testDeadlockDetectionAndShufflePreservesSpecialsAndFoils() {
        var tiles = makeDeadlockTiles()
        var foils = makeEmptyFoils()

        // Upgrade 3 non-adjacent tiles into specials while keeping their lattice colors,
        // guaranteeing zero matches and zero valid moves prior to shuffleBoard().
        let posA = GridPos(row: 1, col: 1)
        let posB = GridPos(row: 4, col: 4)
        let posC = GridPos(row: 6, col: 6)
        let specialA = Tile(color: tiles[posA.row][posA.col]!.color, special: .stripedH)
        let specialB = Tile(color: tiles[posB.row][posB.col]!.color, special: .bomb)
        let specialC = Tile(color: tiles[posC.row][posC.col]!.color, special: .stripedV)

        tiles[posA.row][posA.col] = specialA
        tiles[posB.row][posB.col] = specialB
        tiles[posC.row][posC.col] = specialC

        foils[0][0] = .doubleGold
        foils[1][1] = .singleGold
        foils[4][4] = .doubleGold
        foils[7][7] = .singleGold

        let board = BoardModel(
            customTiles: tiles,
            foils: foils,
            rng: SeededRandomNumberGenerator(seed: 42)
        )

        // Confirm pre-shuffle deadlock state.
        XCTAssertFalse(MatchDetector.hasAnyMatch(in: board.tiles))
        XCTAssertTrue(board.findValidMoves().isEmpty, "Fixture should start as a true deadlock")

        let shuffled = board.shuffleBoard()
        XCTAssertTrue(shuffled, "shuffleBoard() should recover from deadlock")
        XCTAssertFalse(MatchDetector.hasAnyMatch(in: board.tiles), "Post-shuffle must have zero matches")
        XCTAssertFalse(board.findValidMoves().isEmpty, "Post-shuffle must have >= 1 valid move")

        // Verify all specials kept their exact position, ID, color, and special type.
        XCTAssertEqual(board.tile(at: posA), specialA)
        XCTAssertEqual(board.tile(at: posB), specialB)
        XCTAssertEqual(board.tile(at: posC), specialC)

        // Verify all 64 foil cells remained completely untouched.
        for r in 0..<8 {
            for c in 0..<8 {
                XCTAssertEqual(board.foil(at: GridPos(row: r, col: c)), foils[r][c])
            }
        }
    }

    // MARK: - 2. Match Priority, Striped Orientation & Spawn Anchor Rules

    func testStraightFiveSpawnsMagicCoreAtPlayerDestination() throws {
        var tiles = makeDeadlockTiles()
        // Row 3: P P [O] P P at cols 1..5; (2,3) = P.
        // Swapping (2,3) -> (3,3) creates a horizontal 5-in-a-row anchored strictly at (3,3).
        setTile(&tiles, row: 3, col: 1, color: .pearlWhite)
        setTile(&tiles, row: 3, col: 2, color: .pearlWhite)
        setTile(&tiles, row: 3, col: 3, color: .obsidianBlack)
        setTile(&tiles, row: 3, col: 4, color: .pearlWhite)
        setTile(&tiles, row: 3, col: 5, color: .pearlWhite)
        setTile(&tiles, row: 2, col: 3, color: .pearlWhite)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 101))
        let result = board.performSwap(
            from: GridPos(row: 2, col: 3),
            to: GridPos(row: 3, col: 3),
            autoShuffleOnDeadlock: false
        )

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.comboIndex, 1)
        XCTAssertEqual(wave1.spawnedSpecials.count, 1)
        XCTAssertEqual(wave1.spawnedSpecials[0].position, GridPos(row: 3, col: 3))
        XCTAssertEqual(wave1.spawnedSpecials[0].tile.special, .magicCore)
    }

    func testStraightFiveBeatsTShapePriority() throws {
        var tiles = makeDeadlockTiles()
        // Construct a 5-horizontal + 3-vertical T-shape intersecting at (3,3):
        // Straight 5+ -> magicCore MUST beat L/T 5+ -> bomb.
        setTile(&tiles, row: 3, col: 1, color: .champagneGold)
        setTile(&tiles, row: 3, col: 2, color: .champagneGold)
        setTile(&tiles, row: 3, col: 3, color: .obsidianBlack)
        setTile(&tiles, row: 3, col: 4, color: .champagneGold)
        setTile(&tiles, row: 3, col: 5, color: .champagneGold)
        setTile(&tiles, row: 4, col: 3, color: .champagneGold)
        setTile(&tiles, row: 5, col: 3, color: .champagneGold)
        setTile(&tiles, row: 2, col: 3, color: .champagneGold)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 102))
        let result = board.performSwap(
            from: GridPos(row: 2, col: 3),
            to: GridPos(row: 3, col: 3),
            autoShuffleOnDeadlock: false
        )

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.spawnedSpecials.count, 1)
        XCTAssertEqual(wave1.spawnedSpecials[0].position, GridPos(row: 3, col: 3))
        XCTAssertEqual(wave1.spawnedSpecials[0].tile.special, .magicCore)
    }

    func testLAndTShapeSpawnsBombAndBeatsStraightFour() throws {
        var tiles = makeDeadlockTiles()
        // 4-horizontal (cols 1..4) intersecting 3-vertical (rows 3..5) at (3,3) -> 6-cell T-shape.
        // L/T 5+ -> bomb MUST beat straight 4 -> striped.
        setTile(&tiles, row: 3, col: 1, color: .blackGold)
        setTile(&tiles, row: 3, col: 2, color: .blackGold)
        setTile(&tiles, row: 3, col: 3, color: .pearlWhite)
        setTile(&tiles, row: 3, col: 4, color: .blackGold)
        setTile(&tiles, row: 4, col: 3, color: .blackGold)
        setTile(&tiles, row: 5, col: 3, color: .blackGold)
        setTile(&tiles, row: 2, col: 3, color: .blackGold)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 103))
        let result = board.performSwap(
            from: GridPos(row: 2, col: 3),
            to: GridPos(row: 3, col: 3),
            autoShuffleOnDeadlock: false
        )

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.spawnedSpecials.count, 1)
        XCTAssertEqual(wave1.spawnedSpecials[0].position, GridPos(row: 3, col: 3))
        XCTAssertEqual(wave1.spawnedSpecials[0].tile.special, .bomb)
    }

    func testFourMatchHorizontalSwipeGeneratesStripedHAtDestination() throws {
        var tiles = makeDeadlockTiles()
        // Vertical column 3 has champagneGold at rows 1, 2, 4; (3,2) = champagneGold.
        // Player swipes HORIZONTALLY from (3,2) -> (3,3), creating an exact vertical 4-match.
        // Per rule: horizontal swipe -> stripedH at destination (3,3)!
        setTile(&tiles, row: 1, col: 3, color: .champagneGold)
        setTile(&tiles, row: 2, col: 3, color: .champagneGold)
        setTile(&tiles, row: 3, col: 3, color: .obsidianBlack)
        setTile(&tiles, row: 4, col: 3, color: .champagneGold)
        setTile(&tiles, row: 3, col: 2, color: .champagneGold)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 104))
        let result = board.performSwap(
            from: GridPos(row: 3, col: 2),
            to: GridPos(row: 3, col: 3),
            autoShuffleOnDeadlock: false
        )

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.spawnedSpecials.count, 1)
        XCTAssertEqual(wave1.spawnedSpecials[0].position, GridPos(row: 3, col: 3))
        XCTAssertEqual(wave1.spawnedSpecials[0].tile.special, .stripedH)
    }

    func testFourMatchVerticalSwipeGeneratesStripedVAtDestination() throws {
        var tiles = makeDeadlockTiles()
        // Horizontal row 3 has whiteGold at cols 1, 2, 4; (2,3) = whiteGold.
        // Player swipes VERTICALLY from (2,3) -> (3,3), creating an exact horizontal 4-match.
        // Per rule: vertical swipe -> stripedV at destination (3,3)!
        setTile(&tiles, row: 3, col: 1, color: .whiteGold)
        setTile(&tiles, row: 3, col: 2, color: .whiteGold)
        setTile(&tiles, row: 3, col: 3, color: .obsidianBlack)
        setTile(&tiles, row: 3, col: 4, color: .whiteGold)
        setTile(&tiles, row: 2, col: 3, color: .whiteGold)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 105))
        let result = board.performSwap(
            from: GridPos(row: 2, col: 3),
            to: GridPos(row: 3, col: 3),
            autoShuffleOnDeadlock: false
        )

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.spawnedSpecials.count, 1)
        XCTAssertEqual(wave1.spawnedSpecials[0].position, GridPos(row: 3, col: 3))
        XCTAssertEqual(wave1.spawnedSpecials[0].tile.special, .stripedV)
    }

    func testCascadeMatchFollowsBarDirectionAndSpawnsAtMidpointOrIntersection() {
        // Horizontal 4-run without swap context -> stripedH at midpoint.
        var hGrid = makeDeadlockTiles()
        for c in 2...5 {
            setTile(&hGrid, row: 4, col: c, color: .pearlWhite)
        }
        let hMatches = MatchDetector.detectMatches(in: hGrid, swapContext: nil)
        XCTAssertEqual(hMatches.count, 1)
        XCTAssertEqual(hMatches[0].spawnedSpecial, .stripedH)
        XCTAssertEqual(hMatches[0].anchorPosition, GridPos(row: 4, col: 4))

        // Vertical 4-run without swap context -> stripedV at midpoint.
        var vGrid = makeDeadlockTiles()
        for r in 2...5 {
            setTile(&vGrid, row: r, col: 3, color: .champagneGold)
        }
        let vMatches = MatchDetector.detectMatches(in: vGrid, swapContext: nil)
        XCTAssertEqual(vMatches.count, 1)
        XCTAssertEqual(vMatches[0].spawnedSpecial, .stripedV)
        XCTAssertEqual(vMatches[0].anchorPosition, GridPos(row: 4, col: 3))

        // Exact 5-cell L-shape without swap context -> bomb strictly at intersection (4, 2).
        var lGrid = makeDeadlockTiles()
        for c in 2...4 {
            setTile(&lGrid, row: 4, col: c, color: .blackGold)
        }
        for r in 2...4 {
            setTile(&lGrid, row: r, col: 2, color: .blackGold)
        }
        setTile(&lGrid, row: 5, col: 2, color: .pearlWhite)
        let lMatches = MatchDetector.detectMatches(in: lGrid, swapContext: nil)
        XCTAssertEqual(lMatches.count, 1)
        XCTAssertEqual(lMatches[0].spawnedSpecial, .bomb)
        XCTAssertEqual(lMatches[0].anchorPosition, GridPos(row: 4, col: 2))
    }

    // MARK: - 3. All 7 Direct-Trigger Special Swaps (No 3-Match Required)

    func testMagicCorePlusNormalClearsAllOfTargetColor() throws {
        var tiles = makeDeadlockTiles()
        let magicPos = GridPos(row: 3, col: 3)
        let normalPos = GridPos(row: 3, col: 4)
        setTile(&tiles, row: magicPos.row, col: magicPos.col, color: .obsidianBlack, special: .magicCore)
        let targetColor = tiles[normalPos.row][normalPos.col]!.color

        var expected = Set<GridPos>([magicPos, normalPos])
        for r in 0..<8 {
            for c in 0..<8 {
                if let t = tiles[r][c], t.special != .magicCore, t.color == targetColor {
                    expected.insert(GridPos(row: r, col: c))
                }
            }
        }

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 201))
        let result = board.performSwap(from: magicPos, to: normalPos, autoShuffleOnDeadlock: false)

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(Set(wave1.clearedPositions), expected)
        XCTAssertEqual(wave1.detonations.first?.kind, .magicCore(targetColor: targetColor))
    }

    func testStripedPlusStripedClearsCross() throws {
        var tiles = makeDeadlockTiles()
        let from = GridPos(row: 4, col: 3)
        let to = GridPos(row: 4, col: 4)
        setTile(&tiles, row: from.row, col: from.col, color: .pearlWhite, special: .stripedH)
        setTile(&tiles, row: to.row, col: to.col, color: .obsidianBlack, special: .stripedV)

        var expected = Set<GridPos>()
        for c in 0..<8 { expected.insert(GridPos(row: to.row, col: c)) }
        for r in 0..<8 { expected.insert(GridPos(row: r, col: to.col)) }

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 202))
        let result = board.performSwap(from: from, to: to, autoShuffleOnDeadlock: false)

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(Set(wave1.clearedPositions), expected)
        XCTAssertEqual(wave1.clearedPositions.count, 15) // 8 + 8 - 1 intersection
        XCTAssertEqual(wave1.detonations.first?.kind, .comboStripedStriped)
        XCTAssertEqual(wave1.detonations.first?.center, to)
    }

    func testStripedPlusBombClearsGiantCross3x3RowsAndCols() throws {
        var tiles = makeDeadlockTiles()
        let from = GridPos(row: 4, col: 3)
        let to = GridPos(row: 4, col: 4)
        setTile(&tiles, row: from.row, col: from.col, color: .champagneGold, special: .stripedH)
        setTile(&tiles, row: to.row, col: to.col, color: .blackGold, special: .bomb)

        var expected = Set<GridPos>()
        for r in 3...5 {
            for c in 0..<8 { expected.insert(GridPos(row: r, col: c)) }
        }
        for c in 3...5 {
            for r in 0..<8 { expected.insert(GridPos(row: r, col: c)) }
        }

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 203))
        let result = board.performSwap(from: from, to: to, autoShuffleOnDeadlock: false)

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(Set(wave1.clearedPositions), expected)
        XCTAssertEqual(wave1.clearedPositions.count, 39) // 24 + 24 - 9 overlap
        XCTAssertEqual(wave1.detonations.first?.kind, .comboStripedBomb)
    }

    func testBombPlusBombClears5x5AreaIncludingCornerClamping() throws {
        // Center 5x5 -> 25 cells
        var tiles = makeDeadlockTiles()
        let from = GridPos(row: 4, col: 3)
        let to = GridPos(row: 4, col: 4)
        setTile(&tiles, row: from.row, col: from.col, color: .pearlWhite, special: .bomb)
        setTile(&tiles, row: to.row, col: to.col, color: .whiteGold, special: .bomb)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 204))
        let result = board.performSwap(from: from, to: to, autoShuffleOnDeadlock: false)

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.clearedPositions.count, 25)
        XCTAssertEqual(wave1.detonations.first?.kind, .comboBombBomb)

        // Corner boundary check at (0,0) -> 3x3 = 9 cells, no out-of-bounds crash
        var cornerTiles = makeDeadlockTiles()
        setTile(&cornerTiles, row: 0, col: 1, color: .pearlWhite, special: .bomb)
        setTile(&cornerTiles, row: 0, col: 0, color: .whiteGold, special: .bomb)

        let cornerBoard = BoardModel(customTiles: cornerTiles, rng: SeededRandomNumberGenerator(seed: 205))
        let cornerResult = cornerBoard.performSwap(
            from: GridPos(row: 0, col: 1),
            to: GridPos(row: 0, col: 0),
            autoShuffleOnDeadlock: false
        )
        XCTAssertTrue(cornerResult.isValid)
        XCTAssertEqual(cornerResult.waves.first?.clearedPositions.count, 9)
    }

    func testMagicCorePlusStripedTransformsAndDetonates() throws {
        var tiles = makeDeadlockTiles()
        let from = GridPos(row: 3, col: 3)
        let to = GridPos(row: 3, col: 4)
        setTile(&tiles, row: from.row, col: from.col, color: .obsidianBlack, special: .magicCore)
        setTile(&tiles, row: to.row, col: to.col, color: .pearlWhite, special: .stripedH)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 206))
        let result = board.performSwap(from: from, to: to, autoShuffleOnDeadlock: false)

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        guard case let .comboMagicStriped(targetColor, transformed) = wave1.detonations.first?.kind else {
            XCTFail("Expected comboMagicStriped detonation event")
            return
        }
        XCTAssertEqual(targetColor, .pearlWhite)
        XCTAssertFalse(transformed.isEmpty)
        // Every transformed tile must have been subsequently detonated as stripedH or stripedV.
        let individualDetonationCenters = Set(wave1.detonations.dropFirst().map { $0.center })
        for pos in transformed {
            XCTAssertTrue(individualDetonationCenters.contains(pos))
        }
    }

    func testMagicCorePlusBombTransformsAndDetonates() throws {
        var tiles = makeDeadlockTiles()
        let from = GridPos(row: 3, col: 3)
        let to = GridPos(row: 3, col: 4)
        setTile(&tiles, row: from.row, col: from.col, color: .obsidianBlack, special: .magicCore)
        setTile(&tiles, row: to.row, col: to.col, color: .champagneGold, special: .bomb)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 207))
        let result = board.performSwap(from: from, to: to, autoShuffleOnDeadlock: false)

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        guard case let .comboMagicBomb(targetColor, transformed) = wave1.detonations.first?.kind else {
            XCTFail("Expected comboMagicBomb detonation event")
            return
        }
        XCTAssertEqual(targetColor, .champagneGold)
        XCTAssertFalse(transformed.isEmpty)
        let bombDetonationCenters = Set(
            wave1.detonations.dropFirst()
                .filter { $0.kind == .bomb }
                .map { $0.center }
        )
        for pos in transformed {
            XCTAssertTrue(bombDetonationCenters.contains(pos))
        }
    }

    func testMagicCorePlusMagicCoreClearsEntireBoardAndDecrementsAllFoilsOnce() throws {
        var tiles = makeDeadlockTiles()
        var foils = makeEmptyFoils()
        for r in 0..<8 {
            for c in 0..<8 {
                foils[r][c] = (r + c).isMultiple(of: 2) ? .doubleGold : .singleGold
            }
        }

        let from = GridPos(row: 3, col: 3)
        let to = GridPos(row: 3, col: 4)
        setTile(&tiles, row: from.row, col: from.col, color: .pearlWhite, special: .magicCore)
        setTile(&tiles, row: to.row, col: to.col, color: .obsidianBlack, special: .magicCore)

        let board = BoardModel(customTiles: tiles, foils: foils, rng: SeededRandomNumberGenerator(seed: 208))
        let result = board.performSwap(from: from, to: to, autoShuffleOnDeadlock: false)

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.clearedPositions.count, 64)
        XCTAssertEqual(wave1.damagedFoils.count, 64)
        XCTAssertEqual(wave1.detonations.first?.kind, .comboMagicMagic)

        // Check wave 1 foil transitions recorded accurately: doubleGold -> singleGold, singleGold -> none.
        for event in wave1.damagedFoils {
            let expectedPrev: CellFoil = (event.position.row + event.position.col).isMultiple(of: 2)
                ? .doubleGold
                : .singleGold
            XCTAssertEqual(event.previousFoil, expectedPrev)
            XCTAssertEqual(event.newFoil, expectedPrev.damaged())
        }
    }

    // MARK: - 4. BFS Chain Detonation Anti-Infinite-Loop Verification

    func testAll64BombsAndSpecialsChainDetonateWithoutInfiniteLoop() throws {
        var tiles: [[Tile?]] = Array(
            repeating: Array(repeating: nil, count: 8),
            count: 8
        )
        let colors = TileColor.allCases
        for r in 0..<8 {
            for c in 0..<8 {
                let special: SpecialType
                switch (r + c) % 4 {
                case 0: special = .bomb
                case 1: special = .stripedH
                case 2: special = .stripedV
                default: special = .magicCore
                }
                tiles[r][c] = Tile(color: colors[(r * 3 + c) % colors.count], special: special)
            }
        }
        // Trigger a bomb + bomb combo in the center to ignite the entire 64-special board.
        tiles[3][3] = Tile(color: .pearlWhite, special: .bomb)
        tiles[3][4] = Tile(color: .obsidianBlack, special: .bomb)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 301))
        let result = board.performSwap(
            from: GridPos(row: 3, col: 3),
            to: GridPos(row: 3, col: 4),
            autoShuffleOnDeadlock: false
        )

        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.clearedPositions.count, 64)
        // Each special coordinate may detonate at most once in the BFS queue!
        let secondaryCenters = wave1.detonations.dropFirst().map { $0.center }
        XCTAssertEqual(secondaryCenters.count, Set(secondaryCenters).count, "No special may detonate twice in one wave")
        XCTAssertLessThanOrEqual(wave1.detonations.count, 64)
    }

    // MARK: - 5. Invalid Swaps & Boundary Conditions

    func testInvalidSwapsLeaveBoardUnchanged() {
        let tiles = makeDeadlockTiles()
        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 401))
        let snapshot = board.tiles

        // 1. Out of bounds
        let oob = board.performSwap(from: GridPos(row: -1, col: 0), to: GridPos(row: 0, col: 0))
        XCTAssertFalse(oob.isValid)
        XCTAssertTrue(oob.waves.isEmpty)

        // 2. Non-adjacent swap
        let nonAdj = board.performSwap(from: GridPos(row: 0, col: 0), to: GridPos(row: 2, col: 2))
        XCTAssertFalse(nonAdj.isValid)

        // 3. Same cell
        let sameCell = board.performSwap(from: GridPos(row: 1, col: 1), to: GridPos(row: 1, col: 1))
        XCTAssertFalse(sameCell.isValid)

        // 4. Adjacent normal swap that produces no 3-match
        let noMatch = board.performSwap(from: GridPos(row: 0, col: 0), to: GridPos(row: 0, col: 1))
        XCTAssertFalse(noMatch.isValid)

        XCTAssertEqual(board.tiles, snapshot, "Board must be untouched after invalid swaps")
    }

    // MARK: - 6. Gravity, Refill & Long-Running Gameplay Fuzz Stress Test

    func testGravityRefillAnd200RandomMovesMaintainAllInvariants() {
        let board = BoardModel(rng: SeededRandomNumberGenerator(seed: 999))

        for step in 1...200 {
            let validMoves = board.findValidMoves()
            XCTAssertFalse(validMoves.isEmpty, "Step \(step): board should always have >= 1 valid move")

            let move = validMoves[step % validMoves.count]
            let result = board.performSwap(from: move.from, to: move.to, autoShuffleOnDeadlock: true)
            XCTAssertTrue(result.isValid, "Step \(step): move reported by findValidMoves() must be valid")
            XCTAssertFalse(result.waves.isEmpty)

            // Verify sequential comboIndex (1, 2, 3...)
            for (idx, wave) in result.waves.enumerated() {
                XCTAssertEqual(wave.comboIndex, idx + 1)
                XCTAssertFalse(wave.clearedPositions.isEmpty)
            }

            // Board must always be completely full (64 non-nil tiles) with zero residual matches.
            for r in 0..<8 {
                for c in 0..<8 {
                    XCTAssertNotNil(board.tile(at: GridPos(row: r, col: c)))
                }
            }
            XCTAssertFalse(MatchDetector.hasAnyMatch(in: board.tiles), "Step \(step): no residual matches allowed")
        }
    }

    // MARK: - 7. Campaign 20-Level Configs & Bonus Time Fireworks

    func testAll20CampaignLevelsInitializeCleanlyWithValidFoilLayouts() {
        XCTAssertEqual(LevelConfig.allLevels.count, 20)
        for (idx, level) in LevelConfig.allLevels.enumerated() {
            XCTAssertEqual(level.id, idx + 1)
            XCTAssertGreaterThanOrEqual(level.moveLimit, 18)
            XCTAssertLessThanOrEqual(level.moveLimit, 30)
            XCTAssertGreaterThan(level.totalFoilLayers, 0)

            let board = BoardModel(foils: level.foils, rng: SeededRandomNumberGenerator(seed: UInt64(idx + 500)))
            XCTAssertEqual(board.remainingFoilLayers, level.totalFoilLayers)
            XCTAssertFalse(MatchDetector.hasAnyMatch(in: board.tiles))
            XCTAssertFalse(board.findValidMoves().isEmpty)
        }
    }

    func testBonusTimeConvertsNormalsAndDetonatesWithoutLoop() throws {
        let board = BoardModel(rng: SeededRandomNumberGenerator(seed: 777))
        var convertedPositions: [GridPos] = []
        for _ in 0..<5 {
            let converted = try XCTUnwrap(board.convertRandomNormalTileToBonusSpecial())
            XCTAssertTrue(converted.tile.special.isSpecial)
            convertedPositions.append(converted.position)
        }
        XCTAssertEqual(Set(convertedPositions).count, 5)

        var safetySteps = 0
        while let specialPos = board.allSpecialPositions().first, safetySteps < 20 {
            let waves = board.detonateSpecialAt(specialPos, startingComboIndex: safetySteps + 1)
            XCTAssertFalse(waves.isEmpty)
            safetySteps += 1
        }
        XCTAssertTrue(board.allSpecialPositions().isEmpty)
        XCTAssertFalse(MatchDetector.hasAnyMatch(in: board.tiles))
    }

    // MARK: - 8. NOIR POP v2.0 Trainer, Hyper Nova, Forced Free Swap & 3-Color Frenzy

    func testHyperNovaOneSwipeWipesAll64CellsAndDecrementsAllFoilsOnce() throws {
        var tiles = makeDeadlockTiles()
        var foils = makeEmptyFoils()
        for r in 0..<8 {
            for c in 0..<8 {
                foils[r][c] = (r + c).isMultiple(of: 2) ? .doubleGold : .singleGold
            }
        }
        // Place a single Hyper Nova at (3,3) next to an ordinary tile at (3,4), plus extra bombs elsewhere.
        setTile(&tiles, row: 3, col: 3, color: .pearlWhite, special: .hyperNova)
        setTile(&tiles, row: 1, col: 1, color: .obsidianBlack, special: .bomb)
        setTile(&tiles, row: 6, col: 6, color: .blackGold, special: .hyperNova)

        let board = BoardModel(customTiles: tiles, foils: foils, rng: SeededRandomNumberGenerator(seed: 801))
        let result = board.performSwap(
            from: GridPos(row: 3, col: 3),
            to: GridPos(row: 3, col: 4),
            autoShuffleOnDeadlock: false
        )

        XCTAssertTrue(result.isValid)
        XCTAssertFalse(result.isForcedFreeMove)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.clearedPositions.count, 64)
        XCTAssertEqual(wave1.damagedFoils.count, 64)
        XCTAssertEqual(wave1.detonations.first?.kind, .hyperNova)
        for event in wave1.damagedFoils {
            let expectedPrev: CellFoil = (event.position.row + event.position.col).isMultiple(of: 2)
                ? .doubleGold
                : .singleGold
            XCTAssertEqual(event.previousFoil, expectedPrev)
            XCTAssertEqual(event.newFoil, expectedPrev.damaged())
        }
    }

    func testForcedFreeSwapAllowsNonMatchingAdjacentSwapWithoutWaves() {
        let tiles = makeDeadlockTiles()
        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 802))
        let pA = GridPos(row: 0, col: 0)
        let pB = GridPos(row: 0, col: 1)
        let tileA = board.tile(at: pA)
        let tileB = board.tile(at: pB)

        // Normally invalid on a deadlock board
        let normalResult = board.performSwap(from: pA, to: pB, allowForcedFreeSwap: false)
        XCTAssertFalse(normalResult.isValid)

        // With Trainer Forced Free Move enabled -> succeeds with isForcedFreeMove == true & no waves
        let forcedResult = board.performSwap(from: pA, to: pB, allowForcedFreeSwap: true)
        XCTAssertTrue(forcedResult.isValid)
        XCTAssertTrue(forcedResult.isForcedFreeMove)
        XCTAssertTrue(forcedResult.waves.isEmpty)
        XCTAssertEqual(board.tile(at: pA)?.id, tileB?.id)
        XCTAssertEqual(board.tile(at: pB)?.id, tileA?.id)
    }

    func testThreeColorFrenzySpawnsOnlyFirstThreeColors() throws {
        var tiles = makeDeadlockTiles()
        setTile(&tiles, row: 3, col: 3, color: .pearlWhite, special: .hyperNova)

        let board = BoardModel(customTiles: tiles, rng: SeededRandomNumberGenerator(seed: 803))
        board.activeColorCount = 3

        let result = board.performSwap(
            from: GridPos(row: 3, col: 3),
            to: GridPos(row: 3, col: 4),
            autoShuffleOnDeadlock: false
        )
        XCTAssertTrue(result.isValid)
        let wave1 = try XCTUnwrap(result.waves.first)
        XCTAssertEqual(wave1.newTiles.count, 64)

        let allowed = Set(TileColor.allCases.prefix(3))
        for spawn in wave1.newTiles {
            XCTAssertTrue(allowed.contains(spawn.tile.color), "3-color frenzy spawned forbidden color \(spawn.tile.color)")
        }
    }

    func testTrainerMutationsDropSpecialsCleanly() throws {
        let board = BoardModel(rng: SeededRandomNumberGenerator(seed: 804))

        let nova = try XCTUnwrap(board.dropHyperNovaAtCenter())
        XCTAssertEqual(board.tile(at: nova.position)?.special, .hyperNova)

        let dual = board.dropDualMagicCoresAtCenter()
        XCTAssertEqual(dual.count, 2)
        for item in dual {
            XCTAssertEqual(board.tile(at: item.position)?.special, .magicCore)
        }

        let party = board.triggerBombParty(count: 6)
        XCTAssertEqual(party.count, 6)
        for item in party {
            XCTAssertTrue(item.tile.special == .bomb || item.tile.special.isStriped)
        }
    }
}
