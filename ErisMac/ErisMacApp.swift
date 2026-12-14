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
                .erisAIConsentPrompt(session: appState)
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
        .commands {
            ErisMacCommands(appState: appState)
        }
        .windowToolbarStyle(.unified)
        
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
    
    init() {
        super.init()
        
        // İlk açılış kontrolü (İlk kez açılıyorsa Onboarding aç)
        if !UserDefaults.standard.bool(forKey: "hasSeenOnboarding") {
            self.showOnboarding = true
        }

        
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
    
    /// Global kısayolu (varsayılan ⌘⇧E) kaydeder. Uygulama içi kısayollar menü komutlarında.
    func setupGlobalShortcuts() {
        let hotKey = ErisGlobalHotKey.shared
        hotKey.onPress = { [weak self] in
            NSApp.activate(ignoringOtherApps: true)
            self?.toggleListening()
        }
        hotKey.apply(ErisHotKeyPreset.current)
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

// MARK: - Menü komutları

/// Menü çubuğundaki Dosya, Eris ve Görünüm komutları.
struct ErisMacCommands: Commands {
    @ObservedObject var appState: ErisMacState
    
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Yeni Sohbet") {
                appState.clearChat()
            }
            .keyboardShortcut("n", modifiers: .command)
        }
        
        CommandMenu("Eris") {
            Button(appState.isListening ? "Dinlemeyi Durdur" : "Dinle") {
                appState.toggleListening()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            
            Button("Yanıtı Durdur") {
                appState.stopGenerating()
            }
            .keyboardShortcut(".", modifiers: .command)
            .disabled(!appState.isGenerating)
            
            Divider()
            
            Button(L10n.morningBriefingTitle) {
                appState.playMorningBriefing()
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])
            
            Divider()
            
            Button(appState.isCompactMode ? "Tam Görünüm" : "Kompakt Panel") {
                appState.toggleCompactMode()
            }
            .keyboardShortcut("k", modifiers: [.command, .shift])
            
            Toggle("Her Zaman Üstte", isOn: Binding(
                get: { appState.isAlwaysOnTop },
                set: { _ in appState.toggleAlwaysOnTop() }
            ))
        }
        
        SidebarCommands()
        InspectorCommands()
    }
}
