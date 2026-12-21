//
//  AIProviderSettingsView.swift
//  ErisCore
//
//  iOS ve macOS ayarlarında ortak kullanılan "Yapay Zekâ Sağlayıcısı" bölümü:
//  profil ekleme/seçme, sağlayıcı-model-adres düzenleme, Keychain'e anahtar kaydetme,
//  canlı model listesi, bağlantı testi ve genel davranış anahtarları.
//

import SwiftUI

public struct AIProviderSettingsView: View {
    @ObservedObject private var store: AIProviderStore
    private let service: ErisAIService

    @State private var selectedID: UUID
    @State private var draft: AIProviderProfile
    @State private var apiKeyInput: String = ""
    @State private var availableModels: [AIModelInfo] = []
    @State private var isLoadingModels = false
    @State private var isTesting = false
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var confirmDelete = false

    public init(store: AIProviderStore = .shared, service: ErisAIService = .shared) {
        self.store = store
        self.service = service
        let active = store.activeProfile
        _selectedID = State(initialValue: active.id)
        _draft = State(initialValue: active)
    }

    private var savedProfile: AIProviderProfile? { store.profile(id: selectedID) }
    private var isActive: Bool { store.activeProfile.id == selectedID }
    private var hasUnsavedChanges: Bool { savedProfile != draft }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            profileRow
            divider
            editor
            divider
            behaviorToggles
            if let statusMessage {
                Text(statusMessage)
                    .font(.caption2)
                    .foregroundColor(statusIsError ? ErisTheme.thinkingAmber : ErisTheme.listeningGreen)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(ErisTheme.bronzeAccent.opacity(0.2), lineWidth: 0.8))
        )
        .onChange(of: selectedID) { _, newID in
            if let profile = store.profile(id: newID) { load(profile) }
        }
        .confirmationDialog("Bu sağlayıcı profili silinsin mi?", isPresented: $confirmDelete) {
            Button("Sil", role: .destructive) { deleteSelected() }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Profil ve Keychain'deki anahtarı kaldırılır.")
        }
    }

    // MARK: Başlık

    private var header: some View {
        let readiness = store.readiness(of: store.activeProfile)
        return HStack(alignment: .top) {
            Image(systemName: readiness.ready ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .foregroundColor(readiness.ready ? ErisTheme.listeningGreen : ErisTheme.thinkingAmber)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("YAPAY ZEKÂ SAĞLAYICISI")
                    .font(.caption).bold()
                    .foregroundColor(ErisTheme.bronzeHighlight)
                    .tracking(1.2)
                Text(readiness.ready
                     ? "\(store.activeProfile.name) · \(store.activeProfile.model.isEmpty ? "sunucu modeli" : store.activeProfile.model)"
                     : "\(store.activeProfile.name): \(readiness.issue ?? "yapılandırma eksik")")
                    .font(.caption2)
                    .foregroundColor(ErisTheme.coldGray)
                if let usage = service.lastUsage, let total = usage.totalTokens, let provider = service.lastProviderName {
                    Text("Son yanıt: \(provider) · \(total) token")
                        .font(.caption2)
                        .foregroundColor(ErisTheme.coldGray.opacity(0.8))
                }
            }
            Spacer()
        }
    }

    private var divider: some View {
        Divider().background(ErisTheme.ink.opacity(0.08))
    }

    // MARK: Profil Seçimi

    private var profileRow: some View {
        HStack(spacing: 8) {
            Picker("Profil", selection: $selectedID) {
                ForEach(store.profiles) { profile in
                    Text(profile.id == store.activeProfile.id ? "● \(profile.name)" : profile.name)
                        .tag(profile.id)
                }
            }
            .pickerStyle(.menu)
            .tint(ErisTheme.bronzeHighlight)
            .labelsHidden()

            Spacer()

            if !isActive {
                Button("Aktif Yap") {
                    store.setActiveProfile(id: selectedID)
                    show("\(draft.name) artık aktif sağlayıcı.", error: false)
                }
                .font(.caption.bold())
                .foregroundColor(ErisTheme.bronzeHighlight)
            }

            Menu {
                ForEach(AIProviderKind.allCases) { kind in
                    Button {
                        let profile = store.addProfile(kind: kind)
                        selectedID = profile.id
                        load(profile)
                    } label: {
                        Label(kind.displayName, systemImage: kind.iconName)
                    }
                }
            } label: {
                Label("Ekle", systemImage: "plus.circle.fill")
                    .font(.caption.bold())
                    .foregroundColor(ErisTheme.bronzeHighlight)
            }
            .fixedSize()
        }
    }

    // MARK: Düzenleyici

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            labeled("Profil adı") {
                TextField("Profil adı", text: $draft.name)
                    .modifier(ErisFieldStyle())
            }

            labeled("Sağlayıcı") {
                Picker("Sağlayıcı", selection: Binding(
                    get: { draft.kind },
                    set: { newKind in
                        guard newKind != draft.kind else { return }
                        draft.kind = newKind
                        draft.baseURL = ""
                        draft.model = newKind.defaultModel
                        availableModels = []
                    }
                )) {
                    ForEach(AIProviderKind.allCases) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .pickerStyle(.menu)
                .tint(ErisTheme.bronzeHighlight)
                .labelsHidden()
            }

            if draft.kind == .appleOnDevice {
                Text(AppleOnDeviceModel.isAvailable
                     ? "Anahtar gerekmez. Mesajların cihazından çıkmaz; yanıtlar internetsiz üretilir."
                     : AppleOnDeviceModel.unavailableReason)
                    .font(.caption)
                    .foregroundColor(AppleOnDeviceModel.isAvailable ? ErisTheme.coldGray : ErisTheme.thinkingAmber)
            } else {
                labeled("Taban adres (Base URL)") {
                    TextField(draft.kind.defaultBaseURL.isEmpty ? "https://sunucunuz/v1" : draft.kind.defaultBaseURL, text: $draft.baseURL)
                        .modifier(ErisFieldStyle(isURL: true))
                }

                labeled("Model") {
                    HStack(spacing: 6) {
                        TextField(draft.kind.allowsEmptyModel ? "Boş = sunucudaki yüklü model" : "Model kimliği", text: $draft.model)
                            .modifier(ErisFieldStyle(isURL: true))
                        modelMenu
                    }
                }

                apiKeySection
            }

            Toggle(isOn: Binding(
                get: { draft.temperature != nil },
                set: { draft.temperature = $0 ? 0.7 : nil }
            )) {
                Text("Özel sıcaklık (temperature)")
                    .font(.caption)
                    .foregroundColor(ErisTheme.coldWhite)
            }
            .tint(ErisTheme.bronzeHighlight)

            if let temperature = draft.temperature {
                HStack {
                    Slider(value: Binding(get: { temperature }, set: { draft.temperature = ($0 * 10).rounded() / 10 }), in: 0...2)
                        .tint(ErisTheme.bronzeHighlight)
                    Text(String(format: "%.1f", temperature))
                        .font(.caption.monospacedDigit())
                        .foregroundColor(ErisTheme.coldWhite)
                }
                Text("Bazı yeni modeller (ör. akıl yürüten modeller) sıcaklığı kabul etmez; hata alırsanız kapatın.")
                    .font(.caption2)
                    .foregroundColor(ErisTheme.coldGray)
            }

            Stepper(value: $draft.maxOutputTokens, in: 256...128_000, step: 1024) {
                Text("En fazla yanıt uzunluğu: \(draft.maxOutputTokens) token")
                    .font(.caption)
                    .foregroundColor(ErisTheme.coldWhite)
            }

            Toggle(isOn: $draft.isEnabled) {
                Text("Yedek zincirine dahil et")
                    .font(.caption)
                    .foregroundColor(ErisTheme.coldWhite)
            }
            .tint(ErisTheme.bronzeHighlight)

            HStack(spacing: 10) {
                Button {
                    saveDraft()
                } label: {
                    Text(hasUnsavedChanges ? "Kaydet" : "Kaydedildi")
                        .font(.caption).bold()
                        .foregroundColor(ErisTheme.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(hasUnsavedChanges ? ErisTheme.bronzeHighlight : ErisTheme.coldGray.opacity(0.5)))
                }
                .buttonStyle(.plain)
                .disabled(!hasUnsavedChanges)

                Button {
                    testConnection()
                } label: {
                    HStack(spacing: 4) {
                        if isTesting { ProgressView().controlSize(.small) }
                        Text("Bağlantıyı Test Et")
                    }
                    .font(.caption.bold())
                    .foregroundColor(ErisTheme.bronzeHighlight)
                }
                .buttonStyle(.plain)
                .disabled(isTesting)

                Spacer()

                if store.profiles.count > 1 {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(ErisTheme.coldGray)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var modelMenu: some View {
        Menu {
            Button {
                fetchModels()
            } label: {
                Label(isLoadingModels ? "Yükleniyor…" : "Sunucudan modelleri getir", systemImage: "arrow.clockwise")
            }
            if !draft.kind.suggestedModels.isEmpty {
                Section("Önerilen") {
                    ForEach(draft.kind.suggestedModels, id: \.self) { model in
                        Button(model) { draft.model = model }
                    }
                }
            }
            if !availableModels.isEmpty {
                Section("Sunucudaki modeller") {
                    ForEach(availableModels.prefix(80)) { model in
                        Button(model.label) { draft.model = model.id }
                    }
                }
            }
        } label: {
            Image(systemName: isLoadingModels ? "hourglass" : "list.bullet")
                .foregroundColor(ErisTheme.bronzeHighlight)
        }
        .fixedSize()
    }

    private var apiKeySection: some View {
        let resolved = store.resolveAPIKey(for: draft)
        let hasUserKey = store.hasStoredUserKey(for: draft.id)
        return VStack(alignment: .leading, spacing: 6) {
            Text(draft.kind.requiresAPIKey ? "API anahtarı" : "API anahtarı (isteğe bağlı)")
                .font(.caption2)
                .foregroundColor(ErisTheme.coldGray)
            HStack(spacing: 6) {
                SecureField(hasUserKey ? "•••••••• (Keychain'de kayıtlı)" : "Anahtarı yapıştırın", text: $apiKeyInput)
                    .modifier(ErisFieldStyle(isURL: true))
                Button("Kaydet") {
                    guard !apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    if store.profile(id: draft.id) == nil { store.upsert(draft) }
                    if store.setAPIKey(apiKeyInput, for: draft.id) {
                        apiKeyInput = ""
                        show("Anahtar Keychain'e kaydedildi.", error: false)
                    } else {
                        show("Anahtar kaydedilemedi.", error: true)
                    }
                }
                .font(.caption.bold())
                .foregroundColor(ErisTheme.bronzeHighlight)
                .buttonStyle(.plain)
                if hasUserKey {
                    Button("Kaldır") {
                        store.removeAPIKey(for: draft.id)
                        show("Anahtar kaldırıldı.", error: false)
                    }
                    .font(.caption)
                    .foregroundColor(ErisTheme.coldGray)
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 4) {
                Text("Kaynak: \(resolved.source.displayName)")
                if resolved.source.isSharedDeveloperKey {
                    Text("· günlük kota uygulanır")
                }
            }
            .font(.caption2)
            .foregroundColor(resolved.isUsable ? ErisTheme.coldGray : ErisTheme.thinkingAmber)

            if let portal = draft.kind.apiKeyPortal, let url = URL(string: portal) {
                Link("Anahtar nereden alınır?", destination: url)
                    .font(.caption2)
                    .foregroundColor(ErisTheme.bronzeHighlight)
            }
        }
    }

    // MARK: Genel Davranış

    private var behaviorToggles: some View {
        VStack(alignment: .leading, spacing: 8) {
            toggle("Akışlı yanıt (yazarken göster)", get: { $0.streamingEnabled }, set: { $0.streamingEnabled = $1 })
            toggle("Hata olursa yedek sağlayıcıya geç", get: { $0.fallbackEnabled }, set: { $0.fallbackEnabled = $1 })
            toggle("Gerektiğinde web'den bağlam ekle", get: { $0.webContextEnabled }, set: { $0.webContextEnabled = $1 })
        }
    }

    private func toggle(_ title: String, get getter: @escaping (AIProviderStore.State) -> Bool, set setter: @escaping (inout AIProviderStore.State, Bool) -> Void) -> some View {
        let store = self.store
        return Toggle(isOn: Binding(
            get: { getter(store.snapshot()) },
            set: { value in store.update { setter(&$0, value) } }
        )) {
            Text(title)
                .font(.caption)
                .foregroundColor(ErisTheme.coldWhite)
        }
        .tint(ErisTheme.bronzeHighlight)
    }

    // MARK: Yardımcılar

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundColor(ErisTheme.coldGray)
            content()
        }
    }

    private func load(_ profile: AIProviderProfile) {
        draft = profile
        apiKeyInput = ""
        availableModels = []
        statusMessage = nil
    }

    private func show(_ message: String, error: Bool) {
        statusMessage = message
        statusIsError = error
    }

    private func saveDraft() {
        var profile = draft
        profile.name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if profile.name.isEmpty { profile.name = profile.kind.displayName }
        profile.baseURL = profile.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while profile.baseURL.hasSuffix("/") { profile.baseURL.removeLast() }
        profile.model = profile.model.trimmingCharacters(in: .whitespacesAndNewlines)
        store.upsert(profile)
        draft = store.profile(id: profile.id) ?? profile
        let readiness = store.readiness(of: draft)
        show(readiness.ready ? "Kaydedildi." : "Kaydedildi, ama: \(readiness.issue ?? "yapılandırma eksik").", error: !readiness.ready)
    }

    private func deleteSelected() {
        let id = selectedID
        store.removeProfile(id: id)
        let next = store.activeProfile
        selectedID = next.id
        load(next)
    }

    private func testConnection() {
        if hasUnsavedChanges { saveDraft() }
        let profile = draft
        isTesting = true
        statusMessage = nil
        Task { @MainActor in
            let result = await service.testConnection(profile: profile)
            isTesting = false
            let latency = result.latency > 0 ? String(format: " (%.1f sn)", result.latency) : ""
            show(result.message + latency, error: !result.success)
        }
    }

    private func fetchModels() {
        if hasUnsavedChanges { saveDraft() }
        let profile = draft
        isLoadingModels = true
        Task { @MainActor in
            do {
                let models = try await service.listModels(profile: profile)
                availableModels = models
                show(models.isEmpty ? "Sunucu model listesi boş döndü." : "\(models.count) model bulundu; Model menüsünden seçin.", error: models.isEmpty)
            } catch {
                show("Modeller alınamadı: \(error.localizedDescription)", error: true)
            }
            isLoadingModels = false
        }
    }
}

/// Koyu temaya uygun metin alanı görünümü.
struct ErisFieldStyle: ViewModifier {
    var isURL: Bool = false

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(isURL ? .never : .sentences)
            #endif
            .font(.caption)
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).fill(ErisTheme.ink.opacity(0.06)))
            .foregroundColor(ErisTheme.coldWhite)
    }
}
