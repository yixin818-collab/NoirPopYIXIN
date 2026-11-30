import AVFoundation
import Foundation
import QuartzCore
import UIKit

/// Pre-synthesized zero-jitter audio engine for NOIR POP.
///
/// Synthesizes all short monochrome-luxury PCM buffers (ceramic clicks, glass marimba
/// pentatonic tones, metallic foil chimes, sub-bass & shimmer sweeps) once at startup
/// and plays them through a round-robin pool of 8 reusable `AVAudioPlayerNode`s on an
/// `.ambient` session (respects hardware Silent switch and mixes with background music).
final class SoundSynthEngine {
    static let shared = SoundSynthEngine()

    private enum StorageKey {
        static let enabled = "com.yixin.noirpop.audio.enabled"
    }

    private let sampleRate: Double = 44_100.0
    private let audioFormat: AVAudioFormat
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayerIndex: Int = 0
    private let voiceCount: Int = 8

    // Pre-synthesized PCM buffers (never generated on main thread during gameplay)
    private var selectBuffer: AVAudioPCMBuffer?
    private var swapBuffer: AVAudioPCMBuffer?
    private var snapBuffer: AVAudioPCMBuffer?
    private var fusionBuffer: AVAudioPCMBuffer?
    private var preheatSparkBuffer: AVAudioPCMBuffer?
    private var invalidBuffer: AVAudioPCMBuffer?
    private var landBuffer: AVAudioPCMBuffer?
    private var foilCrackBuffer: AVAudioPCMBuffer?
    private var foilShatterBuffer: AVAudioPCMBuffer?
    private var laserBuffer: AVAudioPCMBuffer?
    private var bombBuffer: AVAudioPCMBuffer?
    private var heavyBombBuffer: AVAudioPCMBuffer?
    private var magicComboBuffer: AVAudioPCMBuffer?
    private var ultimateComboBuffer: AVAudioPCMBuffer?
    private var shuffleBuffer: AVAudioPCMBuffer?
    private var comboBuffers: [AVAudioPCMBuffer] = []

    // Per-channel anti-clipping throttle (minimum 30ms spacing) to guarantee zero audio popping under 3-color frenzy / Hyper Nova
    private var lastPlayByChannel: [String: CFTimeInterval] = [:]
    private let minChannelInterval: CFTimeInterval = 0.030
    private let landCooldown: CFTimeInterval = 0.080
    private let foilCooldown: CFTimeInterval = 0.045
    private let preheatCooldown: CFTimeInterval = 0.095

    var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: StorageKey.enabled)
            if isEnabled {
                ensureEngineRunning()
            }
        }
    }

    private init() {
        self.audioFormat = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate,
            channels: 1
        )!

        if UserDefaults.standard.object(forKey: StorageKey.enabled) != nil {
            self.isEnabled = UserDefaults.standard.bool(forKey: StorageKey.enabled)
        } else {
            self.isEnabled = true
        }

        configureAudioSession()
        setupAudioGraph()
        prebuildAllBuffers()
        setupObservers()
        ensureEngineRunning()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        engine.stop()
    }

    // MARK: - Audio Session & Engine Graph

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // Silently ignore if simulator or audio hardware is temporarily unavailable.
        }
    }

    private func setupAudioGraph() {
        players.removeAll()
        for _ in 0..<voiceCount {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: audioFormat)
            players.append(node)
        }
        // Conservative polyphony headroom to prevent hardware limiter pumping during dense cascades
        engine.mainMixerNode.outputVolume = 0.82
        engine.prepare()
    }

    private func setupObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleConfigurationChange),
            name: .AVAudioEngineConfigurationChange,
            object: nil
        )
    }

    @objc private func handleWillEnterForeground() {
        configureAudioSession()
        ensureEngineRunning()
    }

    @objc private func handleConfigurationChange() {
        ensureEngineRunning()
    }

    @objc private func handleAudioInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawType) else {
            return
        }
        if type == .ended {
            configureAudioSession()
            ensureEngineRunning()
        }
    }

    func ensureEngineRunning() {
        guard isEnabled else { return }
        guard !engine.isRunning else { return }
        do {
            try engine.start()
        } catch {
            // Retry cleanly on next playback request.
        }
    }

    // MARK: - Round-Robin Playback with 30ms Anti-Clipping Throttle

    private func play(_ buffer: AVAudioPCMBuffer?, channel: String, cooldown: CFTimeInterval? = nil) {
        guard isEnabled, let buffer = buffer, !players.isEmpty else { return }
        let now = CACurrentMediaTime()
        let requiredGap = max(minChannelInterval, cooldown ?? minChannelInterval)
        if let last = lastPlayByChannel[channel], now - last < requiredGap {
            return
        }
        lastPlayByChannel[channel] = now

        if !engine.isRunning {
            ensureEngineRunning()
        }
        guard engine.isRunning else { return }

        let player = players[nextPlayerIndex]
        nextPlayerIndex = (nextPlayerIndex + 1) % players.count

        player.scheduleBuffer(buffer, at: nil, options: [.interrupts], completionHandler: nil)
        if !player.isPlaying {
            player.play()
        }
    }

    // MARK: - Public Sound Triggers

    func playSelect() {
        play(selectBuffer, channel: "select")
    }

    func playSwap() {
        play(swapBuffer, channel: "swap")
    }

    /// Crisp mechanical detent click when dragging across the 22pt swap threshold.
    func playSnap() {
        play(snapBuffer, channel: "snap")
    }

    /// Magnetic convergence suction sweep + crystalline chime when forging a special.
    func playMagneticFusion() {
        play(fusionBuffer, channel: "fusion", cooldown: 0.055)
    }

    /// Soft high-frequency electric shimmer while pulling two specials together.
    func playElectricPreheat() {
        play(preheatSparkBuffer, channel: "preheat", cooldown: preheatCooldown)
    }

    func playInvalid() {
        play(invalidBuffer, channel: "invalid")
    }

    /// Plays ascending pentatonic electronic Synth Pluck + Shimmer tone (C5..E6).
    func playComboPop(comboIndex: Int) {
        guard !comboBuffers.isEmpty else { return }
        let idx = min(max(comboIndex - 1, 0), comboBuffers.count - 1)
        play(comboBuffers[idx], channel: "combo")
    }

    func playTileLand() {
        play(landBuffer, channel: "land", cooldown: landCooldown)
    }

    func playFoilCrack(shattered: Bool) {
        play(shattered ? foilShatterBuffer : foilCrackBuffer, channel: "foil", cooldown: foilCooldown)
    }

    func playLaserBeam() {
        play(laserBuffer, channel: "laser")
    }

    func playBombExplosion(heavy: Bool = false) {
        play(heavy ? heavyBombBuffer : bombBuffer, channel: "bomb")
    }

    func playMagicCombo(isUltimate: Bool = false) {
        play(isUltimate ? ultimateComboBuffer : magicComboBuffer, channel: "magic")
    }

    func playHyperNova() {
        play(ultimateComboBuffer, channel: "magic")
        play(heavyBombBuffer, channel: "bomb")
    }

    func playDetonation(_ kind: DetonationEvent.Kind) {
        switch kind {
        case .stripedH, .stripedV:
            playLaserBeam()
        case .bomb:
            playBombExplosion(heavy: false)
        case .comboBombBomb:
            playBombExplosion(heavy: true)
        case .comboStripedStriped, .comboStripedBomb:
            playLaserBeam()
            playBombExplosion(heavy: false)
        case .magicCore, .comboMagicStriped, .comboMagicBomb:
            playMagicCombo(isUltimate: false)
        case .comboMagicMagic:
            playMagicCombo(isUltimate: true)
        case .hyperNova:
            playHyperNova()
        }
    }

    func playShuffle() {
        play(shuffleBuffer, channel: "shuffle")
    }

    // MARK: - Startup PCM Buffer Pre-Synthesis

    private func prebuildAllBuffers() {
        selectBuffer = makeCeramicSelectBuffer()
        swapBuffer = makeCeramicSwapBuffer()
        snapBuffer = makeThresholdSnapBuffer()
        fusionBuffer = makeMagneticFusionBuffer()
        preheatSparkBuffer = makeElectricPreheatBuffer()
        invalidBuffer = makeInvalidKnockBuffer()
        landBuffer = makeSoftLandBuffer()
        foilCrackBuffer = makeFoilChimeBuffer(shattered: false)
        foilShatterBuffer = makeFoilChimeBuffer(shattered: true)
        laserBuffer = makeLaserSweepBuffer()
        bombBuffer = makeBombBuffer(heavy: false)
        heavyBombBuffer = makeBombBuffer(heavy: true)
        magicComboBuffer = makeMagicComboBuffer(isUltimate: false)
        ultimateComboBuffer = makeMagicComboBuffer(isUltimate: true)
        shuffleBuffer = makeShuffleBuffer()

        // Pentatonic scale: C5, D5, E5, G5, A5, C6, D6, E6
        let pentatonicHz: [Double] = [
            523.25, 587.33, 659.25, 783.99,
            880.00, 1046.50, 1174.66, 1318.51
        ]
        comboBuffers = pentatonicHz.enumerated().compactMap { idx, freq in
            makeGlassMarimbaBuffer(frequency: freq, shimmerLevel: Double(idx) * 0.042)
        }
    }

    private func buildBuffer(duration: Double, generator: (Double) -> Double) -> AVAudioPCMBuffer? {
        let frameCount = AVAudioFrameCount(max(1, Int(duration * sampleRate)))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: audioFormat, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else {
            return nil
        }
        buffer.frameLength = frameCount

        let fadeInSamples = min(Int(0.0025 * sampleRate), Int(frameCount) / 4)
        let fadeOutSamples = min(Int(0.006 * sampleRate), Int(frameCount) / 3)
        let total = Int(frameCount)

        for i in 0..<total {
            let t = Double(i) / sampleRate
            var sample = generator(t)

            if i < fadeInSamples {
                sample *= Double(i) / Double(max(1, fadeInSamples))
            } else if i >= total - fadeOutSamples {
                let remaining = total - 1 - i
                sample *= Double(remaining) / Double(max(1, fadeOutSamples))
            }

            // Soft limiter preventing any clipping distortion even under full-board Hyper Nova polyphony
            let clamped = tanh(sample) * 0.80
            channel[i] = Float(clamped)
        }
        return buffer
    }

    /// Warm crisp ceramic tap for tile touch.
    private func makeCeramicSelectBuffer() -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        return buildBuffer(duration: 0.068) { t in
            let body = sin(twoPi * 920.0 * t) * exp(-t * 58.0) * 0.42
            let overtone = sin(twoPi * 2535.0 * t) * exp(-t * 115.0) * 0.16
            let tick = sin(twoPi * 4400.0 * t) * exp(-t * 240.0) * 0.08
            return body + overtone + tick
        }
    }

    /// Silky upward ceramic glide for valid swap.
    private func makeCeramicSwapBuffer() -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        return buildBuffer(duration: 0.085) { t in
            let f0 = 520.0
            let f1 = 760.0
            let phase = twoPi * (f0 * t + 0.5 * ((f1 - f0) / 0.085) * t * t)
            let env = exp(-t * 34.0)
            let primary = sin(phase) * 0.36
            let harmonic = sin(phase * 2.0) * exp(-t * 62.0) * 0.12
            return (primary + harmonic) * env
        }
    }

    /// Ultra-crisp mechanical detent click for 22pt drag threshold Snap.
    private func makeThresholdSnapBuffer() -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        return buildBuffer(duration: 0.032) { t in
            let clickCore = sin(twoPi * 2100.0 * t) * exp(-t * 175.0) * 0.34
            let airSnap = sin(twoPi * 4800.0 * t) * exp(-t * 260.0) * 0.18
            return clickCore + airSnap
        }
    }

    /// Upward magnetic convergence suction sweep + sparkling crystalline chime arrival.
    private func makeMagneticFusionBuffer() -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        return buildBuffer(duration: 0.21) { t in
            var sample = 0.0
            if t < 0.115 {
                let ramp = min(1.0, t / 0.10)
                let f0 = 360.0
                let f1 = 1280.0
                let sweepPhase = twoPi * (f0 * t + 0.5 * ((f1 - f0) / 0.11) * t * t)
                let tailCut = exp(-max(0.0, t - 0.10) * 80.0)
                sample += (sin(sweepPhase) * 0.28 + sin(sweepPhase * 1.5) * 0.10) * ramp * tailCut
            }
            if t >= 0.10 {
                let dt = t - 0.10
                let ping1 = sin(twoPi * 1567.98 * dt) * exp(-dt * 26.0) * 0.34
                let ping2 = sin(twoPi * 3135.96 * dt) * exp(-dt * 42.0) * 0.16
                let sparkle = sin(twoPi * 2349.32 * dt) * exp(-dt * 34.0) * 0.12
                sample += ping1 + ping2 + sparkle
            }
            return sample
        }
    }

    /// Soft high-frequency electric shimmer crackle for dual-special drag preheat.
    private func makeElectricPreheatBuffer() -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        return buildBuffer(duration: 0.09) { t in
            let flutter = 0.55 + 0.45 * sin(twoPi * 42.0 * t)
            let arc1 = sin(twoPi * 1980.0 * t) * 0.14
            let arc2 = sin(twoPi * 2970.0 * t) * 0.11
            let arc3 = sin(twoPi * 4420.0 * t) * 0.08
            let env = sin(Double.pi * min(1.0, t / 0.09))
            return (arc1 + arc2 + arc3) * flutter * env
        }
    }

    /// Muted low obsidian double-knock for invalid bounce.
    private func makeInvalidKnockBuffer() -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        return buildBuffer(duration: 0.165) { t in
            let hit1 = sin(twoPi * 235.0 * t) * exp(-t * 44.0) * 0.40
            var hit2 = 0.0
            if t >= 0.068 {
                let dt = t - 0.068
                hit2 = sin(twoPi * 178.0 * dt) * exp(-dt * 42.0) * 0.36
            }
            return hit1 + hit2
        }
    }

    /// Soft low-frequency felt/obsidian touchdown "thock" synced to landing squash.
    private func makeSoftLandBuffer() -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        return buildBuffer(duration: 0.055) { t in
            let f0 = 172.0
            let f1 = 104.0
            let phase = twoPi * (f0 * t + 0.5 * ((f1 - f0) / 0.055) * t * t)
            return sin(phase) * exp(-t * 68.0) * 0.30
        }
    }

    /// Electronic Synth Pluck + high-frequency Shimmer pentatonic tone for match clears & escalating combos.
    private func makeGlassMarimbaBuffer(frequency f: Double, shimmerLevel: Double) -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        return buildBuffer(duration: 0.27) { t in
            // Warm electronic pluck body with gentle harmonic detune chorus
            let fundamental = sin(twoPi * f * t) * exp(-t * 13.5) * 0.40
            let pluckHarmonic = sin(twoPi * (f * 2.0) * t) * exp(-t * 28.0) * 0.18
            let thirdHarmonic = sin(twoPi * (f * 3.0) * t) * exp(-t * 48.0) * 0.09
            // Fast synthetic pluck transient edge
            let attackClick = sin(twoPi * (f * 4.0) * t) * exp(-t * 110.0) * 0.10
            // High-frequency crystalline shimmer chorus intensifying with Combo index
            let shimmerDetuneA = sin(twoPi * (f * 2.008) * t) * exp(-t * 18.0) * (0.05 + shimmerLevel * 0.48)
            let shimmerFifth = sin(twoPi * (f * 1.503) * t) * exp(-t * 19.0) * (0.03 + shimmerLevel * 0.52)
            let crystalAir = sin(twoPi * (f * 3.985) * t) * exp(-t * 44.0) * (0.07 + shimmerLevel * 0.65)
            return fundamental + pluckHarmonic + thirdHarmonic + attackClick + shimmerDetuneA + shimmerFifth + crystalAir
        }
    }

    /// Bright metallic champagne-gold chime for foil crack & shatter.
    private func makeFoilChimeBuffer(shattered: Bool) -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        let duration = shattered ? 0.23 : 0.16
        return buildBuffer(duration: duration) { t in
            let p1 = sin(twoPi * 2637.0 * t) * exp(-t * 28.0) * 0.24
            let p2 = sin(twoPi * 3520.0 * t) * exp(-t * 36.0) * 0.18
            let p3 = sin(twoPi * 4698.6 * t) * exp(-t * 48.0) * 0.12
            var tail = 0.0
            if shattered && t >= 0.024 {
                let dt = t - 0.024
                tail = (sin(twoPi * 3136.0 * dt) * 0.15 + sin(twoPi * 5274.0 * dt) * 0.10) * exp(-dt * 24.0)
            }
            return p1 + p2 + p3 + tail
        }
    }

    /// Sub-bass punch + high-frequency shimmering glass sweep for row/column lasers.
    private func makeLaserSweepBuffer() -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        return buildBuffer(duration: 0.26) { t in
            // Clean sub-bass drop 105 Hz -> 42 Hz
            let subPhase = twoPi * (105.0 * t + 0.5 * ((42.0 - 105.0) / 0.26) * t * t)
            let sub = sin(subPhase) * exp(-t * 14.0) * 0.48

            // Luminous high sweep 880 Hz -> 3200 Hz
            let sweepPhase = twoPi * (880.0 * t + 0.5 * ((3200.0 - 880.0) / 0.22) * t * t)
            let sweepEnv = (t < 0.22) ? exp(-t * 12.0) : exp(-t * 35.0)
            let sweep = (sin(sweepPhase) * 0.22 + sin(sweepPhase * 1.5) * 0.09) * sweepEnv
            return sub + sweep
        }
    }

    /// Deep clean sub-bass impact + crisp gold shard scatter for bomb blasts.
    private func makeBombBuffer(heavy: Bool) -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        let duration = heavy ? 0.36 : 0.28
        let fStart = heavy ? 128.0 : 112.0
        let fEnd = heavy ? 30.0 : 38.0
        let amp = heavy ? 0.68 : 0.56

        return buildBuffer(duration: duration) { t in
            let subPhase = twoPi * (fStart * t + 0.5 * ((fEnd - fStart) / duration) * t * t)
            let sub = sin(subPhase) * exp(-t * (heavy ? 8.5 : 11.5)) * amp
            let body = sin(subPhase * 2.0) * exp(-t * 22.0) * 0.18
            let chime = (sin(twoPi * 1760.0 * t) * 0.10 + sin(twoPi * 2637.0 * t) * 0.07) * exp(-t * 24.0)
            return sub + body + chime
        }
    }

    /// Shimmering pentatonic charge-up + deep resonant bloom for Magic Core & dual-special combos.
    private func makeMagicComboBuffer(isUltimate: Bool) -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        let duration = isUltimate ? 0.52 : 0.42
        let chord: [Double] = [523.25, 659.25, 783.99, 1046.50, 1318.51]

        return buildBuffer(duration: duration) { t in
            // 0.00 - 0.14s: shimmering upward charge swell
            var sample = 0.0
            if t < 0.18 {
                let ramp = min(1.0, t / 0.14)
                let sweepPhase = twoPi * (420.0 * t + 0.5 * (1900.0 / 0.16) * t * t)
                sample += sin(sweepPhase) * ramp * exp(-max(0.0, t - 0.14) * 40.0) * 0.26
            }
            // 0.14s onward: deep sub bloom + shimmering pentatonic chord cascade
            if t >= 0.135 {
                let dt = t - 0.135
                let subPhase = twoPi * (98.0 * dt + 0.5 * ((34.0 - 98.0) / 0.34) * dt * dt)
                sample += sin(subPhase) * exp(-dt * 8.0) * (isUltimate ? 0.62 : 0.50)

                for (idx, freq) in chord.enumerated() {
                    let noteStart = Double(idx) * 0.032
                    if dt >= noteStart {
                        let nt = dt - noteStart
                        sample += sin(twoPi * freq * nt) * exp(-nt * 12.0) * 0.11
                        sample += sin(twoPi * (freq * 2.0) * nt) * exp(-nt * 26.0) * 0.04
                    }
                }
            }
            return sample
        }
    }

    /// Delicate 3-note crystalline flutter for board shuffle.
    private func makeShuffleBuffer() -> AVAudioPCMBuffer? {
        let twoPi = 2.0 * Double.pi
        let notes: [(Double, Double)] = [(0.0, 783.99), (0.055, 1046.50), (0.110, 1318.51)]
        return buildBuffer(duration: 0.26) { t in
            var sum = 0.0
            for (start, freq) in notes where t >= start {
                let dt = t - start
                sum += sin(twoPi * freq * dt) * exp(-dt * 24.0) * 0.20
            }
            return sum
        }
    }
}
