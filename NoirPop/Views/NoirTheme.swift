import SpriteKit
import SwiftUI
import UIKit

/// Shared NOIR POP v2.0 midnight dark-glass & champagne-gold design tokens.
enum NoirTheme {
    static let background = Color(red: 0x0D / 255.0, green: 0x0F / 255.0, blue: 0x16 / 255.0)
    static let surface = Color(red: 0x14 / 255.0, green: 0x18 / 255.0, blue: 0x24 / 255.0)
    static let champagneLight = Color(red: 0xF4 / 255.0, green: 0xE0 / 255.0, blue: 0xAE / 255.0)
    static let champagneGold = Color(red: 0xD4 / 255.0, green: 0xAF / 255.0, blue: 0x37 / 255.0)
    static let champagneDeep = Color(red: 0x9A / 255.0, green: 0x79 / 255.0, blue: 0x26 / 255.0)
    static let ivoryWhite = Color(red: 0xF5 / 255.0, green: 0xF2 / 255.0, blue: 0xEA / 255.0)
    static let mutedSlate = Color(red: 0x8E / 255.0, green: 0x94 / 255.0, blue: 0xA6 / 255.0)

    static var goldGradient: LinearGradient {
        LinearGradient(
            colors: [champagneLight, champagneGold, champagneDeep],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var goldHorizontalGradient: LinearGradient {
        LinearGradient(
            colors: [champagneDeep, champagneLight, champagneGold],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    static var rainbowGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 1.00, green: 0.23, blue: 0.42),
                Color(red: 1.00, green: 0.71, blue: 0.13),
                Color(red: 0.16, green: 0.90, blue: 0.61),
                Color(red: 0.18, green: 0.77, blue: 1.00),
                Color(red: 0.74, green: 0.42, blue: 1.00)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

/// Restrained `by.YIXIN` signature watermark adhering strictly to the 3 placement styles.
struct ByYixinWatermark: View {
    enum Style {
        /// Silent footer on Home, Pause/Settings, and Result cards (10pt, tracking 3, opacity 0.55).
        case staticFooter
        /// Ultra-subtle engraving below the 8x8 board (9pt, opacity 0.18).
        case boardEngraving
    }

    let style: Style

    var body: some View {
        switch style {
        case .staticFooter:
            Text("by.YIXIN")
                .font(.system(size: 10, weight: .regular))
                .tracking(3)
                .foregroundColor(NoirTheme.champagneGold.opacity(0.55))
        case .boardEngraving:
            Text("by.YIXIN")
                .font(.system(size: 9, weight: .light))
                .tracking(2.5)
                .foregroundColor(NoirTheme.champagneGold.opacity(0.18))
        }
    }
}

/// Highlight flash `by.YIXIN` badge with champagne-gold light sweep (shown on Combo >= 4 or dual combo,
/// holds 1.4s and fades softly, gated externally by a 15-second cooldown).
struct ByYixinHighlightFlash: View {
    let isVisible: Bool
    @State private var sweepOffset: CGFloat = -60

    var body: some View {
        Text("by.YIXIN")
            .font(.system(size: 10, weight: .medium))
            .tracking(2.6)
            .foregroundStyle(NoirTheme.goldHorizontalGradient)
            .overlay(
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color.white.opacity(0.85),
                        Color.clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 24)
                .offset(x: sweepOffset)
                .mask(
                    Text("by.YIXIN")
                        .font(.system(size: 10, weight: .medium))
                        .tracking(2.6)
                )
            )
            .opacity(isVisible ? 0.92 : 0.0)
            .scaleEffect(isVisible ? 1.0 : 0.94)
            .animation(.easeInOut(duration: 0.28), value: isVisible)
            .onChange(of: isVisible) { showing in
                if showing {
                    sweepOffset = -55
                    withAnimation(.easeInOut(duration: 0.95)) {
                        sweepOffset = 55
                    }
                }
            }
    }
}

/// Subtle drifting gold-and-ivory ambient dust particles for the Home screen.
struct NoirAmbientParticlesView: View {
    private struct DustSpec {
        let xPhase: Double
        let yStart: Double
        let speed: Double
        let radius: CGFloat
        let alpha: Double
        let isGold: Bool
    }

    private let specs: [DustSpec] = (0..<26).map { idx in
        let d = Double(idx)
        return DustSpec(
            xPhase: (d * 0.371).truncatingRemainder(dividingBy: 1.0),
            yStart: (d * 0.618).truncatingRemainder(dividingBy: 1.0),
            speed: 0.014 + (d * 0.0031).truncatingRemainder(dividingBy: 0.022),
            radius: idx % 4 == 0 ? 1.8 : 1.15,
            alpha: 0.12 + (d * 0.047).truncatingRemainder(dividingBy: 0.24),
            isGold: idx % 3 != 0
        )
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for (index, spec) in specs.enumerated() {
                    let yProgress = (spec.yStart - elapsed * spec.speed).truncatingRemainder(dividingBy: 1.0)
                    let normalizedY = yProgress < 0 ? yProgress + 1.0 : yProgress
                    let sway = sin(elapsed * 0.45 + Double(index) * 1.1) * 14.0
                    let px = spec.xPhase * Double(size.width) + sway
                    let py = normalizedY * Double(size.height)

                    let twinkle = 0.65 + 0.35 * sin(elapsed * 1.2 + Double(index))
                    let color = spec.isGold
                        ? NoirTheme.champagneLight.opacity(spec.alpha * twinkle)
                        : NoirTheme.ivoryWhite.opacity(spec.alpha * 0.7 * twinkle)

                    let rect = CGRect(
                        x: px - Double(spec.radius),
                        y: py - Double(spec.radius),
                        width: Double(spec.radius * 2.0),
                        height: Double(spec.radius * 2.0)
                    )
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// UIKit-backed `SKView` locked at 120Hz for smooth ProMotion physics.
struct SpriteKitBoardView: UIViewRepresentable {
    let scene: GameScene

    func makeUIView(context: Context) -> SKView {
        let skView = SKView()
        skView.preferredFramesPerSecond = 120
        skView.ignoresSiblingOrder = true
        skView.allowsTransparency = false
        skView.backgroundColor = UIColor(red: 0x0D / 255.0, green: 0x0F / 255.0, blue: 0x16 / 255.0, alpha: 1.0)
        skView.presentScene(scene)
        return skView
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        if uiView.scene !== scene {
            uiView.presentScene(scene)
        }
        if uiView.preferredFramesPerSecond != 120 {
            uiView.preferredFramesPerSecond = 120
        }
    }
}
