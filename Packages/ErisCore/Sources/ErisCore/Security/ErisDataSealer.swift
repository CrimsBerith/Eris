import Foundation
import CryptoKit

/// Diskte duran hassas veriyi (kasa belgeleri) AES-GCM ile şifreler.
public protocol ErisDataSealer: Sendable {
    func seal(_ plaintext: Data) throws -> Data
    func open(_ sealed: Data) throws -> Data
}

public enum ErisSealerError: Error {
    case keyUnavailable
    case malformed
}

/// Sabit bir anahtarla çalışan mühürleyici (testler ve Keychain sürümünün çekirdeği).
public struct ErisSymmetricSealer: ErisDataSealer {
    private let key: SymmetricKey

    public init(key: SymmetricKey) {
        self.key = key
    }

    public func seal(_ plaintext: Data) throws -> Data {
        guard let combined = try AES.GCM.seal(plaintext, using: key).combined else {
            throw ErisSealerError.malformed
        }
        return combined
    }

    public func open(_ sealed: Data) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key)
    }
}

/// Anahtarı Keychain'de (yalnızca bu cihazda, iCloud'a eşitlenmeden) tutan mühürleyici.
/// Anahtar ilk kullanımda üretilir.
public final class ErisKeychainSealer: ErisDataSealer, @unchecked Sendable {
    public static let vault = ErisKeychainSealer(account: "vault_encryption_key_v1")

    private let account: String
    private let lock = NSLock()
    private var cachedKey: SymmetricKey?

    init(account: String) {
        self.account = account
    }

    private func key(createIfMissing: Bool) throws -> SymmetricKey {
        lock.lock()
        defer { lock.unlock() }
        if let cachedKey { return cachedKey }
        if let stored = KeychainManager.shared.getSecret(account: account),
           let data = Data(base64Encoded: stored), data.count == 32 {
            let key = SymmetricKey(data: data)
            cachedKey = key
            return key
        }
        guard createIfMissing else { throw ErisSealerError.keyUnavailable }
        let key = SymmetricKey(size: .bits256)
        let encoded = key.withUnsafeBytes { Data($0) }.base64EncodedString()
        guard KeychainManager.shared.saveSecret(encoded, account: account) else {
            throw ErisSealerError.keyUnavailable
        }
        cachedKey = key
        return key
    }

    public func seal(_ plaintext: Data) throws -> Data {
        try ErisSymmetricSealer(key: key(createIfMissing: true)).seal(plaintext)
    }

    public func open(_ sealed: Data) throws -> Data {
        try ErisSymmetricSealer(key: key(createIfMissing: false)).open(sealed)
    }
}
