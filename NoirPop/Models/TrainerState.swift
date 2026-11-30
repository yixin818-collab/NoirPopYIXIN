import Combine
import Foundation

/// Active tap-to-transform painting tool inside the hidden Trainer.
enum TrainerPaintMode: String, CaseIterable, Identifiable {
    case off
    case striped
    case bomb
    case magicCore
    case hyperNova

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "关闭"
        case .striped: return "变直线"
        case .bomb: return "变炸弹"
        case .magicCore: return "变魔力核"
        case .hyperNova: return "变超新星"
        }
    }

    var activeBannerTitle: String {
        switch self {
        case .off: return ""
        case .striped: return "直线光束"
        case .bomb: return "能量炸弹"
        case .magicCore: return "七彩魔力核"
        case .hyperNova: return "超新星棱镜"
        }
    }
}

/// Hidden built-in Trainer (内置修改器) state persisted in `UserDefaults`.
/// Unlocked by 5 rapid taps on the `by.YIXIN` watermark in Home or Settings.
final class TrainerState: ObservableObject {
    static let shared = TrainerState()

    private enum StorageKey {
        static let unlocked = "com.yixin.noirpop.trainer.unlocked"
        static let floatingButtonVisible = "com.yixin.noirpop.trainer.floatingButtonVisible"
        static let forceFreeMove = "com.yixin.noirpop.trainer.forceFreeMove"
        static let threeColorFrenzy = "com.yixin.noirpop.trainer.threeColorFrenzy"
        static let infiniteMoves = "com.yixin.noirpop.trainer.infiniteMoves"
        static let jellyElasticity = "com.yixin.noirpop.trainer.jellyElasticity"
        static let hapticOverride = "com.yixin.noirpop.trainer.hapticOverride"
    }

    @Published var isUnlocked: Bool {
        didSet { defaults.set(isUnlocked, forKey: StorageKey.unlocked) }
    }

    @Published var isFloatingButtonVisible: Bool {
        didSet { defaults.set(isFloatingButtonVisible, forKey: StorageKey.floatingButtonVisible) }
    }

    @Published var forceFreeMove: Bool {
        didSet { defaults.set(forceFreeMove, forKey: StorageKey.forceFreeMove) }
    }

    @Published var threeColorFrenzy: Bool {
        didSet { defaults.set(threeColorFrenzy, forKey: StorageKey.threeColorFrenzy) }
    }

    @Published var infiniteMoves: Bool {
        didSet { defaults.set(infiniteMoves, forKey: StorageKey.infiniteMoves) }
    }

    /// Real-time jelly bounce elasticity multiplier (1.0x ... 1.8x).
    @Published var jellyElasticityMultiplier: Double {
        didSet {
            let clamped = min(max(jellyElasticityMultiplier, 1.0), 1.8)
            if clamped != jellyElasticityMultiplier {
                jellyElasticityMultiplier = clamped
                return
            }
            defaults.set(clamped, forKey: StorageKey.jellyElasticity)
        }
    }

    /// Real-time haptic intensity multiplier override (0.6x ... 1.5x).
    @Published var hapticMultiplierOverride: Double {
        didSet {
            let clamped = min(max(hapticMultiplierOverride, 0.6), 1.5)
            if clamped != hapticMultiplierOverride {
                hapticMultiplierOverride = clamped
                return
            }
            defaults.set(clamped, forKey: StorageKey.hapticOverride)
        }
    }

    /// Active tap-to-transform mode (resets to `.off` on launch or when exiting).
    @Published var paintMode: TrainerPaintMode = .off

    private let defaults: UserDefaults
    private var secretTapTimestamps: [Date] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let unlocked = defaults.bool(forKey: StorageKey.unlocked)
        self.isUnlocked = unlocked

        if defaults.object(forKey: StorageKey.floatingButtonVisible) != nil {
            self.isFloatingButtonVisible = defaults.bool(forKey: StorageKey.floatingButtonVisible)
        } else {
            self.isFloatingButtonVisible = unlocked
        }

        self.forceFreeMove = defaults.bool(forKey: StorageKey.forceFreeMove)
        self.threeColorFrenzy = defaults.bool(forKey: StorageKey.threeColorFrenzy)
        self.infiniteMoves = defaults.bool(forKey: StorageKey.infiniteMoves)

        let savedElasticity = defaults.object(forKey: StorageKey.jellyElasticity) as? Double ?? 1.0
        self.jellyElasticityMultiplier = min(max(savedElasticity, 1.0), 1.8)

        let savedHaptic = defaults.object(forKey: StorageKey.hapticOverride) as? Double ?? 1.0
        self.hapticMultiplierOverride = min(max(savedHaptic, 0.6), 1.5)
    }

    /// Registers a tap on `by.YIXIN`. Returns `true` when the 5th rapid tap unlocks the Trainer.
    @discardableResult
    func registerSecretWatermarkTap(now: Date = Date()) -> Bool {
        secretTapTimestamps = secretTapTimestamps.filter { now.timeIntervalSince($0) <= 2.4 }
        secretTapTimestamps.append(now)

        if secretTapTimestamps.count >= 5 {
            secretTapTimestamps.removeAll()
            isUnlocked = true
            isFloatingButtonVisible = true
            return true
        }
        return false
    }
}
