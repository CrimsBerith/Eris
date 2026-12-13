//
//  AIConversationNormalizer.swift
//  ErisCore
//
//  Sohbet geçmişini her sağlayıcının kabul edeceği biçime getirir:
//  - sistem / araç / hata mesajlarını çıkarır
//  - art arda gelen aynı roldeki mesajları birleştirir (Gemini ve Claude bunu şart koşar)
//  - konuşmayı her zaman kullanıcı mesajıyla başlatır
//  - geçmişi karakter bütçesine göre en eskiden kırparak bağlam taşmasını önler
//

import Foundation

public enum AIConversationNormalizer {

    /// Uygulama mesajlarını sağlayıcı mesajlarına çevirir.
    public static func chatMessages(from history: [Message]) -> [AIChatMessage] {
        history.compactMap { message in
            guard !message.isError else { return nil }
            switch message.role {
            case .user:
                return AIChatMessage(role: .user, content: message.content)
            case .assistant:
                return AIChatMessage(role: .assistant, content: message.content)
            case .system, .tool:
                return nil
            }
        }
    }

    public static func normalize(_ messages: [AIChatMessage], characterBudget: Int = AIDefaults.historyCharacterBudget) -> [AIChatMessage] {
        // 1. Boş ve sistem mesajlarını at, art arda aynı rolleri birleştir
        var merged: [AIChatMessage] = []
        for message in messages where message.role != .system {
            let content = message.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !content.isEmpty else { continue }
            if let last = merged.last, last.role == message.role {
                merged[merged.count - 1].content = last.content + "\n\n" + content
            } else {
                merged.append(AIChatMessage(role: message.role, content: content))
            }
        }

        // 2. Bütçe: en yeni mesajdan geriye doğru ekle; son mesaj her zaman korunur
        var kept: [AIChatMessage] = []
        var used = 0
        for message in merged.reversed() {
            let cost = message.content.count
            if !kept.isEmpty && used + cost > max(0, characterBudget) { break }
            kept.append(message)
            used += cost
        }
        kept.reverse()

        // 3. Konuşma kullanıcıyla başlamalı
        while let first = kept.first, first.role != .user {
            kept.removeFirst()
        }
        return kept
    }
}

/// Bazı açık kaynak modellerin (DeepSeek-R1, Qwen QwQ vb.) yanıtına koyduğu
/// <think>…</think> akıl yürütme bloklarını kullanıcıdan gizler. Akış parçaları
/// etiket ortasından bölünse bile doğru çalışır.
public struct AIThinkTagFilter: Sendable {
    private static let openTag = "<think>"
    private static let closeTag = "</think>"

    private var buffer = ""
    private var insideThink = false

    public init() {}

    /// Tek seferlik temizlik (tam metin için).
    public static func strip(_ text: String) -> String {
        var filter = AIThinkTagFilter()
        return filter.process(text) + filter.flush()
    }

    /// Yeni parçayı işler ve güvenle gösterilebilecek metni döndürür.
    public mutating func process(_ chunk: String) -> String {
        buffer += chunk
        var output = ""
        while true {
            if insideThink {
                if let range = buffer.range(of: Self.closeTag) {
                    buffer = String(buffer[range.upperBound...])
                    insideThink = false
                    continue
                }
                // Kapanış etiketinin başlangıcı bölünmüş olabilir; yalnızca olası son eki tut
                buffer = Self.keepPossiblePrefix(of: Self.closeTag, in: buffer)
                return output
            } else {
                if let range = buffer.range(of: Self.openTag) {
                    output += buffer[..<range.lowerBound]
                    buffer = String(buffer[range.upperBound...])
                    insideThink = true
                    continue
                }
                let pending = Self.keepPossiblePrefix(of: Self.openTag, in: buffer)
                output += buffer.dropLast(pending.count)
                buffer = pending
                return output
            }
        }
    }

    /// Akış bittiğinde bekleyen metni döndürür.
    public mutating func flush() -> String {
        defer { buffer = "" }
        return insideThink ? "" : buffer
    }

    /// Metnin sonu, etiketin başlangıcıyla örtüşüyorsa o kısmı döndürür.
    private static func keepPossiblePrefix(of tag: String, in text: String) -> String {
        let maxLength = min(tag.count - 1, text.count)
        guard maxLength > 0 else { return "" }
        for length in stride(from: maxLength, through: 1, by: -1) {
            let suffix = String(text.suffix(length))
            if tag.hasPrefix(suffix) { return suffix }
        }
        return ""
    }
}
