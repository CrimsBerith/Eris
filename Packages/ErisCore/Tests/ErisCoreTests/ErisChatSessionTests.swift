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
