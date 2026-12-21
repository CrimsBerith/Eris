//
//  AIChatProvider.swift
//  ErisCore
//

import Foundation

/// Tüm sağlayıcıların uyduğu ortak arayüz.
public protocol AIChatProvider: Sendable {
    var endpoint: AIProviderEndpoint { get }
    func complete(_ request: AIChatRequest) async throws -> AIChatResponse
    func stream(_ request: AIChatRequest) -> AsyncThrowingStream<AIStreamEvent, Error>
    func listModels() async throws -> [AIModelInfo]
}

/// Bir sağlayıcıya bağlanmak için gereken çözümlenmiş bilgiler.
public struct AIProviderEndpoint: Equatable, Sendable {
    public var kind: AIProviderKind
    public var baseURL: String
    public var apiKey: String?
    public var extraHeaders: [String: String]
    public var displayName: String

    public init(kind: AIProviderKind, baseURL: String? = nil, apiKey: String?, extraHeaders: [String: String] = [:], displayName: String? = nil) {
        self.kind = kind
        let trimmed = (baseURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.baseURL = trimmed.isEmpty ? kind.defaultBaseURL : trimmed
        let key = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.apiKey = (key?.isEmpty ?? true) ? nil : key
        self.extraHeaders = extraHeaders
        self.displayName = displayName ?? kind.displayName
    }

    func requireKey() throws -> String? {
        if kind.requiresAPIKey && apiKey == nil {
            throw AIError.missingAPIKey(provider: displayName)
        }
        return apiKey
    }

    func applyExtraHeaders(to request: inout URLRequest) {
        for (name, value) in extraHeaders where !name.trimmingCharacters(in: .whitespaces).isEmpty {
            request.setValue(value, forHTTPHeaderField: name)
        }
    }
}

public enum AIProviderFactory {
    public static func make(endpoint: AIProviderEndpoint, transport: AIHTTPTransport) -> AIChatProvider {
        switch endpoint.kind.family {
        case .gemini:
            return GeminiProvider(endpoint: endpoint, transport: transport)
        case .anthropic:
            return AnthropicProvider(endpoint: endpoint, transport: transport)
        case .openAICompatible:
            return OpenAICompatibleProvider(endpoint: endpoint, transport: transport)
        case .appleOnDevice:
            return AppleOnDeviceProvider(endpoint: endpoint)
        }
    }
}

// MARK: - Ortak Ayrıştırma Yardımcıları

enum AIJSON {
    static func int(_ value: Any?) -> Int? {
        if let int = value as? Int { return int }
        if let number = value as? NSNumber { return number.intValue }
        if let double = value as? Double { return Int(double) }
        return nil
    }

    /// İçerik bazen düz metin, bazen parça dizisi olarak gelir (ör. bazı OpenAI uyumlu sunucular).
    static func text(fromContent value: Any?) -> String? {
        if let string = value as? String { return string }
        if let parts = value as? [[String: Any]] {
            let texts = parts.compactMap { part -> String? in
                if let type = part["type"] as? String, type != "text" && type != "output_text" { return nil }
                return part["text"] as? String
            }
            return texts.isEmpty ? nil : texts.joined()
        }
        return nil
    }
}
