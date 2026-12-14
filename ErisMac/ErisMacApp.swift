import SwiftUI
import ErisCore
import Combine
import AppKit

@main
struct ErisMacApp: App {
    @StateObject private var appState = ErisMacState()
    
    var body: some Scene {
        WindowGroup {
            MainWindowView()
                .environmentObject(appState)
                .frame(
                    minWidth: appState.isCompactMode ? 380 : 960,
                    maxWidth: appState.isCompactMode ? 420 : .infinity,
                    minHeight: appState.isCompactMode ? 520 : 640,
                    maxHeight: appState.isCompactMode ? 560 : .infinity
                )
                .background(.ultraThinMaterial)
                .sheet(isPresented: $appState.showOnboarding) {
                    OnboardingView(isPresented: $appState.showOnboarding)
                }
                .onAppear {
                    appState.setupGlobalShortcuts()
                }
        }
        .windowStyle(.hiddenTitleBar)
        
        MenuBarExtra {
            MenuBarContentView()
                .environmentObject(appState)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "shield.lefthalf.filled")
                if appState.isListening || appState.isSpeaking {
                    Circle()
                        .fill(appState.isListening ? ErisTheme.listeningGreen : ErisTheme.bronzeHighlight)
                        .frame(width: 6, height: 6)
                }
            }
        }
        .menuBarExtraStyle(.window)
        
        Settings {
            SettingsView()
                .environmentObject(appState)
        }
    }
}

@MainActor
final class ErisMacState: ErisChatSession {
    @Published var showOnboarding: Bool = false
    
    // Faz 2 Tasarım & Panel Modu
    @Published var isCompactMode: Bool = false
    @Published var isAlwaysOnTop: Bool = false
    
    // Brifing verileri
    @Published var marketItems: [MarketItem] = ExternalDataService.shared.getMarketSummary()
    @Published var marineInfo: MarineWeatherInfo = ExternalDataService.shared.getMarineWeather()
    
    private var localKeyMonitor: Any?
    private var globalKeyMonitor: Any?
    
    override init() {
        super.init()
        
        // İlk açılış kontrolü (İlk kez açılıyorsa Onboarding aç)
        if !UserDefaults.standard.bool(forKey: "hasSeenOnboarding") {
            self.showOnboarding = true
        }
        
        MorningBriefingService.shared.scheduleDailyBriefing()
        
        // Arka planda canlı hava ve piyasa verilerini çek
        Task { [weak self] in
            let liveMarine = await ExternalDataService.shared.fetchLiveMarineWeather()
            let liveMarket = await ExternalDataService.shared.fetchLiveMarketSummary()
            await MainActor.run {
                self?.marineInfo = liveMarine
                self?.marketItems = liveMarket
            }
        }
    }
    
    func setupGlobalShortcuts() {
        // macOS: Cmd+Shift+E kısayolu (Key code 14 = 'E') & Cmd+N kısayolu (Key code 45 = 'N')
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.modifierFlags.contains([.command, .shift]) && event.keyCode == 14 {
                self?.toggleListening()
                return nil
            } else if event.modifierFlags.contains(.command) && !event.modifierFlags.contains(.shift) && event.keyCode == 45 {
                self?.clearChat()
                return nil
            }
            return event
        }
        
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.modifierFlags.contains([.command, .shift]) && event.keyCode == 14 {
                Task { @MainActor [weak self] in
                    NSApp.activate(ignoringOtherApps: true)
                    self?.toggleListening()
                }
            }
        }
    }
    
    /// Mac'te "Hey Eris" algılanınca kısa bir ses çalar ve uygulamayı öne getirir.
    override func handleWakeWord() {
        guard wakeWordEnabled else { return }
        NSSound.beep()
        NSApp.activate(ignoringOtherApps: true)
        super.handleWakeWord()
    }
    
    func toggleCompactMode() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            isCompactMode.toggle()
        }
    }
    
    func toggleAlwaysOnTop() {
        isAlwaysOnTop.toggle()
        if let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: { $0.canBecomeMain }) ?? NSApp.windows.first {
            window.level = isAlwaysOnTop ? .floating : .normal
        }
    }
}
