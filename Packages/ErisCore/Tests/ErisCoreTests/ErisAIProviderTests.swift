import XCTest
@testable import ErisCore

// MARK: - Test Yardımcıları

final class MockAITransport: AIHTTPTransport, @unchecked Sendable {
    struct Stub {
        var status: Int = 200
        var body: String
        var headers: [String: String] = [:]
    }

    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private let responder: @Sendable (URLRequest) -> Stub

    init(_ responder: @escaping @Sendable (URLRequest) -> Stub) {
        self.responder = responder
    }

    var requests: [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }

    private func respond(_ request: URLRequest) -> (Stub, HTTPURLResponse) {
        lock.lock()
        recorded.append(request)
        lock.unlock()
        let stub = responder(request)
        let http = HTTPURLResponse(url: request.url!, statusCode: stub.status, httpVersion: "HTTP/1.1", headerFields: stub.headers)!
        return (stub, http)
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (stub, http) = respond(request)
        return (Data(stub.body.utf8), http)
    }

    func lines(for request: URLRequest) async throws -> (HTTPURLResponse, AsyncThrowingStream<String, Error>) {
        let (stub, http) = respond(request)
        let lines = stub.body.components(separatedBy: "\n")
        let stream = AsyncThrowingStream<String, Error> { continuation in
            for line in lines { continuation.yield(line) }
            continuation.finish()
        }
        return (http, stream)
    }
}

struct StubContext: ErisAIContextProvider {
    func systemPrompt() async -> String { "Sen Eris'sin." }
    func supplementalContext(for prompt: String, webSearchEnabled: Bool) async -> String? { nil }
    func didCompleteExchange(prompt: String, reply: String) async {}
}

private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
    let data = try XCTUnwrap(request.httpBody)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func makeDefaults() -> UserDefaults {
    let suite = "eris.ai.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return defaults
}

private func makeStore(
    profiles: [AIProviderProfile],
    keys: [UUID: String] = [:],
    environment: [String: String] = [:],
    fallback: Bool = true,
    streaming: Bool = true
) -> AIProviderStore {
    let secrets = InMemoryAISecretStore()
    for (id, key) in keys { _ = secrets.setSecret(key, for: "ai_provider_key_\(id.uuidString)") }
    let store = AIProviderStore(
        defaults: makeDefaults(),
        secretStore: secrets,
        environment: environment,
        infoDictionary: [:],
        legacyKeyLookup: { _ in nil }
    )
    store.update { state in
        state.profiles = profiles
        state.activeProfileID = profiles[0].id
        state.fallbackEnabled = fallback
        state.streamingEnabled = streaming
        state.webContextEnabled = false
    }
    return store
}

private let sampleRequest = AIChatRequest(
    model: "test-model",
    systemPrompt: "Sistem",
    messages: [AIChatMessage(role: .user, content: "Merhaba")],
    temperature: nil,
    maxOutputTokens: 1024
)

// MARK: - İstek Oluşturma

final class ErisAIRequestBuildingTests: XCTestCase {

    func testOpenAIRequestUsesBearerAndMaxCompletionTokensWithoutTemperature() throws {
        let provider = OpenAICompatibleProvider(endpoint: AIProviderEndpoint(kind: .openAI, apiKey: "sk-test"), transport: MockAITransport { _ in .init(body: "{}") })
        let request = try provider.makeChatRequest(sampleRequest, stream: true)
        XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
        let body = try jsonBody(request)
        XCTAssertEqual(body["max_completion_tokens"] as? Int, 1024)
        XCTAssertNil(body["max_tokens"])
        XCTAssertNil(body["temperature"], "Sıcaklık ayarlanmadıysa gönderilmemeli")
        XCTAssertEqual((body["stream_options"] as? [String: Any])?["include_usage"] as? Bool, true)
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.first?["role"] as? String, "system")
        XCTAssertEqual(messages.last?["content"] as? String, "Merhaba")
    }

    func testGroqUsesMaxTokensAndTemperatureWhenSet() throws {
        var request = sampleRequest
        request.temperature = 0.3
        let provider = OpenAICompatibleProvider(endpoint: AIProviderEndpoint(kind: .groq, apiKey: "gsk"), transport: MockAITransport { _ in .init(body: "{}") })
        let urlRequest = try provider.makeChatRequest(request, stream: false)
        XCTAssertEqual(urlRequest.url?.host, "api.groq.com")
        let body = try jsonBody(urlRequest)
        XCTAssertEqual(body["max_tokens"] as? Int, 1024)
        XCTAssertEqual(body["temperature"] as? Double, 0.3)
        XCTAssertNil(body["stream_options"])
    }

    func testAzureUsesApiKeyHeader() throws {
        let endpoint = AIProviderEndpoint(kind: .azureOpenAI, baseURL: "https://eris.openai.azure.com/openai/v1", apiKey: "az-key")
        let request = try OpenAICompatibleProvider(endpoint: endpoint, transport: MockAITransport { _ in .init(body: "{}") }).makeChatRequest(sampleRequest, stream: false)
        XCTAssertEqual(request.value(forHTTPHeaderField: "api-key"), "az-key")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testOllamaNeedsNoKey() throws {
        let request = try OpenAICompatibleProvider(endpoint: AIProviderEndpoint(kind: .ollama, apiKey: nil), transport: MockAITransport { _ in .init(body: "{}") }).makeChatRequest(sampleRequest, stream: false)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:11434/v1/chat/completions")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testMissingKeyThrows() {
        let provider = OpenAICompatibleProvider(endpoint: AIProviderEndpoint(kind: .openAI, apiKey: "  "), transport: MockAITransport { _ in .init(body: "{}") })
        XCTAssertThrowsError(try provider.makeChatRequest(sampleRequest, stream: false)) { error in
            guard case .missingAPIKey = error as? AIError else { return XCTFail("Beklenen missingAPIKey, gelen \(error)") }
        }
    }

    func testInvalidBaseURLThrows() {
        let provider = OpenAICompatibleProvider(endpoint: AIProviderEndpoint(kind: .customOpenAICompatible, baseURL: "ftp://bad", apiKey: nil), transport: MockAITransport { _ in .init(body: "{}") })
        XCTAssertThrowsError(try provider.makeChatRequest(sampleRequest, stream: false))
    }

    func testAnthropicRequestShape() throws {
        let provider = AnthropicProvider(endpoint: AIProviderEndpoint(kind: .anthropic, apiKey: "ak"), transport: MockAITransport { _ in .init(body: "{}") })
        let request = try provider.makeMessagesRequest(sampleRequest, stream: true)
        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "ak")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
        let body = try jsonBody(request)
        XCTAssertEqual(body["system"] as? String, "Sistem")
        XCTAssertEqual(body["max_tokens"] as? Int, 1024)
        XCTAssertEqual(body["stream"] as? Bool, true)
        XCTAssertNil(body["temperature"])
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages[0]["role"] as? String, "user")
    }

    func testGeminiRequestShape() throws {
        var request = sampleRequest
        request.model = "models/gemini-2.5-flash"
        request.messages = [
            AIChatMessage(role: .user, content: "Selam"),
            AIChatMessage(role: .assistant, content: "Merhaba"),
            AIChatMessage(role: .user, content: "Nasılsın?")
        ]
        let provider = GeminiProvider(endpoint: AIProviderEndpoint(kind: .gemini, apiKey: "gk"), transport: MockAITransport { _ in .init(body: "{}") })
        let plain = try provider.makeGenerateRequest(request, stream: false)
        XCTAssertEqual(plain.url?.absoluteString, "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent")
        XCTAssertEqual(plain.value(forHTTPHeaderField: "x-goog-api-key"), "gk")
        let body = try jsonBody(plain)
        let contents = try XCTUnwrap(body["contents"] as? [[String: Any]])
        XCTAssertEqual(contents.map { $0["role"] as? String }, ["user", "model", "user"])
        XCTAssertNotNil(body["systemInstruction"])
        XCTAssertEqual((body["generationConfig"] as? [String: Any])?["maxOutputTokens"] as? Int, 1024)

        let streaming = try provider.makeGenerateRequest(request, stream: true)
        XCTAssertTrue(streaming.url?.absoluteString.hasSuffix(":streamGenerateContent?alt=sse") == true)
    }
}

// MARK: - Yanıt ve Akış Ayrıştırma

final class ErisAIParsingTests: XCTestCase {

    func testOpenAIParseStripsThinkTags() throws {
        let json = #"{"model":"deepseek-reasoner","choices":[{"message":{"content":"<think>gizli</think>Cevap 42"},"finish_reason":"stop"}],"usage":{"prompt_tokens":5,"completion_tokens":3}}"#
        let response = try OpenAICompatibleProvider.parseResponse(Data(json.utf8), kind: .deepSeek, requestedModel: "x")
        XCTAssertEqual(response.text, "Cevap 42")
        XCTAssertEqual(response.usage?.totalTokens, 8)
    }

    func testOpenAIContentFilterIsBlocked() {
        let json = #"{"choices":[{"message":{"content":""},"finish_reason":"content_filter"}]}"#
        XCTAssertThrowsError(try OpenAICompatibleProvider.parseResponse(Data(json.utf8), kind: .openAI, requestedModel: "x")) { error in
            guard case .contentBlocked = error as? AIError else { return XCTFail() }
        }
    }

    func testAnthropicParseUsesOnlyTextBlocks() throws {
        let json = #"{"model":"claude","content":[{"type":"thinking","thinking":"..."},{"type":"text","text":"Merhaba "},{"type":"text","text":"dünya"}],"stop_reason":"end_turn","usage":{"input_tokens":4,"output_tokens":2}}"#
        let response = try AnthropicProvider.parseResponse(Data(json.utf8), requestedModel: "claude")
        XCTAssertEqual(response.text, "Merhaba dünya")
        XCTAssertEqual(response.finishReason, "end_turn")
    }

    func testAnthropicRefusal() {
        let json = #"{"content":[],"stop_reason":"refusal"}"#
        XCTAssertThrowsError(try AnthropicProvider.parseResponse(Data(json.utf8), requestedModel: "c")) { error in
            guard case .contentBlocked = error as? AIError else { return XCTFail() }
        }
    }

    func testGeminiParseSkipsThoughtParts() throws {
        let json = #"{"candidates":[{"content":{"parts":[{"text":"düşünce","thought":true},{"text":"Yanıt"}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":3,"candidatesTokenCount":1}}"#
        let response = try GeminiProvider.parseResponse(Data(json.utf8), requestedModel: "gemini-2.5-flash")
        XCTAssertEqual(response.text, "Yanıt")
    }

    func testGeminiPromptBlocked() {
        let json = #"{"promptFeedback":{"blockReason":"SAFETY"}}"#
        XCTAssertThrowsError(try GeminiProvider.parseResponse(Data(json.utf8), requestedModel: "g")) { error in
            guard case .contentBlocked = error as? AIError else { return XCTFail() }
        }
    }

    func testOpenAIStreamParser() throws {
        var parser = OpenAICompatibleProvider.StreamParser()
        var events: [AIStreamEvent] = []
        for line in [
            #"data: {"choices":[{"delta":{"content":"Mer"}}]}"#,
            "",
            #"data: {"choices":[{"delta":{"content":"haba"},"finish_reason":"stop"}]}"#,
            #"data: {"choices":[],"usage":{"prompt_tokens":1,"completion_tokens":2}}"#,
            "data: [DONE]"
        ] {
            events += try parser.consume(line)
        }
        XCTAssertTrue(parser.isDone)
        XCTAssertEqual(events, [
            .textDelta("Mer"), .textDelta("haba"), .finished(reason: "stop"),
            .usage(AIUsage(inputTokens: 1, outputTokens: 2))
        ])
    }

    func testAnthropicStreamParser() throws {
        var parser = AnthropicProvider.StreamParser()
        var events: [AIStreamEvent] = []
        for line in [
            "event: message_start",
            #"data: {"type":"message_start","message":{"usage":{"input_tokens":7}}}"#,
            #"data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Selam"}}"#,
            #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":1}}"#,
            #"data: {"type":"message_stop"}"#
        ] {
            events += try parser.consume(line)
        }
        XCTAssertTrue(parser.isDone)
        XCTAssertTrue(events.contains(.textDelta("Selam")))
        XCTAssertTrue(events.contains(.finished(reason: "end_turn")))
    }

    func testAnthropicOverloadedStreamErrorIsRetryable() {
        var parser = AnthropicProvider.StreamParser()
        XCTAssertThrowsError(try parser.consume(#"data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#)) { error in
            XCTAssertTrue((error as? AIError)?.isRetryable == true)
        }
    }

    func testGeminiStreamParser() throws {
        var parser = GeminiProvider.StreamParser()
        let events = try parser.consume(#"data: {"candidates":[{"content":{"parts":[{"text":"Hey"}]},"finishReason":"STOP"}]}"#)
        XCTAssertEqual(events, [.textDelta("Hey"), .finished(reason: "STOP")])
    }

    func testModelListParsing() throws {
        let openAI = try OpenAICompatibleProvider.parseModels(Data(#"{"data":[{"id":"gpt-b"},{"id":"gpt-a"}]}"#.utf8))
        XCTAssertEqual(openAI.map(\.id), ["gpt-a", "gpt-b"])
        let gemini = try GeminiProvider.parseModels(Data(#"{"models":[{"name":"models/gemini-2.5-flash","supportedGenerationMethods":["generateContent"]},{"name":"models/embedding-001","supportedGenerationMethods":["embedContent"]}]}"#.utf8))
        XCTAssertEqual(gemini.map(\.id), ["gemini-2.5-flash"])
        let claude = try AnthropicProvider.parseModels(Data(#"{"data":[{"id":"claude-x","display_name":"Claude X"}]}"#.utf8))
        XCTAssertEqual(claude.first?.label.contains("Claude X"), true)
    }

    func testHTTPErrorMapping() {
        func map(_ status: Int, _ body: String = "", retry: String? = nil) -> AIError {
            AIError.fromHTTP(status: status, body: Data(body.utf8), retryAfterHeader: retry, provider: "P", model: "m")
        }
        if case .unauthorized = map(401) {} else { XCTFail("401") }
        if case .modelNotFound = map(404) {} else { XCTFail("404") }
        if case .rateLimited(let after, _) = map(429, retry: "3") { XCTAssertEqual(after, 3) } else { XCTFail("429") }
        if case .unauthorized = map(400, #"{"error":{"message":"API key not valid. Please pass a valid API key."}}"#) {} else { XCTFail("gemini 400 key") }
        XCTAssertTrue(map(503).isRetryable)
        XCTAssertFalse(map(400).isRetryable)
        XCTAssertEqual(AIError.extractErrorMessage(from: Data(#"{"error":{"message":"bad"}}"#.utf8)), "bad")
    }
}

// MARK: - Geçmiş Normalizasyonu

final class ErisAINormalizerTests: XCTestCase {

    func testNormalizerMergesRolesAndDropsLeadingAssistant() {
        let result = AIConversationNormalizer.normalize([
            AIChatMessage(role: .assistant, content: "Eris hazır."),
            AIChatMessage(role: .user, content: "a"),
            AIChatMessage(role: .user, content: "b"),
            AIChatMessage(role: .assistant, content: "  "),
            AIChatMessage(role: .assistant, content: "c")
        ])
        XCTAssertEqual(result, [
            AIChatMessage(role: .user, content: "a\n\nb"),
            AIChatMessage(role: .assistant, content: "c")
        ])
    }

    func testNormalizerRespectsBudgetButKeepsLastMessage() {
        let long = String(repeating: "x", count: 100)
        let result = AIConversationNormalizer.normalize([
            AIChatMessage(role: .user, content: long),
            AIChatMessage(role: .assistant, content: long),
            AIChatMessage(role: .user, content: long)
        ], characterBudget: 150)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.role, .user)
    }

    func testErrorMessagesAreExcludedFromHistory() {
        let messages = AIConversationNormalizer.chatMessages(from: [
            Message(role: .user, content: "soru"),
            Message(role: .assistant, content: "Hata: bağlantı", isError: true)
        ])
        XCTAssertEqual(messages, [AIChatMessage(role: .user, content: "soru")])
    }

    func testBuildMessagesDoesNotDuplicatePrompt() {
        let history = [
            Message(role: .assistant, content: "Eris hazır. Dinliyorum."),
            Message(role: .user, content: "Merhaba")
        ]
        let messages = ErisAIService.buildMessages(prompt: "Merhaba", supplemental: nil, history: history, budget: 10_000)
        XCTAssertEqual(messages, [AIChatMessage(role: .user, content: "Merhaba")])
    }

    func testThinkFilterHandlesSplitTags() {
        var filter = AIThinkTagFilter()
        var output = ""
        for chunk in ["Önce <thi", "nk>gizli düşün", "ce</th", "ink> sonra", " bitti <"] {
            output += filter.process(chunk)
        }
        output += filter.flush()
        XCTAssertEqual(output, "Önce  sonra bitti <")
    }

    func testMessageDecodingIsBackwardCompatible() throws {
        let legacy = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","role":"assistant","content":"eski"}"#
        let message = try JSONDecoder().decode(Message.self, from: Data(legacy.utf8))
        XCTAssertFalse(message.isError)
        XCTAssertEqual(message.content, "eski")
    }
}

// MARK: - Sağlayıcı Mağazası

final class ErisAIProviderStoreTests: XCTestCase {

    func testKeyResolutionOrder() {
        let profile = AIProviderProfile(kind: .anthropic)
        let store = makeStore(profiles: [profile], environment: ["ANTHROPIC_API_KEY": "env-key"])
        XCTAssertEqual(store.resolveAPIKey(for: profile), AIResolvedKey(value: "env-key", source: .environment))
        XCTAssertTrue(store.resolveAPIKey(for: profile).source.isSharedDeveloperKey)

        store.setAPIKey("  user-key  ", for: profile.id)
        XCTAssertEqual(store.resolveAPIKey(for: profile), AIResolvedKey(value: "user-key", source: .userKeychain))

        store.removeAPIKey(for: profile.id)
        XCTAssertEqual(store.resolveAPIKey(for: profile).source, .environment)
    }

    func testLocalProviderNeedsNoKey() {
        let profile = AIProviderProfile(kind: .ollama)
        let store = makeStore(profiles: [profile])
        XCTAssertEqual(store.resolveAPIKey(for: profile).source, .notRequired)
        XCTAssertTrue(store.readiness(of: profile).ready)
    }

    func testMissingKeyReadiness() {
        let profile = AIProviderProfile(kind: .openAI)
        let store = makeStore(profiles: [profile])
        XCTAssertFalse(store.readiness(of: profile).ready)
    }

    func testPersistenceRoundTrip() {
        let defaults = makeDefaults()
        let secrets = InMemoryAISecretStore()
        let first = AIProviderStore(defaults: defaults, secretStore: secrets, environment: [:], infoDictionary: [:], legacyKeyLookup: { _ in nil })
        let added = first.addProfile(kind: .groq)
        first.setActiveProfile(id: added.id)
        first.update { $0.streamingEnabled = false }

        let second = AIProviderStore(defaults: defaults, secretStore: secrets, environment: [:], infoDictionary: [:], legacyKeyLookup: { _ in nil })
        XCTAssertEqual(second.activeProfile.kind, .groq)
        XCTAssertFalse(second.streamingEnabled)
    }

    func testEnvironmentSeedsActiveProvider() {
        let store = AIProviderStore(
            defaults: makeDefaults(),
            secretStore: InMemoryAISecretStore(),
            environment: ["ERIS_AI_PROVIDER": "openrouter", "ERIS_AI_MODEL": "anthropic/claude-sonnet", "OPENROUTER_API_KEY": "or"],
            infoDictionary: [:],
            legacyKeyLookup: { _ in nil }
        )
        XCTAssertEqual(store.activeProfile.kind, .openRouter)
        XCTAssertEqual(store.activeProfile.model, "anthropic/claude-sonnet")
        XCTAssertTrue(store.profiles.contains { $0.kind == .gemini })
    }

    func testProfileChainRespectsFallbackSetting() {
        let a = AIProviderProfile(kind: .openAI)
        let b = AIProviderProfile(kind: .anthropic)
        let c = AIProviderProfile(kind: .groq, isEnabled: false)
        let store = makeStore(profiles: [a, b, c])
        XCTAssertEqual(store.profileChain().map(\.id), [a.id, b.id])
        store.update { $0.fallbackEnabled = false }
        XCTAssertEqual(store.profileChain().map(\.id), [a.id])
    }

    func testLegacyGeminiKeyMigration() {
        let store = makeStore(profiles: [AIProviderProfile(kind: .gemini)])
        var deleted = false
        store.migrateLegacyGeminiKey(read: { "legacy-key" }, delete: { deleted = true })
        XCTAssertTrue(deleted)
        XCTAssertEqual(store.resolveAPIKey(for: store.activeProfile).value, "legacy-key")
    }

    func testCannotDeleteLastProfile() {
        let only = AIProviderProfile(kind: .gemini)
        let store = makeStore(profiles: [only])
        store.removeProfile(id: only.id)
        XCTAssertEqual(store.profiles.count, 1)
    }
}

// MARK: - Servis (uçtan uca, sahte ağ ile)

final class ErisAIServiceTests: XCTestCase {

    private func makeService(store: AIProviderStore, transport: MockAITransport) -> ErisAIService {
        ErisAIService(store: store, transport: transport, context: StubContext(), quota: UnlimitedQuotaGuard(), retryBaseDelay: 0, maxRetries: 2)
    }

    private func collect(_ stream: AsyncThrowingStream<AIStreamEvent, Error>) async throws -> (text: String, events: [AIStreamEvent]) {
        var text = ""
        var events: [AIStreamEvent] = []
        for try await event in stream {
            events.append(event)
            if case .textDelta(let delta) = event { text += delta }
        }
        return (text, events)
    }

    func testStreamingReplyFromOpenAICompatibleProvider() async throws {
        let profile = AIProviderProfile(kind: .groq)
        let store = makeStore(profiles: [profile], keys: [profile.id: "gsk"])
        let transport = MockAITransport { _ in
            .init(body: [
                #"data: {"choices":[{"delta":{"content":"Mer"}}]}"#,
                #"data: {"choices":[{"delta":{"content":"haba"},"finish_reason":"stop"}]}"#,
                "data: [DONE]"
            ].joined(separator: "\n"))
        }
        let result = try await collect(makeService(store: store, transport: transport).streamReply(prompt: "Selam", history: []))
        XCTAssertEqual(result.text, "Merhaba")
        XCTAssertEqual(result.events.first, .providerSelected(name: profile.name, model: profile.model))
        let body = try jsonBody(XCTUnwrap(transport.requests.first))
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.first?["content"] as? String, "Sen Eris'sin.")
    }

    func testNonStreamingChatWithAnthropic() async throws {
        let profile = AIProviderProfile(kind: .anthropic)
        let store = makeStore(profiles: [profile], keys: [profile.id: "ak"], streaming: false)
        let transport = MockAITransport { _ in
            .init(body: #"{"content":[{"type":"text","text":"Claude burada"}],"stop_reason":"end_turn","usage":{"input_tokens":3,"output_tokens":2}}"#)
        }
        let service = makeService(store: store, transport: transport)
        let reply = try await service.chat(prompt: "Merhaba", history: [])
        XCTAssertEqual(reply, "Claude burada")
        XCTAssertEqual(service.lastUsage?.totalTokens, 5)
        XCTAssertEqual(service.lastProviderName, profile.name)
    }

    func testRetriesTransientErrorThenSucceeds() async throws {
        let profile = AIProviderProfile(kind: .gemini)
        let store = makeStore(profiles: [profile], keys: [profile.id: "gk"], streaming: false)
        let counter = Counter()
        let transport = MockAITransport { _ in
            if counter.next() == 1 { return .init(status: 503, body: #"{"error":{"message":"overloaded"}}"#) }
            return .init(body: #"{"candidates":[{"content":{"parts":[{"text":"Tamam"}]},"finishReason":"STOP"}]}"#)
        }
        let reply = try await makeService(store: store, transport: transport).chat(prompt: "Test")
        XCTAssertEqual(reply, "Tamam")
        XCTAssertEqual(transport.requests.count, 2)
    }

    func testFallsBackToNextProvider() async throws {
        let primary = AIProviderProfile(kind: .openAI)
        let backup = AIProviderProfile(kind: .anthropic)
        let store = makeStore(profiles: [primary, backup], keys: [primary.id: "sk", backup.id: "ak"], streaming: false)
        let transport = MockAITransport { request in
            if request.url?.host == "api.openai.com" {
                return .init(status: 401, body: #"{"error":{"message":"Incorrect API key"}}"#)
            }
            return .init(body: #"{"content":[{"type":"text","text":"Yedekten yanıt"}],"stop_reason":"end_turn"}"#)
        }
        let service = makeService(store: store, transport: transport)
        let result = try await collect(service.streamReply(prompt: "Selam", forceStreaming: false))
        XCTAssertEqual(result.text, "Yedekten yanıt")
        XCTAssertTrue(result.events.contains(.providerSelected(name: backup.name, model: backup.model)))
        XCTAssertEqual(service.lastProviderName, backup.name)
    }

    func testNoFallbackWhenDisabled() async {
        let primary = AIProviderProfile(kind: .openAI)
        let backup = AIProviderProfile(kind: .anthropic)
        let store = makeStore(profiles: [primary, backup], keys: [primary.id: "sk", backup.id: "ak"], fallback: false, streaming: false)
        let transport = MockAITransport { _ in .init(status: 401, body: "{}") }
        do {
            _ = try await makeService(store: store, transport: transport).chat(prompt: "Selam")
            XCTFail("Hata bekleniyordu")
        } catch {
            guard case .unauthorized = error as? AIError else { return XCTFail("Beklenen unauthorized, gelen \(error)") }
        }
        XCTAssertEqual(transport.requests.count, 1)
    }

    func testMissingKeyGivesClearError() async {
        let store = makeStore(profiles: [AIProviderProfile(kind: .openAI)])
        let transport = MockAITransport { _ in .init(body: "{}") }
        do {
            _ = try await makeService(store: store, transport: transport).chat(prompt: "Selam")
            XCTFail("Hata bekleniyordu")
        } catch {
            guard case .missingAPIKey = error as? AIError else { return XCTFail("Beklenen missingAPIKey, gelen \(error)") }
            XCTAssertTrue(error.localizedDescription.contains("anahtar"))
        }
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testAllProvidersFailedListsEachFailure() async {
        let a = AIProviderProfile(kind: .openAI)
        let b = AIProviderProfile(kind: .groq)
        let store = makeStore(profiles: [a, b], keys: [a.id: "1", b.id: "2"], streaming: false)
        let transport = MockAITransport { _ in .init(status: 404, body: #"{"error":{"message":"model not found"}}"#) }
        do {
            _ = try await makeService(store: store, transport: transport).chat(prompt: "Selam")
            XCTFail("Hata bekleniyordu")
        } catch {
            guard case .allProvidersFailed(let failures) = error as? AIError else { return XCTFail("Gelen \(error)") }
            XCTAssertEqual(failures.count, 2)
        }
    }

    func testTestConnectionReportsSuccess() async {
        let profile = AIProviderProfile(kind: .mistral)
        let store = makeStore(profiles: [profile], keys: [profile.id: "m"])
        let transport = MockAITransport { _ in .init(body: #"{"choices":[{"message":{"content":"tamam"},"finish_reason":"stop"}]}"#) }
        let result = await makeService(store: store, transport: transport).testConnection(profile: profile)
        XCTAssertTrue(result.success, result.message)
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func next() -> Int {
        lock.lock(); defer { lock.unlock() }
        value += 1
        return value
    }
}
