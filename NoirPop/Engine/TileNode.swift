import SpriteKit
import UIKit

/// Visual SpriteKit node representing a single NOIR POP v2.0 jelly tile.
///
/// Anti-drift dual-layer architecture:
/// - Outer `TileNode` owns ONLY exact grid coordinates (`position`).
/// - Inner `bodyNode` owns all visual sprites, special overlays, squash/stretch,
///   elasticity scaling, tug offsets, and wobble animations so tiles can never drift off-grid.
final class TileNode: SKNode {
    private enum ActionKey {
        static let jelly = "noir.tile.jelly"
        static let hint = "noir.tile.hint"
        static let selection = "noir.tile.selection"
        static let movement = "noir.tile.movement"
        static let jitter = "noir.tile.jitter"
        static let ripple = "noir.tile.ripple"
        static let jiggle = "noir.tile.jiggle"
    }

    let tileID: UUID
    private(set) var tileColor: TileColor
    private(set) var specialType: SpecialType
    var gridPos: GridPos

    /// Inner visual & physics container; all visual offsets, scale, and wobble attach strictly here.
    let bodyNode = SKNode()

    private let tileSize: CGFloat
    private let baseSprite: SKSpriteNode
    private let specialContainer = SKNode()
    private let selectionOverlay: SKSpriteNode

    private(set) var isSelectedTile: Bool = false

    private var elasticity: CGFloat {
        CGFloat(TrainerState.shared.jellyElasticityMultiplier)
    }

    init(tile: Tile, gridPos: GridPos, tileSize: CGFloat) {
        self.tileID = tile.id
        self.tileColor = tile.color
        self.specialType = tile.special
        self.gridPos = gridPos
        self.tileSize = tileSize

        let factory = TextureFactory.shared
        let initialTexture = TileNode.baseTexture(for: tile.color, special: tile.special, factory: factory)
        self.baseSprite = SKSpriteNode(texture: initialTexture)
        self.baseSprite.size = CGSize(width: tileSize * 0.94, height: tileSize * 0.94)

        self.selectionOverlay = SKSpriteNode(texture: factory.selectionFrameTexture)
        self.selectionOverlay.size = CGSize(width: tileSize * 1.06, height: tileSize * 1.06)
        self.selectionOverlay.alpha = 0.0
        self.selectionOverlay.zPosition = 4

        super.init()

        addChild(bodyNode)
        baseSprite.zPosition = 1
        specialContainer.zPosition = 2
        bodyNode.addChild(baseSprite)
        bodyNode.addChild(specialContainer)
        bodyNode.addChild(selectionOverlay)

        rebuildSpecialVisuals()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func baseTexture(
        for color: TileColor,
        special: SpecialType,
        factory: TextureFactory
    ) -> SKTexture {
        switch special {
        case .magicCore:
            return factory.magicCoreBaseTexture
        case .hyperNova:
            return factory.hyperNovaBaseTexture
        case .none, .stripedH, .stripedV, .bomb:
            return factory.texture(for: color)
        }
    }

    private func amplifiedScale(_ target: CGFloat) -> CGFloat {
        let amplified = 1.0 + (target - 1.0) * elasticity
        return min(max(amplified, 0.62), 1.40)
    }

    // MARK: - Visual Updates

    func updateAppearance(color: TileColor, special: SpecialType) {
        self.tileColor = color
        self.specialType = special

        let factory = TextureFactory.shared
        baseSprite.texture = TileNode.baseTexture(for: color, special: special, factory: factory)
        rebuildSpecialVisuals()
    }

    private func rebuildSpecialVisuals() {
        specialContainer.removeAllChildren()
        let factory = TextureFactory.shared
        let visualSide = tileSize * 0.94

        switch specialType {
        case .none:
            break

        case .stripedH, .stripedV:
            let isHorizontal = (specialType == .stripedH)
            let overlay = SKSpriteNode(
                texture: isHorizontal ? factory.stripedHOverlay : factory.stripedVOverlay
            )
            overlay.size = CGSize(width: visualSide, height: visualSide)
            overlay.zPosition = 1
            specialContainer.addChild(overlay)

            // Flowing pure-white light streak gliding smoothly along the clear axis
            let shimmer = SKSpriteNode(texture: factory.shimmerBarTexture)
            shimmer.blendMode = .add
            shimmer.alpha = 0.0
            shimmer.zPosition = 2

            let travel = visualSide * 0.34
            if isHorizontal {
                shimmer.size = CGSize(width: visualSide * 0.38, height: visualSide * 0.72)
                shimmer.position = CGPoint(x: -travel, y: 0)
                let sweep = SKAction.sequence([
                    SKAction.group([
                        SKAction.moveTo(x: travel, duration: 0.72),
                        SKAction.sequence([
                            SKAction.fadeAlpha(to: 0.85, duration: 0.24),
                            SKAction.fadeAlpha(to: 0.0, duration: 0.48)
                        ])
                    ]),
                    SKAction.moveTo(x: -travel, duration: 0.0),
                    SKAction.wait(forDuration: 0.45)
                ])
                shimmer.run(SKAction.repeatForever(sweep))
            } else {
                shimmer.size = CGSize(width: visualSide * 0.38, height: visualSide * 0.72)
                shimmer.zRotation = .pi / 2.0
                shimmer.position = CGPoint(x: 0, y: -travel)
                let sweep = SKAction.sequence([
                    SKAction.group([
                        SKAction.moveTo(y: travel, duration: 0.72),
                        SKAction.sequence([
                            SKAction.fadeAlpha(to: 0.85, duration: 0.24),
                            SKAction.fadeAlpha(to: 0.0, duration: 0.48)
                        ])
                    ]),
                    SKAction.moveTo(y: -travel, duration: 0.0),
                    SKAction.wait(forDuration: 0.45)
                ])
                shimmer.run(SKAction.repeatForever(sweep))
            }
            specialContainer.addChild(shimmer)

        case .bomb:
            // Double-layer white & gold energy ring
            let ring = SKSpriteNode(texture: factory.bombRingTexture)
            ring.size = CGSize(width: visualSide, height: visualSide)
            ring.zPosition = 1
            specialContainer.addChild(ring)

            // High-energy sparkling candy core
            let spark = SKSpriteNode(texture: factory.bombCoreSparkTexture)
            spark.size = CGSize(width: visualSide * 0.92, height: visualSide * 0.92)
            spark.blendMode = .add
            spark.zPosition = 2
            let sparkPulse = SKAction.sequence([
                SKAction.group([
                    SKAction.scale(to: 1.18, duration: 0.42),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.42)
                ]),
                SKAction.group([
                    SKAction.scale(to: 0.82, duration: 0.42),
                    SKAction.fadeAlpha(to: 0.55, duration: 0.42)
                ])
            ])
            sparkPulse.timingMode = .easeInEaseOut
            spark.run(SKAction.repeatForever(sparkPulse))
            specialContainer.addChild(spark)

            // Breathing white/gold outer aura halo
            let aura = SKSpriteNode(texture: factory.bombAuraTexture)
            aura.size = CGSize(width: tileSize * 1.14, height: tileSize * 1.14)
            aura.blendMode = .add
            aura.alpha = 0.72
            aura.zPosition = 3
            let breathe = SKAction.sequence([
                SKAction.group([
                    SKAction.scale(to: 1.10, duration: 0.62),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.62)
                ]),
                SKAction.group([
                    SKAction.scale(to: 0.95, duration: 0.62),
                    SKAction.fadeAlpha(to: 0.44, duration: 0.62)
                ])
            ])
            breathe.timingMode = .easeInEaseOut
            aura.run(SKAction.repeatForever(breathe))
            specialContainer.addChild(aura)

        case .magicCore:
            // Slowly rotating 7-color crystal jelly core
            let outerFacet = SKSpriteNode(texture: factory.magicCoreOuterFacetTexture)
            outerFacet.size = CGSize(width: visualSide * 1.02, height: visualSide * 1.02)
            outerFacet.zPosition = 1
            outerFacet.run(SKAction.repeatForever(SKAction.rotate(byAngle: .pi * 2.0, duration: 5.8)))
            specialContainer.addChild(outerFacet)

            let innerStar = SKSpriteNode(texture: factory.magicCoreInnerStarTexture)
            innerStar.size = CGSize(width: visualSide * 0.90, height: visualSide * 0.90)
            innerStar.zPosition = 2
            innerStar.run(SKAction.repeatForever(SKAction.rotate(byAngle: -.pi * 2.0, duration: 3.8)))

            let pulse = SKAction.sequence([
                SKAction.scale(to: 1.14, duration: 0.75),
                SKAction.scale(to: 0.90, duration: 0.75)
            ])
            pulse.timingMode = .easeInEaseOut
            innerStar.run(SKAction.repeatForever(pulse))
            specialContainer.addChild(innerStar)

            let ambientGlow = SKSpriteNode(texture: factory.softGlowTexture)
            ambientGlow.size = CGSize(width: tileSize * 1.20, height: tileSize * 1.20)
            ambientGlow.blendMode = .add
            ambientGlow.alpha = 0.42
            ambientGlow.zPosition = 0
            specialContainer.addChild(ambientGlow)

        case .hyperNova:
            // Ultra-high-contrast platinum-rainbow prism core with continuous high-frequency shimmer pulse
            let prismRing = SKSpriteNode(texture: factory.hyperNovaPrismRingTexture)
            prismRing.size = CGSize(width: tileSize * 1.10, height: tileSize * 1.10)
            prismRing.zPosition = 1
            prismRing.run(SKAction.repeatForever(SKAction.rotate(byAngle: .pi * 2.0, duration: 2.8)))
            specialContainer.addChild(prismRing)

            let starCore = SKSpriteNode(texture: factory.hyperNovaCoreTexture)
            starCore.size = CGSize(width: visualSide * 0.96, height: visualSide * 0.96)
            starCore.blendMode = .add
            starCore.zPosition = 2
            starCore.run(SKAction.repeatForever(SKAction.rotate(byAngle: -.pi * 2.0, duration: 2.0)))

            let highFreqPulse = SKAction.sequence([
                SKAction.group([
                    SKAction.scale(to: 1.18, duration: 0.24),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.24)
                ]),
                SKAction.group([
                    SKAction.scale(to: 0.88, duration: 0.24),
                    SKAction.fadeAlpha(to: 0.72, duration: 0.24)
                ])
            ])
            highFreqPulse.timingMode = .easeInEaseOut
            starCore.run(SKAction.repeatForever(highFreqPulse))
            specialContainer.addChild(starCore)

            let novaHalo = SKSpriteNode(texture: factory.softGlowTexture)
            novaHalo.size = CGSize(width: tileSize * 1.32, height: tileSize * 1.32)
            novaHalo.blendMode = .add
            novaHalo.alpha = 0.65
            novaHalo.zPosition = 0
            let haloBeat = SKAction.sequence([
                SKAction.scale(to: 1.12, duration: 0.26),
                SKAction.scale(to: 0.94, duration: 0.26)
            ])
            novaHalo.run(SKAction.repeatForever(haloBeat))
            specialContainer.addChild(novaHalo)
        }
    }

    // MARK: - 120Hz Jelly Tactile Animations (Strictly on `bodyNode`)

    /// Immediate elastic squish on finger contact.
    func playPressDown() {
        stopHintBounce()
        bodyNode.removeAction(forKey: ActionKey.jelly)
        let squish = SKAction.scale(to: amplifiedScale(0.86), duration: 0.06)
        squish.timingMode = .easeOut
        bodyNode.run(squish, withKey: ActionKey.jelly)
    }

    /// Elastic overshoot then settle to 1.0 (or 1.03 when selected).
    func playPressRelease(selected: Bool) {
        bodyNode.removeAction(forKey: ActionKey.jelly)
        let overshoot = SKAction.scale(to: amplifiedScale(1.08), duration: 0.085)
        overshoot.timingMode = .easeOut
        let restScale: CGFloat = selected ? 1.03 : 1.0
        let settle = SKAction.scale(to: restScale, duration: 0.095)
        settle.timingMode = .easeInEaseOut
        bodyNode.run(SKAction.sequence([overshoot, settle]), withKey: ActionKey.jelly)
    }

    func setSelected(_ selected: Bool, animated: Bool = true) {
        isSelectedTile = selected
        selectionOverlay.removeAction(forKey: ActionKey.selection)

        if selected {
            zPosition = 30
            if animated {
                playPressRelease(selected: true)
            } else {
                bodyNode.setScale(1.03)
            }
            let fadeIn = SKAction.fadeAlpha(to: 1.0, duration: 0.08)
            let breathe = SKAction.repeatForever(
                SKAction.sequence([
                    SKAction.scale(to: 1.04, duration: 0.52),
                    SKAction.scale(to: 0.98, duration: 0.52)
                ])
            )
            selectionOverlay.run(SKAction.sequence([fadeIn, breathe]), withKey: ActionKey.selection)
        } else {
            zPosition = 20
            selectionOverlay.setScale(1.0)
            selectionOverlay.run(SKAction.fadeAlpha(to: 0.0, duration: 0.08), withKey: ActionKey.selection)
            if animated {
                let settle = SKAction.scale(to: 1.0, duration: 0.09)
                settle.timingMode = .easeOut
                bodyNode.run(settle, withKey: ActionKey.jelly)
            } else {
                bodyNode.setScale(1.0)
            }
        }
    }

    /// Touchdown Squash & Stretch scaled by live `jellyElasticityMultiplier`.
    func playLandingSquash() {
        bodyNode.removeAction(forKey: ActionKey.jelly)

        let squash = SKAction.group([
            SKAction.scaleX(to: amplifiedScale(1.14), duration: 0.045),
            SKAction.scaleY(to: amplifiedScale(0.84), duration: 0.045)
        ])
        squash.timingMode = .easeOut

        let rebound = SKAction.group([
            SKAction.scaleX(to: amplifiedScale(0.95), duration: 0.065),
            SKAction.scaleY(to: amplifiedScale(1.06), duration: 0.065)
        ])
        rebound.timingMode = .easeInEaseOut

        let settle = SKAction.group([
            SKAction.scaleX(to: 1.0, duration: 0.05),
            SKAction.scaleY(to: 1.0, duration: 0.05)
        ])
        settle.timingMode = .easeOut

        bodyNode.run(SKAction.sequence([squash, rebound, settle]), withKey: ActionKey.jelly)
    }

    /// Valid swap movement (0.14s) with slight directional elastic overshoot.
    func playSwapOvershoot(to target: CGPoint, duration: TimeInterval = 0.14, completion: (() -> Void)? = nil) {
        stopHintBounce()
        removeAction(forKey: ActionKey.movement)

        let dx = target.x - position.x
        let dy = target.y - position.y
        let overshootPoint = CGPoint(x: target.x + dx * 0.08, y: target.y + dy * 0.08)

        let moveOut = SKAction.move(to: overshootPoint, duration: duration * 0.72)
        moveOut.timingMode = .easeOut
        let snapBack = SKAction.move(to: target, duration: duration * 0.28)
        snapBack.timingMode = .easeInEaseOut

        let isHorizontal = abs(dx) >= abs(dy)
        let stretch = SKAction.group([
            SKAction.scaleX(to: isHorizontal ? amplifiedScale(1.08) : amplifiedScale(0.94), duration: duration * 0.45),
            SKAction.scaleY(to: isHorizontal ? amplifiedScale(0.94) : amplifiedScale(1.08), duration: duration * 0.45)
        ])
        let recover = SKAction.scale(to: 1.0, duration: duration * 0.55)
        recover.timingMode = .easeOut
        bodyNode.run(SKAction.sequence([stretch, recover]), withKey: ActionKey.jelly)

        let moveSeq: SKAction
        if let completion = completion {
            moveSeq = SKAction.sequence([moveOut, snapBack, SKAction.run(completion)])
        } else {
            moveSeq = SKAction.sequence([moveOut, snapBack])
        }
        run(moveSeq, withKey: ActionKey.movement)
    }

    /// Crisp rubber-band bounce back for invalid swaps (lunge performed on `bodyNode` to stay strictly on-grid).
    func playInvalidBounce(toward neighbor: CGPoint, origin: CGPoint, completion: (() -> Void)? = nil) {
        stopHintBounce()
        bodyNode.removeAction(forKey: ActionKey.movement)

        let dx = neighbor.x - origin.x
        let dy = neighbor.y - origin.y
        let lungeOffset = CGPoint(x: dx * 0.36, y: dy * 0.36)
        let recoilOffset = CGPoint(x: -dx * 0.08, y: -dy * 0.08)

        let outMove = SKAction.move(to: lungeOffset, duration: 0.075)
        outMove.timingMode = .easeOut
        let backMove = SKAction.move(to: recoilOffset, duration: 0.085)
        backMove.timingMode = .easeInEaseOut
        let settleMove = SKAction.move(to: .zero, duration: 0.065)
        settleMove.timingMode = .easeOut

        let isHorizontal = abs(dx) >= abs(dy)
        let compress = SKAction.group([
            SKAction.scaleX(to: isHorizontal ? amplifiedScale(0.90) : amplifiedScale(1.08), duration: 0.075),
            SKAction.scaleY(to: isHorizontal ? amplifiedScale(1.08) : amplifiedScale(0.90), duration: 0.075)
        ])
        let restore = SKAction.scale(to: 1.0, duration: 0.14)
        restore.timingMode = .easeOut
        bodyNode.run(SKAction.sequence([compress, restore]), withKey: ActionKey.jelly)

        var actions: [SKAction] = [outMove, backMove, settleMove]
        if let completion = completion {
            actions.append(SKAction.run(completion))
        }
        bodyNode.run(SKAction.sequence(actions), withKey: ActionKey.movement)
    }

    /// Dramatic elastic pop when a special tile is newly forged or transformed.
    func playSpecialForgePop() {
        bodyNode.removeAction(forKey: ActionKey.jelly)
        bodyNode.setScale(0.28)
        let pop = SKAction.scale(to: amplifiedScale(1.22), duration: 0.11)
        pop.timingMode = .easeOut
        let settle = SKAction.scale(to: 1.0, duration: 0.11)
        settle.timingMode = .easeInEaseOut
        bodyNode.run(SKAction.sequence([pop, settle]), withKey: ActionKey.jelly)
    }

    /// Crisp pop-shrink clear animation before removing the tile from the board.
    func playClearPop(delay: TimeInterval = 0.0, completion: @escaping () -> Void) {
        stopHintBounce()
        bodyNode.removeAction(forKey: ActionKey.jelly)

        let expand = SKAction.scale(to: amplifiedScale(1.15), duration: 0.045)
        expand.timingMode = .easeOut
        let vanish = SKAction.group([
            SKAction.scale(to: 0.12, duration: 0.095),
            SKAction.fadeAlpha(to: 0.0, duration: 0.095)
        ])
        vanish.timingMode = .easeIn

        var steps: [SKAction] = []
        if delay > 0 {
            steps.append(SKAction.wait(forDuration: delay))
        }
        steps.append(expand)
        steps.append(vanish)
        steps.append(SKAction.run(completion))
        steps.append(SKAction.run { [weak self] in
            self?.removeFromParent()
        })
        bodyNode.run(SKAction.sequence(steps), withKey: ActionKey.jelly)
    }

    /// Synchronized Q-bouncy breathing micro-hop for 4.5s idle hints (runs strictly on `bodyNode`).
    func startHintBounce() {
        stopHintBounce()
        let prepare = SKAction.group([
            SKAction.scaleX(to: amplifiedScale(1.07), duration: 0.10),
            SKAction.scaleY(to: amplifiedScale(0.93), duration: 0.10)
        ])
        let hopUp = SKAction.group([
            SKAction.moveTo(y: 4.5, duration: 0.14),
            SKAction.scaleX(to: amplifiedScale(0.95), duration: 0.14),
            SKAction.scaleY(to: amplifiedScale(1.09), duration: 0.14)
        ])
        hopUp.timingMode = .easeOut

        let land = SKAction.group([
            SKAction.moveTo(y: 0.0, duration: 0.14),
            SKAction.scaleX(to: amplifiedScale(1.09), duration: 0.14),
            SKAction.scaleY(to: amplifiedScale(0.91), duration: 0.14)
        ])
        land.timingMode = .easeIn

        let settle = SKAction.group([
            SKAction.scaleX(to: 1.0, duration: 0.12),
            SKAction.scaleY(to: 1.0, duration: 0.12)
        ])
        settle.timingMode = .easeOut

        let cycle = SKAction.sequence([
            prepare,
            hopUp,
            land,
            settle,
            SKAction.wait(forDuration: 0.68)
        ])
        bodyNode.run(SKAction.repeatForever(cycle), withKey: ActionKey.hint)
    }

    func stopHintBounce() {
        if bodyNode.action(forKey: ActionKey.hint) != nil {
            bodyNode.removeAction(forKey: ActionKey.hint)
            bodyNode.position = .zero
            bodyNode.setScale(isSelectedTile ? 1.03 : 1.0)
        }
    }

    // MARK: - Stage 2 High-Craft Tactile Physics (Strictly on `bodyNode`)

    /// Rubber-band drag tug with `0.38` damping + gentle stretch along the drag axis.
    func applyDragTug(dx: CGFloat, dy: CGFloat, maxDist: CGFloat) {
        stopHintBounce()
        bodyNode.removeAction(forKey: ActionKey.jelly)
        bodyNode.removeAction(forKey: ActionKey.jiggle)

        let clampedX = min(max(dx, -maxDist), maxDist)
        let clampedY = min(max(dy, -maxDist), maxDist)
        bodyNode.position = CGPoint(x: clampedX * 0.38, y: clampedY * 0.38)

        let progress = min(1.0, hypot(clampedX, clampedY) / max(1.0, maxDist))
        let isHorizontal = abs(clampedX) >= abs(clampedY)
        let stretchDelta = 0.11 * progress
        let squeezeDelta = 0.075 * progress
        bodyNode.xScale = isHorizontal ? amplifiedScale(1.0 + stretchDelta) : amplifiedScale(1.0 - squeezeDelta)
        bodyNode.yScale = isHorizontal ? amplifiedScale(1.0 - squeezeDelta) : amplifiedScale(1.0 + stretchDelta)
    }

    /// Subtle opposite-direction recoil & compression on the adjacent tile being nudged.
    func applyPushedRecoil(dx: CGFloat, dy: CGFloat, maxDist: CGFloat) {
        stopHintBounce()
        bodyNode.removeAction(forKey: ActionKey.jelly)

        let clampedX = min(max(dx, -maxDist), maxDist)
        let clampedY = min(max(dy, -maxDist), maxDist)
        bodyNode.position = CGPoint(x: -clampedX * 0.14, y: -clampedY * 0.14)

        let progress = min(1.0, hypot(clampedX, clampedY) / max(1.0, maxDist))
        let isHorizontal = abs(clampedX) >= abs(clampedY)
        let squeeze = 0.085 * progress
        let bulge = 0.055 * progress
        bodyNode.xScale = isHorizontal ? amplifiedScale(1.0 - squeeze) : amplifiedScale(1.0 + bulge)
        bodyNode.yScale = isHorizontal ? amplifiedScale(1.0 + bulge) : amplifiedScale(1.0 - squeeze)
    }

    /// High-frequency micro-tremor during dual-special / Hyper Nova drag electric preheat.
    func setArcPreheatJitter(_ active: Bool) {
        if active {
            guard baseSprite.action(forKey: ActionKey.jitter) == nil else { return }
            let j1 = SKAction.move(to: CGPoint(x: 1.8, y: -1.4), duration: 0.024)
            let j2 = SKAction.move(to: CGPoint(x: -1.8, y: 1.5), duration: 0.024)
            let j3 = SKAction.move(to: CGPoint(x: 1.4, y: 1.7), duration: 0.024)
            let j4 = SKAction.move(to: CGPoint(x: -1.6, y: -1.6), duration: 0.024)
            baseSprite.run(SKAction.repeatForever(SKAction.sequence([j1, j2, j3, j4])), withKey: ActionKey.jitter)
        } else {
            if baseSprite.action(forKey: ActionKey.jitter) != nil {
                baseSprite.removeAction(forKey: ActionKey.jitter)
                baseSprite.position = .zero
            }
        }
    }

    /// Smoothly springs `bodyNode` back to exact grid origin `.zero` & neutral scale.
    func resetDragTug(animated: Bool) {
        setArcPreheatJitter(false)
        bodyNode.removeAction(forKey: ActionKey.jelly)
        bodyNode.removeAction(forKey: ActionKey.movement)

        let restScale: CGFloat = isSelectedTile ? 1.03 : 1.0
        if animated {
            let returnPos = SKAction.move(to: .zero, duration: 0.11)
            returnPos.timingMode = .easeOut
            let bounceScale = SKAction.sequence([
                SKAction.scale(to: amplifiedScale(1.05), duration: 0.06),
                SKAction.scale(to: restScale, duration: 0.07)
            ])
            bounceScale.timingMode = .easeOut
            bodyNode.run(SKAction.group([returnPos, bounceScale, SKAction.rotate(toAngle: 0.0, duration: 0.10)]), withKey: ActionKey.jelly)
        } else {
            bodyNode.position = .zero
            bodyNode.zRotation = 0.0
            bodyNode.setScale(restScale)
        }
    }

    /// 50ms "Inhale & Pop": inflates `bodyNode` to 1.18x with bright white highlight flash, then bursts cleanly.
    func playInhalePopClear(onPopBurst: @escaping () -> Void) {
        stopHintBounce()
        setArcPreheatJitter(false)
        bodyNode.removeAction(forKey: ActionKey.jelly)

        baseSprite.color = .white
        let flashUp = SKAction.colorize(withColorBlendFactor: 0.72, duration: 0.05)
        baseSprite.run(flashUp)

        let inhale = SKAction.scale(to: amplifiedScale(1.18), duration: 0.05)
        inhale.timingMode = .easeOut

        let burst = SKAction.group([
            SKAction.scale(to: 0.14, duration: 0.06),
            SKAction.fadeAlpha(to: 0.0, duration: 0.06)
        ])
        burst.timingMode = .easeIn

        bodyNode.run(
            SKAction.sequence([
                inhale,
                SKAction.run(onPopBurst),
                burst,
                SKAction.run { [weak self] in
                    self?.removeFromParent()
                }
            ]),
            withKey: ActionKey.jelly
        )
    }

    /// Magnetic convergence flight (`0.11s` ease-in) toward a newly forged special's anchor position.
    func playMagneticConverge(to targetPoint: CGPoint, completion: @escaping () -> Void) {
        stopHintBounce()
        setArcPreheatJitter(false)
        bodyNode.removeAction(forKey: ActionKey.jelly)
        zPosition = 36

        let dx = targetPoint.x - position.x
        let dy = targetPoint.y - position.y
        let isHorizontal = abs(dx) >= abs(dy)

        let fly = SKAction.move(to: targetPoint, duration: 0.11)
        fly.timingMode = .easeIn

        let stretchFade = SKAction.group([
            SKAction.scaleX(to: isHorizontal ? 1.24 : 0.62, duration: 0.09),
            SKAction.scaleY(to: isHorizontal ? 0.62 : 1.24, duration: 0.09),
            SKAction.sequence([
                SKAction.wait(forDuration: 0.055),
                SKAction.fadeAlpha(to: 0.0, duration: 0.055)
            ])
        ])
        bodyNode.run(stretchFade, withKey: ActionKey.jelly)

        run(SKAction.sequence([
            fly,
            SKAction.run(completion),
            SKAction.removeFromParent()
        ]))
    }

    /// Exaggerated elastic swell-rebound birth when magnetic fusion forges a new special.
    func playMagneticFusionBirth() {
        bodyNode.removeAction(forKey: ActionKey.jelly)
        bodyNode.setScale(0.22)
        baseSprite.color = .white
        baseSprite.colorBlendFactor = 0.78
        baseSprite.run(SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.18))

        let swell = SKAction.scale(to: amplifiedScale(1.32), duration: 0.11)
        swell.timingMode = .easeOut
        let recoil = SKAction.scale(to: amplifiedScale(0.92), duration: 0.075)
        recoil.timingMode = .easeInEaseOut
        let settle = SKAction.scale(to: 1.0, duration: 0.065)
        settle.timingMode = .easeOut

        bodyNode.run(SKAction.sequence([swell, recoil, settle]), withKey: ActionKey.jelly)
    }

    /// "Stacking Weight Transfer" (~7% squash) when a falling jelly lands directly on top of this surviving tile.
    func playStackedWeightSquash() {
        // Skip if already running a stronger jelly animation (like its own landing)
        guard bodyNode.action(forKey: ActionKey.jelly) == nil else { return }

        let compress = SKAction.group([
            SKAction.scaleX(to: amplifiedScale(1.07), duration: 0.042),
            SKAction.scaleY(to: amplifiedScale(0.93), duration: 0.042)
        ])
        compress.timingMode = .easeOut

        let rebound = SKAction.group([
            SKAction.scaleX(to: amplifiedScale(0.98), duration: 0.055),
            SKAction.scaleY(to: amplifiedScale(1.03), duration: 0.055)
        ])
        rebound.timingMode = .easeInEaseOut

        let settle = SKAction.group([
            SKAction.scaleX(to: 1.0, duration: 0.05),
            SKAction.scaleY(to: 1.0, duration: 0.05)
        ])
        settle.timingMode = .easeOut

        bodyNode.run(SKAction.sequence([compress, rebound, settle]), withKey: ActionKey.jelly)
    }

    /// Neighbor shockwave ripple: radial outward micro-push + damped `zRotation` sway returning strictly to `.zero`.
    func playRipplePush(from blastCenter: CGPoint, tileCenter: CGPoint, strength: CGFloat) {
        let vx = tileCenter.x - blastCenter.x
        let vy = tileCenter.y - blastCenter.y
        let len = hypot(vx, vy)
        guard len > 0.1 else { return }

        let ux = vx / len
        let uy = vy / len
        let pushDist = min(7.5, 4.4 * strength * (0.65 + 0.35 * elasticity))
        let pushPt = CGPoint(x: ux * pushDist, y: uy * pushDist)
        let recoilPt = CGPoint(x: -ux * pushDist * 0.25, y: -uy * pushDist * 0.25)
        let tiltSign: CGFloat = (ux >= 0 ? -1.0 : 1.0)
        let angle = tiltSign * min(0.11, 0.075 * strength * elasticity)

        bodyNode.removeAction(forKey: ActionKey.ripple)
        let pushOut = SKAction.group([
            SKAction.move(to: pushPt, duration: 0.065),
            SKAction.rotate(toAngle: angle, duration: 0.065)
        ])
        pushOut.timingMode = .easeOut

        let swingBack = SKAction.group([
            SKAction.move(to: recoilPt, duration: 0.085),
            SKAction.rotate(toAngle: -angle * 0.42, duration: 0.085)
        ])
        swingBack.timingMode = .easeInEaseOut

        let settle = SKAction.group([
            SKAction.move(to: .zero, duration: 0.08),
            SKAction.rotate(toAngle: 0.0, duration: 0.08)
        ])
        settle.timingMode = .easeOut

        bodyNode.run(SKAction.sequence([pushOut, swingBack, settle]), withKey: ActionKey.ripple)
    }

    /// Gentle damped jelly wobble driven by 20Hz CoreMotion accelerometer shakes (strictly on `bodyNode`).
    func applyMotionJiggle(dx: CGFloat, dy: CGFloat) {
        guard bodyNode.action(forKey: ActionKey.jelly) == nil,
              bodyNode.action(forKey: ActionKey.ripple) == nil else { return }

        let swayX = min(max(dx * 3.0 * elasticity, -4.0), 4.0)
        let swayY = min(max(dy * 2.4 * elasticity, -3.2), 3.2)
        let tilt = min(max(-dx * 0.095 * elasticity, -0.12), 0.12)

        bodyNode.removeAction(forKey: ActionKey.jiggle)
        let lean = SKAction.group([
            SKAction.move(to: CGPoint(x: swayX, y: swayY), duration: 0.07),
            SKAction.rotate(toAngle: tilt, duration: 0.07),
            SKAction.scaleX(to: amplifiedScale(1.04), duration: 0.07),
            SKAction.scaleY(to: amplifiedScale(0.96), duration: 0.07)
        ])
        lean.timingMode = .easeOut

        let counter = SKAction.group([
            SKAction.move(to: CGPoint(x: -swayX * 0.32, y: -swayY * 0.32), duration: 0.09),
            SKAction.rotate(toAngle: -tilt * 0.35, duration: 0.09),
            SKAction.scaleX(to: amplifiedScale(0.98), duration: 0.09),
            SKAction.scaleY(to: amplifiedScale(1.02), duration: 0.09)
        ])
        counter.timingMode = .easeInEaseOut

        let restScale: CGFloat = isSelectedTile ? 1.03 : 1.0
        let settle = SKAction.group([
            SKAction.move(to: .zero, duration: 0.09),
            SKAction.rotate(toAngle: 0.0, duration: 0.09),
            SKAction.scale(to: restScale, duration: 0.09)
        ])
        settle.timingMode = .easeOut

        bodyNode.run(SKAction.sequence([lean, counter, settle]), withKey: ActionKey.jiggle)
    }
}
