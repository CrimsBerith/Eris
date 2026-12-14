import SwiftUI
import ErisCore

@main
struct ErisIOSApp: App {
    @StateObject private var appState = ErisIOSState()
    @Environment(\.scenePhase) private var scenePhase
    
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                IOSMainView()
                    .environmentObject(appState)
                    .erisAIConsentPrompt(session: appState)
                    .sheet(isPresented: $appState.showOnboarding) {
                        OnboardingView(isPresented: $appState.showOnboarding)
                    }
            }
            .preferredColorScheme(.dark)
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
            self.messages = [
                Message(role: .user, content: "Hey Eris, bugünkü planlarımız nedir?"),
                Message(role: .assistant, content: "Günaydın. Bugün saat 11:00'de Nişantaşı atölyesinde drapaj ve kumaş incelemen, 14:30'da İpek tedarikçisi görüşmen var. Hava 21°C ve açık."),
                Message(role: .user, content: "Kumaş fiyat defterinde ipek şifon kaça kayıtlıydı?"),
                Message(role: .assistant, content: "Osmanbey İpekçisi'nden metresi 18$ olarak kayıtlı. Dökümlü ve hafif kumaş, yaz koleksiyonu için uygun.")
            ]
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

// Ana Görünüm: Bottom Sheet / Tab Navigasyonu ile Chat, Hafıza ve Ayarlar
struct IOSMainView: View {
    @EnvironmentObject var appState: ErisIOSState
    
    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch appState.selectedTab {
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            
            // Bottom Sheet Glassmorphism Tab Bar
            IOSBottomTabBar(selectedTab: $appState.selectedTab)
        }
        .background(ErisTheme.graphite.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    Image(systemName: "shield.checkered")
                        .foregroundColor(ErisTheme.bronzeHighlight)
                        .font(.subheadline)
                    Text("ERIS")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .tracking(2)
                        .foregroundColor(ErisTheme.coldWhite)
                    
                    ErisStatusBadgeView(
                        isListening: appState.isListening,
                        isThinking: appState.isThinking,
                        isSpeaking: appState.isSpeaking
                    )
                }
            }
        }
    }
}

// Glassmorphism Alt Sekme Barı
struct IOSBottomTabBar: View {
    @Binding var selectedTab: IOSTab
    
    var body: some View {
        HStack(spacing: 0) {
            ForEach(IOSTab.allCases) { tab in
                Button(action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        selectedTab = tab
                    }
                }) {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: selectedTab == tab ? .semibold : .regular))
                            .foregroundColor(selectedTab == tab ? ErisTheme.bronzeHighlight : ErisTheme.coldGray)
                        
                        Text(tab.title)
                            .font(.system(size: 10, weight: selectedTab == tab ? .bold : .medium))
                            .foregroundColor(selectedTab == tab ? ErisTheme.coldWhite : ErisTheme.coldGray)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 22)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(ErisTheme.bronzeAccent.opacity(0.2), lineWidth: 0.8)
                )
                .shadow(color: Color.black.opacity(0.4), radius: 12, y: -4)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}


