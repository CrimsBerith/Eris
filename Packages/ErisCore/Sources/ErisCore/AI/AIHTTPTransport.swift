//
//  AIHTTPTransport.swift
//  ErisCore
//
//  Ağ katmanı soyutlaması. Gerçek uygulamada URLSession, testlerde sahte taşıyıcı kullanılır.
//

import Foundation

public protocol AIHTTPTransport: Sendable {
    /// Tek parça istek: gövdenin tamamını döndürür.
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
    /// Akış isteği: yanıtı satır satır döndürür (Server-Sent Events için).
    func lines(for request: URLRequest) async throws -> (HTTPURLResponse, AsyncThrowingStream<String, Error>)
}

public final class URLSessionAIHTTPTransport: AIHTTPTransport, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            // Uzun yanıtlar ve akıl yürüten modeller için cömert zaman aşımı
            config.timeoutIntervalForRequest = 90
            config.timeoutIntervalForResource = 300
            config.waitsForConnectivity = false
            self.session = URLSession(configuration: config)
        }
    }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AIError.network("Geçersiz HTTP yanıtı.")
            }
            return (data, http)
        } catch {
            throw AIError.wrap(error)
        }
    }

    public func lines(for request: URLRequest) async throws -> (HTTPURLResponse, AsyncThrowingStream<String, Error>) {
        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: request)
        } catch {
            throw AIError.wrap(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw AIError.network("Geçersiz HTTP yanıtı.")
        }
        let stream = AsyncThrowingStream<String, Error> { continuation in
            let task = Task {
                do {
                    for try await line in bytes.lines {
                        continuation.yield(line)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: AIError.wrap(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        return (http, stream)
    }
}

// MARK: - Server-Sent Events Yardımcıları

public enum AIServerSentEvents {
    /// "data: {...}" satırından yükü çıkarır. Diğer satırlar (event:, id:, yorum) nil döner.
    public static func payload(from line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else { return nil }
        var value = trimmed.dropFirst(5)
        if value.first == " " { value = value.dropFirst() }
        return String(value)
    }

    public static func jsonObject(from payload: String) throws -> [String: Any] {
        guard let data = payload.data(using: .utf8) else {
            throw AIError.decoding("Akış verisi UTF-8 değil.")
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIError.decoding("Akış parçası JSON değil.")
        }
        return object
    }
}

/// Bir sağlayıcının akış satırlarını olaylara çeviren durum makinesi.
public protocol AIStreamLineParser {
    mutating func consume(_ line: String) throws -> [AIStreamEvent]
    var isDone: Bool { get }
}

// MARK: - Ortak İstek Yürütücüleri

enum AIRequestRunner {
    static func send(
        _ request: URLRequest,
        transport: AIHTTPTransport,
        provider: String,
        model: String
    ) async throws -> Data {
        try Task.checkCancellation()
        let (data, http) = try await transport.data(for: request)
        guard (200...299).contains(http.statusCode) else {
            throw AIError.fromHTTP(
                status: http.statusCode,
                body: data,
                retryAfterHeader: http.value(forHTTPHeaderField: "Retry-After"),
                provider: provider,
                model: model
            )
        }
        return data
    }

    static func stream<P: AIStreamLineParser>(
        transport: AIHTTPTransport,
        provider: String,
        model: String,
        parser: P,
        makeRequest: @escaping @Sendable () throws -> URLRequest
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var parser = parser
                do {
                    let request = try makeRequest()
                    let (http, lines) = try await transport.lines(for: request)
                    guard (200...299).contains(http.statusCode) else {
                        var body = ""
                        for try await line in lines {
                            body += line + "\n"
                            if body.count > 16_000 { break }
                        }
                        throw AIError.fromHTTP(
                            status: http.statusCode,
                            body: Data(body.utf8),
                            retryAfterHeader: http.value(forHTTPHeaderField: "Retry-After"),
                            provider: provider,
                            model: model
                        )
                    }
                    for try await line in lines {
                        try Task.checkCancellation()
                        for event in try parser.consume(line) {
                            continuation.yield(event)
                        }
                        if parser.isDone { break }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: AIError.wrap(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func jsonBody(_ object: [String: Any]) throws -> Data {
        do {
            return try JSONSerialization.data(withJSONObject: object, options: [])
        } catch {
            throw AIError.invalidConfiguration("İstek gövdesi oluşturulamadı.")
        }
    }

    static func jsonObject(from data: Data) throws -> [String: Any] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIError.decoding("Yanıt JSON formatında değil.")
        }
        return object
    }

    /// Taban adres ile yolu güvenle birleştirir.
    static func url(base: String, path: String, query: [URLQueryItem] = []) throws -> URL {
        var trimmedBase = base.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmedBase.hasSuffix("/") { trimmedBase.removeLast() }
        guard !trimmedBase.isEmpty else {
            throw AIError.invalidConfiguration("Taban adres (Base URL) boş.")
        }
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard var components = URLComponents(string: trimmedBase + "/" + cleanPath),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              components.host?.isEmpty == false else {
            throw AIError.invalidConfiguration("Geçersiz taban adres: \(trimmedBase)")
        }
        if !query.isEmpty {
            components.queryItems = (components.queryItems ?? []) + query
        }
        guard let url = components.url else {
            throw AIError.invalidConfiguration("Geçersiz adres: \(trimmedBase)/\(cleanPath)")
        }
        return url
    }
}
