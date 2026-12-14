import Foundation

/// Hızlı Gemini model seçimi (geriye dönük uyumluluk). Kimlikler güncel modellere işaret eder;
/// eski 1.5 / 2.0 kimlikleri Google tarafından emekliye ayrıldı.
public enum GeminiModelChoice: String, CaseIterable, Codable, Sendable {
    case flash2 = "gemini-2.5-flash"
    case flash = "gemini-2.5-flash-lite"
    case pro = "gemini-2.5-pro"

    public var displayName: String {
        switch self {
        case .flash2: return "Gemini 2.5 Flash (Dengeli & Hızlı)"
        case .flash: return "Gemini 2.5 Flash-Lite (En Hızlı)"
        case .pro: return "Gemini 2.5 Pro (Daha Derin Analiz)"
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "gemini-1.5-flash", Self.flash.rawValue: self = .flash
        case "gemini-1.5-pro", Self.pro.rawValue: self = .pro
        default: self = .flash2
        }
    }
}

/// Eski API. Artık tüm istekler sağlayıcıdan bağımsız `ErisAIService` üzerinden gider;
/// bu sınıf mevcut çağrıların kırılmaması için ince bir köprüdür.
public final class GeminiClient: @unchecked Sendable {
    public static let shared = GeminiClient()

    private init() {}

    /// Seçili model artık AI sağlayıcı ayarlarında tutulur. Aktif profil Gemini ise
    /// modelini değiştirir; değilse yok sayılır.
    public var selectedModel: GeminiModelChoice {
        get {
            let model = AIProviderStore.shared.activeProfile.model
            return GeminiModelChoice.allCases.first { $0.rawValue == model } ?? .flash2
        }
        set {
            var profile = AIProviderStore.shared.activeProfile
            guard profile.kind == .gemini else { return }
            profile.model = newValue.rawValue
            AIProviderStore.shared.upsert(profile)
        }
    }

    @available(*, deprecated, message: "ErisAIService.shared.chat(prompt:history:) kullanın.")
    public func generateContent(prompt: String, conversationHistory: [Message] = []) async throws -> String {
        try await ErisAIService.shared.chat(prompt: prompt, history: conversationHistory)
    }
}
