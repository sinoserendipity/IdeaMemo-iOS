import SwiftUI

/// Full-screen gate shown while the app is locked.
struct LockScreenView: View {
    let failed: Bool
    let onUnlock: () -> Void

    private var iconName: String {
        BiometricAuth.isFaceID ? "faceid" : "touchid"
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: iconName)
                    .font(.system(size: 56, weight: .regular))
                    .foregroundStyle(Theme.accent)
                Text("IdeaMemo 已锁定")
                    .font(.title3.weight(.semibold))
                Text(failed ? L("验证未通过，请重试") : Lf("使用%@解锁查看你的笔记", BiometricAuth.biometryName))
                    .font(.subheadline)
                    .foregroundStyle(failed ? Color.red : Color.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Button(action: onUnlock) {
                    Label("解锁", systemImage: iconName)
                        .font(.headline)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .background(Theme.accent)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
                .padding(.top, 6)
            }
        }
    }
}
