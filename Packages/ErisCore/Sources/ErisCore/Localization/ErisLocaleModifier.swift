//
//  ErisLocaleModifier.swift
//  ErisCore
//

import SwiftUI

/// Uygulama içi dil seçimini SwiftUI ortamına taşır. `Text("…")` gibi
/// sabit metinler String Catalog'dan (Localizable.xcstrings) bu dile göre okunur.
struct ErisLocaleModifier: ViewModifier {
    @ObservedObject private var languageManager = ErisLanguageManager.shared
    
    func body(content: Content) -> some View {
        content
            .environment(\.locale, Locale(identifier: languageManager.currentLanguage.bcp47Locale))
    }
}

public extension View {
    /// Kök görünüme uygulanır; seçilen uygulama dilini tüm alt görünümlere iletir.
    func erisLocale() -> some View {
        modifier(ErisLocaleModifier())
    }
}
