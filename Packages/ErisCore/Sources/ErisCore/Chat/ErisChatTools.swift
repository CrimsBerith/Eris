//
//  ErisChatTools.swift
//  ErisCore
//
//  Sohbette yapay zekânın çağırabileceği araçlar. Anahtar kelime eşleştirmesi yerine
//  model hangi aracın gerektiğine kendisi karar verir. Yazma işleri (not kaydetme,
//  takvime ekleme) yine kullanıcının onay kartından geçer; araç yalnızca taslak hazırlar.
//

import Foundation

public enum ErisChatTool: String, CaseIterable, Sendable {
    case saveNote = "save_note"
    case addCalendarEvent = "add_calendar_event"
    case listNotes = "list_notes"
    case showOpenLoops = "show_open_loops"
    case showLivingLists = "show_living_lists"
    case showHabitsAndGoals = "show_habits_and_goals"
    case showWeather = "show_weather"
    case morningBriefing = "morning_briefing"

    /// Modele gönderilecek tanım. `now` takvim aracında göreli tarihleri çözmek için verilir.
    public func definition(now: Date = Date(), timeZone: TimeZone = .current) -> AITool {
        switch self {
        case .saveNote:
            return AITool(
                name: rawValue,
                description: "Prepare a note for the user's Notes & Files vault when they share something worth keeping (a price, a decision, a document detail, a preference) or ask you to remember or save it. The user confirms before it is saved.",
                parametersJSON: """
                {"type":"object","properties":{\
                "title":{"type":"string","description":"Short title in the user's language"},\
                "content":{"type":"string","description":"The note text to save"},\
                "category":{"type":"string","enum":[\(Self.categoryList)],"description":"Best matching category"},\
                "tags":{"type":"array","items":{"type":"string"},"description":"Optional tags without #"}\
                },"required":["title","content"]}
                """
            )
        case .addCalendarEvent:
            let nowText = Self.localTimestamp(now, timeZone: timeZone)
            return AITool(
                name: rawValue,
                description: "Prepare a calendar event when the user asks to add a meeting, appointment or reminder at a time. Resolve relative dates (tomorrow, next Friday) yourself. Current local time: \(nowText). The user confirms before it is written.",
                parametersJSON: """
                {"type":"object","properties":{\
                "title":{"type":"string","description":"Event title in the user's language, without the date"},\
                "start":{"type":"string","description":"Local start time as yyyy-MM-ddTHH:mm"},\
                "end":{"type":"string","description":"Optional local end time as yyyy-MM-ddTHH:mm"},\
                "duration_minutes":{"type":"integer","description":"Optional length if no end time, default 60"}\
                },"required":["title","start"]}
                """
            )
        case .listNotes:
            return AITool(name: rawValue, description: "Show the notes and files saved in the user's vault.", parametersJSON: Self.noParameters)
        case .showOpenLoops:
            return AITool(name: rawValue, description: "Show the user's open loops: pending tasks and commitments they have not finished.", parametersJSON: Self.noParameters)
        case .showLivingLists:
            return AITool(name: rawValue, description: "Show the user's living checklists (packing, travel, home routines).", parametersJSON: Self.noParameters)
        case .showHabitsAndGoals:
            return AITool(name: rawValue, description: "Show today's habits, streaks and active goals.", parametersJSON: Self.noParameters)
        case .showWeather:
            return AITool(name: rawValue, description: "Show the current weather and sea conditions for the user's chosen location.", parametersJSON: Self.noParameters)
        case .morningBriefing:
            return AITool(name: rawValue, description: "Play the user's daily briefing: today's agenda, weather, markets and key notes. Use when they ask what today looks like or for their briefing.", parametersJSON: Self.noParameters)
        }
    }

    /// Sohbete verilen tüm araçlar.
    public static func all(now: Date = Date(), timeZone: TimeZone = .current) -> [AITool] {
        allCases.map { $0.definition(now: now, timeZone: timeZone) }
    }

    private static let noParameters = #"{"type":"object","properties":{}}"#

    private static var categoryList: String {
        MemoryCategory.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
    }

    static func localTimestamp(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm EEEE"
        return formatter.string(from: date) + " (\(timeZone.identifier))"
    }

    // MARK: - Argüman Ayrıştırma

    /// Modelin verdiği tarih metnini çözer. Saat dilimi yoksa `timeZone` kabul edilir.
    public static func parseDate(_ text: String, timeZone: TimeZone = .current) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: trimmed) { return date }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: trimmed) { return date }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }

    /// `add_calendar_event` argümanlarından takvim taslağı. Başlık ya da başlangıç okunamazsa `nil`.
    public static func calendarDraft(from call: AIToolCall, timeZone: TimeZone = .current) -> ErisCalendarDraft? {
        let args = call.arguments
        guard let title = (args["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
              let startText = args["start"] as? String,
              let start = parseDate(startText, timeZone: timeZone) else {
            return nil
        }
        var end = (args["end"] as? String).flatMap { parseDate($0, timeZone: timeZone) }
        if end == nil || end! <= start {
            let minutes = (args["duration_minutes"] as? NSNumber)?.intValue ?? 60
            end = start.addingTimeInterval(TimeInterval(max(minutes, 5) * 60))
        }
        let label = DateFormatter()
        label.locale = Locale(identifier: ErisLanguageManager.shared.currentLanguage.bcp47Locale)
        label.timeZone = timeZone
        label.dateFormat = "d MMMM EEEE, HH:mm"
        return ErisCalendarDraft(title: title, start: start, end: end!, dateLabel: label.string(from: start))
    }

    /// `save_note` argümanlarından onay kartının taşıdığı yük (mevcut not çıkarım biçimiyle aynı).
    public static func notePayload(from call: AIToolCall, source: String) -> (title: String, category: MemoryCategory, payload: [String: String])? {
        let args = call.arguments
        guard let content = (args["content"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !content.isEmpty else {
            return nil
        }
        let rawTitle = (args["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = rawTitle.isEmpty ? String(content.prefix(40)) : rawTitle
        let category = (args["category"] as? String).flatMap(MemoryCategory.init(rawValue:)) ?? .preference
        let tags = ((args["tags"] as? [Any]) ?? []).compactMap { $0 as? String }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "# ")) }
            .filter { !$0.isEmpty }
        let payload: [String: String] = [
            "title": title,
            "content": content,
            "category": category.rawValue,
            "tags": tags.joined(separator: ","),
            "source": source
        ]
        return (title, category, payload)
    }
}
