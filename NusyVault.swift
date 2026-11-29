import CryptoKit
import Foundation

/// The other way to keep an API key: sealed to this Mac's Secure Enclave, so a copy of the file is worth
/// nothing anywhere else. Unlike the Keychain, macOS doesn't ask for a password after each update of an app
/// that has no Apple signature; the price is that another program run by the same person could open it too.
/// Only used when the person chooses it.
enum NusyVault {
    private struct Sealed: Codable {
        let enclave: Data, sender: Data, box: Data
        /// Checked before the enclave sees any of it: CryptoKit doesn't return an error for a damaged one, it stops the app.
        var sum: Data?
        var whole: Data { Data(SHA256.hash(data: enclave + sender + box)) }
    }
    static var available: Bool { SecureEnclave.isAvailable }
    static var folder: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUser/vault", isDirectory: true)
    private static func file(_ name: String) -> URL { folder.appendingPathComponent(name + ".sealed") }

    static func has(_ name: String) -> Bool { FileManager.default.fileExists(atPath: file(name).path) }

    static func save(_ secret: String, as name: String) -> Bool {
        do {
            let mine = try SecureEnclave.P256.KeyAgreement.PrivateKey(), sender = P256.KeyAgreement.PrivateKey()
            let shared = try sender.sharedSecretFromKeyAgreement(with: mine.publicKey)
            guard let box = try AES.GCM.seal(Data(secret.utf8), using: key(shared, name), authenticating: Data(name.utf8)).combined else { return false }
            var sealed = Sealed(enclave: mine.dataRepresentation, sender: sender.publicKey.x963Representation, box: box)
            sealed.sum = sealed.whole
            let d = try JSONEncoder().encode(sealed)
            let fm = FileManager.default
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            let temp = folder.appendingPathComponent("." + UUID().uuidString)
            guard fm.createFile(atPath: temp.path, contents: d, attributes: [.posixPermissions: 0o600]) else { return false }
            _ = try fm.replaceItemAt(file(name), withItemAt: temp)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file(name).path)
            // Useless on another Mac: no need for it in backups.
            var u = file(name), v = URLResourceValues()
            v.isExcludedFromBackup = true
            try? u.setResourceValues(v)
            return load(name) == secret
        } catch { return false }
    }
    static func load(_ name: String) -> String? {
        guard let d = try? Data(contentsOf: file(name)), let s = try? JSONDecoder().decode(Sealed.self, from: d),
              s.sum == nil || s.sum == s.whole, !s.enclave.isEmpty,
              let mine = try? SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: s.enclave),
              let sender = try? P256.KeyAgreement.PublicKey(x963Representation: s.sender),
              let shared = try? mine.sharedSecretFromKeyAgreement(with: sender),
              let box = try? AES.GCM.SealedBox(combined: s.box),
              let out = try? AES.GCM.open(box, using: key(shared, name), authenticating: Data(name.utf8)) else { return nil }
        return String(decoding: out, as: UTF8.self)
    }
    static func remove(_ name: String) { try? FileManager.default.removeItem(at: file(name)) }
    private static func key(_ shared: SharedSecret, _ name: String) -> SymmetricKey {
        shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data("io.github.notchuser.vault".utf8), sharedInfo: Data(name.utf8), outputByteCount: 32)
    }
}
