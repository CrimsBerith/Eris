import Foundation
import SwiftUI

/// iOS ve macOS uygulamalarının ortak sohbet oturumu.
///
/// Mesaj gönderme, akışlı yapay zekâ yanıtı, durdurma, onay bekleyen eylemler, hafıza kayıtları
/// ve ses dinleme/okuma durumu burada tek bir yerde tutulur. `ErisIOSState` ve `ErisMacState`
/// bu sınıftan türetilir ve yalnızca platforma özgü parçaları (sekme, kompakt mod, kısayollar) ekler.
@MainActor
open class ErisChatSession: ObservableObject {
    // MARK: - Sohbet
    @Published public var messages: [Message] = [] {
        didSet { scheduleSave() }
    }
    @Published public var inputText: String = ""
    @Published public var isThinking: Bool = false
    /// Yapay zekâ yanıtı üretiliyor mu (akış sürerken true). Durdur düğmesini gösterir.
    @Published public var isGenerating: Bool = false
    /// Son yanıtı veren sağlayıcı (yedeğe geçildiyse kullanıcıya gösterilir).
    @Published public var activeAIProviderLabel: String = ""
    /// Bulut sağlayıcıya ilk gönderimden önce sorulan onay.
    @Published public var aiConsentRequest: AIConsentRequest?
    @Published public var pendingApproval: PendingAction? = nil

    // MARK: - Ses
    @Published public var isListening: Bool = false
    @Published public var isSpeaking: Bool = false
    @Published public var audioLevel: Float = 0.0
    @Published public var wakeWordEnabled: Bool = true
    @Published public var selectedVoiceTone: ErisVoiceTone = ErisSpeaker.shared.selectedTone {
        didSet {
            ErisSpeaker.shared.selectedTone = selectedVoiceTone
        }
    }

    // MARK: - Hafıza
    @Published public var memories: [ErisMemoryRecord] = []

    private var generationTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private let conversationStore: ErisConversationStore
    /// Açık sohbetin kimliği.
    @Published public private(set) var currentConversationID = UUID()
    private var currentConversationCreatedAt = Date()
    /// Kayıtlı sohbetlerin özetleri, en son konuşulan önce.
    @Published public private(set) var conversations: [ErisConversationSummary] = []
    /// Açık sohbette henüz diske yazılmamış değişiklik var mı.
    private var hasUnsavedChanges = false
    /// Sohbetin diske yazılıp yazılmayacağı (ekran görüntüsü örnek verisinde kapatılır).
    public var persistsChat: Bool = true
    /// Yapay zekâya araç (not kaydet, takvime ekle, listeleri göster…) verilsin mi.
    public var chatToolsEnabled: Bool = true

    /// Yeni ya da temizlenmiş sohbetin ilk mesajı.
    public static let greeting = ErisConversation.greeting

    /// - Parameters:
    ///   - chatStore: Eski tek dosyalık geçmiş; varsa ilk açılışta bir sohbete taşınır.
    ///   - conversationStore: Sohbet listesinin saklandığı yer.
    public init(chatStore: ErisChatStore = .shared, conversationStore: ErisConversationStore = .shared) {
        self.conversationStore = conversationStore
        self.memories = ErisMemoryDatabase.shared.getAllMemories()
        conversationStore.migrateLegacy(from: chatStore)
        let saved = conversationStore.loadAll()
        if let latest = saved.first {
            self.currentConversationID = latest.id
            self.currentConversationCreatedAt = latest.createdAt
            self.messages = latest.messages
        } else {
            self.messages = [Message(role: .assistant, content: Self.greeting)]
        }
        self.conversations = saved.map(ErisConversationSummary.init)
        setupVoiceCallbacks()
        MorningBriefingService.shared.scheduleDailyBriefing()

        ErisSyncService.shared.pullFromCloud()
        ErisSyncService.shared.onSyncUpdated = { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshMemories()
            }
        }
    }

    // MARK: - Kalıcılık

    /// Akış sırasında her harfte diske yazmamak için kısa bir gecikmeyle kaydeder.
    private func scheduleSave() {
        guard persistsChat else { return }
        hasUnsavedChanges = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled, let self else { return }
            let conversation = self.currentConversation
            let store = self.conversationStore
            self.hasUnsavedChanges = false
            await Task.detached(priority: .utility) {
                store.save(conversation)
            }.value
            self.upsertSummary(conversation)
        }
    }

    private var currentConversation: ErisConversation {
        ErisConversation(id: currentConversationID, createdAt: currentConversationCreatedAt, messages: messages)
    }

    /// Bekleyen kaydı hemen yazar (sohbet değiştirmeden ya da aramadan önce).
    private func flushPendingSave() {
        saveTask?.cancel()
        saveTask = nil
        guard persistsChat, hasUnsavedChanges else { return }
        hasUnsavedChanges = false
        let conversation = currentConversation
        conversationStore.save(conversation)
        upsertSummary(conversation)
    }

    /// Listedeki özeti diski yeniden okumadan günceller.
    private func upsertSummary(_ conversation: ErisConversation) {
        guard conversation.hasUserMessage else { return }
        var titled = conversation
        if titled.title.isEmpty {
            titled.title = ErisConversation.makeTitle(from: conversation.messages)
        }
        var list = conversations.filter { $0.id != conversation.id }
        list.append(ErisConversationSummary(titled))
        list.sort { $0.updatedAt > $1.updatedAt }
        conversations = Array(list.prefix(conversationStore.maxConversations))
    }

    /// Kayıtlı sohbet listesini diskten yeniden okur.
    public func refreshConversations() {
        flushPendingSave()
        conversations = conversationStore.summaries()
    }

    /// Başlıkta ya da mesajlarda arar; büyük/küçük harf ve Türkçe karakter farkını yok sayar.
    public func searchConversations(_ query: String) -> [ErisConversationSearchHit] {
        flushPendingSave()
        return conversationStore.search(query)
    }

    /// Kayıtlı bir sohbeti açar; açık sohbet kayıtlı kalır.
    public func openConversation(id: UUID) {
        guard id != currentConversationID else { return }
        guard let conversation = conversationStore.load(id: id) else {
            conversations.removeAll { $0.id == id }
            return
        }
        resetTransientState()
        flushPendingSave()
        withAnimation(.easeInOut(duration: 0.25)) {
            show(conversation)
        }
    }

    /// Yeni, boş bir sohbet başlatır; önceki sohbet listede kalır.
    public func startNewConversation() {
        resetTransientState()
        flushPendingSave()
        withAnimation(.easeInOut(duration: 0.25)) {
            show(ErisConversation(messages: [Message(role: .assistant, content: Self.greeting)]))
        }
    }

    /// Sohbeti siler. Açık olan silinirse yeni bir sohbet başlar.
    public func deleteConversation(id: UUID) {
        if id == currentConversationID {
            resetTransientState()
            saveTask?.cancel()
            saveTask = nil
            hasUnsavedChanges = false
            conversationStore.delete(id: id)
            withAnimation(.easeInOut(duration: 0.25)) {
                show(ErisConversation(messages: [Message(role: .assistant, content: Self.greeting)]))
            }
        } else {
            conversationStore.delete(id: id)
        }
        conversations.removeAll { $0.id == id }
    }

    private func resetTransientState() {
        stopGenerating()
        ErisSpeaker.shared.stopSpeaking()
        isSpeaking = false
        pendingApproval = nil
        aiConsentRequest = nil
        inputText = ""
    }

    private func show(_ conversation: ErisConversation) {
        currentConversationID = conversation.id
        currentConversationCreatedAt = conversation.createdAt
        messages = conversation.messages
        hasUnsavedChanges = false
    }

    // MARK: - Ses

    private func setupVoiceCallbacks() {
        ErisSpeaker.shared.onSpeakingStarted = { [weak self] in
            Task { @MainActor [weak self] in self?.isSpeaking = true }
        }
        ErisSpeaker.shared.onSpeakingFinished = { [weak self] in
            Task { @MainActor [weak self] in self?.isSpeaking = false }
        }

        ErisVoiceListener.shared.onAudioLevel = { [weak self] level in
            Task { @MainActor [weak self] in self?.audioLevel = level }
        }

        // Barge-in: Kullanıcı konuştuğunda konuşma sesi susar
        ErisVoiceListener.shared.onBargeInTriggered = { [weak self] in
            Task { @MainActor [weak self] in
                if self?.isSpeaking == true {
                    self?.isSpeaking = false
                }
            }
        }

        ErisVoiceListener.shared.onWakeWordDetected = { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleWakeWord()
            }
        }

        ErisVoiceListener.shared.onFinalTranscription = { [weak self] transcript in
            Task { @MainActor [weak self] in
                if !transcript.isEmpty {
                    self?.sendUserMessage(transcript)
                }
            }
        }
    }

    public func startListening() {
        ErisSpeaker.shared.stopSpeaking()
        isSpeaking = false
        do {
            try ErisVoiceListener.shared.startListening()
            isListening = true
        } catch {
            print("Dinleme başlatılamadı: \(error)")
        }
    }

    public func stopListening() {
        ErisVoiceListener.shared.stopListening()
        isListening = false
    }

    public func toggleListening() {
        if isListening {
            stopListening()
        } else {
            startListening()
        }
    }

    /// "Hey Eris" algılandığında çağrılır. Platformlar (ör. Mac'te uygulamayı öne getirmek için) genişletebilir.
    open func handleWakeWord() {
        guard wakeWordEnabled else { return }
        ErisSpeaker.shared.stopSpeaking()
        isSpeaking = false
        if !isListening {
            startListening()
        }
    }

    private func speak(_ text: String) {
        ErisSpeaker.shared.speak(text, tone: selectedVoiceTone)
    }

    // MARK: - Hafıza

    public func refreshMemories() {
        memories = ErisMemoryDatabase.shared.getAllMemories()
    }

    public func addMemory(
        title: String? = nil,
        content: String,
        category: MemoryCategory = .preference,
        tags: [String] = [],
        source: String = "manual",
        fileName: String? = nil,
        pinned: Bool = true
    ) {
        let record = ErisMemoryRecord(
            category: category,
            title: title,
            content: content,
            tags: tags,
            source: source,
            fileName: fileName,
            pinned: pinned
        )
        ErisMemoryDatabase.shared.saveMemory(record)
        refreshMemories()
        ErisSyncService.shared.pushToCloud()
    }

    public func togglePin(id: String) {
        ErisMemoryDatabase.shared.togglePin(id: id)
        refreshMemories()
    }

    public func updateMemory(id: String, title: String?, content: String, category: MemoryCategory, tags: [String], fileName: String?) {
        ErisMemoryDatabase.shared.updateMemory(
            id: id,
            title: title,
            content: content,
            category: category,
            tags: tags,
            fileName: fileName
        )
        refreshMemories()
        ErisSyncService.shared.pushToCloud()
    }

    public func deleteMemory(id: String) {
        ErisMemoryDatabase.shared.deleteMemory(id: id)
        refreshMemories()
        ErisSyncService.shared.pushToCloud()
    }

    // MARK: - Sohbet

    public func playMorningBriefing() {
        let briefing = MorningBriefingService.shared.generateBriefingText()
        messages.append(Message(role: .assistant, content: briefing))
        speak(briefing)
    }

    /// Yeni sohbet başlatır; eski sohbet silinmez, sohbet listesinde kalır.
    public func clearChat() {
        startNewConversation()
    }

    public func sendUserMessage(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        inputText = ""

        let (isSafe, reason) = GuardrailFilter.validateInput(trimmed)
        guard isSafe else {
            messages.append(Message(role: .user, content: trimmed))
            messages.append(Message(role: .assistant, content: reason ?? "Güvenlik kuralı ihlali."))
            return
        }

        // Geçmiş, kullanıcının bu mesajı eklenmeden ÖNCE alınır (aksi hâlde istek iki kez gönderilirdi).
        let history = messages
        messages.append(Message(role: .user, content: trimmed))
        ErisSpeaker.shared.stopSpeaking()
        isSpeaking = false

        // Hazır bir yapay zekâ sağlayıcısı varsa yönlendirmeyi model araç çağırarak yapar.
        // Anahtar kelime yönlendirmesi yalnızca sağlayıcı yokken (çevrimdışı) devreye girer.
        if Self.isAIReady() {
            // Araç çağıramayan model (Apple cihaz üstü) seçiliyse cihazda karşılanabilen istekler önce yerelde yanıtlanır.
            if !Self.firstReadyProviderSupportsTools(), routeLocally(trimmed, isVoice: isListening) { return }
            startAIReply(prompt: trimmed, history: history)
            return
        }
        if routeLocally(trimmed, isVoice: isListening) { return }
        startAIReply(prompt: trimmed, history: history)
    }

    /// Anahtar kelimeyle cihazda yanıtlanabilen istekler (yapay zekâ yokken ya da veri gönderimi reddedildiğinde).
    /// Kullanıcı mesajı sohbete zaten eklenmiş olmalı. İstek karşılandıysa `true` döner.
    @discardableResult
    func routeLocally(_ trimmed: String, isVoice: Bool) -> Bool {
        let lifeOSAction = ErisLifeOSEngine.shared.processIncomingMessage(trimmed, isVoice: isVoice)
        switch lifeOSAction {
        case .morningBriefing:
            playMorningBriefing()
            return true

        case .habitsGoalsSummary(let reply, let spokenReply),
             .marineWeatherSummary(let reply, let spokenReply),
             .openLoopsSummary(let reply, let spokenReply),
             .livingChecklistsSummary(let reply, let spokenReply),
             .pantryAndMeals(let reply, let spokenReply):
            messages.append(Message(role: .assistant, content: reply))
            speak(spokenReply)
            return true

        case .decisionMatrix(_, let reply, let spokenReply):
            messages.append(Message(role: .assistant, content: reply))
            speak(spokenReply)
            return true

        case .multiStepPlan(let plan, let reply, let spokenReply):
            for loopTitle in plan.openLoopsToCreate {
                ErisOpenLoopsEngine.shared.addLoop(OpenLoopItem(domain: .tasksOpenLoops, title: loopTitle, detectedSource: "chat"))
            }
            messages.append(Message(role: .assistant, content: reply, plan: plan))
            speak(spokenReply)
            return true

        case .extractedNote(let extracted):
            let payload: [String: String] = [
                "title": extracted.title,
                "content": extracted.content,
                "category": extracted.category.rawValue,
                "tags": extracted.tags.joined(separator: ","),
                "fileName": extracted.suggestedFileName,
                "source": isVoice ? "voice" : "chat"
            ]
            let payloadData = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
            let payloadStr = String(data: payloadData, encoding: .utf8) ?? ""

            pendingApproval = PendingAction(
                actionType: .pinMemory,
                summary: "[\(extracted.category.displayName)] \(extracted.title)",
                payloadJson: payloadStr
            )

            let channelDesc = isVoice ? "🎙️ Sesli ifadenizden" : "💬 Mesajınızdan"
            let confirmMsg = "\(channelDesc) önemli bir bilgi tespit edildi: '\(extracted.title)'. [\(extracted.category.displayName)] olarak Notlar & Dosyalar kasasına kaydedilsin mi?"
            messages.append(Message(role: .assistant, content: confirmMsg))
            speak("Önemli bilgi tespit ettim: \(extracted.title). Notlar kasanıza kaydedilsin mi?")
            return true

        case .calendarEvent(let title, let start, let end, let dateStr):
            pendingApproval = ErisCalendarDraft(title: title, start: start, end: end, dateLabel: dateStr).makePendingAction()
            messages.append(Message(role: .assistant, content: "Takvim kaydı hazır (\(title), \(dateStr)). Onaylıyor musun?"))
            speak("Takvim kaydını hazırladım. Onaylıyor musun?")
            return true

        case .memoriesList, .none:
            break
        }

        if Self.isMemoryListRequest(trimmed) {
            listMemoriesInChat()
            return true
        }
        return false
    }

    /// Zincirde çağrılabilir en az bir sağlayıcı var mı (anahtar ve model tanımlı)?
    nonisolated public static func isAIReady(store: AIProviderStore = .shared) -> Bool {
        store.profileChain().contains { store.readiness(of: $0).ready }
    }

    /// Zincirdeki ilk hazır sağlayıcı araç çağırabiliyor mu?
    nonisolated public static func firstReadyProviderSupportsTools(store: AIProviderStore = .shared) -> Bool {
        store.profileChain().first { store.readiness(of: $0).ready }?.kind.supportsToolCalling ?? true
    }

        /// Kullanıcı notlarını/hafızasını listelemek mi istiyor? (ör. "notlarımı listele")
    nonisolated public static func isMemoryListRequest(_ text: String) -> Bool {
        let lower = text.lowercased()
        let subjects = ["notlar", "dosyalar", "hafıza", "notum", "notlarım", "notes", "files", "kumaş fiyat", "tedarikçi"]
        let verbs = ["listele", "neler", "nedir", "dök", "say", "göster", "oku", "özetle", "show", "list"]
        return subjects.contains(where: { lower.contains($0) }) && verbs.contains(where: { lower.contains($0) })
    }

    private func listMemoriesInChat() {
        let allMemories = ErisMemoryDatabase.shared.getAllMemories()
        if allMemories.isEmpty {
            let reply = "Henüz kayıtlı bir notun veya dosyan yok. Konuşurken fiyatlar, sözleşmeler veya teknik detaylar söylediğinde bunları otomatik olarak 'Notlar & Dosyalar' kasana organize edebilirim."
            messages.append(Message(role: .assistant, content: reply))
            speak("Henüz kayıtlı bir notun yok. Dilediğinde söyle, hemen organize edip kaydedeyim.")
        } else {
            var reply = "Notlar & Dosyalar Kasandaki Kayıtlar:\n\n"
            for (idx, item) in allMemories.prefix(8).enumerated() {
                let tagsStr = item.tags.isEmpty ? "" : " [\(item.tags.joined(separator: " "))]"
                reply += "\(idx + 1). [\(item.category.displayName)] **\(item.title)**: \(item.content)\(tagsStr)\n"
            }
            if allMemories.count > 8 {
                reply += "\n... ve \(allMemories.count - 8) kayıt daha Notlar & Dosyalar sekmesinde arşivli."
            }
            messages.append(Message(role: .assistant, content: reply))
            speak("Kasanızdaki kayıtları ekrana listeledim.")
        }
    }

    /// Sağlayıcıdan bağımsız akışlı yanıt: metin geldikçe tek bir asistan baloncuğu güncellenir.
    public func startAIReply(prompt: String, history: [Message]) {
        // Yalnız gerçekten çağrılabilecek (hazır) sağlayıcılar için onay istenir; anahtarı olmayan yedek sorulmaz.
        let store = AIProviderStore.shared
        let missing = AIDataConsent.shared.missingConsent(for: store.profileChain().filter { store.readiness(of: $0).ready })
        guard missing.isEmpty else {
            aiConsentRequest = AIConsentRequest(kinds: missing, prompt: prompt, history: history)
            return
        }
        generationTask?.cancel()
        isThinking = true
        isGenerating = true
        let placeholderID = UUID()
        let startedAt = Date()
        let tools = chatToolsEnabled ? ErisChatTool.all() : []
        let source = isListening ? "voice" : "chat"

        generationTask = Task { [weak self] in
            var accumulated = ""
            var placeholderInserted = false
            var toolCalls: [AIToolCall] = []
            do {
                for try await event in ErisAIService.shared.streamReply(prompt: prompt, history: history, tools: tools) {
                    guard let self else { return }
                    switch event {
                    case .textDelta(let delta):
                        accumulated += delta
                        let bubble = Message(id: placeholderID, role: .assistant, content: accumulated, timestamp: startedAt)
                        if placeholderInserted, let index = self.messages.firstIndex(where: { $0.id == placeholderID }) {
                            self.messages[index] = bubble
                        } else {
                            self.messages.append(bubble)
                            placeholderInserted = true
                            self.isThinking = false
                        }
                    case .providerSelected(let name, _):
                        self.activeAIProviderLabel = name
                    case .toolCall(let call):
                        toolCalls.append(call)
                    case .usage, .finished:
                        break
                    }
                }
                guard let self else { return }
                let finalText = accumulated.trimmingCharacters(in: .whitespacesAndNewlines)
                if let index = self.messages.firstIndex(where: { $0.id == placeholderID }) {
                    if finalText.isEmpty {
                        self.messages.remove(at: index)
                    } else {
                        self.messages[index] = Message(id: placeholderID, role: .assistant, content: finalText, timestamp: startedAt)
                    }
                }
                self.finishGeneration()
                if !toolCalls.isEmpty {
                    self.handleToolCalls(toolCalls, source: source)
                } else if !finalText.isEmpty {
                    self.speak(finalText)
                }
            } catch {
                guard let self else { return }
                self.finishGeneration()
                if case .cancelled = AIError.wrap(error) { return }
                let text = "Hata: \(error.localizedDescription)"
                if placeholderInserted, let index = self.messages.firstIndex(where: { $0.id == placeholderID }) {
                    // Yarım kalan yanıtı koru, altına hatayı ekle.
                    self.messages.insert(Message(role: .assistant, content: text, isError: true), at: index + 1)
                } else {
                    self.messages.append(Message(role: .assistant, content: text, isError: true))
                }
            }
        }
    }

    /// Kullanıcı "Durdur"a bastığında: akışı keser, o ana kadar gelen metin kalır.
    public func approveAIConsent() {
        guard let request = aiConsentRequest else { return }
        aiConsentRequest = nil
        AIDataConsent.shared.grant(request.kinds)
        startAIReply(prompt: request.prompt, history: request.history)
    }

    public func declineAIConsent() {
        guard let request = aiConsentRequest else { return }
        aiConsentRequest = nil
        messages.append(Message(
            role: .assistant,
            content: "Tamam, mesajını hiçbir yere göndermedim. Yapay zekâ yanıtı için ayarlardan onay verebilir ya da cihazında çalışan bir sağlayıcı (Ollama, LM Studio) seçebilirsin."
        ))
        // Cihazda karşılanabilen istekler (brifing, açık işler, listeler…) yine de yanıtlanır.
        routeLocally(request.prompt, isVoice: false)
    }

    public func stopGenerating() {
        generationTask?.cancel()
        finishGeneration()
    }

    private func finishGeneration() {
        generationTask = nil
        isThinking = false
        isGenerating = false
    }

    // MARK: - Araç çağrıları

    /// Modelin çağırdığı araçları yerine getirir. Yazma işleri onay kartına düşer, okumalar hemen gösterilir.
    func handleToolCalls(_ calls: [AIToolCall], source: String) {
        for call in calls {
            guard let tool = ErisChatTool(rawValue: call.name) else {
                messages.append(Message(role: .assistant, content: "Bu işlemi henüz yapamıyorum (\(call.name)).", isError: true))
                continue
            }
            switch tool {
            case .saveNote:
                guard pendingApproval == nil else {
                    messages.append(Message(role: .assistant, content: "Önce bekleyen onayı tamamla, sonra bu notu kaydedeyim."))
                    continue
                }
                guard let note = ErisChatTool.notePayload(from: call, source: source),
                      let data = try? JSONSerialization.data(withJSONObject: note.payload),
                      let payloadJSON = String(data: data, encoding: .utf8) else {
                    messages.append(Message(role: .assistant, content: "Kaydedilecek notun içeriği anlaşılamadı.", isError: true))
                    continue
                }
                pendingApproval = PendingAction(
                    actionType: .pinMemory,
                    summary: "[\(note.category.displayName)] \(note.title)",
                    payloadJson: payloadJSON
                )
                messages.append(Message(role: .assistant, content: "'\(note.title)' notunu [\(note.category.displayName)] olarak Notlar & Dosyalar kasasına kaydedeyim mi?"))
                speak("Bunu notlarına kaydedeyim mi?")

            case .addCalendarEvent:
                guard pendingApproval == nil else {
                    messages.append(Message(role: .assistant, content: "Önce bekleyen onayı tamamla, sonra takvim kaydını hazırlayayım."))
                    continue
                }
                guard let draft = ErisChatTool.calendarDraft(from: call) else {
                    messages.append(Message(role: .assistant, content: "Etkinliğin tarihini anlayamadım. Gün ve saati yeniden söyler misin?", isError: true))
                    continue
                }
                pendingApproval = draft.makePendingAction()
                messages.append(Message(role: .assistant, content: "Takvim kaydı hazır (\(draft.title), \(draft.dateLabel)). Onaylıyor musun?"))
                speak("Takvim kaydını hazırladım. Onaylıyor musun?")

            case .listNotes:
                listMemoriesInChat()

            case .showOpenLoops:
                showSummary(ErisLifeOSEngine.shared.openLoopsSummary())

            case .showLivingLists:
                showSummary(ErisLifeOSEngine.shared.livingChecklistsSummary())

            case .showHabitsAndGoals:
                showSummary(ErisLifeOSEngine.shared.habitsGoalsSummary())

            case .showWeather:
                showSummary(ErisLifeOSEngine.shared.weatherSummary())

            case .morningBriefing:
                playMorningBriefing()
            }
        }
    }

    private func showSummary(_ summary: (reply: String, spokenReply: String)) {
        messages.append(Message(role: .assistant, content: summary.reply))
        speak(summary.spokenReply)
    }

    // MARK: - Onay bekleyen eylemler

    public func approvePendingAction() {
        guard var action = pendingApproval else { return }
        let token = ApprovalToken()
        action.approvalToken = token

        if action.actionType == .pinMemory {
            var title = "Not"
            var content = action.summary
            var cat: MemoryCategory = .preference
            var tags: [String] = []
            var source = "chat"
            var fileName: String? = nil

            if let data = action.payloadJson.data(using: .utf8),
               let dict = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
                title = dict["title"] ?? title
                content = dict["content"] ?? content
                if let rawCat = dict["category"], let parsedCat = MemoryCategory(rawValue: rawCat) {
                    cat = parsedCat
                }
                if let tStr = dict["tags"] {
                    tags = tStr.components(separatedBy: ",").filter { !$0.isEmpty }
                }
                source = dict["source"] ?? "chat"
                fileName = dict["fileName"]
            }

            addMemory(
                title: title,
                content: content,
                category: cat,
                tags: tags,
                source: source,
                fileName: fileName,
                pinned: true
            )
            messages.append(Message(role: .assistant, content: "Onaylandı. '\(title)' Notlar & Dosyalar kasana kaydedildi."))
            speak("Onaylandı. Bilgi kasanıza eklendi.")
        } else if action.actionType == .calendarWrite {
            pendingApproval = nil
            guard let draft = ErisCalendarDraft.from(action) else {
                messages.append(Message(role: .assistant, content: "Takvim kaydının bilgileri okunamadı, etkinlik eklenmedi. Tarihi yeniden söyler misin?", isError: true))
                return
            }
            Task { [weak self] in
                await self?.writeCalendarEvent(draft)
            }
            return
        }
        pendingApproval = nil
    }

    /// Onaylanan takvim kaydını ayrıştırılan başlık, başlangıç ve bitişle yazar; hata olursa kullanıcıya söyler.
    private func writeCalendarEvent(_ draft: ErisCalendarDraft) async {
        let granted = await CalendarCapability.shared.requestAccess()
        guard granted else {
            messages.append(Message(role: .assistant, content: "Takvime erişim izni yok, etkinlik eklenmedi. Ayarlar'dan Eris'e takvim izni verebilirsin.", isError: true))
            return
        }
        do {
            _ = try CalendarCapability.shared.createEvent(title: draft.title, start: draft.start, end: draft.end)
            messages.append(Message(role: .assistant, content: "Onaylandı. Ajandana ekledim: \(draft.title), \(draft.dateLabel)."))
            speak("Onaylandı. Ajandana ekledim.")
        } catch {
            messages.append(Message(role: .assistant, content: "Etkinlik takvime yazılamadı: \(error.localizedDescription)", isError: true))
        }
    }

    public func rejectPendingAction() {
        pendingApproval = nil
        messages.append(Message(role: .assistant, content: "Eylem iptal edildi."))
        ErisSpeaker.shared.speak("İptal edildi.")
    }
}
