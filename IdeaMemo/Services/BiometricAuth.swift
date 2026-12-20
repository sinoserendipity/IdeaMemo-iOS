import Foundation
import LocalAuthentication

/// Thin wrapper around LocalAuthentication used by the app lock.
enum BiometricAuth {
    /// Human readable name of the biometry available on this device.
    static var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return L("面容 ID")
        case .touchID: return L("触控 ID")
        case .opticID: return "Optic ID"
        default: return L("生物识别")
        }
    }

    /// Whether the device's biometry is Face ID (used to pick the SF Symbol).
    static var isFaceID: Bool {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType == .faceID
    }

    /// `true` when the device supports biometrics *and* the user has enrolled at least one.
    static var isAvailable: Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
    }

    /// Prompts for biometric authentication. Returns `true` only on success.
    @MainActor
    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = L("取消")
        context.localizedFallbackTitle = ""
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return false
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: L(reason))
        } catch {
            return false
        }
    }
}
