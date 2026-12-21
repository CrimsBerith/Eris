//
//  ErisLanguage.swift
//  ErisCore
//

import Foundation

/// v1.0 desteklenen diller: Türkçe ve İngilizce. Yeni dil, String Catalog'a çevirisi eklenerek gelir.
public enum ErisLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case english = "en"       // 🇺🇸 İngilizce — en güçlü
    case turkish = "tr"       // 🇹🇷 Türkçe — oldukça iyi
    
    public var id: String { rawValue }
    
    public var flag: String {
        switch self {
        case .english: return "🇺🇸"
        case .turkish: return "🇹🇷"
        }
    }
    
    public var nativeName: String {
        switch self {
        case .english: return "English"
        case .turkish: return "Türkçe"
        }
    }
    
    public var englishName: String {
        switch self {
        case .english: return "English"
        case .turkish: return "Turkish"
        }
    }
    
    public var displayName: String {
        "\(flag) \(nativeName)"
    }
    
    public var bcp47Locale: String {
        switch self {
        case .english: return "en-US"
        case .turkish: return "tr-TR"
        }
    }
    
    public var speechLocale: Locale {
        Locale(identifier: bcp47Locale)
    }
    
    /// Dilin genel ses ve yapay zeka güç sıralaması etiketi
    public var strengthBadge: String? {
        switch self {
        case .english: return "Global Core"
        case .turkish: return "Native"
        }
    }
}
