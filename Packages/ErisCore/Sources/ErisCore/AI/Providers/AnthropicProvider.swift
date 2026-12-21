//
//  AnthropicProvider.swift
//  ErisCore
//
//  Anthropic Messages API (POST /v1/messages) istemcisi. Swift için resmî SDK
//  bulunmadığından REST üzerinden konuşur.
//

import Foundation

public struct AnthropicProvider: AIChatProvider {
    public static let apiVersion = "2023-06-01"

    public let endpoint: AIProviderEndpoint
    private let transport: AIHTTPTransport

    public init(endpoint: AIProviderEndpoint, transport: AIHTTPTransport) {
        self.endpoint = endpoint
        self.transport = transport
    }

    private func applyHeaders(_ key: String?, to request: inout URLRequest) {
        if let key {
            request.setValue(key, forHTTPHeaderField: "x-api-key")
        }
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        endpoint.applyExtraHeaders(to: &request)
    }

    // MARK: İstek Oluşturma

    public func makeMessagesRequest(_ request: AIChatRequest, stream: Bool) throws -> URLRequest {
        let key = try endpoint.requireKey()
        let model = request.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else {
            throw AIError.invalidConfiguration("Model adı boş. Ayarlardan bir Claude modeli seçin.")
        }

        let messages: [[String: Any]] = request.messages
            .filter { $0.role != .system }
            .map { ["role": $0.role.rawValue, "content": $0.content] }

        var body: [String: Any] = [
            "model": model,
            "max_tokens": request.maxOutputTokens,
            "messages": messages
        ]
        if let system = request.systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !system.isEmpty {
            body["system"] = system
        }
        // Yeni Claude modelleri örnekleme parametrelerini kabul etmez; yalnızca kullanıcı açıkça ayarladıysa gönderilir.
        if let temperature = request.temperature {
            body["temperature"] = temperature
        }
        if stream {
            body["stream"] = true
        }
        if !request.tools.isEmpty {
            body["tools"] = request.tools.map { tool -> [String: Any] in
                [
                    "name": tool.name,
                    "description": tool.description,
                    "input_schema": tool.parametersObject
                ]
            }
        }

        var urlRequest = URLRequest(url: try AIRequestRunner.url(base: endpoint.baseURL, path: "messages"))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(stream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        applyHeaders(key, to: &urlRequest)
        urlRequest.httpBody = try AIRequestRunner.jsonBody(body)
        return urlRequest
    }

    // MARK: Tek Parça Yanıt

    public func complete(_ request: AIChatRequest) async throws -> AIChatResponse {
        let urlRequest = try makeMessagesRequest(request, stream: false)
        let data = try await AIRequestRunner.send(urlRequest, transport: transport, provider: endpoint.displayName, model: request.model)
        return try Self.parseResponse(data, requestedModel: request.model)
    }

    public static func parseResponse(_ data: Data, requestedModel: String) throws -> AIChatResponse {
        let json = try AIRequestRunner.jsonObject(from: data)
        if (json["type"] as? String) == "error" {
            let message = (json["error"] as? [String: Any])?["message"] as? String
            throw AIError.server(status: 500, message: message)
        }
        let blocks = json["content"] as? [[String: Any]] ?? []
        // Yalnızca "text" blokları; düşünme (thinking) blokları kullanıcıya gösterilmez.
        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let stopReason = json["stop_reason"] as? String
        let toolCalls: [AIToolCall] = blocks
            .filter { ($0["type"] as? String) == "tool_use" }
            .enumerated()
            .compactMap { index, block in
                guard let name = block["name"] as? String, !name.isEmpty else { return nil }
                return AIToolCall(
                    id: (block["id"] as? String) ?? "toolu_\(index)",
                    name: name,
                    argumentsJSON: AIToolCall.jsonString(from: block["input"])
                )
            }
        if text.isEmpty && toolCalls.isEmpty {
            if stopReason == "refusal" { throw AIError.contentBlocked(reason: "refusal") }
            throw AIError.emptyResponse
        }
        var usage: AIUsage?
        if let usageObject = json["usage"] as? [String: Any] {
            usage = AIUsage(
                inputTokens: AIJSON.int(usageObject["input_tokens"]),
                outputTokens: AIJSON.int(usageObject["output_tokens"])
            )
        }
        return AIChatResponse(
            text: text,
            model: (json["model"] as? String) ?? requestedModel,
            providerKind: .anthropic,
            finishReason: stopReason,
            usage: usage,
            toolCalls: toolCalls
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
            try provider.makeMessagesRequest(request, stream: true)
        }
    }

    public struct StreamParser: AIStreamLineParser {
        public private(set) var isDone = false
        private var producedText = false
        /// Akıştaki tool_use blokları (blok index'i → kimlik, ad, birikmiş JSON).
        private var toolBlocks: [Int: (id: String, name: String, json: String)] = [:]

        public init() {}

        public mutating func consume(_ line: String) throws -> [AIStreamEvent] {
            guard let payload = AIServerSentEvents.payload(from: line), !payload.isEmpty else { return [] }
            let json = try AIServerSentEvents.jsonObject(from: payload)
            switch json["type"] as? String {
            case "content_block_start":
                if let block = json["content_block"] as? [String: Any],
                   (block["type"] as? String) == "tool_use",
                   let index = AIJSON.int(json["index"]),
                   let name = block["name"] as? String {
                    toolBlocks[index] = ((block["id"] as? String) ?? "toolu_\(index)", name, "")
                }
                return []
            case "content_block_delta":
                guard let delta = json["delta"] as? [String: Any] else { return [] }
                switch delta["type"] as? String {
                case "text_delta":
                    if let text = delta["text"] as? String, !text.isEmpty {
                        producedText = true
                        return [.textDelta(text)]
                    }
                case "input_json_delta":
                    if let index = AIJSON.int(json["index"]), let part = delta["partial_json"] as? String, toolBlocks[index] != nil {
                        toolBlocks[index]?.json += part
                    }
                default:
                    break
                }
                return []
            case "content_block_stop":
                if let index = AIJSON.int(json["index"]), let block = toolBlocks.removeValue(forKey: index) {
                    producedText = true
                    return [.toolCall(AIToolCall(id: block.id, name: block.name, argumentsJSON: block.json))]
                }
                return []
            case "message_start":
                if let message = json["message"] as? [String: Any],
                   let usage = message["usage"] as? [String: Any] {
                    return [.usage(AIUsage(inputTokens: AIJSON.int(usage["input_tokens"]), outputTokens: nil))]
                }
                return []
            case "message_delta":
                var events: [AIStreamEvent] = []
                if let usage = json["usage"] as? [String: Any], let output = AIJSON.int(usage["output_tokens"]) {
                    events.append(.usage(AIUsage(inputTokens: nil, outputTokens: output)))
                }
                if let delta = json["delta"] as? [String: Any], let reason = delta["stop_reason"] as? String {
                    if reason == "refusal" && !producedText {
                        throw AIError.contentBlocked(reason: "refusal")
                    }
                    events.append(.finished(reason: reason))
                }
                return events
            case "message_stop":
                isDone = true
                return []
            case "error":
                let error = json["error"] as? [String: Any]
                let message = error?["message"] as? String
                if (error?["type"] as? String) == "overloaded_error" {
                    throw AIError.server(status: 529, message: message)
                }
                throw AIError.server(status: 500, message: message)
            default:
                return []
            }
        }
    }

    // MARK: Modeller

    public func listModels() async throws -> [AIModelInfo] {
        let key = try endpoint.requireKey()
        var urlRequest = URLRequest(url: try AIRequestRunner.url(
            base: endpoint.baseURL,
            path: "models",
            query: [URLQueryItem(name: "limit", value: "100")]
        ))
        urlRequest.httpMethod = "GET"
        applyHeaders(key, to: &urlRequest)
        let data = try await AIRequestRunner.send(urlRequest, transport: transport, provider: endpoint.displayName, model: "-")
        return try Self.parseModels(data)
    }

    public static func parseModels(_ data: Data) throws -> [AIModelInfo] {
        let json = try AIRequestRunner.jsonObject(from: data)
        let items = json["data"] as? [[String: Any]] ?? []
        return items.compactMap { item in
            guard let id = item["id"] as? String else { return nil }
            return AIModelInfo(id: id, displayName: item["display_name"] as? String)
        }
    }
}
