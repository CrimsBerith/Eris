//
//  AIProviderStore.swift
//  ErisCore
//
//  Sağlayıcı profillerini (sağlayıcı, model, adres, ayarlar) saklar ve API
//  anahtarlarını güvenli kaynaklardan çözer. Anahtarlar asla UserDefaults'a
//  yazılmaz; yalnızca Keychain, Info.plist veya ortam değişkenlerinden okunur.
//

import Foundation

// MARK: - Profil

public struct AIProviderProfile: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: AIProviderKind
    /// Boş bırakılırsa sağlayıcının varsayılan adresi kullanılır.
    public var baseURL: String
    public var model: String
    /// nil = sağlayıcı varsayılanı (yeni modellerle en uyumlu seçenek).
    public var temperature: Double?
    public var maxOutputTokens: Int
    public var extraHeaders: [String: String]
    /// Yedek zincirine dahil mi?
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String? = nil,
        kind: AIProviderKind,
        baseURL: String = "",
        model: String? = nil,
        temperature: Double? = nil,
        maxOutputTokens: Int = AIDefaults.maxOutputTokens,
        extraHeaders: [String: String] = [:],
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name ?? kind.displayName
        self.kind = kind
        self.baseURL = baseURL
        self.model = model ?? kind.defaultModel
        self.temperature = temperature
        self.maxOutputTokens = maxOutputTokens
        self.extraHeaders = extraHeaders
        self.isEnabled = isEnabled
    }

    public var resolvedBaseURL: String {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? kind.defaultBaseURL : trimmed
    }

    public var keychainAccount: String { "ai_provider_key_\(id.uuidString)" }

    private enum CodingKeys: String, CodingKey {
        case id, name, kind, baseURL, model, temperature, maxOutputTokens, extraHeaders, isEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decode(AIProviderKind.self, forKey: .kind)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? kind.displayName
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? kind.defaultModel
        temperature = try c.decodeIfPresent(Double.self, forKey: .temperature)
        maxOutputTokens = try c.decodeIfPresent(Int.self, forKey: .maxOutputTokens) ?? AIDefaults.maxOutputTokens
        extraHeaders = try c.decodeIfPresent([String: String].self, forKey: .extraHeaders) ?? [:]
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
    }
}

// MARK: - Anahtar Kaynakları

public enum AIKeySource: String, Sendable {
    /// Kullanıcının uygulama içinden girdiği anahtar (kendi kotası, sınırsız).
    case userKeychain
    /// Geliştiricinin koda gömdüğü anahtar (günlük kota uygulanır).
    case developerConfig
    case infoPlist
    case environment
    /// Yerel sunucu, anahtar gerekmiyor.
    case notRequired
    case missing

    public var displayName: String {
        switch self {
        case .userKeychain: return "Keychain (sizin anahtarınız)"
        case .developerConfig: return "Yerleşik geliştirici anahtarı"
        case .infoPlist: return "Info.plist"
        case .environment: return "Ortam değişkeni"
        case .notRequired: return "Anahtar gerekmiyor"
        case .missing: return "Anahtar yok"
        }
    }

    /// Geliştiricinin paylaşılan anahtarı mı? (Kötüye kullanıma karşı günlük kota bunlara uygulanır.)
    public var isSharedDeveloperKey: Bool {
        self == .developerConfig || self == .infoPlist || self == .environment
    }
}

public struct AIResolvedKey: Equatable, Sendable {
    public var value: String?
    public var source: AIKeySource

    public var isUsable: Bool { value != nil || source == .notRequired }
}

/// Keychain soyutlaması (testlerde bellek içi sürüm kullanılır).
public protocol AISecretStore: Sendable {
    func secret(for account: String) -> String?
    @discardableResult func setSecret(_ value: String, for account: String) -> Bool
    func removeSecret(for account: String)
}

public final class InMemoryAISecretStore: AISecretStore, @unchecked Sendable {
    private var storage: [String: String] = [:]
    private let lock = NSLock()

    public init(_ initial: [String: String] = [:]) { storage = initial }

    public func secret(for account: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return storage[account]
    }

    public func setSecret(_ value: String, for account: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        storage[account] = value
        return true
    }

    public func removeSecret(for account: String) {
        lock.lock(); defer { lock.unlock() }
        storage[account] = nil
    }
}

extension KeychainManager: AISecretStore {
    public func secret(for account: String) -> String? { getSecret(account: account) }
    public func setSecret(_ value: String, for account: String) -> Bool { saveSecret(value, account: account) }
    public func removeSecret(for account: String) { deleteSecret(account: account) }
}

// MARK: - Mağaza

public final class AIProviderStore: ObservableObject, @unchecked Sendable {
    public static let shared: AIProviderStore = {
        let store = AIProviderStore()
        store.migrateLegacyGeminiKey(
            read: { KeychainManager.shared.getCustomOverrideApiKey() },
            delete: { KeychainManager.shared.deleteApiKey() }
        )
        return store
    }()

    public struct State: Codable, Equatable, Sendable {
        public var profiles: [AIProviderProfile]
        public var activeProfileID: UUID
        public var fallbackEnabled: Bool
        public var streamingEnabled: Bool
        public var webContextEnabled: Bool
        public var historyCharacterBudget: Int

        public init(profiles: [AIProviderProfile], activeProfileID: UUID, fallbackEnabled: Bool = true, streamingEnabled: Bool = true, webContextEnabled: Bool = true, historyCharacterBudget: Int = AIDefaults.historyCharacterBudget) {
            self.profiles = profiles
            self.activeProfileID = activeProfileID
            self.fallbackEnabled = fallbackEnabled
            self.streamingEnabled = streamingEnabled
            self.webContextEnabled = webContextEnabled
            self.historyCharacterBudget = historyCharacterBudget
        }

        private enum CodingKeys: String, CodingKey {
            case profiles, activeProfileID, fallbackEnabled, streamingEnabled, webContextEnabled, historyCharacterBudget
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            profiles = try c.decode([AIProviderProfile].self, forKey: .profiles)
            activeProfileID = try c.decode(UUID.self, forKey: .activeProfileID)
            fallbackEnabled = try c.decodeIfPresent(Bool.self, forKey: .fallbackEnabled) ?? true
            streamingEnabled = try c.decodeIfPresent(Bool.self, forKey: .streamingEnabled) ?? true
            webContextEnabled = try c.decodeIfPresent(Bool.self, forKey: .webContextEnabled) ?? true
            historyCharacterBudget = try c.decodeIfPresent(Int.self, forKey: .historyCharacterBudget) ?? AIDefaults.historyCharacterBudget
        }

        public var activeProfile: AIProviderProfile? {
            profiles.first { $0.id == activeProfileID } ?? profiles.first
        }
    }

    public static let defaultsKey = "eris_ai_provider_state_v1"

    private let defaults: UserDefaults
    private let secretStore: AISecretStore
    private let environment: [String: String]
    private let infoDictionary: [String: Any]
    private let legacyKeyLookup: @Sendable (AIProviderKind) -> String?
    private let onDeviceModelAvailable: @Sendable () -> Bool
    private let lock = NSLock()
    private var state: State

    /// - Parameters:
    ///   - legacyKeyLookup: Eski sürümlerin Keychain'e kaydettiği Gemini/OpenAI anahtarları için geriye dönük uyumluluk.
    public init(
        defaults: UserDefaults = .standard,
        secretStore: AISecretStore = KeychainManager.shared,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        infoDictionary: [String: Any] = Bundle.main.infoDictionary ?? [:],
        legacyKeyLookup: @escaping @Sendable (AIProviderKind) -> String? = AIProviderStore.defaultLegacyKeyLookup,
        onDeviceModelAvailable: @escaping @Sendable () -> Bool = { AppleOnDeviceModel.isAvailable }
    ) {
        self.defaults = defaults
        self.secretStore = secretStore
        self.environment = environment
        self.infoDictionary = infoDictionary
        self.legacyKeyLookup = legacyKeyLookup
        self.onDeviceModelAvailable = onDeviceModelAvailable

        let onDevice = onDeviceModelAvailable()
        if let data = defaults.data(forKey: Self.defaultsKey),
           var decoded = try? JSONDecoder().decode(State.self, from: data),
           !decoded.profiles.isEmpty {
            // Önceki sürümden gelen kullanıcıya cihaz üstü modeli seçenek olarak ekle; etkin profili değiştirme.
            if onDevice && !decoded.profiles.contains(where: { $0.kind == .appleOnDevice }) {
                decoded.profiles.append(AIProviderProfile(kind: .appleOnDevice))
            }
            self.state = decoded
        } else {
            self.state = Self.makeInitialState(environment: environment, infoDictionary: infoDictionary, onDeviceAvailable: onDevice)
        }
        self.state = Self.sanitized(state)
    }

    /// OpenAI sesli yanıt (TTS) için girilmiş anahtar, OpenAI sohbet profilinde de kullanılabilir.
    public static let defaultLegacyKeyLookup: @Sendable (AIProviderKind) -> String? = { kind in
        kind == .openAI ? KeychainManager.shared.getOpenAIApiKey() : nil
    }

    /// Eski sürümün "özel Gemini anahtarı"nı ilk Gemini profiline taşır (tek seferlik).
    public func migrateLegacyGeminiKey(read: () -> String?, delete: () -> Void) {
        guard let legacy = read()?.trimmingCharacters(in: .whitespacesAndNewlines), !legacy.isEmpty else { return }
        let target = profiles.first(where: { $0.kind == .gemini }) ?? addProfile(kind: .gemini)
        if hasStoredUserKey(for: target.id) || secretStore.setSecret(legacy, for: target.keychainAccount) {
            delete()
        }
    }

    // MARK: Başlangıç Durumu

    /// İlk açılışta: cihaz üstü model varsa o (Karar 1: anahtarsız varsayılan), ardından Gemini
    /// ve ortamda anahtarı bulunan her sağlayıcı. ERIS_AI_PROVIDER / ERIS_AI_MODEL / ERIS_AI_BASE_URL ile varsayılan seçilebilir.
    static func makeInitialState(environment: [String: String], infoDictionary: [String: Any], onDeviceAvailable: Bool = false) -> State {
        func configured(_ name: String) -> String? {
            let value = (environment[name] ?? (infoDictionary[name] as? String))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (value?.isEmpty ?? true) ? nil : value
        }

        var profiles: [AIProviderProfile] = [AIProviderProfile(kind: .gemini)]
        if onDeviceAvailable {
            profiles.insert(AIProviderProfile(kind: .appleOnDevice), at: 0)
        }
        for kind in AIProviderKind.allCases where kind != .gemini && kind.requiresAPIKey {
            if kind.apiKeyEnvironmentNames.contains(where: { configured($0) != nil }) {
                profiles.append(AIProviderProfile(kind: kind))
            }
        }

        var activeID = profiles[0].id
        if let rawKind = configured("ERIS_AI_PROVIDER"),
           let kind = AIProviderKind.allCases.first(where: { $0.rawValue.lowercased() == rawKind.lowercased() }) {
            var profile: AIProviderProfile
            if let existingIndex = profiles.firstIndex(where: { $0.kind == kind }) {
                profile = profiles.remove(at: existingIndex)
            } else {
                profile = AIProviderProfile(kind: kind)
            }
            if let model = configured("ERIS_AI_MODEL") { profile.model = model }
            if let base = configured("ERIS_AI_BASE_URL") { profile.baseURL = base }
            profiles.insert(profile, at: 0)
            activeID = profile.id
        }
        return State(profiles: profiles, activeProfileID: activeID)
    }

    static func sanitized(_ state: State) -> State {
        var state = state
        if state.profiles.isEmpty {
            state.profiles = [AIProviderProfile(kind: .gemini)]
        }
        if !state.profiles.contains(where: { $0.id == state.activeProfileID }) {
            state.activeProfileID = state.profiles[0].id
        }
        for index in state.profiles.indices {
            state.profiles[index].maxOutputTokens = min(max(state.profiles[index].maxOutputTokens, 256), 128_000)
            if let temperature = state.profiles[index].temperature {
                state.profiles[index].temperature = min(max(temperature, 0), 2)
            }
        }
        state.historyCharacterBudget = min(max(state.historyCharacterBudget, 2_000), 400_000)
        return state
    }

    // MARK: Okuma

    public func snapshot() -> State {
        lock.lock(); defer { lock.unlock() }
        return state
    }

    public var profiles: [AIProviderProfile] { snapshot().profiles }
    public var activeProfile: AIProviderProfile { snapshot().activeProfile ?? AIProviderProfile(kind: .gemini) }
    public var fallbackEnabled: Bool { snapshot().fallbackEnabled }
    public var streamingEnabled: Bool { snapshot().streamingEnabled }
    public var webContextEnabled: Bool { snapshot().webContextEnabled }

    public func profile(id: UUID) -> AIProviderProfile? {
        snapshot().profiles.first { $0.id == id }
    }

    /// Önce aktif profil, ardından (yedek açıksa) etkin diğer profiller.
    public func profileChain() -> [AIProviderProfile] {
        let current = snapshot()
        guard let active = current.activeProfile else { return [] }
        guard current.fallbackEnabled else { return [active] }
        let others = current.profiles.filter { $0.id != active.id && $0.isEnabled }
        return [active] + others
    }

    // MARK: Yazma

    public func update(_ mutate: (inout State) -> Void) {
        notifyWillChange()
        lock.lock()
        var copy = state
        mutate(&copy)
        copy = Self.sanitized(copy)
        state = copy
        lock.unlock()
        persist(copy)
    }

    public func upsert(_ profile: AIProviderProfile) {
        update { state in
            if let index = state.profiles.firstIndex(where: { $0.id == profile.id }) {
                state.profiles[index] = profile
            } else {
                state.profiles.append(profile)
            }
        }
    }

    @discardableResult
    public func addProfile(kind: AIProviderKind) -> AIProviderProfile {
        let existingCount = profiles.filter { $0.kind == kind }.count
        let name = existingCount == 0 ? kind.displayName : "\(kind.displayName) \(existingCount + 1)"
        let profile = AIProviderProfile(name: name, kind: kind)
        upsert(profile)
        return profile
    }

    public func removeProfile(id: UUID) {
        secretStore.removeSecret(for: "ai_provider_key_\(id.uuidString)")
        update { state in
            guard state.profiles.count > 1 else { return }
            state.profiles.removeAll { $0.id == id }
        }
    }

    public func setActiveProfile(id: UUID) {
        update { $0.activeProfileID = id }
    }

    public func moveProfile(id: UUID, by offset: Int) {
        update { state in
            guard let index = state.profiles.firstIndex(where: { $0.id == id }) else { return }
            let target = min(max(index + offset, 0), state.profiles.count - 1)
            guard target != index else { return }
            let profile = state.profiles.remove(at: index)
            state.profiles.insert(profile, at: target)
        }
    }

    private func persist(_ state: State) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    private func notifyWillChange() {
        if Thread.isMainThread {
            objectWillChange.send()
        } else {
            DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
        }
    }

    // MARK: Anahtarlar

    @discardableResult
    public func setAPIKey(_ key: String, for profileID: UUID) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        notifyWillChange()
        if trimmed.isEmpty {
            secretStore.removeSecret(for: "ai_provider_key_\(profileID.uuidString)")
            return true
        }
        return secretStore.setSecret(trimmed, for: "ai_provider_key_\(profileID.uuidString)")
    }

    public func removeAPIKey(for profileID: UUID) {
        notifyWillChange()
        secretStore.removeSecret(for: "ai_provider_key_\(profileID.uuidString)")
    }

    public func hasStoredUserKey(for profileID: UUID) -> Bool {
        !(secretStore.secret(for: "ai_provider_key_\(profileID.uuidString)")?.isEmpty ?? true)
    }

    /// Anahtar çözüm sırası:
    /// 1. Profile özel Keychain anahtarı  2. Eski sürüm Keychain anahtarı
    /// 3. Koddaki geliştirici anahtarı    4. Info.plist   5. Ortam değişkeni
    public func resolveAPIKey(for profile: AIProviderProfile) -> AIResolvedKey {
        func clean(_ value: String?) -> String? {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (trimmed?.isEmpty ?? true) ? nil : trimmed
        }

        if let key = clean(secretStore.secret(for: profile.keychainAccount)) {
            return AIResolvedKey(value: key, source: .userKeychain)
        }
        if let key = clean(legacyKeyLookup(profile.kind)) {
            return AIResolvedKey(value: key, source: .userKeychain)
        }
        if let key = clean(ErisAppConfig.developerKey(for: profile.kind)) {
            return AIResolvedKey(value: key, source: .developerConfig)
        }
        for name in profile.kind.apiKeyEnvironmentNames {
            if let key = clean(infoDictionary[name] as? String) {
                return AIResolvedKey(value: key, source: .infoPlist)
            }
        }
        for name in profile.kind.apiKeyEnvironmentNames {
            if let key = clean(environment[name]) {
                return AIResolvedKey(value: key, source: .environment)
            }
        }
        return AIResolvedKey(value: nil, source: profile.kind.requiresAPIKey ? .missing : .notRequired)
    }

    /// Profil gönderime hazır mı? (anahtar + model)
    public func readiness(of profile: AIProviderProfile) -> (ready: Bool, issue: String?) {
        if profile.kind == .appleOnDevice {
            return onDeviceModelAvailable() ? (true, nil) : (false, AppleOnDeviceModel.unavailableReason)
        }
        let key = resolveAPIKey(for: profile)
        if !key.isUsable {
            return (false, "API anahtarı eksik")
        }
        if profile.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !profile.kind.allowsEmptyModel {
            return (false, "Model seçilmedi")
        }
        if profile.resolvedBaseURL.isEmpty || profile.resolvedBaseURL.contains("KAYNAK-ADINIZ") {
            return (false, "Taban adres (Base URL) gerekli")
        }
        return (true, nil)
    }

    public var isActiveProfileReady: Bool {
        readiness(of: activeProfile).ready
    }

    public func endpoint(for profile: AIProviderProfile) -> AIProviderEndpoint {
        AIProviderEndpoint(
            kind: profile.kind,
            baseURL: profile.resolvedBaseURL,
            apiKey: resolveAPIKey(for: profile).value,
            extraHeaders: profile.extraHeaders,
            displayName: profile.name
        )
    }

    /// Belirli türdeki ilk profilin kullanıcı anahtarı (ör. OpenAI TTS için OpenAI anahtarını paylaşmak).
    public func userKey(forFirstProfileOf kind: AIProviderKind) -> String? {
        guard let profile = profiles.first(where: { $0.kind == kind }) else { return nil }
        let value = secretStore.secret(for: profile.keychainAccount)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (value?.isEmpty ?? true) ? nil : value
    }
}
