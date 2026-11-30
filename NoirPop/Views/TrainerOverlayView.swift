import SwiftUI

/// Deep frosted-glass hidden Trainer overlay (内置修改器).
/// Supports one-tap collapse without interrupting the active board.
struct TrainerOverlayView: View {
    @ObservedObject var trainer: TrainerState

    let onClose: () -> Void
    let onDropHyperNova: () -> Void
    let onDropDualMagicCores: () -> Void
    let onTriggerBombParty: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture {
                    onClose()
                }

            VStack(spacing: 14) {
                // Header
                HStack {
                    HStack(spacing: 8) {
                        Text("⚡")
                            .font(.system(size: 14))
                        Text("钟奕欣无敌上帝手册")
                            .font(.system(size: 14, weight: .semibold, design: .serif))
                            .tracking(2.2)
                            .foregroundStyle(NoirTheme.rainbowGradient)
                    }

                    Spacer()

                    Button(action: onClose) {
                        Text("收起")
                            .font(.system(size: 11, weight: .regular))
                            .tracking(1.5)
                            .foregroundColor(NoirTheme.ivoryWhite.opacity(0.82))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .overlay(
                                Capsule()
                                    .stroke(Color.white.opacity(0.24), lineWidth: 0.7)
                            )
                    }
                    .buttonStyle(.plain)
                }

                Rectangle()
                    .fill(NoirTheme.rainbowGradient)
                    .frame(height: 0.8)
                    .opacity(0.45)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 14) {
                        // Quick Airdrops (Instant Fun Buttons)
                        VStack(spacing: 9) {
                            Button {
                                onClose()
                                onDropHyperNova()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("空投「超新星一划全爆」")
                                        .font(.system(size: 13, weight: .medium))
                                        .tracking(1.6)
                                }
                                .foregroundColor(NoirTheme.background)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(NoirTheme.rainbowGradient)
                                )
                            }
                            .buttonStyle(.plain)

                            HStack(spacing: 9) {
                                Button {
                                    onClose()
                                    onDropDualMagicCores()
                                } label: {
                                    Text("空投双魔力核心")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .tracking(1.2)
                                        .foregroundColor(NoirTheme.ivoryWhite)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6)
                                                .fill(Color.white.opacity(0.06))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6)
                                                .stroke(NoirTheme.rainbowGradient, lineWidth: 0.8)
                                                .opacity(0.65)
                                        )
                                }
                                .buttonStyle(.plain)

                                Button {
                                    onClose()
                                    onTriggerBombParty()
                                } label: {
                                    Text("炸弹派对 ×6")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .tracking(1.2)
                                        .foregroundColor(NoirTheme.champagneLight)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6)
                                                .fill(Color.white.opacity(0.06))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6)
                                                .stroke(NoirTheme.goldGradient, lineWidth: 0.8)
                                                .opacity(0.65)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Paint-to-Transform Mode Selector
                        VStack(alignment: .leading, spacing: 8) {
                            Text("点选造神模式（点方块原地变身）")
                                .font(.system(size: 11, weight: .regular))
                                .tracking(1.2)
                                .foregroundColor(NoirTheme.champagneLight.opacity(0.82))

                            let paintCols = [
                                GridItem(.flexible(), spacing: 6),
                                GridItem(.flexible(), spacing: 6),
                                GridItem(.flexible(), spacing: 6)
                            ]
                            LazyVGrid(columns: paintCols, spacing: 6) {
                                ForEach(TrainerPaintMode.allCases) { mode in
                                    let selected = (trainer.paintMode == mode)
                                    Button {
                                        trainer.paintMode = mode
                                        HapticManager.shared.playTileSelect()
                                        SoundSynthEngine.shared.playSelect()
                                        if mode != .off {
                                            onClose()
                                        }
                                    } label: {
                                        Text(mode.displayName)
                                            .font(.system(size: 11, weight: selected ? .medium : .light))
                                            .foregroundColor(
                                                selected
                                                    ? NoirTheme.background
                                                    : NoirTheme.ivoryWhite.opacity(0.86)
                                            )
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(
                                                RoundedRectangle(cornerRadius: 5)
                                                    .fill(
                                                        selected
                                                            ? NoirTheme.champagneGold
                                                            : Color.white.opacity(0.05)
                                                    )
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 5)
                                                    .stroke(Color.white.opacity(selected ? 0.0 : 0.16), lineWidth: 0.65)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Rectangle()
                            .fill(Color.white.opacity(0.10))
                            .frame(height: 0.6)

                        // Toggles Section
                        VStack(spacing: 11) {
                            trainerToggleRow(
                                title: "强制自由移动",
                                subtitle: "任意相邻块皆可交换，强制交换不扣步数",
                                isOn: $trainer.forceFreeMove
                            )

                            trainerToggleRow(
                                title: "3 色连消狂飙",
                                subtitle: "新掉落仅生成前 3 色，瀑布式无限连消",
                                isOn: $trainer.threeColorFrenzy
                            )

                            trainerToggleRow(
                                title: "步数锁定",
                                subtitle: "关卡挑战模式不消耗剩余步数",
                                isOn: $trainer.infiniteMoves
                            )
                        }

                        Rectangle()
                            .fill(Color.white.opacity(0.10))
                            .frame(height: 0.6)

                        // Real-time Physics & Haptics Overclock Sliders
                        VStack(spacing: 12) {
                            VStack(spacing: 4) {
                                HStack {
                                    Text("果冻弹性倍率")
                                        .font(.system(size: 12, weight: .regular))
                                        .foregroundColor(NoirTheme.ivoryWhite)
                                    Spacer()
                                    Text(String(format: "%.2fx", trainer.jellyElasticityMultiplier))
                                        .font(.system(size: 12, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundColor(NoirTheme.champagneLight)
                                }
                                Slider(value: $trainer.jellyElasticityMultiplier, in: 1.0...1.8, step: 0.05)
                                    .tint(NoirTheme.champagneGold)
                            }

                            VStack(spacing: 4) {
                                HStack {
                                    Text("震动强度倍率")
                                        .font(.system(size: 12, weight: .regular))
                                        .foregroundColor(NoirTheme.ivoryWhite)
                                    Spacer()
                                    Text(String(format: "%.2fx", trainer.hapticMultiplierOverride))
                                        .font(.system(size: 12, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundColor(NoirTheme.champagneLight)
                                }
                                Slider(value: $trainer.hapticMultiplierOverride, in: 0.6...1.5, step: 0.05)
                                    .tint(NoirTheme.champagneGold)
                                    .onChange(of: trainer.hapticMultiplierOverride) { _ in
                                        HapticManager.shared.playTileSelect()
                                    }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 450)
            }
            .padding(20)
            .frame(maxWidth: 344)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 16)
                        .fill(NoirTheme.background.opacity(0.86))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(NoirTheme.rainbowGradient, lineWidth: 1.0)
                    .opacity(0.50)
            )
            .shadow(color: Color.black.opacity(0.70), radius: 28, x: 0, y: 12)
            .padding(.horizontal, 18)
        }
    }

    private func trainerToggleRow(
        title: String,
        subtitle: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundColor(NoirTheme.ivoryWhite)
                Text(subtitle)
                    .font(.system(size: 10, weight: .light))
                    .foregroundColor(NoirTheme.mutedSlate)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(NoirTheme.champagneGold)
        }
    }
}
