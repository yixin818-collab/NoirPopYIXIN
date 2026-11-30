import SwiftUI

/// Minimalist luxury landing screen with drifting gold dust, campaign continuation,
/// 20-level selector modal, endless mode entry, settings button, and `by.YIXIN` footer.
struct HomeView: View {
    @ObservedObject var progress: ProgressStore
    let onStartMode: (GameMode) -> Void
    let onOpenSettings: () -> Void

    @State private var showLevelPicker: Bool = false
    @State private var showTrainerUnlockedToast: Bool = false

    var body: some View {
        ZStack {
            NoirTheme.background
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    NoirTheme.champagneGold.opacity(0.09),
                    Color.clear
                ],
                center: .center,
                startRadius: 16,
                endRadius: 310
            )
            .ignoresSafeArea()

            NoirAmbientParticlesView()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Top Bar with Settings Icon
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(NoirTheme.goldGradient)
                        Text("\(progress.totalStarsEarned) / \(progress.maxPossibleStars)")
                            .font(.system(size: 11, weight: .light))
                            .monospacedDigit()
                            .tracking(1.5)
                            .foregroundColor(NoirTheme.champagneLight.opacity(0.75))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.03))
                    )
                    .overlay(
                        Capsule()
                            .stroke(NoirTheme.goldGradient, lineWidth: 0.65)
                            .opacity(0.35)
                    )

                    Spacer()

                    Button {
                        HapticManager.shared.playTileSelect()
                        SoundSynthEngine.shared.playSelect()
                        onOpenSettings()
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 16, weight: .light))
                            .foregroundColor(NoirTheme.champagneLight.opacity(0.86))
                            .frame(width: 38, height: 38)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.03))
                            )
                            .overlay(
                                Circle()
                                    .stroke(NoirTheme.goldGradient, lineWidth: 0.75)
                                    .opacity(0.45)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 22)
                .padding(.top, 10)

                Spacer()

                // Brand Emblem & Title
                VStack(spacing: 22) {
                    emblemView

                    VStack(spacing: 12) {
                        Text("NOIR POP")
                            .font(.system(size: 34, weight: .light, design: .serif))
                            .tracking(11)
                            .foregroundStyle(NoirTheme.goldGradient)

                        Rectangle()
                            .fill(NoirTheme.goldGradient)
                            .frame(width: 72, height: 0.75)
                            .opacity(0.5)

                        Text("黑 白 金 · 极 简 消 除")
                            .font(.system(size: 10, weight: .light))
                            .tracking(4)
                            .foregroundColor(NoirTheme.ivoryWhite.opacity(0.46))
                    }
                }

                Spacer()

                // Dual Mode Action Buttons
                VStack(spacing: 14) {
                    let currentLevel = LevelConfig.level(id: progress.highestUnlockedLevel)

                    // Mode 1: Campaign Continue CTA
                    Button {
                        HapticManager.shared.playTileSelect()
                        SoundSynthEngine.shared.playSelect()
                        onStartMode(.campaign(levelID: currentLevel.id))
                    } label: {
                        VStack(spacing: 4) {
                            Text("金箔关卡挑战")
                                .font(.system(size: 15, weight: .medium))
                                .tracking(4)
                                .foregroundColor(NoirTheme.background)

                            Text("第 \(currentLevel.id) 关 · \(currentLevel.title)")
                                .font(.system(size: 10, weight: .regular))
                                .tracking(2)
                                .foregroundColor(NoirTheme.background.opacity(0.76))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(NoirTheme.goldHorizontalGradient)
                        )
                        .shadow(color: NoirTheme.champagneGold.opacity(0.24), radius: 14, x: 0, y: 6)
                    }
                    .buttonStyle(.plain)

                    // Level Select Sub-button
                    Button {
                        HapticManager.shared.playTileSelect()
                        SoundSynthEngine.shared.playSelect()
                        showLevelPicker = true
                    } label: {
                        HStack(spacing: 8) {
                            Text("选择关卡 (1–20)")
                                .font(.system(size: 12, weight: .light))
                                .tracking(2.5)
                                .foregroundColor(NoirTheme.champagneLight.opacity(0.88))

                            Image(systemName: "square.grid.2x2")
                                .font(.system(size: 11, weight: .light))
                                .foregroundColor(NoirTheme.champagneGold.opacity(0.85))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.white.opacity(0.03))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(NoirTheme.goldGradient, lineWidth: 0.75)
                                .opacity(0.55)
                        )
                    }
                    .buttonStyle(.plain)

                    // Mode 2: Endless Mode CTA
                    Button {
                        HapticManager.shared.playTileSelect()
                        SoundSynthEngine.shared.playSelect()
                        onStartMode(.endless)
                    } label: {
                        VStack(spacing: 4) {
                            Text("无尽爽玩模式")
                                .font(.system(size: 14, weight: .regular))
                                .tracking(4)
                                .foregroundColor(NoirTheme.ivoryWhite)

                            Text(progress.endlessHighScore > 0 ? "最高纪录 \(progress.endlessHighScore)" : "无步数限制 · 畅享连击")
                                .font(.system(size: 10, weight: .light))
                                .monospacedDigit()
                                .tracking(2)
                                .foregroundColor(NoirTheme.champagneLight.opacity(0.62))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.white.opacity(0.025))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(NoirTheme.goldGradient, lineWidth: 0.8)
                                .opacity(0.50)
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 28)

                Spacer()
                    .frame(height: 36)

                ByYixinWatermark(style: .staticFooter)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 18)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if TrainerState.shared.registerSecretWatermarkTap() {
                            HapticManager.shared.playTrainerUnlocked()
                            SoundSynthEngine.shared.playMagicCombo(isUltimate: false)
                            showTrainerUnlockedToast = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
                                showTrainerUnlockedToast = false
                            }
                        }
                    }
                    .padding(.bottom, 8)
            }

            if showTrainerUnlockedToast {
                VStack {
                    HStack(spacing: 8) {
                        Text("⚡")
                        Text("钟奕欣无敌上帝手册已解锁 · 局内右上角点击 ⚡ 开启")
                            .font(.system(size: 11.5, weight: .medium))
                            .tracking(1.0)
                            .foregroundColor(NoirTheme.ivoryWhite)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        Capsule()
                            .fill(.ultraThinMaterial)
                            .overlay(Capsule().fill(NoirTheme.background.opacity(0.76)))
                    )
                    .overlay(
                        Capsule()
                            .stroke(NoirTheme.rainbowGradient, lineWidth: 0.9)
                            .opacity(0.75)
                    )
                    .padding(.top, 58)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
            }

            if showLevelPicker {
                levelPickerOverlay
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showLevelPicker)
        .animation(.easeInOut(duration: 0.28), value: showTrainerUnlockedToast)
    }

    private var emblemView: some View {
        ZStack {
            Rectangle()
                .stroke(NoirTheme.goldGradient, lineWidth: 0.9)
                .frame(width: 50, height: 50)
                .rotationEffect(.degrees(45))
                .opacity(0.45)

            Rectangle()
                .stroke(NoirTheme.goldGradient, lineWidth: 1.3)
                .frame(width: 32, height: 32)
                .rotationEffect(.degrees(45))

            Rectangle()
                .fill(NoirTheme.ivoryWhite.opacity(0.92))
                .frame(width: 9, height: 9)
                .rotationEffect(.degrees(45))
        }
        .frame(width: 74, height: 74)
    }

    private var levelPickerOverlay: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture {
                    showLevelPicker = false
                }

            VStack(spacing: 18) {
                HStack {
                    Text("金箔关卡 · 20 阶")
                        .font(.system(size: 15, weight: .light, design: .serif))
                        .tracking(4)
                        .foregroundStyle(NoirTheme.goldGradient)

                    Spacer()

                    Button {
                        showLevelPicker = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .light))
                            .foregroundColor(NoirTheme.ivoryWhite.opacity(0.75))
                            .frame(width: 28, height: 28)
                            .overlay(
                                Circle()
                                    .stroke(NoirTheme.goldGradient, lineWidth: 0.7)
                                    .opacity(0.45)
                            )
                    }
                    .buttonStyle(.plain)
                }

                let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(LevelConfig.allLevels) { level in
                        let unlocked = progress.isUnlocked(levelID: level.id)
                        let earned = progress.stars(for: level.id)

                        Button {
                            guard unlocked else { return }
                            HapticManager.shared.playTileSelect()
                            SoundSynthEngine.shared.playSelect()
                            showLevelPicker = false
                            onStartMode(.campaign(levelID: level.id))
                        } label: {
                            VStack(spacing: 5) {
                                if unlocked {
                                    Text(String(format: "%02d", level.id))
                                        .font(.system(size: 15, weight: .light))
                                        .monospacedDigit()
                                        .foregroundColor(NoirTheme.ivoryWhite)

                                    HStack(spacing: 2) {
                                        ForEach(1...3, id: \.self) { starIdx in
                                            Image(systemName: starIdx <= earned ? "star.fill" : "star")
                                                .font(.system(size: 7.5))
                                                .foregroundColor(
                                                    starIdx <= earned
                                                        ? NoirTheme.champagneGold
                                                        : Color.white.opacity(0.22)
                                                )
                                        }
                                    }
                                } else {
                                    Image(systemName: "lock")
                                        .font(.system(size: 12, weight: .light))
                                        .foregroundColor(Color.white.opacity(0.24))
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(
                                        unlocked
                                            ? Color.white.opacity(level.id == progress.highestUnlockedLevel ? 0.08 : 0.03)
                                            : Color.white.opacity(0.015)
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(
                                        NoirTheme.goldGradient,
                                        lineWidth: level.id == progress.highestUnlockedLevel ? 1.1 : 0.6
                                    )
                                    .opacity(unlocked ? (level.id == progress.highestUnlockedLevel ? 0.85 : 0.35) : 0.12)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!unlocked)
                    }
                }

                ByYixinWatermark(style: .staticFooter)
                    .padding(.top, 2)
            }
            .padding(22)
            .frame(maxWidth: 344)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 14)
                        .fill(NoirTheme.background.opacity(0.84))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(NoirTheme.goldGradient, lineWidth: 0.9)
                    .opacity(0.55)
            )
            .padding(.horizontal, 20)
        }
    }
}
