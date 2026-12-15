import Combine
import CryptoKit
import Foundation
import NumiCore
import Security

private struct BackupKeychain: Sendable {
    let account: String

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.local.Numi.automatic-backup",
         kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: false]
    }

    func read() throws -> String {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let password = String(data: data, encoding: .utf8),
              !password.isEmpty else { throw BackupError.encryptionFailed }
        return password
    }

    func save(_ password: String) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(password.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let request = query.merging(attributes) { _, new in new }
        var status = SecItemAdd(request as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        }
        guard status == errSecSuccess else { throw BackupError.encryptionFailed }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw BackupError.encryptionFailed }
    }
}

@MainActor
public final class AutomaticBackupController: ObservableObject {
    public static let shared = AutomaticBackupController()

    @Published private(set) var copies: [AutomaticBackupStore.Copy] = []
    @Published private(set) var days: Int
    @Published private(set) var busy = false
    @Published private(set) var failed = false
    private let store: AutomaticBackupStore
    private let keychain: BackupKeychain
    private let preference: String

    private init() {
        let environment = ProcessInfo.processInfo.environment
        let namespace = ["NUMI_UI_TEST_STORE_ID", "NUMI_DEV_STORE_ID"].compactMap { key -> String? in
            guard let id = environment[key], !id.isEmpty else { return nil }
            return SHA256.hash(data: Data((key + id).utf8)).map { String(format: "%02x", $0) }.joined()
        }.first
        let account = namespace ?? "primary"
        let base = namespace == nil ? BackupService.recoveryURL.deletingLastPathComponent() : FileManager.default.temporaryDirectory
        store = AutomaticBackupStore(directory: base.appendingPathComponent("Automatic/\(account)", isDirectory: true))
        keychain = BackupKeychain(account: account)
        preference = "numi.automaticBackup.days." + account
        days = UserDefaults.standard.integer(forKey: preference)
        refresh()
    }

    func refresh() {
        do { copies = try store.copies() }
        catch { failed = true }
    }

    public func runIfDue(export: () -> BookkeepingSnapshot) async {
        guard !busy, days > 0, MembershipController.shared.hasResolvedStatus,
              MembershipController.shared.decision(for: .openEncryptedBackup) == .granted,
              !CloudMigrationTransferService.shared.isMigrationPending,
              AutomaticBackupStore.schedule(days: days, copies: copies)?.isDue == true else { return }
        await write(export: export)
    }

    func enable(days: Int, password: String, export: () -> BookkeepingSnapshot) async {
        guard self.days == 0, !busy, [7, 14, 30].contains(days), !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              MembershipController.shared.decision(for: .openEncryptedBackup) == .granted,
              !CloudMigrationTransferService.shared.isMigrationPending else { failed = true; return }
        await write(export: export, newPassword: password)
        guard !failed else { return }
        UserDefaults.standard.set(days, forKey: preference)
        self.days = days
    }

    private func write(export: () -> BookkeepingSnapshot, newPassword: String? = nil) async {
        busy = true
        defer { busy = false }
        do {
            let snapshot = try LedgerBackup().capture(export())
            copies = try await Task.detached(priority: .utility) { [store, keychain] in
                if let newPassword { try keychain.save(newPassword) }
                do {
                    return try store.create(snapshot, password: keychain.read())
                } catch {
                    if newPassword != nil { try? keychain.clear() }
                    throw error
                }
            }.value
            failed = false
        } catch {
            failed = true
            refresh()
        }
    }

    func disable() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await Task.detached(priority: .utility) { [keychain] in try keychain.clear() }.value
            UserDefaults.standard.removeObject(forKey: preference)
            days = 0
            failed = false
        } catch { failed = true }
    }

    func remove(_ copy: AutomaticBackupStore.Copy) {
        guard !busy else { return }
        do {
            try store.remove(copy)
            refresh()
        } catch { failed = true }
    }
}
