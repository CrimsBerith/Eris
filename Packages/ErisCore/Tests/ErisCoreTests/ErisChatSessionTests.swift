import XCTest
@testable import ErisCore

final class ErisChatSessionTests: XCTestCase {
    func testMemoryListRequestNeedsSubjectAndVerb() {
        XCTAssertTrue(ErisChatSession.isMemoryListRequest("Notlarımı listele"))
        XCTAssertTrue(ErisChatSession.isMemoryListRequest("show my notes"))
        XCTAssertFalse(ErisChatSession.isMemoryListRequest("Notlar"), "Fiil yoksa liste isteği sayılmamalı")
        XCTAssertFalse(ErisChatSession.isMemoryListRequest("Bugün hava nasıl?"))
    }
}

final class ErisCalendarDraftTests: XCTestCase {
    func testDraftRoundTripsThroughPendingActionWithQuotesInTitle() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let draft = ErisCalendarDraft(title: "\"Atölye\" toplantısı", start: start, end: start.addingTimeInterval(3600), dateLabel: "Yarın 14:00")
        let action = draft.makePendingAction()
        XCTAssertEqual(action.actionType, .calendarWrite)
        XCTAssertEqual(ErisCalendarDraft.from(action), draft, "Onaylanan etkinlik ayrıştırılan tarih ve başlıkla yazılmalı")
    }

    func testBrokenPayloadIsRejected() {
        let action = PendingAction(actionType: .calendarWrite, summary: "x", payloadJson: "{bozuk")
        XCTAssertNil(ErisCalendarDraft.from(action))
        let start = Date()
        let backwards = ErisCalendarDraft(title: "Ters", start: start, end: start.addingTimeInterval(-60), dateLabel: "").makePendingAction()
        XCTAssertNil(ErisCalendarDraft.from(backwards), "Bitişi başlangıçtan önce olan kayıt yazılmamalı")
    }
}

final class ErisChatStoreTests: XCTestCase {
    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("eris-chat-\(UUID().uuidString)")
            .appendingPathComponent("chat.json")
    }

    func testSaveAndLoadRoundTrip() {
        let url = tempURL()
        let store = ErisChatStore(fileURL: url)
        XCTAssertTrue(store.load().isEmpty)
        let messages = [
            Message(role: .user, content: "Merhaba"),
            Message(role: .assistant, content: "Selam", isError: false)
        ]
        store.save(messages)
        let loaded = store.load()
        XCTAssertEqual(loaded.map(\.id), messages.map(\.id))
        XCTAssertEqual(loaded.map(\.content), ["Merhaba", "Selam"])
        store.clear()
        XCTAssertTrue(store.load().isEmpty)
    }

    func testKeepsOnlyNewestMessages() {
        let store = ErisChatStore(fileURL: tempURL(), maxMessages: 3)
        store.save((1...5).map { Message(role: .user, content: "\($0)") })
        XCTAssertEqual(store.load().map(\.content), ["3", "4", "5"])
    }
}
