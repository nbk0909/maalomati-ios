import CommonCrypto
import CryptoKit
import Foundation

/// Same encryption as the Python program (app/crypto.py), so the laptop, Pythonista and this app
/// read and write exactly the same values.
///
/// Text:   "enc1:" + base64url( nonce(16) | ciphertext | tag(16) ), no padding
/// Binary: "ENC1" + nonce(16) | ciphertext | tag(16)
/// Key:    PBKDF2-HMAC-SHA256(passphrase, salt, iterations) -> 64 bytes = k_enc (32) | k_mac (32)
/// Cipher: HMAC-SHA256(k_enc, nonce | uint32 big-endian counter) XOR data
/// Tag:    HMAC-SHA256(k_mac, version | nonce | ciphertext), first 16 bytes
enum Crypto {
    static let prefix = "enc1:"
    static let binaryPrefix = Data("ENC1".utf8)
    static let defaultIterations = 300_000
    static let verifyText = "civil-registry-key-ok"
    static let settingKey = "_crypto"

    struct WrongKey: LocalizedError {
        var errorDescription: String? { "تعذر فك تشفير قيمة: كلمة التشفير غير صحيحة أو القيمة تغيرت." }
    }

    struct Locked: LocalizedError {
        var errorDescription: String? { "قاعدة البيانات مشفرة: أدخل كلمة التشفير أولاً" }
    }

    // MARK: key

    static func pbkdf2(_ password: String, salt: Data, iterations: Int, length: Int) -> Data {
        let passwordBytes = Array(password.utf8)
        var out = [UInt8](repeating: 0, count: length)
        let status = passwordBytes.withUnsafeBufferPointer { pw in
            salt.withUnsafeBytes { saltPtr in
                pw.baseAddress!.withMemoryRebound(to: Int8.self, capacity: passwordBytes.count) { pwInt8 in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        pwInt8, passwordBytes.count,
                        saltPtr.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(iterations),
                        &out, length)
                }
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return Data(out)
    }

    static func deriveKey(_ passphrase: String, salt: Data, iterations: Int = defaultIterations) -> Data {
        pbkdf2(passphrase, salt: salt, iterations: iterations, length: 64)
    }

    struct Settings: Codable {
        var salt: String
        var iterations: Int?
        var verifier: String
    }

    static func parseSettings(_ json: String) -> Settings? {
        try? JSONDecoder().decode(Settings.self, from: Data(json.utf8))
    }

    /// The key for this passphrase, or nil when the passphrase is wrong.
    static func keyFromSettings(_ passphrase: String, settingsJSON: String) -> Data? {
        guard let record = parseSettings(settingsJSON), let salt = Data(base64Encoded: record.salt) else { return nil }
        let key = deriveKey(passphrase, salt: salt, iterations: record.iterations ?? defaultIterations)
        return keyMatches(key, settingsJSON: settingsJSON) ? key : nil
    }

    static func keyMatches(_ key: Data, settingsJSON: String) -> Bool {
        guard let record = parseSettings(settingsJSON) else { return false }
        return (try? decryptText(record.verifier, key: key)) == verifyText
    }

    // MARK: primitives

    static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        precondition(status == errSecSuccess, "random bytes failed")
        return Data(bytes)
    }

    private static func keystreamXOR(kEnc: SymmetricKey, nonce: Data, data: Data) -> Data {
        if data.isEmpty { return Data() }
        var out = [UInt8](data)
        let blocks = (data.count + 31) / 32
        var block = Data(capacity: nonce.count + 4)
        for n in 0..<blocks {
            block.removeAll(keepingCapacity: true)
            block.append(nonce)
            var counter = UInt32(n).bigEndian
            withUnsafeBytes(of: &counter) { block.append(contentsOf: $0) }
            let mac = HMAC<SHA256>.authenticationCode(for: block, using: kEnc)
            let start = n * 32
            var index = 0
            for byte in mac {
                let position = start + index
                if position >= out.count { break }
                out[position] ^= byte
                index += 1
            }
        }
        return Data(out)
    }

    private static func tag(kMac: SymmetricKey, version: Data, nonce: Data, body: Data) -> Data {
        var message = Data()
        message.append(version)
        message.append(nonce)
        message.append(body)
        return Data(HMAC<SHA256>.authenticationCode(for: message, using: kMac)).prefix(16)
    }

    private static func split(_ key: Data) -> (SymmetricKey, SymmetricKey) {
        let bytes = [UInt8](key)
        return (SymmetricKey(data: bytes[0..<32]), SymmetricKey(data: bytes[32..<64]))
    }

    static func seal(_ raw: Data, key: Data, version: Data, nonce: Data? = nil) -> Data {
        let (kEnc, kMac) = split(key)
        let nonce = nonce ?? randomBytes(16)
        let body = keystreamXOR(kEnc: kEnc, nonce: nonce, data: raw)
        var out = Data()
        out.append(nonce)
        out.append(body)
        out.append(tag(kMac: kMac, version: version, nonce: nonce, body: body))
        return out
    }

    static func open(_ blob: Data, key: Data, version: Data) throws -> Data {
        let bytes = [UInt8](blob)
        guard bytes.count >= 32 else { throw WrongKey() }
        let (kEnc, kMac) = split(key)
        let nonce = Data(bytes[0..<16])
        let body = Data(bytes[16..<(bytes.count - 16)])
        let given = Data(bytes[(bytes.count - 16)...])
        let expected = tag(kMac: kMac, version: version, nonce: nonce, body: body)
        guard constantTimeEqual(given, expected) else { throw WrongKey() }
        return keystreamXOR(kEnc: kEnc, nonce: nonce, data: body)
    }

    static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for (x, y) in zip(a, b) { diff |= x ^ y }
        return diff == 0
    }

    // MARK: base64url

    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func base64URLDecode(_ text: String) -> Data? {
        var s = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let remainder = s.count % 4
        if remainder > 0 { s += String(repeating: "=", count: 4 - remainder) }
        return Data(base64Encoded: s)
    }

    // MARK: values

    static func isEncrypted(_ value: String?) -> Bool { value?.hasPrefix(prefix) ?? false }

    static func isEncrypted(_ value: Data?) -> Bool {
        guard let value, value.count >= 4 else { return false }
        return value.prefix(4) == binaryPrefix
    }

    static func encryptText(_ text: String, key: Data) -> String {
        let blob = seal(Data(text.utf8), key: key, version: Data("enc1".utf8))
        return prefix + base64URLEncode(blob)
    }

    /// Plain values (written before encryption was turned on) come back unchanged.
    static func decryptText(_ value: String, key: Data?) throws -> String {
        guard isEncrypted(value) else { return value }
        guard let key else { throw Locked() }
        guard let blob = base64URLDecode(String(value.dropFirst(prefix.count))) else { throw WrongKey() }
        let raw = try open(blob, key: key, version: Data("enc1".utf8))
        guard let text = String(data: raw, encoding: .utf8) else { throw WrongKey() }
        return text
    }

    static func encryptBytes(_ data: Data, key: Data) -> Data {
        var out = binaryPrefix
        out.append(seal(data, key: key, version: Data("ENC1".utf8)))
        return out
    }

    static func decryptBytes(_ value: Data, key: Data?) throws -> Data {
        guard isEncrypted(value) else { return value }
        guard let key else { throw Locked() }
        return try open(Data(value.dropFirst(4)), key: key, version: Data("ENC1".utf8))
    }

    // MARK: login passwords (app/services/security.py)

    static func hashPassword(_ password: String) -> String {
        let salt = randomBytes(16)
        let digest = pbkdf2(password, salt: salt, iterations: 120_000, length: 32)
        return salt.base64EncodedString() + "$" + digest.base64EncodedString()
    }

    static func verifyPassword(_ password: String, stored: String) -> Bool {
        guard let dollar = stored.firstIndex(of: "$") else { return false }
        guard let salt = Data(base64Encoded: String(stored[..<dollar])),
              let expected = Data(base64Encoded: String(stored[stored.index(after: dollar)...])) else { return false }
        let candidate = pbkdf2(password, salt: salt, iterations: 120_000, length: expected.count)
        return constantTimeEqual(candidate, expected)
    }
}
