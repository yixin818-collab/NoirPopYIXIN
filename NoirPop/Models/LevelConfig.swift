import Foundation

/// Playable game modes in NOIR POP.
enum GameMode: Equatable {
    case campaign(levelID: Int)
    case endless
}

/// Configuration for a single campaign gold-foil challenge level (Levels 1...20).
struct LevelConfig: Identifiable, Equatable {
    let id: Int
    let title: String
    let moveLimit: Int
    let foils: [[CellFoil]]
    let starThresholds: (one: Int, two: Int, three: Int)

    var totalFoilLayers: Int {
        foils.reduce(0) { rowSum, row in
            rowSum + row.reduce(0) { $0 + $1.remainingLayers }
        }
    }

    func starsEarned(for score: Int) -> Int {
        if score >= starThresholds.three { return 3 }
        if score >= starThresholds.two { return 2 }
        return 1
    }

    static func == (lhs: LevelConfig, rhs: LevelConfig) -> Bool {
        lhs.id == rhs.id
    }

    static func level(id: Int) -> LevelConfig {
        let clamped = min(max(id, 1), allLevels.count)
        return allLevels[clamped - 1]
    }

    // MARK: - 20 Progressive Geometric Gold-Foil Levels

    static let allLevels: [LevelConfig] = [
        // 1: Center 2x2 single foil (gentle onboarding)
        makeLevel(
            id: 1, title: "I · 初芒", moves: 18,
            stars: (1200, 3200, 5200),
            pattern: [
                "........",
                "........",
                "........",
                "...11...",
                "...11...",
                "........",
                "........",
                "........"
            ]
        ),
        // 2: Center symmetric diamond
        makeLevel(
            id: 2, title: "II · 菱镜", moves: 20,
            stars: (1800, 4200, 6800),
            pattern: [
                "........",
                "........",
                "...11...",
                "..1111..",
                "..1111..",
                "...11...",
                "........",
                "........"
            ]
        ),
        // 3: Classic minimalist cross
        makeLevel(
            id: 3, title: "III · 经纬", moves: 20,
            stars: (2200, 5000, 7800),
            pattern: [
                "........",
                "...11...",
                "...11...",
                ".111111.",
                ".111111.",
                "...11...",
                "...11...",
                "........"
            ]
        ),
        // 4: Four corner sanctuaries
        makeLevel(
            id: 4, title: "IV · 四隅", moves: 22,
            stars: (2400, 5200, 8200),
            pattern: [
                "11....11",
                "11....11",
                "........",
                "........",
                "........",
                "........",
                "11....11",
                "11....11"
            ]
        ),
        // 5: First double-gold core inside diamond
        makeLevel(
            id: 5, title: "V · 鎏芯", moves: 22,
            stars: (2800, 6200, 9500),
            pattern: [
                "........",
                "........",
                "...11...",
                "..1221..",
                "..1221..",
                "...11...",
                "........",
                "........"
            ]
        ),
        // 6: Concentric "回" courtyard frame
        makeLevel(
            id: 6, title: "VI · 回廊", moves: 24,
            stars: (3200, 6800, 10500),
            pattern: [
                "........",
                ".111111.",
                ".1....1.",
                ".1.22.1.",
                ".1.22.1.",
                ".1....1.",
                ".111111.",
                "........"
            ]
        ),
        // 7: Twin vertical gold columns
        makeLevel(
            id: 7, title: "VII · 双柱", moves: 23,
            stars: (3200, 7000, 10800),
            pattern: [
                "..1..1..",
                "..1..1..",
                "..2..2..",
                "..2..2..",
                "..2..2..",
                "..2..2..",
                "..1..1..",
                "..1..1.."
            ]
        ),
        // 8: Diagonal X ribbons
        makeLevel(
            id: 8, title: "VIII · 交锋", moves: 24,
            stars: (3500, 7400, 11400),
            pattern: [
                "1......1",
                ".1....1.",
                "..2..2..",
                "...22...",
                "...22...",
                "..2..2..",
                ".1....1.",
                "1......1"
            ]
        ),
        // 9: Hourglass silhouette
        makeLevel(
            id: 9, title: "IX · 沙漏", moves: 25,
            stars: (3800, 7800, 12000),
            pattern: [
                ".111111.",
                "..1221..",
                "...11...",
                "...22...",
                "...22...",
                "...11...",
                "..1221..",
                ".111111."
            ]
        ),
        // 10: Grand gilded cross with double spine
        makeLevel(
            id: 10, title: "X · 冠冕", moves: 25,
            stars: (4200, 8400, 13000),
            pattern: [
                "...11...",
                "...22...",
                "...22...",
                "12222221",
                "12222221",
                "...22...",
                "...22...",
                "...11..."
            ]
        ),
        // 11: Twin mirrored diamonds
        makeLevel(
            id: 11, title: "XI · 双璧", moves: 25,
            stars: (4200, 8600, 13200),
            pattern: [
                "........",
                ".1....1.",
                "121..121",
                ".1....1.",
                ".1....1.",
                "121..121",
                ".1....1.",
                "........"
            ]
        ),
        // 12: Luxury checkerboard lattice
        makeLevel(
            id: 12, title: "XII · 棋韵", moves: 26,
            stars: (4600, 9200, 14000),
            pattern: [
                "........",
                ".1.2.2.1",
                "..1.2.1.",
                ".2.2.2.2",
                "2.2.2.2.",
                ".1.2.1..",
                "1.2.2.1.",
                "........"
            ]
        ),
        // 13: Outer corner bastions + center jewel
        makeLevel(
            id: 13, title: "XIII · 棱堡", moves: 26,
            stars: (4800, 9600, 14500),
            pattern: [
                "21....12",
                "11....11",
                "........",
                "...22...",
                "...22...",
                "........",
                "11....11",
                "21....12"
            ]
        ),
        // 14: Architectural double chevron
        makeLevel(
            id: 14, title: "XIV · 折光", moves: 26,
            stars: (5000, 10000, 15200),
            pattern: [
                "...11...",
                "..1221..",
                ".12..21.",
                "12....21",
                "12....21",
                ".12..21.",
                "..1221..",
                "...11..."
            ]
        ),
        // 15: Heavy "回" inner sanctuary
        makeLevel(
            id: 15, title: "XV · 金殿", moves: 27,
            stars: (5400, 10800, 16200),
            pattern: [
                "11111111",
                "1......1",
                "1.2222.1",
                "1.2..2.1",
                "1.2..2.1",
                "1.2222.1",
                "1......1",
                "11111111"
            ]
        ),
        // 16: Horizontal twin gilded strata
        makeLevel(
            id: 16, title: "XVI · 叠金", moves: 27,
            stars: (5600, 11200, 16800),
            pattern: [
                "........",
                "12222221",
                "11111111",
                "........",
                "........",
                "11111111",
                "12222221",
                "........"
            ]
        ),
        // 17: Compass rose star
        makeLevel(
            id: 17, title: "XVII · 星盘", moves: 28,
            stars: (6000, 11800, 17800),
            pattern: [
                "...22...",
                ".1.11.1.",
                "..2222..",
                "21222212",
                "21222212",
                "..2222..",
                ".1.11.1.",
                "...22..."
            ]
        ),
        // 18: Obsidian vault corners
        makeLevel(
            id: 18, title: "XVIII · 曜匣", moves: 28,
            stars: (6400, 12500, 18800),
            pattern: [
                "221..122",
                "22....22",
                "1..22..1",
                "..2222..",
                "..2222..",
                "1..22..1",
                "22....22",
                "221..122"
            ]
        ),
        // 19: Grand cathedral diamond
        makeLevel(
            id: 19, title: "XIX · 穹顶", moves: 29,
            stars: (6800, 13200, 19800),
            pattern: [
                "...11...",
                "..1221..",
                ".122221.",
                "12222221",
                "12222221",
                ".122221.",
                "..1221..",
                "...11..."
            ]
        ),
        // 20: Final NOIR POP sanctuary
        makeLevel(
            id: 20, title: "XX · 终章", moves: 30,
            stars: (7500, 14500, 21500),
            pattern: [
                "22.11.22",
                "2.2222.2",
                ".221122.",
                "12122121",
                "12122121",
                ".221122.",
                "2.2222.2",
                "22.11.22"
            ]
        )
    ]

    private static func makeLevel(
        id: Int,
        title: String,
        moves: Int,
        stars: (Int, Int, Int),
        pattern: [String]
    ) -> LevelConfig {
        precondition(pattern.count == BoardConstants.rows, "Level \(id) must have 8 rows")
        let foils: [[CellFoil]] = pattern.map { rowString in
            precondition(rowString.count == BoardConstants.cols, "Level \(id) rows must have 8 columns")
            return rowString.map { ch in
                switch ch {
                case "1": return .singleGold
                case "2": return .doubleGold
                default: return .none
                }
            }
        }
        return LevelConfig(
            id: id,
            title: title,
            moveLimit: moves,
            foils: foils,
            starThresholds: stars
        )
    }
}
