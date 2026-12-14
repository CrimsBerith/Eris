import Foundation

/// Onay bekleyen bir takvim kaydının ayrıştırılmış hâli.
/// `PendingAction.payloadJson` içinde JSON olarak taşınır; onaylanınca etkinlik tam bu değerlerle yazılır.
public struct ErisCalendarDraft: Codable, Equatable, Sendable {
    public let title: String
    public let start: Date
    public let end: Date
    /// Kullanıcıya gösterilen tarih metni (ör. "Yarın 14:00").
    public let dateLabel: String

    public init(title: String, start: Date, end: Date, dateLabel: String) {
        self.title = title
        self.start = start
        self.end = end
        self.dateLabel = dateLabel
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }

    /// Onay kartında gösterilecek bekleyen eylem.
    public func makePendingAction() -> PendingAction {
        let data = (try? Self.encoder().encode(self)) ?? Data()
        return PendingAction(
            actionType: .calendarWrite,
            summary: "\(title) — \(dateLabel)",
            payloadJson: String(data: data, encoding: .utf8) ?? ""
        )
    }

    /// Bekleyen eylemden taslağı geri okur. Biçim bozuksa `nil` döner.
    public static func from(_ action: PendingAction) -> ErisCalendarDraft? {
        guard action.actionType == .calendarWrite,
              let data = action.payloadJson.data(using: .utf8),
              let draft = try? decoder().decode(ErisCalendarDraft.self, from: data),
              !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              draft.end > draft.start else {
            return nil
        }
        return draft
    }
}
