import Foundation

/// Global board dimension constants for NOIR POP.
/// Coordinate convention:
/// - `row == 0` is the top row; `row == rows - 1` (7) is the bottom row.
/// - `col == 0` is the leftmost column; `col == cols - 1` (7) is the rightmost column.
/// - Gravity pulls tiles downward (toward increasing `row`).
enum BoardConstants {
    static let rows: Int = 8
    static let cols: Int = 8
}

/// The five vivid translucent jelly tile colors on the NOIR POP v2.0 board
/// (internal case names preserved for source compatibility):
/// - `pearlWhite`    -> Raspberry Red (`#FF3B6B` -> `#C8184B`, heart emblem)
/// - `obsidianBlack` -> Amber Gold-Orange (`#FFB422` -> `#E56B00`, diamond emblem)
/// - `blackGold`     -> Mint Lime (`#2AE69B` -> `#0A9B64`, droplet emblem)
/// - `whiteGold`     -> Glacier Salt Blue (`#2EC5FF` -> `#006EE6`, 4-point star emblem)
/// - `champagneGold` -> Kyoho Neon Purple (`#BC6CFF` -> `#6A22D9`, double-ring emblem)
enum TileColor: Int, CaseIterable, Hashable, Equatable {
    case pearlWhite
    case obsidianBlack
    case blackGold
    case whiteGold
    case champagneGold
}

/// Special tile powers generated from matches or Trainer drops.
enum SpecialType: Hashable, Equatable {
    case none
    case stripedH
    case stripedV
    case bomb
    case magicCore
    case hyperNova

    var isSpecial: Bool {
        self != .none
    }

    var isStriped: Bool {
        self == .stripedH || self == .stripedV
    }

    /// True for colorless wild core specials that do not participate in regular 3-in-a-row color matching.
    var isWildCore: Bool {
        self == .magicCore || self == .hyperNova
    }
}

/// Underlying gold-foil plating on a board cell (similar to 1-layer / 2-layer ice).
/// Each time a clear occurs on the cell, its foil decreases by 1 layer.
enum CellFoil: Int, CaseIterable, Hashable, Equatable {
    case none = 0
    case singleGold = 1
    case doubleGold = 2

    var remainingLayers: Int {
        rawValue
    }

    func damaged() -> CellFoil {
        switch self {
        case .none:
            return .none
        case .singleGold:
            return .none
        case .doubleGold:
            return .singleGold
        }
    }
}

/// Zero-based coordinate on the 8x8 board.
struct GridPos: Hashable, Equatable, Comparable, CustomStringConvertible {
    let row: Int
    let col: Int

    var description: String {
        "(\(row),\(col))"
    }

    func isValid(rows: Int = BoardConstants.rows, cols: Int = BoardConstants.cols) -> Bool {
        row >= 0 && row < rows && col >= 0 && col < cols
    }

    func isAdjacent(to other: GridPos) -> Bool {
        abs(row - other.row) + abs(col - other.col) == 1
    }

    static func < (lhs: GridPos, rhs: GridPos) -> Bool {
        if lhs.row != rhs.row {
            return lhs.row < rhs.row
        }
        return lhs.col < rhs.col
    }
}

/// A single tile occupying a cell on the board.
struct Tile: Hashable, Equatable, Identifiable {
    let id: UUID
    var color: TileColor
    var special: SpecialType

    init(id: UUID = UUID(), color: TileColor, special: SpecialType = .none) {
        self.id = id
        self.color = color
        self.special = special
    }
}

/// Orientation of a player's swipe move.
enum SwapAxis: Hashable, Equatable {
    case horizontal
    case vertical
}

/// A directional adjacent swap from `from` to `to`.
struct Move: Hashable, Equatable {
    let from: GridPos
    let to: GridPos

    var axis: SwapAxis {
        from.row == to.row ? .horizontal : .vertical
    }
}

/// Deterministic SplitMix64 random number generator for reproducible tests and replays.
struct SeededRandomNumberGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
