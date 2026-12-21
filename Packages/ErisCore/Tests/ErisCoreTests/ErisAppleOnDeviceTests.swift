import XCTest
@testable import ErisCore

final class ErisAppleOnDeviceTests: XCTestCase {

    private func makeStore(onDevice: Bool, savedProfiles: [AIProviderProfile]? = nil) -> AIProviderStore {
        let suite = "eris.ondevice.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        if let savedProfiles {
            let state = AIProviderStore.State(profiles: savedProfiles, activeProfileID: savedProfiles[0].id)
            defaults.set(try? JSONEncoder().encode(state), forKey: AIProviderStore.defaultsKey)
        }
        return AIProviderStore(
            defaults: defaults,
            secretStore: InMemoryAISecretStore(),
            environment: [:],
            infoDictionary: [:],
            legacyKeyLookup: { _ in nil },
            onDeviceModelAvailable: { onDevice }
        )
    }

    func testKindProperties() {
        let kind = AIProviderKind.appleOnDevice
        XCTAssertFalse(kind.requiresAPIKey)
        XCTAssertTrue(kind.isLocal, "Cihaz üstü model veri onayı istememeli")
        XCTAssertFalse(kind.supportsToolCalling)
        XCTAssertEqual(kind.family, .appleOnDevice)
        XCTAssertTrue(AIDataConsent(defaults: UserDefaults(suiteName: "eris.consent.\(UUID().uuidString)")!).hasConsented(to: kind))
    }

    func testNewInstallDefaultsToOnDeviceWhenAvailable() {
        let store = makeStore(onDevice: true)
        XCTAssertEqual(store.activeProfile.kind, .appleOnDevice)
        XCTAssertTrue(store.readiness(of: store.activeProfile).ready)
        XCTAssertTrue(store.profiles.contains { $0.kind == .gemini })
    }

    func testNewInstallKeepsGeminiWhenUnavailable() {
        let store = makeStore(onDevice: false)
        XCTAssertEqual(store.activeProfile.kind, .gemini)
        XCTAssertFalse(store.profiles.contains { $0.kind == .appleOnDevice })
    }

    func testExistingUserGetsOnDeviceAppendedWithoutSwitching() {
        let gemini = AIProviderProfile(kind: .gemini)
        let store = makeStore(onDevice: true, savedProfiles: [gemini])
        XCTAssertEqual(store.activeProfile.id, gemini.id)
        XCTAssertEqual(store.profiles.last?.kind, .appleOnDevice)
    }

    func testUnavailableProfileIsNotReady() {
        let store = makeStore(onDevice: false)
        let profile = AIProviderProfile(kind: .appleOnDevice)
        let readiness = store.readiness(of: profile)
        XCTAssertFalse(readiness.ready)
        XCTAssertEqual(readiness.issue, AppleOnDeviceModel.unavailableReason)
    }

    func testFactoryReturnsOnDeviceProvider() {
        let provider = AIProviderFactory.make(
            endpoint: AIProviderEndpoint(kind: .appleOnDevice, apiKey: nil),
            transport: MockAITransport { _ in .init(body: "{}") }
        )
        XCTAssertTrue(provider is AppleOnDeviceProvider)
    }

    func testPromptKeepsLatestMessageAndTrimsHistory() {
        var messages: [AIChatMessage] = []
        for index in 0..<40 {
            messages.append(AIChatMessage(role: index.isMultiple(of: 2) ? .user : .assistant, content: String(repeating: "x", count: 300) + " \(index)"))
        }
        messages.append(AIChatMessage(role: .user, content: "Son soru"))
        let request = AIChatRequest(model: AppleOnDeviceModel.modelID, systemPrompt: String(repeating: "s", count: 10_000), messages: messages)
        let parts = AppleOnDeviceModel.makePrompt(request)
        XCTAssertEqual(parts.instructions.count, AppleOnDeviceModel.instructionCharacterBudget)
        XCTAssertTrue(parts.prompt.hasSuffix("Son soru"))
        XCTAssertLessThanOrEqual(parts.prompt.count, AppleOnDeviceModel.historyCharacterBudget + 200)
        XCTAssertTrue(parts.prompt.contains(" 39"), "En yeni geçmiş korunmalı")
        XCTAssertFalse(parts.prompt.contains("x 0\n"), "En eski geçmiş atılmalı")
    }

    func testPromptWithoutHistoryIsTheMessage() {
        let request = AIChatRequest(model: "m", messages: [AIChatMessage(role: .user, content: "Merhaba")])
        XCTAssertEqual(AppleOnDeviceModel.makePrompt(request).prompt, "Merhaba")
    }

    func testErrorMapping() {
        struct Fake: Error, CustomStringConvertible { let description: String }
        guard case .contentBlocked = AppleOnDeviceProvider.map(Fake(description: "guardrailViolation(...)")) else { return XCTFail() }
        guard case .badRequest = AppleOnDeviceProvider.map(Fake(description: "exceededContextWindowSize(...)")) else { return XCTFail() }
        guard case .server = AppleOnDeviceProvider.map(Fake(description: "other")) else { return XCTFail() }
    }
}
