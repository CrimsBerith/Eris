//
//  ErisStringCatalogTests.swift
//  ErisCoreTests
//
//  Shared/Localizable.xcstrings bütünlük testi: her anahtarın Türkçe ve
//  İngilizce çevirisi olmalı, biçim belirteçleri (%@, %lld) eşleşmeli.
//

import XCTest
import Foundation

final class ErisStringCatalogTests: XCTestCase {
    private var catalogURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // ErisCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // ErisCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // repo kökü
            .appendingPathComponent("Shared/Localizable.xcstrings")
    }
    
    private func specifiers(_ text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "%(lld|@|lf|d)")
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }
    
    func testCatalogHasTurkishAndEnglishForEveryKey() throws {
        let data = try Data(contentsOf: catalogURL)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["sourceLanguage"] as? String, "tr")
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])
        XCTAssertGreaterThan(strings.count, 300)
        
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            for lang in ["tr", "en"] {
                let unit = (localizations[lang] as? [String: Any])?["stringUnit"] as? [String: Any]
                let value = unit?["value"] as? String
                XCTAssertFalse(value?.isEmpty ?? true, "\(lang) çevirisi eksik: \(key)")
                if let value {
                    XCTAssertEqual(specifiers(value), specifiers(key), "\(lang) biçim belirteci uyuşmuyor: \(key)")
                }
            }
        }
    }
}
