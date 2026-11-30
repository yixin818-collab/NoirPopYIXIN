import QuartzCore
import SpriteKit
import UIKit

/// Delegate protocol exposing all tactile, visual, and gameplay hooks for Step 4 haptics & audio.
protocol GameSceneDelegate: AnyObject {
    func gameScene(_ scene: GameScene, didSelectTileAt position: GridPos)
    func gameScene(_ scene: GameScene, didSwapFrom from: GridPos, to: GridPos)
    func gameScene(_ scene: GameScene, didRejectSwapFrom from: GridPos, to: GridPos)
    func gameScene(_ scene: GameScene, didClearTileAt position: GridPos, comboIndex: Int)
    func gameScene(_ scene: GameScene, didLandBatch count: Int)
    func gameScene(_ scene: GameScene, didDamageFoil event: FoilDamageEvent)
    func gameScene(_ scene: GameScene, didDetonateSpecial event: DetonationEvent)
    func gameScene(_ scene: GameScene, didChangeCombo comboIndex: Int)
    func gameSceneDidShuffleBoard(_ scene: GameScene)
    func gameScene(_ scene: GameScene, didUpdateBoardState remainingFoil: Int, moveCount: Int)
}

extension GameSceneDelegate {
    func gameScene(_ scene: GameScene, didSelectTileAt position: GridPos) {}
    func gameScene(_ scene: GameScene, didSwapFrom from: GridPos, to: GridPos) {}
    func gameScene(_ scene: GameScene, didRejectSwapFrom from: GridPos, to: GridPos) {}
    func gameScene(_ scene: GameScene, didClearTileAt position: GridPos, comboIndex: Int) {}
    func gameScene(_ scene: GameScene, didLandBatch count: Int) {}
    func gameScene(_ scene: GameScene, didDamageFoil event: FoilDamageEvent) {}
    func gameScene(_ scene: GameScene, didDetonateSpecial event: DetonationEvent) {}
    func gameScene(_ scene: GameScene, didChangeCombo comboIndex: Int) {}
    func gameSceneDidShuffleBoard(_ scene: GameScene) {}
    func gameScene(_ scene: GameScene, didUpdateBoardState remainingFoil: Int, moveCount: Int) {}
}

/// Optional closure-based hook container mirroring `GameSceneDelegate` for flexible wiring.
struct GameSceneCallbacks {
    var onTileSelected: ((GridPos) -> Void)?
    var onSwap: ((GridPos, GridPos) -> Void)?
    var onForcedFreeSwap: ((GridPos, GridPos) -> Void)?
    var onInvalidSwap: ((GridPos, GridPos) -> Void)?
    var onTileCleared: ((GridPos, Int) -> Void)?
    var onBatchLanded: ((Int) -> Void)?
    var onFoilDamaged: ((FoilDamageEvent) -> Void)?
    var onSpecialDetonated: ((DetonationEvent) -> Void)?
    var onComboChanged: ((Int) -> Void)?
    var onWaveResolved: ((ResolutionWave) -> Void)?
    var onTurnFinished: (() -> Void)?
    var onBoardShuffled: (() -> Void)?
    var onBoardStateUpdated: ((Int, Int) -> Void)?
}

/// 120Hz SpriteKit scene driving NOIR POP v2.0 dark glass + translucent jelly visuals,
/// audiophile tactile drag physics, dual-special electric preheat, magnetic fusion,
/// domino gravity, 200ms pre-input buffering, CoreMotion jiggle, and 4.5s idle hints.
final class GameScene: SKScene {

    // MARK: - Hooks & Logic Model

    weak var gameDelegate: GameSceneDelegate?
    var callbacks = GameSceneCallbacks()
    var sensoryFeedbackEnabled: Bool = true
    var isInputLocked: Bool = false {
        didSet {
            if isInputLocked {
                clearDragPreviewState(animated: false)
                bufferedMove = nil
                bufferTouchStartPos = nil
                clearSelection(animated: false)
                clearHint()
            }
        }
    }

    private(set) var board: BoardModel
    private(set) var moveCount: Int = 0
    private(set) var isFeverActive: Bool = false

    // MARK: - Scene Layers

    private let boardShakeNode = SKNode()
    private let boardFrameNode = SKNode()
    private var feverGlowBorder: SKShapeNode?
    private let foilLayer = SKNode()
    private let tilesCropNode = SKCropNode()
    private let tilesLayer = SKNode()
    private let vfxLayer = SKNode()

    private var tileNodes: [[TileNode?]] = []
    private var tileNodesByID: [UUID: TileNode] = [:]
    private var foilNodes: [[SKSpriteNode?]] = []

    // MARK: - Layout Metrics

    private var tileSize: CGFloat = 44.0
    private var boardOrigin: CGPoint = .zero
    private var boardRect: CGRect = .zero
    private var hasBuiltVisuals: Bool = false

    // MARK: - Gesture, Drag Preview, Electric Preheat & 200ms Pre-Input Buffer

    private let swipeTriggerThreshold: CGFloat = 22.0
    private let preInputBufferWindow: CFTimeInterval = 0.200
    private let idleHintDelay: TimeInterval = 4.5

    private var isAnimating: Bool = false
    private var selectedPos: GridPos?
    private var touchStartPos: GridPos?
    private var touchStartPoint: CGPoint = .zero
    private var didTriggerSwipeFromDrag: Bool = false
    private var dragPreviewTargetPos: GridPos?
    private var didFireHalfwayChargeTick: Bool = false
    private var preheatArcNode: SKShapeNode?

    private var bufferedMove: (from: GridPos, to: GridPos, timestamp: CFTimeInterval)?
    private var bufferTouchStartPos: GridPos?
    private var bufferTouchStartPoint: CGPoint = .zero

    private let motionController = MotionJiggleController()

    private var lastSceneTime: TimeInterval = 0
    private var lastInteractionTime: TimeInterval = 0
    private var hintedPositions: [GridPos] = []

    // MARK: - Initializers

    init(size: CGSize = .zero, board: BoardModel = GameScene.makeDefaultPlayableBoard()) {
        self.board = board
        self.board.activeColorCount = TrainerState.shared.threeColorFrenzy ? 3 : TileColor.allCases.count
        super.init(size: size)
        self.scaleMode = .resizeFill
        self.backgroundColor = UIColor(red: 0x0D / 255.0, green: 0x0F / 255.0, blue: 0x16 / 255.0, alpha: 1.0)
    }

    required init?(coder aDecoder: NSCoder) {
        self.board = GameScene.makeDefaultPlayableBoard()
        self.board.activeColorCount = TrainerState.shared.threeColorFrenzy ? 3 : TileColor.allCases.count
        super.init(coder: aDecoder)
        self.scaleMode = .resizeFill
        self.backgroundColor = UIColor(red: 0x0D / 255.0, green: 0x0F / 255.0, blue: 0x16 / 255.0, alpha: 1.0)
    }

    /// Generates a default playable 8x8 board with a subtle luxury diamond gold-foil pattern for testing.
    static func makeDefaultPlayableBoard() -> BoardModel {
        var foils = Array(
            repeating: Array(repeating: CellFoil.none, count: BoardConstants.cols),
            count: BoardConstants.rows
        )
        // Minimalist center diamond gold-foil pattern (inner 4 doubleGold + surrounding ring singleGold)
        let doubleCells = [
            GridPos(row: 3, col: 3), GridPos(row: 3, col: 4),
            GridPos(row: 4, col: 3), GridPos(row: 4, col: 4)
        ]
        let singleCells = [
            GridPos(row: 2, col: 3), GridPos(row: 2, col: 4),
            GridPos(row: 5, col: 3), GridPos(row: 5, col: 4),
            GridPos(row: 3, col: 2), GridPos(row: 4, col: 2),
            GridPos(row: 3, col: 5), GridPos(row: 4, col: 5)
        ]
        for p in doubleCells { foils[p.row][p.col] = .doubleGold }
        for p in singleCells { foils[p.row][p.col] = .singleGold }
        return BoardModel(foils: foils)
    }

    // MARK: - Lifecycle

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        // Warm up @3x textures, Core Haptics engine, and pre-synthesized PCM buffers on mount.
        _ = TextureFactory.shared
        if sensoryFeedbackEnabled {
            _ = HapticManager.shared
            _ = SoundSynthEngine.shared
        }

        if boardShakeNode.parent == nil {
            addChild(boardShakeNode)
            boardFrameNode.zPosition = 0
            foilLayer.zPosition = 5
            tilesCropNode.zPosition = 20
            vfxLayer.zPosition = 60

            boardShakeNode.addChild(boardFrameNode)
            boardShakeNode.addChild(foilLayer)
            tilesCropNode.addChild(tilesLayer)
            boardShakeNode.addChild(tilesCropNode)
            boardShakeNode.addChild(vfxLayer)
        }

        if size.width > 10 && size.height > 10 {
            layoutBoardAndRebuildIfNeeded()
        }

        motionController.start { [weak self] dx, dy in
            self?.handleMotionJiggle(dx: dx, dy: dy)
        }

        notifyBoardStateUpdated()
    }

    override func willMove(from view: SKView) {
        motionController.stop()
        clearDragPreviewState(animated: false)
        super.willMove(from: view)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard size.width > 10 && size.height > 10 else { return }
        let sizeChanged = abs(oldSize.width - size.width) > 0.5 || abs(oldSize.height - size.height) > 0.5
        if boardShakeNode.parent != nil && (!hasBuiltVisuals || sizeChanged) {
            layoutBoardAndRebuildIfNeeded()
        }
    }

    private func handleMotionJiggle(dx: CGFloat, dy: CGFloat) {
        guard !isAnimating, !isInputLocked, touchStartPos == nil else { return }
        for r in 0..<tileNodes.count {
            for c in 0..<tileNodes[r].count {
                tileNodes[r][c]?.applyMotionJiggle(dx: dx, dy: dy)
            }
        }
    }

    // MARK: - Public Control API

    /// Resets the scene with a brand-new board (or preset `BoardModel`).
    func resetGame(with newBoard: BoardModel = GameScene.makeDefaultPlayableBoard()) {
        removeAllActions()
        boardShakeNode.removeAllActions()
        boardShakeNode.position = .zero
        boardShakeNode.speed = 1.0
        clearDragPreviewState(animated: false)
        bufferedMove = nil
        bufferTouchStartPos = nil
        vfxLayer.removeAllChildren()

        board = newBoard
        board.activeColorCount = TrainerState.shared.threeColorFrenzy ? 3 : TileColor.allCases.count
        moveCount = 0
        isAnimating = false
        isInputLocked = false
        isFeverActive = false
        selectedPos = nil
        touchStartPos = nil
        didTriggerSwipeFromDrag = false
        clearHint()
        lastInteractionTime = lastSceneTime

        hasBuiltVisuals = false
        if size.width > 10 && size.height > 10 {
            layoutBoardAndRebuildIfNeeded()
        }
        applyFeverBorderState(animated: false)
        notifyComboChanged(0)
        notifyBoardStateUpdated()
    }

    /// Toggles the breathing champagne-gold board aura for GOLDEN FEVER.
    func setFeverActive(_ active: Bool) {
        guard isFeverActive != active else { return }
        isFeverActive = active
        applyFeverBorderState(animated: true)
    }

    /// Runs the celebratory Bonus Time sequence:
    /// 1) Fires golden beams converting `remainingMoves` normal tiles into striped/bomb specials
    /// 2) Sequentially detonates every special on the board with escalating sound & haptics
    func runBonusTimeFireworks(
        remainingMoves: Int,
        onStepConverted: @escaping () -> Void,
        onFireworkWave: @escaping (ResolutionWave) -> Void,
        completion: @escaping () -> Void
    ) {
        isInputLocked = true
        isAnimating = true
        clearSelection(animated: false)
        clearHint()

        let beamOrigin = CGPoint(x: boardRect.midX, y: boardRect.maxY + 26.0)

        func convertStep(_ remaining: Int, stepNumber: Int) {
            guard remaining > 0 else {
                // Brief beat before fireworks eruption begins
                run(SKAction.sequence([
                    SKAction.wait(forDuration: 0.28),
                    SKAction.run { [weak self] in
                        self?.detonateNextBonusSpecial(
                            comboCursor: 1,
                            onFireworkWave: onFireworkWave,
                            completion: completion
                        )
                    }
                ]))
                return
            }

            onStepConverted()

            if let converted = board.convertRandomNormalTileToBonusSpecial() {
                let targetPt = point(for: converted.position)
                spawnEnergyArc(from: beamOrigin, to: targetPt)
                spawnForgeGlow(at: targetPt)

                if let node = tileNodes[converted.position.row][converted.position.col] {
                    node.updateAppearance(color: converted.tile.color, special: converted.tile.special)
                    node.playSpecialForgePop()
                }
                if sensoryFeedbackEnabled {
                    HapticManager.shared.playFoilCrack(shattered: false)
                    SoundSynthEngine.shared.playComboPop(comboIndex: min(stepNumber, 8))
                }
            }

            run(SKAction.sequence([
                SKAction.wait(forDuration: 0.14),
                SKAction.run {
                    convertStep(remaining - 1, stepNumber: stepNumber + 1)
                }
            ]))
        }

        convertStep(remainingMoves, stepNumber: 1)
    }

    private func detonateNextBonusSpecial(
        comboCursor: Int,
        onFireworkWave: @escaping (ResolutionWave) -> Void,
        completion: @escaping () -> Void
    ) {
        guard let nextPos = board.allSpecialPositions().first else {
            reconcileVisualGridWithModel()
            isAnimating = false
            run(SKAction.sequence([
                SKAction.wait(forDuration: 0.34),
                SKAction.run(completion)
            ]))
            return
        }

        let waves = board.detonateSpecialAt(nextPos, startingComboIndex: comboCursor)
        guard !waves.isEmpty else {
            isAnimating = false
            completion()
            return
        }

        let nextCursor = min(comboCursor + waves.count, 12)
        playBonusWaves(waves, index: 0, onFireworkWave: onFireworkWave) { [weak self] in
            self?.detonateNextBonusSpecial(
                comboCursor: nextCursor,
                onFireworkWave: onFireworkWave,
                completion: completion
            )
        }
    }

    private func playBonusWaves(
        _ waves: [ResolutionWave],
        index: Int,
        onFireworkWave: @escaping (ResolutionWave) -> Void,
        completion: @escaping () -> Void
    ) {
        guard index < waves.count else {
            completion()
            return
        }

        let wave = waves[index]
        onFireworkWave(wave)
        notifyComboChanged(wave.comboIndex)

        if !wave.detonations.isEmpty {
            let shakeAmp = shakeAmplitude(for: wave.detonations, comboIndex: wave.comboIndex)
            playScreenShake(amplitude: shakeAmp)
            if sensoryFeedbackEnabled, let dominant = dominantDetonationKind(in: wave.detonations) {
                HapticManager.shared.playDetonation(dominant)
                SoundSynthEngine.shared.playDetonation(dominant)
                SoundSynthEngine.shared.playComboPop(comboIndex: wave.comboIndex)
            }
            for detonation in wave.detonations {
                notifySpecialDetonated(detonation)
                playDetonationVFX(detonation)
            }
        } else if sensoryFeedbackEnabled && !wave.clearedPositions.isEmpty {
            HapticManager.shared.playMatchClearWave(tileCount: wave.clearedPositions.count, comboIndex: wave.comboIndex)
            SoundSynthEngine.shared.playComboPop(comboIndex: wave.comboIndex)
        }

        if wave.comboIndex >= 2 {
            spawnFloatingComboText(comboIndex: wave.comboIndex)
        }

        for pos in wave.clearedPositions {
            if let node = tileNodes[pos.row][pos.col] {
                tileNodes[pos.row][pos.col] = nil
                tileNodesByID[node.tileID] = nil
                let center = point(for: pos)
                let color = node.tileColor
                node.playInhalePopClear { [weak self] in
                    self?.spawnJellyDroplets(at: center, color: color, count: 6)
                    self?.spawnGlassCellGlow(at: center, color: color)
                    self?.spawnGeometricBurst(at: center, count: 5, heavy: true)
                }
            }
        }
        applyNeighborShockwaveRipple(clearedPositions: wave.clearedPositions, isHeavy: true)

        for spawn in wave.spawnedSpecials {
            let node = TileNode(tile: spawn.tile, gridPos: spawn.position, tileSize: tileSize)
            node.position = point(for: spawn.position)
            node.zPosition = 24
            tilesLayer.addChild(node)
            tileNodes[spawn.position.row][spawn.position.col] = node
            tileNodesByID[spawn.tile.id] = node
            node.playSpecialForgePop()
            spawnForgeGlow(at: node.position)
        }

        let clearBeat: TimeInterval = wave.detonations.isEmpty ? 0.11 : 0.17
        run(SKAction.sequence([
            SKAction.wait(forDuration: clearBeat),
            SKAction.run { [weak self] in
                self?.playGravityAndRefill(for: wave) {
                    self?.playBonusWaves(
                        waves,
                        index: index + 1,
                        onFireworkWave: onFireworkWave,
                        completion: completion
                    )
                }
            }
        ]))
    }

    /// Manually triggers a deadlock-safe shuffle animation (preserves specials and foils).
    func triggerManualShuffle() {
        guard !isAnimating, !isInputLocked else { return }
        clearSelection()
        clearHint()
        if board.shuffleBoard() {
            isAnimating = true
            playBoardShuffleAnimation { [weak self] in
                guard let self = self else { return }
                self.isAnimating = false
                self.lastInteractionTime = self.lastSceneTime
            }
        }
    }

    // MARK: - Trainer Actions (Built-in Hidden Trainer)

    func setThreeColorFrenzy(_ enabled: Bool) {
        board.activeColorCount = enabled ? 3 : TileColor.allCases.count
    }

    func trainerDropHyperNova() {
        guard !isAnimating, !isInputLocked else { return }
        clearSelection(animated: false)
        clearHint()
        guard let dropped = board.dropHyperNovaAtCenter(),
              let node = tileNodes[dropped.position.row][dropped.position.col] else { return }
        node.updateAppearance(color: dropped.tile.color, special: dropped.tile.special)
        node.playSpecialForgePop()
        let pt = point(for: dropped.position)
        spawnForgeGlow(at: pt)
        spawnRainbowShockwave(at: pt, maxRadius: tileSize * 1.9)
        if sensoryFeedbackEnabled {
            HapticManager.shared.playTrainerUnlocked()
            SoundSynthEngine.shared.playMagicCombo(isUltimate: false)
        }
    }

    func trainerDropDualMagicCores() {
        guard !isAnimating, !isInputLocked else { return }
        clearSelection(animated: false)
        clearHint()
        let dropped = board.dropDualMagicCoresAtCenter()
        for item in dropped {
            if let node = tileNodes[item.position.row][item.position.col] {
                node.updateAppearance(color: item.tile.color, special: item.tile.special)
                node.playSpecialForgePop()
                spawnForgeGlow(at: point(for: item.position))
            }
        }
        if sensoryFeedbackEnabled {
            HapticManager.shared.playTrainerUnlocked()
            SoundSynthEngine.shared.playMagicCombo(isUltimate: false)
        }
    }

    func trainerTriggerBombParty() {
        guard !isAnimating, !isInputLocked else { return }
        clearSelection(animated: false)
        clearHint()
        let converted = board.triggerBombParty(count: 6)
        for (idx, item) in converted.enumerated() {
            let delay = Double(idx) * 0.045
            run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.run { [weak self] in
                    guard let self = self,
                          let node = self.tileNodes[item.position.row][item.position.col] else { return }
                    node.updateAppearance(color: item.tile.color, special: item.tile.special)
                    node.playSpecialForgePop()
                    self.spawnForgeGlow(at: self.point(for: item.position))
                    if self.sensoryFeedbackEnabled {
                        HapticManager.shared.playFoilCrack(shattered: false)
                        SoundSynthEngine.shared.playComboPop(comboIndex: idx + 1)
                    }
                }
            ]))
        }
    }

    // MARK: - Board Layout & Visual Sync

    private func layoutBoardAndRebuildIfNeeded() {
        let horizontalMargin: CGFloat = 14.0
        let verticalMargin: CGFloat = 14.0
        let availableWidth = max(120.0, size.width - horizontalMargin * 2.0)
        let availableHeight = max(120.0, size.height - verticalMargin * 2.0)
        let boardSide = min(availableWidth, availableHeight)

        tileSize = floor(boardSide / CGFloat(max(board.rows, board.cols)))
        let totalWidth = tileSize * CGFloat(board.cols)
        let totalHeight = tileSize * CGFloat(board.rows)

        boardOrigin = CGPoint(
            x: (size.width - totalWidth) * 0.5,
            y: (size.height - totalHeight) * 0.5
        )
        boardRect = CGRect(x: boardOrigin.x, y: boardOrigin.y, width: totalWidth, height: totalHeight)

        rebuildBoardFrame()
        rebuildCropMask()

        if !hasBuiltVisuals {
            buildAllCellAndTileNodes()
            hasBuiltVisuals = true
        } else if !isAnimating {
            buildAllCellAndTileNodes()
        }
    }

    private func rebuildBoardFrame() {
        boardFrameNode.removeAllChildren()

        // Frosted smoked dark-glass tray over midnight canvas (#0D0F16)
        let pad: CGFloat = 8.0
        let outerRect = boardRect.insetBy(dx: -pad, dy: -pad)

        let backing = SKShapeNode(rect: outerRect, cornerRadius: 16.0)
        backing.fillColor = UIColor(red: 0x12 / 255.0, green: 0x16 / 255.0, blue: 0x22 / 255.0, alpha: 0.90)
        backing.strokeColor = UIColor.white.withAlphaComponent(0.14)
        backing.lineWidth = 1.15
        backing.zPosition = 0
        boardFrameNode.addChild(backing)

        // Breathing luminous champagne-gold border for GOLDEN FEVER state
        let feverBorder = SKShapeNode(rect: outerRect, cornerRadius: 16.0)
        feverBorder.fillColor = .clear
        feverBorder.strokeColor = UIColor(red: 0.98, green: 0.88, blue: 0.56, alpha: 1.0)
        feverBorder.lineWidth = 2.0
        feverBorder.glowWidth = 7.0
        feverBorder.blendMode = .add
        feverBorder.alpha = 0.0
        feverBorder.zPosition = 3
        boardFrameNode.addChild(feverBorder)
        self.feverGlowBorder = feverBorder
        applyFeverBorderState(animated: false)

        // Subtle inner glass reflection hairline
        let innerBorder = SKShapeNode(rect: boardRect.insetBy(dx: -2.0, dy: -2.0), cornerRadius: 12.0)
        innerBorder.fillColor = .clear
        innerBorder.strokeColor = UIColor.white.withAlphaComponent(0.06)
        innerBorder.lineWidth = 0.75
        innerBorder.zPosition = 1
        boardFrameNode.addChild(innerBorder)

        // Translucent frosted dark-glass alternating grid wells so colorful jellies visually float
        let evenWell = UIColor(red: 0x17 / 255.0, green: 0x1C / 255.0, blue: 0x2B / 255.0, alpha: 0.72)
        let oddWell = UIColor(red: 0x1C / 255.0, green: 0x22 / 255.0, blue: 0x35 / 255.0, alpha: 0.66)
        let glassStroke = UIColor.white.withAlphaComponent(0.055)
        let cellInset: CGFloat = 1.6

        for r in 0..<board.rows {
            for c in 0..<board.cols {
                let center = point(for: GridPos(row: r, col: c))
                let wellSide = tileSize - cellInset * 2.0
                let well = SKShapeNode(
                    rectOf: CGSize(width: wellSide, height: wellSide),
                    cornerRadius: 9.0
                )
                well.position = center
                well.fillColor = (r + c).isMultiple(of: 2) ? evenWell : oddWell
                well.strokeColor = glassStroke
                well.lineWidth = 0.65
                well.zPosition = 2
                boardFrameNode.addChild(well)
            }
        }
    }

    private func applyFeverBorderState(animated: Bool) {
        guard let feverBorder = feverGlowBorder else { return }
        feverBorder.removeAllActions()

        if isFeverActive {
            let fadeIn = SKAction.fadeAlpha(to: 0.90, duration: animated ? 0.25 : 0.0)
            let pulse = SKAction.repeatForever(
                SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.36, duration: 0.72),
                    SKAction.fadeAlpha(to: 0.92, duration: 0.72)
                ])
            )
            feverBorder.run(SKAction.sequence([fadeIn, pulse]))
        } else {
            feverBorder.run(SKAction.fadeAlpha(to: 0.0, duration: animated ? 0.28 : 0.0))
        }
    }

    private func rebuildCropMask() {
        let maskRect = boardRect.insetBy(dx: -4.0, dy: -4.0)
        let maskNode = SKShapeNode(rect: maskRect, cornerRadius: 11.0)
        maskNode.fillColor = .white
        maskNode.strokeColor = .clear
        tilesCropNode.maskNode = maskNode
    }

    private func buildAllCellAndTileNodes() {
        foilLayer.removeAllChildren()
        tilesLayer.removeAllChildren()
        tileNodesByID.removeAll()

        foilNodes = Array(
            repeating: Array(repeating: nil, count: board.cols),
            count: board.rows
        )
        tileNodes = Array(
            repeating: Array(repeating: nil, count: board.cols),
            count: board.rows
        )

        let factory = TextureFactory.shared
        for r in 0..<board.rows {
            for c in 0..<board.cols {
                let pos = GridPos(row: r, col: c)
                let center = point(for: pos)

                let foil = board.foil(at: pos)
                if let foilTex = factory.foilTexture(for: foil) {
                    let foilSprite = SKSpriteNode(texture: foilTex)
                    foilSprite.size = CGSize(width: tileSize * 0.96, height: tileSize * 0.96)
                    foilSprite.position = center
                    foilSprite.zPosition = 5
                    foilLayer.addChild(foilSprite)
                    foilNodes[r][c] = foilSprite
                }

                if let tile = board.tile(at: pos) {
                    let node = TileNode(tile: tile, gridPos: pos, tileSize: tileSize)
                    node.position = center
                    node.zPosition = 20
                    tilesLayer.addChild(node)
                    tileNodes[r][c] = node
                    tileNodesByID[tile.id] = node
                }
            }
        }
    }

    private func point(for pos: GridPos) -> CGPoint {
        point(forRow: pos.row, col: pos.col)
    }

    private func point(forRow row: Int, col: Int) -> CGPoint {
        let x = boardOrigin.x + (CGFloat(col) + 0.5) * tileSize
        let y = boardOrigin.y + (CGFloat(board.rows - 1 - row) + 0.5) * tileSize
        return CGPoint(x: x, y: y)
    }

    private func gridPos(at point: CGPoint) -> GridPos? {
        guard boardRect.contains(point), tileSize > 0 else { return nil }
        let col = Int(floor((point.x - boardOrigin.x) / tileSize))
        let invertedRow = Int(floor((point.y - boardOrigin.y) / tileSize))
        let row = board.rows - 1 - invertedRow
        let pos = GridPos(row: row, col: col)
        return pos.isValid(rows: board.rows, cols: board.cols) ? pos : nil
    }

    // MARK: - Idle Hint Loop (4.5 Seconds)

    override func update(_ currentTime: TimeInterval) {
        lastSceneTime = currentTime
        if lastInteractionTime == 0 {
            lastInteractionTime = currentTime
        }

        guard !isAnimating, !isInputLocked, hintedPositions.isEmpty else { return }
        if currentTime - lastInteractionTime >= idleHintDelay {
            showIdleHint()
        }
    }

    private func showIdleHint() {
        let validMoves = board.findValidMoves()
        guard let move = validMoves.first else { return }
        hintedPositions = [move.from, move.to]
        tileNodes[move.from.row][move.from.col]?.startHintBounce()
        tileNodes[move.to.row][move.to.col]?.startHintBounce()
    }

    private func clearHint() {
        for pos in hintedPositions {
            if pos.isValid(rows: board.rows, cols: board.cols) {
                tileNodes[pos.row][pos.col]?.stopHintBounce()
            }
        }
        hintedPositions.removeAll()
    }

    // MARK: - Dual Input Handling (Rubber-Band Drag + Dual-Special Preheat + 200ms Pre-Input Buffer + Tap-to-Swap)

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isInputLocked, let touch = touches.first else { return }
        let location = touch.location(in: self)

        // 200ms Pre-Input Buffer Queue: capture next swipe seamlessly while previous cascade wraps up.
        if isAnimating {
            if TrainerState.shared.paintMode == .off, let pos = gridPos(at: location) {
                bufferTouchStartPos = pos
                bufferTouchStartPoint = location
            }
            return
        }

        lastInteractionTime = lastSceneTime
        clearHint()
        clearDragPreviewState(animated: false)

        guard let pos = gridPos(at: location),
              let node = tileNodes[pos.row][pos.col] else {
            clearSelection()
            return
        }

        // Trainer Paint-to-Transform Mode: tap any tile to morph it in place without moving.
        let activePaint = TrainerState.shared.paintMode
        if activePaint != .off {
            clearSelection(animated: false)
            applyTrainerPaint(mode: activePaint, at: pos, node: node)
            return
        }

        touchStartPos = pos
        touchStartPoint = location
        didTriggerSwipeFromDrag = false
        didFireHalfwayChargeTick = false
        dragPreviewTargetPos = nil

        node.playPressDown()
        notifyTileSelected(pos)
    }

    private func applyTrainerPaint(mode: TrainerPaintMode, at pos: GridPos, node: TileNode) {
        let targetSpecial: SpecialType
        switch mode {
        case .off:
            return
        case .striped:
            targetSpecial = Bool.random() ? .stripedH : .stripedV
        case .bomb:
            targetSpecial = .bomb
        case .magicCore:
            targetSpecial = .magicCore
        case .hyperNova:
            targetSpecial = .hyperNova
        }

        guard let updated = board.setSpecial(targetSpecial, at: pos) else { return }
        node.updateAppearance(color: updated.color, special: updated.special)
        node.playSpecialForgePop()
        spawnForgeGlow(at: point(for: pos))
        if targetSpecial == .hyperNova {
            spawnRainbowShockwave(at: point(for: pos), maxRadius: tileSize * 1.4)
        }
        if sensoryFeedbackEnabled {
            HapticManager.shared.playFoilCrack(shattered: false)
            SoundSynthEngine.shared.playComboPop(comboIndex: 4)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isInputLocked,
              TrainerState.shared.paintMode == .off,
              let touch = touches.first else { return }

        let current = touch.location(in: self)

        // Pre-Input Buffer capture while board is finishing animation
        if isAnimating {
            guard let bStart = bufferTouchStartPos else { return }
            let bdx = current.x - bufferTouchStartPoint.x
            let bdy = current.y - bufferTouchStartPoint.y
            guard hypot(bdx, bdy) >= swipeTriggerThreshold else { return }

            let bTarget = adjacentGridPos(from: bStart, dx: bdx, dy: bdy)
            bufferTouchStartPos = nil
            if bTarget.isValid(rows: board.rows, cols: board.cols) {
                bufferedMove = (from: bStart, to: bTarget, timestamp: CACurrentMediaTime())
            }
            return
        }

        guard !didTriggerSwipeFromDrag,
              let startPos = touchStartPos,
              let startNode = tileNodes[startPos.row][startPos.col] else { return }

        let dx = current.x - touchStartPoint.x
        let dy = current.y - touchStartPoint.y
        let dist = hypot(dx, dy)
        let candidateTarget = adjacentGridPos(from: startPos, dx: dx, dy: dy)
        let validTarget: GridPos? = candidateTarget.isValid(rows: board.rows, cols: board.cols) ? candidateTarget : nil

        // Below 22pt threshold: rubber-band 0.38 drag tug + neighbor recoil + 50% charge tick + dual-special electric preheat
        if dist < swipeTriggerThreshold {
            startNode.applyDragTug(dx: dx, dy: dy, maxDist: swipeTriggerThreshold)

            if dist >= swipeTriggerThreshold * 0.50 && !didFireHalfwayChargeTick {
                didFireHalfwayChargeTick = true
                if sensoryFeedbackEnabled {
                    HapticManager.shared.playDragChargeTick()
                }
            }

            if dragPreviewTargetPos != validTarget {
                if let oldTarget = dragPreviewTargetPos,
                   oldTarget.isValid(rows: board.rows, cols: board.cols) {
                    tileNodes[oldTarget.row][oldTarget.col]?.resetDragTug(animated: true)
                }
                dragPreviewTargetPos = validTarget
            }

            if let targetPos = validTarget,
               let targetNode = tileNodes[targetPos.row][targetPos.col],
               dist >= 3.0 {
                targetNode.applyPushedRecoil(dx: dx, dy: dy, maxDist: swipeTriggerThreshold)

                let isDualSpecial = (startNode.specialType != .none && targetNode.specialType != .none)
                let isHyperNovaPreview = (startNode.specialType == .hyperNova || targetNode.specialType == .hyperNova)
                if dist >= 6.0 && (isDualSpecial || isHyperNovaPreview) {
                    startNode.setArcPreheatJitter(true)
                    targetNode.setArcPreheatJitter(true)
                    let startPt = point(for: startPos)
                    let targetPt = point(for: targetPos)
                    let fromVisual = CGPoint(
                        x: startPt.x + startNode.bodyNode.position.x,
                        y: startPt.y + startNode.bodyNode.position.y
                    )
                    let toVisual = CGPoint(
                        x: targetPt.x + targetNode.bodyNode.position.x,
                        y: targetPt.y + targetNode.bodyNode.position.y
                    )
                    updatePreheatArc(from: fromVisual, to: toVisual)
                    if sensoryFeedbackEnabled {
                        HapticManager.shared.playDualSpecialPreheatTick()
                        SoundSynthEngine.shared.playElectricPreheat()
                    }
                } else {
                    startNode.setArcPreheatJitter(false)
                    targetNode.setArcPreheatJitter(false)
                    removePreheatArc()
                }
            } else {
                startNode.setArcPreheatJitter(false)
                removePreheatArc()
            }
            return
        }

        // Crossed 22pt swap threshold: fire crisp Snap detent & immediately execute swap!
        clearDragPreviewState(animated: false)
        didTriggerSwipeFromDrag = true
        touchStartPos = nil

        if let targetPos = validTarget {
            if sensoryFeedbackEnabled {
                HapticManager.shared.playThresholdSnap()
                SoundSynthEngine.shared.playSnap()
            }
            clearSelection(animated: false)
            attemptSwap(from: startPos, to: targetPos)
        } else {
            // Swiped against outer board edge: spring back cleanly.
            tileNodes[startPos.row][startPos.col]?.resetDragTug(animated: true)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        bufferTouchStartPos = nil

        guard !isAnimating, !isInputLocked, TrainerState.shared.paintMode == .off else {
            clearDragPreviewState(animated: true)
            touchStartPos = nil
            didTriggerSwipeFromDrag = false
            return
        }
        defer {
            touchStartPos = nil
            didTriggerSwipeFromDrag = false
        }

        guard !didTriggerSwipeFromDrag, let tappedPos = touchStartPos else { return }
        let wasDraggingPreview = (dragPreviewTargetPos != nil || didFireHalfwayChargeTick)
        clearDragPreviewState(animated: true)
        lastInteractionTime = lastSceneTime

        // If user dragged meaningfully without crossing threshold, treat release as cancel spring-back.
        if wasDraggingPreview {
            return
        }

        if let currentSelected = selectedPos {
            if currentSelected == tappedPos {
                // Tapping the already-selected tile deselects it with elastic bounce.
                clearSelection(animated: true)
            } else if currentSelected.isAdjacent(to: tappedPos) {
                // Tapping an adjacent tile immediately triggers swap.
                clearSelection(animated: false)
                attemptSwap(from: currentSelected, to: tappedPos)
            } else {
                // Switch selection to the newly tapped tile.
                clearSelection(animated: true)
                selectedPos = tappedPos
                tileNodes[tappedPos.row][tappedPos.col]?.setSelected(true, animated: true)
            }
        } else {
            selectedPos = tappedPos
            tileNodes[tappedPos.row][tappedPos.col]?.setSelected(true, animated: true)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        bufferTouchStartPos = nil
        clearDragPreviewState(animated: !isAnimating)
        touchStartPos = nil
        didTriggerSwipeFromDrag = false
    }

    private func adjacentGridPos(from startPos: GridPos, dx: CGFloat, dy: CGFloat) -> GridPos {
        if abs(dx) >= abs(dy) {
            return GridPos(row: startPos.row, col: startPos.col + (dx > 0 ? 1 : -1))
        } else {
            // SpriteKit y increases upward, while row 0 is top -> dy > 0 means row - 1.
            return GridPos(row: startPos.row + (dy > 0 ? -1 : 1), col: startPos.col)
        }
    }

    private func clearDragPreviewState(animated: Bool) {
        if let startPos = touchStartPos, startPos.isValid(rows: board.rows, cols: board.cols) {
            tileNodes[startPos.row][startPos.col]?.resetDragTug(animated: animated)
        }
        if let targetPos = dragPreviewTargetPos, targetPos.isValid(rows: board.rows, cols: board.cols) {
            tileNodes[targetPos.row][targetPos.col]?.resetDragTug(animated: animated)
        }
        dragPreviewTargetPos = nil
        didFireHalfwayChargeTick = false
        removePreheatArc()
    }

    private func updatePreheatArc(from start: CGPoint, to end: CGPoint) {
        let path = CGMutablePath()
        path.move(to: start)

        let segments = 5
        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = max(1.0, hypot(dx, dy))
        let nx = -dy / len
        let ny = dx / len

        for i in 1..<segments {
            let t = CGFloat(i) / CGFloat(segments)
            let jitter = CGFloat.random(in: -6.5...6.5)
            let px = start.x + dx * t + nx * jitter
            let py = start.y + dy * t + ny * jitter
            path.addLine(to: CGPoint(x: px, y: py))
        }
        path.addLine(to: end)

        if let existing = preheatArcNode {
            existing.path = path
            existing.strokeColor = Bool.random()
                ? UIColor(red: 1.0, green: 0.98, blue: 0.88, alpha: 0.98)
                : UIColor(red: 0.98, green: 0.82, blue: 0.36, alpha: 0.95)
            existing.lineWidth = CGFloat.random(in: 1.8...3.0)
        } else {
            let arc = SKShapeNode(path: path)
            arc.strokeColor = UIColor(red: 1.0, green: 0.96, blue: 0.78, alpha: 0.98)
            arc.lineWidth = 2.4
            arc.glowWidth = 4.5
            arc.blendMode = .add
            arc.zPosition = 78
            vfxLayer.addChild(arc)
            preheatArcNode = arc
        }
    }

    private func removePreheatArc() {
        preheatArcNode?.removeFromParent()
        preheatArcNode = nil
    }

    private func clearSelection(animated: Bool = true) {
        if let prev = selectedPos, prev.isValid(rows: board.rows, cols: board.cols) {
            tileNodes[prev.row][prev.col]?.setSelected(false, animated: animated)
        }
        selectedPos = nil
    }

    // MARK: - Swap Execution & Multi-Wave Choreography

    private func attemptSwap(from: GridPos, to: GridPos) {
        guard !isAnimating,
              let nodeA = tileNodes[from.row][from.col],
              let nodeB = tileNodes[to.row][to.col] else { return }

        isAnimating = true
        clearHint()
        lastInteractionTime = lastSceneTime

        let pointA = point(for: from)
        let pointB = point(for: to)

        board.activeColorCount = TrainerState.shared.threeColorFrenzy ? 3 : TileColor.allCases.count
        let result = board.performSwap(
            from: from,
            to: to,
            autoShuffleOnDeadlock: true,
            allowForcedFreeSwap: TrainerState.shared.forceFreeMove
        )

        if !result.isValid {
            notifyInvalidSwap(from: from, to: to)
            nodeA.zPosition = 32
            nodeB.zPosition = 28
            nodeA.playInvalidBounce(toward: pointB, origin: pointA) { [weak self] in
                nodeA.zPosition = 20
                nodeB.zPosition = 20
                self?.isAnimating = false
                self?.lastInteractionTime = self?.lastSceneTime ?? 0
                self?.consumeBufferedMoveIfReady(allowExecution: true)
            }
            nodeB.playInvalidBounce(toward: pointA, origin: pointB)
            return
        }

        // Commit node swap positions in tracking grid
        tileNodes[from.row][from.col] = nodeB
        tileNodes[to.row][to.col] = nodeA
        nodeA.gridPos = to
        nodeB.gridPos = from

        nodeA.zPosition = 34
        nodeB.zPosition = 26

        if result.isForcedFreeMove {
            // Forced free swap: silky swap without deducting a move or triggering waves.
            if sensoryFeedbackEnabled {
                HapticManager.shared.playValidSwap()
                SoundSynthEngine.shared.playSwap()
            }
            callbacks.onForcedFreeSwap?(from, to)

            nodeB.playSwapOvershoot(to: pointA, duration: 0.14)
            nodeA.playSwapOvershoot(to: pointB, duration: 0.14) { [weak self] in
                guard let self = self else { return }
                nodeA.zPosition = 20
                nodeB.zPosition = 20
                self.isAnimating = false
                self.lastInteractionTime = self.lastSceneTime
                self.consumeBufferedMoveIfReady(allowExecution: true)
            }
            return
        }

        moveCount += 1
        notifySwap(from: from, to: to)

        nodeB.playSwapOvershoot(to: pointA, duration: 0.14)
        nodeA.playSwapOvershoot(to: pointB, duration: 0.14) { [weak self] in
            guard let self = self else { return }
            nodeA.zPosition = 20
            nodeB.zPosition = 20
            self.playWaves(result.waves, index: 0, didAutoShuffle: result.didAutoShuffle)
        }
    }

    private func isBulletTimeEligible(_ detonations: [DetonationEvent]) -> Bool {
        for event in detonations {
            switch event.kind {
            case .hyperNova,
                 .comboStripedStriped,
                 .comboStripedBomb,
                 .comboBombBomb,
                 .comboMagicStriped,
                 .comboMagicBomb,
                 .comboMagicMagic:
                return true
            case .stripedH, .stripedV, .bomb, .magicCore:
                continue
            }
        }
        return false
    }

    /// Briefly slows board physics to 0.45x for 0.22s real time on dual-special combos or Hyper Nova,
    /// then smoothly ramps back to 1.0x. Always scheduled on root `self` (speed = 1.0).
    private func triggerBulletTime() {
        let bulletKey = "noir.scene.bulletTime"
        removeAction(forKey: bulletKey)
        boardShakeNode.speed = 0.45

        let hold = SKAction.wait(forDuration: 0.22)
        let ramp = SKAction.customAction(withDuration: 0.06) { [weak self] _, elapsed in
            let progress = min(1.0, max(0.0, elapsed / 0.06))
            self?.boardShakeNode.speed = 0.45 + 0.55 * progress
        }
        let restore = SKAction.run { [weak self] in
            self?.boardShakeNode.speed = 1.0
        }
        run(SKAction.sequence([hold, ramp, restore]), withKey: bulletKey)
    }

    private func playWaves(_ waves: [ResolutionWave], index: Int, didAutoShuffle: Bool) {
        guard index < waves.count else {
            finishTurn(didAutoShuffle: didAutoShuffle)
            return
        }

        let wave = waves[index]
        notifyComboChanged(wave.comboIndex)
        callbacks.onWaveResolved?(wave)

        let needsImpactHitstop = !wave.detonations.isEmpty || wave.comboIndex >= 3
        let needsBulletTime = isBulletTimeEligible(wave.detonations)

        let executeWaveBurst = { [weak self] in
            guard let self = self else { return }

            if needsBulletTime {
                self.triggerBulletTime()
            }

            if wave.comboIndex >= 2 {
                self.spawnFloatingComboText(comboIndex: wave.comboIndex)
            }

            // 1. Trigger micro screen shake, detonation VFX, and millisecond-locked wave haptics/audio
            if !wave.detonations.isEmpty {
                let shakeAmp = self.shakeAmplitude(for: wave.detonations, comboIndex: wave.comboIndex)
                self.playScreenShake(amplitude: shakeAmp)

                if self.sensoryFeedbackEnabled, let dominant = self.dominantDetonationKind(in: wave.detonations) {
                    HapticManager.shared.playDetonation(dominant)
                    SoundSynthEngine.shared.playDetonation(dominant)
                    if wave.comboIndex >= 2 {
                        SoundSynthEngine.shared.playComboPop(comboIndex: wave.comboIndex)
                    }
                }

                for detonation in wave.detonations {
                    self.notifySpecialDetonated(detonation)
                    self.playDetonationVFX(detonation)
                }
            } else {
                if wave.comboIndex >= 3 {
                    self.playScreenShake(amplitude: 3.0)
                }
                if self.sensoryFeedbackEnabled && !wave.clearedPositions.isEmpty {
                    HapticManager.shared.playMatchClearWave(
                        tileCount: wave.clearedPositions.count,
                        comboIndex: wave.comboIndex
                    )
                    SoundSynthEngine.shared.playComboPop(comboIndex: wave.comboIndex)
                }
            }

            // Build Magnetic Fusion map: participating match cells fly into their newly forged special anchor
            var fusionSourceToAnchor: [GridPos: GridPos] = [:]
            var spawnAnchorSet: Set<GridPos> = []
            for spawn in wave.spawnedSpecials {
                spawnAnchorSet.insert(spawn.position)
                for src in spawn.sourcePositions {
                    fusionSourceToAnchor[src] = spawn.position
                }
            }
            let hasMagneticFusion = !fusionSourceToAnchor.isEmpty
            if hasMagneticFusion && self.sensoryFeedbackEnabled {
                HapticManager.shared.playMagneticFusion()
                SoundSynthEngine.shared.playMagneticFusion()
            }

            // 2. Clear matched/blasted tiles: Magnetic Fusion convergence OR 50ms Inhale-Pop + Jelly Droplets + Glass Glow
            let isHeavyWave = !wave.detonations.isEmpty
            for pos in wave.clearedPositions {
                self.notifyTileCleared(pos, comboIndex: wave.comboIndex)
                if let node = self.tileNodes[pos.row][pos.col] {
                    self.tileNodes[pos.row][pos.col] = nil
                    self.tileNodesByID[node.tileID] = nil
                    let center = self.point(for: pos)
                    let tileColor = node.tileColor

                    if let anchorPos = fusionSourceToAnchor[pos] {
                        let anchorPt = self.point(for: anchorPos)
                        self.spawnGlassCellGlow(at: center, color: tileColor)
                        self.spawnFusionTrailGhost(from: center, to: anchorPt, color: tileColor)
                        node.playMagneticConverge(to: anchorPt) {}
                    } else if spawnAnchorSet.contains(pos) {
                        self.spawnGlassCellGlow(at: center, color: tileColor)
                        node.playClearPop {}
                    } else {
                        node.playInhalePopClear { [weak self] in
                            self?.spawnJellyDroplets(at: center, color: tileColor, count: isHeavyWave ? 7 : 6)
                            self?.spawnGlassCellGlow(at: center, color: tileColor)
                            if isHeavyWave {
                                self?.spawnGeometricBurst(at: center, count: 5, heavy: true)
                            }
                        }
                    }
                }
            }

            // 2b. Neighbor Shockwave Ripple on surviving jellies 1–2 cells away from blast/clear zone
            self.applyNeighborShockwaveRipple(clearedPositions: wave.clearedPositions, isHeavy: isHeavyWave)

            // 3. Apply gold-foil damage visually
            for foilEvent in wave.damagedFoils {
                self.notifyFoilDamaged(foilEvent)
                self.applyVisualFoilDamage(foilEvent)
            }

            // 4. Forge newly created specials at match anchors (magnetic fusion waits 0.105s for impact arrival)
            for spawn in wave.spawnedSpecials {
                let node = TileNode(tile: spawn.tile, gridPos: spawn.position, tileSize: self.tileSize)
                let anchorPt = self.point(for: spawn.position)
                node.position = anchorPt
                node.zPosition = 24
                self.tilesLayer.addChild(node)
                self.tileNodes[spawn.position.row][spawn.position.col] = node
                self.tileNodesByID[spawn.tile.id] = node

                if !spawn.sourcePositions.isEmpty {
                    node.alpha = 0.0
                    node.run(SKAction.sequence([
                        SKAction.wait(forDuration: 0.105),
                        SKAction.run { [weak self, weak node] in
                            node?.alpha = 1.0
                            node?.playMagneticFusionBirth()
                            self?.spawnForgeGlow(at: anchorPt)
                        }
                    ]))
                } else {
                    node.playSpecialForgePop()
                    self.spawnForgeGlow(at: anchorPt)
                }
            }

            self.notifyBoardStateUpdated()

            // 5. After clear/fusion/bullet-time beat, launch Domino Wave Gravity + Refill
            let clearBeat: TimeInterval
            if needsBulletTime {
                clearBeat = 0.29
            } else if hasMagneticFusion {
                clearBeat = 0.22
            } else {
                clearBeat = wave.detonations.isEmpty ? 0.14 : 0.21
            }

            self.run(SKAction.sequence([
                SKAction.wait(forDuration: clearBeat),
                SKAction.run { [weak self] in
                    self?.playGravityAndRefill(for: wave) {
                        self?.playWaves(waves, index: index + 1, didAutoShuffle: didAutoShuffle)
                    }
                }
            ]))
        }

        if needsImpactHitstop {
            // 28ms crisp Hitstop impact freeze before unleashing detonation burst
            boardShakeNode.speed = 0.0
            run(SKAction.sequence([
                SKAction.wait(forDuration: 0.028),
                SKAction.run { [weak self] in
                    self?.boardShakeNode.speed = 1.0
                    executeWaveBurst()
                }
            ]))
        } else {
            executeWaveBurst()
        }
    }

    private func playGravityAndRefill(for wave: ResolutionWave, completion: @escaping () -> Void) {
        var maxFinishTime: TimeInterval = 0.0
        var minTouchdownTime: TimeInterval = .greatestFiniteMagnitude

        // Unified falling entries so each column drops in true 22ms bottom-to-top Domino Wave order
        struct FallingEntry {
            let node: TileNode
            let to: GridPos
            let distanceRows: Int
        }

        var entriesByCol: [Int: [FallingEntry]] = [:]

        // Detach all moving nodes first so column writes never collide
        for move in wave.fallMoves {
            if let node = tileNodesByID[move.tileID] {
                if tileNodes[move.from.row][move.from.col]?.tileID == move.tileID {
                    tileNodes[move.from.row][move.from.col] = nil
                }
                tileNodes[move.to.row][move.to.col] = node
                node.gridPos = move.to
                node.zPosition = 20

                let distanceRows = max(1, move.to.row - move.from.row)
                entriesByCol[move.to.col, default: []].append(
                    FallingEntry(node: node, to: move.to, distanceRows: distanceRows)
                )
            }
        }

        // Spawn newly refilled tiles above top edge & append into same column domino queue
        for spawn in wave.newTiles {
            let node = TileNode(tile: spawn.tile, gridPos: spawn.to, tileSize: tileSize)
            node.position = point(forRow: spawn.spawnRow, col: spawn.to.col)
            node.zPosition = 20
            tilesLayer.addChild(node)
            tileNodes[spawn.to.row][spawn.to.col] = node
            tileNodesByID[spawn.tile.id] = node

            let distanceRows = max(1, spawn.to.row - spawn.spawnRow)
            entriesByCol[spawn.to.col, default: []].append(
                FallingEntry(node: node, to: spawn.to, distanceRows: distanceRows)
            )
        }

        var landedCount = 0
        for (col, entries) in entriesByCol {
            // Bottom-most destination row falls first (domino wave staggered 22ms bottom-to-top)
            let sorted = entries.sorted { $0.to.row > $1.to.row }
            for (rankInCol, entry) in sorted.enumerated() {
                landedCount += 1
                let dropDuration = 0.082 + sqrt(Double(entry.distanceRows)) * 0.070
                let dominoDelay = Double(rankInCol) * 0.022 + Double(col) * 0.006
                let destination = point(for: entry.to)
                let targetPos = entry.to

                let fall = SKAction.move(to: destination, duration: dropDuration)
                fall.timingMode = .easeIn

                let sequence = SKAction.sequence([
                    SKAction.wait(forDuration: dominoDelay),
                    fall,
                    SKAction.run { [weak self, weak node = entry.node] in
                        node?.playLandingSquash()
                        // Stacking Weight Transfer ("叠罗汉"): compress the tile directly underneath by ~7%
                        if let self = self {
                            let belowRow = targetPos.row + 1
                            if belowRow < self.board.rows,
                               let belowNode = self.tileNodes[belowRow][targetPos.col] {
                                belowNode.playStackedWeightSquash()
                            }
                            if self.sensoryFeedbackEnabled {
                                SoundSynthEngine.shared.playTileLand()
                            }
                        }
                    }
                ])
                entry.node.run(sequence)

                let touchdownAt = dominoDelay + dropDuration
                minTouchdownTime = min(minTouchdownTime, touchdownAt)
                maxFinishTime = max(maxFinishTime, touchdownAt)
            }
        }

        if landedCount == 0 {
            completion()
            return
        }

        // Fire staggered domino wave landing beads precisely when the leading tiles hit bottom
        if sensoryFeedbackEnabled && minTouchdownTime.isFinite {
            let countSnapshot = landedCount
            run(SKAction.sequence([
                SKAction.wait(forDuration: max(0.0, minTouchdownTime)),
                SKAction.run {
                    HapticManager.shared.playWaveLandingBeads(count: countSnapshot)
                }
            ]))
        }

        run(SKAction.sequence([
            SKAction.wait(forDuration: maxFinishTime),
            SKAction.run { [weak self] in
                self?.notifyBatchLanded(landedCount)
            },
            SKAction.wait(forDuration: 0.11),
            SKAction.run(completion)
        ]))
    }

    private func finishTurn(didAutoShuffle: Bool) {
        let finalizeUnlock = { [weak self] in
            guard let self = self else { return }
            self.boardShakeNode.speed = 1.0
            self.reconcileVisualGridWithModel()
            self.isAnimating = false
            self.lastInteractionTime = self.lastSceneTime
            self.notifyBoardStateUpdated()
            self.callbacks.onTurnFinished?()
            self.consumeBufferedMoveIfReady(allowExecution: !didAutoShuffle)
        }

        if didAutoShuffle {
            bufferedMove = nil
            playBoardShuffleAnimation {
                finalizeUnlock()
            }
        } else {
            finalizeUnlock()
        }
    }

    private func consumeBufferedMoveIfReady(allowExecution: Bool) {
        guard let pending = bufferedMove else { return }
        bufferedMove = nil
        guard allowExecution, !isInputLocked, !isAnimating else { return }
        let age = CACurrentMediaTime() - pending.timestamp
        guard age <= preInputBufferWindow else { return }

        clearSelection(animated: false)
        if sensoryFeedbackEnabled {
            HapticManager.shared.playThresholdSnap()
            SoundSynthEngine.shared.playSnap()
        }
        attemptSwap(from: pending.from, to: pending.to)
    }

    private func spawnFloatingComboText(comboIndex: Int) {
        let label = SKLabelNode(fontNamed: "Georgia-Bold")
        label.text = isFeverActive ? "COMBO ×\(comboIndex) · 2×" : "COMBO ×\(comboIndex)"
        label.fontSize = comboIndex >= 4 ? 26.0 : 21.0
        label.fontColor = UIColor(red: 0.98, green: 0.89, blue: 0.62, alpha: 1.0)
        label.position = CGPoint(x: boardRect.midX, y: boardRect.midY + tileSize * 0.75)
        label.zPosition = 85
        label.alpha = 0.0
        label.setScale(0.65)
        vfxLayer.addChild(label)

        let popIn = SKAction.group([
            SKAction.fadeAlpha(to: 1.0, duration: 0.10),
            SKAction.scale(to: 1.12, duration: 0.12)
        ])
        popIn.timingMode = .easeOut

        let settle = SKAction.scale(to: 1.0, duration: 0.10)
        let driftUp = SKAction.moveBy(x: 0, y: 26.0, duration: 0.56)
        driftUp.timingMode = .easeOut
        let fadeOut = SKAction.sequence([
            SKAction.wait(forDuration: 0.24),
            SKAction.fadeAlpha(to: 0.0, duration: 0.32)
        ])

        label.run(SKAction.sequence([
            popIn,
            settle,
            SKAction.group([driftUp, fadeOut]),
            SKAction.removeFromParent()
        ]))
    }

    private func playBoardShuffleAnimation(completion: @escaping () -> Void) {
        notifyBoardShuffled()

        for r in 0..<board.rows {
            for c in 0..<board.cols {
                let pos = GridPos(row: r, col: c)
                guard let tile = board.tile(at: pos),
                      let node = tileNodes[r][c] else { continue }
                let delay = Double(r + c) * 0.012
                let shrink = SKAction.scale(to: 0.25, duration: 0.13)
                shrink.timingMode = .easeIn
                let swapTex = SKAction.run {
                    node.updateAppearance(color: tile.color, special: tile.special)
                }
                let expand = SKAction.scale(to: 1.08, duration: 0.13)
                expand.timingMode = .easeOut
                let settle = SKAction.scale(to: 1.0, duration: 0.08)
                node.bodyNode.run(SKAction.sequence([SKAction.wait(forDuration: delay), shrink, swapTex, expand, settle]))
            }
        }

        run(SKAction.sequence([
            SKAction.wait(forDuration: 0.56),
            SKAction.run(completion)
        ]))
    }

    /// Defensive reconciliation ensuring visual sprites always match `BoardModel` 1-to-1 after cascades.
    private func reconcileVisualGridWithModel() {
        var needsRebuild = false
        for r in 0..<board.rows {
            for c in 0..<board.cols {
                let pos = GridPos(row: r, col: c)
                let modelTile = board.tile(at: pos)
                let node = tileNodes[r][c]
                if modelTile?.id != node?.tileID
                    || modelTile?.color != node?.tileColor
                    || modelTile?.special != node?.specialType {
                    needsRebuild = true
                    break
                }
            }
            if needsRebuild { break }
        }
        if needsRebuild {
            buildAllCellAndTileNodes()
        }
    }

    // MARK: - Translucent Jelly & Prismatic VFX

    private func shakeAmplitude(for detonations: [DetonationEvent], comboIndex: Int) -> CGFloat {
        var amp: CGFloat = comboIndex >= 3 ? 3.2 : 2.6
        for event in detonations {
            switch event.kind {
            case .hyperNova:
                amp = max(amp, 8.6)
            case .comboMagicMagic:
                amp = max(amp, 7.2)
            case .comboBombBomb, .comboStripedBomb, .comboMagicBomb, .comboMagicStriped:
                amp = max(amp, 5.8)
            case .bomb, .comboStripedStriped, .magicCore:
                amp = max(amp, 4.4)
            case .stripedH, .stripedV:
                amp = max(amp, 3.4)
            }
        }
        return amp
    }

    private func playScreenShake(amplitude: CGFloat) {
        let offsets: [CGPoint] = [
            CGPoint(x: amplitude, y: -amplitude * 0.65),
            CGPoint(x: -amplitude * 0.85, y: amplitude * 0.55),
            CGPoint(x: amplitude * 0.52, y: amplitude * 0.35),
            CGPoint(x: -amplitude * 0.28, y: -amplitude * 0.22),
            .zero
        ]
        let actions = offsets.map { offset -> SKAction in
            let move = SKAction.move(to: offset, duration: 0.034)
            move.timingMode = .easeInEaseOut
            return move
        }
        boardShakeNode.run(SKAction.sequence(actions))
    }

    private func playDetonationVFX(_ event: DetonationEvent) {
        let centerPt = point(for: event.center)

        switch event.kind {
        case .stripedH:
            spawnLaserBeam(horizontal: true, row: event.center.row, col: event.center.col, thicknessMultiplier: 1.0)

        case .stripedV:
            spawnLaserBeam(horizontal: false, row: event.center.row, col: event.center.col, thicknessMultiplier: 1.0)

        case .bomb:
            spawnShockwaveRing(at: centerPt, maxRadius: tileSize * 1.9, lineWidth: 3.2)
            spawnGeometricBurst(at: centerPt, count: 14, heavy: true)

        case .magicCore:
            spawnRainbowShockwave(at: centerPt, maxRadius: tileSize * 1.6)
            for targetPos in event.affectedPositions where targetPos != event.center {
                spawnEnergyArc(from: centerPt, to: point(for: targetPos))
            }

        case .comboStripedStriped:
            spawnLaserBeam(horizontal: true, row: event.center.row, col: event.center.col, thicknessMultiplier: 1.25)
            spawnLaserBeam(horizontal: false, row: event.center.row, col: event.center.col, thicknessMultiplier: 1.25)
            spawnShockwaveRing(at: centerPt, maxRadius: tileSize * 1.6, lineWidth: 3.0)

        case .comboStripedBomb:
            let rStart = max(0, event.center.row - 1)
            let rEnd = min(board.rows - 1, event.center.row + 1)
            let cStart = max(0, event.center.col - 1)
            let cEnd = min(board.cols - 1, event.center.col + 1)
            for r in rStart...rEnd {
                spawnLaserBeam(horizontal: true, row: r, col: event.center.col, thicknessMultiplier: 1.15)
            }
            for c in cStart...cEnd {
                spawnLaserBeam(horizontal: false, row: event.center.row, col: c, thicknessMultiplier: 1.15)
            }
            spawnShockwaveRing(at: centerPt, maxRadius: tileSize * 2.4, lineWidth: 4.0)

        case .comboBombBomb:
            spawnShockwaveRing(at: centerPt, maxRadius: tileSize * 3.1, lineWidth: 4.5)
            spawnGeometricBurst(at: centerPt, count: 24, heavy: true)

        case .comboMagicStriped(_, let transformed), .comboMagicBomb(_, let transformed):
            spawnRainbowShockwave(at: centerPt, maxRadius: tileSize * 2.1)
            for targetPos in transformed {
                spawnEnergyArc(from: centerPt, to: point(for: targetPos))
            }

        case .comboMagicMagic:
            spawnRainbowShockwave(at: centerPt, maxRadius: boardRect.width * 0.95)
            spawnShockwaveRing(at: centerPt, maxRadius: boardRect.width * 0.65, lineWidth: 3.5)
            spawnPrismaticBurst(at: centerPt, count: 34)

        case .hyperNova:
            // Full-screen rainbow prism nuclear shockwave
            spawnRainbowShockwave(at: centerPt, maxRadius: boardRect.width * 1.18)
            spawnShockwaveRing(at: centerPt, maxRadius: boardRect.width * 0.96, lineWidth: 6.0)
            spawnPrismaticBurst(at: centerPt, count: 44)
        }
    }

    private func spawnRainbowShockwave(at center: CGPoint, maxRadius: CGFloat) {
        let palette: [UIColor] = [
            UIColor.white,
            UIColor(red: 1.00, green: 0.23, blue: 0.42, alpha: 0.96),
            UIColor(red: 1.00, green: 0.71, blue: 0.13, alpha: 0.96),
            UIColor(red: 0.16, green: 0.90, blue: 0.61, alpha: 0.96),
            UIColor(red: 0.18, green: 0.77, blue: 1.00, alpha: 0.96),
            UIColor(red: 0.74, green: 0.42, blue: 1.00, alpha: 0.96)
        ]

        let baseRadius: CGFloat = 18.0
        for (idx, hue) in palette.enumerated() {
            let ring = SKShapeNode(circleOfRadius: baseRadius)
            ring.position = center
            ring.fillColor = .clear
            ring.strokeColor = hue
            ring.lineWidth = idx == 0 ? 5.5 : 3.4
            ring.glowWidth = 4.5
            ring.blendMode = .add
            ring.alpha = 0.0
            ring.zPosition = 74 - CGFloat(idx)
            vfxLayer.addChild(ring)

            let delay = Double(idx) * 0.026
            let targetScale = (maxRadius * (1.0 - CGFloat(idx) * 0.05)) / baseRadius
            let expand = SKAction.scale(to: targetScale, duration: 0.34)
            expand.timingMode = .easeOut
            let fade = SKAction.sequence([
                SKAction.fadeAlpha(to: 1.0, duration: 0.04),
                SKAction.fadeAlpha(to: 0.0, duration: 0.30)
            ])
            ring.run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.group([expand, fade]),
                SKAction.removeFromParent()
            ]))
        }
    }

    private func spawnPrismaticBurst(at center: CGPoint, count: Int) {
        let rainbow = TextureFactory.shared.rainbowSparkTextures
        guard !rainbow.isEmpty else { return }
        for i in 0..<count {
            let tex = rainbow[i % rainbow.count]
            let shard = SKSpriteNode(texture: tex)
            shard.setScale(CGFloat.random(in: 0.75...1.45))
            shard.position = center
            shard.zPosition = 76
            shard.blendMode = .add
            vfxLayer.addChild(shard)

            let angle = CGFloat.random(in: 0..<(CGFloat.pi * 2.0))
            let dist = CGFloat.random(in: 45.0...(boardRect.width * 0.56))
            let duration = TimeInterval.random(in: 0.34...0.56)

            let move = SKAction.moveBy(x: cos(angle) * dist, y: sin(angle) * dist, duration: duration)
            move.timingMode = .easeOut
            let spin = SKAction.rotate(byAngle: CGFloat.random(in: -6.0...6.0), duration: duration)
            let fade = SKAction.group([
                SKAction.scale(to: 0.08, duration: duration),
                SKAction.fadeAlpha(to: 0.0, duration: duration)
            ])
            fade.timingMode = .easeIn
            shard.run(SKAction.sequence([SKAction.group([move, spin, fade]), SKAction.removeFromParent()]))
        }
    }

    /// High-luminance gold & ivory laser beam slicing across an entire row or column.
    private func spawnLaserBeam(
        horizontal: Bool,
        row: Int,
        col: Int,
        thicknessMultiplier: CGFloat
    ) {
        let beamLength = (horizontal ? boardRect.width : boardRect.height) + 12.0
        let outerThick = tileSize * 0.52 * thicknessMultiplier
        let coreThick = tileSize * 0.14 * thicknessMultiplier

        let beamCenter: CGPoint
        if horizontal {
            beamCenter = CGPoint(x: boardRect.midX, y: point(forRow: row, col: 0).y)
        } else {
            beamCenter = CGPoint(x: point(forRow: 0, col: col).x, y: boardRect.midY)
        }

        let container = SKNode()
        container.position = beamCenter
        container.zPosition = 70

        let outerSize = horizontal
            ? CGSize(width: beamLength, height: outerThick)
            : CGSize(width: outerThick, height: beamLength)
        let coreSize = horizontal
            ? CGSize(width: beamLength, height: coreThick)
            : CGSize(width: coreThick, height: beamLength)

        let goldGlow = SKSpriteNode(
            color: UIColor(red: 0.90, green: 0.74, blue: 0.30, alpha: 0.85),
            size: outerSize
        )
        goldGlow.blendMode = .add
        container.addChild(goldGlow)

        let whiteCore = SKSpriteNode(
            color: UIColor(red: 1.0, green: 0.99, blue: 0.94, alpha: 1.0),
            size: coreSize
        )
        whiteCore.blendMode = .add
        container.addChild(whiteCore)

        vfxLayer.addChild(container)

        if horizontal {
            container.yScale = 0.25
            let expand = SKAction.scaleY(to: 1.15, duration: 0.045)
            expand.timingMode = .easeOut
            let collapse = SKAction.group([
                SKAction.scaleY(to: 0.02, duration: 0.19),
                SKAction.fadeAlpha(to: 0.0, duration: 0.19)
            ])
            collapse.timingMode = .easeIn
            container.run(SKAction.sequence([expand, collapse, SKAction.removeFromParent()]))
        } else {
            container.xScale = 0.25
            let expand = SKAction.scaleX(to: 1.15, duration: 0.045)
            expand.timingMode = .easeOut
            let collapse = SKAction.group([
                SKAction.scaleX(to: 0.02, duration: 0.19),
                SKAction.fadeAlpha(to: 0.0, duration: 0.19)
            ])
            collapse.timingMode = .easeIn
            container.run(SKAction.sequence([expand, collapse, SKAction.removeFromParent()]))
        }
    }

    private func spawnShockwaveRing(at center: CGPoint, maxRadius: CGFloat, lineWidth: CGFloat) {
        let baseRadius: CGFloat = 16.0
        let ring = SKShapeNode(circleOfRadius: baseRadius)
        ring.position = center
        ring.fillColor = .clear
        ring.strokeColor = UIColor(red: 0.98, green: 0.89, blue: 0.62, alpha: 0.95)
        ring.lineWidth = lineWidth
        ring.glowWidth = 3.5
        ring.blendMode = .add
        ring.zPosition = 68
        vfxLayer.addChild(ring)

        let targetScale = maxRadius / baseRadius
        let expand = SKAction.scale(to: targetScale, duration: 0.26)
        expand.timingMode = .easeOut
        let fade = SKAction.fadeAlpha(to: 0.0, duration: 0.26)
        fade.timingMode = .easeIn
        ring.run(SKAction.sequence([SKAction.group([expand, fade]), SKAction.removeFromParent()]))
    }

    private func spawnEnergyArc(from start: CGPoint, to end: CGPoint) {
        let path = CGMutablePath()
        path.move(to: start)
        let mid = CGPoint(
            x: (start.x + end.x) * 0.5 + CGFloat.random(in: -10...10),
            y: (start.y + end.y) * 0.5 + CGFloat.random(in: -10...10)
        )
        path.addQuadCurve(to: end, control: mid)

        let arc = SKShapeNode(path: path)
        arc.strokeColor = UIColor(red: 1.0, green: 0.94, blue: 0.72, alpha: 0.95)
        arc.lineWidth = 2.2
        arc.glowWidth = 3.0
        arc.blendMode = .add
        arc.zPosition = 72
        vfxLayer.addChild(arc)

        arc.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.07),
            SKAction.fadeAlpha(to: 0.0, duration: 0.16),
            SKAction.removeFromParent()
        ]))
    }

    private func spawnForgeGlow(at center: CGPoint) {
        let glow = SKSpriteNode(texture: TextureFactory.shared.softGlowTexture)
        glow.position = center
        glow.size = CGSize(width: tileSize * 0.9, height: tileSize * 0.9)
        glow.blendMode = .add
        glow.alpha = 0.95
        glow.zPosition = 64
        vfxLayer.addChild(glow)

        let expand = SKAction.scale(to: 2.1, duration: 0.24)
        expand.timingMode = .easeOut
        let fade = SKAction.fadeAlpha(to: 0.0, duration: 0.24)
        glow.run(SKAction.sequence([SKAction.group([expand, fade]), SKAction.removeFromParent()]))
    }

    private func spawnGeometricBurst(at center: CGPoint, count: Int, heavy: Bool) {
        let factory = TextureFactory.shared
        for i in 0..<count {
            let texture: SKTexture
            if i % 3 == 0 {
                texture = factory.sparkDiamondGoldTexture
            } else if i % 3 == 1 {
                texture = factory.sparkDiamondWhiteTexture
            } else {
                texture = factory.sparkBarGoldTexture
            }

            let shard = SKSpriteNode(texture: texture)
            let baseScale: CGFloat = heavy ? CGFloat.random(in: 0.65...1.15) : CGFloat.random(in: 0.45...0.85)
            shard.setScale(baseScale)
            shard.position = center
            shard.zPosition = 66
            shard.blendMode = .add
            vfxLayer.addChild(shard)

            let angle = CGFloat.random(in: 0..<(CGFloat.pi * 2.0))
            let distance = CGFloat.random(in: (heavy ? 24.0 : 14.0)...(heavy ? 68.0 : 40.0))
            let dx = cos(angle) * distance
            let dy = sin(angle) * distance - CGFloat.random(in: 4.0...16.0)
            let duration = TimeInterval.random(in: 0.26...0.42)

            let move = SKAction.moveBy(x: dx, y: dy, duration: duration)
            move.timingMode = .easeOut
            let spin = SKAction.rotate(byAngle: CGFloat.random(in: -4.5...4.5), duration: duration)
            let shrinkFade = SKAction.group([
                SKAction.scale(to: 0.08, duration: duration),
                SKAction.fadeAlpha(to: 0.0, duration: duration)
            ])
            shrinkFade.timingMode = .easeIn

            shard.run(SKAction.sequence([
                SKAction.group([move, spin, shrinkFade]),
                SKAction.removeFromParent()
            ]))
        }
    }

    /// Bursts 5–7 glossy translucent same-color jelly droplets arcing outward and falling with gravity.
    private func spawnJellyDroplets(at center: CGPoint, color: TileColor, count: Int) {
        let clampedCount = min(max(count, 5), 7)
        let dropletTexture = TextureFactory.shared.jellyDropletTexture(for: color)

        for _ in 0..<clampedCount {
            let droplet = SKSpriteNode(texture: dropletTexture)
            let startScale = CGFloat.random(in: 0.65...1.12)
            droplet.setScale(startScale)
            droplet.position = CGPoint(
                x: center.x + CGFloat.random(in: -5...5),
                y: center.y + CGFloat.random(in: -5...5)
            )
            droplet.zPosition = 68
            droplet.alpha = 0.96
            vfxLayer.addChild(droplet)

            let startPos = droplet.position
            let angle = CGFloat.random(in: 0..<(CGFloat.pi * 2.0))
            let speed = CGFloat.random(in: 64.0...132.0)
            let vx = cos(angle) * speed
            let vy = sin(angle) * speed * 0.85 + CGFloat.random(in: 24.0...58.0)
            let gravity: CGFloat = 460.0
            let duration = TimeInterval.random(in: 0.30...0.42)

            let arcMotion = SKAction.customAction(withDuration: duration) { node, elapsed in
                let t = elapsed
                node.position = CGPoint(
                    x: startPos.x + vx * t,
                    y: startPos.y + vy * t - 0.5 * gravity * t * t
                )
            }
            let fadeShrink = SKAction.group([
                SKAction.scale(to: startScale * 0.22, duration: duration),
                SKAction.sequence([
                    SKAction.wait(forDuration: duration * 0.45),
                    SKAction.fadeAlpha(to: 0.0, duration: duration * 0.55)
                ])
            ])
            droplet.run(SKAction.sequence([
                SKAction.group([arcMotion, fadeShrink]),
                SKAction.removeFromParent()
            ]))
        }
    }

    /// Lights up the smoked dark-glass well beneath a cleared jelly with matching translucent color glow (0.35s fade).
    private func spawnGlassCellGlow(at center: CGPoint, color: TileColor) {
        let factory = TextureFactory.shared
        let glow = SKSpriteNode(texture: factory.cellJuiceGlowTexture)
        glow.size = CGSize(width: tileSize * 0.94, height: tileSize * 0.94)
        glow.position = center
        glow.color = factory.jellyTintColor(for: color)
        glow.colorBlendFactor = 1.0
        glow.blendMode = .add
        glow.alpha = 0.76
        glow.zPosition = 3
        foilLayer.addChild(glow)

        let pulseIn = SKAction.scale(to: 1.04, duration: 0.05)
        pulseIn.timingMode = .easeOut
        let fadeOut = SKAction.group([
            SKAction.scale(to: 0.92, duration: 0.35),
            SKAction.fadeAlpha(to: 0.0, duration: 0.35)
        ])
        fadeOut.timingMode = .easeOut
        glow.run(SKAction.sequence([pulseIn, fadeOut, SKAction.removeFromParent()]))
    }

    /// Soft luminous trailing echoes following tiles during 0.11s Magnetic Fusion convergence.
    private func spawnFusionTrailGhost(from start: CGPoint, to end: CGPoint, color: TileColor) {
        let factory = TextureFactory.shared
        let tint = factory.jellyTintColor(for: color)

        for idx in 0..<2 {
            let ghost = SKSpriteNode(texture: factory.softGlowTexture)
            ghost.size = CGSize(width: tileSize * 0.72, height: tileSize * 0.72)
            ghost.position = start
            ghost.color = tint
            ghost.colorBlendFactor = 0.85
            ghost.blendMode = .add
            ghost.alpha = idx == 0 ? 0.65 : 0.42
            ghost.zPosition = 63
            vfxLayer.addChild(ghost)

            let delay = Double(idx) * 0.025
            let fly = SKAction.move(to: end, duration: 0.11)
            fly.timingMode = .easeIn
            let fade = SKAction.group([
                SKAction.scale(to: 0.25, duration: 0.11),
                SKAction.fadeAlpha(to: 0.0, duration: 0.11)
            ])
            ghost.run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.group([fly, fade]),
                SKAction.removeFromParent()
            ]))
        }
    }

    /// Pushes surviving jellies within 1–2 Chebyshev cells radially outward on `bodyNode` with damped tilt sway.
    private func applyNeighborShockwaveRipple(clearedPositions: [GridPos], isHeavy: Bool) {
        guard !clearedPositions.isEmpty else { return }

        for r in 0..<board.rows {
            for c in 0..<board.cols {
                guard let node = tileNodes[r][c] else { continue }
                var minChebyshev = Int.max
                var nearestCleared: GridPos?

                for cp in clearedPositions {
                    let dist = max(abs(r - cp.row), abs(c - cp.col))
                    if dist > 0 && dist < minChebyshev {
                        minChebyshev = dist
                        nearestCleared = cp
                    }
                }

                guard let sourcePos = nearestCleared, minChebyshev == 1 || minChebyshev == 2 else { continue }
                let baseStrength: CGFloat = (minChebyshev == 1) ? 1.0 : 0.55
                let finalStrength = baseStrength * (isHeavy ? 1.25 : 1.0)
                node.playRipplePush(
                    from: point(for: sourcePos),
                    tileCenter: point(forRow: r, col: c),
                    strength: finalStrength
                )
            }
        }
    }

    private func applyVisualFoilDamage(_ event: FoilDamageEvent) {
        let pos = event.position
        let center = point(for: pos)
        spawnGeometricBurst(at: center, count: 6, heavy: false)

        guard let existing = foilNodes[pos.row][pos.col] else { return }
        if let newTexture = TextureFactory.shared.foilTexture(for: event.newFoil) {
            existing.texture = newTexture
            let pulse = SKAction.sequence([
                SKAction.scale(to: 1.08, duration: 0.06),
                SKAction.scale(to: 1.0, duration: 0.09)
            ])
            existing.run(pulse)
        } else {
            foilNodes[pos.row][pos.col] = nil
            let shatter = SKAction.group([
                SKAction.scale(to: 1.18, duration: 0.14),
                SKAction.fadeAlpha(to: 0.0, duration: 0.14)
            ])
            existing.run(SKAction.sequence([shatter, SKAction.removeFromParent()]))
        }
    }

    // MARK: - Event Dispatchers & Sensory Sync

    private func dominantDetonationKind(in detonations: [DetonationEvent]) -> DetonationEvent.Kind? {
        func priority(_ kind: DetonationEvent.Kind) -> Int {
            switch kind {
            case .hyperNova: return 110
            case .comboMagicMagic: return 100
            case .comboMagicBomb, .comboMagicStriped: return 90
            case .comboBombBomb, .comboStripedBomb: return 80
            case .comboStripedStriped: return 70
            case .magicCore: return 60
            case .bomb: return 50
            case .stripedH, .stripedV: return 40
            }
        }
        return detonations.max(by: { priority($0.kind) < priority($1.kind) })?.kind
    }

    private func handleTileTouchdown() {
        guard sensoryFeedbackEnabled else { return }
        HapticManager.shared.playTileLanded()
        SoundSynthEngine.shared.playTileLand()
    }

    private func notifyTileSelected(_ pos: GridPos) {
        if sensoryFeedbackEnabled {
            HapticManager.shared.playTileSelect()
            SoundSynthEngine.shared.playSelect()
        }
        gameDelegate?.gameScene(self, didSelectTileAt: pos)
        callbacks.onTileSelected?(pos)
    }

    private func notifySwap(from: GridPos, to: GridPos) {
        if sensoryFeedbackEnabled {
            HapticManager.shared.playValidSwap()
            SoundSynthEngine.shared.playSwap()
        }
        gameDelegate?.gameScene(self, didSwapFrom: from, to: to)
        callbacks.onSwap?(from, to)
    }

    private func notifyInvalidSwap(from: GridPos, to: GridPos) {
        if sensoryFeedbackEnabled {
            HapticManager.shared.playInvalidBounce()
            SoundSynthEngine.shared.playInvalid()
        }
        gameDelegate?.gameScene(self, didRejectSwapFrom: from, to: to)
        callbacks.onInvalidSwap?(from, to)
    }

    private func notifyTileCleared(_ pos: GridPos, comboIndex: Int) {
        gameDelegate?.gameScene(self, didClearTileAt: pos, comboIndex: comboIndex)
        callbacks.onTileCleared?(pos, comboIndex)
    }

    private func notifyBatchLanded(_ count: Int) {
        gameDelegate?.gameScene(self, didLandBatch: count)
        callbacks.onBatchLanded?(count)
    }

    private func notifyFoilDamaged(_ event: FoilDamageEvent) {
        if sensoryFeedbackEnabled {
            let shattered = (event.newFoil == .none)
            HapticManager.shared.playFoilCrack(shattered: shattered)
            SoundSynthEngine.shared.playFoilCrack(shattered: shattered)
        }
        gameDelegate?.gameScene(self, didDamageFoil: event)
        callbacks.onFoilDamaged?(event)
    }

    private func notifySpecialDetonated(_ event: DetonationEvent) {
        gameDelegate?.gameScene(self, didDetonateSpecial: event)
        callbacks.onSpecialDetonated?(event)
    }

    private func notifyComboChanged(_ comboIndex: Int) {
        gameDelegate?.gameScene(self, didChangeCombo: comboIndex)
        callbacks.onComboChanged?(comboIndex)
    }

    private func notifyBoardShuffled() {
        if sensoryFeedbackEnabled {
            HapticManager.shared.playShuffle()
            SoundSynthEngine.shared.playShuffle()
        }
        gameDelegate?.gameSceneDidShuffleBoard(self)
        callbacks.onBoardShuffled?()
    }

    private func notifyBoardStateUpdated() {
        let remaining = board.remainingFoilLayers
        gameDelegate?.gameScene(self, didUpdateBoardState: remaining, moveCount: moveCount)
        callbacks.onBoardStateUpdated?(remaining, moveCount)
    }
}
