import SwiftUI

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.scenePhase) private var scenePhase

    @State private var isUnlocked = false
    @State private var isAuthenticating = false
    @State private var authFailed = false
    @State private var lockedInBackground = false

    private var lockActive: Bool {
        settings.biometricLockEnabled && BiometricAuth.isAvailable
    }

    private var showLock: Bool {
        lockActive && !isUnlocked
    }

    private var welcomeBinding: Binding<Bool> {
        Binding(
            get: { !settings.welcomeSeen },
            set: { newValue in
                if !newValue { settings.completeWelcome() }
            }
        )
    }

    var body: some View {
        ZStack {
            TabView {
                HomeView()
                    .tabItem { Label("笔记", systemImage: "note.text") }
                TagsView()
                    .tabItem { Label("标签", systemImage: "number") }
                CalendarView()
                    .tabItem { Label("日历", systemImage: "calendar") }
                StatsView()
                    .tabItem { Label("统计", systemImage: "chart.bar") }
                SettingsView()
                    .tabItem { Label("设置", systemImage: "gearshape") }
            }
            .tint(Theme.accent)
            .dynamicTypeSize(settings.dynamicTypeSize)
            .preferredColorScheme(settings.themeMode.colorScheme)
            .onChange(of: settings.themeMode) { _, _ in
                settings.persist()
            }
            .onChange(of: settings.fontScale) { _, _ in
                settings.persist()
            }
            .blur(radius: showLock ? 18 : 0)
            .allowsHitTesting(!showLock)
            .accessibilityHidden(showLock)

            if showLock {
                LockScreenView(failed: authFailed) {
                    unlock()
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showLock)
        .environment(\.locale, settings.effectiveLocale)
        .fullScreenCover(isPresented: welcomeBinding) {
            WelcomeView {
                settings.completeWelcome()
            }
            .environment(settings)
            .environment(\.locale, settings.effectiveLocale)
            .preferredColorScheme(settings.themeMode.colorScheme)
        }
        .task {
            await MainActor.run {
                if lockActive {
                    unlock()
                } else {
                    isUnlocked = true
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard lockActive else { return }
            switch phase {
            case .background:
                isUnlocked = false
                authFailed = false
                lockedInBackground = true
            case .active:
                if lockedInBackground {
                    lockedInBackground = false
                    if !isUnlocked {
                        unlock()
                    }
                }
            default:
                break
            }
        }
        .onChange(of: settings.biometricLockEnabled) { _, enabled in
            if !enabled {
                isUnlocked = true
                authFailed = false
            } else if lockActive && !isAuthenticating {
                // The settings screen has already authenticated to turn the lock on.
                isUnlocked = true
            }
        }
    }

    private func unlock() {
        guard lockActive, !isAuthenticating else { return }
        isAuthenticating = true
        authFailed = false
        Task { @MainActor in
            let success = await BiometricAuth.authenticate(reason: "解锁 IdeaMemo")
            isAuthenticating = false
            if success {
                isUnlocked = true
            } else {
                authFailed = true
            }
        }
    }
}
