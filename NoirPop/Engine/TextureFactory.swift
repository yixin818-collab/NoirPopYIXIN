import SpriteKit
import UIKit

/// Zero-asset procedural `@3x` texture pre-renderer for NOIR POP.
///
/// Pre-renders high-contrast luxury monochrome & champagne-gold tile textures,
/// watch-dial micro-emblems, special overlays, gold-foil underlays, and geometric VFX particles
/// using `UIGraphicsImageRenderer` at startup for locked 120Hz SpriteKit performance.
final class TextureFactory {
    static let shared = TextureFactory()

    private let tilePointSize = CGSize(width: 64, height: 64)
    private let renderScale: CGFloat = 3.0

    private var tileTextures: [TileColor: SKTexture] = [:]

    let stripedHOverlay: SKTexture
    let stripedVOverlay: SKTexture
    let shimmerBarTexture: SKTexture
    let bombAuraTexture: SKTexture
    let bombRingTexture: SKTexture
    let magicCoreBaseTexture: SKTexture
    let magicCoreOuterFacetTexture: SKTexture
    let magicCoreInnerStarTexture: SKTexture

    let singleGoldFoilTexture: SKTexture
    let doubleGoldFoilTexture: SKTexture

    let selectionFrameTexture: SKTexture
    let sparkDiamondGoldTexture: SKTexture
    let sparkDiamondWhiteTexture: SKTexture
    let sparkBarGoldTexture: SKTexture
    let softGlowTexture: SKTexture

    private init() {
        for color in TileColor.allCases {
            tileTextures[color] = TextureFactory.renderTileTexture(
                color: color,
                size: tilePointSize,
                scale: renderScale
            )
        }

        stripedHOverlay = TextureFactory.renderStripedOverlay(
            horizontal: true,
            size: tilePointSize,
            scale: renderScale
        )
        stripedVOverlay = TextureFactory.renderStripedOverlay(
            horizontal: false,
            size: tilePointSize,
            scale: renderScale
        )
        shimmerBarTexture = TextureFactory.renderShimmerBar(
            size: CGSize(width: 24, height: 64),
            scale: renderScale
        )
        bombAuraTexture = TextureFactory.renderBombAura(
            size: CGSize(width: 80, height: 80),
            scale: renderScale
        )
        bombRingTexture = TextureFactory.renderBombRing(
            size: tilePointSize,
            scale: renderScale
        )
        magicCoreBaseTexture = TextureFactory.renderMagicCoreBase(
            size: tilePointSize,
            scale: renderScale
        )
        magicCoreOuterFacetTexture = TextureFactory.renderMagicCoreOuterFacet(
            size: tilePointSize,
            scale: renderScale
        )
        magicCoreInnerStarTexture = TextureFactory.renderMagicCoreInnerStar(
            size: tilePointSize,
            scale: renderScale
        )

        singleGoldFoilTexture = TextureFactory.renderGoldFoil(
            doubleLayer: false,
            size: tilePointSize,
            scale: renderScale
        )
        doubleGoldFoilTexture = TextureFactory.renderGoldFoil(
            doubleLayer: true,
            size: tilePointSize,
            scale: renderScale
        )

        selectionFrameTexture = TextureFactory.renderSelectionFrame(
            size: CGSize(width: 72, height: 72),
            scale: renderScale
        )
        sparkDiamondGoldTexture = TextureFactory.renderDiamondParticle(
            fill: UIColor(red: 0.90, green: 0.77, blue: 0.44, alpha: 1.0),
            highlight: UIColor(red: 0.99, green: 0.95, blue: 0.80, alpha: 1.0),
            size: CGSize(width: 14, height: 14),
            scale: renderScale
        )
        sparkDiamondWhiteTexture = TextureFactory.renderDiamondParticle(
            fill: UIColor(red: 0.97, green: 0.96, blue: 0.92, alpha: 1.0),
            highlight: UIColor.white,
            size: CGSize(width: 12, height: 12),
            scale: renderScale
        )
        sparkBarGoldTexture = TextureFactory.renderBarParticle(
            size: CGSize(width: 14, height: 5),
            scale: renderScale
        )
        softGlowTexture = TextureFactory.renderSoftGlow(
            size: CGSize(width: 96, height: 96),
            scale: renderScale
        )
    }

    func texture(for color: TileColor) -> SKTexture {
        return tileTextures[color] ?? TextureFactory.renderTileTexture(
            color: color,
            size: tilePointSize,
            scale: renderScale
        )
    }

    func foilTexture(for foil: CellFoil) -> SKTexture? {
        switch foil {
        case .none:
            return nil
        case .singleGold:
            return singleGoldFoilTexture
        case .doubleGold:
            return doubleGoldFoilTexture
        }
    }

    // MARK: - Renderer Helper

    private static func makeTexture(
        size: CGSize,
        scale: CGFloat,
        draw: (CGContext, CGRect) -> Void
    ) -> SKTexture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            draw(ctx.cgContext, CGRect(origin: .zero, size: size))
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }

    private static func drawLinearGradient(
        in cg: CGContext,
        colors: [UIColor],
        locations: [CGFloat]? = nil,
        start: CGPoint,
        end: CGPoint
    ) {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let cgColors = colors.map { $0.cgColor } as CFArray
        let gradient: CGGradient?
        if let locations = locations {
            gradient = CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: locations)
        } else {
            gradient = CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: nil)
        }
        if let gradient = gradient {
            cg.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    // MARK: - 5 High-Contrast Monochrome & Gold Tiles

    private static func renderTileTexture(
        color: TileColor,
        size: CGSize,
        scale: CGFloat
    ) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let inset: CGFloat = 3.0
            let lipHeight: CGFloat = 3.2
            let bodyRect = CGRect(
                x: inset,
                y: inset,
                width: rect.width - inset * 2,
                height: rect.height - inset * 2 - lipHeight
            )
            let lipRect = CGRect(
                x: inset,
                y: inset + lipHeight,
                width: rect.width - inset * 2,
                height: rect.height - inset * 2 - lipHeight
            )
            let radius: CGFloat = 11.5

            // Palette per tile type
            let topColor: UIColor
            let bottomColor: UIColor
            let lipColor: UIColor
            let rimColor: UIColor
            let topSheenAlpha: CGFloat

            switch color {
            case .pearlWhite:
                topColor = UIColor(red: 0.99, green: 0.985, blue: 0.97, alpha: 1.0)
                bottomColor = UIColor(red: 0.90, green: 0.89, blue: 0.86, alpha: 1.0)
                lipColor = UIColor(red: 0.74, green: 0.72, blue: 0.68, alpha: 1.0)
                rimColor = UIColor(red: 0.82, green: 0.81, blue: 0.79, alpha: 0.95)
                topSheenAlpha = 0.55

            case .obsidianBlack:
                topColor = UIColor(red: 0.19, green: 0.19, blue: 0.22, alpha: 1.0)
                bottomColor = UIColor(red: 0.08, green: 0.08, blue: 0.10, alpha: 1.0)
                lipColor = UIColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 1.0)
                rimColor = UIColor(red: 0.34, green: 0.34, blue: 0.39, alpha: 0.85)
                topSheenAlpha = 0.14

            case .blackGold:
                topColor = UIColor(red: 0.10, green: 0.095, blue: 0.105, alpha: 1.0)
                bottomColor = UIColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1.0)
                lipColor = UIColor(red: 0.48, green: 0.38, blue: 0.13, alpha: 0.90)
                rimColor = UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1.0) // #D4AF37
                topSheenAlpha = 0.10

            case .whiteGold:
                topColor = UIColor(red: 0.98, green: 0.96, blue: 0.91, alpha: 1.0)
                bottomColor = UIColor(red: 0.91, green: 0.86, blue: 0.75, alpha: 1.0)
                lipColor = UIColor(red: 0.72, green: 0.61, blue: 0.38, alpha: 1.0)
                rimColor = UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1.0) // #D4AF37
                topSheenAlpha = 0.42

            case .champagneGold:
                topColor = UIColor(red: 0.94, green: 0.85, blue: 0.61, alpha: 1.0)
                bottomColor = UIColor(red: 0.72, green: 0.56, blue: 0.25, alpha: 1.0)
                lipColor = UIColor(red: 0.49, green: 0.36, blue: 0.12, alpha: 1.0)
                rimColor = UIColor(red: 0.98, green: 0.93, blue: 0.76, alpha: 0.85)
                topSheenAlpha = 0.34
            }

            // 1. Soft bottom 3D thickness lip
            cg.saveGState()
            let lipPath = UIBezierPath(roundedRect: lipRect, cornerRadius: radius)
            cg.setShadow(
                offset: CGSize(width: 0, height: 1.5),
                blur: 2.5,
                color: UIColor.black.withAlphaComponent(0.45).cgColor
            )
            lipColor.setFill()
            lipPath.fill()
            cg.restoreGState()

            // 2. Main rounded tile body with vertical luxury gradient
            let bodyPath = UIBezierPath(roundedRect: bodyRect, cornerRadius: radius)
            cg.saveGState()
            bodyPath.addClip()
            drawLinearGradient(
                in: cg,
                colors: [topColor, bottomColor],
                start: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
                end: CGPoint(x: bodyRect.midX, y: bodyRect.maxY)
            )

            // 3. Top faceted specular highlight band (ceramic / obsidian / brushed satin feel)
            let sheenRect = CGRect(
                x: bodyRect.minX,
                y: bodyRect.minY,
                width: bodyRect.width,
                height: bodyRect.height * (color == .obsidianBlack ? 0.38 : 0.44)
            )
            drawLinearGradient(
                in: cg,
                colors: [
                    UIColor.white.withAlphaComponent(topSheenAlpha),
                    UIColor.white.withAlphaComponent(0.0)
                ],
                start: CGPoint(x: sheenRect.midX, y: sheenRect.minY),
                end: CGPoint(x: sheenRect.midX, y: sheenRect.maxY)
            )

            // Extra subtle diagonal facet sheen for obsidianBlack & brushed lines for champagneGold
            if color == .obsidianBlack {
                cg.saveGState()
                let facetPath = UIBezierPath()
                facetPath.move(to: CGPoint(x: bodyRect.minX, y: bodyRect.minY))
                facetPath.addLine(to: CGPoint(x: bodyRect.maxX, y: bodyRect.minY))
                facetPath.addLine(to: CGPoint(x: bodyRect.maxX, y: bodyRect.minY + bodyRect.height * 0.24))
                facetPath.addLine(to: CGPoint(x: bodyRect.minX, y: bodyRect.minY + bodyRect.height * 0.46))
                facetPath.close()
                UIColor.white.withAlphaComponent(0.065).setFill()
                facetPath.fill()
                cg.restoreGState()
            } else if color == .champagneGold {
                // Subtle diagonal metallic satin band
                drawLinearGradient(
                    in: cg,
                    colors: [
                        UIColor.white.withAlphaComponent(0.0),
                        UIColor.white.withAlphaComponent(0.22),
                        UIColor.white.withAlphaComponent(0.0)
                    ],
                    locations: [0.15, 0.48, 0.85],
                    start: CGPoint(x: bodyRect.minX, y: bodyRect.minY),
                    end: CGPoint(x: bodyRect.maxX, y: bodyRect.maxY)
                )
            }
            cg.restoreGState()

            // 4. Outer rim highlight stroke
            let rimStrokeWidth: CGFloat = (color == .blackGold) ? 1.9 : 1.15
            let rimPath = UIBezierPath(
                roundedRect: bodyRect.insetBy(dx: rimStrokeWidth * 0.5, dy: rimStrokeWidth * 0.5),
                cornerRadius: radius - rimStrokeWidth * 0.4
            )
            rimColor.setStroke()
            rimPath.lineWidth = rimStrokeWidth
            rimPath.stroke()

            // Top micro-highlight line for crisp 3D bevel
            cg.saveGState()
            let topEdgePath = UIBezierPath()
            topEdgePath.move(to: CGPoint(x: bodyRect.minX + radius * 0.8, y: bodyRect.minY + 1.0))
            topEdgePath.addLine(to: CGPoint(x: bodyRect.maxX - radius * 0.8, y: bodyRect.minY + 1.0))
            UIColor.white.withAlphaComponent(color == .obsidianBlack || color == .blackGold ? 0.18 : 0.72).setStroke()
            topEdgePath.lineWidth = 0.8
            topEdgePath.stroke()
            cg.restoreGState()

            // 5. Watch-dial minimalist geometric micro-emblem per color
            let center = CGPoint(x: bodyRect.midX, y: bodyRect.midY)
            switch color {
            case .pearlWhite:
                // Centered deep charcoal solid dot
                let dotRadius: CGFloat = 5.4
                let dotRect = CGRect(
                    x: center.x - dotRadius,
                    y: center.y - dotRadius,
                    width: dotRadius * 2,
                    height: dotRadius * 2
                )
                UIColor(red: 0.11, green: 0.11, blue: 0.13, alpha: 0.94).setFill()
                UIBezierPath(ovalIn: dotRect).fill()

                // Delicate faint outer ring halo for haute-horlogerie polish
                let ringRect = dotRect.insetBy(dx: -3.2, dy: -3.2)
                UIColor(red: 0.55, green: 0.54, blue: 0.52, alpha: 0.28).setStroke()
                let halo = UIBezierPath(ovalIn: ringRect)
                halo.lineWidth = 0.8
                halo.stroke()

            case .obsidianBlack:
                // Centered ultra-fine light-gray hollow square
                let side: CGFloat = 15.0
                let sqRect = CGRect(
                    x: center.x - side * 0.5,
                    y: center.y - side * 0.5,
                    width: side,
                    height: side
                )
                let sqPath = UIBezierPath(roundedRect: sqRect, cornerRadius: 1.5)
                UIColor(red: 0.78, green: 0.78, blue: 0.83, alpha: 0.88).setStroke()
                sqPath.lineWidth = 1.45
                sqPath.stroke()

            case .blackGold:
                // Centered brushed-gold solid diamond
                let r: CGFloat = 9.8
                let diamond = UIBezierPath()
                diamond.move(to: CGPoint(x: center.x, y: center.y - r))
                diamond.addLine(to: CGPoint(x: center.x + r, y: center.y))
                diamond.addLine(to: CGPoint(x: center.x, y: center.y + r))
                diamond.addLine(to: CGPoint(x: center.x - r, y: center.y))
                diamond.close()

                cg.saveGState()
                diamond.addClip()
                drawLinearGradient(
                    in: cg,
                    colors: [
                        UIColor(red: 0.97, green: 0.90, blue: 0.68, alpha: 1.0),
                        UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1.0),
                        UIColor(red: 0.62, green: 0.47, blue: 0.14, alpha: 1.0)
                    ],
                    start: CGPoint(x: center.x - r, y: center.y - r),
                    end: CGPoint(x: center.x + r, y: center.y + r)
                )
                cg.restoreGState()

                UIColor(red: 0.99, green: 0.94, blue: 0.78, alpha: 0.65).setStroke()
                diamond.lineWidth = 0.75
                diamond.stroke()

            case .whiteGold:
                // Refined inner second thin gold border
                let innerBorderRect = bodyRect.insetBy(dx: 4.5, dy: 4.5)
                let innerBorder = UIBezierPath(roundedRect: innerBorderRect, cornerRadius: radius - 3.6)
                UIColor(red: 0.79, green: 0.63, blue: 0.25, alpha: 0.88).setStroke()
                innerBorder.lineWidth = 1.0
                innerBorder.stroke()

                // Centered thin gold hollow circle ring
                let ringR: CGFloat = 8.4
                let ringRect = CGRect(
                    x: center.x - ringR,
                    y: center.y - ringR,
                    width: ringR * 2,
                    height: ringR * 2
                )
                let ringPath = UIBezierPath(ovalIn: ringRect)
                UIColor(red: 0.76, green: 0.59, blue: 0.19, alpha: 0.98).setStroke()
                ringPath.lineWidth = 2.0
                ringPath.stroke()

            case .champagneGold:
                // Centered deep-black minimalist solid triangle (upward watch index)
                let triR: CGFloat = 9.0
                let tri = UIBezierPath()
                tri.move(to: CGPoint(x: center.x, y: center.y - triR * 0.92))
                tri.addLine(to: CGPoint(x: center.x + triR * 0.95, y: center.y + triR * 0.74))
                tri.addLine(to: CGPoint(x: center.x - triR * 0.95, y: center.y + triR * 0.74))
                tri.close()
                UIColor(red: 0.08, green: 0.08, blue: 0.10, alpha: 0.94).setFill()
                tri.fill()

                UIColor(red: 0.99, green: 0.94, blue: 0.78, alpha: 0.35).setStroke()
                tri.lineWidth = 0.7
                tri.stroke()
            }
        }
    }

    // MARK: - Special Overlays

    private static func renderStripedOverlay(
        horizontal: Bool,
        size: CGSize,
        scale: CGFloat
    ) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let inset: CGFloat = 4.0
            let inner = CGRect(
                x: inset,
                y: inset,
                width: rect.width - inset * 2,
                height: rect.height - inset * 2 - 3.0
            )
            let clipPath = UIBezierPath(roundedRect: inner, cornerRadius: 10.5)
            cg.saveGState()
            clipPath.addClip()

            let goldBright = UIColor(red: 1.0, green: 0.94, blue: 0.74, alpha: 0.92)
            let goldCore = UIColor(red: 0.88, green: 0.72, blue: 0.28, alpha: 0.95)

            // Draw two sleek luminous gold directional laser bands
            let offsets: [CGFloat] = [-13.0, 13.0]
            for offset in offsets {
                let bandRect: CGRect
                if horizontal {
                    bandRect = CGRect(x: inner.minX, y: inner.midY + offset - 2.0, width: inner.width, height: 4.0)
                    drawLinearGradient(
                        in: cg,
                        colors: [goldCore.withAlphaComponent(0.15), goldBright, goldCore.withAlphaComponent(0.15)],
                        start: CGPoint(x: bandRect.minX, y: bandRect.midY),
                        end: CGPoint(x: bandRect.maxX, y: bandRect.midY)
                    )
                } else {
                    bandRect = CGRect(x: inner.midX + offset - 2.0, y: inner.minY, width: 4.0, height: inner.height)
                    drawLinearGradient(
                        in: cg,
                        colors: [goldCore.withAlphaComponent(0.15), goldBright, goldCore.withAlphaComponent(0.15)],
                        start: CGPoint(x: bandRect.midX, y: bandRect.minY),
                        end: CGPoint(x: bandRect.midX, y: bandRect.maxY)
                    )
                }
                // Crisp ivory core line inside each gold band
                let line = UIBezierPath()
                if horizontal {
                    line.move(to: CGPoint(x: inner.minX + 3, y: inner.midY + offset))
                    line.addLine(to: CGPoint(x: inner.maxX - 3, y: inner.midY + offset))
                } else {
                    line.move(to: CGPoint(x: inner.midX + offset, y: inner.minY + 3))
                    line.addLine(to: CGPoint(x: inner.midX + offset, y: inner.maxY - 3))
                }
                UIColor(red: 1.0, green: 0.98, blue: 0.90, alpha: 0.92).setStroke()
                line.lineWidth = 1.15
                line.stroke()
            }

            // Crisp directional chevrons on the edges so orientation is unmistakable at a glance
            let chevronColor = UIColor(red: 1.0, green: 0.96, blue: 0.80, alpha: 0.98)
            chevronColor.setStroke()
            let chev = UIBezierPath()
            chev.lineWidth = 2.1
            chev.lineCapStyle = .round
            chev.lineJoinStyle = .round

            if horizontal {
                // Left chevron '<'
                chev.move(to: CGPoint(x: inner.minX + 11.5, y: inner.midY - 5.5))
                chev.addLine(to: CGPoint(x: inner.minX + 6.0, y: inner.midY))
                chev.addLine(to: CGPoint(x: inner.minX + 11.5, y: inner.midY + 5.5))
                // Right chevron '>'
                chev.move(to: CGPoint(x: inner.maxX - 11.5, y: inner.midY - 5.5))
                chev.addLine(to: CGPoint(x: inner.maxX - 6.0, y: inner.midY))
                chev.addLine(to: CGPoint(x: inner.maxX - 11.5, y: inner.midY + 5.5))
            } else {
                // Top chevron '^'
                chev.move(to: CGPoint(x: inner.midX - 5.5, y: inner.minY + 11.5))
                chev.addLine(to: CGPoint(x: inner.midX, y: inner.minY + 6.0))
                chev.addLine(to: CGPoint(x: inner.midX + 5.5, y: inner.minY + 11.5))
                // Bottom chevron 'v'
                chev.move(to: CGPoint(x: inner.midX - 5.5, y: inner.maxY - 11.5))
                chev.addLine(to: CGPoint(x: inner.midX, y: inner.maxY - 6.0))
                chev.addLine(to: CGPoint(x: inner.midX + 5.5, y: inner.maxY - 11.5))
            }
            cg.setShadow(offset: .zero, blur: 3.0, color: goldCore.cgColor)
            chev.stroke()
            cg.restoreGState()
        }
    }

    private static func renderShimmerBar(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            drawLinearGradient(
                in: cg,
                colors: [
                    UIColor(red: 1.0, green: 0.94, blue: 0.72, alpha: 0.0),
                    UIColor(red: 1.0, green: 0.96, blue: 0.82, alpha: 0.65),
                    UIColor(red: 1.0, green: 0.94, blue: 0.72, alpha: 0.0)
                ],
                start: CGPoint(x: rect.minX, y: rect.midY),
                end: CGPoint(x: rect.maxX, y: rect.midY)
            )
        }
    }

    private static func renderBombAura(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let frameRect = rect.insetBy(dx: 7, dy: 7)
            let path = UIBezierPath(roundedRect: frameRect, cornerRadius: 15.0)
            cg.saveGState()
            cg.setShadow(
                offset: .zero,
                blur: 8.5,
                color: UIColor(red: 0.96, green: 0.80, blue: 0.34, alpha: 0.95).cgColor
            )
            UIColor(red: 0.99, green: 0.90, blue: 0.60, alpha: 0.92).setStroke()
            path.lineWidth = 2.4
            path.stroke()
            cg.restoreGState()
        }
    }

    private static func renderBombRing(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let inner = CGRect(
                x: 4.5,
                y: 4.5,
                width: rect.width - 9.0,
                height: rect.height - 12.0
            )
            let outerPath = UIBezierPath(roundedRect: inner, cornerRadius: 10.0)
            cg.saveGState()
            cg.setShadow(
                offset: .zero,
                blur: 4.0,
                color: UIColor(red: 0.95, green: 0.78, blue: 0.30, alpha: 0.9).cgColor
            )
            UIColor(red: 0.96, green: 0.83, blue: 0.44, alpha: 0.96).setStroke()
            outerPath.lineWidth = 2.2
            outerPath.stroke()

            // Corner diamond pins signifying 3x3 explosive power
            let pins: [CGPoint] = [
                CGPoint(x: inner.minX + 6, y: inner.minY + 6),
                CGPoint(x: inner.maxX - 6, y: inner.minY + 6),
                CGPoint(x: inner.minX + 6, y: inner.maxY - 6),
                CGPoint(x: inner.maxX - 6, y: inner.maxY - 6)
            ]
            UIColor(red: 1.0, green: 0.96, blue: 0.84, alpha: 0.98).setFill()
            for p in pins {
                let d = UIBezierPath()
                d.move(to: CGPoint(x: p.x, y: p.y - 3.2))
                d.addLine(to: CGPoint(x: p.x + 3.2, y: p.y))
                d.addLine(to: CGPoint(x: p.x, y: p.y + 3.2))
                d.addLine(to: CGPoint(x: p.x - 3.2, y: p.y))
                d.close()
                d.fill()
            }
            cg.restoreGState()
        }
    }

    // MARK: - Magic Core (Pure Black + Flowing Gold Polyhedron)

    private static func renderMagicCoreBase(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = rect.width * 0.41
            let poly = polygonPath(center: center, radius: radius, sides: 8, rotation: .pi / 8)

            cg.saveGState()
            cg.setShadow(
                offset: .zero,
                blur: 6.0,
                color: UIColor(red: 0.88, green: 0.72, blue: 0.28, alpha: 0.65).cgColor
            )
            UIColor(red: 0.05, green: 0.05, blue: 0.07, alpha: 1.0).setFill()
            poly.fill()
            cg.restoreGState()

            cg.saveGState()
            poly.addClip()
            drawLinearGradient(
                in: cg,
                colors: [
                    UIColor(red: 0.18, green: 0.16, blue: 0.14, alpha: 1.0),
                    UIColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1.0)
                ],
                start: CGPoint(x: rect.minX, y: rect.minY),
                end: CGPoint(x: rect.maxX, y: rect.maxY)
            )
            cg.restoreGState()

            UIColor(red: 0.86, green: 0.71, blue: 0.30, alpha: 0.92).setStroke()
            poly.lineWidth = 1.6
            poly.stroke()
        }
    }

    private static func renderMagicCoreOuterFacet(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let outerR: CGFloat = rect.width * 0.37
            let innerR: CGFloat = rect.width * 0.22

            let sq1 = polygonPath(center: center, radius: outerR, sides: 4, rotation: 0)
            let sq2 = polygonPath(center: center, radius: outerR, sides: 4, rotation: .pi / 4)

            cg.saveGState()
            cg.setShadow(
                offset: .zero,
                blur: 4.0,
                color: UIColor(red: 0.94, green: 0.80, blue: 0.38, alpha: 0.85).cgColor
            )
            UIColor(red: 0.94, green: 0.80, blue: 0.42, alpha: 0.95).setStroke()
            sq1.lineWidth = 1.6
            sq1.stroke()

            UIColor(red: 0.78, green: 0.61, blue: 0.20, alpha: 0.88).setStroke()
            sq2.lineWidth = 1.3
            sq2.stroke()

            // Facet spokes
            let spokes = UIBezierPath()
            for i in 0..<8 {
                let angle = CGFloat(i) * (.pi / 4.0)
                spokes.move(to: CGPoint(x: center.x + cos(angle) * innerR, y: center.y + sin(angle) * innerR))
                spokes.addLine(to: CGPoint(x: center.x + cos(angle) * outerR, y: center.y + sin(angle) * outerR))
            }
            UIColor(red: 0.98, green: 0.90, blue: 0.65, alpha: 0.65).setStroke()
            spokes.lineWidth = 0.9
            spokes.stroke()
            cg.restoreGState()
        }
    }

    private static func renderMagicCoreInnerStar(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let rOuter: CGFloat = rect.width * 0.21
            let rInner: CGFloat = rect.width * 0.085

            let star = UIBezierPath()
            for i in 0..<8 {
                let angle = CGFloat(i) * (.pi / 4.0) - .pi / 2.0
                let radius = (i % 2 == 0) ? rOuter : rInner
                let pt = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
            }
            star.close()

            cg.saveGState()
            cg.setShadow(
                offset: .zero,
                blur: 5.0,
                color: UIColor(red: 1.0, green: 0.95, blue: 0.78, alpha: 0.95).cgColor
            )
            UIColor(red: 1.0, green: 0.97, blue: 0.88, alpha: 1.0).setFill()
            star.fill()
            cg.restoreGState()
        }
    }

    private static func polygonPath(
        center: CGPoint,
        radius: CGFloat,
        sides: Int,
        rotation: CGFloat
    ) -> UIBezierPath {
        let path = UIBezierPath()
        for i in 0..<sides {
            let angle = rotation + CGFloat(i) * (2.0 * .pi / CGFloat(sides))
            let pt = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.close()
        return path
    }

    // MARK: - Gold Foil Underlays (Single Cracked vs Double Heavy Plate)

    private static func renderGoldFoil(
        doubleLayer: Bool,
        size: CGSize,
        scale: CGFloat
    ) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let plateRect = rect.insetBy(dx: 1.6, dy: 1.6)
            let path = UIBezierPath(roundedRect: plateRect, cornerRadius: 9.0)

            cg.saveGState()
            path.addClip()
            if doubleLayer {
                // Heavy brushed champagne-gold armor plate
                drawLinearGradient(
                    in: cg,
                    colors: [
                        UIColor(red: 0.88, green: 0.75, blue: 0.42, alpha: 0.78),
                        UIColor(red: 0.67, green: 0.52, blue: 0.21, alpha: 0.84),
                        UIColor(red: 0.82, green: 0.68, blue: 0.34, alpha: 0.80)
                    ],
                    locations: [0.0, 0.52, 1.0],
                    start: CGPoint(x: plateRect.minX, y: plateRect.minY),
                    end: CGPoint(x: plateRect.maxX, y: plateRect.maxY)
                )

                // Subtle brushed horizontal metallic grain lines
                UIColor.white.withAlphaComponent(0.11).setStroke()
                let grain = UIBezierPath()
                grain.lineWidth = 0.6
                var y = plateRect.minY + 4.0
                while y < plateRect.maxY - 3.0 {
                    grain.move(to: CGPoint(x: plateRect.minX + 3, y: y))
                    grain.addLine(to: CGPoint(x: plateRect.maxX - 3, y: y))
                    y += 4.5
                }
                grain.stroke()
            } else {
                // Thinner translucent single-layer gold leaf with crack texture
                drawLinearGradient(
                    in: cg,
                    colors: [
                        UIColor(red: 0.84, green: 0.70, blue: 0.34, alpha: 0.38),
                        UIColor(red: 0.60, green: 0.46, blue: 0.18, alpha: 0.44)
                    ],
                    start: CGPoint(x: plateRect.minX, y: plateRect.minY),
                    end: CGPoint(x: plateRect.maxX, y: plateRect.maxY)
                )

                // Hairline fracture cracks indicating 1 remaining layer
                let cracks = UIBezierPath()
                cracks.move(to: CGPoint(x: plateRect.minX + 6, y: plateRect.minY + 12))
                cracks.addLine(to: CGPoint(x: plateRect.midX - 4, y: plateRect.midY - 6))
                cracks.addLine(to: CGPoint(x: plateRect.midX + 8, y: plateRect.midY + 4))
                cracks.addLine(to: CGPoint(x: plateRect.maxX - 7, y: plateRect.maxY - 14))

                cracks.move(to: CGPoint(x: plateRect.midX - 4, y: plateRect.midY - 6))
                cracks.addLine(to: CGPoint(x: plateRect.minX + 16, y: plateRect.maxY - 8))

                cracks.move(to: CGPoint(x: plateRect.midX + 8, y: plateRect.midY + 4))
                cracks.addLine(to: CGPoint(x: plateRect.maxX - 14, y: plateRect.minY + 9))

                UIColor(red: 0.08, green: 0.06, blue: 0.03, alpha: 0.68).setStroke()
                cracks.lineWidth = 1.35
                cracks.stroke()

                // Bright edge highlight along fracture
                cg.translateBy(x: 0.8, y: 0.6)
                UIColor(red: 1.0, green: 0.94, blue: 0.74, alpha: 0.42).setStroke()
                cracks.lineWidth = 0.75
                cracks.stroke()
            }
            cg.restoreGState()

            // Outer chamfered gold rim
            if doubleLayer {
                UIColor(red: 0.96, green: 0.86, blue: 0.56, alpha: 0.95).setStroke()
                path.lineWidth = 2.1
                path.stroke()

                let innerRim = UIBezierPath(roundedRect: plateRect.insetBy(dx: 3.5, dy: 3.5), cornerRadius: 6.5)
                UIColor(red: 0.40, green: 0.29, blue: 0.09, alpha: 0.75).setStroke()
                innerRim.lineWidth = 1.0
                innerRim.stroke()
            } else {
                UIColor(red: 0.88, green: 0.74, blue: 0.36, alpha: 0.72).setStroke()
                path.lineWidth = 1.2
                path.stroke()
            }
        }
    }

    // MARK: - Selection Reticle & VFX Particles

    private static func renderSelectionFrame(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let r = rect.insetBy(dx: 4.5, dy: 4.5)
            let cornerLen: CGFloat = 13.0
            let path = UIBezierPath()
            path.lineWidth = 2.4
            path.lineCapStyle = .round
            path.lineJoinStyle = .round

            // Top-left bracket
            path.move(to: CGPoint(x: r.minX, y: r.minY + cornerLen))
            path.addLine(to: CGPoint(x: r.minX, y: r.minY))
            path.addLine(to: CGPoint(x: r.minX + cornerLen, y: r.minY))

            // Top-right bracket
            path.move(to: CGPoint(x: r.maxX - cornerLen, y: r.minY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.minY + cornerLen))

            // Bottom-left bracket
            path.move(to: CGPoint(x: r.minX, y: r.maxY - cornerLen))
            path.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            path.addLine(to: CGPoint(x: r.minX + cornerLen, y: r.maxY))

            // Bottom-right bracket
            path.move(to: CGPoint(x: r.maxX - cornerLen, y: r.maxY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - cornerLen))

            cg.saveGState()
            cg.setShadow(
                offset: .zero,
                blur: 4.5,
                color: UIColor(red: 0.96, green: 0.82, blue: 0.42, alpha: 0.92).cgColor
            )
            UIColor(red: 0.99, green: 0.93, blue: 0.74, alpha: 1.0).setStroke()
            path.stroke()
            cg.restoreGState()
        }
    }

    private static func renderDiamondParticle(
        fill: UIColor,
        highlight: UIColor,
        size: CGSize,
        scale: CGFloat
    ) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let cx = rect.midX
            let cy = rect.midY
            let r = min(rect.width, rect.height) * 0.44
            let d = UIBezierPath()
            d.move(to: CGPoint(x: cx, y: cy - r))
            d.addLine(to: CGPoint(x: cx + r, y: cy))
            d.addLine(to: CGPoint(x: cx, y: cy + r))
            d.addLine(to: CGPoint(x: cx - r, y: cy))
            d.close()

            cg.saveGState()
            d.addClip()
            drawLinearGradient(
                in: cg,
                colors: [highlight, fill],
                start: CGPoint(x: cx - r, y: cy - r),
                end: CGPoint(x: cx + r, y: cy + r)
            )
            cg.restoreGState()
        }
    }

    private static func renderBarParticle(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let r = rect.insetBy(dx: 0.8, dy: 0.8)
            let p = UIBezierPath(roundedRect: r, cornerRadius: 1.2)
            cg.saveGState()
            p.addClip()
            drawLinearGradient(
                in: cg,
                colors: [
                    UIColor(red: 1.0, green: 0.95, blue: 0.78, alpha: 1.0),
                    UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1.0)
                ],
                start: CGPoint(x: r.minX, y: r.minY),
                end: CGPoint(x: r.maxX, y: r.maxY)
            )
            cg.restoreGState()
        }
    }

    private static func renderSoftGlow(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius = min(rect.width, rect.height) * 0.5
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let colors = [
                UIColor(red: 1.0, green: 0.95, blue: 0.78, alpha: 0.95).cgColor,
                UIColor(red: 0.88, green: 0.72, blue: 0.28, alpha: 0.35).cgColor,
                UIColor(red: 0.88, green: 0.72, blue: 0.28, alpha: 0.0).cgColor
            ] as CFArray
            let locations: [CGFloat] = [0.0, 0.42, 1.0]
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
                cg.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: radius,
                    options: []
                )
            }
        }
    }
}
