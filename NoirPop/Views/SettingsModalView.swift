import SwiftUI

/// Minimalist frosted-glass Settings / Pause modal with live-preview 3-tier haptic selector,
/// sound toggle, optional in-game Restart / Home actions, and silent `by.YIXIN` footer.
struct SettingsModalView: View {
    let isInGame: Bool
    let onClose: () -> Void
    var onRestart: (() -> Void)? = nil
    var onReturnHome: (() -> Void)? = nil

    @ObservedObject private var trainer = TrainerState.shared
    @State private var isSoundEnabled: Bool = SoundSynthEngine.shared.isEnabled
    @State private var isHapticEnabled: Bool = HapticManager.shared.isEnabled
    @State private var selectedIntensity: HapticIntensity = HapticManager.shared.intensity
    @State private var isMotionJiggleEnabled: Bool = MotionJiggleController.isEnabled
    @State private var showUnlockNotice: Bool = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.68)
                .ignoresSafeArea()
                .onTapGesture {
                    onClose()
                }

            VStack(spacing: 20) {
                // Header
                HStack {
                    Text(isInGame ? "暂停 · 设置" : "设置")
                        .font(.system(size: 16, weight: .light, design: .serif))
                        .tracking(5)
                        .foregroundStyle(NoirTheme.goldGradient)

                    Spacer()

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .light))
                            .foregroundColor(NoirTheme.ivoryWhite.opacity(0.75))
                            .frame(width: 30, height: 30)
                            .overlay(
                                Circle()
                                    .stroke(NoirTheme.goldGradient, lineWidth: 0.7)
                                    .opacity(0.45)
                            )
                    }
                    .buttonStyle(.plain)
                }

                Rectangle()
                    .fill(NoirTheme.goldGradient)
                    .frame(height: 0.6)
                    .opacity(0.32)

                // Sound Toggle Row
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("程序化音效")
                            .font(.system(size: 13, weight: .regular))
                            .tracking(1.5)
                            .foregroundColor(NoirTheme.ivoryWhite)
                        Text("遵循静音键 · 不打断背景音乐")
                            .font(.system(size: 10, weight: .light))
                            .foregroundColor(NoirTheme.mutedSlate)
                    }

                    Spacer()

                    Toggle("", isOn: $isSoundEnabled)
                        .labelsHidden()
                        .tint(NoirTheme.champagneGold)
                        .onChange(of: isSoundEnabled) { enabled in
                            SoundSynthEngine.shared.isEnabled = enabled
                            if enabled {
                                SoundSynthEngine.shared.playSelect()
                            }
                        }
                }

                // Haptic Master Toggle + 3-Tier Live Preview Switcher
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("触感震动")
                                .font(.system(size: 13, weight: .regular))
                                .tracking(1.5)
                                .foregroundColor(NoirTheme.ivoryWhite)
                            Text("切换档位将即时试震")
                                .font(.system(size: 10, weight: .light))
                                .foregroundColor(NoirTheme.mutedSlate)
                        }

                        Spacer()

                        Toggle("", isOn: $isHapticEnabled)
                            .labelsHidden()
                            .tint(NoirTheme.champagneGold)
                            .onChange(of: isHapticEnabled) { enabled in
                                HapticManager.shared.isEnabled = enabled
                                if enabled {
                                    HapticManager.shared.playTileSelect()
                                }
                            }
                    }

                    HStack(spacing: 8) {
                        ForEach(HapticIntensity.allCases) { tier in
                            let isSelected = (selectedIntensity == tier)
                            Button {
                                selectedIntensity = tier
                                HapticManager.shared.intensity = tier
                                if !isHapticEnabled {
                                    isHapticEnabled = true
                                    HapticManager.shared.isEnabled = true
                                }
                                // Immediate crisp preview haptic for blind tuning on device
                                HapticManager.shared.playMatchClearWave(tileCount: 3, comboIndex: 2)
                                SoundSynthEngine.shared.playSelect()
                            } label: {
                                Text(tier.displayName)
                                    .font(.system(size: 12, weight: isSelected ? .medium : .light))
                                    .tracking(2)
                                    .foregroundColor(
                                        isSelected
                                            ? NoirTheme.background
                                            : NoirTheme.ivoryWhite.opacity(isHapticEnabled ? 0.85 : 0.4)
                                    )
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(
                                                isSelected
                                                    ? NoirTheme.champagneGold
                                                    : Color.white.opacity(0.04)
                                            )
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4)
                                            .stroke(NoirTheme.goldGradient, lineWidth: 0.75)
                                            .opacity(isSelected ? 0.0 : 0.45)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .opacity(isHapticEnabled ? 1.0 : 0.55)
                }

                // CoreMotion "Shake Jelly" Toggle Row (default ON, persisted)
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("摇晃果冻")
                            .font(.system(size: 13, weight: .regular))
                            .tracking(1.5)
                            .foregroundColor(NoirTheme.ivoryWhite)
                        Text("轻摇手机触发果冻阻尼晃动与轻触感")
                            .font(.system(size: 10, weight: .light))
                            .foregroundColor(NoirTheme.mutedSlate)
                    }

                    Spacer()

                    Toggle("", isOn: $isMotionJiggleEnabled)
                        .labelsHidden()
                        .tint(NoirTheme.champagneGold)
                        .onChange(of: isMotionJiggleEnabled) { enabled in
                            MotionJiggleController.isEnabled = enabled
                            if enabled {
                                HapticManager.shared.playMotionJiggle()
                            }
                        }
                }

                // Hidden Trainer Floating Button Visibility Toggle (appears once unlocked)
                if trainer.isUnlocked {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("⚡ 钟奕欣无敌上帝手册")
                                .font(.system(size: 13, weight: .regular))
                                .tracking(1.0)
                                .foregroundStyle(NoirTheme.rainbowGradient)
                            Text("局内右上角显示 ⚡ 悬浮按钮")
                                .font(.system(size: 10, weight: .light))
                                .foregroundColor(NoirTheme.mutedSlate)
                        }

                        Spacer()

                        Toggle("", isOn: $trainer.isFloatingButtonVisible)
                            .labelsHidden()
                            .tint(NoirTheme.champagneGold)
                    }
                }

                // In-Game Actions (Restart / Return Home)
                if isInGame {
                    Rectangle()
                        .fill(NoirTheme.goldGradient)
                        .frame(height: 0.6)
                        .opacity(0.25)

                    VStack(spacing: 10) {
                        Button {
                            HapticManager.shared.playTileSelect()
                            onClose()
                            onRestart?()
                        } label: {
                            Text("重开本局")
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
                            onClose()
                            onReturnHome?()
                        } label: {
                            Text("返回主页")
                                .font(.system(size: 13, weight: .light))
                                .tracking(3)
                                .foregroundColor(NoirTheme.ivoryWhite.opacity(0.78))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .stroke(Color.white.opacity(0.18), lineWidth: 0.7)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if showUnlockNotice {
                    Text("⚡ 钟奕欣无敌上帝手册已解锁")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(1.2)
                        .foregroundStyle(NoirTheme.rainbowGradient)
                        .transition(.opacity)
                }

                ByYixinWatermark(style: .staticFooter)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 14)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if trainer.registerSecretWatermarkTap() {
                            HapticManager.shared.playTrainerUnlocked()
                            SoundSynthEngine.shared.playMagicCombo(isUltimate: false)
                            withAnimation(.easeInOut(duration: 0.25)) {
                                showUnlockNotice = true
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    showUnlockNotice = false
                                }
                            }
                        }
                    }
            }
            .padding(24)
            .frame(maxWidth: 332)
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
            .shadow(color: Color.black.opacity(0.65), radius: 28, x: 0, y: 12)
            .padding(.horizontal, 24)
        }
    }
}
