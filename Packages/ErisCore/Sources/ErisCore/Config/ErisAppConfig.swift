//
//  ErisAppConfig.swift
//  ErisCore
//

import Foundation

public struct ErisAppConfig: Sendable {
    /// Geliştirici Tarafından Sağlanan Gemini API Anahtarı
    /// Son kullanıcıdan ASLA API anahtarı istenmez; Eris kutudan çıktığı gibi kullanıma hazırdır.
    /// Kendi Gemini API anahtarınızı buraya tırnaklar arasına yapıştırabilir veya Info.plist içerisine `GEMINI_API_KEY` olarak ekleyebilirsiniz.
    public static var developerApiKey: String = ""
    
    /// Aktif olarak kullanılan API Anahtarı:
    /// Öncelik sırası:
    /// 1. Keychain'e manuel girilmiş özel geliştirici anahtarı (Varsa)
    /// 2. developerApiKey (Doğrudan koddan girilen anahtar)
    /// 3. Info.plist içerisindeki GEMINI_API_KEY değeri
    /// 4. ProcessInfo ortam değişkeni GEMINI_API_KEY
    public static var activeApiKey: String {
        // 1. Manuel Keychain override (Geliştirici testleri için)
        if let customKey = KeychainManager.shared.getCustomOverrideApiKey(),
           !customKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return customKey.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        // 2. Doğrudan kod içine yazılan geliştirici anahtarı
        let trimmedDevKey = developerApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDevKey.isEmpty {
            return trimmedDevKey
        }
        
        // 3. Info.plist'ten okuma
        if let plistKey = Bundle.main.object(forInfoDictionaryKey: "GEMINI_API_KEY") as? String,
           !plistKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return plistKey.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        // 4. Ortam değişkeni (ProcessInfo)
        if let envKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"],
           !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return envKey.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        return ""
    }
    
    /// Diğer sağlayıcılar için koda gömülü geliştirici anahtarları (ör. [.anthropic: "..."]).
    /// Güvenlik için tercih edilen yol: anahtarı Info.plist / ortam değişkeni ya da uygulama içi Keychain ile vermek.
    public static var developerApiKeys: [AIProviderKind: String] = [:]

    /// Sağlayıcı türüne göre koddaki geliştirici anahtarı.
    public static func developerKey(for kind: AIProviderKind) -> String? {
        let raw: String?
        switch kind {
        case .gemini: raw = developerApiKeys[kind] ?? developerApiKey
        case .openAI: raw = developerApiKeys[kind] ?? developerOpenAIApiKey
        default: raw = developerApiKeys[kind]
        }
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed?.isEmpty ?? true) ? nil : trimmed
    }

    /// Sistemin kullanıma hazır olup olmadığını belirtir (aktif AI sağlayıcısı gönderime hazır mı).
    public static var isConfigured: Bool {
        return AIProviderStore.shared.isActiveProfileReady
    }
    
    // MARK: - Neural AI Voice (OpenAI TTS & Stüdyo Kalitesinde İnsan Sesi)
    
    /// Geliştirici Tarafından Sağlanan OpenAI API Anahtarı (Opsiyonel — Stüdyo kalitesinde gerçek insan sesi için)
    public static var developerOpenAIApiKey: String = ""
    
    /// Aktif OpenAI API Anahtarı (Keychain override > Kod içi anahtar > Info.plist > Ortam değişkeni)
    public static var activeOpenAIApiKey: String {
        if let customKey = KeychainManager.shared.getOpenAIApiKey(),
           !customKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return customKey.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let trimmedDevKey = developerOpenAIApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDevKey.isEmpty {
            return trimmedDevKey
        }
        if let plistKey = Bundle.main.object(forInfoDictionaryKey: "OPENAI_API_KEY") as? String,
           !plistKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return plistKey.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let envKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"],
           !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return envKey.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // 5. Sohbet için eklenmiş bir OpenAI sağlayıcı profilinin anahtarı (aynı anahtarı iki kez girmemek için)
        if let profileKey = AIProviderStore.shared.userKey(forFirstProfileOf: .openAI) {
            return profileKey
        }
        return ""
    }
    
    /// Stüdyo kalitesinde nöral ses motorunun kullanılabilir durumda olup olmadığını belirtir.
    public static var isNeuralVoiceAvailable: Bool {
        return !activeOpenAIApiKey.isEmpty
    }
}
