import SwiftUI
import ErisCore

@main
struct ErisIOSApp: App {
    @StateObject private var appState = ErisIOSState()
    @Environment(\.scenePhase) private var scenePhase
    
    var body: some Scene {
        WindowGroup {
            IOSMainView()
                .environmentObject(appState)
                .erisAIConsentPrompt(session: appState)
                .sheet(isPresented: $appState.showOnboarding) {
                    OnboardingView(isPresented: $appState.showOnboarding)
                }
                .erisLocale()
                .onReceive(ErisIntentRouter.shared.$pendingAction.compactMap { $0 }) { _ in
                    guard let action = ErisIntentRouter.shared.consume() else { return }
                    appState.selectedTab = .chat
                    switch action {
                    case .morningBriefing: appState.playMorningBriefing()
                    case .startListening: appState.startListening()
                    }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { ErisVaultLock.shared.lock() }
        }
    }
}

public enum IOSTab: String, CaseIterable, Identifiable {
    case chat = "chat"
    case widgets = "widgets"
    case checklists = "checklists"
    case memory = "memory"
    case settings = "settings"
    
    public var id: String { rawValue }
    
    public var title: String {
        switch self {
        case .chat: return L10n.tabChat
        case .widgets: return L10n.tabWidgets
        case .checklists: return L10n.tabChecklists
        case .memory: return L10n.tabMemory
        case .settings: return L10n.tabSettings
        }
    }
    
    public var icon: String {
        switch self {
        case .chat: return "bubble.left.and.bubble.right.fill"
        case .widgets: return "square.grid.2x2.fill"
        case .checklists: return "checklist.checked"
        case .memory: return "folder.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

@MainActor
final class ErisIOSState: ErisChatSession {
    @Published var showOnboarding: Bool = false
    @Published var selectedTab: IOSTab = .chat
    @Published var marineInfo = ExternalDataService.shared.getMarineWeather()
    @Published var marketItems = ExternalDataService.shared.getMarketSummary()
    
    init() {
        super.init()
        
        if !UserDefaults.standard.bool(forKey: "hasSeenOnboarding") {
            self.showOnboarding = true
        }
        
        if let tabName = UserDefaults.standard.string(forKey: "initialTab") {
            if let tab = IOSTab(rawValue: tabName) {
                self.selectedTab = tab
            } else if tabName == "Sohbet" {
                self.selectedTab = .chat
            } else if tabName == "Widget'lar" {
                self.selectedTab = .widgets
            } else if tabName == "Listeler" {
                self.selectedTab = .checklists
            } else if tabName == "Notlar & Dosyalar" {
                self.selectedTab = .memory
            } else if tabName == "Ayarlar" {
                self.selectedTab = .settings
            }
        }
        
        ErisLanguageManager.shared.onLanguageChanged = { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.objectWillChange.send()
            }
        }
        
        if UserDefaults.standard.bool(forKey: "sampleDataForScreenshots") {
            self.persistsChat = false
            // Mağaza ekran görüntüleri genel kullanımı gösterir (Karar 2); dil seçimine göre.
            if ErisLanguageManager.shared.currentLanguage == .english {
                self.messages = [
                    Message(role: .user, content: "Hey Eris, what does my day look like?"),
                    Message(role: .assistant, content: "Good morning. You have a team call at 10:00 and the dentist at 15:30. It's 18°C and sunny, so the walk to the clinic is a nice option."),
                    Message(role: .user, content: "Remind me to bring the insurance card."),
                    Message(role: .assistant, content: "I've drafted a note: bring the insurance card to the dentist. Should I save it to your vault?")
                ]
            } else {
                self.messages = [
                    Message(role: .user, content: "Hey Eris, bugün neler var?"),
                    Message(role: .assistant, content: "Günaydın. 10:00'da ekip görüşmen, 15:30'da diş hekimi randevun var. Hava 18°C ve güneşli, kliniğe yürüyerek gidebilirsin."),
                    Message(role: .user, content: "Sigorta kartını almamı hatırlat."),
                    Message(role: .assistant, content: "Not hazır: diş hekimine sigorta kartını götür. Kasana kaydedeyim mi?")
                ]
            }
        }
        
        Task { [weak self] in
            let liveMarine = await ExternalDataService.shared.fetchLiveMarineWeather()
            let liveMarket = await ExternalDataService.shared.fetchLiveMarketSummary()
            await MainActor.run {
                self?.marineInfo = liveMarine
                self?.marketItems = liveMarket
            }
        }
    }
}

// Ana Görünüm: sistem sekme çubuğu; her sekme kendi gezinme yığınıyla açılır.
struct IOSMainView: View {
    @EnvironmentObject var appState: ErisIOSState
    
    var body: some View {
        TabView(selection: $appState.selectedTab) {
            ForEach(IOSTab.allCases) { tab in
                IOSTabRoot(tab: tab)
                    .tabItem { Label(tab.title, systemImage: tab.icon) }
                    .tag(tab)
            }
        }
        .tint(ErisTheme.bronzeHighlight)
    }
}

/// Bir sekmenin kökü: gezinme yığını, ortak başlık ve durum rozeti.
struct IOSTabRoot: View {
    @EnvironmentObject var appState: ErisIOSState
    let tab: IOSTab
    
    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ErisTheme.graphite.ignoresSafeArea())
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 8) {
                            Image(systemName: "shield.checkered")
                                .foregroundColor(ErisTheme.bronzeHighlight)
                                .font(.subheadline)
                                .accessibilityHidden(true)
                            Text("ERIS")
                                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                .tracking(2)
                                .foregroundColor(ErisTheme.coldWhite)
                            
                            ErisStatusBadgeView(
                                isListening: appState.isListening,
                                isThinking: appState.isThinking,
                                isSpeaking: appState.isSpeaking
                            )
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
        }
    }
    
    @ViewBuilder
    private var content: some View {
        switch tab {
        case .chat:
            IOSChatView()
        case .widgets:
            IOSWidgetsDashboardView()
        case .checklists:
            IOSChecklistsView()
        case .memory:
            IOSMemoryView()
        case .settings:
            IOSSettingsContentView()
        }
    }
}
