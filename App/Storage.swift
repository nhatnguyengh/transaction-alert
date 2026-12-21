import Foundation
import Security

struct Connection: Codable, Equatable {
    let id: UUID
    let account: BankAccount
    let token: String
    let environment: SePayEnvironment
}

enum StorageError: Error {
    case keychain(OSStatus)
    case invalidItem
}

struct MerchantStorage {
    private let key: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: Bundle.main.bundleIdentifier ?? "vn.transactionalert",
        kSecAttrAccount as String: "merchant-connection"
    ]

    func loadConnection() throws -> Connection? {
        var query = key
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw StorageError.keychain(status) }
        guard let data = result as? Data else { throw StorageError.invalidItem }
        return try JSONDecoder().decode(Connection.self, from: data)
    }

    func saveConnection(_ connection: Connection) throws {
        let data = try JSONEncoder().encode(connection)
        let attributes = [kSecValueData as String: data]
        let status = SecItemUpdate(key as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var record = key
            record[kSecValueData as String] = data
            record[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let added = SecItemAdd(record as CFDictionary, nil)
            guard added == errSecSuccess else { throw StorageError.keychain(added) }
        } else if status != errSecSuccess {
            throw StorageError.keychain(status)
        }
    }

    func deleteConnection() throws {
        let status = SecItemDelete(key as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw StorageError.keychain(status) }
    }

    func loadLedger(for id: UUID) throws -> TransferLedger {
        let url = try ledgerURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return TransferLedger() }
        return try JSONDecoder().decode(TransferLedger.self, from: Data(contentsOf: url))
    }

    func saveLedger(_ ledger: TransferLedger, for id: UUID) throws {
        try JSONEncoder().encode(ledger).write(to: ledgerURL(for: id), options: [.atomic, .completeFileProtection])
    }

    func removeLedger(for id: UUID) throws {
        let url = try ledgerURL(for: id)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    private func ledgerURL(for id: UUID) throws -> URL {
        var folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("MerchantLedger", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder.appendingPathComponent(id.uuidString + ".json")
    }
}
