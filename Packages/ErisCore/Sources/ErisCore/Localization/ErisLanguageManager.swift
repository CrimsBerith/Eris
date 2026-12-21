//
//  ErisLanguageManager.swift
//  ErisCore
//

import Foundation
import Combine

public final class ErisLanguageManager: ObservableObject, @unchecked Sendable {
    public static let shared = ErisLanguageManager()
    
    private let languageKey = "eris_selected_language_v1"
    private let appGroupSuite = "group.com.alfagolab.eris"
    
    @Published public var currentLanguage: ErisLanguage = .turkish {
        didSet {
            saveLanguage(currentLanguage)
            onLanguageChanged?(currentLanguage)
        }
    }
    
    public var onLanguageChanged: (@Sendable (ErisLanguage) -> Void)?
    
    private init() {
        self.currentLanguage = loadSavedLanguage()
    }
    
    private func loadSavedLanguage() -> ErisLanguage {
        let groupDefaults = UserDefaults(suiteName: appGroupSuite)
        if let raw = groupDefaults?.string(forKey: languageKey) ?? UserDefaults.standard.string(forKey: languageKey),
           let lang = ErisLanguage(rawValue: raw) {
            return lang
        }
        
        // Cihazın varsayılan diline göre otomatik eşleştir
        let preferred = Locale.preferredLanguages.first ?? "tr"
        for lang in ErisLanguage.allCases {
            if preferred.starts(with: lang.rawValue) {
                return lang
            }
        }
        // Desteklenmeyen cihaz dillerinde İngilizceye düş.
        return .english
    }
    
    private func saveLanguage(_ language: ErisLanguage) {
        UserDefaults.standard.set(language.rawValue, forKey: languageKey)
        if let groupDefaults = UserDefaults(suiteName: appGroupSuite) {
            groupDefaults.set(language.rawValue, forKey: languageKey)
        }
    }
    
    public func setLanguage(_ language: ErisLanguage) {
        if self.currentLanguage != language {
            self.currentLanguage = language
        }
    }
}

// MARK: - Localized String Dictionary
public struct L10n {
    public static var lang: ErisLanguage {
        ErisLanguageManager.shared.currentLanguage
    }
    
    // MARK: - Navigation Tabs
    public static var tabChat: String {
        switch lang {
        case .english: return "Chat"
        case .turkish: return "Sohbet"
        }
    }
    
    public static var tabWidgets: String {
        switch lang {
        case .english: return "Widgets"
        case .turkish: return "Widget'lar"
        }
    }
    
    public static var tabMemory: String {
        switch lang {
        case .english: return "Notes & Files"
        case .turkish: return "Notlar & Dosyalar"
        }
    }
    
    public static var tabSettings: String {
        switch lang {
        case .english: return "Settings"
        case .turkish: return "Ayarlar"
        }
    }
    
    public static var tabChecklists: String {
        switch lang {
        case .english: return "Checklists"
        case .turkish: return "Listeler"
        }
    }
    
    // MARK: - Common Actions
    public static var seeAll: String {
        switch lang {
        case .english: return "See All"
        case .turkish: return "Tümünü Gör"
        }
    }
    
    public static var select: String {
        switch lang {
        case .english: return "Select"
        case .turkish: return "Seç"
        }
    }
    
    public static var selected: String {
        switch lang {
        case .english: return "Selected"
        case .turkish: return "Seçili"
        }
    }
    
    public static var listenVoice: String {
        switch lang {
        case .english: return "Listen"
        case .turkish: return "Sesi Dinle"
        }
    }
    
    public static var inputPlaceholder: String {
        switch lang {
        case .english: return "Instruct Eris (e.g. 'Schedule briefing for 3 PM')..."
        case .turkish: return "Eris'e talimat ver (Örn: 'Saat 15:00'e toplantı ekle')..."
        }
    }
    
    public static var greetingReady: String {
        switch lang {
        case .english: return "Eris ready. Listening."
        case .turkish: return "Eris hazır. Dinliyorum."
        }
    }
    
    // MARK: - Voice Tone Names
    public static func voiceToneTitle(_ tone: ErisVoiceTone) -> String {
        switch tone {
        case .tokErkek:
            switch lang {
            case .english: return "Deep & Confident Male"
            case .turkish: return "Tok & Karizmatik Erkek"
            }
        case .sicakKadin:
            switch lang {
            case .english: return "Warm & Elegant Female"
            case .turkish: return "Sıcak & Zarif Kadın"
            }
        case .derinBariton:
            switch lang {
            case .english: return "Deep Baritone & Serene"
            case .turkish: return "Derin Bariton & Sakin"
            }
        case .dinamikPartner:
            switch lang {
            case .english: return "Dynamic & Creative Partner"
            case .turkish: return "Dinamik & Yaratıcı Partner"
            }
        case .minimalistDirekt:
            switch lang {
            case .english: return "Modern & Minimalist"
            case .turkish: return "Modern & Minimalist"
            }
        }
    }
    
    public static func voiceToneSampleText(_ tone: ErisVoiceTone) -> String {
        switch lang {
        case .english:
            switch tone {
            case .tokErkek: return "Hello, I am right here. Which fabrics and silhouettes are we focusing on today?"
            case .sicakKadin: return "Have an inspired day. Let's shape your new collection ideas together."
            case .derinBariton: return "Stay calm, everything is under control. Today's agenda is prepared."
            case .dinamikPartner: return "Let's begin right away! Supplier fabric prices and atelier appointments are ready."
            case .minimalistDirekt: return "Eris ready. Direct focus on today's goals."
            }
        case .turkish:
            return tone.sampleText
        }
    }
    
    // MARK: - Custom Agents Localized Strings
    public static var customAgentsTitle: String {
        switch lang {
        case .english: return "Custom Agents"
        case .turkish: return "Özel Ajanlar"
        }
    }
    
    public static var activeAgentLabel: String {
        switch lang {
        case .english: return "Active Agent"
        case .turkish: return "Aktif Ajan"
        }
    }
    
    public static var createNewAgentLabel: String {
        switch lang {
        case .english: return "Create Custom Agent"
        case .turkish: return "Yeni Özel Ajan Yarat"
        }
    }
    
    public static var starterTemplatesLabel: String {
        switch lang {
        case .english: return "Starter Templates"
        case .turkish: return "Hazır Şablonlar"
        }
    }
    
    // MARK: - Life OS Localized Keys
    public static var openLoopsTitle: String {
        switch lang {
        case .english: return "Open Loops"
        case .turkish: return "Açık Döngüler"
        }
    }
    
    public static var safetyGateTitle: String {
        switch lang {
        case .english: return "Safety Gate"
        case .turkish: return "Güvenlik Kapısı"
        }
    }
    
    public static var livingChecklistsTitle: String {
        switch lang {
        case .english: return "Living Checklists"
        case .turkish: return "Yaşayan Listeler"
        }
    }
    
    public static var commuteTrackerTitle: String {
        switch lang {
        case .english: return "Commute Tracker"
        case .turkish: return "Dinamik Rota"
        }
    }
    
    public static var approveAndExecute: String {
        switch lang {
        case .english: return "Approve & Execute"
        case .turkish: return "Onayla & İcra Et"
        }
    }
    
    public static var declineAction: String {
        switch lang {
        case .english: return "Decline"
        case .turkish: return "Reddet"
        }
    }
    
    // MARK: - Onboarding & First-Run
    public static var onboardingWelcomeTitle: String {
        switch lang {
        case .english: return "Welcome to ERIS"
        case .turkish: return "ERIS'e Hoş Geldiniz"
        }
    }
    
    public static var onboardingWelcomeSubtitle: String {
        switch lang {
        case .english: return "Your proactive Personal Life OS. Managing your daily flow, open loops, living checklists, and decisions."
        case .turkish: return "Kişisel Yaşam İşletim Sisteminiz. Günlük akışınızı, açık döngülerinizi, yaşayan listelerinizi ve kararlarınızı proaktif yönetir."
        }
    }
    
    public static var continueText: String {
        switch lang {
        case .english: return "Continue"
        case .turkish: return "Devam Et"
        }
    }
    
    public static var getStartedText: String {
        switch lang {
        case .english: return "Get Started"
        case .turkish: return "Tamamla ve Başla"
        }
    }
    
    // MARK: - Quick Actions & Prompts
    public static var quickActions: String {
        switch lang {
        case .english: return "Quick Actions"
        case .turkish: return "Hızlı Eylemler"
        }
    }
    
    public static var howCanIHelp: String {
        switch lang {
        case .english: return "How can I assist you today?"
        case .turkish: return "Bugün size nasıl yardımcı olabilirim?"
        }
    }
    
    public static var morningBriefingTitle: String {
        switch lang {
        case .english: return "Morning Briefing"
        case .turkish: return "Sabah Brifingi"
        }
    }
    
    public static var morningBriefingSubtitle: String {
        switch lang {
        case .english: return "Plan of the day, calendar & weather"
        case .turkish: return "Günün planı, takvim ve hava durumu"
        }
    }
    
    public static var quickNoteTitle: String {
        switch lang {
        case .english: return "Quick Note & Vault"
        case .turkish: return "Hızlı Not & Kasa"
        }
    }
    
    public static var quickNoteSubtitle: String {
        switch lang {
        case .english: return "Save ideas, knowledge or expenses"
        case .turkish: return "Düşünce, bilgi veya harcama kaydet"
        }
    }
    
    public static var openLoopsSubtitle: String {
        switch lang {
        case .english: return "Track pending and unfinished tasks"
        case .turkish: return "Askıda kalan işleri takip et"
        }
    }
    
    public static var livingListsTitle: String {
        switch lang {
        case .english: return "Living Lists"
        case .turkish: return "Yaşayan Listeler"
        }
    }
    
    public static var livingListsSubtitle: String {
        switch lang {
        case .english: return "Groceries, packing & routines"
        case .turkish: return "Market, bavul ve ev rutinleri"
        }
    }
    
    public static var habitsGoalsTitle: String {
        switch lang {
        case .english: return "Habits & Focus"
        case .turkish: return "Alışkanlıklar"
        }
    }
    
    public static var habitsGoalsSubtitle: String {
        switch lang {
        case .english: return "Daily targets and streaks"
        case .turkish: return "Günlük hedefler ve ilerleme"
        }
    }
    
    public static var promptPlanToday: String {
        switch lang {
        case .english: return "What are our plans for today?"
        case .turkish: return "Bugünkü planlarımız nedir?"
        }
    }
    
    public static var promptListOpenLoops: String {
        switch lang {
        case .english: return "Summarize my open loops and pending tasks"
        case .turkish: return "Askıda kalan açık işlerimi özetle"
        }
    }
    
    public static var promptShowGrocery: String {
        switch lang {
        case .english: return "What is missing from my market & pantry list?"
        case .turkish: return "Market ve kiler listemde ne eksik?"
        }
    }
    
    public static var promptCheckHabits: String {
        switch lang {
        case .english: return "Check my daily habits and milestones"
        case .turkish: return "Bugünkü alışkanlıklarımı ve hedeflerimi kontrol et"
        }
    }
    
    public static var promptWeatherMarine: String {
        switch lang {
        case .english: return "What are the weather and sea conditions?"
        case .turkish: return "Hava durumu ve deniz koşulları nasıl?"
        }
    }
    
    public static var promptTakeNote: String {
        switch lang {
        case .english: return "Add a new note to my memory vault"
        case .turkish: return "Kayıtlı hafızamdaki önemli bilgileri özetle"
        }
    }
    
    public static var tapToSpeak: String {
        switch lang {
        case .english: return "Tap to speak"
        case .turkish: return "Konuşmak için dokunun"
        }
    }
    
    public static var tapToStop: String {
        switch lang {
        case .english: return "Listening... Tap to send"
        case .turkish: return "Dinleniyor... Bitirmek için dokunun"
        }
    }
    
    public static var askErisPlaceholder: String {
        switch lang {
        case .english: return "Instruct Eris (e.g. 'Add meeting at 3pm')..."
        case .turkish: return "Eris'e talimat ver (Örn: 'Saat 15:00 toplantı ekle')..."
        }
    }
    
    public static var backText: String {
        switch lang {
        case .english: return "Back"
        case .turkish: return "Geri"
        }
    }
}


