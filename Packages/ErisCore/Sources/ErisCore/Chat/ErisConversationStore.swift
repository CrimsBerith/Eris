import Foundation

/// Kayıtlı tek bir sohbet: başlığı, tarihleri ve mesajları.
public struct ErisConversation: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    /// İlk kullanıcı mesajından türetilir; boşsa arayüz "Yeni sohbet" gösterir.
    public var title: String
    public var createdAt: Date
    public var messages: [Message]

    /// Yeni ya da boş bir sohbetin ilk mesajı.
    public static let greeting = "Eris hazır. Dinliyorum."

    public init(id: UUID = UUID(), title: String = "", createdAt: Date = Date(), messages: [Message] = []) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.messages = messages
    }

    /// Son mesajın zamanı; sohbeti yalnızca açmak sıralamayı değiştirmez.
    public var updatedAt: Date {
        messages.last?.timestamp ?? createdAt
    }

    /// Kullanıcı en az bir mesaj yazdıysa sohbet kaydedilmeye değer.
    public var hasUserMessage: Bool {
        messages.contains { $0.role == .user }
    }

    /// İlk kullanıcı mesajından en fazla `limit` karakterlik tek satırlık başlık.
    public static func makeTitle(from messages: [Message], limit: Int = 40) -> String {
        guard let first = messages.first(where: { $0.role == .user }) else { return "" }
        let oneLine = first.content
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard oneLine.count > limit else { return oneLine }
        return String(oneLine.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// Sohbet listesinde gösterilen özet.
public struct ErisConversationSummary: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let updatedAt: Date
    /// Son anlamlı mesajın tek satırlık özeti.
    public let preview: String
    public let messageCount: Int

    public init(_ conversation: ErisConversation) {
        id = conversation.id
        title = conversation.title
        updatedAt = conversation.updatedAt
        let last = conversation.messages.last { $0.content != ErisConversation.greeting && !$0.content.isEmpty }
        preview = ErisConversationSearch.oneLine(last?.content ?? "", limit: 90)
        messageCount = conversation.messages.filter { $0.content != ErisConversation.greeting }.count
    }
}

/// Arama sonucu: eşleşen sohbet ve eşleşmenin geçtiği kısa metin.
public struct ErisConversationSearchHit: Identifiable, Equatable, Sendable {
    public var id: UUID { summary.id }
    public let summary: ErisConversationSummary
    public let snippet: String
}

/// Büyük/küçük harf ve Türkçe karakter farkını yok sayan arama yardımcıları.
public enum ErisConversationSearch {
    /// "İSTANBUL", "istanbul" ve "Istanbul" aynı sayılır; "süt" ile "sut" de.
    public static func normalize(_ text: String) -> String {
        text.lowercased(with: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    public static func matches(_ text: String, query: String) -> Bool {
        let needle = normalize(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !needle.isEmpty else { return false }
        return normalize(text).contains(needle)
    }

    /// Eşleşmenin çevresinden kısa bir parça; eşleşme yoksa metnin başı.
    public static func snippet(in text: String, query: String, before: Int = 30, after: Int = 70) -> String {
        let flat = oneLine(text, limit: .max)
        let needle = normalize(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let hay = normalize(flat)
        guard !needle.isEmpty, let range = hay.range(of: needle) else {
            return oneLine(flat, limit: before + after)
        }
        let chars = Array(flat)
        let start = min(hay.distance(from: hay.startIndex, to: range.lowerBound), chars.count)
        let lower = max(0, start - before)
        let upper = min(chars.count, start + needle.count + after)
        var result = String(chars[lower..<upper]).trimmingCharacters(in: .whitespaces)
        if lower > 0 { result = "…" + result }
        if upper < chars.count { result += "…" }
        return result
    }

    static func oneLine(_ text: String, limit: Int) -> String {
        let flat = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard flat.count > limit else { return flat }
        return String(flat.prefix(limit)) + "…"
    }
}

/// Sohbetleri cihazda, her biri ayrı bir JSON dosyası olarak saklar.
///
/// Eski tek dosyalık geçmiş (`ErisChatStore`) ilk açılışta bir sohbete taşınır.
public final class ErisConversationStore: Sendable {
    public static let shared = ErisConversationStore()

    /// Bir sohbette diskte tutulan en fazla mesaj sayısı (en eskiler atılır).
    public let maxMessages: Int
    /// Saklanan en fazla sohbet sayısı (en eskiler silinir).
    public let maxConversations: Int
    private let directory: URL

    public init(directory: URL? = nil, maxMessages: Int = 300, maxConversations: Int = 200) {
        self.maxMessages = maxMessages
        self.maxConversations = maxConversations
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directory = base.appendingPathComponent("Eris", isDirectory: true)
                .appendingPathComponent("Conversations", isDirectory: true)
        }
    }

    private func fileURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }

    private func decode(_ url: URL) -> ErisConversation? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ErisConversation.self, from: data)
    }

    /// Kayıtlı tüm sohbetler, en son konuşulan önce.
    public func loadAll() -> [ErisConversation] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        return urls
            .filter { $0.pathExtension == "json" }
            .compactMap(decode)
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    public func summaries() -> [ErisConversationSummary] {
        loadAll().map(ErisConversationSummary.init)
    }

    public func load(id: UUID) -> ErisConversation? {
        decode(fileURL(for: id))
    }

    /// Sohbeti atomik olarak yazar; başlık boşsa ilk kullanıcı mesajından türetir.
    /// Kullanıcı mesajı olmayan sohbet yazılmaz. Yazılamazsa sessizce geçer.
    public func save(_ conversation: ErisConversation) {
        guard conversation.hasUserMessage else { return }
        var stored = conversation
        stored.messages = Array(conversation.messages.suffix(maxMessages))
        if stored.title.isEmpty {
            stored.title = ErisConversation.makeTitle(from: conversation.messages)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(stored)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: fileURL(for: stored.id), options: [.atomic, .completeFileProtection])
        } catch {
            print("Sohbet kaydedilemedi: \(error)")
        }
        pruneIfNeeded()
    }

    public func delete(id: UUID) {
        try? FileManager.default.removeItem(at: fileURL(for: id))
    }

    public func deleteAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Başlıkta ya da mesajlarda geçen sohbetler, en son konuşulan önce.
    public func search(_ query: String) -> [ErisConversationSearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return loadAll().compactMap { conversation in
            let summary = ErisConversationSummary(conversation)
            if let message = conversation.messages.first(where: {
                $0.content != ErisConversation.greeting && ErisConversationSearch.matches($0.content, query: trimmed)
            }) {
                return ErisConversationSearchHit(
                    summary: summary,
                    snippet: ErisConversationSearch.snippet(in: message.content, query: trimmed)
                )
            }
            if ErisConversationSearch.matches(conversation.title, query: trimmed) {
                return ErisConversationSearchHit(summary: summary, snippet: summary.preview)
            }
            return nil
        }
    }

    /// Eski tek dosyalık geçmişi bir kez yeni sohbet olarak taşır ve eski dosyayı siler.
    @discardableResult
    public func migrateLegacy(from legacy: ErisChatStore) -> ErisConversation? {
        let messages = legacy.load()
        guard !messages.isEmpty else { return nil }
        let conversation = ErisConversation(
            createdAt: messages.first?.timestamp ?? Date(),
            messages: messages
        )
        save(conversation)
        if load(id: conversation.id) != nil || !conversation.hasUserMessage {
            legacy.clear()
        }
        return conversation.hasUserMessage ? load(id: conversation.id) : nil
    }

    private func pruneIfNeeded() {
        let fileCount = ((try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []).filter { $0.pathExtension == "json" }.count
        guard fileCount > maxConversations else { return }
        let all = loadAll()
        for conversation in all.dropFirst(maxConversations) {
            delete(id: conversation.id)
        }
    }
}
