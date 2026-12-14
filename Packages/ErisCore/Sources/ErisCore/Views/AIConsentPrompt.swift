import SwiftUI

/// Bulut yapay zekâ sağlayıcısına ilk kez veri gitmeden önce onay sorar.
struct AIConsentPromptModifier: ViewModifier {
    @ObservedObject var session: ErisChatSession

    func body(content: Content) -> some View {
        content.alert(
            "Verilerin gönderilsin mi?",
            isPresented: Binding(
                get: { session.aiConsentRequest != nil },
                set: { presented in
                    if !presented, session.aiConsentRequest != nil {
                        session.declineAIConsent()
                    }
                }
            ),
            presenting: session.aiConsentRequest
        ) { _ in
            Button("Onayla ve gönder") { session.approveAIConsent() }
            Button("Vazgeç", role: .cancel) { session.declineAIConsent() }
        } message: { request in
            Text(request.explanation)
        }
    }
}

public extension View {
    /// Sohbet ekranının köküne eklenir.
    func erisAIConsentPrompt(session: ErisChatSession) -> some View {
        modifier(AIConsentPromptModifier(session: session))
    }
}
