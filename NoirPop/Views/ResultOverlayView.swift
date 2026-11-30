import SwiftUI

/// Outcome displayed when a campaign level ends (Victory with 1-3 stars or Out-of-Moves).
struct CampaignOutcome: Equatable {
    let levelID: Int
    let levelTitle: String
    let isVictory: Bool
    let score: Int
    let starsEarned: Int
    let hasNextLevel: Bool
}

/// Minimalist frosted-glass settlement card with 1-3 gold stars, monospaced score, and `by.YIXIN` footer.
struct ResultOverlayView: View {
    let outcome: CampaignOutcome
    let onNextLevel: () -> Void
    let onReplay: () -> Void
    let onReturnHome: () -> Void

    @State private var revealedStars: Int = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                VStack(spacing: 6) {
                    Text(outcome.levelTitle)
                        .font(.system(size: 11, weight: .regular))
                        .tracking(3)
                        .foregroundColor(NoirTheme.champagneLight.opacity(0.68))

                    Text(outcome.isVictory ? "STAGE CLEAR" : "OUT OF MOVES")
                        .font(.system(size: 22, weight: .light, design: .serif))
                        .tracking(5)
                        .foregroundStyle(NoirTheme.goldGradient)
                }

                if outcome.isVictory {
                    HStack(spacing: 14) {
                        ForEach(1...3, id: \.self) { starIndex in
                            let filled = starIndex <= revealedStars
                            Image(systemName: filled ? "star.fill" : "star")
                                .font(.system(size: starIndex == 2 ? 32 : 26, weight: .light))
                                .foregroundStyle(
                                    filled
                                        ? AnyShapeStyle(NoirTheme.goldGradient)
                                        : AnyShapeStyle(Color.white.opacity(0.22))
                                )
                                .scaleEffect(filled ? 1.0 : 0.85)
                                .offset(y: starIndex == 2 ? -5 : 0)
                                .animation(.spring(response: 0.34, dampingFraction: 0.62), value: revealedStars)
                        }
                    }
                    .padding(.vertical, 6)
                }

                VStack(spacing: 4) {
                    Text("FINAL SCORE")
                        .font(.system(size: 10, weight: .regular))
                        .tracking(2.5)
                        .foregroundColor(NoirTheme.mutedSlate)

                    Text("\(outcome.score)")
                        .font(.system(size: 32, weight: .light))
                        .monospacedDigit()
                        .foregroundColor(NoirTheme.ivoryWhite)
                }

                Rectangle()
                    .fill(NoirTheme.goldGradient)
                    .frame(height: 0.6)
                    .opacity(0.30)

                VStack(spacing: 10) {
                    if outcome.isVictory && outcome.hasNextLevel {
                        Button {
                            HapticManager.shared.playTileSelect()
                            onNextLevel()
                        } label: {
                            Text("下一关")
                                .font(.system(size: 14, weight: .medium))
                                .tracking(4)
                                .foregroundColor(NoirTheme.background)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(NoirTheme.goldHorizontalGradient)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        HapticManager.shared.playTileSelect()
                        onReplay()
                    } label: {
                        Text(outcome.isVictory ? "再玩一次" : "重新挑战")
                            .font(.system(size: 13, weight: .medium))
                            .tracking(3)
                            .foregroundColor(NoirTheme.champagneLight)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.white.opacity(0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(NoirTheme.goldGradient, lineWidth: 0.85)
                                    .opacity(0.75)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        HapticManager.shared.playTileSelect()
                        onReturnHome()
                    } label: {
                        Text("返回主页")
                            .font(.system(size: 12, weight: .light))
                            .tracking(3)
                            .foregroundColor(NoirTheme.ivoryWhite.opacity(0.72))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                }

                ByYixinWatermark(style: .staticFooter)
                    .padding(.top, 2)
            }
            .padding(26)
            .frame(maxWidth: 326)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 14)
                        .fill(NoirTheme.background.opacity(0.82))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(NoirTheme.goldGradient, lineWidth: 0.95)
                    .opacity(0.6)
            )
            .shadow(color: Color.black.opacity(0.7), radius: 30, x: 0, y: 14)
            .padding(.horizontal, 24)
        }
        .onAppear {
            guard outcome.isVictory else { return }
            revealedStars = 0
            for idx in 1...outcome.starsEarned {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(idx) * 0.22) {
                    revealedStars = idx
                    HapticManager.shared.playTileSelect()
                    SoundSynthEngine.shared.playComboPop(comboIndex: idx + 2)
                }
            }
        }
    }
}
