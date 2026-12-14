import Foundation
import SwiftUI
import LocalAuthentication

/// Kasa ekranlarını Face ID / Touch ID / cihaz parolasıyla kilitler.
/// Kilit yalnızca ekranı korur; belgeler diskte ayrıca AES-GCM ile şifrelidir.
@MainActor
public final class ErisVaultLock: ObservableObject {
    public static let shared = ErisVaultLock()

    @Published public private(set) var isUnlocked = false
    @Published public private(set) var lastError: String?
    private var isAuthenticating = false

    public init() {}

    /// Cihazda parola/biyometri yoksa kilit açılamaz; kullanıcıya bunu söyleriz.
    public var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "cihaz parolası"
        }
    }

    public func unlock() async {
        guard !isUnlocked, !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }

        let context = LAContext()
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            lastError = "Kasayı korumak için cihazda bir parola ya da \(biometryName) ayarlı olmalı."
            return
        }
        do {
            let ok = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Kasadaki belgelerini görmek için kimliğini doğrula."
            )
            isUnlocked = ok
            lastError = ok ? nil : "Kilit açılamadı."
        } catch let error as LAError where error.code == .userCancel || error.code == .appCancel || error.code == .systemCancel {
            lastError = nil
        } catch {
            lastError = "Kilit açılamadı: \(error.localizedDescription)"
        }
    }

    public func lock() {
        isUnlocked = false
    }
}

/// İçeriği yalnızca kasa kilidi açıkken gösterir.
public struct ErisVaultLockGate<Content: View>: View {
    @ObservedObject private var vaultLock: ErisVaultLock
    private let content: () -> Content

    public init(lock: ErisVaultLock = .shared, @ViewBuilder content: @escaping () -> Content) {
        self.vaultLock = lock
        self.content = content
    }

    public var body: some View {
        if vaultLock.isUnlocked {
            content()
        } else {
            VStack(spacing: 12) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 28))
                    .foregroundColor(ErisTheme.bronzeHighlight)
                    .accessibilityHidden(true)
                Text("Kasa kilitli")
                    .font(.headline)
                    .foregroundColor(ErisTheme.coldWhite)
                Text("Belgelerini görmek için \(vaultLock.biometryName) ile kilidi aç.")
                    .font(.caption)
                    .foregroundColor(ErisTheme.coldGray)
                    .multilineTextAlignment(.center)
                if let error = vaultLock.lastError {
                    Text(error)
                        .font(.caption2)
                        .foregroundColor(ErisTheme.thinkingAmber)
                        .multilineTextAlignment(.center)
                }
                Button("Kilidi aç") {
                    Task { await vaultLock.unlock() }
                }
                .buttonStyle(.borderedProminent)
                .tint(ErisTheme.bronzeAccent)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
            .task { await vaultLock.unlock() }
        }
    }
}
