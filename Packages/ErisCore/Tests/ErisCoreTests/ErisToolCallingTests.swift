import XCTest
@testable import ErisCore

// MARK: - Yardımcılar

private func requestBody(_ request: URLRequest) throws -> [String: Any] {
    let data = try XCTUnwrap(request.httpBody)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func makeToolStore(profile: AIProviderProfile, key: String, streaming: Bool) -> AIProviderStore {
    let suite = "eris.tools.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    let secrets = InMemoryAISecretStore()
    _ = secrets.setSecret(key, for: "ai_provider_key_\(profile.id.uuidString)")
    let store = AIProviderStore(
        defaults: defaults,
        secretStore: secrets,
        environment: [:],
        infoDictionary: [:],
        legacyKeyLookup: { _ in nil }
    )
    store.update { state in
        state.profiles = [profile]
        state.activeProfileID = profile.id
        state.fallbackEnabled = false
        state.streamingEnabled = streaming
        state.webContextEnabled = false
    }
    return store
}

private let noteTool = AITool(
    name: "save_note",
    description: "Not kaydet",
    parametersJSON: #"{"type":"object","properties":{"title":{"type":"string"}},"required":["title"]}"#
)

private func toolRequest(_ tools: [AITool]) -> AIChatRequest {
    AIChatRequest(model: "m", messages: [AIChatMessage(role: .user, content: "Kira 12 bin, not al")], tools: tools)
}

// MARK: - İstek gövdeleri

final class ErisToolRequestTests: XCTestCase {

    func testOpenAIRequestIncludesFunctionTools() throws {
        let provider = OpenAICompatibleProvider(endpoint: AIProviderEndpoint(kind: .openAI, apiKey: "sk"), transport: MockAITransport { _ in .init(body: "{}") })
        let body = try requestBody(provider.makeChatRequest(toolRequest([noteTool]), stream: false))
        let tools = try XCTUnwrap(body["tools"] as? [[String: Any]])
        XCTAssertEqual(tools.first?["type"] as? String, "function")
        let function = try XCTUnwrap(tools.first?["function"] as? [String: Any])
        XCTAssertEqual(function["name"] as? String, "save_note")
        XCTAssertEqual((function["parameters"] as? [String: Any])?["type"] as? String, "object")
    }

    func testAnthropicRequestUsesInputSchema() throws {
        let provider = AnthropicProvider(endpoint: AIProviderEndpoint(kind: .anthropic, apiKey: "ak"), transport: MockAITransport { _ in .init(body: "{}") })
        let body = try requestBody(provider.makeMessagesRequest(toolRequest([noteTool]), stream: false))
        let tools = try XCTUnwrap(body["tools"] as? [[String: Any]])
        XCTAssertEqual(tools.first?["name"] as? String, "save_note")
        XCTAssertNotNil(tools.first?["input_schema"] as? [String: Any])
    }

    func testGeminiRequestUsesFunctionDeclarations() throws {
        let provider = GeminiProvider(endpoint: AIProviderEndpoint(kind: .gemini, apiKey: "gk"), transport: MockAITransport { _ in .init(body: "{}") })
        let body = try requestBody(provider.makeGenerateRequest(toolRequest([noteTool]), stream: false))
        let tools = try XCTUnwrap(body["tools"] as? [[String: Any]])
        let declarations = try XCTUnwrap(tools.first?["functionDeclarations"] as? [[String: Any]])
        XCTAssertEqual(declarations.first?["name"] as? String, "save_note")
    }

    func testRequestsWithoutToolsHaveNoToolsField() throws {
        let transport = MockAITransport { _ in .init(body: "{}") }
        let openAI = try requestBody(OpenAICompatibleProvider(endpoint: AIProviderEndpoint(kind: .openAI, apiKey: "sk"), transport: transport).makeChatRequest(toolRequest([]), stream: false))
        let claude = try requestBody(AnthropicProvider(endpoint: AIProviderEndpoint(kind: .anthropic, apiKey: "ak"), transport: transport).makeMessagesRequest(toolRequest([]), stream: false))
        let gemini = try requestBody(GeminiProvider(endpoint: AIProviderEndpoint(kind: .gemini, apiKey: "gk"), transport: transport).makeGenerateRequest(toolRequest([]), stream: false))
        XCTAssertNil(openAI["tools"])
        XCTAssertNil(claude["tools"])
        XCTAssertNil(gemini["tools"])
    }
}

// MARK: - Yanıt ve akış ayrıştırma

final class ErisToolParsingTests: XCTestCase {

    func testOpenAIStreamAccumulatesToolCallArguments() throws {
        var parser = OpenAICompatibleProvider.StreamParser()
        var events: [AIStreamEvent] = []
        for line in [
            #"data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_1","type":"function","function":{"name":"save_note","arguments":""}}]}}]}"#,
            #"data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{\"title\":"}}]}}]}"#,
            #"data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"\"Kira\"}"}}]}}]}"#,
            #"data: {"choices":[{"delta":{},"finish_reason":"tool_calls"}]}"#,
            "data: [DONE]"
        ] {
            events += try parser.consume(line)
        }
        XCTAssertEqual(events, [
            .toolCall(AIToolCall(id: "call_1", name: "save_note", argumentsJSON: #"{"title":"Kira"}"#)),
            .finished(reason: "tool_calls")
        ])
    }

    func testOpenAINonStreamingToolCallWithoutText() throws {
        let json = #"{"choices":[{"message":{"content":null,"tool_calls":[{"id":"c1","type":"function","function":{"name":"show_weather","arguments":"{}"}}]},"finish_reason":"tool_calls"}]}"#
        let response = try OpenAICompatibleProvider.parseResponse(Data(json.utf8), kind: .openAI, requestedModel: "m")
        XCTAssertEqual(response.text, "")
        XCTAssertEqual(response.toolCalls.map(\.name), ["show_weather"])
    }

    func testAnthropicStreamToolUse() throws {
        var parser = AnthropicProvider.StreamParser()
        var events: [AIStreamEvent] = []
        for line in [
            #"data: {"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"toolu_1","name":"add_calendar_event","input":{}}}"#,
            #"data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\"title\":\"Dişçi\","}}"#,
            #"data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"\"start\":\"2026-12-22T10:00\"}"}}"#,
            #"data: {"type":"content_block_stop","index":1}"#,
            #"data: {"type":"message_delta","delta":{"stop_reason":"tool_use"},"usage":{"output_tokens":9}}"#,
            #"data: {"type":"message_stop"}"#
        ] {
            events += try parser.consume(line)
        }
        let calls = events.compactMap { event -> AIToolCall? in
            if case .toolCall(let call) = event { return call }
            return nil
        }
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.id, "toolu_1")
        XCTAssertEqual(calls.first?.arguments["title"] as? String, "Dişçi")
        XCTAssertEqual(calls.first?.arguments["start"] as? String, "2026-12-22T10:00")
        XCTAssertTrue(events.contains(.finished(reason: "tool_use")))
    }

    func testAnthropicNonStreamingToolUse() throws {
        let json = #"{"content":[{"type":"tool_use","id":"toolu_9","name":"list_notes","input":{}}],"stop_reason":"tool_use"}"#
        let response = try AnthropicProvider.parseResponse(Data(json.utf8), requestedModel: "c")
        XCTAssertEqual(response.toolCalls, [AIToolCall(id: "toolu_9", name: "list_notes", argumentsJSON: "{}")])
    }

    func testGeminiFunctionCall() throws {
        var parser = GeminiProvider.StreamParser()
        let events = try parser.consume(#"data: {"candidates":[{"content":{"parts":[{"functionCall":{"name":"save_note","args":{"title":"Kira","content":"12 bin"}}}]},"finishReason":"STOP"}]}"#)
        guard case .toolCall(let call) = events.first else { return XCTFail("Araç çağrısı bekleniyordu") }
        XCTAssertEqual(call.name, "save_note")
        XCTAssertEqual(call.arguments["content"] as? String, "12 bin")
        XCTAssertEqual(events.last, .finished(reason: "STOP"))
    }
}

// MARK: - Servis

final class ErisToolServiceTests: XCTestCase {

    private func makeService(store: AIProviderStore, transport: MockAITransport) -> ErisAIService {
        ErisAIService(store: store, transport: transport, context: StubContext(), quota: UnlimitedQuotaGuard(), retryBaseDelay: 0, maxRetries: 0)
    }

    func testStreamingToolCallIsForwarded() async throws {
        let profile = AIProviderProfile(kind: .groq)
        let store = makeToolStore(profile: profile, key: "gsk", streaming: true)
        let transport = MockAITransport { _ in
            .init(body: [
                #"data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"c1","function":{"name":"show_open_loops","arguments":"{}"}}]}}]}"#,
                #"data: {"choices":[{"delta":{},"finish_reason":"tool_calls"}]}"#,
                "data: [DONE]"
            ].joined(separator: "\n"))
        }
        var calls: [AIToolCall] = []
        for try await event in makeService(store: store, transport: transport).streamReply(prompt: "Açık işlerim neler?", tools: [noteTool]) {
            if case .toolCall(let call) = event { calls.append(call) }
        }
        XCTAssertEqual(calls.map(\.name), ["show_open_loops"])
    }

    func testRetriesWithoutToolsWhenModelRejectsThem() async throws {
        let profile = AIProviderProfile(kind: .ollama)
        let store = makeToolStore(profile: profile, key: "", streaming: false)
        let transport = MockAITransport { request in
            let body = String(data: request.httpBody ?? Data(), encoding: .utf8) ?? ""
            if body.contains("\"tools\"") {
                return .init(status: 400, body: #"{"error":{"message":"registry.ollama.ai/library/gemma does not support tools"}}"#)
            }
            return .init(body: #"{"choices":[{"message":{"content":"Merhaba"},"finish_reason":"stop"}]}"#)
        }
        var text = ""
        for try await event in makeService(store: store, transport: transport).streamReply(prompt: "Selam", tools: [noteTool]) {
            if case .textDelta(let delta) = event { text += delta }
        }
        XCTAssertEqual(text, "Merhaba")
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertNil(try requestBody(XCTUnwrap(transport.requests.last))["tools"])
    }

    func testToolsUnsupportedDetection() {
        XCTAssertTrue(ErisAIService.isToolsUnsupported(.badRequest(status: 400, message: "This model does not support tools")))
        XCTAssertFalse(ErisAIService.isToolsUnsupported(.badRequest(status: 400, message: "max_tokens too large")))
        XCTAssertFalse(ErisAIService.isToolsUnsupported(.server(status: 500, message: "tool")))
    }
}

// MARK: - Eris araçları

final class ErisChatToolTests: XCTestCase {
    private let istanbul = TimeZone(identifier: "Europe/Istanbul")!

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = istanbul
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    func testAllToolsHaveUniqueNamesAndObjectSchemas() {
        let tools = ErisChatTool.all()
        XCTAssertEqual(tools.count, ErisChatTool.allCases.count)
        XCTAssertEqual(Set(tools.map(\.name)).count, tools.count)
        for tool in tools {
            XCTAssertEqual(tool.parametersObject["type"] as? String, "object", tool.name)
            XCTAssertNotNil(tool.parametersObject["properties"] as? [String: Any], tool.name)
        }
    }

    func testCalendarDraftFromLocalTimeAndDuration() throws {
        let call = AIToolCall(id: "1", name: "add_calendar_event", argumentsJSON: #"{"title":"Dişçi","start":"2026-12-22T10:00","duration_minutes":30}"#)
        let draft = try XCTUnwrap(ErisChatTool.calendarDraft(from: call, timeZone: istanbul))
        XCTAssertEqual(draft.title, "Dişçi")
        XCTAssertEqual(draft.start, date(2026, 12, 22, 10, 0))
        XCTAssertEqual(draft.end, date(2026, 12, 22, 10, 30))
    }

    func testCalendarDraftUsesEndAndFallsBackWhenEndIsBeforeStart() throws {
        let withEnd = AIToolCall(id: "1", name: "add_calendar_event", argumentsJSON: #"{"title":"Toplantı","start":"2026-12-22T14:00","end":"2026-12-22T15:30"}"#)
        XCTAssertEqual(try XCTUnwrap(ErisChatTool.calendarDraft(from: withEnd, timeZone: istanbul)).end, date(2026, 12, 22, 15, 30))
        let badEnd = AIToolCall(id: "2", name: "add_calendar_event", argumentsJSON: #"{"title":"Toplantı","start":"2026-12-22T14:00","end":"2026-12-22T13:00"}"#)
        XCTAssertEqual(try XCTUnwrap(ErisChatTool.calendarDraft(from: badEnd, timeZone: istanbul)).end, date(2026, 12, 22, 15, 0))
    }

    func testCalendarDraftNeedsTitleAndStart() {
        XCTAssertNil(ErisChatTool.calendarDraft(from: AIToolCall(id: "1", name: "add_calendar_event", argumentsJSON: #"{"title":"X"}"#)))
        XCTAssertNil(ErisChatTool.calendarDraft(from: AIToolCall(id: "1", name: "add_calendar_event", argumentsJSON: #"{"title":"X","start":"yarın"}"#)))
        XCTAssertNil(ErisChatTool.calendarDraft(from: AIToolCall(id: "1", name: "add_calendar_event", argumentsJSON: #"{"start":"2026-12-22T10:00"}"#)))
    }

    func testParseDateAcceptsOffset() {
        XCTAssertEqual(ErisChatTool.parseDate("2026-12-22T10:00:00+03:00", timeZone: TimeZone(identifier: "UTC")!), date(2026, 12, 22, 10, 0))
    }

    func testNotePayload() throws {
        let call = AIToolCall(id: "1", name: "save_note", argumentsJSON: ##"{"title":"Kira","content":"Aylık kira 12 bin","category":"finance","tags":["#ev","kira"]}"##)
        let note = try XCTUnwrap(ErisChatTool.notePayload(from: call, source: "chat"))
        XCTAssertEqual(note.title, "Kira")
        XCTAssertEqual(note.category, .finance)
        XCTAssertEqual(note.payload["tags"], "ev,kira")
        XCTAssertEqual(note.payload["source"], "chat")

        let unknownCategory = AIToolCall(id: "2", name: "save_note", argumentsJSON: #"{"content":"Bir şey","category":"xyz"}"#)
        XCTAssertEqual(ErisChatTool.notePayload(from: unknownCategory, source: "voice")?.category, .preference)
        XCTAssertNil(ErisChatTool.notePayload(from: AIToolCall(id: "3", name: "save_note", argumentsJSON: #"{"title":"Boş"}"#), source: "chat"))
    }

    func testBrokenArgumentsAreEmpty() {
        XCTAssertTrue(AIToolCall(id: "1", name: "x", argumentsJSON: "{bozuk").arguments.isEmpty)
        XCTAssertEqual(AIToolCall(id: "1", name: "x", argumentsJSON: "  ").argumentsJSON, "{}")
    }
}
