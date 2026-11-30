import SpriteKit
import UIKit

/// Visual SpriteKit node representing a single NOIR POP tile with 120Hz jelly Squash & Stretch physics.
final class TileNode: SKNode {
    private enum ActionKey {
        static let jelly = "noir.tile.jelly"
        static let hint = "noir.tile.hint"
        static let selection = "noir.tile.selection"
        static let movement = "noir.tile.movement"
    }

    let tileID: UUID
    private(set) var tileColor: TileColor
    private(set) var specialType: SpecialType
    var gridPos: GridPos

    private let tileSize: CGFloat
    private let jellyContainer = SKNode()
    private let baseSprite: SKSpriteNode
    private let specialContainer = SKNode()
    private let selectionOverlay: SKSpriteNode

    private(set) var isSelectedTile: Bool = false

    init(tile: Tile, gridPos: GridPos, tileSize: CGFloat) {
        self.tileID = tile.id
        self.tileColor = tile.color
        self.specialType = tile.special
        self.gridPos = gridPos
        self.tileSize = tileSize

        let factory = TextureFactory.shared
        let initialTexture = (tile.special == .magicCore)
            ? factory.magicCoreBaseTexture
            : factory.texture(for: tile.color)
        self.baseSprite = SKSpriteNode(texture: initialTexture)
        self.baseSprite.size = CGSize(width: tileSize * 0.94, height: tileSize * 0.94)

        self.selectionOverlay = SKSpriteNode(texture: factory.selectionFrameTexture)
        self.selectionOverlay.size = CGSize(width: tileSize * 1.06, height: tileSize * 1.06)
        self.selectionOverlay.alpha = 0.0
        self.selectionOverlay.zPosition = 4

        super.init()

        addChild(jellyContainer)
        baseSprite.zPosition = 1
        specialContainer.zPosition = 2
        jellyContainer.addChild(baseSprite)
        jellyContainer.addChild(specialContainer)
        jellyContainer.addChild(selectionOverlay)

        rebuildSpecialVisuals()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Visual Updates

    func updateAppearance(color: TileColor, special: SpecialType) {
        self.tileColor = color
        self.specialType = special

        let factory = TextureFactory.shared
        if special == .magicCore {
            baseSprite.texture = factory.magicCoreBaseTexture
        } else {
            baseSprite.texture = factory.texture(for: color)
        }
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

            // Flowing golden light shimmer sweeping seamlessly along the stripe direction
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
                        SKAction.moveTo(x: travel, duration: 0.78),
                        SKAction.sequence([
                            SKAction.fadeAlpha(to: 0.78, duration: 0.28),
                            SKAction.fadeAlpha(to: 0.0, duration: 0.50)
                        ])
                    ]),
                    SKAction.moveTo(x: -travel, duration: 0.0),
                    SKAction.wait(forDuration: 0.55)
                ])
                shimmer.run(SKAction.repeatForever(sweep))
            } else {
                shimmer.size = CGSize(width: visualSide * 0.38, height: visualSide * 0.72)
                shimmer.zRotation = .pi / 2.0
                shimmer.position = CGPoint(x: 0, y: -travel)
                let sweep = SKAction.sequence([
                    SKAction.group([
                        SKAction.moveTo(y: travel, duration: 0.78),
                        SKAction.sequence([
                            SKAction.fadeAlpha(to: 0.78, duration: 0.28),
                            SKAction.fadeAlpha(to: 0.0, duration: 0.50)
                        ])
                    ]),
                    SKAction.moveTo(y: -travel, duration: 0.0),
                    SKAction.wait(forDuration: 0.55)
                ])
                shimmer.run(SKAction.repeatForever(sweep))
            }
            specialContainer.addChild(shimmer)

        case .bomb:
            // Crisp beveled golden ring + corner diamond pins
            let ring = SKSpriteNode(texture: factory.bombRingTexture)
            ring.size = CGSize(width: visualSide, height: visualSide)
            ring.zPosition = 1
            specialContainer.addChild(ring)

            // Breathing golden outer aura glow
            let aura = SKSpriteNode(texture: factory.bombAuraTexture)
            aura.size = CGSize(width: tileSize * 1.12, height: tileSize * 1.12)
            aura.blendMode = .add
            aura.alpha = 0.72
            aura.zPosition = 2
            let breathe = SKAction.sequence([
                SKAction.group([
                    SKAction.scale(to: 1.09, duration: 0.65),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.65)
                ]),
                SKAction.group([
                    SKAction.scale(to: 0.96, duration: 0.65),
                    SKAction.fadeAlpha(to: 0.45, duration: 0.65)
                ])
            ])
            breathe.timingMode = .easeInEaseOut
            aura.run(SKAction.repeatForever(breathe))
            specialContainer.addChild(aura)

        case .magicCore:
            // Pure-black & liquid-gold slowly rotating faceted polyhedron
            let outerFacet = SKSpriteNode(texture: factory.magicCoreOuterFacetTexture)
            outerFacet.size = CGSize(width: visualSide * 1.02, height: visualSide * 1.02)
            outerFacet.zPosition = 1
            outerFacet.run(SKAction.repeatForever(SKAction.rotate(byAngle: .pi * 2.0, duration: 6.4)))
            specialContainer.addChild(outerFacet)

            let innerStar = SKSpriteNode(texture: factory.magicCoreInnerStarTexture)
            innerStar.size = CGSize(width: visualSide * 0.92, height: visualSide * 0.92)
            innerStar.zPosition = 2
            innerStar.run(SKAction.repeatForever(SKAction.rotate(byAngle: -.pi * 2.0, duration: 4.2)))

            let pulse = SKAction.sequence([
                SKAction.scale(to: 1.12, duration: 0.85),
                SKAction.scale(to: 0.92, duration: 0.85)
            ])
            pulse.timingMode = .easeInEaseOut
            innerStar.run(SKAction.repeatForever(pulse))
            specialContainer.addChild(innerStar)

            let ambientGlow = SKSpriteNode(texture: factory.softGlowTexture)
            ambientGlow.size = CGSize(width: tileSize * 1.18, height: tileSize * 1.18)
            ambientGlow.blendMode = .add
            ambientGlow.alpha = 0.36
            ambientGlow.zPosition = 0
            specialContainer.addChild(ambientGlow)
        }
    }

    // MARK: - 120Hz Jelly Tactile Animations

    /// Immediate elastic squish on finger contact (scale 0.86 in 0.06s).
    func playPressDown() {
        stopHintBounce()
        jellyContainer.removeAction(forKey: ActionKey.jelly)
        let squish = SKAction.scale(to: 0.86, duration: 0.06)
        squish.timingMode = .easeOut
        jellyContainer.run(squish, withKey: ActionKey.jelly)
    }

    /// Elastic overshoot to 1.08 then settle to 1.0 (or 1.03 when selected).
    func playPressRelease(selected: Bool) {
        jellyContainer.removeAction(forKey: ActionKey.jelly)
        let overshoot = SKAction.scale(to: 1.08, duration: 0.085)
        overshoot.timingMode = .easeOut
        let restScale: CGFloat = selected ? 1.03 : 1.0
        let settle = SKAction.scale(to: restScale, duration: 0.095)
        settle.timingMode = .easeInEaseOut
        jellyContainer.run(SKAction.sequence([overshoot, settle]), withKey: ActionKey.jelly)
    }

    func setSelected(_ selected: Bool, animated: Bool = true) {
        isSelectedTile = selected
        selectionOverlay.removeAction(forKey: ActionKey.selection)

        if selected {
            zPosition = 30
            if animated {
                playPressRelease(selected: true)
            } else {
                jellyContainer.setScale(1.03)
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
                jellyContainer.run(settle, withKey: ActionKey.jelly)
            } else {
                jellyContainer.setScale(1.0)
            }
        }
    }

    /// Touchdown Squash & Stretch: scaleX 1.14 / scaleY 0.84, spring-rebound back to 1.0 within 0.16s.
    func playLandingSquash() {
        jellyContainer.removeAction(forKey: ActionKey.jelly)

        let squash = SKAction.group([
            SKAction.scaleX(to: 1.14, duration: 0.045),
            SKAction.scaleY(to: 0.84, duration: 0.045)
        ])
        squash.timingMode = .easeOut

        let rebound = SKAction.group([
            SKAction.scaleX(to: 0.95, duration: 0.065),
            SKAction.scaleY(to: 1.06, duration: 0.065)
        ])
        rebound.timingMode = .easeInEaseOut

        let settle = SKAction.group([
            SKAction.scaleX(to: 1.0, duration: 0.05),
            SKAction.scaleY(to: 1.0, duration: 0.05)
        ])
        settle.timingMode = .easeOut

        jellyContainer.run(SKAction.sequence([squash, rebound, settle]), withKey: ActionKey.jelly)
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

        // Subtle axis stretch during glide
        let isHorizontal = abs(dx) >= abs(dy)
        let stretch = SKAction.group([
            SKAction.scaleX(to: isHorizontal ? 1.08 : 0.94, duration: duration * 0.45),
            SKAction.scaleY(to: isHorizontal ? 0.94 : 1.08, duration: duration * 0.45)
        ])
        let recover = SKAction.scale(to: 1.0, duration: duration * 0.55)
        recover.timingMode = .easeOut
        jellyContainer.run(SKAction.sequence([stretch, recover]), withKey: ActionKey.jelly)

        let moveSeq: SKAction
        if let completion = completion {
            moveSeq = SKAction.sequence([moveOut, snapBack, SKAction.run(completion)])
        } else {
            moveSeq = SKAction.sequence([moveOut, snapBack])
        }
        run(moveSeq, withKey: ActionKey.movement)
    }

    /// Crisp rubber-band bounce back for invalid swaps.
    func playInvalidBounce(toward neighbor: CGPoint, origin: CGPoint, completion: (() -> Void)? = nil) {
        stopHintBounce()
        removeAction(forKey: ActionKey.movement)

        let dx = neighbor.x - origin.x
        let dy = neighbor.y - origin.y
        let lunge = CGPoint(x: origin.x + dx * 0.36, y: origin.y + dy * 0.36)
        let recoil = CGPoint(x: origin.x - dx * 0.08, y: origin.y - dy * 0.08)

        let outMove = SKAction.move(to: lunge, duration: 0.075)
        outMove.timingMode = .easeOut
        let backMove = SKAction.move(to: recoil, duration: 0.085)
        backMove.timingMode = .easeInEaseOut
        let settleMove = SKAction.move(to: origin, duration: 0.065)
        settleMove.timingMode = .easeOut

        let isHorizontal = abs(dx) >= abs(dy)
        let compress = SKAction.group([
            SKAction.scaleX(to: isHorizontal ? 0.90 : 1.08, duration: 0.075),
            SKAction.scaleY(to: isHorizontal ? 1.08 : 0.90, duration: 0.075)
        ])
        let restore = SKAction.scale(to: 1.0, duration: 0.14)
        restore.timingMode = .easeOut
        jellyContainer.run(SKAction.sequence([compress, restore]), withKey: ActionKey.jelly)

        var actions: [SKAction] = [outMove, backMove, settleMove]
        if let completion = completion {
            actions.append(SKAction.run(completion))
        }
        run(SKAction.sequence(actions), withKey: ActionKey.movement)
    }

    /// Dramatic elastic pop when a special tile is newly forged at a match anchor.
    func playSpecialForgePop() {
        jellyContainer.removeAction(forKey: ActionKey.jelly)
        jellyContainer.setScale(0.28)
        let pop = SKAction.scale(to: 1.22, duration: 0.11)
        pop.timingMode = .easeOut
        let settle = SKAction.scale(to: 1.0, duration: 0.11)
        settle.timingMode = .easeInEaseOut
        jellyContainer.run(SKAction.sequence([pop, settle]), withKey: ActionKey.jelly)
    }

    /// Crisp pop-shrink clear animation before removing the tile from the board.
    func playClearPop(delay: TimeInterval = 0.0, completion: @escaping () -> Void) {
        stopHintBounce()
        jellyContainer.removeAction(forKey: ActionKey.jelly)

        let expand = SKAction.scale(to: 1.15, duration: 0.045)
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
        steps.append(SKAction.removeFromParent())
        jellyContainer.run(SKAction.sequence(steps), withKey: ActionKey.jelly)
    }

    /// Synchronized Q-bouncy breathing micro-hop for 4.5s idle hints.
    func startHintBounce() {
        stopHintBounce()
        let prepare = SKAction.group([
            SKAction.scaleX(to: 1.07, duration: 0.10),
            SKAction.scaleY(to: 0.93, duration: 0.10)
        ])
        let hopUp = SKAction.group([
            SKAction.moveBy(x: 0, y: 4.0, duration: 0.14),
            SKAction.scaleX(to: 0.95, duration: 0.14),
            SKAction.scaleY(to: 1.09, duration: 0.14)
        ])
        hopUp.timingMode = .easeOut

        let land = SKAction.group([
            SKAction.moveBy(x: 0, y: -4.0, duration: 0.14),
            SKAction.scaleX(to: 1.09, duration: 0.14),
            SKAction.scaleY(to: 0.91, duration: 0.14)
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
        jellyContainer.run(SKAction.repeatForever(cycle), withKey: ActionKey.hint)
    }

    func stopHintBounce() {
        if jellyContainer.action(forKey: ActionKey.hint) != nil {
            jellyContainer.removeAction(forKey: ActionKey.hint)
            jellyContainer.position = .zero
            jellyContainer.setScale(isSelectedTile ? 1.03 : 1.0)
        }
    }
}
