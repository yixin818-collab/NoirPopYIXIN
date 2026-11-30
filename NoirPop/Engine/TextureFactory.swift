import SpriteKit
import UIKit

/// Zero-asset procedural `@3x` texture pre-renderer for NOIR POP v2.0.
///
/// Renders plump, high-translucency luminous 3D colored jelly gems with wet crescent highlights,
/// internal same-hue refraction strips, and subtle 25% white candy-core micro-emblems,
/// plus high-contrast specials (Striped, Bomb, Rainbow Crystal Magic Core, Platinum-Rainbow Hyper Nova),
/// translucent diagonal-brushed gold foils, and prismatic VFX particles.
final class TextureFactory {
    static let shared = TextureFactory()

    private let tilePointSize = CGSize(width: 64, height: 64)
    private let renderScale: CGFloat = 3.0

    private var tileTextures: [TileColor: SKTexture] = [:]
    private var jellyDropletTextures: [TileColor: SKTexture] = [:]

    let stripedHOverlay: SKTexture
    let stripedVOverlay: SKTexture
    let shimmerBarTexture: SKTexture
    let bombAuraTexture: SKTexture
    let bombRingTexture: SKTexture
    let bombCoreSparkTexture: SKTexture
    let magicCoreBaseTexture: SKTexture
    let magicCoreOuterFacetTexture: SKTexture
    let magicCoreInnerStarTexture: SKTexture
    let hyperNovaBaseTexture: SKTexture
    let hyperNovaPrismRingTexture: SKTexture
    let hyperNovaCoreTexture: SKTexture

    let singleGoldFoilTexture: SKTexture
    let doubleGoldFoilTexture: SKTexture

    let selectionFrameTexture: SKTexture
    let sparkDiamondGoldTexture: SKTexture
    let sparkDiamondWhiteTexture: SKTexture
    let sparkBarGoldTexture: SKTexture
    let rainbowSparkTextures: [SKTexture]
    let softGlowTexture: SKTexture
    let cellJuiceGlowTexture: SKTexture

    private init() {
        for color in TileColor.allCases {
            tileTextures[color] = TextureFactory.renderJellyTexture(
                color: color,
                size: tilePointSize,
                scale: renderScale
            )
            jellyDropletTextures[color] = TextureFactory.renderJellyDroplet(
                color: color,
                size: CGSize(width: 12, height: 12),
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
            size: CGSize(width: 82, height: 82),
            scale: renderScale
        )
        bombRingTexture = TextureFactory.renderBombRing(
            size: tilePointSize,
            scale: renderScale
        )
        bombCoreSparkTexture = TextureFactory.renderBombCoreSpark(
            size: tilePointSize,
            scale: renderScale
        )

        magicCoreBaseTexture = TextureFactory.renderRainbowCrystalBase(
            size: tilePointSize,
            scale: renderScale
        )
        magicCoreOuterFacetTexture = TextureFactory.renderRainbowCrystalFacet(
            size: tilePointSize,
            scale: renderScale
        )
        magicCoreInnerStarTexture = TextureFactory.renderStarCore(
            size: tilePointSize,
            scale: renderScale,
            tint: UIColor(red: 1.0, green: 0.98, blue: 0.93, alpha: 1.0)
        )

        hyperNovaBaseTexture = TextureFactory.renderHyperNovaBase(
            size: tilePointSize,
            scale: renderScale
        )
        hyperNovaPrismRingTexture = TextureFactory.renderHyperNovaPrismRing(
            size: CGSize(width: 76, height: 76),
            scale: renderScale
        )
        hyperNovaCoreTexture = TextureFactory.renderStarCore(
            size: tilePointSize,
            scale: renderScale,
            tint: UIColor.white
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
            fill: UIColor(red: 0.96, green: 0.82, blue: 0.44, alpha: 1.0),
            highlight: UIColor(red: 1.0, green: 0.97, blue: 0.84, alpha: 1.0),
            size: CGSize(width: 14, height: 14),
            scale: renderScale
        )
        sparkDiamondWhiteTexture = TextureFactory.renderDiamondParticle(
            fill: UIColor(red: 0.98, green: 0.98, blue: 1.0, alpha: 1.0),
            highlight: UIColor.white,
            size: CGSize(width: 12, height: 12),
            scale: renderScale
        )
        sparkBarGoldTexture = TextureFactory.renderBarParticle(
            size: CGSize(width: 14, height: 5),
            scale: renderScale
        )
        let rainbowHues: [UIColor] = [
            UIColor(red: 1.00, green: 0.23, blue: 0.42, alpha: 1.0),
            UIColor(red: 1.00, green: 0.71, blue: 0.13, alpha: 1.0),
            UIColor(red: 0.16, green: 0.90, blue: 0.61, alpha: 1.0),
            UIColor(red: 0.18, green: 0.77, blue: 1.00, alpha: 1.0),
            UIColor(red: 0.74, green: 0.42, blue: 1.00, alpha: 1.0)
        ]
        let scale = renderScale
        rainbowSparkTextures = rainbowHues.map { hue in
            TextureFactory.renderDiamondParticle(
                fill: hue,
                highlight: UIColor.white,
                size: CGSize(width: 14, height: 14),
                scale: scale
            )
        }
        softGlowTexture = TextureFactory.renderSoftGlow(
            size: CGSize(width: 96, height: 96),
            scale: renderScale
        )
        cellJuiceGlowTexture = TextureFactory.renderCellJuiceGlow(
            size: tilePointSize,
            scale: renderScale
        )
    }

    func texture(for color: TileColor) -> SKTexture {
        return tileTextures[color] ?? TextureFactory.renderJellyTexture(
            color: color,
            size: tilePointSize,
            scale: renderScale
        )
    }

    func jellyDropletTexture(for color: TileColor) -> SKTexture {
        return jellyDropletTextures[color] ?? sparkDiamondWhiteTexture
    }

    func jellyTintColor(for color: TileColor) -> UIColor {
        return TextureFactory.palette(for: color).top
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

    private static func renderJellyDroplet(color: TileColor, size: CGSize, scale: CGFloat) -> SKTexture {
        let pal = palette(for: color)
        return makeTexture(size: size, scale: scale) { cg, rect in
            let beadRect = rect.insetBy(dx: 1.2, dy: 1.2)
            let path = UIBezierPath(ovalIn: beadRect)
            cg.saveGState()
            path.addClip()
            drawRadialGradient(
                in: cg,
                colors: [
                    UIColor.white.withAlphaComponent(0.92),
                    pal.top.withAlphaComponent(0.92),
                    pal.bottom.withAlphaComponent(0.85)
                ],
                locations: [0.0, 0.45, 1.0],
                center: CGPoint(x: beadRect.midX - 1.4, y: beadRect.midY - 1.4),
                startRadius: 0.4,
                endRadius: beadRect.width * 0.65
            )
            cg.restoreGState()
        }
    }

    private static func renderCellJuiceGlow(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let insetRect = rect.insetBy(dx: 2.0, dy: 2.0)
            let path = UIBezierPath(roundedRect: insetRect, cornerRadius: 10.0)
            cg.saveGState()
            path.addClip()
            drawRadialGradient(
                in: cg,
                colors: [
                    UIColor.white.withAlphaComponent(0.95),
                    UIColor.white.withAlphaComponent(0.45),
                    UIColor.white.withAlphaComponent(0.0)
                ],
                locations: [0.0, 0.58, 1.0],
                center: CGPoint(x: rect.midX, y: rect.midY),
                startRadius: 2.0,
                endRadius: rect.width * 0.58
            )
            cg.restoreGState()
        }
    }

    // MARK: - CoreGraphics Helpers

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
            cg.drawLinearGradient(
                gradient,
                start: start,
                end: end,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
    }

    private static func drawRadialGradient(
        in cg: CGContext,
        colors: [UIColor],
        locations: [CGFloat],
        center: CGPoint,
        startRadius: CGFloat,
        endRadius: CGFloat
    ) {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let cgColors = colors.map { $0.cgColor } as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: locations) {
            cg.drawRadialGradient(
                gradient,
                startCenter: center,
                startRadius: startRadius,
                endCenter: center,
                endRadius: endRadius,
                options: [.drawsAfterEndLocation]
            )
        }
    }

    // MARK: - 5 Translucent Luminous 3D Jelly Gems

    private struct JellyPalette {
        let top: UIColor
        let bottom: UIColor
        let coreGlow: UIColor
        let deepEdge: UIColor
        let bottomRefract: UIColor
        let lip: UIColor
    }

    private static func palette(for color: TileColor) -> JellyPalette {
        switch color {
        case .pearlWhite:
            // Raspberry Red (#FF3B6B -> #C8184B)
            return JellyPalette(
                top: UIColor(red: 1.000, green: 0.231, blue: 0.420, alpha: 1.0),
                bottom: UIColor(red: 0.784, green: 0.094, blue: 0.294, alpha: 1.0),
                coreGlow: UIColor(red: 1.000, green: 0.620, blue: 0.720, alpha: 0.85),
                deepEdge: UIColor(red: 0.560, green: 0.040, blue: 0.190, alpha: 0.75),
                bottomRefract: UIColor(red: 1.000, green: 0.550, blue: 0.680, alpha: 0.78),
                lip: UIColor(red: 0.480, green: 0.045, blue: 0.175, alpha: 1.0)
            )

        case .obsidianBlack:
            // Amber Gold-Orange (#FFB422 -> #E56B00)
            return JellyPalette(
                top: UIColor(red: 1.000, green: 0.706, blue: 0.133, alpha: 1.0),
                bottom: UIColor(red: 0.898, green: 0.420, blue: 0.000, alpha: 1.0),
                coreGlow: UIColor(red: 1.000, green: 0.900, blue: 0.550, alpha: 0.85),
                deepEdge: UIColor(red: 0.680, green: 0.260, blue: 0.000, alpha: 0.70),
                bottomRefract: UIColor(red: 1.000, green: 0.830, blue: 0.400, alpha: 0.82),
                lip: UIColor(red: 0.560, green: 0.220, blue: 0.000, alpha: 1.0)
            )

        case .blackGold:
            // Mint Lime (#2AE69B -> #0A9B64)
            return JellyPalette(
                top: UIColor(red: 0.165, green: 0.902, blue: 0.608, alpha: 1.0),
                bottom: UIColor(red: 0.039, green: 0.608, blue: 0.392, alpha: 1.0),
                coreGlow: UIColor(red: 0.650, green: 1.000, blue: 0.840, alpha: 0.85),
                deepEdge: UIColor(red: 0.015, green: 0.400, blue: 0.250, alpha: 0.72),
                bottomRefract: UIColor(red: 0.460, green: 0.980, blue: 0.780, alpha: 0.80),
                lip: UIColor(red: 0.018, green: 0.340, blue: 0.220, alpha: 1.0)
            )

        case .whiteGold:
            // Glacier Salt Blue (#2EC5FF -> #006EE6)
            return JellyPalette(
                top: UIColor(red: 0.180, green: 0.773, blue: 1.000, alpha: 1.0),
                bottom: UIColor(red: 0.000, green: 0.431, blue: 0.902, alpha: 1.0),
                coreGlow: UIColor(red: 0.680, green: 0.930, blue: 1.000, alpha: 0.85),
                deepEdge: UIColor(red: 0.000, green: 0.240, blue: 0.620, alpha: 0.75),
                bottomRefract: UIColor(red: 0.460, green: 0.860, blue: 1.000, alpha: 0.82),
                lip: UIColor(red: 0.000, green: 0.210, blue: 0.540, alpha: 1.0)
            )

        case .champagneGold:
            // Kyoho Neon Purple (#BC6CFF -> #6A22D9)
            return JellyPalette(
                top: UIColor(red: 0.737, green: 0.424, blue: 1.000, alpha: 1.0),
                bottom: UIColor(red: 0.416, green: 0.133, blue: 0.851, alpha: 1.0),
                coreGlow: UIColor(red: 0.890, green: 0.730, blue: 1.000, alpha: 0.85),
                deepEdge: UIColor(red: 0.250, green: 0.060, blue: 0.560, alpha: 0.78),
                bottomRefract: UIColor(red: 0.820, green: 0.580, blue: 1.000, alpha: 0.80),
                lip: UIColor(red: 0.230, green: 0.060, blue: 0.490, alpha: 1.0)
            )
        }
    }

    private static func renderJellyTexture(
        color: TileColor,
        size: CGSize,
        scale: CGFloat
    ) -> SKTexture {
        let pal = palette(for: color)

        return makeTexture(size: size, scale: scale) { cg, rect in
            let inset: CGFloat = 3.2
            let lipHeight: CGFloat = 3.4
            let bodyRect = CGRect(
                x: inset,
                y: inset,
                width: rect.width - inset * 2.0,
                height: rect.height - inset * 2.0 - lipHeight
            )
            let lipRect = CGRect(
                x: inset + 0.5,
                y: inset + lipHeight,
                width: rect.width - inset * 2.0 - 1.0,
                height: rect.height - inset * 2.0 - lipHeight
            )
            let radius: CGFloat = 15.5

            // 1. Soft translucent colored thickness lip + gentle drop shadow
            cg.saveGState()
            let lipPath = UIBezierPath(roundedRect: lipRect, cornerRadius: radius)
            cg.setShadow(
                offset: CGSize(width: 0, height: 2.0),
                blur: 3.5,
                color: pal.bottom.withAlphaComponent(0.55).cgColor
            )
            pal.lip.setFill()
            lipPath.fill()
            cg.restoreGState()

            // 2. Plump jelly body: base vertical gradient + translucent radial center self-glow
            let bodyPath = UIBezierPath(roundedRect: bodyRect, cornerRadius: radius)
            cg.saveGState()
            bodyPath.addClip()

            drawLinearGradient(
                in: cg,
                colors: [pal.top, pal.bottom],
                start: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
                end: CGPoint(x: bodyRect.midX, y: bodyRect.maxY)
            )

            // Inner radial self-illumination (clear bright core -> deep saturated outer jelly wall)
            let glowCenter = CGPoint(x: bodyRect.midX, y: bodyRect.midY + 2.0)
            drawRadialGradient(
                in: cg,
                colors: [
                    pal.coreGlow.withAlphaComponent(0.56),
                    pal.top.withAlphaComponent(0.10),
                    pal.deepEdge.withAlphaComponent(0.42)
                ],
                locations: [0.0, 0.54, 1.0],
                center: glowCenter,
                startRadius: 2.0,
                endRadius: bodyRect.width * 0.62
            )

            // 3. Soft same-hue internal bottom refraction caustics band
            let refractRect = CGRect(
                x: bodyRect.minX + 7.5,
                y: bodyRect.maxY - 12.0,
                width: bodyRect.width - 15.0,
                height: 8.5
            )
            let refractPath = UIBezierPath(ovalIn: refractRect)
            cg.saveGState()
            refractPath.addClip()
            drawLinearGradient(
                in: cg,
                colors: [
                    pal.bottomRefract.withAlphaComponent(0.0),
                    pal.bottomRefract.withAlphaComponent(0.75),
                    UIColor.white.withAlphaComponent(0.45)
                ],
                locations: [0.0, 0.60, 1.0],
                start: CGPoint(x: refractRect.midX, y: refractRect.minY),
                end: CGPoint(x: refractRect.midX, y: refractRect.maxY)
            )
            cg.restoreGState()

            // 4. Subtle embedded white candy-core micro-emblem (opacity 0.25)
            drawCandyCoreEmblem(for: color, in: cg, center: CGPoint(x: bodyRect.midX, y: bodyRect.midY + 1.5))

            // 5. Top plump translucent pure-white wet crescent highlight + specular pinpoint dot
            let crescentPath = UIBezierPath()
            let cLeft = bodyRect.minX + 8.5
            let cRight = bodyRect.maxX - 14.0
            let cTop = bodyRect.minY + 3.8
            crescentPath.move(to: CGPoint(x: cLeft, y: cTop + 9.5))
            crescentPath.addQuadCurve(
                to: CGPoint(x: cRight, y: cTop + 2.8),
                controlPoint: CGPoint(x: bodyRect.minX + bodyRect.width * 0.34, y: cTop - 2.2)
            )
            crescentPath.addQuadCurve(
                to: CGPoint(x: cLeft, y: cTop + 9.5),
                controlPoint: CGPoint(x: bodyRect.minX + bodyRect.width * 0.38, y: cTop + 6.2)
            )
            crescentPath.close()

            cg.saveGState()
            crescentPath.addClip()
            drawLinearGradient(
                in: cg,
                colors: [
                    UIColor.white.withAlphaComponent(0.84),
                    UIColor.white.withAlphaComponent(0.24)
                ],
                start: CGPoint(x: bodyRect.midX, y: bodyRect.minY + 2.0),
                end: CGPoint(x: bodyRect.midX, y: bodyRect.minY + 15.0)
            )
            cg.restoreGState()

            // Glossy wet pin-dot on upper right shoulder
            let pinRect = CGRect(x: bodyRect.maxX - 13.5, y: bodyRect.minY + 7.2, width: 4.2, height: 3.4)
            UIColor.white.withAlphaComponent(0.72).setFill()
            UIBezierPath(ovalIn: pinRect).fill()

            cg.restoreGState()

            // 6. Delicate glossy glass-like outer rim
            let rimPath = UIBezierPath(roundedRect: bodyRect.insetBy(dx: 0.7, dy: 0.7), cornerRadius: radius - 0.5)
            UIColor.white.withAlphaComponent(0.32).setStroke()
            rimPath.lineWidth = 1.2
            rimPath.stroke()
        }
    }

    private static func drawCandyCoreEmblem(for color: TileColor, in cg: CGContext, center: CGPoint) {
        cg.saveGState()
        let emblemColor = UIColor.white.withAlphaComponent(0.25)

        switch color {
        case .pearlWhite:
            // Rounded heart (树莓红)
            let w: CGFloat = 17.0
            let h: CGFloat = 15.5
            let heart = UIBezierPath()
            heart.move(to: CGPoint(x: center.x, y: center.y + h * 0.46))
            heart.addCurve(
                to: CGPoint(x: center.x - w * 0.5, y: center.y - h * 0.14),
                controlPoint1: CGPoint(x: center.x - w * 0.46, y: center.y + h * 0.20),
                controlPoint2: CGPoint(x: center.x - w * 0.52, y: center.y + h * 0.02)
            )
            heart.addArc(
                withCenter: CGPoint(x: center.x - w * 0.25, y: center.y - h * 0.16),
                radius: w * 0.25,
                startAngle: .pi,
                endAngle: 0,
                clockwise: true
            )
            heart.addArc(
                withCenter: CGPoint(x: center.x + w * 0.25, y: center.y - h * 0.16),
                radius: w * 0.25,
                startAngle: .pi,
                endAngle: 0,
                clockwise: true
            )
            heart.addCurve(
                to: CGPoint(x: center.x, y: center.y + h * 0.46),
                controlPoint1: CGPoint(x: center.x + w * 0.52, y: center.y + h * 0.02),
                controlPoint2: CGPoint(x: center.x + w * 0.46, y: center.y + h * 0.20)
            )
            heart.close()
            emblemColor.setFill()
            heart.fill()

        case .obsidianBlack:
            // Soft rounded diamond (琥珀金橙)
            let r: CGFloat = 9.2
            let d = UIBezierPath()
            d.move(to: CGPoint(x: center.x, y: center.y - r))
            d.addLine(to: CGPoint(x: center.x + r, y: center.y))
            d.addLine(to: CGPoint(x: center.x, y: center.y + r))
            d.addLine(to: CGPoint(x: center.x - r, y: center.y))
            d.close()
            d.lineJoinStyle = .round
            emblemColor.setFill()
            d.fill()

        case .blackGold:
            // Water droplet (薄荷青柠)
            let r: CGFloat = 7.4
            let drop = UIBezierPath()
            drop.move(to: CGPoint(x: center.x, y: center.y - r * 1.25))
            drop.addCurve(
                to: CGPoint(x: center.x, y: center.y + r * 0.95),
                controlPoint1: CGPoint(x: center.x + r * 1.15, y: center.y - r * 0.10),
                controlPoint2: CGPoint(x: center.x + r * 1.05, y: center.y + r * 0.95)
            )
            drop.addCurve(
                to: CGPoint(x: center.x, y: center.y - r * 1.25),
                controlPoint1: CGPoint(x: center.x - r * 1.05, y: center.y + r * 0.95),
                controlPoint2: CGPoint(x: center.x - r * 1.15, y: center.y - r * 0.10)
            )
            drop.close()
            emblemColor.setFill()
            drop.fill()

        case .whiteGold:
            // 4-point star (冰川海盐)
            let outerR: CGFloat = 10.2
            let innerR: CGFloat = 3.8
            let star = UIBezierPath()
            for i in 0..<8 {
                let angle = CGFloat(i) * (.pi / 4.0) - .pi / 2.0
                let radius = (i % 2 == 0) ? outerR : innerR
                let pt = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
            }
            star.close()
            emblemColor.setFill()
            star.fill()

        case .champagneGold:
            // Double concentric rings (巨峰霓虹紫)
            let outerRing = UIBezierPath(
                ovalIn: CGRect(x: center.x - 9.0, y: center.y - 9.0, width: 18.0, height: 18.0)
            )
            let innerRing = UIBezierPath(
                ovalIn: CGRect(x: center.x - 4.4, y: center.y - 4.4, width: 8.8, height: 8.8)
            )
            emblemColor.setStroke()
            outerRing.lineWidth = 1.8
            outerRing.stroke()
            innerRing.lineWidth = 1.6
            innerRing.stroke()
        }

        cg.restoreGState()
    }

    // MARK: - High-Readability Special Overlays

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
                width: rect.width - inset * 2.0,
                height: rect.height - inset * 2.0 - 3.2
            )
            let clipPath = UIBezierPath(roundedRect: inner, cornerRadius: 14.0)
            cg.saveGState()
            clipPath.addClip()

            // Dark contrast backing strip so bright pure-white laser stripes pop on every vivid jelly color
            let offsets: [CGFloat] = [-11.5, 11.5]
            for offset in offsets {
                let darkBackingRect: CGRect
                if horizontal {
                    darkBackingRect = CGRect(x: inner.minX, y: inner.midY + offset - 3.6, width: inner.width, height: 7.2)
                } else {
                    darkBackingRect = CGRect(x: inner.midX + offset - 3.6, y: inner.minY, width: 7.2, height: inner.height)
                }
                UIColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 0.44).setFill()
                UIBezierPath(rect: darkBackingRect).fill()

                // Pure-white luminous laser core strip
                let whiteLine = UIBezierPath()
                if horizontal {
                    whiteLine.move(to: CGPoint(x: inner.minX + 2, y: inner.midY + offset))
                    whiteLine.addLine(to: CGPoint(x: inner.maxX - 2, y: inner.midY + offset))
                } else {
                    whiteLine.move(to: CGPoint(x: inner.midX + offset, y: inner.minY + 2))
                    whiteLine.addLine(to: CGPoint(x: inner.midX + offset, y: inner.maxY - 2))
                }
                cg.saveGState()
                cg.setShadow(offset: .zero, blur: 3.0, color: UIColor.white.cgColor)
                UIColor.white.withAlphaComponent(0.96).setStroke()
                whiteLine.lineWidth = 2.1
                whiteLine.stroke()
                cg.restoreGState()
            }

            // High-contrast directional arrows/chevrons
            let chev = UIBezierPath()
            chev.lineWidth = 2.4
            chev.lineCapStyle = .round
            chev.lineJoinStyle = .round

            if horizontal {
                chev.move(to: CGPoint(x: inner.minX + 12.5, y: inner.midY - 6.0))
                chev.addLine(to: CGPoint(x: inner.minX + 6.5, y: inner.midY))
                chev.addLine(to: CGPoint(x: inner.minX + 12.5, y: inner.midY + 6.0))
                chev.move(to: CGPoint(x: inner.maxX - 12.5, y: inner.midY - 6.0))
                chev.addLine(to: CGPoint(x: inner.maxX - 6.5, y: inner.midY))
                chev.addLine(to: CGPoint(x: inner.maxX - 12.5, y: inner.midY + 6.0))
            } else {
                chev.move(to: CGPoint(x: inner.midX - 6.0, y: inner.minY + 12.5))
                chev.addLine(to: CGPoint(x: inner.midX, y: inner.minY + 6.5))
                chev.addLine(to: CGPoint(x: inner.midX + 6.0, y: inner.minY + 12.5))
                chev.move(to: CGPoint(x: inner.midX - 6.0, y: inner.maxY - 12.5))
                chev.addLine(to: CGPoint(x: inner.midX, y: inner.maxY - 6.5))
                chev.addLine(to: CGPoint(x: inner.midX + 6.0, y: inner.maxY - 12.5))
            }

            cg.saveGState()
            UIColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 0.55).setStroke()
            chev.lineWidth = 4.4
            chev.stroke()
            cg.setShadow(offset: .zero, blur: 3.5, color: UIColor.white.cgColor)
            UIColor.white.setStroke()
            chev.lineWidth = 2.2
            chev.stroke()
            cg.restoreGState()

            cg.restoreGState()
        }
    }

    private static func renderShimmerBar(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            drawLinearGradient(
                in: cg,
                colors: [
                    UIColor.white.withAlphaComponent(0.0),
                    UIColor.white.withAlphaComponent(0.85),
                    UIColor.white.withAlphaComponent(0.0)
                ],
                start: CGPoint(x: rect.minX, y: rect.midY),
                end: CGPoint(x: rect.maxX, y: rect.midY)
            )
        }
    }

    private static func renderBombAura(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let frameRect = rect.insetBy(dx: 8, dy: 8)
            let path = UIBezierPath(roundedRect: frameRect, cornerRadius: 19.0)
            cg.saveGState()
            cg.setShadow(
                offset: .zero,
                blur: 9.0,
                color: UIColor(red: 1.0, green: 0.86, blue: 0.42, alpha: 0.95).cgColor
            )
            UIColor.white.withAlphaComponent(0.95).setStroke()
            path.lineWidth = 2.6
            path.stroke()
            cg.restoreGState()
        }
    }

    private static func renderBombRing(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let outer = CGRect(x: 4.5, y: 4.5, width: rect.width - 9.0, height: rect.height - 12.2)
            let inner = outer.insetBy(dx: 4.5, dy: 4.5)

            // Dark contrast halo for crisp readability on bright jellies
            let outerPath = UIBezierPath(roundedRect: outer, cornerRadius: 14.0)
            UIColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 0.42).setStroke()
            outerPath.lineWidth = 4.2
            outerPath.stroke()

            cg.saveGState()
            cg.setShadow(offset: .zero, blur: 4.5, color: UIColor(red: 1.0, green: 0.84, blue: 0.36, alpha: 0.95).cgColor)
            UIColor(red: 1.0, green: 0.92, blue: 0.62, alpha: 0.98).setStroke()
            outerPath.lineWidth = 2.1
            outerPath.stroke()

            let innerPath = UIBezierPath(roundedRect: inner, cornerRadius: 10.5)
            UIColor.white.withAlphaComponent(0.90).setStroke()
            innerPath.lineWidth = 1.35
            innerPath.stroke()
            cg.restoreGState()
        }
    }

    private static func renderBombCoreSpark(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY - 1.5)
            drawRadialGradient(
                in: cg,
                colors: [
                    UIColor.white.withAlphaComponent(0.95),
                    UIColor(red: 1.0, green: 0.86, blue: 0.42, alpha: 0.55),
                    UIColor(red: 1.0, green: 0.86, blue: 0.42, alpha: 0.0)
                ],
                locations: [0.0, 0.45, 1.0],
                center: center,
                startRadius: 0.0,
                endRadius: 15.0
            )
            // Crisp white 4-point energy star core
            let star = UIBezierPath()
            for i in 0..<8 {
                let angle = CGFloat(i) * (.pi / 4.0)
                let r: CGFloat = (i % 2 == 0) ? 9.5 : 3.2
                let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
                if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
            }
            star.close()
            UIColor.white.setFill()
            star.fill()
        }
    }

    // MARK: - Rainbow Crystal Magic Core

    private static func renderRainbowCrystalBase(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = rect.width * 0.42
            let circle = UIBezierPath(ovalIn: CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            ))

            cg.saveGState()
            circle.addClip()

            // Dark translucent crystal backing + 6 vivid prismatic rainbow jelly wedges
            UIColor(red: 0.07, green: 0.08, blue: 0.13, alpha: 1.0).setFill()
            UIRectFill(rect)

            let wedgeColors: [UIColor] = [
                UIColor(red: 1.00, green: 0.23, blue: 0.42, alpha: 0.92),
                UIColor(red: 1.00, green: 0.71, blue: 0.13, alpha: 0.92),
                UIColor(red: 0.16, green: 0.90, blue: 0.61, alpha: 0.92),
                UIColor(red: 0.18, green: 0.77, blue: 1.00, alpha: 0.92),
                UIColor(red: 0.74, green: 0.42, blue: 1.00, alpha: 0.92),
                UIColor(red: 1.00, green: 0.36, blue: 0.78, alpha: 0.92)
            ]
            let step = (CGFloat.pi * 2.0) / CGFloat(wedgeColors.count)
            for (idx, col) in wedgeColors.enumerated() {
                let startAngle = CGFloat(idx) * step
                let endAngle = startAngle + step + 0.03
                let wedge = UIBezierPath()
                wedge.move(to: center)
                wedge.addArc(withCenter: center, radius: radius + 2.0, startAngle: startAngle, endAngle: endAngle, clockwise: true)
                wedge.close()
                col.setFill()
                wedge.fill()
            }

            // Glossy crystalline center illumination & top wet reflection
            drawRadialGradient(
                in: cg,
                colors: [
                    UIColor.white.withAlphaComponent(0.92),
                    UIColor.white.withAlphaComponent(0.18),
                    UIColor(red: 0.04, green: 0.05, blue: 0.10, alpha: 0.35)
                ],
                locations: [0.0, 0.45, 1.0],
                center: center,
                startRadius: 1.0,
                endRadius: radius
            )
            cg.restoreGState()

            UIColor.white.withAlphaComponent(0.82).setStroke()
            circle.lineWidth = 1.6
            circle.stroke()
        }
    }

    private static func renderRainbowCrystalFacet(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let outerR: CGFloat = rect.width * 0.39

            let p1 = polygonPath(center: center, radius: outerR, sides: 6, rotation: 0)
            let p2 = polygonPath(center: center, radius: outerR * 0.88, sides: 6, rotation: .pi / 6)

            cg.saveGState()
            cg.setShadow(offset: .zero, blur: 4.5, color: UIColor.white.cgColor)
            UIColor.white.withAlphaComponent(0.92).setStroke()
            p1.lineWidth = 1.5
            p1.stroke()

            UIColor(red: 1.0, green: 0.94, blue: 0.72, alpha: 0.82).setStroke()
            p2.lineWidth = 1.2
            p2.stroke()
            cg.restoreGState()
        }
    }

    // MARK: - Hyper Nova (Platinum-White & Rainbow Prism Core — Trainer Exclusive)

    private static func renderHyperNovaBase(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let outerR: CGFloat = rect.width * 0.43
            let oct = polygonPath(center: center, radius: outerR, sides: 8, rotation: .pi / 8)

            cg.saveGState()
            cg.setShadow(offset: .zero, blur: 8.0, color: UIColor.white.cgColor)
            oct.addClip()

            // Blinding platinum-white core radiating into prismatic rainbow bevel rim
            drawRadialGradient(
                in: cg,
                colors: [
                    UIColor.white,
                    UIColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 1.0),
                    UIColor(red: 0.82, green: 0.93, blue: 1.0, alpha: 1.0),
                    UIColor(red: 0.74, green: 0.46, blue: 1.0, alpha: 0.95)
                ],
                locations: [0.0, 0.48, 0.78, 1.0],
                center: center,
                startRadius: 0.0,
                endRadius: outerR
            )

            // Crisp diagonal prismatic sheen bands across platinum core
            drawLinearGradient(
                in: cg,
                colors: [
                    UIColor(red: 1.00, green: 0.23, blue: 0.42, alpha: 0.42),
                    UIColor(red: 1.00, green: 0.85, blue: 0.30, alpha: 0.38),
                    UIColor(red: 0.16, green: 0.95, blue: 0.68, alpha: 0.40),
                    UIColor(red: 0.18, green: 0.78, blue: 1.00, alpha: 0.45),
                    UIColor(red: 0.74, green: 0.42, blue: 1.00, alpha: 0.45)
                ],
                start: CGPoint(x: rect.minX, y: rect.minY),
                end: CGPoint(x: rect.maxX, y: rect.maxY)
            )
            cg.restoreGState()

            UIColor.white.setStroke()
            oct.lineWidth = 2.2
            oct.stroke()
        }
    }

    private static func renderHyperNovaPrismRing(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let r: CGFloat = rect.width * 0.42

            let colors: [UIColor] = [
                UIColor(red: 1.00, green: 0.23, blue: 0.42, alpha: 0.98),
                UIColor(red: 1.00, green: 0.75, blue: 0.18, alpha: 0.98),
                UIColor(red: 0.16, green: 0.94, blue: 0.64, alpha: 0.98),
                UIColor(red: 0.18, green: 0.80, blue: 1.00, alpha: 0.98),
                UIColor(red: 0.76, green: 0.44, blue: 1.00, alpha: 0.98)
            ]
            let step = (CGFloat.pi * 2.0) / CGFloat(colors.count)
            for (idx, col) in colors.enumerated() {
                let start = CGFloat(idx) * step
                let end = start + step * 0.78
                let arc = UIBezierPath(
                    arcCenter: center,
                    radius: r,
                    startAngle: start,
                    endAngle: end,
                    clockwise: true
                )
                cg.saveGState()
                cg.setShadow(offset: .zero, blur: 5.0, color: col.cgColor)
                col.setStroke()
                arc.lineWidth = 3.0
                arc.lineCapStyle = .round
                arc.stroke()
                cg.restoreGState()
            }

            // Sharp platinum-white diamond prism frame
            let diamond = polygonPath(center: center, radius: r * 0.94, sides: 4, rotation: 0)
            cg.saveGState()
            cg.setShadow(offset: .zero, blur: 4.5, color: UIColor.white.cgColor)
            UIColor.white.withAlphaComponent(0.95).setStroke()
            diamond.lineWidth = 1.6
            diamond.stroke()
            cg.restoreGState()
        }
    }

    private static func renderStarCore(size: CGSize, scale: CGFloat, tint: UIColor) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let rOuter: CGFloat = rect.width * 0.25
            let rInner: CGFloat = rect.width * 0.095

            let star = UIBezierPath()
            for i in 0..<8 {
                let angle = CGFloat(i) * (.pi / 4.0) - .pi / 2.0
                let radius = (i % 2 == 0) ? rOuter : rInner
                let pt = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
            }
            star.close()

            cg.saveGState()
            cg.setShadow(offset: .zero, blur: 6.0, color: tint.cgColor)
            tint.setFill()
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

    // MARK: - Translucent Diagonal-Brushed Gold Foil Underlays

    private static func renderGoldFoil(
        doubleLayer: Bool,
        size: CGSize,
        scale: CGFloat
    ) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let plateRect = rect.insetBy(dx: 1.5, dy: 1.5)
            let path = UIBezierPath(roundedRect: plateRect, cornerRadius: 11.0)

            cg.saveGState()
            path.addClip()

            // Semi-translucent champagne-gold metallic tint (clear & legible without muddying jelly color!)
            drawLinearGradient(
                in: cg,
                colors: doubleLayer
                    ? [
                        UIColor(red: 0.96, green: 0.84, blue: 0.48, alpha: 0.44),
                        UIColor(red: 0.74, green: 0.56, blue: 0.18, alpha: 0.50),
                        UIColor(red: 0.92, green: 0.78, blue: 0.38, alpha: 0.46)
                    ]
                    : [
                        UIColor(red: 0.92, green: 0.78, blue: 0.40, alpha: 0.22),
                        UIColor(red: 0.70, green: 0.54, blue: 0.20, alpha: 0.26)
                    ],
                start: CGPoint(x: plateRect.minX, y: plateRect.minY),
                end: CGPoint(x: plateRect.maxX, y: plateRect.maxY)
            )

            // Fine diagonal brushed-metal lines
            let grain = UIBezierPath()
            grain.lineWidth = doubleLayer ? 0.9 : 0.65
            let spacing: CGFloat = doubleLayer ? 5.2 : 7.0
            var offset: CGFloat = -plateRect.height
            while offset < plateRect.width + plateRect.height {
                grain.move(to: CGPoint(x: plateRect.minX + offset, y: plateRect.minY))
                grain.addLine(to: CGPoint(x: plateRect.minX + offset - plateRect.height, y: plateRect.maxY))
                offset += spacing
            }
            UIColor(red: 1.0, green: 0.94, blue: 0.76, alpha: doubleLayer ? 0.26 : 0.16).setStroke()
            grain.stroke()

            if !doubleLayer {
                // Delicate hairline fracture cracks for single-layer gold foil
                let cracks = UIBezierPath()
                cracks.move(to: CGPoint(x: plateRect.minX + 7, y: plateRect.minY + 13))
                cracks.addLine(to: CGPoint(x: plateRect.midX - 4, y: plateRect.midY - 5))
                cracks.addLine(to: CGPoint(x: plateRect.midX + 9, y: plateRect.midY + 5))
                cracks.addLine(to: CGPoint(x: plateRect.maxX - 8, y: plateRect.maxY - 12))

                cracks.move(to: CGPoint(x: plateRect.midX - 4, y: plateRect.midY - 5))
                cracks.addLine(to: CGPoint(x: plateRect.minX + 16, y: plateRect.maxY - 7))

                UIColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 0.65).setStroke()
                cracks.lineWidth = 1.4
                cracks.stroke()

                cg.translateBy(x: 0.7, y: 0.6)
                UIColor(red: 1.0, green: 0.95, blue: 0.78, alpha: 0.50).setStroke()
                cracks.lineWidth = 0.75
                cracks.stroke()
            }
            cg.restoreGState()

            // Crisp translucent champagne-gold border frame (double thick frame for doubleGold)
            if doubleLayer {
                UIColor(red: 0.98, green: 0.87, blue: 0.54, alpha: 0.94).setStroke()
                path.lineWidth = 2.6
                path.stroke()

                let innerRim = UIBezierPath(roundedRect: plateRect.insetBy(dx: 3.8, dy: 3.8), cornerRadius: 8.2)
                UIColor(red: 1.0, green: 0.94, blue: 0.76, alpha: 0.55).setStroke()
                innerRim.lineWidth = 1.0
                innerRim.stroke()
            } else {
                UIColor(red: 0.94, green: 0.80, blue: 0.42, alpha: 0.76).setStroke()
                path.lineWidth = 1.6
                path.stroke()
            }
        }
    }

    // MARK: - Selection Reticle & Particles

    private static func renderSelectionFrame(size: CGSize, scale: CGFloat) -> SKTexture {
        return makeTexture(size: size, scale: scale) { cg, rect in
            let r = rect.insetBy(dx: 4.5, dy: 4.5)
            let cornerLen: CGFloat = 13.0
            let path = UIBezierPath()
            path.lineWidth = 2.5
            path.lineCapStyle = .round
            path.lineJoinStyle = .round

            path.move(to: CGPoint(x: r.minX, y: r.minY + cornerLen))
            path.addLine(to: CGPoint(x: r.minX, y: r.minY))
            path.addLine(to: CGPoint(x: r.minX + cornerLen, y: r.minY))

            path.move(to: CGPoint(x: r.maxX - cornerLen, y: r.minY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.minY + cornerLen))

            path.move(to: CGPoint(x: r.minX, y: r.maxY - cornerLen))
            path.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            path.addLine(to: CGPoint(x: r.minX + cornerLen, y: r.maxY))

            path.move(to: CGPoint(x: r.maxX - cornerLen, y: r.maxY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - cornerLen))

            cg.saveGState()
            cg.setShadow(offset: .zero, blur: 5.5, color: UIColor.white.withAlphaComponent(0.95).cgColor)
            UIColor.white.setStroke()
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
                    UIColor(red: 1.0, green: 0.96, blue: 0.80, alpha: 1.0),
                    UIColor(red: 0.86, green: 0.70, blue: 0.24, alpha: 1.0)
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
            drawRadialGradient(
                in: cg,
                colors: [
                    UIColor.white.withAlphaComponent(0.95),
                    UIColor(red: 0.96, green: 0.84, blue: 0.48, alpha: 0.38),
                    UIColor(red: 0.96, green: 0.84, blue: 0.48, alpha: 0.0)
                ],
                locations: [0.0, 0.44, 1.0],
                center: center,
                startRadius: 0,
                endRadius: radius
            )
        }
    }
}
