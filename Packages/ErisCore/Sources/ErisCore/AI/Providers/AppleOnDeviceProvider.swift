//
//  AppleOnDeviceProvider.swift
//  ErisCore
//
//  Apple'ın cihaz üstü dil modeli (Foundation Models). iOS 26 / macOS 26'da,
//  Apple Intelligence açık cihazlarda anahtarsız, ücretsiz ve internetsiz çalışır;
//  mesajlar cihazdan çıkmaz. Diğer sistemlerde "hazır değil" görünür.
//

import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

public enum AppleOnDeviceModel {
    /// Profilde taban adres alanını dolduran işaret (ağ adresi değildir).
    public static let endpointMarker = "on-device"
    public static let modelID = "apple-on-device"

    /// Bu cihazda model şu an kullanılabilir mi?
    public static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                return true
            }
        }
        #endif
        return false
    }

    /// Kullanılamıyorsa kısa açıklama (ayarlar ekranı ve hazır olma denetimi için).
    public static var unavailableReason: String {
        "Apple'ın cihaz üstü modeli için iOS 26 / macOS 26 ve açık Apple Intelligence gerekir."
    }

    /// Modelin bağlam penceresi küçük (~4K token); talimat ve geçmiş bu sınırlara kırpılır.
    static let instructionCharacterBudget = 3_500
    static let historyCharacterBudget = 4_500

    /// Sistem talimatını ve geçmişle birleştirilmiş istemi üretir.
    static func makePrompt(_ request: AIChatRequest) -> (instructions: String, prompt: String) {
        var instructions = (request.systemPrompt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if instructions.count > instructionCharacterBudget {
            instructions = String(instructions.prefix(instructionCharacterBudget))
        }

        let turns = request.messages.filter { $0.role != .system }
        guard let last = turns.last else { return (instructions, "") }

        var lines: [String] = []
        var used = last.content.count
        for message in turns.dropLast().reversed() {
            let speaker = message.role == .user ? "Kullanıcı" : "Eris"
            let line = "\(speaker): \(message.content)"
            if used + line.count > historyCharacterBudget { break }
            used += line.count
            lines.insert(line, at: 0)
        }

        if lines.isEmpty {
            return (instructions, last.content)
        }
        let prompt = "Önceki konuşma:\n" + lines.joined(separator: "\n") + "\n\nKullanıcının yeni mesajı:\n" + last.content
        return (instructions, prompt)
    }
}

public struct AppleOnDeviceProvider: AIChatProvider {
    public let endpoint: AIProviderEndpoint

    public init(endpoint: AIProviderEndpoint) {
        self.endpoint = endpoint
    }

    public func complete(_ request: AIChatRequest) async throws -> AIChatResponse {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            guard AppleOnDeviceModel.isAvailable else {
                throw AIError.invalidConfiguration(AppleOnDeviceModel.unavailableReason)
            }
            let parts = AppleOnDeviceModel.makePrompt(request)
            guard !parts.prompt.isEmpty else { throw AIError.emptyResponse }
            let session = LanguageModelSession(instructions: parts.instructions)
            do {
                let response = try await session.respond(to: parts.prompt)
                let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { throw AIError.emptyResponse }
                return AIChatResponse(text: text, model: AppleOnDeviceModel.modelID, providerKind: .appleOnDevice, finishReason: "stop")
            } catch let error as AIError {
                throw error
            } catch is CancellationError {
                throw AIError.cancelled
            } catch {
                throw Self.map(error)
            }
        }
        #endif
        throw AIError.invalidConfiguration(AppleOnDeviceModel.unavailableReason)
    }

    /// Cihaz üstü yanıt tek parça üretilir ve tek olay olarak yayınlanır.
    public func stream(_ request: AIChatRequest) -> AsyncThrowingStream<AIStreamEvent, Error> {
        let provider = self
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let response = try await provider.complete(request)
                    continuation.yield(.textDelta(response.text))
                    continuation.yield(.finished(reason: response.finishReason))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: AIError.wrap(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func listModels() async throws -> [AIModelInfo] {
        [AIModelInfo(id: AppleOnDeviceModel.modelID, displayName: "Apple Intelligence")]
    }

    /// Foundation Models hatalarını Eris hata tiplerine çevirir (adlara göre; API sürümleri arasında dayanıklı).
    static func map(_ error: Error) -> AIError {
        let description = String(describing: error).lowercased()
        if description.contains("guardrail") || description.contains("unsupportedlanguage") || description.contains("refus") {
            return .contentBlocked(reason: "Apple cihaz üstü model")
        }
        if description.contains("contextwindow") {
            return .badRequest(status: 413, message: "Konuşma cihaz üstü modelin sınırını aştı. Yeni sohbet başlatıp tekrar deneyin.")
        }
        if description.contains("ratelimit") || description.contains("concurrent") {
            return .rateLimited(retryAfter: 2, message: nil)
        }
        return .server(status: 500, message: error.localizedDescription)
    }
}
