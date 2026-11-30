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

/// 120Hz SpriteKit scene driving NOIR POP board visuals, jelly Squash & Stretch physics,
/// dual gesture input (instant swipe + tap-to-swap), wave choreography, VFX, and 4.5s idle hints.
final class GameScene: SKScene {

    // MARK: - Hooks & Logic Model

    weak var gameDelegate: GameSceneDelegate?
    var callbacks = GameSceneCallbacks()
    var sensoryFeedbackEnabled: Bool = true
    var isInputLocked: Bool = false {
        didSet {
            if isInputLocked {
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

    // MARK: - Gesture & Interaction State

    private let swipeTriggerThreshold: CGFloat = 22.0
    private let idleHintDelay: TimeInterval = 4.5

    private var isAnimating: Bool = false
    private var selectedPos: GridPos?
    private var touchStartPos: GridPos?
    private var touchStartPoint: CGPoint = .zero
    private var didTriggerSwipeFromDrag: Bool = false

    private var lastSceneTime: TimeInterval = 0
    private var lastInteractionTime: TimeInterval = 0
    private var hintedPositions: [GridPos] = []

    // MARK: - Initializers

    init(size: CGSize = .zero, board: BoardModel = GameScene.makeDefaultPlayableBoard()) {
        self.board = board
        super.init(size: size)
        self.scaleMode = .resizeFill
        self.backgroundColor = UIColor(red: 0x0B / 255.0, green: 0x0B / 255.0, blue: 0x0D / 255.0, alpha: 1.0)
    }

    required init?(coder aDecoder: NSCoder) {
        self.board = GameScene.makeDefaultPlayableBoard()
        super.init(coder: aDecoder)
        self.scaleMode = .resizeFill
        self.backgroundColor = UIColor(red: 0x0B / 255.0, green: 0x0B / 255.0, blue: 0x0D / 255.0, alpha: 1.0)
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
        notifyBoardStateUpdated()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard size.width > 10 && size.height > 10 else { return }
        let sizeChanged = abs(oldSize.width - size.width) > 0.5 || abs(oldSize.height - size.height) > 0.5
        if boardShakeNode.parent != nil && (!hasBuiltVisuals || sizeChanged) {
            layoutBoardAndRebuildIfNeeded()
        }
    }

    // MARK: - Public Control API

    /// Resets the scene with a brand-new board (or preset `BoardModel`).
    func resetGame(with newBoard: BoardModel = GameScene.makeDefaultPlayableBoard()) {
        removeAllActions()
        boardShakeNode.removeAllActions()
        boardShakeNode.position = .zero
        boardShakeNode.speed = 1.0
        vfxLayer.removeAllChildren()

        board = newBoard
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
                spawnGeometricBurst(at: point(for: pos), count: 6, heavy: true)
                node.playClearPop {}
            }
        }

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

        // Outer recessed matte obsidian surface with crisp ultra-fine dark-gold frame
        let pad: CGFloat = 7.0
        let outerRect = boardRect.insetBy(dx: -pad, dy: -pad)

        let backing = SKShapeNode(rect: outerRect, cornerRadius: 14.0)
        backing.fillColor = UIColor(red: 0x10 / 255.0, green: 0x10 / 255.0, blue: 0x13 / 255.0, alpha: 1.0)
        backing.strokeColor = UIColor(red: 0xD4 / 255.0, green: 0xAF / 255.0, blue: 0x37 / 255.0, alpha: 0.42)
        backing.lineWidth = 1.15
        backing.zPosition = 0
        boardFrameNode.addChild(backing)

        // Breathing luminous champagne-gold border for GOLDEN FEVER state
        let feverBorder = SKShapeNode(rect: outerRect, cornerRadius: 14.0)
        feverBorder.fillColor = .clear
        feverBorder.strokeColor = UIColor(red: 0.97, green: 0.87, blue: 0.54, alpha: 1.0)
        feverBorder.lineWidth = 2.0
        feverBorder.glowWidth = 6.5
        feverBorder.blendMode = .add
        feverBorder.alpha = 0.0
        feverBorder.zPosition = 3
        boardFrameNode.addChild(feverBorder)
        self.feverGlowBorder = feverBorder
        applyFeverBorderState(animated: false)

        // Subtle inner hairline frame
        let innerBorder = SKShapeNode(rect: boardRect.insetBy(dx: -2.0, dy: -2.0), cornerRadius: 10.0)
        innerBorder.fillColor = .clear
        innerBorder.strokeColor = UIColor(red: 0xD4 / 255.0, green: 0xAF / 255.0, blue: 0x37 / 255.0, alpha: 0.16)
        innerBorder.lineWidth = 0.75
        innerBorder.zPosition = 1
        boardFrameNode.addChild(innerBorder)

        // Subtle alternating obsidian cell wells for clean 8x8 visual rhythm
        let evenWell = UIColor(red: 0x14 / 255.0, green: 0x14 / 255.0, blue: 0x18 / 255.0, alpha: 1.0)
        let oddWell = UIColor(red: 0x18 / 255.0, green: 0x18 / 255.0, blue: 0x1D / 255.0, alpha: 1.0)
        let cellInset: CGFloat = 1.5

        for r in 0..<board.rows {
            for c in 0..<board.cols {
                let center = point(for: GridPos(row: r, col: c))
                let wellSide = tileSize - cellInset * 2.0
                let well = SKShapeNode(
                    rectOf: CGSize(width: wellSide, height: wellSide),
                    cornerRadius: 7.0
                )
                well.position = center
                well.fillColor = (r + c).isMultiple(of: 2) ? evenWell : oddWell
                well.strokeColor = .clear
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

    // MARK: - Dual Input Handling (Instant Swipe > 22pt + Tap-to-Swap)

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isAnimating, !isInputLocked, let touch = touches.first else { return }
        let location = touch.location(in: self)
        lastInteractionTime = lastSceneTime
        clearHint()

        guard let pos = gridPos(at: location),
              let node = tileNodes[pos.row][pos.col] else {
            clearSelection()
            return
        }

        touchStartPos = pos
        touchStartPoint = location
        didTriggerSwipeFromDrag = false

        node.playPressDown()
        notifyTileSelected(pos)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isAnimating,
              !isInputLocked,
              !didTriggerSwipeFromDrag,
              let startPos = touchStartPos,
              let touch = touches.first else { return }

        let current = touch.location(in: self)
        let dx = current.x - touchStartPoint.x
        let dy = current.y - touchStartPoint.y

        guard hypot(dx, dy) >= swipeTriggerThreshold else { return }

        let targetPos: GridPos
        if abs(dx) >= abs(dy) {
            targetPos = GridPos(row: startPos.row, col: startPos.col + (dx > 0 ? 1 : -1))
        } else {
            // SpriteKit y increases upward, while row 0 is top -> dy > 0 means row - 1.
            targetPos = GridPos(row: startPos.row + (dy > 0 ? -1 : 1), col: startPos.col)
        }

        didTriggerSwipeFromDrag = true
        touchStartPos = nil

        if targetPos.isValid(rows: board.rows, cols: board.cols) {
            clearSelection(animated: false)
            attemptSwap(from: startPos, to: targetPos)
        } else {
            // Swiped against outer board edge: release press cleanly.
            tileNodes[startPos.row][startPos.col]?.playPressRelease(selected: selectedPos == startPos)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isAnimating, !isInputLocked else {
            touchStartPos = nil
            didTriggerSwipeFromDrag = false
            return
        }
        defer {
            touchStartPos = nil
            didTriggerSwipeFromDrag = false
        }

        guard !didTriggerSwipeFromDrag, let tappedPos = touchStartPos else { return }
        lastInteractionTime = lastSceneTime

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
        if let startPos = touchStartPos, !isAnimating {
            tileNodes[startPos.row][startPos.col]?.playPressRelease(selected: selectedPos == startPos)
        }
        touchStartPos = nil
        didTriggerSwipeFromDrag = false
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

        let result = board.performSwap(from: from, to: to, autoShuffleOnDeadlock: true)

        if !result.isValid {
            notifyInvalidSwap(from: from, to: to)
            nodeA.zPosition = 32
            nodeB.zPosition = 28
            nodeA.playInvalidBounce(toward: pointB, origin: pointA) { [weak self] in
                nodeA.zPosition = 20
                nodeB.zPosition = 20
                self?.isAnimating = false
                self?.lastInteractionTime = self?.lastSceneTime ?? 0
            }
            nodeB.playInvalidBounce(toward: pointA, origin: pointB)
            return
        }

        moveCount += 1
        notifySwap(from: from, to: to)

        // Commit node swap positions in tracking grid
        tileNodes[from.row][from.col] = nodeB
        tileNodes[to.row][to.col] = nodeA
        nodeA.gridPos = to
        nodeB.gridPos = from

        nodeA.zPosition = 34
        nodeB.zPosition = 26

        nodeB.playSwapOvershoot(to: pointA, duration: 0.14)
        nodeA.playSwapOvershoot(to: pointB, duration: 0.14) { [weak self] in
            guard let self = self else { return }
            nodeA.zPosition = 20
            nodeB.zPosition = 20
            self.playWaves(result.waves, index: 0, didAutoShuffle: result.didAutoShuffle)
        }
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

        let executeWaveBurst = { [weak self] in
            guard let self = self else { return }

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

            // 2. Pop-clear all matched/blasted tiles & emit geometric gold/white shards
            for pos in wave.clearedPositions {
                self.notifyTileCleared(pos, comboIndex: wave.comboIndex)
                if let node = self.tileNodes[pos.row][pos.col] {
                    self.tileNodes[pos.row][pos.col] = nil
                    self.tileNodesByID[node.tileID] = nil
                    let center = self.point(for: pos)
                    self.spawnGeometricBurst(at: center, count: wave.detonations.isEmpty ? 5 : 7, heavy: !wave.detonations.isEmpty)
                    node.playClearPop {}
                }
            }

            // 3. Apply gold-foil damage visually
            for foilEvent in wave.damagedFoils {
                self.notifyFoilDamaged(foilEvent)
                self.applyVisualFoilDamage(foilEvent)
            }

            // 4. Forge newly created specials at match anchors
            for spawn in wave.spawnedSpecials {
                let node = TileNode(tile: spawn.tile, gridPos: spawn.position, tileSize: self.tileSize)
                node.position = self.point(for: spawn.position)
                node.zPosition = 24
                self.tilesLayer.addChild(node)
                self.tileNodes[spawn.position.row][spawn.position.col] = node
                self.tileNodesByID[spawn.tile.id] = node
                node.playSpecialForgePop()
                self.spawnForgeGlow(at: node.position)
            }

            self.notifyBoardStateUpdated()

            // 5. After brief clear beat, animate gravity falls + new tile drops with Squash & Stretch
            let clearBeat: TimeInterval = wave.detonations.isEmpty ? 0.13 : 0.20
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

        // Detach all moving nodes first so column writes never collide
        var movingNodes: [(TileNode, TileFallMove)] = []
        for move in wave.fallMoves {
            if let node = tileNodesByID[move.tileID] {
                if tileNodes[move.from.row][move.from.col]?.tileID == move.tileID {
                    tileNodes[move.from.row][move.from.col] = nil
                }
                movingNodes.append((node, move))
            }
        }

        for (node, move) in movingNodes {
            tileNodes[move.to.row][move.to.col] = node
            node.gridPos = move.to
            node.zPosition = 20

            let distanceRows = max(1, move.to.row - move.from.row)
            let dropDuration = 0.085 + sqrt(Double(distanceRows)) * 0.072
            let colDelay = Double(move.to.col) * 0.008
            let destination = point(for: move.to)

            let fall = SKAction.move(to: destination, duration: dropDuration)
            fall.timingMode = .easeIn

            let sequence = SKAction.sequence([
                SKAction.wait(forDuration: colDelay),
                fall,
                SKAction.run { [weak self, weak node] in
                    node?.playLandingSquash()
                    self?.handleTileTouchdown()
                }
            ])
            node.run(sequence)
            maxFinishTime = max(maxFinishTime, colDelay + dropDuration)
        }

        // Spawn newly refilled tiles above top edge & drop into vacant top cells
        for spawn in wave.newTiles {
            let node = TileNode(tile: spawn.tile, gridPos: spawn.to, tileSize: tileSize)
            node.position = point(forRow: spawn.spawnRow, col: spawn.to.col)
            node.zPosition = 20
            tilesLayer.addChild(node)
            tileNodes[spawn.to.row][spawn.to.col] = node
            tileNodesByID[spawn.tile.id] = node

            let distanceRows = max(1, spawn.to.row - spawn.spawnRow)
            let dropDuration = 0.085 + sqrt(Double(distanceRows)) * 0.072
            let colDelay = Double(spawn.to.col) * 0.008
            let destination = point(for: spawn.to)

            let fall = SKAction.move(to: destination, duration: dropDuration)
            fall.timingMode = .easeIn

            let sequence = SKAction.sequence([
                SKAction.wait(forDuration: colDelay),
                fall,
                SKAction.run { [weak self, weak node] in
                    node?.playLandingSquash()
                    self?.handleTileTouchdown()
                }
            ])
            node.run(sequence)
            maxFinishTime = max(maxFinishTime, colDelay + dropDuration)
        }

        let landedCount = movingNodes.count + wave.newTiles.count
        if landedCount == 0 {
            completion()
            return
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
            self.reconcileVisualGridWithModel()
            self.isAnimating = false
            self.lastInteractionTime = self.lastSceneTime
            self.notifyBoardStateUpdated()
            self.callbacks.onTurnFinished?()
        }

        if didAutoShuffle {
            playBoardShuffleAnimation {
                finalizeUnlock()
            }
        } else {
            finalizeUnlock()
        }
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
                node.run(SKAction.sequence([SKAction.wait(forDuration: delay), shrink, swapTex, expand, settle]))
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

    // MARK: - Luxury Monochrome & Gold VFX

    private func shakeAmplitude(for detonations: [DetonationEvent], comboIndex: Int) -> CGFloat {
        var amp: CGFloat = comboIndex >= 3 ? 3.2 : 2.6
        for event in detonations {
            switch event.kind {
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
            spawnShockwaveRing(at: centerPt, maxRadius: tileSize * 1.4, lineWidth: 2.6)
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
            spawnShockwaveRing(at: centerPt, maxRadius: tileSize * 1.8, lineWidth: 3.2)
            for targetPos in transformed {
                spawnEnergyArc(from: centerPt, to: point(for: targetPos))
            }

        case .comboMagicMagic:
            spawnShockwaveRing(at: centerPt, maxRadius: boardRect.width * 0.92, lineWidth: 5.5)
            spawnShockwaveRing(at: centerPt, maxRadius: boardRect.width * 0.62, lineWidth: 3.0)
            spawnGeometricBurst(at: centerPt, count: 30, heavy: true)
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
