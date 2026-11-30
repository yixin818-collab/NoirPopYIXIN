import Foundation

/// Records a single special tile detonation (or dual-special combo detonation) in BFS order.
struct DetonationEvent: Equatable {
    enum Kind: Equatable {
        case stripedH
        case stripedV
        case bomb
        case magicCore(targetColor: TileColor)
        case comboStripedStriped
        case comboStripedBomb
        case comboBombBomb
        case comboMagicStriped(targetColor: TileColor, transformedPositions: [GridPos])
        case comboMagicBomb(targetColor: TileColor, transformedPositions: [GridPos])
        case comboMagicMagic
        case hyperNova
    }

    let center: GridPos
    let kind: Kind
    /// Sorted list of all board coordinates struck by this detonation.
    let affectedPositions: [GridPos]
}

/// Records a new special tile forged from a 4+/L/T/5+ match.
struct SpawnedSpecial: Equatable {
    let position: GridPos
    let tile: Tile
    /// Other tile positions in the same match that magnetically converge into `position`.
    let sourcePositions: [GridPos]

    init(position: GridPos, tile: Tile, sourcePositions: [GridPos] = []) {
        self.position = position
        self.tile = tile
        self.sourcePositions = sourcePositions
    }
}

/// Records gold foil layer decrement on a cleared cell.
struct FoilDamageEvent: Equatable {
    let position: GridPos
    let previousFoil: CellFoil
    let newFoil: CellFoil
}

/// Records an existing tile falling downward under gravity.
struct TileFallMove: Equatable {
    let tileID: UUID
    let from: GridPos
    let to: GridPos
}

/// Records a brand-new tile entering from above the top edge of the board.
struct TileSpawnMove: Equatable {
    let tile: Tile
    /// Virtual row above top edge (-1 is closest to row 0, -2 above it, etc.).
    let spawnRow: Int
    let to: GridPos
}

/// One complete, self-contained resolution wave for sequential animation in SpriteKit.
struct ResolutionWave: Equatable {
    /// 1-based combo wave index within the current turn (1 = initial swap, 2+ = cascades).
    let comboIndex: Int
    /// All cell coordinates cleared during this wave (sorted).
    let clearedPositions: [GridPos]
    /// Ordered special detonations triggered during this wave (BFS order).
    let detonations: [DetonationEvent]
    /// New special tiles created at match anchors during this wave.
    let spawnedSpecials: [SpawnedSpecial]
    /// Cells whose gold foil layer was decremented during this wave.
    let damagedFoils: [FoilDamageEvent]
    /// Surviving tiles moved downward by gravity.
    let fallMoves: [TileFallMove]
    /// Newly generated tiles refilling vacant top slots.
    let newTiles: [TileSpawnMove]
}

/// Complete outcome returned by attempting a player swap.
struct SwapResult: Equatable {
    let isValid: Bool
    let from: GridPos
    let to: GridPos
    let waves: [ResolutionWave]
    /// Indicates the board became a deadlock after cascades settled and was automatically shuffled.
    let didAutoShuffle: Bool
    /// True when the Trainer's "Force Free Move" swapped two non-matching tiles without consuming a move.
    let isForcedFreeMove: Bool

    init(
        isValid: Bool,
        from: GridPos,
        to: GridPos,
        waves: [ResolutionWave],
        didAutoShuffle: Bool,
        isForcedFreeMove: Bool = false
    ) {
        self.isValid = isValid
        self.from = from
        self.to = to
        self.waves = waves
        self.didAutoShuffle = didAutoShuffle
        self.isForcedFreeMove = isForcedFreeMove
    }
}
