import SwiftUI

/// Root container smoothly switching between `HomeView` and `GameView` with global settings modal.
struct ContentView: View {
    @ObservedObject private var progress = ProgressStore.shared
    @State private var activeMode: GameMode? = nil
    @State private var showHomeSettings: Bool = false

    var body: some View {
        ZStack {
            NoirTheme.background
                .ignoresSafeArea()

            if let mode = activeMode {
                GameView(
                    mode: mode,
                    onReturnHome: {
                        withAnimation(.easeInOut(duration: 0.26)) {
                            activeMode = nil
                        }
                    }
                )
                .id(modeKey(mode))
                .transition(.opacity)
            } else {
                HomeView(
                    progress: progress,
                    onStartMode: { chosenMode in
                        withAnimation(.easeInOut(duration: 0.26)) {
                            activeMode = chosenMode
                        }
                    },
                    onOpenSettings: {
                        showHomeSettings = true
                    }
                )
                .transition(.opacity)
            }

            if showHomeSettings && activeMode == nil {
                SettingsModalView(
                    isInGame: false,
                    onClose: { showHomeSettings = false }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showHomeSettings)
    }

    private func modeKey(_ mode: GameMode) -> String {
        switch mode {
        case .campaign(let levelID):
            return "campaign-\(levelID)"
        case .endless:
            return "endless"
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .preferredColorScheme(.dark)
    }
}
