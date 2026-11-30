import CoreHaptics
import Foundation
import QuartzCore
import UIKit

/// User-configurable haptic intensity tiers persisted to `UserDefaults`.
enum HapticIntensity: String, CaseIterable, Identifiable {
    case standard
    case strong
    case extreme

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard:
            return "标准"
        case .strong:
            return "偏强"
        case .extreme:
            return "极致"
        }
    }

    var intensityMultiplier: Float {
        switch self {
        case .standard:
            return 0.78
        case .strong:
            return 1.00
        case .extreme:
            return 1.20
        }
    }

    var sharpnessBoost: Float {
        switch self {
        case .standard:
            return 0.0
        case .strong:
            return 0.0
        case .extreme:
            return 0.08
        }
    }

    func nextTier() -> HapticIntensity {
        switch self {
        case .standard:
            return .strong
        case .strong:
            return .extreme
        case .extreme:
            return .standard
        }
    }
}

/// Precision Core Haptics engine for NOIR POP with automatic foreground recovery,
/// 3 persisted intensity tiers, anti-muddy staggered curves, and `UIImpactFeedbackGenerator` fallback.
final class HapticManager {
    static let shared = HapticManager()

    private enum StorageKey {
        static let intensity = "com.yixin.noirpop.haptic.intensity"
        static let enabled = "com.yixin.noirpop.haptic.enabled"
    }

    private let supportsHaptics: Bool
    private var engine: CHHapticEngine?
    private var isEngineRunning: Bool = false

    // Throttling timestamps (seconds via CACurrentMediaTime)
    private var lastLandingTime: CFTimeInterval = 0
    private var lastFoilTime: CFTimeInterval = 0
    private var lastPreheatTime: CFTimeInterval = 0
    private var lastJiggleTime: CFTimeInterval = 0
    private var lastWaveBeadTime: CFTimeInterval = 0
    private let landingCooldown: CFTimeInterval = 0.080
    private let foilCooldown: CFTimeInterval = 0.040
    private let preheatCooldown: CFTimeInterval = 0.095
    private let jiggleCooldown: CFTimeInterval = 0.180
    private let waveBeadCooldown: CFTimeInterval = 0.080

    // Fallback impact generators for non-CoreHaptics devices
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)

    var intensity: HapticIntensity {
        didSet {
            UserDefaults.standard.set(intensity.rawValue, forKey: StorageKey.intensity)
        }
    }

    var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: StorageKey.enabled)
            if isEnabled {
                ensureEngineRunning()
            }
        }
    }

    private init() {
        self.supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics

        if let savedRaw = UserDefaults.standard.string(forKey: StorageKey.intensity),
           let savedTier = HapticIntensity(rawValue: savedRaw) {
            self.intensity = savedTier
        } else {
            self.intensity = .strong // Default tier: 偏强
        }

        if UserDefaults.standard.object(forKey: StorageKey.enabled) != nil {
            self.isEnabled = UserDefaults.standard.bool(forKey: StorageKey.enabled)
        } else {
            self.isEnabled = true
        }

        setupLifecycleObservers()
        prepareEngine()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Engine Lifecycle & Auto-Recovery

    private func setupLifecycleObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
    }

    @objc private func handleWillEnterForeground() {
        ensureEngineRunning()
    }

    @objc private func handleDidBecomeActive() {
        ensureEngineRunning()
    }

    @objc private func handleDidEnterBackground() {
        isEngineRunning = false
    }

    private func prepareEngine() {
        guard supportsHaptics else {
            lightImpact.prepare()
            mediumImpact.prepare()
            heavyImpact.prepare()
            rigidImpact.prepare()
            return
        }

        do {
            let newEngine = try CHHapticEngine()
            newEngine.isAutoShutdownEnabled = false

            newEngine.stoppedHandler = { [weak self] _ in
                self?.isEngineRunning = false
            }

            newEngine.resetHandler = { [weak self] in
                guard let self = self else { return }
                self.isEngineRunning = false
                self.ensureEngineRunning()
            }

            try newEngine.start()
            self.engine = newEngine
            self.isEngineRunning = true
        } catch {
            self.engine = nil
            self.isEngineRunning = false
        }
    }

    func ensureEngineRunning() {
        guard supportsHaptics, isEnabled else { return }
        guard let engine = engine else {
            prepareEngine()
            return
        }
        guard !isEngineRunning else { return }

        do {
            try engine.start()
            isEngineRunning = true
        } catch {
            isEngineRunning = false
        }
    }

    // MARK: - Scaling Helpers

    private func scaledIntensity(_ base: Float) -> Float {
        let trainerOverride = Float(TrainerState.shared.hapticMultiplierOverride)
        return min(1.0, max(0.05, base * intensity.intensityMultiplier * trainerOverride))
    }

    private func scaledSharpness(_ base: Float) -> Float {
        min(1.0, max(0.0, base + intensity.sharpnessBoost))
    }

    private func playPattern(events: [CHHapticEvent], curves: [CHHapticParameterCurve] = []) {
        guard isEnabled, supportsHaptics else { return }
        ensureEngineRunning()
        guard let engine = engine, isEngineRunning else { return }

        do {
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            isEngineRunning = false
        }
    }

    private func transient(
        intensity baseIntensity: Float,
        sharpness baseSharpness: Float,
        at relativeTime: TimeInterval
    ) -> CHHapticEvent {
        return CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: scaledIntensity(baseIntensity)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: scaledSharpness(baseSharpness))
            ],
            relativeTime: relativeTime
        )
    }

    private func continuous(
        intensity baseIntensity: Float,
        sharpness baseSharpness: Float,
        at relativeTime: TimeInterval,
        duration: TimeInterval
    ) -> CHHapticEvent {
        return CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: scaledIntensity(baseIntensity)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: scaledSharpness(baseSharpness))
            ],
            relativeTime: relativeTime,
            duration: duration
        )
    }

    // MARK: - NOIR POP Tactile Curves

    /// Crisp mechanical micro-tick on finger touch (intensity 0.62, sharpness 0.88).
    func playTileSelect() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            lightImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.62)))
            return
        }
        playPattern(events: [transient(intensity: 0.62, sharpness: 0.88, at: 0.0)])
    }

    /// Silky double pulse for valid swap (45ms spacing, intensity 0.70, sharpness 0.72).
    func playValidSwap() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            lightImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.70)))
            return
        }
        let events = [
            transient(intensity: 0.70, sharpness: 0.72, at: 0.0),
            transient(intensity: 0.70, sharpness: 0.76, at: 0.045)
        ]
        playPattern(events: events)
    }

    /// Low double recoil thud for invalid swap (70ms spacing, intensity 0.68, sharpness 0.25).
    func playInvalidBounce() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            mediumImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.68)))
            return
        }
        let events = [
            transient(intensity: 0.68, sharpness: 0.25, at: 0.0),
            transient(intensity: 0.64, sharpness: 0.25, at: 0.070)
        ]
        playPattern(events: events)
    }

    /// Staggered pearl-popping cascade for normal clears (35ms spacing) with Combo 2..6+ escalation.
    func playMatchClearWave(tileCount: Int, comboIndex: Int) {
        guard isEnabled, tileCount > 0 else { return }

        let baseIntensity: Float
        let baseSharpness: Float
        switch comboIndex {
        case ...1:
            baseIntensity = 0.82
            baseSharpness = 0.85
        case 2:
            baseIntensity = 0.84
            baseSharpness = 0.87
        case 3:
            baseIntensity = 0.88
            baseSharpness = 0.90
        case 4:
            baseIntensity = 0.92
            baseSharpness = 0.93
        case 5:
            baseIntensity = 0.96
            baseSharpness = 0.96
        default:
            baseIntensity = 1.00
            baseSharpness = 1.00
        }

        guard supportsHaptics else {
            if comboIndex >= 3 {
                rigidImpact.impactOccurred(intensity: CGFloat(scaledIntensity(baseIntensity)))
            } else {
                mediumImpact.impactOccurred(intensity: CGFloat(scaledIntensity(baseIntensity)))
            }
            return
        }

        // Stagger pops by exact 35ms intervals (capped at 7 pops so clears stay crisp, never muddy).
        let popCount = min(max(tileCount, 1), 7)
        var events: [CHHapticEvent] = []
        for i in 0..<popCount {
            let microLift = Float(i) * 0.015
            events.append(
                transient(
                    intensity: min(1.0, baseIntensity + microLift),
                    sharpness: min(1.0, baseSharpness + microLift * 0.5),
                    at: Double(i) * 0.035
                )
            )
        }
        playPattern(events: events)
    }

    /// Short low-frequency touchdown thump synced to Squash & Stretch (80ms throttle cooldown).
    func playTileLanded() {
        guard isEnabled else { return }
        let now = CACurrentMediaTime()
        guard now - lastLandingTime >= landingCooldown else { return }
        lastLandingTime = now

        guard supportsHaptics else {
            lightImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.52)))
            return
        }
        playPattern(events: [transient(intensity: 0.52, sharpness: 0.30, at: 0.0)])
    }

    /// Crisp high-sharpness metallic crackle for gold-foil damage (intensity 0.88, sharpness 0.96).
    func playFoilCrack(shattered: Bool) {
        guard isEnabled else { return }
        let now = CACurrentMediaTime()
        guard now - lastFoilTime >= foilCooldown else { return }
        lastFoilTime = now

        guard supportsHaptics else {
            rigidImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.88)))
            return
        }
        var events = [transient(intensity: 0.88, sharpness: 0.96, at: 0.0)]
        if shattered {
            events.append(transient(intensity: 0.62, sharpness: 1.00, at: 0.032))
        }
        playPattern(events: events)
    }

    /// Laser sweep for striped H/V clears: 1.0 transient ignition + 0.18s sharpness sweep (0.35 -> 0.95).
    func playLaserBeam() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            heavyImpact.impactOccurred(intensity: 1.0)
            return
        }

        let startSharpness = scaledSharpness(0.35)
        let targetSharpness = scaledSharpness(0.95)
        let deltaSharpness = max(0.0, targetSharpness - startSharpness)

        let events = [
            transient(intensity: 1.0, sharpness: 0.92, at: 0.0),
            continuous(intensity: 0.90, sharpness: 0.35, at: 0.012, duration: 0.18)
        ]
        // Core Haptics sharpness control is additive over the event's base sharpness.
        let sharpnessSweep = CHHapticParameterCurve(
            parameterID: .hapticSharpnessControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.0),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.18, value: deltaSharpness)
            ],
            relativeTime: 0.012
        )
        let intensityTail = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 1.0),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.14, value: 0.85),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.18, value: 0.0)
            ],
            relativeTime: 0.012
        )
        playPattern(events: events, curves: [sharpnessSweep, intensityTail])
    }

    /// Heavy punch for bomb / 5x5 blast: 1.0 impact (sharpness 0.20) + 0.22s decaying rumble.
    func playBombExplosion(heavy: Bool = false) {
        guard isEnabled else { return }
        guard supportsHaptics else {
            heavyImpact.impactOccurred(intensity: 1.0)
            return
        }

        let events = [
            transient(intensity: 1.0, sharpness: 0.20, at: 0.0),
            continuous(intensity: heavy ? 0.96 : 0.82, sharpness: 0.22, at: 0.018, duration: 0.22)
        ]
        let decayCurve = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 1.0),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.09, value: 0.52),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.22, value: 0.0)
            ],
            relativeTime: 0.018
        )
        playPattern(events: events, curves: [decayCurve])
    }

    /// Magic Core & Dual-Special Combo: 0.14s charging ramp -> 1.0 full blast -> pearl-chain aftershocks.
    func playMagicOrComboBurst(isUltimate: Bool = false) {
        guard isEnabled else { return }
        guard supportsHaptics else {
            heavyImpact.impactOccurred(intensity: 1.0)
            return
        }

        let chargeStartSharp = scaledSharpness(0.28)
        let chargeEndSharp = scaledSharpness(0.88)
        let chargeDeltaSharp = max(0.0, chargeEndSharp - chargeStartSharp)

        var events: [CHHapticEvent] = [
            // 0.14s charging climb
            continuous(intensity: 0.86, sharpness: 0.28, at: 0.0, duration: 0.14),
            // Full-power detonation burst at 0.14s
            transient(intensity: 1.0, sharpness: 0.22, at: 0.14),
            transient(intensity: 1.0, sharpness: 0.88, at: 0.148),
            // Crisp multi-stage pearl-chain aftershocks
            transient(intensity: 0.84, sharpness: 0.90, at: 0.195),
            transient(intensity: 0.76, sharpness: 0.94, at: 0.235),
            transient(intensity: 0.66, sharpness: 0.97, at: 0.275),
            transient(intensity: 0.54, sharpness: 1.00, at: 0.320)
        ]
        if isUltimate {
            events.append(transient(intensity: 0.72, sharpness: 0.96, at: 0.365))
            events.append(transient(intensity: 0.50, sharpness: 1.00, at: 0.410))
        }

        let chargeIntensity = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.22),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.10, value: 0.72),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.14, value: 1.0)
            ],
            relativeTime: 0.0
        )
        let chargeSharpness = CHHapticParameterCurve(
            parameterID: .hapticSharpnessControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.0),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.14, value: chargeDeltaSharp)
            ],
            relativeTime: 0.0
        )
        playPattern(events: events, curves: [chargeIntensity, chargeSharpness])
    }

    /// Crisp celebratory double-pulse when unlocking the hidden Trainer via 5 rapid taps on `by.YIXIN`.
    func playTrainerUnlocked() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            rigidImpact.impactOccurred(intensity: 0.9)
            return
        }
        let events = [
            transient(intensity: 0.88, sharpness: 0.94, at: 0.0),
            transient(intensity: 1.00, sharpness: 1.00, at: 0.068)
        ]
        playPattern(events: events)
    }

    /// Maximum-tier 3-stage Hyper Nova nuclear blast:
    /// 1) 0.16s rising charge sweep -> 2) 1.0 seismic low-frequency punch + rumble -> 3) dense crystalline aftershocks.
    func playHyperNovaNuclearBlast() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            heavyImpact.impactOccurred(intensity: 1.0)
            return
        }

        let startSharp = scaledSharpness(0.25)
        let endSharp = scaledSharpness(0.92)
        let deltaSharp = max(0.0, endSharp - startSharp)

        let events: [CHHapticEvent] = [
            // Stage 1: 0.16s charging sweep
            continuous(intensity: 0.94, sharpness: 0.25, at: 0.0, duration: 0.16),
            // Stage 2: 1.0 low-frequency seismic punch + decaying sub-rumble
            transient(intensity: 1.0, sharpness: 0.16, at: 0.16),
            transient(intensity: 1.0, sharpness: 0.96, at: 0.168),
            continuous(intensity: 0.96, sharpness: 0.22, at: 0.172, duration: 0.26),
            // Stage 3: 6 dense high-sharpness crystalline aftershocks
            transient(intensity: 0.96, sharpness: 0.90, at: 0.210),
            transient(intensity: 0.92, sharpness: 0.93, at: 0.258),
            transient(intensity: 0.86, sharpness: 0.96, at: 0.308),
            transient(intensity: 0.78, sharpness: 0.98, at: 0.360),
            transient(intensity: 0.68, sharpness: 1.00, at: 0.415),
            transient(intensity: 0.56, sharpness: 1.00, at: 0.470)
        ]

        let chargeIntensity = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.30),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.11, value: 0.78),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.16, value: 1.0)
            ],
            relativeTime: 0.0
        )
        let chargeSharpness = CHHapticParameterCurve(
            parameterID: .hapticSharpnessControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.0),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.16, value: deltaSharp)
            ],
            relativeTime: 0.0
        )
        let rumbleDecay = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 1.0),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.14, value: 0.62),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.26, value: 0.0)
            ],
            relativeTime: 0.172
        )
        playPattern(events: events, curves: [chargeIntensity, chargeSharpness, rumbleDecay])
    }

    // MARK: - Stage 2 High-Craft Tactile Micro-Haptics

    /// Feather-light halfway charge tick when dragging past 50% of the 22pt swap threshold.
    func playDragChargeTick() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            lightImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.34)))
            return
        }
        playPattern(events: [transient(intensity: 0.34, sharpness: 0.80, at: 0.0)])
    }

    /// Ultra-crisp mechanical detent "Snap" the instant a drag crosses the 22pt swap threshold.
    func playThresholdSnap() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            rigidImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.78)))
            return
        }
        playPattern(events: [transient(intensity: 0.78, sharpness: 0.96, at: 0.0)])
    }

    /// 95ms-throttled continuous electric tremor while pulling two specials (or Hyper Nova) toward each other.
    func playDualSpecialPreheatTick() {
        guard isEnabled else { return }
        let now = CACurrentMediaTime()
        guard now - lastPreheatTime >= preheatCooldown else { return }
        lastPreheatTime = now

        guard supportsHaptics else {
            lightImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.42)))
            return
        }
        let events = [
            continuous(intensity: 0.44, sharpness: 0.74, at: 0.0, duration: 0.085)
        ]
        playPattern(events: events)
    }

    /// Magnetic convergence suction (`0.10s` rising continuous pull) -> heavy crystalline fusion impact.
    func playMagneticFusion() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            rigidImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.92)))
            return
        }

        let startSharp = scaledSharpness(0.40)
        let endSharp = scaledSharpness(0.90)
        let deltaSharp = max(0.0, endSharp - startSharp)

        let events = [
            continuous(intensity: 0.88, sharpness: 0.40, at: 0.0, duration: 0.10),
            transient(intensity: 0.95, sharpness: 0.92, at: 0.105)
        ]
        let suctionIntensity = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.30),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.07, value: 0.72),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.10, value: 1.0)
            ],
            relativeTime: 0.0
        )
        let suctionSharpness = CHHapticParameterCurve(
            parameterID: .hapticSharpnessControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.0),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.10, value: deltaSharp)
            ],
            relativeTime: 0.0
        )
        playPattern(events: events, curves: [suctionIntensity, suctionSharpness])
    }

    /// Staggered domino landing beads (30ms intervals, 80ms cooldown) synced to wave gravity touchdown.
    func playWaveLandingBeads(count: Int) {
        guard isEnabled, count > 0 else { return }
        let now = CACurrentMediaTime()
        guard now - lastWaveBeadTime >= waveBeadCooldown else { return }
        lastWaveBeadTime = now

        guard supportsHaptics else {
            lightImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.48)))
            return
        }
        let beadCount = min(max(count, 1), 5)
        var events: [CHHapticEvent] = []
        for i in 0..<beadCount {
            let intensityStep = Float(i) * 0.024
            let sharpStep = Float(i) * 0.020
            events.append(
                transient(
                    intensity: min(0.62, 0.44 + intensityStep),
                    sharpness: min(0.50, 0.34 + sharpStep),
                    at: Double(i) * 0.030
                )
            )
        }
        playPattern(events: events)
    }

    /// Soft 180ms-throttled jelly wobble tick triggered by CoreMotion "Shake Jelly".
    func playMotionJiggle() {
        guard isEnabled else { return }
        let now = CACurrentMediaTime()
        guard now - lastJiggleTime >= jiggleCooldown else { return }
        lastJiggleTime = now

        guard supportsHaptics else {
            lightImpact.impactOccurred(intensity: CGFloat(scaledIntensity(0.32)))
            return
        }
        playPattern(events: [transient(intensity: 0.32, sharpness: 0.36, at: 0.0)])
    }

    /// Routes any `DetonationEvent.Kind` to its tailored haptic signature.
    func playDetonation(_ kind: DetonationEvent.Kind) {
        switch kind {
        case .stripedH, .stripedV:
            playLaserBeam()
        case .bomb:
            playBombExplosion(heavy: false)
        case .comboBombBomb:
            playBombExplosion(heavy: true)
        case .comboStripedStriped, .comboStripedBomb:
            playMagicOrComboBurst(isUltimate: false)
        case .magicCore, .comboMagicStriped, .comboMagicBomb:
            playMagicOrComboBurst(isUltimate: false)
        case .comboMagicMagic:
            playMagicOrComboBurst(isUltimate: true)
        case .hyperNova:
            playHyperNovaNuclearBlast()
        }
    }

    /// Light 3-tap crystalline shuffle riffle.
    func playShuffle() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            lightImpact.impactOccurred(intensity: 0.5)
            return
        }
        let events = [
            transient(intensity: 0.46, sharpness: 0.82, at: 0.0),
            transient(intensity: 0.52, sharpness: 0.86, at: 0.055),
            transient(intensity: 0.58, sharpness: 0.90, at: 0.110)
        ]
        playPattern(events: events)
    }
}
