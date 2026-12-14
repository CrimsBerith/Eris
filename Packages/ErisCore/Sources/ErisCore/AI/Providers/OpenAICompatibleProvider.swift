//
//  OpenAICompatibleProvider.swift
//  ErisCore
//
//  OpenAI Chat Completions protokolünü konuşan her servis için tek istemci:
//  OpenAI, Azure OpenAI, OpenRouter, Groq, DeepSeek, Mistral, xAI, Together,
//  Ollama, LM Studio ve özel sunucular.
//

import Foundation

public struct OpenAICompatibleProvider: AIChatProvider {
    public let endpoint: AIProviderEndpoint
    private let transport: AIHTTPTransport

    public init(endpoint: AIProviderEndpoint, transport: AIHTTPTransport) {
        self.endpoint = endpoint
        self.transport = transport
    }

    // MARK: İstek Oluşturma

    public func makeChatRequest(_ request: AIChatRequest, stream: Bool) throws -> URLRequest {
        let key = try endpoint.requireKey()
        let model = request.model.trimmingCharacters(in: .whitespacesAndNewlines)
        if model.isEmpty && !endpoint.kind.allowsEmptyModel {
            throw AIError.invalidConfiguration("Model adı boş. Ayarlardan bir model seçin.")
        }

        var messages: [[String: Any]] = []
        if let system = request.systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !system.isEmpty {
            messages.append(["role": "system", "content": system])
        }
        for message in request.messages where message.role != .system {
            messages.append(["role": message.role.rawValue, "content": message.content])
        }

        var body: [String: Any] = [
            "messages": messages,
            "stream": stream
        ]
        if !model.isEmpty { body["model"] = model }
        if endpoint.kind.usesMaxCompletionTokens {
            body["max_completion_tokens"] = request.maxOutputTokens
        } else {
            body["max_tokens"] = request.maxOutputTokens
        }
        if let temperature = request.temperature {
            body["temperature"] = temperature
        }
        if stream && endpoint.kind.supportsStreamUsageOption {
            body["stream_options"] = ["include_usage": true]
        }

        var urlRequest = URLRequest(url: try AIRequestRunner.url(base: endpoint.baseURL, path: "chat/completions"))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(stream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        applyAuth(key, to: &urlRequest)
        if endpoint.kind == .openRouter {
            urlRequest.setValue("Eris", forHTTPHeaderField: "X-Title")
        }
        endpoint.applyExtraHeaders(to: &urlRequest)
        urlRequest.httpBody = try AIRequestRunner.jsonBody(body)
        return urlRequest
    }

    private func applyAuth(_ key: String?, to request: inout URLRequest) {
        guard let key else { return }
        if endpoint.kind.authHeaderName == "Authorization" {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        } else {
            request.setValue(key, forHTTPHeaderField: endpoint.kind.authHeaderName)
        }
    }

    // MARK: Tek Parça Yanıt

    public func complete(_ request: AIChatRequest) async throws -> AIChatResponse {
        let urlRequest = try makeChatRequest(request, stream: false)
        let data = try await AIRequestRunner.send(urlRequest, transport: transport, provider: endpoint.displayName, model: request.model)
        return try Self.parseResponse(data, kind: endpoint.kind, requestedModel: request.model)
    }

    public static func parseResponse(_ data: Data, kind: AIProviderKind, requestedModel: String) throws -> AIChatResponse {
        let json = try AIRequestRunner.jsonObject(from: data)
        if let errorObject = json["error"] {
            let message = (errorObject as? [String: Any])?["message"] as? String ?? "\(errorObject)"
            throw AIError.badRequest(status: 200, message: message)
        }
        guard let choices = json["choices"] as? [[String: Any]], let first = choices.first else {
            throw AIError.decoding("'choices' alanı yok.")
        }
        let message = first["message"] as? [String: Any]
        let finishReason = first["finish_reason"] as? String
        let text = AIJSON.text(fromContent: message?["content"]) ?? ""
        let usage = parseUsage(json["usage"])
        let cleaned = AIThinkTagFilter.strip(text).trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            if finishReason == "content_filter" { throw AIError.contentBlocked(reason: "content_filter") }
            if let refusal = message?["refusal"] as? String, !refusal.isEmpty {
                throw AIError.contentBlocked(reason: refusal)
            }
            throw AIError.emptyResponse
        }
        return AIChatResponse(
            text: cleaned,
            model: (json["model"] as? String) ?? requestedModel,
            providerKind: kind,
            finishReason: finishReason,
            usage: usage
        )
    }

    static func parseUsage(_ value: Any?) -> AIUsage? {
        guard let usage = value as? [String: Any] else { return nil }
        return AIUsage(
            inputTokens: AIJSON.int(usage["prompt_tokens"]),
            outputTokens: AIJSON.int(usage["completion_tokens"])
        )
    }

    // MARK: Akış

    public func stream(_ request: AIChatRequest) -> AsyncThrowingStream<AIStreamEvent, Error> {
        let provider = self
        return AIRequestRunner.stream(
            transport: transport,
            provider: endpoint.displayName,
            model: request.model,
            parser: StreamParser()
        ) {
            try provider.makeChatRequest(request, stream: true)
        }
    }

    public struct StreamParser: AIStreamLineParser {
        public private(set) var isDone = false

        public init() {}

        public mutating func consume(_ line: String) throws -> [AIStreamEvent] {
            guard let payload = AIServerSentEvents.payload(from: line) else { return [] }
            if payload == "[DONE]" {
                isDone = true
                return []
            }
            let json = try AIServerSentEvents.jsonObject(from: payload)
            if let errorObject = json["error"] {
                let message = (errorObject as? [String: Any])?["message"] as? String ?? "\(errorObject)"
                throw AIError.server(status: 500, message: message)
            }
            var events: [AIStreamEvent] = []
            if let choices = json["choices"] as? [[String: Any]], let first = choices.first {
                if let delta = first["delta"] as? [String: Any],
                   let text = AIJSON.text(fromContent: delta["content"]), !text.isEmpty {
                    events.append(.textDelta(text))
                }
                if let reason = first["finish_reason"] as? String {
                    events.append(.finished(reason: reason))
                }
            }
            if let usage = OpenAICompatibleProvider.parseUsage(json["usage"]) {
                events.append(.usage(usage))
            }
            return events
        }
    }

    // MARK: Modeller

    public func listModels() async throws -> [AIModelInfo] {
        let key = try endpoint.requireKey()
        var urlRequest = URLRequest(url: try AIRequestRunner.url(base: endpoint.baseURL, path: "models"))
        urlRequest.httpMethod = "GET"
        applyAuth(key, to: &urlRequest)
        endpoint.applyExtraHeaders(to: &urlRequest)
        let data = try await AIRequestRunner.send(urlRequest, transport: transport, provider: endpoint.displayName, model: "-")
        return try Self.parseModels(data)
    }

    public static func parseModels(_ data: Data) throws -> [AIModelInfo] {
        let json = try AIRequestRunner.jsonObject(from: data)
        // OpenAI: { data: [...] }  —  Ollama yerel API: { models: [...] }
        let items = (json["data"] as? [[String: Any]]) ?? (json["models"] as? [[String: Any]]) ?? []
        let models = items.compactMap { item -> AIModelInfo? in
            guard let id = (item["id"] as? String) ?? (item["name"] as? String) ?? (item["model"] as? String) else { return nil }
            return AIModelInfo(id: id, displayName: item["name"] as? String)
        }
        return models.sorted { $0.id.localizedCaseInsensitiveCompare($1.id) == .orderedAscending }
    }
}
