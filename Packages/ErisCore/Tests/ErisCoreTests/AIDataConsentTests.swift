import XCTest
import CryptoKit
@testable import ErisCore

final class AIDataConsentTests: XCTestCase {
    private func makeConsent() -> AIDataConsent {
        let name = "eris-consent-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return AIDataConsent(defaults: defaults)
    }

    func testCloudProvidersNeedConsentLocalOnesDoNot() {
        let consent = makeConsent()
        let chain = [
            AIProviderProfile(kind: .gemini),
            AIProviderProfile(kind: .ollama),
            AIProviderProfile(kind: .anthropic),
            AIProviderProfile(kind: .gemini)
        ]
        XCTAssertEqual(consent.missingConsent(for: chain), [.gemini, .anthropic])

        consent.grant([.gemini])
        XCTAssertEqual(consent.missingConsent(for: chain), [.anthropic])

        consent.grant([.anthropic])
        XCTAssertTrue(consent.missingConsent(for: chain).isEmpty)

        consent.revokeAll()
        XCTAssertEqual(consent.missingConsent(for: chain), [.gemini, .anthropic])
    }

    func testSealerRoundTripAndTamperDetection() throws {
        let sealer = ErisSymmetricSealer(key: SymmetricKey(size: .bits256))
        let plain = Data("kasa".utf8)
        var sealed = try sealer.seal(plain)
        XCTAssertNotEqual(sealed, plain)
        XCTAssertEqual(try sealer.open(sealed), plain)
        sealed[sealed.count - 1] ^= 0xFF
        XCTAssertThrowsError(try sealer.open(sealed), "Değiştirilmiş veri açılmamalı")
    }
}
