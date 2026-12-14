import Foundation

/// Bulut yapay zekâ sağlayıcısına veri gönderilmeden önce kullanıcının açık onayını tutar.
/// Yerel sunucular (Ollama, LM Studio) onay istemez; veri cihazdan çıkmaz.
public final class AIDataConsent: @unchecked Sendable {
    public static let shared = AIDataConsent()
    static let defaultsKey = "eris_ai_data_consent_v1"

    private let defaults: UserDefaults
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var granted: Set<String> {
        Set(defaults.stringArray(forKey: Self.defaultsKey) ?? [])
    }

    public func hasConsented(to kind: AIProviderKind) -> Bool {
        kind.isLocal || granted.contains(kind.rawValue)
    }

    /// Zincirde (etkin sağlayıcı + yedekler) onayı eksik olan bulut sağlayıcıları, sırasıyla.
    public func missingConsent(for profiles: [AIProviderProfile]) -> [AIProviderKind] {
        var seen = Set<AIProviderKind>()
        return profiles.map(\.kind).filter { kind in
            guard !hasConsented(to: kind), !seen.contains(kind) else { return false }
            seen.insert(kind)
            return true
        }
    }

    public func grant(_ kinds: [AIProviderKind]) {
        lock.lock()
        defer { lock.unlock() }
        let updated = granted.union(kinds.map(\.rawValue))
        defaults.set(Array(updated).sorted(), forKey: Self.defaultsKey)
    }

    public func revokeAll() {
        lock.lock()
        defer { lock.unlock() }
        defaults.removeObject(forKey: Self.defaultsKey)
    }
}

/// Sohbet ekranında gösterilen onay isteği; onaylanırsa bekleyen mesaj gönderilir.
public struct AIConsentRequest: Identifiable {
    public let id = UUID()
    public let kinds: [AIProviderKind]
    let prompt: String
    let history: [Message]

    public var providerNames: String {
        kinds.map(\.displayName).joined(separator: ", ")
    }

    public var explanation: String {
        "Yanıt üretmek için mesajın, son sohbet geçmişin ve Eris'in eklediği bağlam (hafıza notların, takvim özetin, açık işlerin) şu sağlayıcıya gönderilecek: \(providerNames). Bu veriler o şirketin kurallarına göre işlenir. Yalnızca cihazda kalmasını istersen ayarlardan yerel bir sağlayıcı (Ollama, LM Studio) seçebilirsin."
    }
}
