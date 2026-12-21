//
//  GeminiProvider.swift
//  ErisCore
//
//  Google Gemini (Generative Language API) istemcisi.
//

import Foundation

public struct GeminiProvider: AIChatProvider {
    public let endpoint: AIProviderEndpoint
    private let transport: AIHTTPTransport

    public init(endpoint: AIProviderEndpoint, transport: AIHTTPTransport) {
        self.endpoint = endpoint
        self.transport = transport
    }

    /// "models/gemini-2.5-flash" → "gemini-2.5-flash"
    public static func normalizedModelName(_ model: String) -> String {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("models/") ? String(trimmed.dropFirst("models/".count)) : trimmed
    }

    private func applyHeaders(_ key: String?, to request: inout URLRequest) {
        if let key {
            request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        }
        endpoint.applyExtraHeaders(to: &request)
    }

    // MARK: İstek Oluşturma

    public func makeGenerateRequest(_ request: AIChatRequest, stream: Bool) throws -> URLRequest {
        let key = try endpoint.requireKey()
        let model = Self.normalizedModelName(request.model)
        guard !model.isEmpty else {
            throw AIError.invalidConfiguration("Model adı boş. Ayarlardan bir Gemini modeli seçin.")
        }

        let contents: [[String: Any]] = request.messages
            .filter { $0.role != .system }
            .map { message in
                [
                    "role": message.role == .assistant ? "model" : "user",
                    "parts": [["text": message.content]]
                ]
            }

        var generationConfig: [String: Any] = ["maxOutputTokens": request.maxOutputTokens]
        if let temperature = request.temperature {
            generationConfig["temperature"] = temperature
        }

        var body: [String: Any] = [
            "contents": contents,
            "generationConfig": generationConfig
        ]
        if let system = request.systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !system.isEmpty {
            body["systemInstruction"] = ["parts": [["text": system]]]
        }
        if !request.tools.isEmpty {
            let declarations = request.tools.map { tool -> [String: Any] in
                [
                    "name": tool.name,
                    "description": tool.description,
                    "parameters": tool.parametersObject
                ]
            }
            body["tools"] = [["functionDeclarations": declarations]]
        }

        let path = "models/\(model):" + (stream ? "streamGenerateContent" : "generateContent")
        let query = stream ? [URLQueryItem(name: "alt", value: "sse")] : []
        var urlRequest = URLRequest(url: try AIRequestRunner.url(base: endpoint.baseURL, path: path, query: query))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyHeaders(key, to: &urlRequest)
        urlRequest.httpBody = try AIRequestRunner.jsonBody(body)
        return urlRequest
    }

    // MARK: Tek Parça Yanıt

    public func complete(_ request: AIChatRequest) async throws -> AIChatResponse {
        let urlRequest = try makeGenerateRequest(request, stream: false)
        let data = try await AIRequestRunner.send(urlRequest, transport: transport, provider: endpoint.displayName, model: request.model)
        return try Self.parseResponse(data, requestedModel: request.model)
    }

    struct Chunk {
        var text: String
        var finishReason: String?
        var usage: AIUsage?
        var blockReason: String?
        var toolCalls: [AIToolCall] = []
    }

    static func parseChunk(_ json: [String: Any]) -> Chunk {
        var chunk = Chunk(text: "")
        if let feedback = json["promptFeedback"] as? [String: Any], let reason = feedback["blockReason"] as? String {
            chunk.blockReason = reason
        }
        if let candidates = json["candidates"] as? [[String: Any]], let first = candidates.first {
            chunk.finishReason = first["finishReason"] as? String
            if let content = first["content"] as? [String: Any], let parts = content["parts"] as? [[String: Any]] {
                // Düşünme parçaları ("thought": true) kullanıcıya gösterilmez.
                chunk.text = parts
                    .filter { ($0["thought"] as? Bool) != true }
                    .compactMap { $0["text"] as? String }
                    .joined()
                for part in parts {
                    guard let call = part["functionCall"] as? [String: Any],
                          let name = call["name"] as? String, !name.isEmpty else { continue }
                    let id = (call["id"] as? String) ?? "gemini_\(name)_\(chunk.toolCalls.count)"
                    chunk.toolCalls.append(AIToolCall(id: id, name: name, argumentsJSON: AIToolCall.jsonString(from: call["args"])))
                }
            }
        }
        if let usage = json["usageMetadata"] as? [String: Any] {
            chunk.usage = AIUsage(
                inputTokens: AIJSON.int(usage["promptTokenCount"]),
                outputTokens: AIJSON.int(usage["candidatesTokenCount"])
            )
        }
        return chunk
    }

    static let blockingFinishReasons: Set<String> = ["SAFETY", "RECITATION", "BLOCKLIST", "PROHIBITED_CONTENT", "SPII", "IMAGE_SAFETY"]

    public static func parseResponse(_ data: Data, requestedModel: String) throws -> AIChatResponse {
        let json = try AIRequestRunner.jsonObject(from: data)
        let chunk = parseChunk(json)
        if let block = chunk.blockReason {
            throw AIError.contentBlocked(reason: block)
        }
        let text = chunk.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty && chunk.toolCalls.isEmpty {
            if let reason = chunk.finishReason, blockingFinishReasons.contains(reason) {
                throw AIError.contentBlocked(reason: reason)
            }
            if chunk.finishReason == "MAX_TOKENS" {
                throw AIError.badRequest(status: 200, message: "Model yanıt üretmeden token sınırına ulaştı. Ayarlardan 'Maks. yanıt uzunluğu' değerini artırın.")
            }
            throw AIError.emptyResponse
        }
        return AIChatResponse(
            text: text,
            model: (json["modelVersion"] as? String) ?? normalizedModelName(requestedModel),
            providerKind: .gemini,
            finishReason: chunk.finishReason,
            usage: chunk.usage,
            toolCalls: chunk.toolCalls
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
            try provider.makeGenerateRequest(request, stream: true)
        }
    }

    public struct StreamParser: AIStreamLineParser {
        public let isDone = false
        private var producedText = false

        public init() {}

        public mutating func consume(_ line: String) throws -> [AIStreamEvent] {
            guard let payload = AIServerSentEvents.payload(from: line), !payload.isEmpty else { return [] }
            let json = try AIServerSentEvents.jsonObject(from: payload)
            if let errorObject = json["error"] as? [String: Any] {
                throw AIError.server(status: AIJSON.int(errorObject["code"]) ?? 500, message: errorObject["message"] as? String)
            }
            let chunk = GeminiProvider.parseChunk(json)
            if let block = chunk.blockReason {
                throw AIError.contentBlocked(reason: block)
            }
            var events: [AIStreamEvent] = []
            if !chunk.text.isEmpty {
                producedText = true
                events.append(.textDelta(chunk.text))
            }
            for call in chunk.toolCalls {
                producedText = true
                events.append(.toolCall(call))
            }
            if let usage = chunk.usage {
                events.append(.usage(usage))
            }
            if let reason = chunk.finishReason {
                if !producedText && GeminiProvider.blockingFinishReasons.contains(reason) {
                    throw AIError.contentBlocked(reason: reason)
                }
                events.append(.finished(reason: reason))
            }
            return events
        }
    }

    // MARK: Modeller

    public func listModels() async throws -> [AIModelInfo] {
        let key = try endpoint.requireKey()
        var urlRequest = URLRequest(url: try AIRequestRunner.url(
            base: endpoint.baseURL,
            path: "models",
            query: [URLQueryItem(name: "pageSize", value: "200")]
        ))
        urlRequest.httpMethod = "GET"
        applyHeaders(key, to: &urlRequest)
        let data = try await AIRequestRunner.send(urlRequest, transport: transport, provider: endpoint.displayName, model: "-")
        return try Self.parseModels(data)
    }

    public static func parseModels(_ data: Data) throws -> [AIModelInfo] {
        let json = try AIRequestRunner.jsonObject(from: data)
        let items = json["models"] as? [[String: Any]] ?? []
        return items.compactMap { item in
            guard let name = item["name"] as? String else { return nil }
            if let methods = item["supportedGenerationMethods"] as? [String], !methods.contains("generateContent") {
                return nil
            }
            return AIModelInfo(id: normalizedModelName(name), displayName: item["displayName"] as? String)
        }
    }
}
