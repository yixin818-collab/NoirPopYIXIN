import Combine
import SwiftUI

/// Drives an active Campaign or Endless game session:
/// scoring, Golden Fever (charge + 3-turn 2x state), Bonus Time fireworks,
/// `by.YIXIN` highlight flash (15s cooldown), and progress persistence.
final class GameSessionController: ObservableObject {
    let scene: GameScene

    @Published private(set) var mode: GameMode
    @Published private(set) var score: Int = 0
    @Published private(set) var remainingMoves: Int = 0
    @Published private(set) var remainingFoil: Int = 0
    @Published private(set) var currentCombo: Int = 0
    @Published private(set) var endlessBest: Int = 0

    // Golden Fever state
    @Published private(set) var feverProgress: Double = 0.0
    @Published private(set) var feverRemainingMoves: Int = 0

    // Bonus Time & Settlement state
    @Published private(set) var isBonusTimeActive: Bool = false
    @Published private(set) var campaignOutcome: CampaignOutcome? = nil

    // High-light `by.YIXIN` flash watermark (Combo >= 4 or dual-special combo, 1.4s show, 15s cooldown)
    @Published private(set) var isHighlightWatermarkVisible: Bool = false

    private var activeLevel: LevelConfig?
    private var turnStartedInFever: Bool = false
    private var lastHighlightFlashDate: Date = .distantPast
    private var highlightFlashWorkItem: DispatchWorkItem?
    private var isEndingSession: Bool = false

    var isFeverActive: Bool {
        feverRemainingMoves > 0
    }

    var scoreMultiplier: Int {
        isFeverActive ? 2 : 1
    }

    var headerTitle: String {
        switch mode {
        case .campaign(let levelID):
            return String(format: "LEVEL %02d", levelID)
        case .endless:
            return "ENDLESS"
        }
    }

    var headerSubtitle: String {
        switch mode {
        case .campaign(let levelID):
            return LevelConfig.level(id: levelID).title
        case .endless:
            return "无尽爽玩"
        }
    }

    init(mode: GameMode) {
        self.mode = mode
        let initialBoard: BoardModel
        switch mode {
        case .campaign(let levelID):
            let config = LevelConfig.level(id: levelID)
            self.activeLevel = config
            self.remainingMoves = config.moveLimit
            initialBoard = BoardModel(foils: config.foils)
            self.remainingFoil = initialBoard.remainingFoilLayers
        case .endless:
            self.activeLevel = nil
            self.remainingMoves = 0
            initialBoard = BoardModel(foils: nil)
            self.remainingFoil = 0
        }

        self.endlessBest = ProgressStore.shared.endlessHighScore
        self.scene = GameScene(size: .zero, board: initialBoard)
        bindSceneCallbacks()
    }

    // MARK: - Session Control

    func start(mode newMode: GameMode) {
        highlightFlashWorkItem?.cancel()
        isHighlightWatermarkVisible = false
        isEndingSession = false
        isBonusTimeActive = false
        campaignOutcome = nil
        mode = newMode
        score = 0
        currentCombo = 0
        feverProgress = 0.0
        feverRemainingMoves = 0
        turnStartedInFever = false
        endlessBest = ProgressStore.shared.endlessHighScore

        let freshBoard: BoardModel
        switch newMode {
        case .campaign(let levelID):
            let config = LevelConfig.level(id: levelID)
            activeLevel = config
            remainingMoves = config.moveLimit
            freshBoard = BoardModel(foils: config.foils)
            remainingFoil = freshBoard.remainingFoilLayers
        case .endless:
            activeLevel = nil
            remainingMoves = 0
            freshBoard = BoardModel(foils: nil)
            remainingFoil = 0
        }

        scene.resetGame(with: freshBoard)
    }

    func restartCurrentSession() {
        start(mode: mode)
    }

    func advanceToNextCampaignLevel() {
        guard case .campaign(let levelID) = mode else { return }
        let nextID = min(levelID + 1, LevelConfig.allLevels.count)
        start(mode: .campaign(levelID: nextID))
    }

    // MARK: - Scene Binding

    private func bindSceneCallbacks() {
        scene.callbacks.onSwap = { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.handleValidSwapStarted()
            }
        }

        scene.callbacks.onWaveResolved = { [weak self] wave in
            DispatchQueue.main.async {
                self?.handleWaveResolved(wave, allowFeverCharge: true)
            }
        }

        scene.callbacks.onBoardStateUpdated = { [weak self] remainingFoil, _ in
            DispatchQueue.main.async {
                self?.remainingFoil = remainingFoil
            }
        }

        scene.callbacks.onTurnFinished = { [weak self] in
            DispatchQueue.main.async {
                self?.handleTurnFinished()
            }
        }
    }

    private func handleValidSwapStarted() {
        turnStartedInFever = isFeverActive
        currentCombo = 0
        if case .campaign = mode, remainingMoves > 0, !TrainerState.shared.infiniteMoves {
            remainingMoves -= 1
        }
    }

    private func handleWaveResolved(_ wave: ResolutionWave, allowFeverCharge: Bool) {
        currentCombo = wave.comboIndex

        // 1. Score calculation (doubled during GOLDEN FEVER)
        let mult = scoreMultiplier
        var wavePoints = wave.clearedPositions.count * 30 * max(1, wave.comboIndex) * mult
        wavePoints += wave.damagedFoils.count * 120 * mult
        wavePoints += wave.spawnedSpecials.count * 150 * mult
        for det in wave.detonations {
            wavePoints += isDualSpecialCombo(det.kind) ? (600 * mult) : (250 * mult)
        }
        score += wavePoints

        if case .endless = mode {
            if score > endlessBest {
                endlessBest = score
                ProgressStore.shared.recordEndlessScore(score)
            }
        }

        // 2. Highlight `by.YIXIN` flash trigger (Combo >= 4 or any dual-special combo, 15s cooldown)
        let hasDualCombo = wave.detonations.contains { isDualSpecialCombo($0.kind) }
        if wave.comboIndex >= 4 || hasDualCombo {
            triggerHighlightWatermarkIfReady()
        }

        // 3. Charge Golden Fever (when not already in Fever or Bonus Time)
        if allowFeverCharge && !isFeverActive && !isBonusTimeActive {
            var chargeDelta = 0.06 + Double(min(wave.clearedPositions.count, 8)) * 0.025
            if wave.comboIndex >= 2 {
                chargeDelta += Double(wave.comboIndex - 1) * 0.11
            }
            if !wave.detonations.isEmpty {
                chargeDelta += Double(min(wave.detonations.count, 3)) * 0.22
            }
            let updated = min(1.0, feverProgress + chargeDelta)
            feverProgress = updated
            if updated >= 1.0 {
                activateGoldenFever()
            }
        }
    }

    private func activateGoldenFever() {
        feverRemainingMoves = 3
        feverProgress = 1.0
        scene.setFeverActive(true)
        HapticManager.shared.playMagicOrComboBurst(isUltimate: false)
        SoundSynthEngine.shared.playMagicCombo(isUltimate: false)
    }

    private func handleTurnFinished() {
        guard !isEndingSession else { return }

        // Consume 1 Fever step if the turn started while Fever was active
        if turnStartedInFever && feverRemainingMoves > 0 {
            feverRemainingMoves -= 1
            if feverRemainingMoves == 0 {
                feverProgress = 0.0
                scene.setFeverActive(false)
            } else {
                feverProgress = Double(feverRemainingMoves) / 3.0
            }
        }
        turnStartedInFever = false

        // Campaign win / loss evaluation
        guard case .campaign = mode, let level = activeLevel else { return }

        if scene.board.isAllFoilCleared {
            isEndingSession = true
            scene.isInputLocked = true

            if remainingMoves > 0 {
                startBonusTimeFireworks(for: level)
            } else {
                finalizeCampaignVictory(for: level)
            }
        } else if remainingMoves <= 0 {
            isEndingSession = true
            scene.isInputLocked = true
            campaignOutcome = CampaignOutcome(
                levelID: level.id,
                levelTitle: level.title,
                isVictory: false,
                score: score,
                starsEarned: 0,
                hasNextLevel: level.id < LevelConfig.allLevels.count
            )
            HapticManager.shared.playInvalidBounce()
            SoundSynthEngine.shared.playInvalid()
        }
    }

    private func startBonusTimeFireworks(for level: LevelConfig) {
        isBonusTimeActive = true
        let movesToConvert = remainingMoves

        scene.runBonusTimeFireworks(
            remainingMoves: movesToConvert,
            onStepConverted: { [weak self] in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if self.remainingMoves > 0 {
                        self.remainingMoves -= 1
                    }
                    self.score += 350 * self.scoreMultiplier
                }
            },
            onFireworkWave: { [weak self] wave in
                DispatchQueue.main.async {
                    self?.handleWaveResolved(wave, allowFeverCharge: false)
                }
            },
            completion: { [weak self] in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.isBonusTimeActive = false
                    self.finalizeCampaignVictory(for: level)
                }
            }
        )
    }

    private func finalizeCampaignVictory(for level: LevelConfig) {
        scene.setFeverActive(false)
        let stars = level.starsEarned(for: score)
        ProgressStore.shared.recordCampaignVictory(levelID: level.id, score: score, stars: stars)
        campaignOutcome = CampaignOutcome(
            levelID: level.id,
            levelTitle: level.title,
            isVictory: true,
            score: score,
            starsEarned: stars,
            hasNextLevel: level.id < LevelConfig.allLevels.count
        )
    }

    // MARK: - Watermark Cooldown & Helpers

    private func triggerHighlightWatermarkIfReady() {
        let now = Date()
        guard now.timeIntervalSince(lastHighlightFlashDate) >= 15.0 else { return }
        lastHighlightFlashDate = now
        highlightFlashWorkItem?.cancel()

        isHighlightWatermarkVisible = true
        let hideItem = DispatchWorkItem { [weak self] in
            self?.isHighlightWatermarkVisible = false
        }
        highlightFlashWorkItem = hideItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: hideItem)
    }

    private func isDualSpecialCombo(_ kind: DetonationEvent.Kind) -> Bool {
        switch kind {
        case .comboStripedStriped,
             .comboStripedBomb,
             .comboBombBomb,
             .comboMagicStriped,
             .comboMagicBomb,
             .comboMagicMagic,
             .hyperNova:
            return true
        case .stripedH, .stripedV, .bomb, .magicCore:
            return false
        }
    }
}

/// Complete in-game screen with safe-area luxury HUD, slender Golden Fever charge line,
/// 120Hz SpriteKit board, hidden Trainer ⚡ entry, discreet board-edge `by.YIXIN` engraving, and overlays.
struct GameView: View {
    @StateObject private var session: GameSessionController
    @ObservedObject private var trainer = TrainerState.shared
    let onReturnHome: () -> Void

    @State private var showSettings: Bool = false
    @State private var showTrainer: Bool = false

    init(mode: GameMode, onReturnHome: @escaping () -> Void) {
        _session = StateObject(wrappedValue: GameSessionController(mode: mode))
        self.onReturnHome = onReturnHome
    }

    var body: some View {
        ZStack {
            NoirTheme.background
                .ignoresSafeArea()

            VStack(spacing: 10) {
                // Top Header Bar (with Highlight Flash `by.YIXIN`, hidden ⚡ Trainer button, and Settings button)
                topBar
                    .padding(.horizontal, 18)
                    .padding(.top, 6)

                // Minimalist Monospaced HUD Strip
                hudStrip
                    .padding(.horizontal, 18)

                // Paint-to-Transform Active Status Strip (when Trainer Paint Mode is enabled)
                if trainer.paintMode != .off {
                    paintModeBanner
                        .padding(.horizontal, 20)
                        .transition(.opacity)
                }

                // Slender Champagne-Gold Fever / Bonus Time Charge Line directly above the board
                feverBarSection
                    .padding(.horizontal, 20)
                    .padding(.top, 2)

                // 120Hz Playable 8x8 Board
                GeometryReader { geo in
                    let boardSide = min(geo.size.width, geo.size.height)
                    SpriteKitBoardView(scene: session.scene)
                        .frame(width: boardSide, height: boardSide)
                        .position(x: geo.size.width * 0.5, y: geo.size.height * 0.5)
                }
                .padding(.horizontal, 4)

                // Discreet bottom-edge board engraving (`by.YIXIN`, 9pt, opacity 0.18)
                ByYixinWatermark(style: .boardEngraving)
                    .padding(.bottom, 8)
            }

            if showTrainer {
                TrainerOverlayView(
                    trainer: trainer,
                    onClose: { showTrainer = false },
                    onDropHyperNova: { session.scene.trainerDropHyperNova() },
                    onDropDualMagicCores: { session.scene.trainerDropDualMagicCores() },
                    onTriggerBombParty: { session.scene.trainerTriggerBombParty() }
                )
                .transition(.opacity)
            }

            if showSettings {
                SettingsModalView(
                    isInGame: true,
                    onClose: { showSettings = false },
                    onRestart: {
                        trainer.paintMode = .off
                        session.restartCurrentSession()
                    },
                    onReturnHome: {
                        trainer.paintMode = .off
                        onReturnHome()
                    }
                )
                .transition(.opacity)
            }

            if let outcome = session.campaignOutcome {
                ResultOverlayView(
                    outcome: outcome,
                    onNextLevel: {
                        trainer.paintMode = .off
                        session.advanceToNextCampaignLevel()
                    },
                    onReplay: {
                        trainer.paintMode = .off
                        session.restartCurrentSession()
                    },
                    onReturnHome: {
                        trainer.paintMode = .off
                        onReturnHome()
                    }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showSettings)
        .animation(.easeInOut(duration: 0.22), value: showTrainer)
        .animation(.easeInOut(duration: 0.20), value: trainer.paintMode)
        .animation(.easeInOut(duration: 0.28), value: session.campaignOutcome != nil)
        .onChange(of: trainer.threeColorFrenzy) { enabled in
            session.scene.setThreeColorFrenzy(enabled)
        }
        .onDisappear {
            trainer.paintMode = .off
        }
    }

    private var paintModeBanner: some View {
        HStack(spacing: 8) {
            Text("⚡ 点击方块变身：\(trainer.paintMode.activeBannerTitle)")
                .font(.system(size: 11, weight: .medium))
                .tracking(1.0)
                .foregroundColor(NoirTheme.ivoryWhite)
                .lineLimit(1)

            Spacer()

            Button {
                HapticManager.shared.playTileSelect()
                trainer.paintMode = .off
            } label: {
                Text("退出")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(1.2)
                    .foregroundColor(NoirTheme.background)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(NoirTheme.champagneGold)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(NoirTheme.rainbowGradient, lineWidth: 0.85)
                .opacity(0.70)
        )
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.headerTitle)
                    .font(.system(size: 14, weight: .light, design: .serif))
                    .tracking(4)
                    .foregroundStyle(NoirTheme.goldGradient)

                Text(session.headerSubtitle)
                    .font(.system(size: 10, weight: .light))
                    .tracking(1.8)
                    .foregroundColor(NoirTheme.ivoryWhite.opacity(0.48))
            }

            Spacer()

            // Highlight flash `by.YIXIN` (right side of top banner, 1.4s sweep, 15s cooldown)
            ByYixinHighlightFlash(isVisible: session.isHighlightWatermarkVisible)
                .padding(.trailing, 2)

            // Hidden Trainer Floating ⚡ Button (visible only once unlocked & enabled)
            if trainer.isUnlocked && trainer.isFloatingButtonVisible {
                Button {
                    HapticManager.shared.playTileSelect()
                    SoundSynthEngine.shared.playSelect()
                    showTrainer = true
                } label: {
                    Text("⚡")
                        .font(.system(size: 14))
                        .frame(width: 36, height: 36)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(trainer.paintMode != .off ? 0.14 : 0.05))
                        )
                        .overlay(
                            Circle()
                                .stroke(NoirTheme.rainbowGradient, lineWidth: 0.85)
                                .opacity(trainer.paintMode != .off ? 0.95 : 0.55)
                        )
                }
                .buttonStyle(.plain)
                .disabled(session.isBonusTimeActive)
                .opacity(session.isBonusTimeActive ? 0.35 : 0.88)
            }

            Button {
                HapticManager.shared.playTileSelect()
                SoundSynthEngine.shared.playSelect()
                showSettings = true
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 14, weight: .light))
                    .foregroundColor(NoirTheme.champagneLight.opacity(0.86))
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.04))
                    )
                    .overlay(
                        Circle()
                            .stroke(NoirTheme.goldGradient, lineWidth: 0.7)
                            .opacity(0.42)
                    )
            }
            .buttonStyle(.plain)
            .disabled(session.isBonusTimeActive)
            .opacity(session.isBonusTimeActive ? 0.35 : 1.0)
        }
    }

    private var hudStrip: some View {
        HStack(spacing: 10) {
            switch session.mode {
            case .campaign:
                hudCard(
                    label: trainer.infiniteMoves ? "步数锁定" : "剩余步数",
                    value: trainer.infiniteMoves ? "∞" : "\(session.remainingMoves)",
                    accent: !trainer.infiniteMoves && session.remainingMoves <= 5 && !session.isBonusTimeActive
                )
                hudCard(
                    label: session.isFeverActive ? "分数 · 2×" : "分数",
                    value: "\(session.score)",
                    accent: session.isFeverActive
                )
                hudCard(
                    label: "剩余金箔",
                    value: "\(session.remainingFoil)",
                    accent: false
                )

            case .endless:
                hudCard(
                    label: session.isFeverActive ? "分数 · 2×" : "当前分数",
                    value: "\(session.score)",
                    accent: session.isFeverActive
                )
                hudCard(
                    label: "最高纪录",
                    value: "\(session.endlessBest)",
                    accent: false
                )
                hudCard(
                    label: "连击",
                    value: session.currentCombo > 0 ? "×\(session.currentCombo)" : "—",
                    accent: session.currentCombo >= 3
                )
            }
        }
    }

    private func hudCard(label: String, value: String, accent: Bool) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 9.5, weight: .regular))
                .tracking(1.6)
                .foregroundColor(
                    accent
                        ? NoirTheme.champagneLight
                        : NoirTheme.champagneLight.opacity(0.55)
                )

            Text(value)
                .font(.system(size: 18, weight: .light))
                .monospacedDigit()
                .foregroundColor(accent ? NoirTheme.champagneLight : NoirTheme.ivoryWhite)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.white.opacity(accent ? 0.055 : 0.025))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(NoirTheme.goldGradient, lineWidth: accent ? 0.95 : 0.65)
                .opacity(accent ? 0.78 : 0.34)
        )
    }

    private var feverBarSection: some View {
        VStack(spacing: 5) {
            HStack {
                if session.isBonusTimeActive {
                    Text("BONUS TIME · 剩余步数烟花结算")
                        .font(.system(size: 10, weight: .medium))
                        .tracking(2.5)
                        .foregroundStyle(NoirTheme.goldHorizontalGradient)
                } else if session.isFeverActive {
                    Text("GOLDEN FEVER · 2× 得分")
                        .font(.system(size: 10, weight: .medium))
                        .tracking(2.5)
                        .foregroundStyle(NoirTheme.goldHorizontalGradient)
                } else {
                    Text("FEVER CHARGE")
                        .font(.system(size: 9, weight: .light))
                        .tracking(2.4)
                        .foregroundColor(NoirTheme.champagneLight.opacity(0.45))
                }

                Spacer()

                if session.isFeverActive && !session.isBonusTimeActive {
                    Text("剩余 \(session.feverRemainingMoves) 步")
                        .font(.system(size: 9.5, weight: .regular))
                        .monospacedDigit()
                        .tracking(1.5)
                        .foregroundColor(NoirTheme.champagneLight.opacity(0.88))
                }
            }

            GeometryReader { barGeo in
                let fillFraction: CGFloat = session.isBonusTimeActive
                    ? 1.0
                    : CGFloat(min(max(session.feverProgress, 0.0), 1.0))

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 3.0)

                    Capsule()
                        .fill(NoirTheme.goldHorizontalGradient)
                        .frame(width: max(0, barGeo.size.width * fillFraction), height: 3.0)
                        .shadow(
                            color: NoirTheme.champagneGold.opacity(session.isFeverActive || session.isBonusTimeActive ? 0.85 : 0.35),
                            radius: session.isFeverActive ? 5 : 2,
                            x: 0,
                            y: 0
                        )
                        .animation(.easeOut(duration: 0.25), value: fillFraction)
                }
            }
            .frame(height: 3.5)
        }
    }
}
