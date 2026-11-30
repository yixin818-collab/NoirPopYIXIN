import Combine
import Foundation

/// Persists campaign level progression, 1-3 star ratings, best level scores, and endless high score.
final class ProgressStore: ObservableObject {
    static let shared = ProgressStore()

    private enum StorageKey {
        static let highestUnlockedLevel = "com.yixin.noirpop.progress.highestUnlockedLevel"
        static let levelStars = "com.yixin.noirpop.progress.levelStars"
        static let levelBestScores = "com.yixin.noirpop.progress.levelBestScores"
        static let endlessHighScore = "com.yixin.noirpop.progress.endlessHighScore"
    }

    @Published private(set) var highestUnlockedLevel: Int
    @Published private(set) var levelStars: [Int: Int]
    @Published private(set) var levelBestScores: [Int: Int]
    @Published private(set) var endlessHighScore: Int

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let savedUnlocked = defaults.integer(forKey: StorageKey.highestUnlockedLevel)
        self.highestUnlockedLevel = min(max(savedUnlocked, 1), LevelConfig.allLevels.count)
        self.endlessHighScore = max(0, defaults.integer(forKey: StorageKey.endlessHighScore))

        if let rawStars = defaults.dictionary(forKey: StorageKey.levelStars) as? [String: Int] {
            var parsed: [Int: Int] = [:]
            for (k, v) in rawStars {
                if let levelID = Int(k) {
                    parsed[levelID] = min(max(v, 0), 3)
                }
            }
            self.levelStars = parsed
        } else {
            self.levelStars = [:]
        }

        if let rawScores = defaults.dictionary(forKey: StorageKey.levelBestScores) as? [String: Int] {
            var parsed: [Int: Int] = [:]
            for (k, v) in rawScores {
                if let levelID = Int(k) {
                    parsed[levelID] = max(0, v)
                }
            }
            self.levelBestScores = parsed
        } else {
            self.levelBestScores = [:]
        }
    }

    var totalStarsEarned: Int {
        levelStars.values.reduce(0, +)
    }

    var maxPossibleStars: Int {
        LevelConfig.allLevels.count * 3
    }

    func stars(for levelID: Int) -> Int {
        levelStars[levelID] ?? 0
    }

    func bestScore(for levelID: Int) -> Int {
        levelBestScores[levelID] ?? 0
    }

    func isUnlocked(levelID: Int) -> Bool {
        levelID <= highestUnlockedLevel
    }

    func recordCampaignVictory(levelID: Int, score: Int, stars: Int) {
        let clampedStars = min(max(stars, 1), 3)
        if clampedStars > (levelStars[levelID] ?? 0) {
            levelStars[levelID] = clampedStars
            saveIntDictionary(levelStars, forKey: StorageKey.levelStars)
        }
        if score > (levelBestScores[levelID] ?? 0) {
            levelBestScores[levelID] = score
            saveIntDictionary(levelBestScores, forKey: StorageKey.levelBestScores)
        }
        let nextLevel = min(levelID + 1, LevelConfig.allLevels.count)
        if nextLevel > highestUnlockedLevel {
            highestUnlockedLevel = nextLevel
            defaults.set(highestUnlockedLevel, forKey: StorageKey.highestUnlockedLevel)
        }
    }

    @discardableResult
    func recordEndlessScore(_ score: Int) -> Bool {
        guard score > endlessHighScore else { return false }
        endlessHighScore = score
        defaults.set(endlessHighScore, forKey: StorageKey.endlessHighScore)
        return true
    }

    private func saveIntDictionary(_ dict: [Int: Int], forKey key: String) {
        var stringKeyed: [String: Int] = [:]
        for (k, v) in dict {
            stringKeyed[String(k)] = v
        }
        defaults.set(stringKeyed, forKey: key)
    }
}
