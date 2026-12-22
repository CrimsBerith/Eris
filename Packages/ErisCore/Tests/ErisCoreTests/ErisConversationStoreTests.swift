import XCTest
@testable import ErisCore

final class ErisConversationStoreTests: XCTestCase {
    private func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("eris-conversations-\(UUID().uuidString)", isDirectory: true)
    }

    private func conversation(_ texts: [String], at base: Date) -> ErisConversation {
        var messages = [Message(role: .assistant, content: ErisConversation.greeting, timestamp: base)]
        for (offset, text) in texts.enumerated() {
            messages.append(Message(role: offset.isMultiple(of: 2) ? .user : .assistant, content: text, timestamp: base.addingTimeInterval(Double(offset + 1))))
        }
        return ErisConversation(createdAt: base, messages: messages)
    }

    func testSaveLoadAndTitleFromFirstUserMessage() {
        let store = ErisConversationStore(directory: tempDirectory())
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let chat = conversation(["Yarın   İstanbul'da\nhava nasıl olacak, şemsiye alayım mı acaba?", "Yağmur bekleniyor."], at: base)
        store.save(chat)
        let loaded = store.load(id: chat.id)
        XCTAssertEqual(loaded?.messages.map(\.id), chat.messages.map(\.id))
        XCTAssertEqual(loaded?.title, "Yarın İstanbul'da hava nasıl olacak, şem…")
        XCTAssertEqual(store.summaries().first?.preview, "Yağmur bekleniyor.")
        XCTAssertEqual(store.summaries().first?.messageCount, 2, "Karşılama mesajı sayılmamalı")
    }

    func testGreetingOnlyConversationIsNotSaved() {
        let store = ErisConversationStore(directory: tempDirectory())
        store.save(ErisConversation(messages: [Message(role: .assistant, content: ErisConversation.greeting)]))
        XCTAssertTrue(store.loadAll().isEmpty)
    }

    func testListIsNewestFirstAndDeleteRemoves() {
        let store = ErisConversationStore(directory: tempDirectory())
        let old = conversation(["eski"], at: Date(timeIntervalSince1970: 1_000))
        let new = conversation(["yeni"], at: Date(timeIntervalSince1970: 2_000))
        store.save(old)
        store.save(new)
        XCTAssertEqual(store.summaries().map(\.id), [new.id, old.id])
        store.delete(id: new.id)
        XCTAssertEqual(store.summaries().map(\.id), [old.id])
    }

    func testKeepsNewestConversationsAndMessages() {
        let store = ErisConversationStore(directory: tempDirectory(), maxMessages: 3, maxConversations: 2)
        let chats = (1...3).map { conversation(["soru \($0)", "cevap", "soru", "cevap"], at: Date(timeIntervalSince1970: Double($0) * 1_000)) }
        chats.forEach(store.save)
        XCTAssertEqual(store.summaries().map(\.id), [chats[2].id, chats[1].id])
        XCTAssertEqual(store.load(id: chats[2].id)?.messages.count, 3)
        XCTAssertEqual(store.load(id: chats[2].id)?.title, "soru 3", "Başlık kırpmadan önceki ilk sorudan gelmeli")
    }

    func testSearchIgnoresCaseAndTurkishCharacters() {
        let store = ErisConversationStore(directory: tempDirectory())
        let milk = conversation(["Market listesine SÜT ve ekmek ekle", "Ekledim."], at: Date(timeIntervalSince1970: 1_000))
        let city = conversation(["Hafta sonu İSTANBUL'a gidiyorum", "İyi yolculuklar."], at: Date(timeIntervalSince1970: 2_000))
        store.save(milk)
        store.save(city)

        XCTAssertEqual(store.search("sut").map(\.id), [milk.id])
        XCTAssertEqual(store.search("istanbul").map(\.id), [city.id])
        XCTAssertEqual(store.search("Istanbul").map(\.id), [city.id])
        XCTAssertTrue(store.search("  ").isEmpty)
        XCTAssertTrue(store.search("hazır").isEmpty, "Karşılama mesajı aramada eşleşmemeli")
        XCTAssertTrue(store.search("ekmek").first?.snippet.contains("ekmek") ?? false)
    }

    func testSnippetCentresOnMatch() {
        let text = String(repeating: "a ", count: 60) + "kumaş seçimi" + String(repeating: " b", count: 60)
        let snippet = ErisConversationSearch.snippet(in: text, query: "KUMAS")
        XCTAssertTrue(snippet.hasPrefix("…"))
        XCTAssertTrue(snippet.hasSuffix("…"))
        XCTAssertTrue(snippet.contains("kumaş seçimi"))
    }

    func testMigratesLegacySingleFileHistoryOnce() {
        let legacyURL = tempDirectory().appendingPathComponent("chat.json")
        let legacy = ErisChatStore(fileURL: legacyURL)
        legacy.save([
            Message(role: .assistant, content: ErisConversation.greeting),
            Message(role: .user, content: "Merhaba Eris")
        ])
        let store = ErisConversationStore(directory: tempDirectory())
        let migrated = store.migrateLegacy(from: legacy)
        XCTAssertEqual(migrated?.title, "Merhaba Eris")
        XCTAssertEqual(store.loadAll().count, 1)
        XCTAssertTrue(legacy.load().isEmpty, "Eski dosya taşındıktan sonra silinmeli")
        XCTAssertNil(store.migrateLegacy(from: legacy))
        XCTAssertEqual(store.loadAll().count, 1)
    }
}
