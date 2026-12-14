import Foundation

/// Sohbet geçmişini cihazda bir JSON dosyasında saklar; uygulama yeniden açıldığında sohbet kaldığı yerden sürer.
public final class ErisChatStore: Sendable {
    public static let shared = ErisChatStore()

    /// Diskte tutulan en fazla mesaj sayısı (en eskiler atılır).
    public let maxMessages: Int
    private let fileURL: URL

    public init(fileURL: URL? = nil, maxMessages: Int = 300) {
        self.maxMessages = maxMessages
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.fileURL = base.appendingPathComponent("Eris", isDirectory: true)
                .appendingPathComponent("chat-history.json")
        }
    }

    /// Kayıtlı mesajlar; dosya yoksa ya da okunamazsa boş dizi.
    public func load() -> [Message] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([Message].self, from: data)) ?? []
    }

    /// Mesajları atomik olarak yazar. Yazılamazsa sessizce geçer; sohbet bellekte sürer.
    public func save(_ messages: [Message]) {
        let trimmed = Array(messages.suffix(maxMessages))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(trimmed)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        } catch {
            print("Sohbet geçmişi kaydedilemedi: \(error)")
        }
    }

    public func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
