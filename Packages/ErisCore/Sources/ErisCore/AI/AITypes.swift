//
//  AITypes.swift
//  ErisCore
//
//  Sağlayıcıdan bağımsız yapay zekâ katmanının ortak tipleri.
//  Eris; Gemini, OpenAI, Anthropic Claude ve OpenAI uyumlu her uç nokta
//  (OpenRouter, Groq, DeepSeek, Mistral, xAI, Together, Azure OpenAI,
//  Ollama, LM Studio, özel sunucular) ile aynı arayüz üzerinden konuşur.
//

import Foundation

// MARK: - Sağlayıcı Türleri

public enum AIProviderKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case gemini
    case openAI
    case anthropic
    case openRouter
    case groq
    case deepSeek
    case mistral
    case xAI
    case together
    case azureOpenAI
    case ollama
    case lmStudio
    case customOpenAICompatible
    /// Apple'ın cihaz üstü modeli (Foundation Models; iOS 26 / macOS 26, Apple Intelligence açık).
    case appleOnDevice

    public var id: String { rawValue }

    /// Kablo protokolü ailesi. OpenAI uyumlu tüm servisler aynı istemciyi paylaşır.
    public enum APIFamily: String, Sendable {
        case gemini
        case anthropic
        case openAICompatible
        case appleOnDevice
    }

    public var family: APIFamily {
        switch self {
        case .gemini: return .gemini
        case .anthropic: return .anthropic
        case .appleOnDevice: return .appleOnDevice
        default: return .openAICompatible
        }
    }

    public var displayName: String {
        switch self {
        case .gemini: return "Google Gemini"
        case .openAI: return "OpenAI"
        case .anthropic: return "Anthropic Claude"
        case .openRouter: return "OpenRouter"
        case .groq: return "Groq"
        case .deepSeek: return "DeepSeek"
        case .mistral: return "Mistral AI"
        case .xAI: return "xAI Grok"
        case .together: return "Together AI"
        case .azureOpenAI: return "Azure OpenAI"
        case .ollama: return "Ollama (Yerel)"
        case .lmStudio: return "LM Studio (Yerel)"
        case .customOpenAICompatible: return "Özel (OpenAI Uyumlu)"
        case .appleOnDevice: return "Apple (Cihazda)"
        }
    }

    public var iconName: String {
        switch self {
        case .gemini: return "sparkles"
        case .openAI: return "circle.hexagongrid.fill"
        case .anthropic: return "asterisk"
        case .openRouter: return "arrow.triangle.branch"
        case .groq: return "bolt.fill"
        case .deepSeek: return "magnifyingglass"
        case .mistral: return "wind"
        case .xAI: return "xmark.circle"
        case .together: return "person.3.fill"
        case .azureOpenAI: return "cloud.fill"
        case .ollama, .lmStudio: return "desktopcomputer"
        case .customOpenAICompatible: return "slider.horizontal.3"
        case .appleOnDevice: return "apple.logo"
        }
    }

    /// Varsayılan taban adres (sonunda "/" olmadan).
    public var defaultBaseURL: String {
        switch self {
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta"
        case .openAI: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .openRouter: return "https://openrouter.ai/api/v1"
        case .groq: return "https://api.groq.com/openai/v1"
        case .deepSeek: return "https://api.deepseek.com/v1"
        case .mistral: return "https://api.mistral.ai/v1"
        case .xAI: return "https://api.x.ai/v1"
        case .together: return "https://api.together.xyz/v1"
        case .azureOpenAI: return "https://KAYNAK-ADINIZ.openai.azure.com/openai/v1"
        case .ollama: return "http://localhost:11434/v1"
        case .lmStudio: return "http://localhost:1234/v1"
        case .customOpenAICompatible: return ""
        case .appleOnDevice: return AppleOnDeviceModel.endpointMarker
        }
    }

    /// Önerilen başlangıç modeli. Kullanıcı "Modelleri getir" ile güncel listeyi çekebilir.
    public var defaultModel: String {
        switch self {
        case .gemini: return "gemini-2.5-flash"
        case .openAI: return "gpt-5-mini"
        case .anthropic: return "claude-sonnet-5-5"
        case .openRouter: return "openrouter/auto"
        case .groq: return "llama-3.3-70b-versatile"
        case .deepSeek: return "deepseek-chat"
        case .mistral: return "mistral-small-latest"
        case .xAI: return "grok-4"
        case .together: return "meta-llama/Llama-3.3-70B-Instruct-Turbo"
        case .azureOpenAI: return ""
        case .ollama: return "llama3.2"
        case .lmStudio: return ""
        case .customOpenAICompatible: return ""
        case .appleOnDevice: return AppleOnDeviceModel.modelID
        }
    }

    /// Hızlı seçim için öneri listesi (canlı liste her zaman önceliklidir).
    public var suggestedModels: [String] {
        switch self {
        case .gemini: return ["gemini-2.5-flash", "gemini-2.5-pro", "gemini-2.5-flash-lite"]
        case .openAI: return ["gpt-5-mini", "gpt-5", "gpt-4.1-mini", "gpt-4o-mini"]
        case .anthropic: return ["claude-sonnet-5-5", "claude-haiku-5-5", "claude-sonnet-4-6", "claude-haiku-4-5"]
        case .openRouter: return ["openrouter/auto"]
        case .groq: return ["llama-3.3-70b-versatile", "llama-3.1-8b-instant"]
        case .deepSeek: return ["deepseek-chat", "deepseek-reasoner"]
        case .mistral: return ["mistral-small-latest", "mistral-large-latest"]
        case .xAI: return ["grok-4"]
        case .together: return ["meta-llama/Llama-3.3-70B-Instruct-Turbo"]
        case .ollama: return ["llama3.2", "qwen2.5", "mistral"]
        case .azureOpenAI, .lmStudio, .customOpenAICompatible: return []
        case .appleOnDevice: return [AppleOnDeviceModel.modelID]
        }
    }

    public var requiresAPIKey: Bool {
        switch self {
        case .ollama, .lmStudio, .customOpenAICompatible, .appleOnDevice: return false
        default: return true
        }
    }

    /// Yerel sunucular geliştirici kotasını tüketmez.
    public var isLocal: Bool {
        self == .ollama || self == .lmStudio || self == .appleOnDevice
    }

    /// Model araç çağırmayı destekliyor mu? (Cihaz üstü modelde Eris araçları kullanılmıyor.)
    public var supportsToolCalling: Bool {
        self != .appleOnDevice
    }

    /// Model alanı boş bırakılabilir mi (sunucunun yüklü modeli kullanılır).
    public var allowsEmptyModel: Bool {
        self == .lmStudio || self == .appleOnDevice
    }

    /// Ortam değişkeni / Info.plist anahtar adları (öncelik sırasıyla).
    public var apiKeyEnvironmentNames: [String] {
        switch self {
        case .gemini: return ["GEMINI_API_KEY", "GOOGLE_API_KEY"]
        case .openAI: return ["OPENAI_API_KEY"]
        case .anthropic: return ["ANTHROPIC_API_KEY"]
        case .openRouter: return ["OPENROUTER_API_KEY"]
        case .groq: return ["GROQ_API_KEY"]
        case .deepSeek: return ["DEEPSEEK_API_KEY"]
        case .mistral: return ["MISTRAL_API_KEY"]
        case .xAI: return ["XAI_API_KEY"]
        case .together: return ["TOGETHER_API_KEY"]
        case .azureOpenAI: return ["AZURE_OPENAI_API_KEY"]
        case .customOpenAICompatible: return ["ERIS_AI_API_KEY"]
        case .ollama, .lmStudio, .appleOnDevice: return []
        }
    }

    /// OpenAI ailesinde kimlik doğrulama başlığı. Azure `api-key` başlığı kullanır.
    public var authHeaderName: String {
        self == .azureOpenAI ? "api-key" : "Authorization"
    }

    /// OpenAI'nin yeni (akıl yürüten) modelleri `max_tokens` yerine `max_completion_tokens` ister.
    public var usesMaxCompletionTokens: Bool {
        self == .openAI || self == .azureOpenAI
    }

    /// Akışta kullanım (token) bilgisini istemeyi destekleyen servisler.
    public var supportsStreamUsageOption: Bool {
        self == .openAI || self == .openRouter || self == .azureOpenAI
    }

    /// API anahtarının alınabileceği sayfa (kullanıcıya yol göstermek için).
    public var apiKeyPortal: String? {
        switch self {
        case .gemini: return "https://aistudio.google.com/apikey"
        case .openAI: return "https://platform.openai.com/api-keys"
        case .anthropic: return "https://platform.claude.com/settings/keys"
        case .openRouter: return "https://openrouter.ai/keys"
        case .groq: return "https://console.groq.com/keys"
        case .deepSeek: return "https://platform.deepseek.com/api_keys"
        case .mistral: return "https://console.mistral.ai/api-keys"
        case .xAI: return "https://console.x.ai"
        case .together: return "https://api.together.ai/settings/api-keys"
        case .azureOpenAI: return "https://portal.azure.com"
        case .ollama: return "https://ollama.com/download"
        case .lmStudio: return "https://lmstudio.ai"
        case .customOpenAICompatible, .appleOnDevice: return nil
        }
    }
}

// MARK: - Sohbet Tipleri

public struct AIChatMessage: Codable, Equatable, Sendable {
    public enum Role: String, Codable, Sendable {
        case system
        case user
        case assistant
    }

    public var role: Role
    public var content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

// MARK: - Araç Çağırma (Tool Calling)

/// Modelin çağırabileceği bir araç. Parametreler JSON Schema (object) olarak tutulur.
public struct AITool: Equatable, Sendable {
    public var name: String
    public var description: String
    /// JSON Schema metni, ör. `{"type":"object","properties":{...},"required":[...]}`.
    public var parametersJSON: String

    public init(name: String, description: String, parametersJSON: String) {
        self.name = name
        self.description = description
        self.parametersJSON = parametersJSON
    }

    /// Şema sözlüğü; okunamazsa parametresiz nesne şeması döner.
    public var parametersObject: [String: Any] {
        if let object = try? JSONSerialization.jsonObject(with: Data(parametersJSON.utf8)) as? [String: Any] {
            return object
        }
        return ["type": "object", "properties": [String: Any]()]
    }
}

/// Modelin istediği araç çağrısı. Argümanlar JSON metni olarak gelir.
public struct AIToolCall: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var argumentsJSON: String

    public init(id: String, name: String, argumentsJSON: String) {
        self.id = id
        self.name = name
        let trimmed = argumentsJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        self.argumentsJSON = trimmed.isEmpty ? "{}" : trimmed
    }

    /// Argüman sözlüğü; JSON bozuksa boş sözlük.
    public var arguments: [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(argumentsJSON.utf8)) as? [String: Any]) ?? [:]
    }

    /// Sözlüğü JSON metnine çevirir (Anthropic ve Gemini argümanları nesne olarak verir).
    static func jsonString(from object: Any?) -> String {
        guard let object, JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}

public struct AIChatRequest: Equatable, Sendable {
    public var model: String
    public var systemPrompt: String?
    public var messages: [AIChatMessage]
    public var temperature: Double?
    public var maxOutputTokens: Int
    /// Boş değilse model bu araçlardan birini çağırabilir.
    public var tools: [AITool]

    public init(
        model: String,
        systemPrompt: String? = nil,
        messages: [AIChatMessage],
        temperature: Double? = nil,
        maxOutputTokens: Int = AIDefaults.maxOutputTokens,
        tools: [AITool] = []
    ) {
        self.model = model
        self.systemPrompt = systemPrompt
        self.messages = messages
        self.temperature = temperature
        self.maxOutputTokens = maxOutputTokens
        self.tools = tools
    }
}

public struct AIUsage: Codable, Equatable, Sendable {
    public var inputTokens: Int?
    public var outputTokens: Int?

    public init(inputTokens: Int? = nil, outputTokens: Int? = nil) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }

    public var totalTokens: Int? {
        guard inputTokens != nil || outputTokens != nil else { return nil }
        return (inputTokens ?? 0) + (outputTokens ?? 0)
    }

    /// Akışta parça parça gelen kullanım bilgisini birleştirir (yeni değer eskisini ezer).
    public func merged(with other: AIUsage) -> AIUsage {
        AIUsage(
            inputTokens: other.inputTokens ?? inputTokens,
            outputTokens: other.outputTokens ?? outputTokens
        )
    }
}

public struct AIChatResponse: Equatable, Sendable {
    public var text: String
    public var model: String
    public var providerKind: AIProviderKind
    public var finishReason: String?
    public var usage: AIUsage?
    public var toolCalls: [AIToolCall]

    public init(text: String, model: String, providerKind: AIProviderKind, finishReason: String? = nil, usage: AIUsage? = nil, toolCalls: [AIToolCall] = []) {
        self.text = text
        self.model = model
        self.providerKind = providerKind
        self.finishReason = finishReason
        self.usage = usage
        self.toolCalls = toolCalls
    }
}

public enum AIStreamEvent: Equatable, Sendable {
    case textDelta(String)
    case usage(AIUsage)
    case finished(reason: String?)
    /// Model bir aracı çağırdı (argümanları tamamlanmış hâlde).
    case toolCall(AIToolCall)
    /// Yedek zincirinde hangi profilin yanıt verdiğini bildirir (yalnızca ErisAIService üretir).
    case providerSelected(name: String, model: String)
}

public struct AIModelInfo: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var displayName: String?

    public init(id: String, displayName: String? = nil) {
        self.id = id
        self.displayName = displayName
    }

    public var label: String {
        if let displayName, !displayName.isEmpty, displayName != id {
            return "\(displayName) (\(id))"
        }
        return id
    }
}

public enum AIDefaults {
    /// Akıl yürüten modeller düşünme tokenlarını da bu sınırdan harcar; bu yüzden cömert tutulur.
    public static let maxOutputTokens = 8192
    /// Geçmişin karakter bütçesi (~ 12-15K token). Bağlam taşmasını önler.
    public static let historyCharacterBudget = 48_000
    public static let maxRetries = 2
}

// MARK: - Hatalar

public enum AIError: Error, Equatable, Sendable {
    case missingAPIKey(provider: String)
    case invalidConfiguration(String)
    case unauthorized(provider: String, message: String?)
    case rateLimited(retryAfter: TimeInterval?, message: String?)
    case quotaExceeded(String)
    case server(status: Int, message: String?)
    case badRequest(status: Int, message: String?)
    case modelNotFound(model: String, message: String?)
    case contentBlocked(reason: String?)
    case emptyResponse
    case decoding(String)
    case network(String)
    case timeout
    case cancelled
    case guardrail(String)
    case allProvidersFailed([String])

    /// Aynı sağlayıcıda tekrar denemeye değer mi?
    public var isRetryable: Bool {
        switch self {
        case .rateLimited, .server, .network, .timeout: return true
        default: return false
        }
    }

    /// Yedek sağlayıcıya geçmeye değer mi?
    public var shouldFallback: Bool {
        switch self {
        case .guardrail, .cancelled, .quotaExceeded, .contentBlocked: return false
        default: return true
        }
    }

    public var retryAfter: TimeInterval? {
        if case .rateLimited(let after, _) = self { return after }
        return nil
    }

    /// Hata ne olursa olsun AIError'a dönüştürür.
    public static func wrap(_ error: Error) -> AIError {
        if let aiError = error as? AIError { return aiError }
        if error is CancellationError { return .cancelled }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cancelled: return .cancelled
            case .timedOut: return .timeout
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return .network("İnternet bağlantısı yok.")
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return .network("Sunucuya ulaşılamadı (\(urlError.failingURL?.host ?? "bilinmeyen adres")).")
            case .appTransportSecurityRequiresSecureConnection:
                return .invalidConfiguration("Bu adres güvenli olmayan (http) bağlantı gerektiriyor. Yerel ağ dışındaki sunucular için https kullanın.")
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate:
                return .network("Güvenli bağlantı kurulamadı (sertifika hatası).")
            default:
                return .network(urlError.localizedDescription)
            }
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return .cancelled }
        return .network(nsError.localizedDescription)
    }

    /// HTTP durum kodu ve gövdeden anlamlı hata üretir.
    public static func fromHTTP(status: Int, body: Data, retryAfterHeader: String?, provider: String, model: String) -> AIError {
        let message = extractErrorMessage(from: body)
        let lowered = (message ?? "").lowercased()
        switch status {
        case 401, 403:
            return .unauthorized(provider: provider, message: message)
        case 404:
            return .modelNotFound(model: model, message: message)
        case 408, 504:
            return .timeout
        case 429:
            let after = retryAfterHeader.flatMap { TimeInterval($0.trimmingCharacters(in: .whitespaces)) }
            return .rateLimited(retryAfter: after, message: message)
        case 400, 422:
            if lowered.contains("api key") && (lowered.contains("invalid") || lowered.contains("not valid")) {
                return .unauthorized(provider: provider, message: message)
            }
            if lowered.contains("model") && (lowered.contains("not found") || lowered.contains("does not exist") || lowered.contains("not supported")) {
                return .modelNotFound(model: model, message: message)
            }
            return .badRequest(status: status, message: message)
        case 500...599:
            return .server(status: status, message: message)
        default:
            return .badRequest(status: status, message: message)
        }
    }

    /// OpenAI, Anthropic, Gemini ve Ollama hata gövdelerini okur.
    public static func extractErrorMessage(from body: Data) -> String? {
        guard !body.isEmpty else { return nil }
        if let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
            if let errorObject = json["error"] as? [String: Any] {
                if let message = errorObject["message"] as? String, !message.isEmpty { return message }
                if let type = errorObject["type"] as? String { return type }
            }
            if let errorString = json["error"] as? String, !errorString.isEmpty { return errorString }
            if let message = json["message"] as? String, !message.isEmpty { return message }
            if let detail = json["detail"] as? String, !detail.isEmpty { return detail }
        }
        // JSON değilse (ör. proxy HTML sayfası) kısa bir parça döndür
        if let text = String(data: body.prefix(300), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            return text
        }
        return nil
    }
}

extension AIError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .missingAPIKey(let provider):
            return "\(provider) için API anahtarı bulunamadı. Ayarlar > Yapay Zekâ Sağlayıcıları bölümünden anahtar ekleyin."
        case .invalidConfiguration(let detail):
            return "Sağlayıcı yapılandırması hatalı: \(detail)"
        case .unauthorized(let provider, let message):
            return "\(provider) API anahtarı reddedildi. Anahtarı kontrol edin." + Self.suffix(message)
        case .rateLimited(_, let message):
            return "Yapay zekâ servisinin hız/kota sınırına ulaşıldı. Biraz sonra tekrar deneyin." + Self.suffix(message)
        case .quotaExceeded(let message):
            return message
        case .server(let status, let message):
            return "Yapay zekâ servisinde geçici bir sorun var (Hata \(status)). Lütfen tekrar deneyin." + Self.suffix(message)
        case .badRequest(let status, let message):
            return "İstek servis tarafından kabul edilmedi (Hata \(status))." + Self.suffix(message)
        case .modelNotFound(let model, let message):
            return "'\(model)' modeli bulunamadı veya bu anahtarla kullanılamıyor. Ayarlardan 'Modelleri getir' ile güncel modeli seçin." + Self.suffix(message)
        case .contentBlocked(let reason):
            return "Yanıt, servisin güvenlik filtresine takıldı." + Self.suffix(reason)
        case .emptyResponse:
            return "Yapay zekâ boş bir yanıt döndürdü. Lütfen tekrar deneyin."
        case .decoding(let detail):
            return "Servis yanıtı okunamadı: \(detail)"
        case .network(let detail):
            return "Ağ hatası: \(detail)"
        case .timeout:
            return "Yapay zekâ servisi zamanında yanıt vermedi. Lütfen tekrar deneyin."
        case .cancelled:
            return "İstek iptal edildi."
        case .guardrail(let reason):
            return reason
        case .allProvidersFailed(let details):
            return "Hiçbir yapay zekâ sağlayıcısı yanıt veremedi.\n" + details.map { "• \($0)" }.joined(separator: "\n")
        }
    }

    private static func suffix(_ message: String?) -> String {
        guard let message, !message.isEmpty else { return "" }
        let short = message.count > 220 ? String(message.prefix(220)) + "…" : message
        return " (Servis: \(short))"
    }
}
