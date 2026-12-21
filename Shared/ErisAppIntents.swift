//
//  ErisAppIntents.swift
//  Eris (iOS + macOS)
//
//  Siri, Kestirmeler ve Spotlight için Eris eylemleri (App Intents).
//  İki uygulama hedefi bu dosyayı paylaşır.
//

import AppIntents
import Combine
import ErisCore

// MARK: - Uygulamaya iletilen eylemler

public enum ErisIntentAction: Equatable, Sendable {
    case morningBriefing
    case startListening
}

/// Uygulamayı açan bir eylem çalıştığında arayüze ne yapacağını iletir.
/// Soğuk açılışta da kaybolmaz: arayüz abone olunca son değer gelir.
@MainActor
public final class ErisIntentRouter: ObservableObject {
    public static let shared = ErisIntentRouter()
    @Published public var pendingAction: ErisIntentAction?

    public func consume() -> ErisIntentAction? {
        defer { pendingAction = nil }
        return pendingAction
    }
}

// MARK: - Eris'e sor

struct AskErisIntent: AppIntent {
    static let title: LocalizedStringResource = "Eris'e sor"
    static let description = IntentDescription("Eris'e bir soru sorar ve yanıtını gösterir.")

    @Parameter(title: "Soru")
    var question: String

    static var parameterSummary: some ParameterSummary {
        Summary("Eris'e \(\.$question) sor")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let prompt = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else {
            return .result(value: "", dialog: "Soruyu duyamadım.")
        }
        let store = AIProviderStore.shared
        let ready = store.profileChain().filter { store.readiness(of: $0).ready }
        guard !ready.isEmpty else {
            return .result(value: "", dialog: "Eris'te henüz bir yapay zekâ sağlayıcısı hazır değil. Uygulamayı açıp Ayarlar'dan bir sağlayıcı seç.")
        }
        guard AIDataConsent.shared.missingConsent(for: ready).isEmpty else {
            return .result(value: "", dialog: "Bu soru bir bulut sağlayıcısına gidecek. Önce Eris'i açıp veri gönderimine onay ver.")
        }
        let reply = try await ErisAIService.shared.chat(prompt: prompt)
        return .result(value: reply, dialog: IntentDialog(stringLiteral: reply))
    }
}

// MARK: - Eris'e not ekle

struct AddErisNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Eris'e not ekle"
    static let description = IntentDescription("Söylediğin ya da yazdığın metni Eris'in notlarına kaydeder.")

    @Parameter(title: "Not")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Eris'e \(\.$text) notunu ekle")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let content = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else {
            return .result(dialog: "Not boş görünüyor.")
        }
        let record = ErisMemoryRecord(
            category: .preference,
            title: String(content.prefix(40)),
            content: content,
            source: "shortcut",
            pinned: true
        )
        ErisMemoryDatabase.shared.saveMemory(record)
        ErisSyncService.shared.pushToCloud()
        return .result(dialog: "Notlarına ekledim.")
    }
}

// MARK: - Uygulamayı açan eylemler

struct ErisMorningBriefingIntent: AppIntent {
    static let title: LocalizedStringResource = "Sabah brifingini dinle"
    static let description = IntentDescription("Eris'i açar ve günün brifingini sesli okur.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ErisIntentRouter.shared.pendingAction = .morningBriefing
        return .result()
    }
}

struct ErisStartListeningIntent: AppIntent {
    static let title: LocalizedStringResource = "Eris ile konuş"
    static let description = IntentDescription("Eris'i açar ve dinlemeye başlar.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ErisIntentRouter.shared.pendingAction = .startListening
        return .result()
    }
}

// MARK: - Kestirmeler (Siri ve Spotlight)

struct ErisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskErisIntent(),
            phrases: ["Ask \(.applicationName)", "Ask \(.applicationName) a question"],
            shortTitle: "Eris'e sor",
            systemImageName: "bubble.left.and.text.bubble.right"
        )
        AppShortcut(
            intent: AddErisNoteIntent(),
            phrases: ["Add a note in \(.applicationName)", "Save a note to \(.applicationName)"],
            shortTitle: "Eris'e not ekle",
            systemImageName: "note.text.badge.plus"
        )
        AppShortcut(
            intent: ErisMorningBriefingIntent(),
            phrases: ["Play my \(.applicationName) briefing", "\(.applicationName) morning briefing"],
            shortTitle: "Sabah brifingini dinle",
            systemImageName: "sun.max"
        )
        AppShortcut(
            intent: ErisStartListeningIntent(),
            phrases: ["Talk to \(.applicationName)", "Start \(.applicationName)"],
            shortTitle: "Eris ile konuş",
            systemImageName: "waveform"
        )
    }
}
